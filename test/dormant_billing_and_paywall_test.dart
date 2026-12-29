import 'dart:io';

import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/models/app_theme.dart';
import 'package:fitstreak/models/course.dart';
import 'package:fitstreak/models/custom_interval.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/workout_lesson.dart';
import 'package:fitstreak/providers/course_provider.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/providers/theme_provider.dart';
import 'package:fitstreak/screens/home_screen.dart';
import 'package:fitstreak/screens/path_screen.dart';
import 'package:fitstreak/screens/paywall_screen.dart';
import 'package:fitstreak/screens/profile_screen.dart';
import 'package:fitstreak/services/paywall_helper.dart';
import 'package:fitstreak/services/paywall_navigator.dart';
import 'package:fitstreak/services/pro_cache_service.dart';
import 'package:fitstreak/services/storage_service.dart';
import 'package:fitstreak/services/streak_repository.dart';
import 'package:fitstreak/services/subscription_service.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'helpers/in_memory_secure_key_store.dart';

class _SpyBillingAdapter implements BillingAdapter {
  bool initCalled = false;
  int purchaseCalls = 0;
  int restoreCalls = 0;
  BillingOfferings offerings;
  BillingPurchaseResult purchaseResult = const BillingPurchaseResult(isPro: true);

  _SpyBillingAdapter({
    this.offerings = const BillingOfferings(),
  });

  @override
  Future<bool> init({required void Function(bool isPro) onProStatusChanged}) async {
    initCalled = true;
    return true;
  }

  @override
  Future<void> syncUser(String? firebaseUid) async {}

  @override
  Future<BillingOfferings> fetchOfferings() async => offerings;

  @override
  Future<bool?> refreshProStatus() async => null;

  @override
  Future<BillingPurchaseResult> purchase(ProPlan plan, {String? firebaseUid}) async {
    purchaseCalls++;
    return purchaseResult;
  }

  @override
  Future<BillingPurchaseResult> restore({String? firebaseUid}) async {
    restoreCalls++;
    return const BillingPurchaseResult(isPro: false);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('hasProAccessProvider (strict split from subscription.isPro)', () {
    test('BILLING_ENABLED=false открывает доступ, но subscription.isPro остаётся false', () {
      final container = ProviderContainer(
        overrides: [
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'rustore', billingEnabled: false),
          ),
          preloadedProStatusProvider.overrideWithValue(false),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(subscriptionProvider).isPro, isFalse);
      expect(container.read(hasProAccessProvider), isTrue);
    });

    test('BILLING_ENABLED=true возвращает реальный статус subscription.isPro', () {
      final freeContainer = ProviderContainer(
        overrides: [
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'rustore', billingEnabled: true),
          ),
          preloadedProStatusProvider.overrideWithValue(false),
        ],
      );
      addTearDown(freeContainer.dispose);
      expect(freeContainer.read(subscriptionProvider).isPro, isFalse);
      expect(freeContainer.read(hasProAccessProvider), isFalse);

      final proContainer = ProviderContainer(
        overrides: [
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'rustore', billingEnabled: true),
          ),
          preloadedProStatusProvider.overrideWithValue(true),
        ],
      );
      addTearDown(proContainer.dispose);
      expect(proContainer.read(subscriptionProvider).isPro, isTrue);
      expect(proContainer.read(hasProAccessProvider), isTrue);
    });
  });

  group('SubscriptionNotifier dormant & missing-offerings guards', () {
    test('при BILLING_ENABLED=false init/purchase/restore не трогают адаптер', () async {
      final adapter = _SpyBillingAdapter(
        offerings: const BillingOfferings(
          yearlyPrice: '1 690 ₽ / год',
          yearlyAmount: 1690,
        ),
      );
      final container = ProviderContainer(
        overrides: [
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'rustore', billingEnabled: false),
          ),
          billingAdapterProvider.overrideWithValue(adapter),
          proCacheServiceProvider.overrideWithValue(
            ProCacheService(keyStore: InMemorySecureKeyStore()),
          ),
          preloadedProStatusProvider.overrideWithValue(false),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(subscriptionProvider.notifier);
      await notifier.init();
      expect(adapter.initCalled, isFalse);
      expect(container.read(subscriptionProvider).isConfigured, isFalse);

      expect(await notifier.purchase(ProPlan.yearly), isFalse);
      expect(adapter.purchaseCalls, 0);

      expect(await notifier.restorePurchases(), isFalse);
      expect(adapter.restoreCalls, 0);
    });

    test('при BILLING_ENABLED=true запрещает покупку без реальных оферт стора', () async {
      final adapter = _SpyBillingAdapter(
        offerings: const BillingOfferings(), // empty offerings
      );
      final container = ProviderContainer(
        overrides: [
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'rustore', billingEnabled: true),
          ),
          billingAdapterProvider.overrideWithValue(adapter),
          proCacheServiceProvider.overrideWithValue(
            ProCacheService(keyStore: InMemorySecureKeyStore()),
          ),
          preloadedProStatusProvider.overrideWithValue(false),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(subscriptionProvider.notifier);
      await notifier.init();
      expect(adapter.initCalled, isTrue);
      expect(container.read(subscriptionProvider).hasOfferingsFor(ProPlan.yearly), isFalse);

      final ok = await notifier.purchase(ProPlan.yearly);
      expect(ok, isFalse);
      expect(adapter.purchaseCalls, 0);
      expect(container.read(subscriptionProvider).errorMessage, isNotNull);
    });

    test('при BILLING_ENABLED=true разрешает покупку, когда оферта для плана загружена', () async {
      final tempDir = await Directory.systemTemp.createTemp('fitstreak_t33_buy_');
      Hive.init(tempDir.path);
      final box = await Hive.openBox<dynamic>('t33_buy');
      addTearDown(() async {
        await Hive.close();
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final adapter = _SpyBillingAdapter(
        offerings: const BillingOfferings(
          yearlyPrice: '1 490 ₽ / год',
          yearlyAmount: 1490,
          monthlyPrice: '249 ₽ / мес',
          monthlyAmount: 249,
          currencyCode: 'RUB',
        ),
      );
      final container = ProviderContainer(
        overrides: [
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'rustore', billingEnabled: true),
          ),
          billingAdapterProvider.overrideWithValue(adapter),
          proCacheServiceProvider.overrideWithValue(
            ProCacheService(keyStore: InMemorySecureKeyStore()),
          ),
          preloadedProStatusProvider.overrideWithValue(false),
          streakRepositoryProvider.overrideWithValue(
            StreakRepository(openBox: () async => box),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(subscriptionProvider.notifier);
      await notifier.init();
      expect(container.read(subscriptionProvider).hasOfferingsFor(ProPlan.yearly), isTrue);
      expect(container.read(subscriptionProvider).hasOfferingsFor(ProPlan.lifetime), isFalse);

      expect(await notifier.purchase(ProPlan.lifetime), isFalse);
      expect(adapter.purchaseCalls, 0);

      expect(await notifier.purchase(ProPlan.yearly), isTrue);
      expect(adapter.purchaseCalls, 1);
      expect(container.read(subscriptionProvider).isPro, isTrue);
      await container.read(streakProvider.notifier).ready;
      // Allow background _syncProPerks unawaited Hive writes to finish before tearDown.
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });

    test('на appGallery с BILLING_ENABLED=true безопасно деградирует без адаптера', () async {
      final container = ProviderContainer(
        overrides: [
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'appGallery', billingEnabled: true),
          ),
          proCacheServiceProvider.overrideWithValue(
            ProCacheService(keyStore: InMemorySecureKeyStore()),
          ),
          preloadedProStatusProvider.overrideWithValue(false),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(billingAdapterProvider), isNull);
      final notifier = container.read(subscriptionProvider.notifier);
      await notifier.init();
      expect(await notifier.purchase(ProPlan.yearly), isFalse);
      expect(container.read(subscriptionProvider).errorMessage, isNotNull);
    });
  });

  group('Monthly Pro freezes gate (billingEnabled && isPro, cap 4)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('fitstreak_t33_');
      Hive.init(tempDir.path);
    });

    tearDown(() async {
      await Hive.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    Future<Box<dynamic>> openTestBox(String name) => Hive.openBox<dynamic>(name);

    test('не начисляет +2 заморозки при BILLING_ENABLED=false', () async {
      final box = await openTestBox('t33_dormant');
      await box.put(
        StreakRepository.stateKey,
        const StreakState(streakFreezes: 0).toJson(),
      );
      final container = ProviderContainer(
        overrides: [
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'rustore', billingEnabled: false),
          ),
          preloadedProStatusProvider.overrideWithValue(false),
          streakRepositoryProvider.overrideWithValue(
            StreakRepository(openBox: () async => box),
          ),
        ],
      );
      addTearDown(container.dispose);

      final granted = await container
          .read(streakProvider.notifier)
          .grantMonthlyProFreezesIfNeeded(now: DateTime(2026, 12, 15));
      await container.read(streakProvider.notifier).ready;
      expect(granted, isFalse);
      expect(container.read(streakProvider).streakFreezes, 0);
    });

    test('не начисляет +2 заморозки при BILLING_ENABLED=true и isPro=false', () async {
      final box = await openTestBox('t33_free');
      await box.put(
        StreakRepository.stateKey,
        const StreakState(streakFreezes: 1).toJson(),
      );
      final container = ProviderContainer(
        overrides: [
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'rustore', billingEnabled: true),
          ),
          preloadedProStatusProvider.overrideWithValue(false),
          streakRepositoryProvider.overrideWithValue(
            StreakRepository(openBox: () async => box),
          ),
        ],
      );
      addTearDown(container.dispose);

      final granted = await container
          .read(streakProvider.notifier)
          .grantMonthlyProFreezesIfNeeded(now: DateTime(2026, 12, 15));
      await container.read(streakProvider.notifier).ready;
      expect(granted, isFalse);
      expect(container.read(streakProvider).streakFreezes, 1);
    });

    test('начисляет +2 заморозки до капа 4 при BILLING_ENABLED=true и isPro=true', () async {
      final box = await openTestBox('t33_pro_cap');
      await box.put(
        StreakRepository.stateKey,
        const StreakState(streakFreezes: 3).toJson(),
      );
      final container = ProviderContainer(
        overrides: [
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'rustore', billingEnabled: true),
          ),
          preloadedProStatusProvider.overrideWithValue(true),
          streakRepositoryProvider.overrideWithValue(
            StreakRepository(openBox: () async => box),
          ),
        ],
      );
      addTearDown(container.dispose);

      final granted = await container
          .read(streakProvider.notifier)
          .grantMonthlyProFreezesIfNeeded(now: DateTime(2026, 12, 15));
      expect(granted, isTrue);
      expect(container.read(streakProvider).streakFreezes, 4);

      // Повторный вызов в том же месяце не начисляет повторно.
      final grantedAgain = await container
          .read(streakProvider.notifier)
          .grantMonthlyProFreezesIfNeeded(now: DateTime(2026, 12, 20));
      expect(grantedAgain, isFalse);
      expect(container.read(streakProvider).streakFreezes, 4);
    });

    test('не уменьшает legacy-баланс заморозок >= 4', () async {
      final box = await openTestBox('t33_pro_legacy');
      await box.put(
        StreakRepository.stateKey,
        const StreakState(streakFreezes: 6).toJson(),
      );
      final container = ProviderContainer(
        overrides: [
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'rustore', billingEnabled: true),
          ),
          preloadedProStatusProvider.overrideWithValue(true),
          streakRepositoryProvider.overrideWithValue(
            StreakRepository(openBox: () async => box),
          ),
        ],
      );
      addTearDown(container.dispose);

      final granted = await container
          .read(streakProvider.notifier)
          .grantMonthlyProFreezesIfNeeded(now: DateTime(2026, 12, 15));
      expect(granted, isFalse);
      expect(container.read(streakProvider).streakFreezes, 6);
    });
  });

  group('maybeShowPostFirstWorkoutPaywall prefs guard', () {
    late Directory tempDir;
    late Box<dynamic> prefsBox;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('fitstreak_t33_pfw_');
      Hive.init(tempDir.path);
      StorageService.setInstanceForTesting(
        StorageService(
          keyStore: InMemorySecureKeyStore(),
          useEncryption: false,
        ),
      );
      prefsBox = await StorageService.openPrefsBox();
    });

    tearDown(() async {
      StorageService.resetInstanceForTesting();
      await Hive.close();
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    testWidgets('не записывает intro_paywall_shown_v1 при BILLING_ENABLED=false', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storeConfigProvider.overrideWithValue(
              const StoreConfig(channel: 'rustore', billingEnabled: false),
            ),
            subscriptionProvider.overrideWith(
              () => _StaticSubNotifier(const SubscriptionState(isPro: false)),
            ),
            streakProvider.overrideWith(
              () => _StaticStreakNotifier(
                const StreakState(totalWorkoutsCompleted: 1),
              ),
            ),
          ],
          child: MaterialApp(
            locale: const Locale('ru'),
            home: Consumer(
              builder: (context, ref, _) => ElevatedButton(
                onPressed: () => maybeShowPostFirstWorkoutPaywall(context, ref),
                child: const Text('trigger_pfw'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('trigger_pfw'));
      await tester.pumpAndSettle();

      expect(find.byType(PaywallScreen), findsNothing);
      expect(prefsBox.get('intro_paywall_shown_v1'), isNull);
    });
  });

  group('PaywallNavigator (all 11 triggers) & honest PaywallScreen matrix', () {
    Widget wrapWithStore({
      required StoreConfig config,
      required Widget home,
      SubscriptionState? subState,
    }) {
      return ProviderScope(
        overrides: [
          storeConfigProvider.overrideWithValue(config),
          if (subState != null)
            subscriptionProvider.overrideWith(() => _StaticSubNotifier(subState)),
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
          home: home,
        ),
      );
    }

    test('enum PaywallTrigger содержит ровно все 11 точек входа', () {
      expect(PaywallTrigger.values.length, 11);
      expect(
        PaywallTrigger.values.map((t) => t.analyticsName).toSet(),
        containsAll([
          'general',
          'post_first_workout',
          'locked_course_day',
          'post_pro_day1',
          'custom_circuit_limit',
          'profile_banner',
          'home_banner',
          'smart_coach',
          'advanced_analytics',
          'pro_personalization',
          'streak_repair_offer',
        ]),
      );
    });

    testWidgets('при BILLING_ENABLED=false PaywallNavigator ничего не открывает для всех 11 триггеров', (tester) async {
      final results = <bool>[];
      await tester.pumpWidget(
        wrapWithStore(
          config: const StoreConfig(channel: 'rustore', billingEnabled: false),
          home: Consumer(
            builder: (context, ref, _) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  for (final trigger in PaywallTrigger.values) {
                    final opened = await PaywallNavigator.open(
                      context,
                      ref,
                      trigger: trigger,
                      courseTitle: 'Здоровая спина',
                    );
                    results.add(opened);
                  }
                },
                child: const Text('open_all'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open_all'));
      await tester.pumpAndSettle();

      expect(results, hasLength(11));
      expect(results.every((r) => r == false), isTrue);
      expect(find.byType(PaywallScreen), findsNothing);
    });

    testWidgets('при BILLING_ENABLED=true PaywallNavigator открывает все 11 триггеров с контекстными заголовками', (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final trigger in PaywallTrigger.values) {
        await tester.pumpWidget(
          wrapWithStore(
            config: const StoreConfig(channel: 'rustore', billingEnabled: true),
            subState: const SubscriptionState(
              isConfigured: true,
              yearlyPrice: '1 690 ₽ / год',
              yearlyAmount: 1690,
              monthlyPrice: '299 ₽ / мес',
              monthlyAmount: 299,
              lifetimePrice: '3 490 ₽',
              lifetimeAmount: 3490,
              currencyCode: 'RUB',
            ),
            home: Consumer(
              builder: (context, ref, _) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => PaywallNavigator.open(
                    context,
                    ref,
                    trigger: trigger,
                    courseTitle: 'Здоровая спина',
                  ),
                  child: Text('open_${trigger.analyticsName}'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('open_${trigger.analyticsName}'));
        await tester.pumpAndSettle();
        expect(find.byType(PaywallScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
        // Check honest matrix: never promises leagues/basic stats as Pro-only.
        expect(find.text('Полная статистика и лиги'), findsNothing);
        expect(find.text('Никакой рекламы'), findsNothing);

        await tester.tap(find.byIcon(Icons.close_rounded));
        await tester.pumpAndSettle();
        expect(find.byType(PaywallScreen), findsNothing);
      }
    });

    testWidgets('без реальных оферт стора PaywallScreen не показывает fallback-цены и блокирует кнопку покупки', (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        wrapWithStore(
          config: const StoreConfig(channel: 'rustore', billingEnabled: true),
          subState: const SubscriptionState(isConfigured: true),
          home: const PaywallScreen(primaryColor: AppColors.primary),
        ),
      );
      await tester.pumpAndSettle();

      // No hardcoded fallback prices on live PaywallScreen.
      expect(find.textContaining('1 690 ₽'), findsNothing);
      expect(find.textContaining('299 ₽'), findsNothing);
      expect(find.textContaining('3 490 ₽'), findsNothing);
      expect(find.textContaining('141 ₽/мес'), findsNothing);
      expect(find.text('Полная статистика и лиги'), findsNothing);
      expect(find.text('Недоступно'), findsNWidgets(3));

      // Verify buy button is disabled (onPressed == null).
      final buttonFinder = find.ancestor(
        of: find.text('Попробовать 7 дней бесплатно'),
        matching: find.byWidgetPredicate((w) => w.runtimeType.toString() == 'Tactile3DButton'),
      );
      expect(buttonFinder, findsOneWidget);
      final dynamic buttonWidget = tester.widget(buttonFinder);
      expect(buttonWidget.onPressed, isNull);
    });

    testWidgets('PathScreen: hero Pro Day 2 открывается бесплатно при BILLING_ENABLED=false и шлёт lockedCourseDay+courseTitle при BILLING_ENABLED=true', (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const proCourse = Course(
        id: 'pro_back',
        title: 'Здоровая спина',
        description: 'Курс',
        level: 'basic',
        goalTag: 'back',
        isPro: true,
        lessons: [
          WorkoutLesson(
            id: 'pro_back_d1',
            title: 'День 1',
            subtitle: 'Старт',
            workoutType: 'mobility',
            xpReward: 50,
            steps: [LessonStep(exerciseId: 'ex1', workSeconds: 30)],
          ),
          WorkoutLesson(
            id: 'pro_back_d2',
            title: 'День 2',
            subtitle: 'Укрепление',
            workoutType: 'mobility',
            xpReward: 60,
            steps: [LessonStep(exerciseId: 'ex1', workSeconds: 30)],
          ),
        ],
      );
      const catalog = CourseCatalog(
        courses: [proCourse],
        exercises: {},
        emergencyLesson: WorkoutLesson(
          id: 'em',
          title: '2 мин',
          subtitle: 'Спасение',
          workoutType: 'mobility',
          xpReward: 20,
          steps: [],
        ),
      );
      const st = StreakState(
        activeCourseId: 'pro_back',
        completedLessonIds: {'pro_back_d1'},
      );

      // Mode 1: BILLING_ENABLED=false -> no Pro lock on hero CTA, no Paywall.
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('dormant_path'),
          overrides: [
            storeConfigProvider.overrideWithValue(
              const StoreConfig(channel: 'rustore', billingEnabled: false),
            ),
            subscriptionProvider.overrideWith(
              () => _StaticSubNotifier(const SubscriptionState(isPro: false)),
            ),
            streakProvider.overrideWith(() => _StaticStreakNotifier(st)),
            courseCatalogProvider.overrideWith((ref) async => catalog),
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
            home: const PathScreen(
              primaryColor: AppColors.primary,
              secondaryColor: AppColors.success,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Открыть с Pro'), findsNothing);
      expect(find.text('Начать урок'), findsOneWidget);

      // Mode 2: BILLING_ENABLED=true -> hero CTA opens PaywallScreen with lockedCourseDay + courseTitle.
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('billing_path'),
          overrides: [
            storeConfigProvider.overrideWithValue(
              const StoreConfig(channel: 'rustore', billingEnabled: true),
            ),
            subscriptionProvider.overrideWith(
              () => _StaticSubNotifier(const SubscriptionState(isPro: false)),
            ),
            streakProvider.overrideWith(() => _StaticStreakNotifier(st)),
            courseCatalogProvider.overrideWith((ref) async => catalog),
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
            home: const PathScreen(
              primaryColor: AppColors.primary,
              secondaryColor: AppColors.success,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Открыть с Pro'), findsOneWidget);
      await tester.tap(find.text('Открыть с Pro'));
      await tester.pumpAndSettle();

      expect(find.byType(PaywallScreen), findsOneWidget);
      expect(find.text('Открой курс «Здоровая спина»'), findsOneWidget);
    });

    testWidgets('ProfileScreen скрывает строку FitStreak Pro и бейдж при BILLING_ENABLED=false', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('dormant_profile'),
          overrides: [
            storeConfigProvider.overrideWithValue(
              const StoreConfig(channel: 'rustore', billingEnabled: false),
            ),
            subscriptionProvider.overrideWith(
              () => _StaticSubNotifier(const SubscriptionState(isPro: false)),
            ),
            streakProvider.overrideWith(
              () => _StaticStreakNotifier(const StreakState()),
            ),
            themeModeProvider.overrideWith((_) => _StaticThemeModeNotifier()),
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
            home: ProfileScreen(
              primaryColor: AppColors.primary,
              secondaryColor: AppColors.success,
              onExport: () {},
              onImport: () {},
              onTheme: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('FitStreak Pro'), findsNothing);
      expect(find.text('Базовый'), findsNothing);
    });

    testWidgets('Щадящая деградация конструктора кругов: на Free видны все 4 старых упражнения, удаление доступно, добавление 5-го ведёт в Paywall', (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const fourExercises = [
        CustomInterval(name: 'Присед', workSeconds: 30, restSeconds: 10),
        CustomInterval(name: 'Отжимания', workSeconds: 30, restSeconds: 10),
        CustomInterval(name: 'Планка', workSeconds: 30, restSeconds: 10),
        CustomInterval(name: 'Выпады', workSeconds: 30, restSeconds: 10),
      ];
      final st = const StreakState(customCircuit: fourExercises, customLaps: 12);

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('degraded_circuit'),
          overrides: [
            storeConfigProvider.overrideWithValue(
              const StoreConfig(channel: 'rustore', billingEnabled: true),
            ),
            subscriptionProvider.overrideWith(
              () => _StaticSubNotifier(const SubscriptionState(isPro: false)),
            ),
            streakProvider.overrideWith(() => _StaticStreakNotifier(st)),
            themeModeProvider.overrideWith((_) => _StaticThemeModeNotifier()),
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
            home: Scaffold(
              body: StreakHomeScreen(
                currentTheme: const AppThemeData(
                  name: 'Coral',
                  primary: AppColors.primary,
                  secondary: AppColors.success,
                  background: Color(0xFF0F1115),
                ),
                themes: const [
                  AppThemeData(
                    name: 'Coral',
                    primary: AppColors.primary,
                    secondary: AppColors.success,
                    background: Color(0xFF0F1115),
                  ),
                ],
                selectedThemeIndex: 0,
                onThemeChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to "Интервалы" -> open settings sheet -> pick "Свои раунды".
      await tester.tap(find.text('Интервалы'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Настроить интервалы'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Свои раунды'));
      await tester.pumpAndSettle();

      // Scroll inside the modal sheet to reveal all 4 exercises and the Add button.
      final sheetScrollable = find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      ).last;
      expect(tester.takeException(), isNull);
      expect(find.text('Присед'), findsOneWidget);
      expect(find.text('Отжимания'), findsOneWidget);
      expect(find.text('Планка'), findsOneWidget);
      expect(find.text('Выпады'), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline), findsNWidgets(4));

      // Adding a 5th exercise on Free opens PaywallScreen(customCircuitLimit).
      await tester.scrollUntilVisible(
        find.text('Добавить упражнение (PRO)'),
        200,
        scrollable: sheetScrollable,
      );
      await tester.tap(find.text('Добавить упражнение (PRO)'));
      await tester.pumpAndSettle();
      expect(find.byType(PaywallScreen), findsOneWidget);
      expect(find.text('Безлимитные свои круги'), findsOneWidget);
    });
  });
}

class _StaticSubNotifier extends SubscriptionNotifier {
  final SubscriptionState _state;
  _StaticSubNotifier(this._state);

  @override
  SubscriptionState build() => _state;
}

class _StaticStreakNotifier extends StreakNotifier {
  final StreakState _state;
  _StaticStreakNotifier(this._state);

  @override
  StreakState build() => _state;

  @override
  Future<void> saveAll({bool cloud = true}) async {}
}

class _StaticThemeModeNotifier extends ThemeModeNotifier {}
