import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import 'package:fitstreak/l10n/app_strings.dart';
import 'package:fitstreak/services/ad_service.dart';
import 'package:fitstreak/services/storage_service.dart';
import 'package:fitstreak/services/subscription_service.dart';

Package _makePackage(String id, PackageType type, String productId) {
  const ctx = PresentedOfferingContext('default', null, null);
  final product = StoreProduct(
    productId,
    'Desc',
    'Title',
    9.99,
    '\$9.99',
    'USD',
  );
  return Package(id, type, product, ctx);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('fitstreak_stage2_monet_');
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('SubscriptionService: offline Pro cache & syncUser guard', () {
    test('build() reads cached isPro=true synchronously when box is open',
        () async {
      final box = await StorageService.open();
      await box.put(SubscriptionNotifier.cachedProKey, true);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(subscriptionProvider).isPro, isTrue);
    });

    test('loadCachedProStatus() restores cached isPro=true when box opens later',
        () async {
      // Seed box then close it so build() runs while box is closed.
      final box = await StorageService.open();
      await box.put(SubscriptionNotifier.cachedProKey, true);
      await box.close();

      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(subscriptionProvider).isPro, isFalse);

      await container.read(subscriptionProvider.notifier).loadCachedProStatus();
      expect(container.read(subscriptionProvider).isPro, isTrue);
    });

    test('syncUser safely no-ops when SDK is not configured', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(subscriptionProvider.notifier);
      await notifier.syncUser('firebase_uid_123');
      await notifier.syncUser(null);

      expect(container.read(subscriptionProvider).isConfigured, isFalse);
      expect(container.read(subscriptionProvider).errorMessage, isNull);
    });
  });

  group('SubscriptionService: package selection, cancellation & discount badge',
      () {
    test('selectPackageForPlan does NOT fall back to availablePackages.first',
        () {
      final monthlyPkg = _makePackage(
        r'$rc_monthly',
        PackageType.monthly,
        'fitstreak_pro_monthly',
      );
      final offering = Offering(
        'default',
        'Default offering',
        const {},
        [monthlyPkg],
        monthly: monthlyPkg,
      );

      expect(
        SubscriptionNotifier.selectPackageForPlan(ProPlan.monthly, offering),
        equals(monthlyPkg),
      );
      expect(
        SubscriptionNotifier.selectPackageForPlan(ProPlan.yearly, offering),
        isNull,
      );
      expect(
        SubscriptionNotifier.selectPackageForPlan(ProPlan.lifetime, offering),
        isNull,
      );
    });

    test('isPurchaseCancelled detects purchaseCancelledError and ignores others',
        () {
      final cancelledEx = PlatformException(
        code: '${PurchasesErrorCode.purchaseCancelledError.index}',
      );
      final networkEx = PlatformException(
        code: '${PurchasesErrorCode.networkError.index}',
      );
      final nonNumericEx = PlatformException(code: 'UNEXPECTED');

      expect(SubscriptionNotifier.isPurchaseCancelled(cancelledEx), isTrue);
      expect(SubscriptionNotifier.isPurchaseCancelled(networkEx), isFalse);
      expect(SubscriptionNotifier.isPurchaseCancelled(nonNumericEx), isFalse);
      expect(
        SubscriptionNotifier.isPurchaseCancelled(Exception('other')),
        isFalse,
      );
    });

    test('yearly discount badge text is aligned between RU and EN', () {
      final ruBadge = ProPlan.yearly.localizedBadge(AppStrings.forCode('ru'));
      final enBadge = ProPlan.yearly.localizedBadge(AppStrings.forCode('en'));

      expect(ruBadge, contains('−53%'));
      expect(enBadge, contains('Save 53%'));
    });
  });

  group('AdService: release guard & load-only timeout', () {
    test('resolveAdUnitId returns null in release when prodId is empty', () {
      expect(
        AdService.resolveAdUnitId(isReleaseMode: true, prodId: ''),
        isNull,
      );
      expect(
        AdService.resolveAdUnitId(
          isReleaseMode: true,
          prodId: 'ca-app-pub-prod/999',
        ),
        equals('ca-app-pub-prod/999'),
      );
    });

    test('resolveAdUnitId keeps test ad unit ID when not in release mode', () {
      final debugId = AdService.resolveAdUnitId(
        isReleaseMode: false,
        isDebugMode: true,
        prodId: 'ca-app-pub-prod/999',
      );
      final profileFallbackId = AdService.resolveAdUnitId(
        isReleaseMode: false,
        isDebugMode: false,
        prodId: '',
      );

      expect(debugId, equals('ca-app-pub-3940256099942544/5224354917'));
      expect(
        profileFallbackId,
        equals('ca-app-pub-3940256099942544/5224354917'),
      );
    });

    test('loadWithTimeout returns ad on timely load and disposes late ads',
        () async {
      var disposedLate = false;
      final loaded = await AdService.loadWithTimeout<String>(
        startLoad: (onLoaded, _) async {
          onLoaded('ad_ok');
        },
        disposeAd: (_) {},
        timeout: const Duration(milliseconds: 50),
      );
      expect(loaded, equals('ad_ok'));

      late void Function(String) capturedOnLoaded;
      final timedOut = await AdService.loadWithTimeout<String>(
        startLoad: (onLoaded, _) async {
          capturedOnLoaded = onLoaded;
        },
        disposeAd: (_) {
          disposedLate = true;
        },
        timeout: const Duration(milliseconds: 20),
      );
      expect(timedOut, isNull);

      capturedOnLoaded('late_ad');
      expect(disposedLate, isTrue);
    });
  });
}
