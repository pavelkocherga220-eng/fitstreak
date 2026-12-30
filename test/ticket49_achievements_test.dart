import 'dart:io';

import 'package:clock/clock.dart';
import 'package:fitstreak/logic/achievement_tier_logic.dart';
import 'package:fitstreak/logic/workout_session_logic.dart';
import 'package:fitstreak/models/achievement_tier.dart';
import 'package:fitstreak/models/daily_quest.dart';
import 'package:fitstreak/models/league_division.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/workout_session.dart';
import 'package:fitstreak/providers/streak_cloud_sync.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/achievements_screen.dart';
import 'package:fitstreak/services/storage_service.dart';
import 'package:fitstreak/services/streak_repository.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'helpers/in_memory_secure_key_store.dart';

class _InMemoryRepo implements StreakRepository {
  Map<String, dynamic>? raw;
  dynamic backup;
  String? owner;
  String? proMonth;
  Duration writeDelay = Duration.zero;
  int writes = 0;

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
    if (writeDelay > Duration.zero) {
      await Future<void>.delayed(writeDelay);
    }
    writes++;
    backup = raw == null ? null : Map<String, dynamic>.from(raw!);
    raw = Map<String, dynamic>.from(data);
  }
}

class _ThrowingRepo extends _InMemoryRepo {
  @override
  Future<dynamic> readRawState() async {
    throw const StorageKeyException('corrupted keystore');
  }
}

void main() {
  group('Ticket #49 Slice 1: Catalog, progress & legacy migration', () {
    test('defines 7 tracks with 5 tiers and exact 10/20/35/50/80 rewards', () {
      expect(defaultAchievementTracks.length, 7);
      expect(achievementTierRewards, [10, 20, 35, 50, 80]);

      final ids = defaultAchievementTracks.map((t) => t.id).toSet();
      expect(
        ids,
        equals({
          'streak',
          'total_xp',
          'workouts',
          'quests',
          'league',
          'time_of_day',
          'lessons',
        }),
      );

      for (final track in defaultAchievementTracks) {
        expect(track.thresholds.length, 5);
        for (var i = 1; i < track.thresholds.length; i++) {
          expect(track.thresholds[i], greaterThan(track.thresholds[i - 1]));
        }
        expect(track.svgIconAsset, startsWith('assets/icons/'));
      }
    });

    test('parses legacy v1.0/v2.0 JSON safely with backward-compatible defaults', () {
      final legacyJson = <String, dynamic>{
        'schema_version': 1,
        'streak_count': 14,
        'max_streak': 14,
        'xp': 2200,
        'crystals': 120,
        'total_workouts_completed': 12,
        'league_division': 'gold',
        'completed_lesson_ids': ['l1', 'l2', 'l3', 'l4', 'l5'],
        'regular_achievements': ['first', 'week', 'two_weeks'],
        'unlocked_achievements': ['night_owl'],
      };

      final parsed = StreakState.fromJson(legacyJson);
      expect(parsed.claimedAchievementTiers, isEmpty);
      expect(parsed.totalQuestsCompleted, 0);
      expect(parsed.highestLeagueDivision, 0);
      expect(parsed.leaguePodiums, 0);
      expect(parsed.morningEveningWorkoutsCount, 0);
      expect(parsed.regularUnlocked, {'first', 'week', 'two_weeks'});
      expect(parsed.unlockedAchievements, {'night_owl'});
    });

    test('migrates legacy IDs & historical sessions idempotently without losing history', () {
      final legacyState = StreakState(
        streakCount: 0,
        maxStreak: 0,
        xp: 5500,
        crystals: 100,
        totalWorkoutsCompleted: 0,
        leagueDivision: 'sapphire',
        completedLessonIds: {'l1', 'l2', 'l3', 'l4', 'l5', 'l6'},
        regularUnlocked: {'first', 'week', 'two_weeks'},
        unlockedAchievements: {'night_owl', 'marathoner'},
        dailyQuests: [
          DailyQuest(id: 'early', title: 'Early', xpReward: 50, isCompleted: true),
          DailyQuest(id: 'min_15', title: '15m', xpReward: 50, isCompleted: true),
          DailyQuest(id: 'double', title: '2x', xpReward: 150, isCompleted: false),
        ],
        sessions: [
          WorkoutSession(
            date: DateTime(2026, 12, 10, 7, 30),
            type: 'Кардио',
            durationSeconds: 900,
          ),
          WorkoutSession(
            date: DateTime(2026, 12, 11, 19, 15),
            type: 'Силовая',
            durationSeconds: 900,
          ),
          WorkoutSession(
            date: DateTime(2026, 12, 12, 14, 00), // afternoon -> not morning/evening
            type: 'Йога',
            durationSeconds: 600,
          ),
          WorkoutSession(
            date: DateTime(2026, 12, 13, 21, 00),
            type: 'Кардио',
            durationSeconds: 600,
          ),
        ],
      );

      final migrated1 = migrateAchievementState(legacyState);
      final migrated2 = migrateAchievementState(migrated1);

      // Idempotent
      expect(migrated2.toJson(), equals(migrated1.toJson()));

      // Legacy IDs & secrets preserved
      expect(migrated1.regularUnlocked, containsAll(['first', 'week', 'two_weeks']));
      expect(migrated1.unlockedAchievements, containsAll(['night_owl', 'marathoner']));

      // Historical metrics computed and claimable (not auto-spent or double-granted)
      expect(migrated1.crystals, 100);
      expect(migrated1.claimedAchievementTiers, isEmpty);
      expect(migrated1.totalQuestsCompleted, 2);
      expect(migrated1.highestLeagueDivision, 3); // sapphire
      expect(migrated1.morningEveningWorkoutsCount, 3); // 07:30, 19:15, 21:00

      final tracks = {
        for (final p in computeAllTrackProgress(migrated1)) p.track.id: p,
      };
      // 'two_weeks' legacy floor = 14 -> tiers 1 (3), 2 (7), 3 (14) reached!
      expect(tracks['streak']!.currentValue, 14);
      expect(tracks['streak']!.reachedTier, 3);
      expect(tracks['streak']!.canClaim, isTrue);

      // XP 5500 -> tiers 1 (500), 2 (2000), 3 (5000) reached
      expect(tracks['total_xp']!.reachedTier, 3);
      // 'first' + 4 sessions -> 4 workouts -> tier 1 (1) reached
      expect(tracks['workouts']!.reachedTier, 1);
      // 2 quests -> below tier 1 (3)
      expect(tracks['quests']!.reachedTier, 0);
      // sapphire -> div index 3 -> tier 3 reached
      expect(tracks['league']!.reachedTier, 3);
      // 3 morning/evening sessions -> tier 1 (3) reached
      expect(tracks['time_of_day']!.reachedTier, 1);
      // 6 lessons -> tier 2 (5) reached
      expect(tracks['lessons']!.reachedTier, 2);
    });

    test('claimAchievementTier awards 10/20/35/50/80 once per tier and never re-grants', () {
      var state = const StreakState(
        maxStreak: 65,
        crystals: 50,
      );

      final expectedRewards = [10, 20, 35, 50, 80];
      var expectedCrystals = 50;
      for (var tier = 1; tier <= 5; tier++) {
        final res = claimAchievementTier(state: state, trackId: 'streak');
        expect(res.claimedTier, tier);
        expect(res.crystals, expectedRewards[tier - 1]);
        expectedCrystals += expectedRewards[tier - 1];
        state = res.state;
        expect(state.crystals, expectedCrystals);
        expect(state.claimedAchievementTiers['streak'], tier);
      }

      // 6th claim does nothing
      final extra = claimAchievementTier(state: state, trackId: 'streak');
      expect(extra.crystals, 0);
      expect(extra.claimedTier, 0);
      expect(extra.state.crystals, expectedCrystals);

      // Re-running migration does not reset claimedAchievementTiers
      final afterMigration = migrateAchievementState(state);
      expect(afterMigration.claimedAchievementTiers['streak'], 5);
      final afterMigrationClaim = claimAchievementTier(
        state: afterMigration,
        trackId: 'streak',
      );
      expect(afterMigrationClaim.crystals, 0);
    });
  });

  group('Ticket #49 Slice 2: StreakNotifier lifecycle, re-entrancy & progression', () {
    late Directory hiveDir;

    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      hiveDir = await Directory.systemTemp.createTemp('fitstreak_t49_');
      Hive.init(hiveDir.path);
      StorageService.setInstanceForTesting(
        StorageService(
          keyStore: InMemorySecureKeyStore(),
          retryDelay: Duration.zero,
        ),
      );
    });

    tearDown(() async {
      StorageService.resetInstanceForTesting();
      await Hive.close();
      if (hiveDir.existsSync()) {
        await hiveDir.delete(recursive: true);
      }
    });

    test('loads legacy JSON, migrates idempotently, and blocks double-tap claim via guard', () async {
      final repo = _InMemoryRepo()
        ..raw = <String, dynamic>{
          'schema_version': 1,
          'streak_count': 7,
          'max_streak': 7,
          'xp': 600,
          'crystals': 50,
          'total_workouts_completed': 10,
          'league_division': 'gold',
          'completed_lesson_ids': ['l1', 'l2', 'l3', 'l4', 'l5'],
          'regular_achievements': ['first', 'week'],
          'unlocked_achievements': ['night_owl'],
          'last_completion_date': '2026-12-29T10:00:00.000',
          'quest_date': '2026-12-30',
          'daily_quests': [
            {'id': 'early', 'title': 'Early', 'xpReward': 50, 'isCompleted': true, 'isRewardClaimed': false},
            {'id': 'min_15', 'title': '15m', 'xpReward': 50, 'isCompleted': false, 'isRewardClaimed': false},
            {'id': 'double', 'title': '2x', 'xpReward': 150, 'isCompleted': false, 'isRewardClaimed': false},
          ],
          'sessions': [
            {
              'id': 's1',
              'date': '2026-12-29T08:00:00.000',
              'type': 'Кардио',
              'durationSeconds': 600,
            },
          ],
        };

      await withClock(Clock.fixed(DateTime(2026, 12, 30, 9, 0)), () async {
        final container = ProviderContainer(
          overrides: [streakRepositoryProvider.overrideWithValue(repo)],
        );
        addTearDown(container.dispose);

        final notifier = container.read(streakProvider.notifier);
        await notifier.ready;

        final loaded = container.read(streakProvider);
        expect(loaded.regularUnlocked, containsAll(['first', 'week']));
        expect(loaded.unlockedAchievements, contains('night_owl'));
        expect(loaded.crystals, 50); // No crystals granted before explicit Claim
        expect(loaded.highestLeagueDivision, LeagueDivision.gold.index);
        expect(loaded.morningEveningWorkoutsCount, 1);
        expect(loaded.totalQuestsCompleted, 1);

        // Simulate slow I/O and fire two concurrent claimAchievementTier calls
        repo.writeDelay = const Duration(milliseconds: 50);
        final f1 = notifier.claimAchievementTier(AchievementTrackIds.streak);
        final f2 = notifier.claimAchievementTier(AchievementTrackIds.streak);
        final results = await Future.wait([f1, f2]);

        expect(results[0].crystals, 10);
        expect(results[0].claimedTier, 1);
        expect(results[1].crystals, 0);
        expect(results[1].claimedTier, 0);
        expect(container.read(streakProvider).crystals, 60);
        expect(
          container.read(streakProvider).claimedAchievementTiers[AchievementTrackIds.streak],
          1,
        );

        // Second sequential claim gets Tier 2 (+20 crystals)
        repo.writeDelay = Duration.zero;
        final tier2 = await notifier.claimAchievementTier(AchievementTrackIds.streak);
        expect(tier2.crystals, 20);
        expect(tier2.claimedTier, 2);
        expect(container.read(streakProvider).crystals, 80);

        // Third claim cannot exceed reachedTier (2 for streak=7)
        final tier3 = await notifier.claimAchievementTier(AchievementTrackIds.streak);
        expect(tier3.crystals, 0);
        expect(container.read(streakProvider).crystals, 80);
      });
    });

    test('finishWorkout, evaluateQuests, markLessonCompleted and league settlement advance tracks & preserve secrets', () async {
      final repo = _InMemoryRepo()
        ..raw = <String, dynamic>{
          'schema_version': 1,
          'streak_count': 2,
          'max_streak': 2,
          'xp': 450,
          'crystals': 0,
          'total_workouts_completed': 0,
          'league_division': 'bronze',
          'season_week': '2026-12-21', // older week -> triggers pending league snapshot
          'weekly_xp': 500,
          'last_completion_date': '2026-12-29T08:00:00.000',
          'quest_date': '2026-12-30',
          'daily_quests': [
            {'id': 'early', 'title': 'Early', 'xpReward': 50, 'isCompleted': false, 'isRewardClaimed': false},
            {'id': 'lesson_1', 'title': 'Lesson', 'xpReward': 60, 'isCompleted': false, 'isRewardClaimed': false},
            {'id': 'double', 'title': '2x', 'xpReward': 150, 'isCompleted': false, 'isRewardClaimed': false},
          ],
        };

      await withClock(Clock.fixed(DateTime(2026, 12, 30, 8, 30)), () async {
        final container = ProviderContainer(
          overrides: [streakRepositoryProvider.overrideWithValue(repo)],
        );
        addTearDown(container.dispose);

        final notifier = container.read(streakProvider.notifier);
        await notifier.ready;

        // 1) Settle pending league season -> promotes & podium
        final summary = await notifier.settlePendingLeagueSeason(userUid: 'u1');
        expect(summary, isNotNull);
        expect(container.read(streakProvider).highestLeagueDivision, greaterThanOrEqualTo(1));
        expect(container.read(streakProvider).leaguePodiums, 1);

        // 2) Finish morning workout (240s = 50 XP) + lesson -> advances streak (3), workouts (1), xp (500), quests (2), time_of_day (1), lessons (1)
        await notifier.finishWorkout(
          240,
          '',
          type: 'Кардио',
          isLesson: true,
          lessonId: 'starter_l1',
        );
        notifier.markLessonCompleted('starter_l1');

        final afterMorning = container.read(streakProvider);
        expect(afterMorning.totalQuestsCompleted, 2);
        expect(afterMorning.morningEveningWorkoutsCount, 1);
        expect(afterMorning.completedLessonIds, contains('starter_l1'));
        expect(afterMorning.regularUnlocked, contains('first'));

        final tracks = {
          for (final p in notifier.achievementTiers) p.track.id: p,
        };
        expect(tracks[AchievementTrackIds.streak]!.reachedTier, 1);
        expect(tracks[AchievementTrackIds.totalXp]!.reachedTier, 1);
        expect(tracks[AchievementTrackIds.workouts]!.reachedTier, 1);
        expect(tracks[AchievementTrackIds.league]!.reachedTier, greaterThanOrEqualTo(1));
        expect(tracks[AchievementTrackIds.lessons]!.reachedTier, 1);
      });

      // 3) Night workout at 22:30 same day unlocks both secret badges ('night_owl' + 'marathoner') & 3rd quest
      await withClock(Clock.fixed(DateTime(2026, 12, 30, 22, 30)), () async {
        final container = ProviderContainer(
          overrides: [streakRepositoryProvider.overrideWithValue(repo)],
        );
        addTearDown(container.dispose);

        final notifier = container.read(streakProvider.notifier);
        await notifier.ready;

        await notifier.finishWorkout(120, '', type: 'Йога');
        final afterNight = container.read(streakProvider);
        expect(afterNight.unlockedAchievements, containsAll(['night_owl', 'marathoner']));
        expect(afterNight.totalQuestsCompleted, 3);
        expect(afterNight.morningEveningWorkoutsCount, 2);
      });
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });

    test('refuses claimAchievementTier when loadFailed is true', () async {
      final failingRepo = _ThrowingRepo();
      final container = ProviderContainer(
        overrides: [streakRepositoryProvider.overrideWithValue(failingRepo)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;
      expect(notifier.loadFailed, isTrue);

      final res = await notifier.claimAchievementTier(AchievementTrackIds.streak);
      expect(res.crystals, 0);
      expect(res.claimedTier, 0);
      expect(failingRepo.writes, 0);
    });

    test('applyDeletedSession decrements morningEveningWorkoutsCount and cloud payload respects serverEconomyFields', () {
      final morningSession = WorkoutSession(
        id: 'm1',
        date: DateTime(2026, 12, 30, 7, 45),
        type: 'Кардио',
        durationSeconds: 300,
      );
      final initial = StreakState(
        sessions: [morningSession],
        totalWorkoutsCompleted: 1,
        morningEveningWorkoutsCount: 1,
        claimedAchievementTiers: const {'streak': 2},
      );

      final afterDelete = applyDeletedSession(
        state: initial,
        target: morningSession,
        now: DateTime(2026, 12, 30, 12, 0),
        currentWeek: DateTime(2026, 12, 28),
        defaultWorkoutTypes: StreakNotifier.defaultWorkoutTypes,
      );
      expect(afterDelete, isNotNull);
      expect(afterDelete!.morningEveningWorkoutsCount, 0);

      final blazePayload = StreakCloudSync.buildClientCloudPayload(
        initial,
        isCreate: false,
        includeEconomy: false,
      );
      expect(blazePayload.containsKey('claimed_achievement_tiers'), isFalse);

      final sparkPayload = StreakCloudSync.buildClientCloudPayload(
        initial,
        isCreate: false,
        includeEconomy: true,
      );
      expect(sparkPayload['claimed_achievement_tiers'], {'streak': 2});
    });
  });

  group('Ticket #49 Slice 3: AchievementsScreen Editorial Bento UI', () {
    late Directory hiveDir;

    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      hiveDir = await Directory.systemTemp.createTemp('fitstreak_t49_ui_');
      Hive.init(hiveDir.path);
      StorageService.setInstanceForTesting(
        StorageService(
          keyStore: InMemorySecureKeyStore(),
          retryDelay: Duration.zero,
        ),
      );
    });

    tearDown(() async {
      StorageService.resetInstanceForTesting();
      await Hive.close();
      if (hiveDir.existsSync()) {
        await hiveDir.delete(recursive: true);
      }
    });

    Future<void> pumpAchievements(
      WidgetTester tester, {
      required _InMemoryRepo repo,
      required Brightness brightness,
      required Locale locale,
      double textScale = 1.3,
    }) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [streakRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            locale: locale,
            supportedLocales: const [Locale('ru'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: brightness == Brightness.dark
                ? AppTheme.dark()
                : AppTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(textScale),
              ),
              child: child!,
            ),
            home: const AchievementsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final brightness in [Brightness.dark, Brightness.light]) {
      for (final locale in [const Locale('ru'), const Locale('en')]) {
        testWidgets(
          'renders 7 multi-tier tracks, vector SVG badges & secrets at 360x800 1.3x (${brightness.name}, ${locale.languageCode})',
          (tester) async {
            final repo = _InMemoryRepo()
              ..raw = <String, dynamic>{
                'schema_version': 1,
                'streak_count': 7,
                'max_streak': 7,
                'xp': 2100,
                'crystals': 40,
                'total_workouts_completed': 12,
                'league_division': 'gold',
                'completed_lesson_ids': ['l1', 'l2', 'l3', 'l4', 'l5'],
                'regular_achievements': ['first', 'week'],
                'unlocked_achievements': ['night_owl'],
                'last_completion_date': DateTime.now().toIso8601String(),
              };

            await pumpAchievements(
              tester,
              repo: repo,
              brightness: brightness,
              locale: locale,
            );

            expect(tester.takeException(), isNull);
            expect(find.byType(SvgPicture), findsWidgets);
            // Tier labels 2/5 for streak=7, total_xp=2100, workouts=12, league=gold, lessons=5
            expect(find.text('2/5'), findsWidgets);
            // Claim button present
            expect(find.byKey(const Key('claim_tier_streak')), findsOneWidget);

            // Scroll to bottom to verify secret achievements & no overflow on scroll
            await tester.scrollUntilVisible(
              find.text(locale.languageCode == 'en' ? 'Night Owl' : 'Ночная мотивация'),
              250,
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            expect(
              find.text(locale.languageCode == 'en' ? 'Night Owl' : 'Ночная мотивация'),
              findsOneWidget,
            );
            expect(
              find.text(locale.languageCode == 'en' ? 'Secret Badge' : 'Секретный бейдж'),
              findsOneWidget,
            );
          },
        );
      }
    }

    testWidgets('claiming tier button grants crystals once and guards double-tap', (tester) async {
      final repo = _InMemoryRepo()
        ..writeDelay = const Duration(milliseconds: 50)
        ..raw = <String, dynamic>{
          'schema_version': 1,
          'streak_count': 3,
          'max_streak': 3,
          'xp': 100,
          'crystals': 25,
          'total_workouts_completed': 1,
          'last_completion_date': DateTime.now().toIso8601String(),
        };

      await pumpAchievements(
        tester,
        repo: repo,
        brightness: Brightness.dark,
        locale: const Locale('ru'),
        textScale: 1.0,
      );

      final claimBtn = find.byKey(const Key('claim_tier_streak'));
      expect(claimBtn, findsOneWidget);
      expect(
        find.descendant(of: claimBtn, matching: find.text('Забрать +10')),
        findsOneWidget,
      );

      // Double-tap rapidly while writeDelay is active
      await tester.tap(claimBtn);
      await tester.tap(claimBtn);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      // Crystals increased by +10 only once (25 -> 35), button disappears since maxClaimed == reachedTier (1)
      expect(find.byKey(const Key('claim_tier_streak')), findsNothing);
      expect(find.text('35'), findsWidgets);
    });
  });
}
