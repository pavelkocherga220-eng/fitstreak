import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:fitstreak/logic/goal_logic.dart';
import 'package:fitstreak/models/course.dart';
import 'package:fitstreak/models/daily_quest.dart';
import 'package:fitstreak/models/goal_config.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/workout_session.dart';
import 'package:fitstreak/providers/course_provider.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/goals_screen.dart';
import 'package:fitstreak/screens/path_screen.dart';
import 'package:fitstreak/theme/app_theme.dart';

class _TestNotifier extends StreakNotifier {
  final StreakState _initial;
  _TestNotifier(this._initial);

  @override
  StreakState build() => _initial;

  @override
  Future<void> saveAll({bool cloud = true}) async {}
}

CourseCatalog _mockCatalog() => CourseCatalog.fromJson({
      'exercises': [
        {
          'id': 'plank',
          'name': 'Планка',
          'muscle_group': 'Кор',
          'tips': ['Держите корпус ровно'],
          'icon': 'plank',
        },
      ],
      'emergency_lesson': {
        'id': 'emergency_2min',
        'title': 'Аварийная 2-минутка',
        'subtitle': 'Быстрый старт',
        'workout_type': 'Растяжка',
        'xp_reward': 30,
        'laps': 1,
        'steps': [
          {'exercise_id': 'plank', 'work_seconds': 30, 'rest_seconds': 10},
        ],
      },
      'courses': [
        {
          'id': 'starter_habit',
          'title': 'Базовая привычка',
          'description': 'Мягкий старт',
          'level': 'zero',
          'goal_tag': 'habit',
          'is_pro': false,
          'lessons': [
            {
              'id': 'd1',
              'title': 'День 1: Разминка',
              'subtitle': 'Вводный',
              'workout_type': 'Растяжка',
              'xp_reward': 50,
              'laps': 1,
              'steps': [
                {'exercise_id': 'plank', 'work_seconds': 30, 'rest_seconds': 10},
              ],
            },
            {
              'id': 'd2',
              'title': 'День 2: Кор и осанка',
              'subtitle': 'База',
              'workout_type': 'Силовая',
              'xp_reward': 70,
              'laps': 1,
              'steps': [
                {'exercise_id': 'plank', 'work_seconds': 40, 'rest_seconds': 15},
              ],
            },
          ],
        },
      ],
    });

Widget _wrap(StreakState state, Widget child, {CourseCatalog? catalog}) {
  return ProviderScope(
    overrides: [
      streakProvider.overrideWith(() => _TestNotifier(state)),
      if (catalog != null)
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
      home: child,
    ),
  );
}

void main() {
  group('Вехи ежедневного стрика (logic + claim)', () {
    test('выбирает правильную активную веху и корректно считает прогресс', () {
      const cfg = GoalConfig(
        streakMode: StreakMode.daily,
        claimedDailyMilestones: {3, 7},
      );

      final active = activeDailyMilestone(9, cfg);
      expect(active.milestone.days, 14);
      expect(active.daysLeft, 5);
      expect(active.canClaim, isFalse);

      final ready = activeDailyMilestone(14, cfg);
      expect(ready.milestone.days, 14);
      expect(ready.canClaim, isTrue);
    });

    test('claimDailyMilestoneReward начисляет XP и кристаллы ровно один раз', () async {
      final dir = await Directory.systemTemp.createTemp('fitstreak_daily_m_');
      Hive.init(dir.path);
      addTearDown(() async {
        await Hive.close();
        await dir.delete(recursive: true);
      });

      final container = ProviderContainer(
        overrides: [
          streakProvider.overrideWith(
            () => _TestNotifier(
              const StreakState(
                streakCount: 14,
                xp: 100,
                crystals: 10,
                goalConfig: GoalConfig(
                  streakMode: StreakMode.daily,
                  claimedDailyMilestones: {7},
                ),
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final res1 = await container
          .read(streakProvider.notifier)
          .claimDailyMilestoneReward(14);
      expect(res1.xp, 200);
      expect(res1.crystals, 50);
      expect(container.read(streakProvider).xp, 300);
      expect(container.read(streakProvider).crystals, 60);

      // Повторный клейм заблокирован
      final res2 = await container
          .read(streakProvider.notifier)
          .claimDailyMilestoneReward(14);
      expect(res2.xp, 0);
      expect(res2.crystals, 0);
    });

    test('hasPendingGoalsBadge реагирует на готовые вехи, цели недели и сундуки квестов', () {
      final now = DateTime(2026, 12, 9, 12);
      const dailyReady = StreakState(
        streakCount: 7,
        goalConfig: GoalConfig(streakMode: StreakMode.daily),
      );
      expect(hasPendingGoalsBadge(dailyReady, now), isTrue);

      const dailyClaimed = StreakState(
        streakCount: 7,
        goalConfig: GoalConfig(
          streakMode: StreakMode.daily,
          claimedDailyMilestones: {3, 7},
        ),
      );
      expect(hasPendingGoalsBadge(dailyClaimed, now), isFalse);

      final questReady = dailyClaimed.copyWith(
        dailyQuests: [
          DailyQuest(
            id: 'lesson_1',
            title: 'Урок',
            xpReward: 50,
            isCompleted: true,
            chestRarity: ChestRarity.rare,
          ),
        ],
      );
      expect(hasPendingGoalsBadge(questReady, now), isTrue);
    });
  });

  group('UI редизайна: PathScreen и GoalsScreen', () {
    testWidgets('PathScreen показывает крупную карточку-обложку без недельной цели и 2-минутки', (tester) async {
      final catalog = _mockCatalog();
      const state = StreakState(
        streakCount: 9,
        activeCourseId: 'starter_habit',
        completedLessonIds: {'d1'},
        goalConfig: GoalConfig(streakMode: StreakMode.daily),
      );

      await tester.pumpWidget(
        _wrap(
          state,
          const PathScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
          ),
          catalog: catalog,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Базовая привычка'), findsAtLeastNWidgets(1));
      expect(find.text('УРОК НА СЕГОДНЯ'), findsOneWidget);
      expect(find.text('День 2: Кор и осанка'), findsOneWidget);
      expect(find.text('Начать урок'), findsOneWidget);
      expect(find.text('Карта тренировок'), findsOneWidget);
      expect(find.textContaining('ЦЕЛЬ НЕДЕЛИ'), findsNothing);
      expect(find.text('Аварийная 2-минутка'), findsNothing);

      // Открытие шторки «Программа курса» по нажатию на «Карта тренировок»
      await tester.ensureVisible(find.text('Карта тренировок'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Карта тренировок'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Программа курса'), findsOneWidget);
      expect(find.text('День 1: Разминка'), findsOneWidget);
    });

    testWidgets('GoalsScreen строго разделяет ежедневный и понедельный режимы', (tester) async {
      final now = DateTime.now();
      final state = StreakState(
        streakCount: 9,
        goalConfig: const GoalConfig(
          streakMode: StreakMode.daily,
          claimedDailyMilestones: {3, 7},
        ),
        sessions: [
          WorkoutSession(date: now, type: 'Силовая', durationSeconds: 900),
        ],
        dailyQuests: [
          DailyQuest(
            id: 'lesson_1',
            title: 'Пройди 1 урок на карте пути',
            xpReward: 60,
            isCompleted: true,
            chestRarity: ChestRarity.rare,
          ),
        ],
      );

      await tester.pumpWidget(_wrap(state, const GoalsScreen(showBackButton: false)));
      await tester.pumpAndSettle();

      // В ежедневном режиме — веха 14 дней и никаких «Целей недели»
      expect(find.text('Цель: 14 дней подряд'), findsOneWidget);
      expect(find.text('Цель недели'), findsNothing);
      expect(find.text('КВЕСТЫ ДНЯ'), findsOneWidget);
      expect(find.text('Открыть'), findsOneWidget);

      // Переключаем на «Понедельный» — появляются цель недели и дни недели, исчезает веха дней
      await tester.tap(find.text('Понедельный'));
      await tester.pumpAndSettle();

      expect(find.text('Цель недели'), findsOneWidget);
      expect(find.text('Цель: 14 дней подряд'), findsNothing);
    });
  });
}