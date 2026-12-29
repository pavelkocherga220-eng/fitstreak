import 'dart:io';

import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/services/account_cleanup_service.dart';
import 'package:fitstreak/services/auth_service.dart';
import 'package:fitstreak/services/pro_cache_service.dart';
import 'package:fitstreak/services/storage_service.dart';
import 'package:fitstreak/services/streak_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'auth_service_test.dart' show FakeAuthGateway;
import 'helpers/in_memory_secure_key_store.dart';

void main() {
  late Directory tempDir;
  late InMemorySecureKeyStore keyStore;
  late ProCacheService proCache;
  late StorageService storage;
  late StreakRepository repo;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('fitstreak_cleanup_test_');
    Hive.init(tempDir.path);
    keyStore = InMemorySecureKeyStore();
    proCache = ProCacheService(keyStore: keyStore);
    storage = StorageService(
      keyStore: keyStore,
      hive: Hive,
      useEncryption: false,
    );
    await storage.initialize();
    repo = StreakRepository(openBox: storage.openSecure);

    // Seed prefs & secure boxes
    final prefs = await storage.openPrefs();
    await prefs.put('app_theme_mode', 'light');
    await prefs.put('app_locale', 'en');
    await prefs.put('disclaimer_accepted', true);
    await prefs.put('onboarding_completed', true);

    final secure = await storage.openSecure();
    await secure.put('fitstreak_data', {'xp': 120});
    await secure.put('fitstreak_data_backup', {'xp': 100});
    await secure.put('fitstreak_data_prev_owner', {'xp': 50});
    await secure.put('owner_uid', 'uid-1');
    await secure.put('pending_sync_ops', [
      {'op_id': 'op-1'},
    ]);
    await secure.put('recent_workout_efforts', ['easy', 'hard']);

    await proCache.write(
      isPro: true,
      uid: 'uid-1',
      storeChannel: 'rustore',
    );
  });

  tearDown(() async {
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Slice 3: AccountCleanupService & safe deleteAccount', () {
    test('deleteAccount is blocked offline without touching cloud or local data', () async {
      final gateway = FakeAuthGateway()
        ..user = const AuthUserInfo(
          uid: 'uid-1',
          email: 'a@b.com',
          isAnonymous: false,
          providerIds: ['password'],
        );
      var navCalled = false;
      final cleanup = AccountCleanupService(
        openSecureBox: storage.openSecure,
        openPrefsBox: storage.openPrefs,
        clearProCache: proCache.clear,
        onResetLocalState: ({required bool clearOwner}) =>
            repo.clearAll(clearOwner: clearOwner),
      );
      final service = AuthService(
        gateway: gateway,
        storeConfig: const StoreConfig(channel: 'rustore'),
        cleanupService: cleanup,
        isOnline: () async => false,
        onNavigateToOnboarding: () => navCalled = true,
      );

      final result = await service.deleteAccount(password: 'secret123');

      expect(result, DeleteAccountResult.offline);
      expect(gateway.deleteBatchCalls, 0);
      expect(gateway.deleteUserCalls, 0);
      expect(gateway.reauthEmailCalls, 0);
      expect(navCalled, isFalse);

      final secure = await storage.openSecure();
      expect(secure.get('fitstreak_data'), isNotNull);
      expect(secure.get('pending_sync_ops'), isNotEmpty);
      expect(proCache.preloadedIsPro, isTrue);
      gateway.dispose();
    });

    test('deleteAccount requires password re-auth for email users and rejects wrong password', () async {
      final gateway = FakeAuthGateway()
        ..user = const AuthUserInfo(
          uid: 'uid-1',
          email: 'a@b.com',
          isAnonymous: false,
          providerIds: ['password'],
        )
        ..nextReauthEmail = ReauthOutcome.invalidCredentials;
      final cleanup = AccountCleanupService(
        openSecureBox: storage.openSecure,
        openPrefsBox: storage.openPrefs,
        clearProCache: proCache.clear,
        onResetLocalState: ({required bool clearOwner}) =>
            repo.clearAll(clearOwner: clearOwner),
      );
      final service = AuthService(
        gateway: gateway,
        storeConfig: const StoreConfig(channel: 'rustore'),
        cleanupService: cleanup,
        isOnline: () async => true,
      );

      final missingPw = await service.deleteAccount();
      expect(missingPw, DeleteAccountResult.requiresRecentLogin);
      expect(gateway.deleteBatchCalls, 0);

      final wrongPw = await service.deleteAccount(password: 'wrong');
      expect(wrongPw, DeleteAccountResult.invalidCredentials);
      expect(gateway.reauthEmailCalls, 1);
      expect(gateway.deleteBatchCalls, 0);
      gateway.dispose();
    });

    test('full deleteAccount cycle: re-auth -> WriteBatch -> delete user -> cleanup (keep fitstreak_prefs, reset onboarding)', () async {
      final gateway = FakeAuthGateway()
        ..user = const AuthUserInfo(
          uid: 'uid-1',
          email: 'a@b.com',
          isAnonymous: false,
          providerIds: ['password'],
        );
      final sideEffects = <String>[];
      final cleanup = AccountCleanupService(
        openSecureBox: storage.openSecure,
        openPrefsBox: storage.openPrefs,
        clearProCache: () async {
          sideEffects.add('clearProCache');
          await proCache.clear();
        },
        onBillingLogout: () async => sideEffects.add('billingLogout'),
        onClearAvatar: () async => sideEffects.add('clearAvatar'),
        onResetWidget: () async => sideEffects.add('resetWidget'),
        onResetLocalState: ({required bool clearOwner}) async {
          sideEffects.add('resetLocalState:$clearOwner');
          await repo.clearAll(clearOwner: clearOwner);
        },
      );
      final service = AuthService(
        gateway: gateway,
        storeConfig: const StoreConfig(channel: 'rustore'),
        cleanupService: cleanup,
        isOnline: () async => true,
        onNavigateToOnboarding: () => sideEffects.add('navigateOnboarding'),
      );

      final result = await service.deleteAccount(password: 'validPass');

      expect(result, DeleteAccountResult.success);
      expect(gateway.events, [
        'reauthEmail',
        'deleteCloudDataBatch:uid-1',
        'deleteCurrentUser',
      ]);
      expect(sideEffects, containsAll([
        'clearProCache',
        'billingLogout',
        'clearAvatar',
        'resetWidget',
        'resetLocalState:true',
        'navigateOnboarding',
      ]));

      // Secure storage wiped
      final secure = await storage.openSecure();
      expect(secure.get('fitstreak_data'), isNull);
      expect(secure.get('fitstreak_data_backup'), isNull);
      expect(secure.get('fitstreak_data_prev_owner'), isNull);
      expect(secure.get('owner_uid'), isNull);
      expect(secure.get('pending_sync_ops'), isNull);
      expect(secure.get('recent_workout_efforts'), isNull);
      expect(
        await proCache.read(expectedUid: 'uid-1', expectedStoreChannel: 'rustore'),
        isNull,
      );

      // fitstreak_prefs preserved EXCEPT onboarding_completed reset to false
      final prefs = await storage.openPrefs();
      expect(prefs.get('app_theme_mode'), 'light');
      expect(prefs.get('app_locale'), 'en');
      expect(prefs.get('disclaimer_accepted'), isTrue);
      expect(prefs.get('onboarding_completed'), isFalse);
      gateway.dispose();
    });

    test('guest deleteAccount falls back to signOut if Firebase throws requires-recent-login after cloud batch delete', () async {
      final gateway = FakeAuthGateway()
        ..user = const AuthUserInfo(uid: 'guest-uid-1', isAnonymous: true)
        ..nextDeleteUser = DeleteAccountResult.requiresRecentLogin;
      var navCalled = false;
      final cleanup = AccountCleanupService(
        openSecureBox: storage.openSecure,
        openPrefsBox: storage.openPrefs,
        clearProCache: proCache.clear,
        onResetLocalState: ({required bool clearOwner}) =>
            repo.clearAll(clearOwner: clearOwner),
      );
      final service = AuthService(
        gateway: gateway,
        storeConfig: const StoreConfig(channel: 'rustore'),
        cleanupService: cleanup,
        isOnline: () async => true,
        onNavigateToOnboarding: () => navCalled = true,
      );

      final res = await service.deleteAccount();

      expect(res, DeleteAccountResult.success);
      expect(gateway.events, [
        'deleteCloudDataBatch:guest-uid-1',
        'deleteCurrentUser',
        'signOut',
      ]);
      expect(navCalled, isTrue);
      final prefs = await storage.openPrefs();
      expect(prefs.get('onboarding_completed'), isFalse);
      gateway.dispose();
    });

    test('normal signOut cleans secure data and pro cache but preserves onboarding_completed & prefs', () async {
      final gateway = FakeAuthGateway()
        ..user = const AuthUserInfo(
          uid: 'uid-1',
          email: 'a@b.com',
          isAnonymous: false,
          providerIds: ['password'],
        );
      var flushed = false;
      var navCalled = false;
      final cleanup = AccountCleanupService(
        openSecureBox: storage.openSecure,
        openPrefsBox: storage.openPrefs,
        clearProCache: proCache.clear,
        onResetLocalState: ({required bool clearOwner}) =>
            repo.clearAll(clearOwner: clearOwner),
      );
      final service = AuthService(
        gateway: gateway,
        storeConfig: const StoreConfig(channel: 'rustore'),
        cleanupService: cleanup,
        onFlushCloud: () async => flushed = true,
        onNavigateToOnboarding: () => navCalled = true,
      );

      await service.signOut();

      expect(flushed, isTrue);
      expect(gateway.signOutCalls, 1);
      expect(navCalled, isFalse);

      final secure = await storage.openSecure();
      expect(secure.get('fitstreak_data'), isNull);
      expect(secure.get('pending_sync_ops'), isNull);
      final prefs = await storage.openPrefs();
      expect(prefs.get('onboarding_completed'), isTrue);
      expect(prefs.get('app_theme_mode'), 'light');
      gateway.dispose();
    });

    test('Google deleteAccount stops cleanly if re-auth is cancelled', () async {
      final gateway = FakeAuthGateway()
        ..user = const AuthUserInfo(
          uid: 'google-1',
          email: 'g@b.com',
          isAnonymous: false,
          providerIds: ['google.com'],
        )
        ..nextReauthGoogle = ReauthOutcome.cancelled;
      final cleanup = AccountCleanupService(
        openSecureBox: storage.openSecure,
        openPrefsBox: storage.openPrefs,
        clearProCache: proCache.clear,
        onResetLocalState: ({required bool clearOwner}) =>
            repo.clearAll(clearOwner: clearOwner),
      );
      final service = AuthService(
        gateway: gateway,
        storeConfig: const StoreConfig(channel: 'google_play'),
        cleanupService: cleanup,
        isOnline: () async => true,
      );

      final res = await service.deleteAccount();

      expect(res, DeleteAccountResult.cancelled);
      expect(gateway.deleteBatchCalls, 0);
      expect(gateway.deleteUserCalls, 0);
      expect(gateway.disconnectGoogleCalls, 0);
      gateway.dispose();
    });
  });
}
