import 'dart:io';

import 'package:flutter/material.dart';
import 'package:hive/hive.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/paywall_screen.dart';
import 'package:fitstreak/services/pro_cache_service.dart';
import 'package:fitstreak/services/storage_service.dart';
import 'package:fitstreak/services/subscription_service.dart';
import 'package:fitstreak/theme/app_theme.dart';

import 'helpers/in_memory_secure_key_store.dart';

class _TestCustomTypeNotifier extends StreakNotifier {
  final StreakState _initial;
  _TestCustomTypeNotifier(this._initial);

  @override
  StreakState build() => _initial;

  @override
  Future<void> saveAll({bool cloud = true}) async {}
}

void main() {
  group('SubscriptionState', () {
    test('по умолчанию isPro=false, copyWith обновляет поля и store prices', () {
      const s = SubscriptionState();
      expect(s.isPro, isFalse);
      expect(s.isLoading, isFalse);

      final pro = s.copyWith(
        isPro: true,
        isConfigured: true,
        yearlyPrice: '\$19.99',
        monthlyPrice: '\$3.99',
      );
      expect(pro.isPro, isTrue);
      expect(pro.isConfigured, isTrue);
      expect(pro.yearlyPrice, '\$19.99');
      expect(pro.monthlyPrice, '\$3.99');
    });
  });

  group('PaywallScreen RU + EN + Light/Dark', () {
    testWidgets('RU: показывает планы и переключает кнопку с годового на месячный',
        (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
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

      expect(find.text('FitStreak Pro'), findsOneWidget);
      expect(find.text('Попробовать 7 дней бесплатно'), findsOneWidget);

      await tester.tap(find.text('Месячный план'));
      await tester.pump();

      expect(find.text('Оформить FitStreak Pro'), findsOneWidget);

      await tester.tap(find.text('Навсегда'));
      await tester.pump();
      expect(find.text('Открыть навсегда'), findsOneWidget);
    });

    testWidgets('EN + Light theme: отображает английский Paywall без русских строк',
        (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: const [Locale('ru'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: AppTheme.light(),
            home: const PaywallScreen(primaryColor: AppColors.primary),
          ),
        ),
      );

      expect(find.text('FitStreak Pro'), findsOneWidget);
      expect(find.text('Try 7 days free'), findsOneWidget);
      expect(find.text('Restore'), findsOneWidget);
      expect(find.text('Annual Plan'), findsOneWidget);
      expect(find.text('Monthly Plan'), findsOneWidget);
      expect(find.textContaining('₽'), findsNothing);

      await tester.tap(find.text('Monthly Plan'));
      await tester.pump();

      expect(find.text('Subscribe to FitStreak Pro'), findsOneWidget);

      await tester.tap(find.text('Lifetime'));
      await tester.pump();
      expect(find.text('Unlock Lifetime Access'), findsOneWidget);
    });
  });

  group('removeCustomWorkoutType', () {
    test('удаляет кастомный тип и откатывает выбранный тип на дефолтный', () {
      final container = ProviderContainer(
        overrides: [
          streakProvider.overrideWith(
            () => _TestCustomTypeNotifier(
              const StreakState(
                selectedWorkoutType: 'Пилатес',
                customWorkoutTypes: {'Пилатес'},
                workoutTypeCounts: {'Пилатес': 0},
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(streakProvider.notifier).removeCustomWorkoutType('Пилатес');
      final st = container.read(streakProvider);
      expect(st.customWorkoutTypes.contains('Пилатес'), isFalse);
      expect(st.selectedWorkoutType, 'Силовая');
      expect(st.workoutTypeCounts.containsKey('Пилатес'), isFalse);
    });
    test('grantMonthlyProFreezesIfNeeded начисляет +2 заморозки ровно один раз в месяц', () async {
      final dir = await Directory.systemTemp.createTemp('fitstreak_pro_freeze_');
      Hive.init(dir.path);
      StorageService.setInstanceForTesting(
        StorageService(keyStore: InMemorySecureKeyStore(), retryDelay: Duration.zero),
      );
      addTearDown(() async {
        StorageService.resetInstanceForTesting();
        await Hive.close();
        await dir.delete(recursive: true);
      });

      final container = ProviderContainer(
        overrides: [
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'google_play', billingEnabled: true),
          ),
          preloadedProStatusProvider.overrideWithValue(true),
          streakProvider.overrideWith(
            () => _TestCustomTypeNotifier(const StreakState(streakFreezes: 1)),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(streakProvider.notifier);
      final dec = DateTime(2026, 12, 10);
      final jan = DateTime(2027, 1, 2);

      expect(await notifier.grantMonthlyProFreezesIfNeeded(now: dec), isTrue);
      expect(container.read(streakProvider).streakFreezes, 3);

      // Повторно в том же месяце не начисляется
      expect(await notifier.grantMonthlyProFreezesIfNeeded(now: dec), isFalse);
      expect(container.read(streakProvider).streakFreezes, 3);

      // В новом месяце снова начисляется +2 (с Pro-капом 4 по ADR 0007)
      expect(await notifier.grantMonthlyProFreezesIfNeeded(now: jan), isTrue);
      expect(container.read(streakProvider).streakFreezes, 4);
    });
  });
}