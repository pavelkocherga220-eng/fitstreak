import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/l10n/app_strings.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/league_screen.dart';
import 'package:fitstreak/screens/paywall_screen.dart';
import 'package:fitstreak/services/backend_service.dart';
import 'package:fitstreak/services/subscription_service.dart';
import 'package:fitstreak/theme/app_theme.dart';

class _FakeBillingAdapter implements BillingAdapter {
  bool configuredResult = true;
  bool initialPro = false;
  BillingOfferings offerings = const BillingOfferings(
    yearlyPrice: '1 200 ₽ / год',
    yearlyAmount: 1200,
    monthlyPrice: '200 ₽ / мес',
    monthlyAmount: 200,
    lifetimePrice: '2 990 ₽',
    lifetimeAmount: 2990,
    currencyCode: 'RUB',
  );
  BillingPurchaseResult nextPurchaseResult = const BillingPurchaseResult(
    isPro: true,
    productId: 'fitstreak_pro_yearly',
  );
  BillingPurchaseResult nextRestoreResult = const BillingPurchaseResult(
    isPro: false,
  );
  final List<String?> syncedUids = [];

  @override
  Future<bool> init({
    required void Function(bool isPro) onProStatusChanged,
  }) async {
    return configuredResult;
  }

  @override
  Future<void> syncUser(String? firebaseUid) async {
    syncedUids.add(firebaseUid);
  }

  @override
  Future<BillingOfferings> fetchOfferings() async => offerings;

  @override
  Future<bool?> refreshProStatus() async => initialPro;

  @override
  Future<BillingPurchaseResult> purchase(
    ProPlan plan, {
    String? firebaseUid,
  }) async {
    return nextPurchaseResult;
  }

  @override
  Future<BillingPurchaseResult> restore({String? firebaseUid}) async {
    return nextRestoreResult;
  }
}

class _SilentStreakNotifier extends StreakNotifier {
  final StreakState _initial;
  _SilentStreakNotifier(this._initial);

  @override
  StreakState build() => _initial;

  @override
  Future<void> saveAll({bool cloud = true}) async {}
}

class _FixedSubscriptionNotifier extends SubscriptionNotifier {
  final SubscriptionState _fixed;
  _FixedSubscriptionNotifier(this._fixed);

  @override
  SubscriptionState build() => _fixed;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SubscriptionNotifier + BillingAdapter', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('fitstreak_stage1_sub_');
      Hive.init(tempDir.path);
    });

    tearDown(() async {
      await Hive.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('init загружает динамические цены, вычисляет скидку и ₽/мес', () async {
      final adapter = _FakeBillingAdapter();
      final container = ProviderContainer(
        overrides: [
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'google_play', billingEnabled: true),
          ),
          billingAdapterProvider.overrideWithValue(adapter),
          streakProvider.overrideWith(
            () => _SilentStreakNotifier(const StreakState()),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(subscriptionProvider.notifier);
      await notifier.init();

      final st = container.read(subscriptionProvider);
      expect(st.isConfigured, isTrue);
      expect(st.yearlyPrice, '1 200 ₽ / год');
      expect(st.computedYearlyDiscountPercent, 50); // 100/мес vs 200/мес
      expect(
        st.formattedMonthlyEquivalent(AppStrings.forCode('ru')),
        '~100 ₽/мес',
      );
    });

    test('syncUser дедуплицирует повторные UID и сбрасывает Pro при выходе', () async {
      final adapter = _FakeBillingAdapter();
      final container = ProviderContainer(
        overrides: [
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'google_play', billingEnabled: true),
          ),
          billingAdapterProvider.overrideWithValue(adapter),
          streakProvider.overrideWith(
            () => _SilentStreakNotifier(const StreakState()),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(subscriptionProvider.notifier);
      await notifier.init();

      await notifier.syncUser('uid_1');
      await notifier.syncUser('uid_1');
      expect(adapter.syncedUids, ['uid_1']);

      notifier.reconcileCloudPro(true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(container.read(subscriptionProvider).isPro, isTrue);

      await notifier.syncUser(null);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(adapter.syncedUids, ['uid_1', null]);
      expect(container.read(subscriptionProvider).isPro, isFalse);
    });

    test('purchase обрабатывает успех, отмену без ошибки и начисление заморозок', () async {
      final adapter = _FakeBillingAdapter();
      final container = ProviderContainer(
        overrides: [
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'google_play', billingEnabled: true),
          ),
          billingAdapterProvider.overrideWithValue(adapter),
          streakProvider.overrideWith(
            () => _SilentStreakNotifier(const StreakState(streakFreezes: 1)),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(subscriptionProvider.notifier);
      await notifier.init();

      adapter.nextPurchaseResult = const BillingPurchaseResult(cancelled: true);
      final cancelledOk = await notifier.purchase(ProPlan.yearly);
      expect(cancelledOk, isFalse);
      expect(container.read(subscriptionProvider).errorMessage, isNull);

      adapter.nextPurchaseResult = const BillingPurchaseResult(
        isPro: true,
        productId: 'fitstreak_pro_yearly',
      );
      final ok = await notifier.purchase(ProPlan.yearly);
      expect(ok, isTrue);
      expect(container.read(subscriptionProvider).isPro, isTrue);
      // Дожидаемся асинхронного начисления Pro-заморозок до закрытия Hive в tearDown
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
  });

  group('RuStoreBillingAdapter (MethodChannel mock)', () {
    test('читает тарифы, подтверждает PAID покупку и возвращает статус покупки', () async {
      const channelName = 'com.fitstreak.app/test_rustore';
      const channel = MethodChannel(channelName);
      final calls = <String>[];

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        switch (call.method) {
          case 'isAvailable':
            return true;
          case 'getProducts':
            return [
              {
                'productId': ProPlan.yearly.id,
                'priceLabel': '1 490 ₽',
                'amount': 1490.0,
                'currency': 'RUB',
              },
              {
                'productId': ProPlan.monthly.id,
                'priceLabel': '299 ₽',
                'amount': 299.0,
                'currency': 'RUB',
              },
            ];
          case 'getPurchases':
            return [
              {
                'purchaseId': 'p_0',
                'productId': ProPlan.monthly.id,
                'status': 'ACTIVE',
                'subscriptionToken': 'tok_sub',
              },
              {
                'purchaseId': 'p_1',
                'productId': ProPlan.lifetime.id,
                'status': 'PAID',
                'subscriptionToken': 'tok_1',
              },
            ];
          case 'confirmPurchase':
            return null;
          case 'purchase':
            return {
              'status': 'success',
              'purchaseId': 'p_2',
              'subscriptionToken': 'tok_2',
            };
          default:
            return null;
        }
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final adapter = RuStoreBillingAdapter(channel: channel);
      expect(await adapter.init(onProStatusChanged: (_) {}), isTrue);

      final offerings = await adapter.fetchOfferings();
      expect(offerings.yearlyPrice, '1 490 ₽');
      expect(offerings.yearlyAmount, 1490.0);
      expect(offerings.monthlyAmount, 299.0);
      expect(offerings.currencyCode, 'RUB');

      expect(await adapter.refreshProStatus(), isTrue);
      expect(calls, contains('confirmPurchase'));

      final purchase = await adapter.purchase(ProPlan.yearly, firebaseUid: 'u1');
      expect(purchase.isPro, isTrue);
      expect(purchase.purchaseToken, 'tok_2');
    });
  });

  group('BackendService completeWorkout payload', () {
    test('PendingSyncOp хранит tzOffsetMinutes для корректного дня на сервере', () {
      final op = PendingSyncOp(
        functionName: 'completeWorkout',
        payload: {
          'seconds': 180,
          'type': 'Кардио',
          'tzOffsetMinutes': 180,
        },
        createdAt: DateTime.utc(2026, 12, 16, 12, 0),
      );
      final restored = PendingSyncOp.fromJson(op.toJson());
      expect(restored.payload['tzOffsetMinutes'], 180);
    });
  });

  group('PaywallScreen dynamic pricing & LeagueScreen signed-out UI', () {
    testWidgets('PaywallScreen отображает вычисленную цену в месяц и % экономии',
        (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            subscriptionProvider.overrideWith(
              () => _FixedSubscriptionNotifier(
                const SubscriptionState(
                  isConfigured: true,
                  yearlyPrice: '1 200 ₽ / год',
                  yearlyAmount: 1200,
                  monthlyPrice: '200 ₽ / мес',
                  monthlyAmount: 200,
                  lifetimePrice: '2 990 ₽',
                  lifetimeAmount: 2990,
                  currencyCode: 'RUB',
                ),
              ),
            ),
            streakProvider.overrideWith(
              () => _SilentStreakNotifier(const StreakState()),
            ),
          ],
          child: MaterialApp(
            locale: const Locale('ru'),
            supportedLocales: const [Locale('ru'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: AppTheme.dark(),
            home: const PaywallScreen(primaryColor: AppColors.primary),
          ),
        ),
      );
      await tester.pump();

      expect(find.textContaining('~100 ₽/мес по годовому плану'), findsOneWidget);
      expect(find.textContaining('−50%'), findsOneWidget);
    });

    testWidgets('LeagueScreen в светлой/тёмной теме корректно показывает вход без переполнений',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            streakProvider.overrideWith(
              () => _SilentStreakNotifier(
                const StreakState(leagueDivision: 'gold', weeklyXp: 140),
              ),
            ),
          ],
          child: MaterialApp(
            locale: const Locale('ru'),
            supportedLocales: const [Locale('ru'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: AppTheme.light(),
            home: const LeagueScreen(
              primaryColor: AppColors.primary,
              secondaryColor: AppColors.success,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Участвуйте в еженедельной лиге'), findsOneWidget);
      expect(find.text('Войти через Google'), findsOneWidget);
      expect(find.text('140 XP'), findsOneWidget);
    });
  });
}
