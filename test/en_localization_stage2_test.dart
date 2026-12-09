import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitstreak/l10n/app_strings.dart';
import 'package:fitstreak/models/achievement.dart';
import 'package:fitstreak/models/goal_config.dart';
import 'package:fitstreak/models/league_division.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/achievements_screen.dart';
import 'package:fitstreak/screens/workout_summary_screen.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:fitstreak/widgets/widget_ui.dart';

class _EnTestNotifier extends StreakNotifier {
  final StreakState _initial;
  _EnTestNotifier(this._initial);

  @override
  StreakState build() => _initial;
}

Widget _wrapEn(StreakState state, Widget child) {
  return ProviderScope(
    overrides: [
      streakProvider.overrideWith(() => _EnTestNotifier(state)),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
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
  group('Этап 2: Полная EN-локализация моделей и хелперов', () {
    test('AppStrings.workoutType переводит стандартные типы и сохраняет кастомные', () {
      const en = AppStrings('en');
      const ru = AppStrings('ru');

      expect(en.workoutType('Силовая'), 'Strength');
      expect(en.workoutType('Кардио'), 'Cardio');
      expect(en.workoutType('Йога'), 'Yoga');
      expect(en.workoutType('Растяжка'), 'Stretch');
      expect(en.workoutType('Pilates'), 'Pilates');
      expect(ru.workoutType('Силовая'), 'Силовая');
    });

    test('LeagueDivision локализует названия и обратный отсчёт в EN и RU', () {
      const en = AppStrings('en');
      const ru = AppStrings('ru');

      expect(LeagueDivision.bronze.localizedTitle(en), 'Bronze League');
      expect(LeagueDivision.diamond.localizedShortTitle(en), 'Diamond');
      expect(LeagueDivision.gold.localizedTitle(ru), 'Золотая лига');

      expect(
        LeagueDivision.formatCountdown(
          const Duration(days: 6, hours: 23),
          isEn: true,
        ),
        '6d 23h',
      );
      expect(
        LeagueDivision.formatCountdown(
          const Duration(hours: 11, minutes: 59),
          isEn: true,
        ),
        '11h 59m',
      );
    });

    test('Achievement переводит заголовки и описания в EN для daily и weekly', () {
      const en = AppStrings('en');
      const a1 = Achievement(
        id: 'week',
        title: 'Недельный ритм',
        description: 'Стрик в 7 дней подряд',
        icon: Icons.local_fire_department,
        requiredStreak: 7,
      );
      const aSecret = Achievement(
        id: 'night_owl',
        title: '🌙 Ночная мотивация',
        description: 'Выполните тренировку с 22:00 до 04:00',
        icon: Icons.nightlight_round,
        isSecret: true,
      );

      expect(a1.localizedTitle(en), 'Weekly Rhythm');
      expect(a1.localizedDescription(en, isWeeklyStreak: false), '7-day streak');
      expect(a1.localizedDescription(en, isWeeklyStreak: true), '7-week streak');
      expect(aSecret.localizedTitle(en), 'Night Owl');
      expect(
        aSecret.localizedDescription(en, isWeeklyStreak: false),
        contains('22:00'),
      );
    });
  });

  group('Этап 2: Виджеты в EN-локали без русских строк', () {
    testWidgets('AchievementsScreen в EN отображает английские бейджи', (tester) async {
      const state = StreakState(
        goalConfig: GoalConfig(streakMode: StreakMode.daily),
        regularUnlocked: {'first'},
      );
      await tester.pumpWidget(_wrapEn(state, const AchievementsScreen()));
      await tester.pump();

      expect(find.text('First Step'), findsOneWidget);
      expect(find.text('Weekly Rhythm'), findsOneWidget);
      expect(find.text('Iron Will'), findsOneWidget);
      expect(find.text('Первый шаг'), findsNothing);
    });

    testWidgets('WorkoutSummaryScreen в EN переводит тип тренировки', (tester) async {
      const state = StreakState(streakCount: 3);
      await tester.pumpWidget(
        _wrapEn(
          state,
          const WorkoutSummaryScreen(
            workoutType: 'Силовая',
            durationSeconds: 300,
          ),
        ),
      );
      await tester.pump();

      expect(find.textContaining('Strength'), findsOneWidget);
      expect(find.textContaining('Силовая'), findsNothing);
    });

    testWidgets('FitStreakWidgetUI в EN переводит тип тренировки', (tester) async {
      const state = StreakState(
        streakCount: 4,
        selectedWorkoutType: 'Растяжка',
      );
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          supportedLocales: const [Locale('ru'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: FittedBox(
              child: FitStreakWidgetUI(
                state: state,
                primaryColor: AppColors.primary,
              ),
            ),
          ),
        ),
      );

      expect(find.textContaining('Stretch'), findsOneWidget);
      expect(find.textContaining('Растяжка'), findsNothing);
    });
  });
}