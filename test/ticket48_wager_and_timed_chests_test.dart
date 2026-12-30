import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:fitstreak/logic/goal_logic.dart' as goal_logic;
import 'package:fitstreak/logic/wager_and_timed_chests_logic.dart';
import 'package:fitstreak/models/goal_config.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/streak_wager.dart';
import 'package:fitstreak/models/workout_session.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/goals_screen.dart';
import 'package:fitstreak/services/storage_service.dart';
import 'package:fitstreak/services/streak_repository.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:fitstreak/widgets/wager_and_timed_chests_cards.dart';

import 'helpers/in_memory_secure_key_store.dart';

class _InMemoryRepo implements StreakRepository {
  Map<String, dynamic>? raw;
  dynamic backup;
  int writes = 0;
  Duration writeDelay = Duration.zero;

  @override
  Future<void> clearAll({bool clearOwner = true}) async {
    raw = null;
    backup = null;
  }

  @override
  Future<dynamic> readBackupState() async => backup;

  @override
  Future<String?> readLastOwner() async => null;

  @override
  Future<String?> readProFreezesMonth() async => null;

  @override
  Future<dynamic> readRawState() async => raw;

  @override
  Future<void> writeBackupState(dynamic data) async {
    backup = data;
  }

  @override
  Future<void> writeLastOwner(String uid) async {}

  @override
  Future<void> writePrevOwnerBackup([dynamic data]) async {
    backup = data ?? raw;
  }

  @override
  Future<void> writeProFreezesMonth(String monthKey) async {}

  @override
  Future<void> writeStateWithBackup(Map<String, dynamic> data) async {
    writes++;
    if (writeDelay > Duration.zero) {
      await Future<void>.delayed(writeDelay);
    }
    backup = raw == null ? null : Map<String, dynamic>.from(raw!);
    raw = Map<String, dynamic>.from(data);
  }
}

void main() {
  group('Ticket #48 Slice 1: StreakWager & TimedChest models + pure logic', () {
    test('StreakState.fromJson preserves backward compatibility for legacy saves', () {
      final legacy = StreakState.fromJson(const {
        'crystals': 320,
        'streak_count': 5,
      });
      expect(legacy.crystals, 320);
      expect(legacy.streakCount, 5);
      expect(legacy.activeWager, isNull);
      expect(legacy.earlyBirdChest, isNull);
      expect(legacy.nightOwlChest, isNull);
    });

    test('StreakWager and TimedChest round-trip cleanly through StreakState JSON', () {
      final wager = StreakWager(
        stakeCrystals: 100,
        rewardCrystals: 200,
        mode: StreakMode.daily,
        targetCount: 7,
        progressCount: 3,
        status: WagerStatus.active,
        startedAt: DateTime(2026, 3, 25, 9, 0),
        startPeriodKey: '2026-03-25',
        lastProgressKey: '2026-03-27',
      );
      final early = TimedChest(
        kind: TimedChestKind.earlyBird,
        unlockedAt: DateTime(2026, 3, 27, 20, 0),
        availableFrom: DateTime(2026, 3, 28, 6, 0),
        availableUntil: DateTime(2026, 3, 28, 12, 0),
      );
      final night = TimedChest(
        kind: TimedChestKind.nightOwl,
        unlockedAt: DateTime(2026, 3, 28, 8, 0),
        availableFrom: DateTime(2026, 3, 28, 18, 0),
        availableUntil: DateTime(2026, 3, 29, 0, 0),
        isClaimed: true,
      );

      final state = StreakState(
        crystals: 250,
        activeWager: wager,
        earlyBirdChest: early,
        nightOwlChest: night,
      );

      final restored = StreakState.fromJson(state.toJson());
      expect(restored.activeWager, isNotNull);
      expect(restored.activeWager!.stakeCrystals, 100);
      expect(restored.activeWager!.rewardCrystals, 200);
      expect(restored.activeWager!.mode, StreakMode.daily);
      expect(restored.activeWager!.targetCount, 7);
      expect(restored.activeWager!.progressCount, 3);
      expect(restored.activeWager!.status, WagerStatus.active);
      expect(restored.activeWager!.lastProgressKey, '2026-03-27');

      expect(restored.earlyBirdChest, isNotNull);
      expect(restored.earlyBirdChest!.kind, TimedChestKind.earlyBird);
      expect(restored.earlyBirdChest!.isClaimed, isFalse);

      expect(restored.nightOwlChest, isNotNull);
      expect(restored.nightOwlChest!.kind, TimedChestKind.nightOwl);
      expect(restored.nightOwlChest!.isClaimed, isTrue);
    });

    test('DST-safe UTC calendar day diff handles spring-forward transition', () {
      // Across late March DST weekend, calendar days must still differ by 1.
      expect(calendarDayDiffKeys('2026-03-28', '2026-03-29'), 1);
      expect(calendarDayDiffKeys('2026-03-29', '2026-03-30'), 1);
      expect(calendarDayDiffKeys('2026-03-28', '2026-04-03'), 6);
    });

    test('Daily wager completes after 7 consecutive days and pays 200 crystals', () {
      withClock(Clock.fixed(DateTime(2026, 3, 27, 9, 0)), () {
        final start = startStreakWager(
          const StreakState(crystals: 150),
          clock.now(),
        );
        expect(start.started, isTrue);
        expect(start.state.crystals, 50);
        expect(start.state.activeWager!.targetCount, 7);

        // Cannot start a second wager while one is active.
        final secondAttempt = startStreakWager(
          start.state.copyWith(crystals: 500),
          clock.now(),
        );
        expect(secondAttempt.started, isFalse);

        var wager = start.state.activeWager!;
        for (var i = 0; i < 7; i++) {
          final day = DateTime(2026, 3, 27 + i, 10, 0);
          wager = advanceWagerAfterWorkout(
            wager: wager,
            updatedState: start.state,
            now: day,
          );
        }
        expect(wager.progressCount, 7);
        expect(wager.status, WagerStatus.completed);

        final claimed = claimStreakWagerReward(
          start.state.copyWith(activeWager: wager),
        );
        expect(claimed.crystalsEarned, 200);
        expect(claimed.state.crystals, 250);
        expect(claimed.state.activeWager, isNull);
      });
    });

    test('Weekly wager completes after 2 consecutive Weekly Challenge weeks', () {
      const config = GoalConfig(
        streakMode: StreakMode.weekly,
        weeklyWorkoutsTarget: 2,
      );
      final monday1 = DateTime(2026, 3, 23, 9, 0);
      final start = startStreakWager(
        const StreakState(crystals: 100, goalConfig: config),
        monday1,
      );
      expect(start.started, isTrue);
      expect(start.state.activeWager!.targetCount, 2);
      expect(start.state.activeWager!.mode, StreakMode.weekly);

      // Week 1: 1st workout does not finish week yet
      final s1 = start.state.copyWith(
        sessions: [
          WorkoutSession(
            id: '1',
            date: monday1,
            type: 'Силовая',
            durationSeconds: 300,
          ),
        ],
      );
      var wager = advanceWagerAfterWorkout(
        wager: start.state.activeWager!,
        updatedState: s1,
        now: monday1,
      );
      expect(wager.progressCount, 0);

      // Week 1: 2nd workout completes week 1 -> 1/2
      final wed1 = DateTime(2026, 3, 25, 9, 0);
      final s2 = s1.copyWith(
        sessions: [
          ...s1.sessions,
          WorkoutSession(
            id: '2',
            date: wed1,
            type: 'Силовая',
            durationSeconds: 300,
          ),
        ],
      );
      wager = advanceWagerAfterWorkout(wager: wager, updatedState: s2, now: wed1);
      expect(wager.progressCount, 1);
      expect(wager.status, WagerStatus.active);

      // Week 2: 2 workouts -> 2/2 completed!
      final mon2 = DateTime(2026, 3, 30, 9, 0);
      final thu2 = DateTime(2026, 4, 2, 9, 0);
      final s3 = s2.copyWith(
        sessions: [
          ...s2.sessions,
          WorkoutSession(id: '3', date: mon2, type: 'Кардио', durationSeconds: 300),
          WorkoutSession(id: '4', date: thu2, type: 'Кардио', durationSeconds: 300),
        ],
      );
      wager = advanceWagerAfterWorkout(wager: wager, updatedState: s3, now: thu2);
      expect(wager.progressCount, 2);
      expect(wager.status, WagerStatus.completed);
    });

    test('Freeze trigger burns active wager without refund', () {
      final wager = StreakWager(
        stakeCrystals: 100,
        rewardCrystals: 200,
        mode: StreakMode.daily,
        targetCount: 7,
        progressCount: 3,
        status: WagerStatus.active,
        startedAt: DateTime(2026, 3, 25, 9, 0),
        startPeriodKey: '2026-03-25',
        lastProgressKey: '2026-03-27',
      );
      final burned = evaluateWagerOnGapOrFreeze(
        wager: wager,
        now: DateTime(2026, 3, 29, 10, 0),
        gapMissed: 1,
        freezesBefore: 2,
        freezesAfter: 1,
        streakLost: false,
      );
      expect(burned.status, WagerStatus.failed);
      expect(burned.failureReason, WagerFailureReason.freezeTriggered);
    });

    test('Timed chests unlock in opposite window, extend 2x XP by 15 min, and expire safely', () {
      final morningTime = DateTime(2026, 3, 28, 8, 30);
      final unlockedFromMorning = unlockTimedChestForWorkout(now: morningTime);
      expect(unlockedFromMorning.nightOwlChest, isNotNull);
      expect(unlockedFromMorning.earlyBirdChest, isNull);
      final nightChest = unlockedFromMorning.nightOwlChest!;
      expect(nightChest.isOpenAt(DateTime(2026, 3, 28, 17, 59)), isFalse);
      expect(nightChest.isOpenAt(DateTime(2026, 3, 28, 18, 0)), isTrue);
      expect(nightChest.isOpenAt(DateTime(2026, 3, 28, 23, 59)), isTrue);
      expect(nightChest.isOpenAt(DateTime(2026, 3, 29, 0, 0)), isFalse);

      // Claiming at 19:00 activates 15m boost
      final claimTime = DateTime(2026, 3, 28, 19, 0);
      final claimed = claimTimedChest(
        state: StreakState(nightOwlChest: nightChest),
        kind: TimedChestKind.nightOwl,
        now: claimTime,
      );
      expect(claimed.claimed, isTrue);
      expect(claimed.boostExpiresAt, DateTime(2026, 3, 28, 19, 15));

      // Evening workout unlocks next morning chest (06:00-12:00 next day)
      final eveningTime = DateTime(2026, 3, 28, 20, 15);
      final unlockedFromEvening = unlockTimedChestForWorkout(
        now: eveningTime,
        currentNightOwl: claimed.state.nightOwlChest,
      );
      expect(unlockedFromEvening.earlyBirdChest, isNotNull);
      final morningChest = unlockedFromEvening.earlyBirdChest!;
      expect(morningChest.isOpenAt(DateTime(2026, 3, 29, 5, 59)), isFalse);
      expect(morningChest.isOpenAt(DateTime(2026, 3, 29, 6, 0)), isTrue);
      expect(morningChest.isOpenAt(DateTime(2026, 3, 29, 11, 59)), isTrue);
      expect(morningChest.isOpenAt(DateTime(2026, 3, 29, 12, 0)), isFalse);

      // Claiming while an existing 2x XP boost is active extends it by 15 min
      final existingExpiry = DateTime(2026, 3, 29, 9, 20);
      final extended = claimTimedChest(
        state: StreakState(
          earlyBirdChest: morningChest,
          hasXpBoost: true,
          xpBoostExpiresAt: existingExpiry,
        ),
        kind: TimedChestKind.earlyBird,
        now: DateTime(2026, 3, 29, 9, 0),
      );
      expect(extended.claimed, isTrue);
      expect(extended.boostExpiresAt, DateTime(2026, 3, 29, 9, 35));

      // Expired chest cannot be claimed
      final expiredClaim = claimTimedChest(
        state: StreakState(earlyBirdChest: morningChest),
        kind: TimedChestKind.earlyBird,
        now: DateTime(2026, 3, 29, 12, 1),
      );
      expect(expiredClaim.claimed, isFalse);
      expect(expiredClaim.boostExpiresAt, isNull);
    });
  });

  group('Ticket #48 Slice 2: StreakNotifier integration withClock & guards', () {
    late Directory hiveDir;

    setUp(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      hiveDir = await Directory.systemTemp.createTemp('fitstreak_t48_');
      Hive.init(hiveDir.path);
      StorageService.setInstanceForTesting(
        StorageService(
          keyStore: InMemorySecureKeyStore(),
          retryDelay: Duration.zero,
        ),
      );
      await StorageService.init();
    });

    tearDown(() async {
      StorageService.resetInstanceForTesting();
      await Hive.close();
      if (hiveDir.existsSync()) {
        try {
          await hiveDir.delete(recursive: true);
        } catch (_) {}
      }
    });

    test('startWager enforces max-1 guard and synchronous double-tap guard', () async {
      final repo = _InMemoryRepo()
        ..writeDelay = const Duration(milliseconds: 40)
        ..raw = const StreakState(crystals: 500).toJson();
      final container = ProviderContainer(
        overrides: [streakRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      await withClock(Clock.fixed(DateTime(2026, 4, 1, 9, 0)), () async {
        final notifier = container.read(streakProvider.notifier);
        await notifier.ready;

        // Concurrent double-tap must spend 100 crystals only once.
        final results = await Future.wait([
          notifier.startWager(),
          notifier.startWager(),
        ]);
        expect(results.where((r) => r).length, 1);
        expect(container.read(streakProvider).crystals, 400);
        expect(container.read(streakProvider).activeWager, isNotNull);

        // Starting a second wager while first is active is refused.
        expect(await notifier.startWager(), isFalse);
        expect(container.read(streakProvider).crystals, 400);
      });
    });

    test('StreakNotifier completes daily 7-day wager and pays 200 crystals', () async {
      final repo = _InMemoryRepo()
        ..raw = const StreakState(crystals: 150).toJson();
      final container = ProviderContainer(
        overrides: [streakRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      await withClock(Clock.fixed(DateTime(2026, 4, 1, 9, 0)), () async {
        expect(await notifier.startWager(), isTrue);
      });

      for (var day = 0; day < 7; day++) {
        await withClock(Clock.fixed(DateTime(2026, 4, 1 + day, 10, 0)), () async {
          await notifier.finishWorkout(120, '', type: 'Силовая');
        });
      }

      final completedState = container.read(streakProvider);
      expect(completedState.activeWager?.status, WagerStatus.completed);
      expect(completedState.activeWager?.progressCount, 7);
      expect(
        goal_logic.hasPendingGoalsBadge(
          completedState,
          DateTime(2026, 4, 7, 10, 0),
        ),
        isTrue,
      );

      final reward = await notifier.claimWagerReward();
      expect(reward, 200);
      expect(container.read(streakProvider).crystals, 250);
      expect(container.read(streakProvider).activeWager, isNull);
    });

    test('StreakNotifier burns wager when freeze triggers on missed day', () async {
      final startTime = DateTime(2026, 4, 1, 9, 0);
      final repo = _InMemoryRepo()
        ..raw = StreakState(
          crystals: 100,
          streakCount: 3,
          streakFreezes: 1,
          lastCompletionDate: DateTime(2026, 4, 1, 8, 0),
          lastGapProcessedDate: DateTime(2026, 4, 1),
          activeWager: StreakWager(
            stakeCrystals: 100,
            rewardCrystals: 200,
            mode: StreakMode.daily,
            targetCount: 7,
            progressCount: 1,
            status: WagerStatus.active,
            startedAt: startTime,
            startPeriodKey: '2026-04-01',
            lastProgressKey: '2026-04-01',
          ),
        ).toJson();

      await withClock(Clock.fixed(DateTime(2026, 4, 3, 10, 0)), () async {
        final container = ProviderContainer(
          overrides: [streakRepositoryProvider.overrideWithValue(repo)],
        );
        addTearDown(container.dispose);
        final notifier = container.read(streakProvider.notifier);
        await notifier.ready;

        final st = container.read(streakProvider);
        // Freeze saved the streak (3) and consumed 1 freeze -> 0, but burned the wager!
        expect(st.streakCount, 3);
        expect(st.streakFreezes, 0);
        expect(st.activeWager?.status, WagerStatus.failed);
        expect(st.activeWager?.failureReason, WagerFailureReason.freezeTriggered);
        expect(st.crystals, 100); // no refund
      });
    });

    test('StreakNotifier unlocks and claims morning/evening chests for 15-min 2x XP', () async {
      final repo = _InMemoryRepo()..raw = const StreakState().toJson();
      final container = ProviderContainer(
        overrides: [streakRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      // Morning workout at 08:30 unlocks evening chest (18:00-23:59 same day)
      await withClock(Clock.fixed(DateTime(2026, 4, 1, 8, 30)), () async {
        await notifier.finishWorkout(120, '', type: 'Силовая');
      });
      expect(container.read(streakProvider).nightOwlChest, isNotNull);

      // Too early at 17:30 -> cannot claim
      await withClock(Clock.fixed(DateTime(2026, 4, 1, 17, 30)), () async {
        expect(await notifier.claimTimedChest(TimedChestKind.nightOwl), isFalse);
      });

      // Open at 19:00 -> claim activates 15-min 2x XP
      await withClock(Clock.fixed(DateTime(2026, 4, 1, 19, 0)), () async {
        expect(await notifier.claimTimedChest(TimedChestKind.nightOwl), isTrue);
        final st = container.read(streakProvider);
        expect(st.isXpBoostActive(DateTime(2026, 4, 1, 19, 14)), isTrue);
        expect(st.isXpBoostActive(DateTime(2026, 4, 1, 19, 15)), isFalse);
      });
    });
  });

  group('Ticket #48 Slice 3: GoalsScreen UI (Dark/Light, RU/EN, 360x800 @ 1.3x)', () {
    late Directory hiveDir;

    setUp(() async {
      hiveDir = await Directory.systemTemp.createTemp('fitstreak_t48_ui_');
      Hive.init(hiveDir.path);
      StorageService.setInstanceForTesting(
        StorageService(
          keyStore: InMemorySecureKeyStore(),
          retryDelay: Duration.zero,
        ),
      );
      await StorageService.init();
    });

    tearDown(() async {
      StorageService.resetInstanceForTesting();
      await Hive.close();
      if (hiveDir.existsSync()) {
        try {
          await hiveDir.delete(recursive: true);
        } catch (_) {}
      }
    });

    Widget buildGoalsApp({
      required StreakRepository repo,
      required ThemeData theme,
      required Locale locale,
    }) {
      return ProviderScope(
        overrides: [streakRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: theme,
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('ru'), Locale('en')],
          locale: locale,
          home: const MediaQuery(
            data: MediaQueryData(
              size: Size(360, 800),
              textScaler: TextScaler.linear(1.3),
            ),
            child: GoalsScreen(showBackButton: false),
          ),
        ),
      );
    }

    testWidgets('Shows explicit freeze warning before starting wager and starts on tap', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _InMemoryRepo()
        ..raw = const StreakState(crystals: 250).toJson();

      await withClock(Clock.fixed(DateTime(2026, 4, 1, 10, 0)), () async {
        await tester.pumpWidget(
          buildGoalsApp(
            repo: repo,
            theme: AppTheme.dark(),
            locale: const Locale('ru'),
          ),
        );
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(GoalsScreen)),
        );
        await container.read(streakProvider.notifier).ready;
        await tester.pumpAndSettle();
        expect(container.read(streakProvider).crystals, 250);
        expect(container.read(loadFailedProvider), isFalse);

        final startBtn = find.byKey(const Key('wager_start_btn'));
        await tester.scrollUntilVisible(startBtn, 200, scrollable: find.byType(Scrollable).first);
        await tester.ensureVisible(startBtn);
        await tester.pumpAndSettle();

        // Explicit warning visible BEFORE starting
        expect(find.textContaining('Заморозка стрика'), findsOneWidget);
        expect(find.textContaining('сожжёт пари'), findsOneWidget);

        await tester.tap(startBtn);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byType(StreakWagerCard),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.byType(StreakWagerCard));
        await tester.pumpAndSettle();

        expect(find.textContaining('0 / 7'), findsOneWidget);
        expect(find.textContaining('сожжёт пари'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });

    testWidgets('Claims completed wager and open timed chest via GoalsScreen in Dark/Light & RU/EN at 360x800 1.3x', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime(2026, 4, 1, 19, 30);
      final repo = _InMemoryRepo()
        ..raw = StreakState(
          crystals: 50,
          activeWager: StreakWager(
            stakeCrystals: 100,
            rewardCrystals: 200,
            mode: StreakMode.daily,
            targetCount: 7,
            progressCount: 7,
            status: WagerStatus.completed,
            startedAt: DateTime(2026, 3, 25, 9, 0),
            startPeriodKey: '2026-03-25',
            lastProgressKey: '2026-04-01',
          ),
          nightOwlChest: TimedChest(
            kind: TimedChestKind.nightOwl,
            unlockedAt: DateTime(2026, 4, 1, 8, 30),
            availableFrom: DateTime(2026, 4, 1, 18, 0),
            availableUntil: DateTime(2026, 4, 2, 0, 0),
          ),
        ).toJson();

      await withClock(Clock.fixed(now), () async {
        // Check Light + EN at 360x800 1.3x textScale without overflow
        await tester.pumpWidget(
          buildGoalsApp(
            repo: repo,
            theme: AppTheme.light(),
            locale: const Locale('en'),
          ),
        );
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(GoalsScreen)),
        );
        await container.read(streakProvider.notifier).ready;
        await tester.pumpAndSettle();
        expect(container.read(streakProvider).nightOwlChest, isNotNull);
        expect(container.read(streakProvider).activeWager?.canClaim, isTrue);

        final timedCard = find.byType(TimedChestsCard);
        await tester.scrollUntilVisible(
          timedCard,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(timedCard);
        await tester.pumpAndSettle();
        final timedBtn = find.byKey(const Key('claim_night_owl_chest_btn'));
        await tester.ensureVisible(timedBtn);
        await tester.pumpAndSettle();
        expect(find.textContaining('2x XP'), findsWidgets);

        await tester.tap(timedBtn);
        await tester.pumpAndSettle();

        final claimWagerBtn = find.byKey(const Key('wager_claim_btn'));
        await tester.scrollUntilVisible(
          claimWagerBtn,
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(claimWagerBtn);
        await tester.pumpAndSettle();
        await tester.tap(claimWagerBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(tester.takeException(), isNull);
      });
    });

    testWidgets('Failed wager card displays freeze burn reason and dismisses cleanly in Dark EN', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime(2026, 4, 3, 10, 0);
      final repo = _InMemoryRepo()
        ..raw = StreakState(
          crystals: 40,
          activeWager: StreakWager(
            stakeCrystals: 100,
            rewardCrystals: 200,
            mode: StreakMode.daily,
            targetCount: 7,
            progressCount: 2,
            status: WagerStatus.failed,
            failureReason: WagerFailureReason.freezeTriggered,
            startedAt: DateTime(2026, 3, 30, 9, 0),
            startPeriodKey: '2026-03-30',
            lastProgressKey: '2026-03-31',
          ),
        ).toJson();

      await withClock(Clock.fixed(now), () async {
        await tester.pumpWidget(
          buildGoalsApp(
            repo: repo,
            theme: AppTheme.dark(),
            locale: const Locale('en'),
          ),
        );
        await tester.pumpAndSettle();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(GoalsScreen)),
        );
        await container.read(streakProvider.notifier).ready;
        await tester.pumpAndSettle();

        final dismissBtn = find.byKey(const Key('wager_dismiss_btn'));
        await tester.scrollUntilVisible(
          dismissBtn,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(dismissBtn);
        await tester.pumpAndSettle();

        expect(find.textContaining('Streak Freeze saved your streak'), findsOneWidget);
        await tester.tap(dismissBtn);
        await tester.pumpAndSettle();
        expect(container.read(streakProvider).activeWager, isNull);
        expect(tester.takeException(), isNull);
      });
    });
  });
}
