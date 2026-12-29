import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'error_reporter.dart';
import 'secure_key_store.dart';

/// Structured offline cache record for `subscription.isPro` stored in [SecureKeyStore].
class ProCacheEntry {
  final bool isPro;
  final String uid;
  final DateTime verifiedAt;
  final String storeChannel;

  const ProCacheEntry({
    required this.isPro,
    required this.uid,
    required this.verifiedAt,
    required this.storeChannel,
  });

  Map<String, dynamic> toJson() => {
        'isPro': isPro,
        'uid': uid,
        'verifiedAt': verifiedAt.toUtc().toIso8601String(),
        'storeChannel': storeChannel,
      };

  static ProCacheEntry? fromJson(Map<String, dynamic> json) {
    final isPro = json['isPro'];
    final uid = json['uid'];
    final verifiedAtRaw = json['verifiedAt'];
    final storeChannel = json['storeChannel'];
    if (isPro is! bool ||
        uid is! String ||
        verifiedAtRaw is! String ||
        storeChannel is! String) {
      return null;
    }
    final verifiedAt = DateTime.tryParse(verifiedAtRaw);
    if (verifiedAt == null) return null;
    return ProCacheEntry(
      isPro: isPro,
      uid: uid,
      verifiedAt: verifiedAt.toUtc(),
      storeChannel: storeChannel,
    );
  }
}

/// Manages encrypted `subscription.isPro` caching in [SecureKeyStore] with:
/// - `uid` and `storeChannel` binding (clears/ignores across account or channel changes),
/// - 7-day offline TTL,
/// - clock rollback guard (`> 1h`),
/// - preload before `runApp()` to avoid UI flicker.
class ProCacheService {
  static const String cacheKey = 'pro_cache_v1';
  static const Duration offlineTtl = Duration(days: 7);
  static const Duration maxClockRollback = Duration(hours: 1);

  final SecureKeyStore _keyStore;
  final DateTime Function() _nowProvider;
  bool _preloadedIsPro = false;

  ProCacheService({
    required this._keyStore,
    DateTime Function()? nowProvider,
  }) : _nowProvider = nowProvider ?? DateTime.now;

  bool get preloadedIsPro => _preloadedIsPro;

  Future<ProCacheEntry?> read({
    required String? expectedUid,
    required String expectedStoreChannel,
  }) async {
    try {
      final raw = await _keyStore.read(cacheKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final entry = ProCacheEntry.fromJson(Map<String, dynamic>.from(decoded));
      if (entry == null) return null;

      if (entry.storeChannel != expectedStoreChannel) return null;
      final normalizedExpectedUid = expectedUid ?? '';
      if (entry.uid != normalizedExpectedUid) return null;

      final now = _nowProvider().toUtc();
      // Reject if device clock was rolled back more than 1 hour.
      if (now.isBefore(entry.verifiedAt.subtract(maxClockRollback))) {
        return null;
      }
      // Reject if older than 7-day offline TTL.
      if (now.difference(entry.verifiedAt) > offlineTtl) {
        return null;
      }

      return entry;
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'ProCacheService.read');
      return null;
    }
  }

  Future<void> write({
    required bool isPro,
    required String? uid,
    required String storeChannel,
    DateTime? verifiedAt,
  }) async {
    try {
      final entry = ProCacheEntry(
        isPro: isPro,
        uid: uid ?? '',
        verifiedAt: (verifiedAt ?? _nowProvider()).toUtc(),
        storeChannel: storeChannel,
      );
      await _keyStore.write(cacheKey, jsonEncode(entry.toJson()));
      _preloadedIsPro = isPro;
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'ProCacheService.write');
    }
  }

  Future<void> clear() async {
    _preloadedIsPro = false;
    try {
      await _keyStore.delete(cacheKey);
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'ProCacheService.clear');
    }
  }

  /// Reads the cache and stores the result in [preloadedIsPro] before UI starts.
  Future<bool> preload({
    required String? uid,
    required String storeChannel,
  }) async {
    final entry = await read(
      expectedUid: uid,
      expectedStoreChannel: storeChannel,
    );
    _preloadedIsPro = entry?.isPro ?? false;
    return _preloadedIsPro;
  }
}

final proCacheServiceProvider = Provider<ProCacheService>(
  (ref) => ProCacheService(keyStore: ref.watch(secureKeyStoreProvider)),
);

/// Overridden in `main()` before `runApp()` with the preloaded encrypted `isPro` value.
final preloadedProStatusProvider = Provider<bool>((ref) => false);
