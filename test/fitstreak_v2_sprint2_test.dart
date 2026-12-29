import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitstreak/logic/goal_logic.dart';
import 'package:fitstreak/models/daily_quest.dart';
import 'package:fitstreak/models/goal_config.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/workout_session.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/goals_screen.dart';
import 'package:fitstreak/theme/app_theme.dart';

class _Sprint2Notifier extends StreakNotifier {
  final StreakState _initial;
  _Sprint2Notifier(this._initial);

  @override
  StreakState build() => _initial;
}

Widget _wrapRu(StreakState state, Widget home) {
  return ProviderScope(
    overrides: [
      streakProvider.overrideWith(() => _Sprint2Notifier(state)),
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

void main() {
  group('Спринт 2: Микро-прогресс квестов и таймер сброса', () {
    test('computeQuestProgress считает минуты и количество тренировок за сегодня', () {
      final now = DateTime(2026, 12, 9, 14, 0);
      final sessions = [
        // Вчерашняя сессия не должна учитываться
        WorkoutSession(
          date: DateTime(2026, 12, 8, 10, 0),
          type: 'Силовая',
          durationSeconds: 1200,
        ),
        // Сегодняшняя сессия: 4 минуты
        WorkoutSession(
          date: DateTime(2026, 12, 9, 9, 30),
          type: 'Кардио',
          durationSeconds: 240,
        ),
      ];

      final minQuest = DailyQuest(
        id: 'min_15',
        title: 'Тренируйся 15 минут',
        xpReward: 50,
      );
      final minProgress = computeQuestProgress(minQuest, sessions, now);
      expect(minProgress.current, 4);
      expect(minProgress.target, 15);
      expect(minProgress.labelRu, '4 / 15 мин');
      expect(minProgress.labelEn, '4 / 15 min');

      final dblQuest = DailyQuest(
        id: 'double',
        title: 'Заверши 2 тренировки за день',
        xpReward: 150,
      );
      final dblProgress = computeQuestProgress(dblQuest, sessions, now);
      expect(dblProgress.current, 1);
      expect(dblProgress.target, 2);
      expect(dblProgress.labelRu, '1 / 2 трен.');

      final doneLesson = DailyQuest(
        id: 'lesson_1',
        title: 'Пройди 1 урок на карте пути',
        xpReward: 60,
        isCompleted: true,
      );
      final lessonProgress = computeQuestProgress(doneLesson, sessions, now);
      expect(lessonProgress.ratio, 1.0);
      expect(lessonProgress.labelRu, '1 / 1 урок');
    });

    test('timeUntilDayEnd и formatDailyResetCountdown форматируют RU/EN', () {
      final now = DateTime(2026, 12, 9, 9, 40);
      final left = timeUntilDayEnd(now);
      expect(left.inHours, 14);
      expect(left.inMinutes % 60, 20);
      expect(formatDailyResetCountdown(left, isEn: false), '14ч 20м');
      expect(formatDailyResetCountdown(left, isEn: true), '14h 20m');
    });
  });

  group('Спринт 2: GoalsScreen 2.0 UI', () {
    testWidgets('отображает живой заголовок ритма, трек 3 сундуков и микро-прогресс квестов', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime.now();
      final state = StreakState(
        streakCount: 12,
        goalConfig: const GoalConfig(
          streakMode: StreakMode.daily,
          claimedDailyMilestones: {3, 7},
        ),
        sessions: [
          WorkoutSession(date: now, type: 'Силовая', durationSeconds: 240),
        ],
        dailyQuests: [
          DailyQuest(
            id: 'lesson_1',
            title: 'Пройди 1 урок на карте пути',
            xpReward: 60,
            isCompleted: true,
            chestRarity: ChestRarity.rare,
          ),
          DailyQuest(
            id: 'min_15',
            title: 'Тренируйся 15 минут',
            xpReward: 50,
          ),
          DailyQuest(
            id: 'type_Кардио',
            title: 'Попробуй тип "Кардио"',
            xpReward: 50,
          ),
        ],
      );

      await tester.pumpWidget(_wrapRu(state, const GoalsScreen(showBackButton: false)));
      await tester.pumpAndSettle();

      // Живой заголовок для 12/14 дн. (осталось 2 дня) + трек 3 сундуков
      expect(find.text('Почти у цели!'), findsOneWidget);
      expect(find.text('Цель: 14 дней подряд'), findsOneWidget);
      expect(find.text('Бронзовый'), findsOneWidget);
      expect(find.text('Серебряный'), findsOneWidget);
      expect(find.text('Золотой'), findsOneWidget);

      // Микро-прогресс и кнопка «Открыть»
      expect(find.text('1 / 1 урок'), findsOneWidget);
      expect(find.text('4 / 15 мин'), findsOneWidget);
      expect(find.text('0 / 1 трен.'), findsOneWidget);
      expect(find.text('Открыть'), findsOneWidget);
      expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
    });
  });
}