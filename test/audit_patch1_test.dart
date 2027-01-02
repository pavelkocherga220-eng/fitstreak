import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:fitstreak/l10n/app_strings.dart';
import 'package:fitstreak/logic/goal_logic.dart';
import 'package:fitstreak/models/exercise.dart';
import 'package:fitstreak/models/goal_config.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/workout_lesson.dart';
import 'package:fitstreak/models/workout_session.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/services/storage_service.dart';

import 'helpers/in_memory_secure_key_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('Патч 1: finishWorkout и deleteSession (daily & weekly)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('fitstreak_patch1_');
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
          } on FileSystemException {
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
        }
      }
    });

    test('weekly finishWorkout НЕ воскрешает сгоревший стрик и НЕ выдаёт ложных ачивок', () async {
      final now = DateTime.now();
      final twoWeeksAgo = now.subtract(const Duration(days: 14));

      // У пользователя был недельный стрик 6, но прошлую неделю он пропустил при 0 заморозках
      final seeded = StreakState(
        streakCount: 6,
        maxStreak: 6,
        streakFreezes: 0,
        lastCompletionDate: twoWeeksAgo,
        goalConfig: const GoalConfig(
          streakMode: StreakMode.weekly,
          weeklyWorkoutsTarget: 4,
          weeklyMinutesTarget: 60,
        ),
        sessions: [
          WorkoutSession(
            id: 'old_w',
            date: twoWeeksAgo,
            type: 'Силовая',
            durationSeconds: 600,
          ),
        ],
      );

      final box = await StorageService.open();
      await box.put('fitstreak_data', seeded.toJson());

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      // Завершаем 1-ю тренировку на этой неделе (цель 4/нед ещё не закрыта)
      final res = await notifier.finishWorkout(300, '', type: 'Силовая');
      final after = container.read(streakProvider);

      // Стрик должен сгореть до 0 (НЕ 6 и НЕ 7!)
      expect(after.streakCount, 0);
      expect(after.lostStreakCount, 6);
      // Ачивка week (7) НЕ должна ложно открыться
      expect(res.newAchievements.any((a) => a.id == 'week'), isFalse);
      expect(after.regularUnlocked.contains('week'), isFalse);
      // Ачивка first ('Завершите 1 тренировку') должна открыться
      expect(after.regularUnlocked.contains('first'), isTrue);
    });

    test('daily deleteSession: удаление вчерашней тренировки пересчитывает цепочку и чистит типы', () async {
      final now = DateTime.now();
      final yesterday = now.subtract(const Duration(days: 1));
      final twoDaysAgo = now.subtract(const Duration(days: 2));
      final monthAgo = now.subtract(const Duration(days: 30));

      final sOld = WorkoutSession(id: 'm30', date: monthAgo, type: 'СтарыйТип', durationSeconds: 300);
      final s2 = WorkoutSession(id: 'd2', date: twoDaysAgo, type: 'Силовая', durationSeconds: 300);
      final s1 = WorkoutSession(id: 'd1', date: yesterday, type: 'Силовая', durationSeconds: 300);
      final s0 = WorkoutSession(id: 'd0', date: now, type: 'Кардио', durationSeconds: 300);

      final seeded = StreakState(
        streakCount: 3,
        maxStreak: 3,
        lastCompletionDate: now,
        todayWorkoutsCount: 1,
        totalWorkoutsCompleted: 4,
        totalSecondsSpent: 1200,
        xp: 240,
        sessions: [sOld, s2, s1, s0],
        workoutTypeCounts: const {'Силовая': 2, 'Кардио': 1, 'СтарыйТип': 1},
      );

      final box = await StorageService.open();
      await box.put('fitstreak_data', seeded.toJson());

      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      // 1. Удаление тренировки 30-дневной давности не трогает текущий стрик 3 и удаляет нулевой старый тип
      await notifier.deleteSession(sOld);
      var st = container.read(streakProvider);
      expect(st.streakCount, 3);
      expect(st.workoutTypeCounts.containsKey('СтарыйТип'), isFalse);

      // 2. Удаление вчерашней разрывает цепочку [2д назад, вчера, сегодня] → остаётся только сегодня (1)
      await notifier.deleteSession(s1);
      st = container.read(streakProvider);
      expect(st.streakCount, 1);
    });

    test('weekly deleteSession: удаление сессии прошлой недели пересчитывает недельный стрик', () async {
      final now = DateTime.now();
      final lastWeekMon = DateTime(now.year, now.month, now.day - (now.weekday - 1) - 7, 10);
      final lw1 = WorkoutSession(id: 'lw1', date: lastWeekMon, type: 'Силовая', durationSeconds: 600);
      final lw2 = WorkoutSession(id: 'lw2', date: lastWeekMon.add(const Duration(days: 2)), type: 'Силовая', durationSeconds: 600);

      final seeded = StreakState(
        streakCount: 1,
        maxStreak: 1,
        lastCompletionDate: lw2.date,
        totalWorkoutsCompleted: 2,
        goalConfig: const GoalConfig(
          streakMode: StreakMode.weekly,
          weeklyWorkoutsTarget: 2,
        ),
        sessions: [lw1, lw2],
      );

      final box = await StorageService.open();
      await box.put('fitstreak_data', seeded.toJson());

      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      await notifier.deleteSession(lw2);
      expect(container.read(streakProvider).streakCount, 0);
    });

    test('LocaleNotifier не перезаписывает ручной выбор пользователя асинхронной загрузкой', () async {
      final box = await StorageService.open();
      await box.put('app_locale', 'ru');

      final container = ProviderContainer();
      addTearDown(container.dispose);

      // Сразу перехватываем выбор пользователя до завершения асинхронного _load()
      final notifier = container.read(localeProvider.notifier);
      await notifier.setLocaleCode('en');
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(container.read(localeProvider), const Locale('en'));
    });
  });

  group('Патч 1: гигиена моделей и чистые расчёты', () {
    test('GoalConfig ограничивает claimedWeeklyKeys (52) и claimedMonthlyKeys (24)', () {
      final weekly = {for (var i = 1; i <= 70; i++) '2025-W${i.toString().padLeft(2, '0')}'};
      final monthly = {for (var i = 1; i <= 36; i++) '2024-${i.toString().padLeft(2, '0')}'};

      final cfg = const GoalConfig().copyWith(
        claimedWeeklyKeys: weekly,
        claimedMonthlyKeys: monthly,
      );
      expect(cfg.claimedWeeklyKeys.length, GoalConfig.maxClaimedWeeklyKeys);
      expect(cfg.claimedWeeklyKeys.contains('2025-W70'), isTrue);
      expect(cfg.claimedWeeklyKeys.contains('2025-W01'), isFalse);

      expect(cfg.claimedMonthlyKeys.length, GoalConfig.maxClaimedMonthlyKeys);
      expect(cfg.claimedMonthlyKeys.contains('2024-36'), isTrue);
      expect(cfg.claimedMonthlyKeys.contains('2024-01'), isFalse);
    });

    test('Exercise.fromJson и WorkoutLesson.fromJson не падают при пустых полях', () {
      final ex = Exercise.fromJson(const {});
      expect(ex.id, 'unknown');
      expect(ex.name, '');

      final lesson = WorkoutLesson.fromJson(const {'steps': [{} , 'bad_item']});
      expect(lesson.id, 'unknown');
      expect(lesson.steps.length, 1);
      expect(lesson.steps.first.exerciseId, 'unknown');
    });

    test('computeDailyStreakFromSessions корректно считает непрерывную цепочку', () {
      final now = DateTime(2026, 12, 9, 12);
      final sessions = [
        WorkoutSession(date: DateTime(2026, 12, 5, 10), type: 'Силовая', durationSeconds: 300),
        // пропуск 6 декабря
        WorkoutSession(date: DateTime(2026, 12, 7, 10), type: 'Силовая', durationSeconds: 300),
        WorkoutSession(date: DateTime(2026, 12, 8, 10), type: 'Силовая', durationSeconds: 300),
        WorkoutSession(date: DateTime(2026, 12, 9, 9), type: 'Силовая', durationSeconds: 300),
      ];
      expect(computeDailyStreakFromSessions(sessions, now), 3);
    });
  });
}