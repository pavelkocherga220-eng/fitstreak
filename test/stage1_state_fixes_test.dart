import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/models/daily_quest.dart';
import 'package:fitstreak/models/goal_config.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/workout_session.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/services/pro_cache_service.dart';
import 'package:fitstreak/services/storage_service.dart';

import 'helpers/in_memory_secure_key_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('fitstreak_stage1_fixes_');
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

  group('Fix 1: openChest double-open race', () {
    test('marks quest claimed synchronously before awaits and prevents double claim', () async {
      final now = DateTime.now();
      final todayStr = '${now.year}-${now.month}-${now.day}';
      final staleQuest = DailyQuest(
        id: 'min_15',
        title: 'Тренируйся 15 минут',
        xpReward: 50,
        isCompleted: true,
        isRewardClaimed: false,
        chestRarity: ChestRarity.rare,
      );
      final seeded = StreakState(
        questDate: todayStr,
        lastGapProcessedDate: DateTime.utc(now.year, now.month, now.day),
        dailyQuests: [
          staleQuest,
          DailyQuest(id: 'lesson_1', title: 'Урок', xpReward: 60),
          DailyQuest(id: 'type_Силовая', title: 'Силовая', xpReward: 50),
        ],
      );

      final box = await StorageService.open();
      await box.put('fitstreak_data', seeded.toJson());

      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      final firstFuture = notifier.openChest(staleQuest);

      // Synchronous update must already be reflected before awaiting saveAll/backend.
      final midState = container.read(streakProvider);
      final claimedQuest =
          midState.dailyQuests.firstWhere((q) => q.id == staleQuest.id);
      expect(claimedQuest.isRewardClaimed, isTrue);
      expect(midState.xp, 50);
      expect(midState.crystals, inInclusiveRange(30, 50));

      // Second concurrent call with the same stale quest object must be a no-op.
      final secondFuture = notifier.openChest(staleQuest);
      final results = await Future.wait([firstFuture, secondFuture]);

      expect(results[0].gems, inInclusiveRange(30, 50));
      expect(results[1].gems, 0);
      expect(results[1].leveledUp, isFalse);

      final finalState = container.read(streakProvider);
      expect(finalState.crystals, results[0].gems);
      expect(finalState.xp, 50);
      expect(finalState.weeklyXp, 50);

      // Non-existent quest returns 0 gems.
      final missingRes = await notifier.openChest(
        DailyQuest(
          id: 'non_existent',
          title: 'Fake',
          xpReward: 999,
          isCompleted: true,
          chestRarity: ChestRarity.legendary,
        ),
      );
      expect(missingRes.gems, 0);
      expect(container.read(streakProvider).xp, 50);
    });
  });

  group('Fix 2: Hive startup mutation race', () {
    test('grantMonthlyProFreezesIfNeeded waits for ready and does not overwrite Hive with defaults', () async {
      final now = DateTime.now();
      final seeded = StreakState(
        xp: 420,
        streakCount: 9,
        streakFreezes: 3,
        userName: 'ProAthlete',
        questDate: '${now.year}-${now.month}-${now.day}',
        dailyQuests: [
          DailyQuest(id: 'q1', title: 'Q1', xpReward: 50),
          DailyQuest(id: 'q2', title: 'Q2', xpReward: 50),
          DailyQuest(id: 'q3', title: 'Q3', xpReward: 50),
        ],
      );
      final box = await StorageService.open();
      await box.put('fitstreak_data', seeded.toJson());

      final container = ProviderContainer(
        overrides: [
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'google_play', billingEnabled: true),
          ),
          preloadedProStatusProvider.overrideWithValue(true),
        ],
      );
      addTearDown(container.dispose);

      // Trigger grant immediately before awaiting notifier.ready.
      final notifier = container.read(streakProvider.notifier);
      final granted = await notifier.grantMonthlyProFreezesIfNeeded(
        now: DateTime(2026, 12, 15),
      );

      expect(granted, isTrue);
      final st = container.read(streakProvider);
      // Capped at Pro cap 4 per ADR 0007 (3 + 2 -> 4).
      expect(st.streakFreezes, 4);
      expect(st.xp, 420);
      expect(st.streakCount, 9);
      expect(st.userName, 'ProAthlete');

      final stored = Map<String, dynamic>.from(box.get('fitstreak_data') as Map);
      expect(stored['xp'], 420);
      expect(stored['streak_freezes'], 4);
    });

    test('early saveAll waits for ready and preserves loaded state instead of writing defaults', () async {
      final now = DateTime.now();
      final seeded = StreakState(
        xp: 777,
        streakCount: 6,
        userName: 'Veteran',
        questDate: '${now.year}-${now.month}-${now.day}',
        dailyQuests: [
          DailyQuest(id: 'q1', title: 'Q1', xpReward: 50),
          DailyQuest(id: 'q2', title: 'Q2', xpReward: 50),
          DailyQuest(id: 'q3', title: 'Q3', xpReward: 50),
        ],
      );
      final box = await StorageService.open();
      await box.put('fitstreak_data', seeded.toJson());

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(streakProvider.notifier);
      await notifier.saveAll(cloud: false);

      expect(container.read(streakProvider).xp, 777);
      expect(container.read(streakProvider).userName, 'Veteran');
      final stored = Map<String, dynamic>.from(box.get('fitstreak_data') as Map);
      expect(stored['xp'], 777);
      expect(stored['user_name'], 'Veteran');
    });

    test('early saveAll does not overwrite corrupted Hive data after _loadDataImpl fails', () async {
      final box = await StorageService.open();
      const corrupted = '{{{corrupt-json';
      await box.put('fitstreak_data', corrupted);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(streakProvider.notifier);
      await notifier.saveAll(cloud: false);

      expect(notifier.loadFailed, isTrue);
      expect(container.read(loadFailedProvider), isTrue);
      expect(box.get('fitstreak_data'), corrupted);
      expect(box.get('fitstreak_data_backup'), corrupted);
    });
  });

  group('Fix 3: updateGoalConfig streak mode switch', () {
    test('daily->weekly recomputes weekly streak from sessions, clears lastGapProcessedDate, does not inflate maxStreak', () async {
      final now = DateTime.now();
      final todayUtc = DateTime.utc(now.year, now.month, now.day);
      final seeded = StreakState(
        streakCount: 30,
        maxStreak: 30,
        lastCompletionDate: now,
        lastGapProcessedDate: todayUtc,
        goalConfig: const GoalConfig(
          streakMode: StreakMode.daily,
          weeklyWorkoutsTarget: 4,
        ),
        sessions: [
          WorkoutSession(id: 's1', date: now, type: 'Силовая', durationSeconds: 600),
        ],
      );
      final box = await StorageService.open();
      await box.put('fitstreak_data', seeded.toJson());

      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      await notifier.updateGoalConfig(
        const GoalConfig(
          streakMode: StreakMode.weekly,
          weeklyWorkoutsTarget: 4,
        ),
      );

      final after = container.read(streakProvider);
      expect(after.goalConfig.streakMode, StreakMode.weekly);
      expect(after.streakCount, 0);
      expect(after.maxStreak, 30);
      expect(after.lastGapProcessedDate, isNull);
    });

    test('weekly->daily recomputes daily streak from sessions, prevents milestone exploit, does not increase maxStreak', () async {
      final now = DateTime.now();
      final yesterday = now.subtract(const Duration(days: 1));
      final todayUtc = DateTime.utc(now.year, now.month, now.day);
      final seeded = StreakState(
        streakCount: 8,
        maxStreak: 8,
        lastCompletionDate: now,
        lastGapProcessedDate: todayUtc,
        goalConfig: const GoalConfig(
          streakMode: StreakMode.weekly,
          weeklyWorkoutsTarget: 2,
        ),
        sessions: [
          WorkoutSession(id: 'y1', date: yesterday, type: 'Силовая', durationSeconds: 600),
          WorkoutSession(id: 't1', date: now, type: 'Кардио', durationSeconds: 600),
        ],
      );
      final box = await StorageService.open();
      await box.put('fitstreak_data', seeded.toJson());

      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      await notifier.updateGoalConfig(
        const GoalConfig(
          streakMode: StreakMode.daily,
          weeklyWorkoutsTarget: 2,
        ),
      );

      final after = container.read(streakProvider);
      expect(after.goalConfig.streakMode, StreakMode.daily);
      expect(after.streakCount, 2);
      expect(after.maxStreak, 8);
      expect(after.lastGapProcessedDate, isNull);

      // Verify 7-day milestone exploit is blocked.
      final milestoneReward = await notifier.claimDailyMilestoneReward(7);
      expect(milestoneReward.xp, 0);
      expect(milestoneReward.crystals, 0);
    });

    test('mode switch never increases maxStreak even when recomputed streak exceeds maxStreak', () async {
      final now = DateTime.now();
      final thisMonday = DateTime(now.year, now.month, now.day - (now.weekday - 1), 10);
      final lastMonday = thisMonday.subtract(const Duration(days: 7));
      final seeded = StreakState(
        streakCount: 1,
        maxStreak: 1,
        lastCompletionDate: now,
        goalConfig: const GoalConfig(
          streakMode: StreakMode.daily,
          weeklyWorkoutsTarget: 2,
        ),
        sessions: [
          WorkoutSession(id: 'l1', date: lastMonday, type: 'Силовая', durationSeconds: 600),
          WorkoutSession(id: 'l2', date: lastMonday.add(const Duration(days: 1)), type: 'Силовая', durationSeconds: 600),
          WorkoutSession(id: 'c1', date: thisMonday, type: 'Силовая', durationSeconds: 600),
          WorkoutSession(id: 'c2', date: thisMonday.add(const Duration(milliseconds: 1000)), type: 'Силовая', durationSeconds: 600),
        ],
      );
      final box = await StorageService.open();
      await box.put('fitstreak_data', seeded.toJson());

      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      await notifier.updateGoalConfig(
        const GoalConfig(
          streakMode: StreakMode.weekly,
          weeklyWorkoutsTarget: 2,
        ),
      );

      final after = container.read(streakProvider);
      expect(after.streakCount, 2);
      expect(after.maxStreak, 1);
    });
  });

  group('Fix 4: importJson after _loadFailed', () {
    test('returns false and protects Hive/backup when _loadFailed is true', () async {
      final box = await StorageService.open();
      const corrupted = '{{{corrupt-json';
      await box.put('fitstreak_data', corrupted);

      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      expect(notifier.loadFailed, isTrue);
      expect(container.read(loadFailedProvider), isTrue);

      final payload = jsonEncode(
        const StreakState(userName: 'ImportedUser', xp: 5000).toJson(),
      );
      final ok = await notifier.importJson(payload);

      expect(ok, isFalse);
      expect(notifier.loadFailed, isTrue);
      expect(container.read(loadFailedProvider), isTrue);
      expect(container.read(streakProvider).userName, 'Атлет');

      expect(box.get('fitstreak_data'), corrupted);
      expect(box.get('fitstreak_data_backup'), corrupted);
    });

    test('returns true and merges safe settings when _loadFailed is false', () async {
      final now = DateTime.now();
      final box = await StorageService.open();
      await box.put(
        'fitstreak_data',
        StreakState(
          xp: 300,
          userName: 'Original',
          questDate: '${now.year}-${now.month}-${now.day}',
          dailyQuests: [
            DailyQuest(id: 'q1', title: 'Q1', xpReward: 50),
            DailyQuest(id: 'q2', title: 'Q2', xpReward: 50),
            DailyQuest(id: 'q3', title: 'Q3', xpReward: 50),
          ],
        ).toJson(),
      );

      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      final payload = jsonEncode(
        const StreakState(userName: 'RestoredName', xp: 99999).toJson(),
      );
      final ok = await notifier.importJson(payload);

      expect(ok, isTrue);
      final st = container.read(streakProvider);
      expect(st.userName, 'RestoredName');
      expect(st.xp, 300); // Economy fields are not overwritten by safe import.
    });
  });
}
