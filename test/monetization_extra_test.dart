import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/logic/streak_logic.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/shop_screen.dart';
import 'package:fitstreak/services/subscription_service.dart';

class _FakeStreakNotifier extends StreakNotifier {
  @override
  StreakState build() => const StreakState(crystals: 250);
}

class _ProSubNotifier extends SubscriptionNotifier {
  @override
  SubscriptionState build() => const SubscriptionState(isPro: true);
}

void main() {
  group('Восстановление стрика (canRepairStreak)', () {
    test('доступно в течение 48 часов и недоступно после', () {
      final lostAt = DateTime(2026, 12, 5, 10, 0);

      expect(
        canRepairStreak(
          lostStreak: 12,
          lostAt: lostAt,
          now: DateTime(2026, 12, 6, 10, 0),
        ),
        isTrue,
      );

      expect(
        canRepairStreak(
          lostStreak: 12,
          lostAt: lostAt,
          now: DateTime(2026, 12, 7, 10, 1),
        ),
        isFalse,
      );

      expect(
        canRepairStreak(
          lostStreak: 0,
          lostAt: lostAt,
          now: DateTime(2026, 12, 5, 11, 0),
        ),
        isFalse,
      );
    });
  });

  group('ShopScreen и Rewarded Ads', () {
    testWidgets('показывает рекламу бесплатным пользователям и скрывает для Pro',
        (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('free'),
          overrides: [
            storeConfigProvider.overrideWithValue(
              const StoreConfig(channel: 'google_play', billingEnabled: true),
            ),
            streakProvider.overrideWith(_FakeStreakNotifier.new),
          ],
          child: const MaterialApp(
            locale: Locale('ru'),
            supportedLocales: [Locale('ru'), Locale('en')],
            localizationsDelegates: [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: ShopScreen(
              primaryColor: Colors.orange,
              secondaryColor: Colors.deepOrange,
            ),
          ),
        ),
      );

      expect(find.textContaining('Смотреть (+'), findsOneWidget);

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('pro'),
          overrides: [
            storeConfigProvider.overrideWithValue(
              const StoreConfig(channel: 'google_play', billingEnabled: true),
            ),
            streakProvider.overrideWith(_FakeStreakNotifier.new),
            subscriptionProvider.overrideWith(_ProSubNotifier.new),
          ],
          child: const MaterialApp(
            locale: Locale('ru'),
            supportedLocales: [Locale('ru'), Locale('en')],
            localizationsDelegates: [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: ShopScreen(
              primaryColor: Colors.orange,
              secondaryColor: Colors.deepOrange,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.textContaining('Смотреть (+'), findsNothing);
    });
  });
}