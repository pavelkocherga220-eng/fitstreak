import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fitstreak/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'helpers/in_memory_secure_key_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late InMemorySecureKeyStore keyStore;
  late StorageService storage;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('fitstreak_storage_enc_');
    Hive.init(tempDir.path);
    keyStore = InMemorySecureKeyStore();
    storage = StorageService(
      keyStore: keyStore,
      retryDelay: Duration.zero,
    );
    StorageService.setInstanceForTesting(storage);
  });

  tearDown(() async {
    StorageService.resetInstanceForTesting();
    await Hive.close();
    if (tempDir.existsSync()) {
      for (var i = 0; i < 5; i++) {
        try {
          tempDir.deleteSync(recursive: true);
          break;
        } on PathAccessException {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      }
    }
  });

  test('opens separate plain fitstreak_prefs and encrypted fitstreak_secure boxes', () async {
    final prefs = await storage.openPrefs();
    final secure = await storage.openSecure();

    expect(prefs.name, 'fitstreak_prefs');
    expect(secure.name, 'fitstreak_secure');
    expect(keyStore.values[StorageService.encryptionKeyName], isNotNull);

    await prefs.put('app_theme_mode', 'light');
    await secure.put('fitstreak_data', {'xp': 987654, 'user_name': 'SecretHero'});
    await Hive.close();

    // Raw bytes on disk must not contain plaintext user data.
    final secureFile = File('${tempDir.path}/fitstreak_secure.hive');
    expect(secureFile.existsSync(), isTrue);
    final rawText = String.fromCharCodes(secureFile.readAsBytesSync());
    expect(rawText.contains('SecretHero'), isFalse);

    // Opening without the cipher (crashRecovery: false) must fail instead of reading plaintext.
    // Hive 2.2.3 leaks its internal _openingBoxes completer error onto the zone, so guard it.
    final unencryptedCompleter = Completer<Object?>();
    runZonedGuarded(
      () async {
        try {
          await Hive.openBox<dynamic>('fitstreak_secure', crashRecovery: false);
          if (!unencryptedCompleter.isCompleted) {
            unencryptedCompleter.complete(null);
          }
        } catch (e) {
          if (!unencryptedCompleter.isCompleted) {
            unencryptedCompleter.complete(e);
          }
        }
      },
      (e, _) {
        if (!unencryptedCompleter.isCompleted) {
          unencryptedCompleter.complete(e);
        }
      },
    );
    expect(await unencryptedCompleter.future, isA<HiveError>());

    // Reopening through StorageService decrypts cleanly.
    final reopened = await storage.openSecure();
    expect(reopened.get('fitstreak_data'), {'xp': 987654, 'user_name': 'SecretHero'});
  });

  test('retries Keystore read twice before succeeding on 3rd attempt', () async {
    keyStore.failReadCount = 2;

    final secure = await storage.openSecure();
    expect(secure.name, 'fitstreak_secure');
    // 2 failed reads + 1 successful read + 1 read-back verification after write = 4.
    expect(keyStore.readCalls, 4);
  });

  test('throws StorageKeyException after exhausting Keystore retries', () async {
    keyStore.alwaysFailReads = true;

    await expectLater(
      storage.openSecure(),
      throwsA(isA<StorageKeyException>()),
    );
    expect(keyStore.readCalls, 3);
  });

  test('refuses to generate a new key when fitstreak_secure already exists on disk', () async {
    final secure = await storage.openSecure();
    await secure.put('fitstreak_data', {'xp': 500});
    await Hive.close();

    // Simulate OEM Keystore wipe: key gone, encrypted box still on disk.
    keyStore.values.clear();

    await expectLater(
      storage.openSecure(),
      throwsA(isA<StorageKeyException>()),
    );
    expect(keyStore.values[StorageService.encryptionKeyName], isNull);
  });

  test('v1 -> v2 migration splits keys, verifies read-back, marks done, deletes legacy box', () async {
    final legacy = await Hive.openBox<dynamic>(StorageService.legacyBoxName);
    await legacy.put('app_theme_mode', 'light');
    await legacy.put('disclaimer_accepted', true);
    await legacy.put('fitstreak_data', {'xp': 321, 'crystals': 55});
    await legacy.put('owner_uid', 'uid_42');
    await legacy.put('subscription_is_pro', true);
    await legacy.put('unknown_legacy_secret', 'keep_encrypted');
    await legacy.close();

    String? migratedUid;
    bool? migratedPro;
    final migrated = await storage.migrateLegacyIfNeeded(
      onMigrateLegacyPro: (uid, isPro) async {
        migratedUid = uid;
        migratedPro = isPro;
      },
    );

    expect(migrated, isTrue);
    expect(migratedUid, 'uid_42');
    expect(migratedPro, isTrue);

    final prefs = await storage.openPrefs();
    expect(prefs.get('app_theme_mode'), 'light');
    expect(prefs.get('disclaimer_accepted'), isTrue);
    expect(prefs.get(StorageService.migrationDoneKey), isTrue);
    expect(prefs.get('fitstreak_data'), isNull);
    expect(prefs.get('unknown_legacy_secret'), isNull);

    final secure = await storage.openSecure();
    expect(secure.get('fitstreak_data'), {'xp': 321, 'crystals': 55});
    expect(secure.get('owner_uid'), 'uid_42');
    expect(secure.get('unknown_legacy_secret'), 'keep_encrypted');
    expect(secure.get('subscription_is_pro'), isNull);

    // Legacy box deleted after read-back verification.
    expect(await Hive.boxExists(StorageService.legacyBoxName), isFalse);

    // Second run is a no-op.
    expect(await storage.migrateLegacyIfNeeded(), isFalse);
  });

  test('v1 -> v2 migration leaves legacy fitstreak_box intact when Keystore fails', () async {
    final legacy = await Hive.openBox<dynamic>(StorageService.legacyBoxName);
    await legacy.put('fitstreak_data', {'xp': 999});
    await legacy.put('app_theme_mode', 'dark');
    await legacy.close();

    keyStore.alwaysFailReads = true;

    await expectLater(
      storage.migrateLegacyIfNeeded(),
      throwsA(isA<StorageKeyException>()),
    );

    final prefs = await storage.openPrefs();
    expect(prefs.get(StorageService.migrationDoneKey), isNot(true));
    expect(await Hive.boxExists(StorageService.legacyBoxName), isTrue);

    final reopenedLegacy = await Hive.openBox<dynamic>(StorageService.legacyBoxName);
    expect(reopenedLegacy.get('fitstreak_data'), {'xp': 999});
  });

  test('openSecure throws clean StorageKeyException on wrong key without leaking Hive zone error', () async {
    final secure = await storage.openSecure();
    await secure.put('fitstreak_data', {'xp': 123});
    await Hive.close();

    // Replace stored key with a different valid 32-byte AES key.
    final wrongKeyBytes = Hive.generateSecureKey();
    keyStore.values[StorageService.encryptionKeyName] =
        base64Encode(wrongKeyBytes);

    await expectLater(
      storage.openSecure(),
      throwsA(isA<StorageKeyException>()),
    );
  });

  test('resetSecureBox deletes corrupted box and creates fresh encrypted box', () async {
    final secure = await storage.openSecure();
    await secure.put('fitstreak_data', {'xp': 777});
    await Hive.close();

    keyStore.values.clear();
    await storage.resetSecureBox();

    final fresh = await storage.openSecure();
    expect(fresh.get('fitstreak_data'), isNull);
    expect(keyStore.values[StorageService.encryptionKeyName], isNotNull);
  });
}
