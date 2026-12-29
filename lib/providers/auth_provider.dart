import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/store_config.dart';
import '../l10n/app_strings.dart';
import '../models/streak_state.dart';
import '../services/account_cleanup_service.dart';
import '../services/auth_service.dart';
import '../services/avatar_service.dart';
import '../services/firebase_auth_gateway.dart';
import '../services/home_widget_sync_service.dart';
import '../services/storage_service.dart';
import '../services/streak_repository.dart';
import '../services/subscription_service.dart';
import 'streak_provider.dart';

/// Injectable auth gateway seam (override in tests with a fake gateway).
final authGatewayProvider = Provider<AuthGateway>(
  (ref) => FirebaseAuthGateway(),
);

/// Dormant Custom Token slot reserved for future VK ID backend integration (Blaze).
final vkIdAuthSlotProvider = Provider<CustomTokenAuthSlot>(
  (ref) => const VkIdAuthSlotStub(),
);

/// Incremented after `deleteAccount` completes so `FitStreakApp` returns to onboarding.
final onboardingResetSignalProvider = StateProvider<int>((ref) => 0);

/// Unified local cleanup service executed on sign-out and `deleteAccount`.
final accountCleanupServiceProvider = Provider<AccountCleanupService>((ref) {
  final storage = ref.read(storageServiceProvider);
  return AccountCleanupService(
    openSecureBox: storage.openSecure,
    openPrefsBox: storage.openPrefs,
    clearProCache: () => ref.read(subscriptionProvider.notifier).clearProCache(),
    onBillingLogout: () async {
      await ref.read(billingAdapterProvider)?.syncUser(null);
    },
    onClearAvatar: () => ref.read(userAvatarProvider.notifier).clearLocal(),
    onResetWidget: () async {
      final loc = ref.read(localeProvider);
      final localeCode =
          loc?.languageCode ?? PlatformDispatcher.instance.locale.languageCode;
      await ref.read(homeWidgetSyncServiceProvider).sync(
            const StreakState(),
            localeCode: localeCode,
            force: true,
          );
    },
    onResetLocalState: ({required bool clearOwner}) =>
        ref.read(streakProvider.notifier).resetLocalData(clearOwner: clearOwner),
  );
});

/// Thin Riverpod provider for [AuthService].
final authServiceProvider = Provider<AuthService>((ref) {
  final gateway = ref.watch(authGatewayProvider);
  final storeConfig = ref.watch(storeConfigProvider);
  final vkIdSlot = ref.watch(vkIdAuthSlotProvider);
  final cleanup = ref.watch(accountCleanupServiceProvider);
  return AuthService(
    gateway: gateway,
    storeConfig: storeConfig,
    vkIdSlot: vkIdSlot,
    cleanupService: cleanup,
    onSavePrevOwnerBackup: () =>
        ref.read(streakRepositoryProvider).writePrevOwnerBackup(),
    onClearProCache: () =>
        ref.read(subscriptionProvider.notifier).clearProCache(),
    onLoadFromCloud: () => ref.read(streakProvider.notifier).loadFromCloud(),
    onFlushCloud: () => ref.read(streakProvider.notifier).flushCloud(),
    onNavigateToOnboarding: () {
      ref.read(onboardingResetSignalProvider.notifier).state++;
    },
  );
});

/// Broadcast stream of the current [AuthUserInfo] (null when signed out).
final authUserStreamProvider = StreamProvider<AuthUserInfo?>(
  (ref) => ref.watch(authServiceProvider).userStream,
);
