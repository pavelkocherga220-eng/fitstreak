import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/l10n/app_strings.dart';
import 'package:fitstreak/logic/goal_logic.dart' as goal_logic;
import 'package:fitstreak/logic/notification_plan.dart';
import 'package:fitstreak/logic/quest_logic.dart' as quest_logic;
import 'package:fitstreak/logic/streak_logic.dart' as logic;
import 'package:fitstreak/logic/workout_session_logic.dart' as session_logic;
import 'package:fitstreak/models/daily_quest.dart';
import 'package:fitstreak/models/goal_config.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/workout_session.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/services/remote_config_service.dart';
import 'package:fitstreak/services/streak_repository.dart';
import 'package:fitstreak/services/subscription_service.dart';
import 'package:fitstreak/widgets/victory_story_card.dart';

class _InMemoryRepo implements StreakRepository {
  Map<String, dynamic>? raw;
  dynamic backup;
  String? owner;
  String? proMonth;

  @override
  Future<void> clearAll({bool clearOwner = true}) async {
    raw = null;
    backup = null;
    if (clearOwner) owner = null;
  }

  @override
  Future<dynamic> readBackupState() async => backup;

  @override
  Future<String?> readLastOwner() async => owner;

  @override
  Future<String?> readProFreezesMonth() async => proMonth;

  @override
  Future<dynamic> readRawState() async => raw;

  @override
  Future<void> writeBackupState(dynamic data) async {
    backup = data;
  }

  @override
  Future<void> writeLastOwner(String uid) async {
    owner = uid;
  }

  @override
  Future<void> writePrevOwnerBackup([dynamic data]) async {
    backup = data ?? raw;
  }

  @override
  Future<void> writeProFreezesMonth(String monthKey) async {
    proMonth = monthKey;
  }

  @override
  Future<void> writeStateWithBackup(Map<String, dynamic> data) async {
    backup = raw == null ? null : Map<String, dynamic>.from(raw!);
    raw = Map<String, dynamic>.from(data);
  }
}

class _FixedSubNotifier extends SubscriptionNotifier {
  final SubscriptionState _fixed;
  _FixedSubNotifier(this._fixed);

  @override
  SubscriptionState build() => _fixed;
}

void main() {
  group('Ticket #37: Tight Crystal Economy', () {
    test('RemoteConfig and streak_logic defaults match ADR 0006', () {
      const rc = RemoteConfigValues();
      expect(rc.freezePrice, 250);
      expect(rc.xpBoostPrice, 150);
      expect(rc.streakRepairCost, 500);
      expect(RemoteConfigValues.defaultsMap['freeze_price'], 250);
      expect(RemoteConfigValues.defaultsMap['xp_boost_price'], 150);
      expect(RemoteConfigValues.defaultsMap['streak_repair_cost'], 500);

      expect(logic.streakRepairCost, 500);
      expect(logic.streakRepairWindow, const Duration(hours: 48));
      expect(logic.rewardedAdCrystals, 10);
      expect(logic.maxRewardedAdsPerDay, 2);
      expect(logic.maxFreeFreezes, 2);
      expect(logic.maxProFreezes, 4);
      expect(logic.xpBoostDuration, const Duration(minutes: 30));
    });

    test('StreakState starts with 0 freezes while preserving legacy v1.0 balances', () {
      const fresh = StreakState();
      expect(fresh.streakFreezes, 0);

      final missingFreezes = StreakState.fromJson(const {'crystals': 420});
      expect(missingFreezes.streakFreezes, 0);
      expect(missingFreezes.crystals, 420);

      final legacy = StreakState.fromJson(const {
        'crystals': 950,
        'streak_freezes': 3,
      });
      expect(legacy.crystals, 950);
      expect(legacy.streakFreezes, 3);
    });

    test('quest chest drops average ~26 crystals per day across 3 quests', () {
      final rng = Random(42);
      var totalGems = 0;
      const days = 5000;
      for (var d = 0; d < days; d++) {
        for (var q = 0; q < 3; q++) {
          final rarity = quest_logic.rollChestRarity(rng);
          totalGems += quest_logic.rollChestGems(rarity, rng);
        }
      }
      final avgPerDay = totalGems / days;
      expect(avgPerDay, inInclusiveRange(23.0, 29.0));

      expect(quest_logic.rollChestGems(ChestRarity.common, Random(0)), inInclusiveRange(5, 8));
      expect(quest_logic.rollChestGems(ChestRarity.rare, Random(0)), inInclusiveRange(9, 12));
      expect(quest_logic.rollChestGems(ChestRarity.epic, Random(0)), inInclusiveRange(14, 20));
      expect(quest_logic.rollChestGems(ChestRarity.legendary, Random(0)), inInclusiveRange(25, 35));
    });

    test('canonical milestone scale is {3, 7, 14, 30, 60, 100} and weekly challenge rewards +150 XP / +25 crystals', () {
      expect(
        goal_logic.dailyStreakMilestones.map((m) => m.days).toList(),
        [3, 7, 14, 30, 60, 100],
      );
      expect(
        goal_logic.dailyStreakMilestones.map((m) => m.rewardCrystals).toList(),
        [10, 20, 50, 120, 250, 500],
      );

      final weekly = goal_logic.computeWeeklyProgress(
        const [],
        const StreakState().goalConfig,
        DateTime(2026, 12, 9, 12),
      );
      expect(weekly.rewardXp, 150);
      expect(weekly.rewardCrystals, 25);
    });

    test('buyItem enforces freeze cap (2 Free / 4 real Pro) and activates 30-min xp_boost', () async {
      final repo = _InMemoryRepo()
        ..raw = const StreakState(crystals: 2000, streakFreezes: 1).toJson();
      final freeContainer = ProviderContainer(
        overrides: [
          streakRepositoryProvider.overrideWithValue(repo),
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'rustore', billingEnabled: false),
          ),
        ],
      );
      addTearDown(freeContainer.dispose);
      final freeNotifier = freeContainer.read(streakProvider.notifier);
      await freeNotifier.ready;

      expect(await freeNotifier.buyItem('freeze'), isTrue);
      expect(freeContainer.read(streakProvider).streakFreezes, 2);
      expect(freeContainer.read(streakProvider).crystals, 1750);
      // At Free cap (2) — blocked even though BILLING_ENABLED=false
      expect(await freeNotifier.buyItem('freeze'), isFalse);
      expect(freeContainer.read(streakProvider).streakFreezes, 2);
      expect(freeContainer.read(streakProvider).crystals, 1750);

      // Buy 2x XP boost -> expires in ~30 min
      expect(await freeNotifier.buyItem('xp_boost'), isTrue);
      final boosted = freeContainer.read(streakProvider);
      expect(boosted.hasXpBoost, isTrue);
      expect(boosted.xpBoostExpiresAt, isNotNull);
      expect(boosted.crystals, 1600);
      expect(
        boosted.xpBoostExpiresAt!.difference(DateTime.now()).inMinutes,
        inInclusiveRange(28, 31),
      );

      // Real Pro subscriber with BILLING_ENABLED=true gets cap 4
      final proRepo = _InMemoryRepo()
        ..raw = const StreakState(crystals: 2000, streakFreezes: 2).toJson();
      final proContainer = ProviderContainer(
        overrides: [
          streakRepositoryProvider.overrideWithValue(proRepo),
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'google_play', billingEnabled: true),
          ),
          subscriptionProvider.overrideWith(
            () => _FixedSubNotifier(const SubscriptionState(isPro: true)),
          ),
        ],
      );
      addTearDown(proContainer.dispose);
      final proNotifier = proContainer.read(streakProvider.notifier);
      await proNotifier.ready;

      expect(await proNotifier.buyItem('freeze'), isTrue);
      expect(await proNotifier.buyItem('freeze'), isTrue);
      expect(proContainer.read(streakProvider).streakFreezes, 4);
      expect(await proNotifier.buyItem('freeze'), isFalse);
    });

    test('DailyQuest.localizedTitle aligns all canonical quest_logic IDs in EN', () {
      final en = AppStrings('en');
      final cases = <String, String>{
        'lesson_1': 'Complete 1 lesson on the Path',
        'lesson_clean': 'Finish a lesson without skipping exercises',
        'min_15': 'Train for at least 15 minutes today',
        'min_30': 'Train for at least 30 minutes today',
        'double': 'Complete 2 workouts today',
        'early': 'Complete a morning workout (before 12:00)',
        'night': 'Complete an evening workout (after 20:00)',
        'type_Кардио': 'Complete a "Cardio" workout',
      };
      for (final entry in cases.entries) {
        final q = DailyQuest(id: entry.key, title: 'ru', xpReward: 50);
        expect(q.localizedTitle(en), entry.value, reason: 'id=${entry.key}');
      }
    });

    test('monthly_goal_champ only unlocks when monthly goal is actually completed', () {
      final now = DateTime(2026, 12, 9, 12);
      final singleWorkout = StreakState(
        totalWorkoutsCompleted: 1,
        streakCount: 1,
        goalConfig: const GoalConfig(weeklyWorkoutsTarget: 4),
        sessions: [
          WorkoutSession(date: now, type: 'Силовая', durationSeconds: 600),
        ],
      );
      final res1 = session_logic.evaluateAchievements(
        state: singleWorkout,
        achievements: session_logic.defaultAchievements,
        now: now,
      );
      expect(res1.regularUnlocked, isNot(contains('monthly_goal_champ')));

      final sixteenSessions = List.generate(
        16,
        (i) => WorkoutSession(
          date: DateTime(2026, 12, 1 + (i % 28), 10),
          type: 'Силовая',
          durationSeconds: 600,
        ),
      );
      final fullMonth = singleWorkout.copyWith(
        totalWorkoutsCompleted: 16,
        sessions: sixteenSessions,
      );
      final res2 = session_logic.evaluateAchievements(
        state: fullMonth,
        achievements: session_logic.defaultAchievements,
        now: now,
      );
      expect(res2.regularUnlocked, contains('monthly_goal_champ'));
    });

    test('EffortTracker lives in StreakState (last 10) with ease-off (2x hard) and pace-up (3x easy)', () {
      final initial = const StreakState();
      final list = <String>[
        'just_right',
        'easy',
        'easy',
        'easy',
        'hard',
        'easy',
        'easy',
        'easy',
        'hard',
        'hard',
        'hard',
      ];
      final restored = StreakState.fromJson({'recent_efforts': list});
      expect(restored.recentEfforts.length, 10);
      expect(
        EffortTracker.shouldSuggestEasierPace(restored.recentEfforts),
        isTrue,
      );

      final easyThree = [
        WorkoutEffort.easy,
        WorkoutEffort.easy,
        WorkoutEffort.easy,
      ];
      expect(EffortTracker.shouldSuggestHarderPace(easyThree), isTrue);
      expect(EffortTracker.shouldSuggestEasierPace(easyThree), isFalse);
      expect(initial.recentEfforts, isEmpty);
    });

    test('smart notifications schedule chest (18:00), rescue (20:00/22:00), league end (~4h) and respect rest days', () {
      // Rest day (Wednesday = 2 not in plannedWorkouts {0, 3}) with 0 streak -> quiet!
      final restDayNoStreak = buildNotificationPlan(
        now: DateTime(2026, 12, 9, 10, 0), // Wednesday
        dailyTimes: const [TimeOfDay(hour: 19, minute: 30)],
        skipToday: false,
        isEn: false,
        streakCount: 0,
        enableEveningRescue: true,
        streakFreezes: 0,
        isWeeklyStreak: false,
        plannedWorkouts: const {0: 'Силовая', 3: 'Кардио'},
        hasUnclaimedChest: true,
        weeklyXp: 100,
      );
      expect(restDayNoStreak.where((n) => n.isRescue), isEmpty);
      expect(restDayNoStreak.where((n) => n.id == kChestReminderNotificationId), isEmpty);

      // Rest day WITH active daily streak & 0 freezes -> rescue still fires at 20:00 and 22:00!
      final restDayAtRisk = buildNotificationPlan(
        now: DateTime(2026, 12, 9, 10, 0), // Wednesday
        dailyTimes: const [],
        skipToday: false,
        isEn: false,
        streakCount: 5,
        enableEveningRescue: true,
        streakFreezes: 0,
        isWeeklyStreak: false,
        plannedWorkouts: const {0: 'Силовая'},
        hasUnclaimedChest: true,
        weeklyXp: 0,
      );
      expect(restDayAtRisk.any((n) => n.id == kStreakRescueNotificationId && n.scheduledAt.hour == 20), isTrue);
      expect(restDayAtRisk.any((n) => n.id == kStreakRescueLateNotificationId && n.scheduledAt.hour == 22), isTrue);
      // Ticket #53: hard anti-spam cap <= 2 system notifications per day; chest still fires when rescue doesn't occupy both slots.
      expect(restDayAtRisk.length, lessThanOrEqualTo(kMaxSystemNotificationsPerDay));
      final restDayChest = buildNotificationPlan(
        now: DateTime(2026, 12, 9, 10, 0), // Wednesday
        dailyTimes: const [],
        skipToday: false,
        isEn: false,
        streakCount: 5,
        enableEveningRescue: false,
        streakFreezes: 0,
        isWeeklyStreak: false,
        plannedWorkouts: const {0: 'Силовая'},
        hasUnclaimedChest: true,
        weeklyXp: 0,
      );
      expect(restDayChest.any((n) => n.id == kChestReminderNotificationId && n.scheduledAt.hour == 18), isTrue);

      // Sunday with weeklyXp > 0 -> league finale reminder ~4h before UTC 23:59 (19:59 UTC)
      final sundayUtc = DateTime.utc(2026, 12, 13, 12, 0);
      final sundayPlan = buildNotificationPlan(
        now: sundayUtc,
        dailyTimes: const [],
        skipToday: true,
        isEn: true,
        streakCount: 5,
        enableEveningRescue: true,
        weeklyXp: 250,
      );
      expect(
        sundayPlan.any((n) => n.id == kLeagueFinaleNotificationId),
        isTrue,
      );
    });

    test('personal_back_base has 24 distinct days in RU and EN with preserved pback_w*_d* IDs', () {
      final expectedIds = [
        for (var w = 1; w <= 4; w++)
          for (var d = 1; d <= 6; d++) 'pback_w${w}_d$d',
      ];
      for (final path in [
        'assets/data/courses_ru.json',
        'assets/data/courses_en.json',
      ]) {
        final data = jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
        final exercises = (data['exercises'] as List)
            .map((e) => (e as Map<String, dynamic>)['id'] as String)
            .toSet();
        final courses = data['courses'] as List;
        final back = courses.firstWhere(
          (c) => (c as Map<String, dynamic>)['id'] == 'personal_back_base',
        ) as Map<String, dynamic>;
        final lessons = back['lessons'] as List;
        expect(lessons.length, 24, reason: path);
        expect(
          lessons.map((l) => (l as Map<String, dynamic>)['id']).toList(),
          expectedIds,
          reason: path,
        );
        expect(
          lessons.map((l) => (l as Map<String, dynamic>)['title']).toSet().length,
          24,
          reason: path,
        );
        expect(
          lessons.map((l) {
            final steps = (l as Map<String, dynamic>)['steps'] as List;
            for (final step in steps) {
              final exId = (step as Map<String, dynamic>)['exercise_id'] as String;
              expect(exercises, contains(exId), reason: '$path missing $exId');
            }
            return steps.map((s) => (s as Map<String, dynamic>)['exercise_id']).join(',');
          }).toSet().length,
          24,
          reason: path,
        );
      }
    });
  });
}
