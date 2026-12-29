import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitstreak/l10n/app_strings.dart';
import 'package:fitstreak/models/goal_config.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/workout_session.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/achievements_screen.dart';
import 'package:fitstreak/screens/shop_screen.dart';
import 'package:fitstreak/screens/workout_summary_screen.dart';
import 'package:fitstreak/services/home_widget_sync_service.dart';
import 'package:fitstreak/theme/app_theme.dart';

class _FixedStreakNotifier extends StreakNotifier {
  final StreakState _initial;
  _FixedStreakNotifier(this._initial);

  @override
  StreakState build() => _initial;
}

Widget _wrap(StreakState state, Widget child, {Locale locale = const Locale('ru')}) {
  return ProviderScope(
    overrides: [
      streakProvider.overrideWith(() => _FixedStreakNotifier(state)),
    ],
    child: MaterialApp(
      locale: locale,
      supportedLocales: const [Locale('ru'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.dark(),
      home: child,
    ),
  );
}

void main() {
  group('AppStrings: форматтеры ежедневного и понедельного стрика', () {
    test('корректно форматирует RU и EN для daily и weekly', () {
      const ru = AppStrings('ru');
      const en = AppStrings('en');

      expect(ru.streakShort(4, isWeekly: false), '4 дн.');
      expect(ru.streakShort(4, isWeekly: true), '4 нед.');
      expect(en.streakShort(4, isWeekly: false), '4 d');
      expect(en.streakShort(4, isWeekly: true), '4 wk');

      expect(en.streakLong(1, isWeekly: true), '1 Week');
      expect(en.streakLong(3, isWeekly: true), '3 Weeks');
      expect(en.streakLong(1, isWeekly: false), '1 Day');

      expect(ru.streakLostTitle(5, isWeekly: true), 'Стрик 5 нед. прерван');
      expect(en.streakLostTitle(5, isWeekly: true), '5-week streak lost');
      expect(ru.repairStreakTitle(5, isWeekly: true), 'Восстановить стрик (5 нед.)');
      expect(ru.streakFreezeDesc(isWeekly: true), contains('1 недели'));
      expect(ru.streakAchievementDesc(7, isWeekly: true), 'Стрик в 7 нед. подряд');
    });
  });

  group('Виджеты и экраны в понедельном режиме', () {
    test('widget_state_v2 передаёт weekly режим и прогресс плана недели', () {
      final now = DateTime(2026, 12, 29, 12, 0);
      final weeklyState = StreakState(
        streakCount: 3,
        weeklyXp: 240,
        lastCompletionDate: now,
        goalConfig: const GoalConfig(
          streakMode: StreakMode.weekly,
          weeklyWorkoutsTarget: 4,
        ),
        sessions: [
          WorkoutSession(date: now, type: 'Силовая', durationSeconds: 600),
          WorkoutSession(date: now, type: 'Кардио', durationSeconds: 600),
        ],
      );

      final map = jsonDecode(
        buildWidgetStateV2Json(weeklyState, localeCode: 'ru', now: now),
      ) as Map<String, dynamic>;

      expect(map['streakMode'], 'weekly');
      expect(map['streakCount'], 3);
      expect(map['weeklyWorkoutsDone'], 2);
      expect(map['weeklyWorkoutsTarget'], 4);
      expect(map['weeklyXp'], 240);
    });

    testWidgets('ShopScreen показывает восстановление в неделях и защиту 1 недели', (tester) async {
      final now = DateTime.now();
      final state = StreakState(
        crystals: 300,
        lostStreakCount: 5,
        streakLostAt: now.subtract(const Duration(hours: 2)),
        goalConfig: const GoalConfig(streakMode: StreakMode.weekly),
      );

      await tester.pumpWidget(
        _wrap(
          state,
          const ShopScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Восстановить стрик (5 нед.)'), findsOneWidget);
      expect(find.textContaining('1 недели'), findsOneWidget);
    });

    testWidgets('WorkoutSummaryScreen не накручивает недельный стрик на 1-й тренировке из 4 и показывает "нед."', (tester) async {
      const state = StreakState(
        streakCount: 0,
        goalConfig: GoalConfig(
          streakMode: StreakMode.weekly,
          weeklyWorkoutsTarget: 4,
        ),
      );

      await tester.pumpWidget(
        _wrap(
          state,
          const WorkoutSummaryScreen(
            workoutType: 'Силовая',
            durationSeconds: 300,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('0'), findsOneWidget);
      expect(find.text('НЕДЕЛЬ ПОДРЯД'), findsOneWidget);
      expect(find.textContaining('дн.'), findsNothing);
    });

    testWidgets('AchievementsScreen адаптирует описания серийных бейджей под недели', (tester) async {
      const state = StreakState(
        goalConfig: GoalConfig(streakMode: StreakMode.weekly),
      );

      await tester.pumpWidget(_wrap(state, const AchievementsScreen()));
      await tester.pump();

      expect(find.text('Стрик в 7 нед. подряд'), findsOneWidget);
      expect(find.text('Стрик в 14 нед. подряд'), findsOneWidget);
    });
  });
}