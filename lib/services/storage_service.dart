import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'error_reporter.dart';
import 'secure_key_store.dart';

/// Exception thrown when the encrypted Hive box or its Keystore key cannot be safely accessed.
class StorageKeyException implements Exception {
  final String message;
  final Object? cause;

  const StorageKeyException(this.message, [this.cause]);

  @override
  String toString() =>
      cause == null ? 'StorageKeyException: $message' : 'StorageKeyException: $message ($cause)';
}

final storageServiceProvider = Provider<StorageService>(
  (ref) => StorageService.instance,
);

/// Единая точка доступа к локальному хранилищу Hive v2.0:
/// - `fitstreak_prefs` — открытый бокс настроек UI и лимитов.
/// - `fitstreak_secure` — зашифрованный бокс прогресса (`HiveAesCipher` + 256-битный ключ в Keystore).
/// - `fitstreak_box` — устаревший бокс v1.0, атомарно мигрируемый при первом запуске.
class StorageService {
  static const String prefsBoxName = 'fitstreak_prefs';
  static const String secureBoxName = 'fitstreak_secure';
  static const String legacyBoxName = 'fitstreak_box';

  /// Alias for the encrypted progress box name.
  static const String boxName = secureBoxName;

  static const String encryptionKeyName = 'hive_aes_key_v1';
  static const String migrationDoneKey = 'hive_migration_v2_done';
  static const String legacyProCacheKey = 'subscription_is_pro';

  /// Non-sensitive UI preferences stored in plaintext `fitstreak_prefs`.
  static const Set<String> prefsKeys = {
    'disclaimer_accepted',
    'onboarding_completed',
    'app_theme_mode',
    'app_locale',
    'voice_enabled',
    'workout_music_enabled',
    'intro_paywall_shown_v1',
    'intro_paywall_shown',
    'in_app_review_requested',
    'ugc_hidden_photo_uids',
    'ugc_hidden_name_uids',
    migrationDoneKey,
  };

  /// Sensitive user progress and sync data stored in encrypted `fitstreak_secure`.
  static const Set<String> secureKeys = {
    'fitstreak_data',
    'fitstreak_data_backup',
    'fitstreak_data_prev_owner',
    'owner_uid',
    'pro_freezes_granted_month',
    'pending_sync_ops',
    'recent_workout_efforts',
    'user_avatar_record',
  };

  final SecureKeyStore _keyStore;
  final HiveInterface _hive;
  final Duration _retryDelay;
  final int _maxKeyRetries;
  final bool _useEncryption;
  final Future<void> Function(String? ownerUid, bool isPro)? _onMigrateLegacyPro;

  StorageService({
    SecureKeyStore? keyStore,
    HiveInterface? hive,
    this._retryDelay = const Duration(milliseconds: 150),
    this._maxKeyRetries = 2,
    bool? useEncryption,
    this._onMigrateLegacyPro,
  })  : _keyStore = keyStore ?? const FlutterSecureKeyStore(),
        _hive = hive ?? Hive,
        _useEncryption = useEncryption ?? !kIsWeb;

  static StorageService _instance = StorageService();
  static StorageService get instance => _instance;

  @visibleForTesting
  static void setInstanceForTesting(StorageService service) {
    _instance = service;
  }

  @visibleForTesting
  static void resetInstanceForTesting() {
    _instance = StorageService();
  }

  /// Opens the unencrypted preferences box (`fitstreak_prefs`).
  Future<Box<dynamic>> openPrefs() async {
    if (_hive.isBoxOpen(prefsBoxName)) {
      return _hive.box<dynamic>(prefsBoxName);
    }
    return _hive.openBox<dynamic>(prefsBoxName);
  }

  /// Reads (or initializes) the 256-bit AES key from [SecureKeyStore] with short retries.
  /// Never silently replaces a missing key if `fitstreak_secure` already exists on disk.
  Future<HiveAesCipher> _loadOrCreateCipher() async {
    Object? lastError;
    StackTrace? lastStack;

    for (var attempt = 0; attempt <= _maxKeyRetries; attempt++) {
      try {
        final rawKey = await _keyStore.read(encryptionKeyName);
        if (rawKey != null && rawKey.isNotEmpty) {
          final keyBytes = base64Decode(rawKey);
          if (keyBytes.length != 32) {
            throw StorageKeyException(
              'Invalid AES key length: ${keyBytes.length}',
            );
          }
          return HiveAesCipher(keyBytes);
        }

        // Key is absent: fail safe if encrypted box already exists on disk.
        final exists = await _hive.boxExists(secureBoxName);
        if (exists) {
          throw const StorageKeyException(
            'Encryption key missing for existing fitstreak_secure box',
          );
        }

        final generated = _hive.generateSecureKey();
        final encoded = base64Encode(generated);
        await _keyStore.write(encryptionKeyName, encoded);

        // Read back to confirm the key persisted cleanly before encrypting data.
        final verified = await _keyStore.read(encryptionKeyName);
        if (verified != encoded) {
          throw const StorageKeyException(
            'Encryption key read-back verification failed',
          );
        }
        return HiveAesCipher(generated);
      } catch (e, stack) {
        if (e is StorageKeyException &&
            e.message.startsWith('Encryption key missing')) {
          rethrow;
        }
        lastError = e;
        lastStack = stack;
        if (attempt < _maxKeyRetries && _retryDelay > Duration.zero) {
          await Future<void>.delayed(_retryDelay);
        }
      }
    }

    ErrorReporter.record(
      lastError ?? const StorageKeyException('Unknown Keystore error'),
      lastStack,
      reason: 'StorageService._loadOrCreateCipher',
    );
    throw StorageKeyException(
      'Failed to read/create encryption key after ${_maxKeyRetries + 1} attempts',
      lastError,
    );
  }

  /// Opens the encrypted progress box (`fitstreak_secure`) with `crashRecovery: false`.
  Future<Box<dynamic>> openSecure() async {
    if (_hive.isBoxOpen(secureBoxName)) {
      return _hive.box<dynamic>(secureBoxName);
    }
    if (!_useEncryption) {
      return _hive.openBox<dynamic>(secureBoxName, crashRecovery: false);
    }
    final cipher = await _loadOrCreateCipher();
    try {
      // Hive 2.2.3 calls completer.completeError() on an internal unlistened future
      // when _openBox fails, leaking an uncaught zone error even with try/catch.
      // Guard it so callers get a clean StorageKeyException without a fatal crash.
      final boxCompleter = Completer<Box<dynamic>>();
      runZonedGuarded(
        () async {
          try {
            final box = await _hive.openBox<dynamic>(
              secureBoxName,
              encryptionCipher: cipher,
              crashRecovery: false,
            );
            if (!boxCompleter.isCompleted) boxCompleter.complete(box);
          } catch (e, stack) {
            if (!boxCompleter.isCompleted) {
              boxCompleter.completeError(e, stack);
            }
          }
        },
        (e, stack) {
          if (!boxCompleter.isCompleted) {
            boxCompleter.completeError(e, stack);
          }
        },
      );
      return await boxCompleter.future;
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'StorageService.openSecure',
      );
      throw StorageKeyException('Failed to open encrypted box', e);
    }
  }

  /// Performs atomic v1.0 (`fitstreak_box`) -> v2.0 (`fitstreak_prefs` + `fitstreak_secure`)
  /// migration with read-back verification and completion marker.
  /// Leaves `fitstreak_box` untouched if Keystore or verification fails.
  Future<bool> migrateLegacyIfNeeded({
    Future<void> Function(String? ownerUid, bool isPro)? onMigrateLegacyPro,
  }) async {
    final prefs = await openPrefs();
    if (prefs.get(migrationDoneKey) == true) {
      return false;
    }

    final legacyExists = await _hive.boxExists(legacyBoxName);
    if (!legacyExists) {
      await prefs.put(migrationDoneKey, true);
      return false;
    }

    // Open the encrypted target box FIRST. If Keystore fails, legacy box stays untouched.
    final secure = await openSecure();
    final legacy = _hive.isBoxOpen(legacyBoxName)
        ? _hive.box<dynamic>(legacyBoxName)
        : await _hive.openBox<dynamic>(legacyBoxName, crashRecovery: false);

    try {
      final copiedPrefsKeys = <String, dynamic>{};
      final copiedSecureKeys = <String, dynamic>{};
      final legacyOwnerUid = legacy.get('owner_uid') as String?;
      final migratePro = onMigrateLegacyPro ?? _onMigrateLegacyPro;

      for (final rawKey in legacy.keys) {
        final key = rawKey.toString();
        final value = legacy.get(rawKey);
        if (key == legacyProCacheKey) {
          if (migratePro != null && value is bool) {
            await migratePro(legacyOwnerUid, value);
          }
          continue;
        }
        if (prefsKeys.contains(key)) {
          await prefs.put(key, value);
          copiedPrefsKeys[key] = value;
        } else {
          // Unknown legacy keys default to encrypted storage (no plaintext downgrade).
          await secure.put(key, value);
          copiedSecureKeys[key] = value;
        }
      }

      // Read-back verification before marking done or deleting legacy box.
      for (final entry in copiedPrefsKeys.entries) {
        if (!_valuesEqual(prefs.get(entry.key), entry.value)) {
          throw StorageKeyException(
            'Migration read-back mismatch for prefs key "${entry.key}"',
          );
        }
      }
      for (final entry in copiedSecureKeys.entries) {
        if (!_valuesEqual(secure.get(entry.key), entry.value)) {
          throw StorageKeyException(
            'Migration read-back mismatch for secure key "${entry.key}"',
          );
        }
      }

      await prefs.put(migrationDoneKey, true);
      await legacy.deleteFromDisk();
      return true;
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'StorageService.migrateLegacyIfNeeded',
      );
      rethrow;
    }
  }

  static bool _valuesEqual(dynamic a, dynamic b) {
    if (identical(a, b) || a == b) return true;
    try {
      return jsonEncode(a) == jsonEncode(b);
    } catch (_) {
      return false;
    }
  }

  /// Initializes both boxes and runs v1 -> v2 migration if needed.
  Future<void> initialize({
    Future<void> Function(String? ownerUid, bool isPro)? onMigrateLegacyPro,
  }) async {
    await openPrefs();
    await migrateLegacyIfNeeded(onMigrateLegacyPro: onMigrateLegacyPro);
    await openSecure();
  }

  /// Explicitly deletes and re-creates the encrypted box (only after user confirmation).
  Future<void> resetSecureBox() async {
    if (_hive.isBoxOpen(secureBoxName)) {
      await _hive.box<dynamic>(secureBoxName).close();
    }
    if (await _hive.boxExists(secureBoxName)) {
      await _hive.deleteBoxFromDisk(secureBoxName);
    }
    if (_useEncryption) {
      await _keyStore.delete(encryptionKeyName);
    }
    await openSecure();
  }

  // Static convenience delegators keeping existing call sites concise and testable.
  static Future<Box<dynamic>> openPrefsBox() => _instance.openPrefs();
  static Future<Box<dynamic>> openSecureBox() => _instance.openSecure();
  static Future<Box<dynamic>> open() => _instance.openSecure();
  static Future<void> init({
    Future<void> Function(String? ownerUid, bool isPro)? onMigrateLegacyPro,
  }) =>
      _instance.initialize(onMigrateLegacyPro: onMigrateLegacyPro);
}
