import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:fitstreak/logic/goal_logic.dart';
import 'package:fitstreak/models/goal_config.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/workout_session.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/goals_screen.dart';
import 'package:fitstreak/services/storage_service.dart';

import 'helpers/in_memory_secure_key_store.dart';
import 'package:fitstreak/theme/app_theme.dart';

class _SeededStreakNotifier extends StreakNotifier {
  final StreakState initial;
  _SeededStreakNotifier(this.initial);

  @override
  StreakState build() => initial;
}

void main() {
  // Среда 09.12.2026 (понедельник этой недели — 07.12.2026)
  final now = DateTime(2026, 12, 9, 12, 0);

  WorkoutSession makeSession(DateTime dt, {int seconds = 900}) => WorkoutSession(
        date: dt,
        type: 'Силовая',
        durationSeconds: seconds,
      );

  group('GoalConfig JSON & defaults', () {
    test('сохраняется и восстанавливается в StreakState', () {
      const cfg = GoalConfig(
        streakMode: StreakMode.weekly,
        weeklyWorkoutsTarget: 5,
        weeklyMinutesTarget: 90,
        claimedWeeklyKeys: {'2026-12-07'},
        claimedMonthlyKeys: {'2026-12'},
        dismissedAdaptationWeekKey: '2026-12-07',
      );
      final st = const StreakState().copyWith(goalConfig: cfg);
      final restored = StreakState.fromJson(st.toJson());
      expect(restored.goalConfig.streakMode, StreakMode.weekly);
      expect(restored.goalConfig.weeklyWorkoutsTarget, 5);
      expect(restored.goalConfig.weeklyMinutesTarget, 90);
      expect(restored.goalConfig.claimedWeeklyKeys, {'2026-12-07'});
      expect(restored.goalConfig.claimedMonthlyKeys, {'2026-12'});
      expect(restored.goalConfig.dismissedAdaptationWeekKey, '2026-12-07');
    });

    test('старые сохранения без goal_config получают безопасные дефолты', () {
      final json = const StreakState().toJson()..remove('goal_config');
      final restored = StreakState.fromJson(json);
      expect(restored.goalConfig.streakMode, StreakMode.daily);
      expect(restored.goalConfig.weeklyWorkoutsTarget, 4);
      expect(restored.goalConfig.weeklyMinutesTarget, 60);
    });
  });

  group('Недельный и месячный прогресс + умная адаптация', () {
    test('считает тренировки, активные минуты, дни недели и серию недель', () {
      const cfg = GoalConfig(
        streakMode: StreakMode.weekly,
        weeklyWorkoutsTarget: 4,
        weeklyMinutesTarget: 60,
      );
      final sessions = [
        // Прошлая неделя (30.11 – 06.12): 4 тренировки
        makeSession(DateTime(2026, 11, 30, 9)),
        makeSession(DateTime(2026, 12, 1, 9)),
        makeSession(DateTime(2026, 12, 3, 9)),
        makeSession(DateTime(2026, 12, 5, 9)),
        // Текущая неделя (07.12 – 13.12): 4 тренировки по 15 мин = 60 мин
        makeSession(DateTime(2026, 12, 7, 10)),
        makeSession(DateTime(2026, 12, 8, 10)),
        makeSession(DateTime(2026, 12, 9, 8)),
        makeSession(DateTime(2026, 12, 9, 11)),
      ];

      final weekly = computeWeeklyProgress(sessions, cfg, now);
      expect(weekly.workoutsDone, 4);
      expect(weekly.activeMinutes, 60);
      expect(weekly.isCompleted, isTrue);
      expect(weekly.canClaim, isTrue);
      expect(weekly.goalStreakWeeks, 2);
      expect(weekly.completedDayIndices, {0, 1, 2});

      final monthly = computeMonthlyProgress(sessions, cfg, now);
      expect(monthly.workoutsDone, 7); // 30.11 не входит в декабрь
      expect(monthly.workoutsTarget, 16);

      // 2 недели подряд 100% → предлагает повысить до 5 тренировок и 75 мин
      final suggestion = evaluateGoalAdaptation(sessions, cfg, now);
      expect(suggestion, isNotNull);
      expect(suggestion!.kind, GoalAdaptationKind.increase);
      expect(suggestion.suggestedWorkouts, 5);
      expect(suggestion.suggestedMinutes, 75);
    });

    test('предлагает мягкое снижение при слабой прошлой неделе и скрывается после отказа', () {
      const cfg = GoalConfig(
        streakMode: StreakMode.weekly,
        weeklyWorkoutsTarget: 4,
        weeklyMinutesTarget: 60,
      );
      final sessions = [
        // Прошлая неделя: всего 1 из 4 (<50%)
        makeSession(DateTime(2026, 12, 2, 10)),
      ];

      final suggestion = evaluateGoalAdaptation(sessions, cfg, now);
      expect(suggestion, isNotNull);
      expect(suggestion!.kind, GoalAdaptationKind.decrease);
      expect(suggestion.suggestedWorkouts, 3);
      expect(suggestion.suggestedMinutes, 45);

      final dismissed = cfg.copyWith(dismissedAdaptationWeekKey: weekKey(now));
      expect(evaluateGoalAdaptation(sessions, dismissed, now), isNull);
    });
  });

  group('Понедельный стрик (processWeeklyStreakGap)', () {
    test('дни отдыха внутри текущей недели НЕ сжигают стрик и НЕ тратят заморозки', () {
      final sessions = [
        makeSession(DateTime(2026, 12, 7, 10)), // Пн
      ];
      // Среда — вторник пропущен, но неделя ещё идёт!
      final gap = processWeeklyStreakGap(
        sessions: sessions,
        lastCompletion: DateTime(2026, 12, 7, 10),
        lastGapProcessed: DateTime(2026, 12, 7),
        now: DateTime(2026, 12, 10, 12), // Чт
        streak: 3,
        freezes: 1,
        weeklyWorkoutsTarget: 4,
      );
      expect(gap.missed, 0);
      expect(gap.streak, 3);
      expect(gap.freezes, 1);
      expect(gap.streakLost, isFalse);
    });

    test('выполненный недельный план сохраняет стрик при переходе на новую неделю', () {
      final sessions = [
        makeSession(DateTime(2026, 11, 30, 10)),
        makeSession(DateTime(2026, 12, 2, 10)),
        makeSession(DateTime(2026, 12, 4, 10)),
        makeSession(DateTime(2026, 12, 6, 10)),
      ];
      final gap = processWeeklyStreakGap(
        sessions: sessions,
        lastCompletion: DateTime(2026, 12, 6, 10),
        lastGapProcessed: DateTime(2026, 12, 6),
        now: DateTime(2026, 12, 8, 12),
        streak: 4,
        freezes: 1,
        weeklyWorkoutsTarget: 4,
      );
      expect(gap.missed, 0);
      expect(gap.streak, 4);
      expect(gap.freezes, 1);
      expect(gap.streakLost, isFalse);
    });

    test('незакрытая прошлая неделя тратит 1 заморозку или сбрасывает стрик', () {
      final sessions = [
        makeSession(DateTime(2026, 12, 1, 10)),
        makeSession(DateTime(2026, 12, 3, 10)), // только 2 из 4
      ];

      final savedByFreeze = processWeeklyStreakGap(
        sessions: sessions,
        lastCompletion: DateTime(2026, 12, 3, 10),
        lastGapProcessed: DateTime(2026, 12, 3),
        now: DateTime(2026, 12, 8, 12),
        streak: 4,
        freezes: 1,
        weeklyWorkoutsTarget: 4,
      );
      expect(savedByFreeze.missed, 1);
      expect(savedByFreeze.streak, 4);
      expect(savedByFreeze.freezes, 0);
      expect(savedByFreeze.streakLost, isFalse);

      final lost = processWeeklyStreakGap(
        sessions: sessions,
        lastCompletion: DateTime(2026, 12, 3, 10),
        lastGapProcessed: DateTime(2026, 12, 3),
        now: DateTime(2026, 12, 8, 12),
        streak: 4,
        freezes: 0,
        weeklyWorkoutsTarget: 4,
      );
      expect(lost.missed, 1);
      expect(lost.streak, 0);
      expect(lost.streakLost, isTrue);
    });
  });

  group('StreakNotifier: понедельный стрик и получение наград', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('fitstreak_goals_test_');
      Hive.init(tempDir.path);
      StorageService.setInstanceForTesting(
        StorageService(keyStore: InMemorySecureKeyStore(), retryDelay: Duration.zero),
      );
    });

    tearDown(() async {
      await pumpEventQueue();
      StorageService.resetInstanceForTesting();
      await Hive.close();
      if (tempDir.existsSync()) {
        for (var i = 0; i < 5; i++) {
          try {
            tempDir.deleteSync(recursive: true);
            break;
          } on PathAccessException {
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
        }
      }
    });

    test('наращивает недельный стрик ровно при достижении цели и защищает от двойного клейма', () async {
      const cfg = GoalConfig(
        streakMode: StreakMode.weekly,
        weeklyWorkoutsTarget: 2,
        weeklyMinutesTarget: 20,
      );
      final box = await StorageService.open();
      await box.put(
        'fitstreak_data',
        const StreakState(goalConfig: cfg).toJson(),
      );

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      // 1-я тренировка недели: цель 2 ещё не закрыта → недельный стрик 0
      await notifier.finishWorkout(600, '', type: 'Силовая');
      expect(container.read(streakProvider).streakCount, 0);

      // 2-я тренировка недели: цель 2/2 закрыта → недельный стрик стал 1!
      await notifier.finishWorkout(600, '', type: 'Силовая');
      expect(container.read(streakProvider).streakCount, 1);

      // 3-я бонусная тренировка той же недели → стрик остаётся 1 (не дублируется)
      await notifier.finishWorkout(600, '', type: 'Силовая');
      expect(container.read(streakProvider).streakCount, 1);

      // Забираем награду за неделю — повторно забрать нельзя
      final claim1 = await notifier.claimWeeklyGoalReward();
      expect(claim1.xp, 150);
      expect(claim1.crystals, greaterThanOrEqualTo(35));

      final claim2 = await notifier.claimWeeklyGoalReward();
      expect(claim2.xp, 0);
      expect(claim2.crystals, 0);
    });
  });

  group('GoalsScreen widget test', () {
    testWidgets(
      'отображает прогресс цели недели, цели месяца и переключатель режима стрика',
      (tester) async {
        final today = DateTime.now();
        final seeded = StreakState(
          streakCount: 2,
          goalConfig: const GoalConfig(
            streakMode: StreakMode.weekly,
            weeklyWorkoutsTarget: 4,
            weeklyMinutesTarget: 60,
          ),
          sessions: [
            WorkoutSession(date: today, type: 'Силовая', durationSeconds: 900),
            WorkoutSession(date: today, type: 'Кардио', durationSeconds: 900),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              streakProvider.overrideWith(() => _SeededStreakNotifier(seeded)),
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
              home: const GoalsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Цели'), findsOneWidget);
        expect(find.text('Ежедневный'), findsOneWidget);
        expect(find.text('Понедельный'), findsOneWidget);
        expect(find.text('Цель недели'), findsOneWidget);

        // Переходим в «План недели» и проверяем «Цель месяца»
        await tester.tap(find.text('Настроить'));
        await tester.pumpAndSettle();

        expect(find.text('План недели'), findsOneWidget);
        expect(find.text('Цель месяца'), findsOneWidget);
      },
    );
  });
}
