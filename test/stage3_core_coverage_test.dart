import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:fitstreak/logic/goal_logic.dart';
import 'package:fitstreak/logic/streak_logic.dart' as logic;
import 'package:fitstreak/models/daily_quest.dart';
import 'package:fitstreak/models/goal_config.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/workout_note.dart';
import 'package:fitstreak/models/workout_session.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/providers/theme_provider.dart';
import 'package:fitstreak/services/remote_config_service.dart';
import 'package:fitstreak/services/storage_service.dart';

import 'helpers/in_memory_secure_key_store.dart';

void main() {
  group('StreakNotifier behavioral tests', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('fitstreak_stage3_test_');
      Hive.init(tempDir.path);
      StorageService.setInstanceForTesting(
        StorageService(keyStore: InMemorySecureKeyStore(), retryDelay: Duration.zero),
      );
    });

    tearDown(() async {
      StorageService.resetInstanceForTesting();
      await Hive.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    Future<ProviderContainer> createSeededContainer(StreakState seeded) async {
      final box = await StorageService.open();
      await box.put('fitstreak_data', seeded.toJson());
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;
      return container;
    }

    group('processGapIfNeeded', () {
      test('multi-day missed gap consumes freezes and preserves daily streak', () async {
        final now = DateTime.now();
        final threeDaysAgo = DateTime(now.year, now.month, now.day - 3, 12);

        final container = await createSeededContainer(
          StreakState(
            streakCount: 7,
            streakFreezes: 3,
            lastCompletionDate: threeDaysAgo,
            plannedWorkouts: const {1: 'Силовая'},
          ),
        );

        final state = container.read(streakProvider);
        // 3 calendar days difference => 2 missed full days => 2 freezes consumed.
        expect(state.streakCount, 7);
        expect(state.streakFreezes, 1);
        expect(state.lostStreakCount, 0);
        expect(state.streakLostAt, isNull);
        expect(state.plannedWorkouts, {1: 'Силовая'});

        // Re-running processGapIfNeeded on the same day must not double-charge freezes.
        container.read(streakProvider.notifier).processGapIfNeeded();
        await pumpEventQueue();
        expect(container.read(streakProvider).streakFreezes, 1);
        expect(container.read(streakProvider).streakCount, 7);
      });

      test('multi-day missed gap breaks daily streak when freezes are insufficient', () async {
        final now = DateTime.now();
        final fourDaysAgo = DateTime(now.year, now.month, now.day - 4, 12);

        final container = await createSeededContainer(
          StreakState(
            streakCount: 9,
            streakFreezes: 2, // 3 missed days > 2 freezes
            lastCompletionDate: fourDaysAgo,
            plannedWorkouts: const {2: 'Кардио'},
            todayWorkoutsCount: 1,
          ),
        );

        final state = container.read(streakProvider);
        expect(state.streakCount, 0);
        expect(state.streakFreezes, 2);
        expect(state.lostStreakCount, 9);
        expect(state.streakLostAt, isNotNull);
        expect(state.plannedWorkouts, isEmpty);
        expect(state.todayWorkoutsCount, 0);
      });

      test('weekly gap consumes freeze for missed week or breaks streak when freezes are 0', () async {
        final now = DateTime.now();
        final currentMonday = DateTime(
          now.year,
          now.month,
          now.day - (now.weekday - 1),
        );
        final prevWeekSessionDate = DateTime(
          currentMonday.year,
          currentMonday.month,
          currentMonday.day - 3,
          10,
        );

        const weeklyConfig = GoalConfig(
          streakMode: StreakMode.weekly,
          weeklyWorkoutsTarget: 4,
          weeklyMinutesTarget: 60,
        );
        final prevSessions = [
          WorkoutSession(
            date: prevWeekSessionDate,
            type: 'Силовая',
            durationSeconds: 900,
          ),
        ];

        final savedContainer = await createSeededContainer(
          StreakState(
            streakCount: 5,
            streakFreezes: 1,
            lastCompletionDate: prevWeekSessionDate,
            goalConfig: weeklyConfig,
            sessions: prevSessions,
          ),
        );
        final savedState = savedContainer.read(streakProvider);
        expect(savedState.streakCount, 5);
        expect(savedState.streakFreezes, 0);
        expect(savedState.lostStreakCount, 0);

        // Reset Hive entry and verify streak breaks with 0 freezes.
        final brokenContainer = await createSeededContainer(
          StreakState(
            streakCount: 5,
            streakFreezes: 0,
            lastCompletionDate: prevWeekSessionDate,
            goalConfig: weeklyConfig,
            sessions: prevSessions,
          ),
        );
        final brokenState = brokenContainer.read(streakProvider);
        expect(brokenState.streakCount, 0);
        expect(brokenState.streakFreezes, 0);
        expect(brokenState.lostStreakCount, 5);
        expect(brokenState.streakLostAt, isNotNull);
      });
    });

    group('buyItem', () {
      test('buys streak freeze with enough crystals and fails when insufficient', () async {
        final price = RemoteConfigService.current.freezePrice;
        final container = await createSeededContainer(
          StreakState(
            crystals: price + 20,
            streakFreezes: 1,
          ),
        );
        final notifier = container.read(streakProvider.notifier);

        final bought = await notifier.buyItem('freeze');
        expect(bought, isTrue);
        expect(container.read(streakProvider).crystals, 20);
        expect(container.read(streakProvider).streakFreezes, 2);

        final failed = await notifier.buyItem('freeze');
        expect(failed, isFalse);
        expect(container.read(streakProvider).crystals, 20);
        expect(container.read(streakProvider).streakFreezes, 2);
      });
    });

    group('claimAdReward', () {
      test('awards crystals up to daily cap and blocks once cap is reached', () async {
        final container = await createSeededContainer(
          const StreakState(crystals: 10),
        );
        final notifier = container.read(streakProvider.notifier);

        expect(notifier.remainingAdRewardsToday, logic.maxRewardedAdsPerDay);

        for (var i = 0; i < logic.maxRewardedAdsPerDay; i++) {
          final ok = await notifier.claimAdReward();
          expect(ok, isTrue);
        }

        expect(
          container.read(streakProvider).crystals,
          10 + logic.maxRewardedAdsPerDay * logic.rewardedAdCrystals,
        );
        expect(notifier.remainingAdRewardsToday, 0);

        final blocked = await notifier.claimAdReward();
        expect(blocked, isFalse);
        expect(
          container.read(streakProvider).crystals,
          10 + logic.maxRewardedAdsPerDay * logic.rewardedAdCrystals,
        );
      });
    });

    group('generateDailyQuests', () {
      test('generates quests for a new day and auto-claims previous unclaimed completed quests', () async {
        final now = DateTime.now();
        final todayStr = '${now.year}-${now.month}-${now.day}';
        final yesterday = DateTime(now.year, now.month, now.day - 1);
        final yesterdayStr =
            '${yesterday.year}-${yesterday.month}-${yesterday.day}';

        final container = await createSeededContainer(
          StreakState(
            xp: 100,
            weeklyXp: 40,
            weekStartDate: logic.weekStart(now),
            crystals: 15,
            questDate: yesterdayStr,
            dailyQuests: [
              DailyQuest(
                id: 'min_15',
                title: 'Тренируйся 15 минут',
                xpReward: 50,
                isCompleted: true,
                isRewardClaimed: false,
                chestRarity: ChestRarity.common,
              ),
              DailyQuest(
                id: 'lesson_1',
                title: 'Пройди 1 урок на карте пути',
                xpReward: 60,
                isCompleted: true,
                isRewardClaimed: true,
                chestRarity: ChestRarity.rare,
              ),
              DailyQuest(
                id: 'double',
                title: 'Заверши 2 тренировки за день',
                xpReward: 150,
                isCompleted: false,
                isRewardClaimed: false,
              ),
            ],
          ),
        );

        final notifier = container.read(streakProvider.notifier);
        final state = container.read(streakProvider);

        expect(state.questDate, todayStr);
        expect(state.dailyQuests.length, 3);
        expect(state.dailyQuests.every((q) => !q.isCompleted && !q.isRewardClaimed), isTrue);

        // Only the completed & unclaimed quest (50 XP, common chest 10..20 gems) was auto-claimed.
        expect(state.xp, 150);
        expect(state.weeklyXp, 90);
        expect(state.crystals, inInclusiveRange(25, 35));

        final summary = notifier.takeAutoClaimed();
        expect(summary, isNotNull);
        expect(summary!.xp, 50);
        expect(summary.gems, inInclusiveRange(10, 20));
        expect(notifier.takeAutoClaimed(), isNull);

        // Calling generateDailyQuests again on the same day preserves current quests.
        final firstIds = state.dailyQuests.map((q) => q.id).toList();
        notifier.generateDailyQuests(syncCloud: false);
        await pumpEventQueue();
        expect(
          container.read(streakProvider).dailyQuests.map((q) => q.id).toList(),
          firstIds,
        );
      });
    });
  });

  group('ThemeModeNotifier', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('fitstreak_theme_test_');
      Hive.init(tempDir.path);
    });

    tearDown(() async {
      await Hive.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('defaults to dark, toggles and sets theme mode, and persists to Hive', () async {
      await StorageService.openPrefsBox();
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(themeModeProvider.notifier);
      await pumpEventQueue();
      expect(container.read(themeModeProvider), ThemeMode.dark);

      await notifier.toggle();
      expect(container.read(themeModeProvider), ThemeMode.light);

      final box = await StorageService.openPrefsBox();
      expect(box.get('app_theme_mode'), 'light');

      await notifier.setThemeMode(ThemeMode.dark);
      expect(container.read(themeModeProvider), ThemeMode.dark);
      expect(box.get('app_theme_mode'), 'dark');
    });

    test('loads previously saved light theme mode from Hive', () async {
      final box = await StorageService.openPrefsBox();
      await box.put('app_theme_mode', 'light');

      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(themeModeProvider.notifier);
      await pumpEventQueue();
      expect(container.read(themeModeProvider), ThemeMode.light);
    });
  });

  group('WorkoutNote', () {
    test('toJson / fromJson round-trip preserves all fields', () {
      final dt = DateTime(2026, 12, 9, 18, 45, 30);
      final note = WorkoutNote(
        type: 'Силовая',
        text: 'Отличная тренировка, +2 повторения',
        date: dt,
      );

      final json = note.toJson();
      expect(json['type'], 'Силовая');
      expect(json['text'], 'Отличная тренировка, +2 повторения');
      expect(json['date'], dt.toIso8601String());

      final restored = WorkoutNote.fromJson(json);
      expect(restored.type, note.type);
      expect(restored.text, note.text);
      expect(restored.date, note.date);
    });
  });

  group('GoalLogic DST-safe idleDays calculation', () {
    test('counts calendar days accurately across spring DST dates', () {
      const cfg = GoalConfig(
        streakMode: StreakMode.weekly,
        weeklyWorkoutsTarget: 4,
        weeklyMinutesTarget: 60,
      );

      // EU spring-forward DST date is 2026-03-29 (23-hour day).
      // Two sessions in prev week (2026-03-23..2026-03-29) keep prevCount*2 >= target
      // so weakPrevWeek is false and only idleDays >= 4 can trigger decrease.
      // 2026-03-28 23:00 -> 2026-04-01 01:00 is 4 calendar days (idleDays == 4),
      // even though elapsed duration is ~3 days 2 hours (or 3d 1h under DST).
      final fourCalendarDaysSessions = [
        WorkoutSession(
          date: DateTime(2026, 3, 27, 10, 0),
          type: 'Силовая',
          durationSeconds: 900,
        ),
        WorkoutSession(
          date: DateTime(2026, 3, 28, 23, 0),
          type: 'Кардио',
          durationSeconds: 900,
        ),
      ];
      final suggestionEu = evaluateGoalAdaptation(
        fourCalendarDaysSessions,
        cfg,
        DateTime(2026, 4, 1, 1, 0),
      );
      expect(suggestionEu, isNotNull);
      expect(suggestionEu!.kind, GoalAdaptationKind.decrease);

      // US spring-forward DST date is 2026-03-08 (23-hour day).
      // 2026-03-07 22:00 -> 2026-03-11 08:00 is 4 calendar days (idleDays == 4).
      final usDstSessions = [
        WorkoutSession(
          date: DateTime(2026, 3, 6, 10, 0),
          type: 'Кардио',
          durationSeconds: 900,
        ),
        WorkoutSession(
          date: DateTime(2026, 3, 7, 22, 0),
          type: 'Силовая',
          durationSeconds: 900,
        ),
      ];
      final suggestionUs = evaluateGoalAdaptation(
        usDstSessions,
        cfg,
        DateTime(2026, 3, 11, 8, 0),
      );
      expect(suggestionUs, isNotNull);
      expect(suggestionUs!.kind, GoalAdaptationKind.decrease);

      // Exactly 3 calendar days (2026-03-29 -> 2026-04-01) with 2 prev-week sessions:
      // weakPrevWeek is false and idleDays == 3 < 4, so no decrease suggestion.
      final threeCalendarDaysSessions = [
        WorkoutSession(
          date: DateTime(2026, 3, 27, 10, 0),
          type: 'Силовая',
          durationSeconds: 900,
        ),
        WorkoutSession(
          date: DateTime(2026, 3, 29, 8, 0),
          type: 'Йога',
          durationSeconds: 900,
        ),
      ];
      expect(
        evaluateGoalAdaptation(
          threeCalendarDaysSessions,
          cfg,
          DateTime(2026, 4, 1, 22, 0),
        ),
        isNull,
      );
    });
  });
}
