import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:fitstreak/logic/league_engine.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/streak_cloud_sync.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/services/streak_repository.dart';

class _MockRepo extends Mock implements StreakRepository {}

void main() {
  setUpAll(() {
    registerFallbackValue(<String, dynamic>{});
  });

  group('StreakState season fields & CloudSync contract', () {
    test('round-trips UTC season, summary, and pending offline snapshot fields', () {
      final summary = LeagueSeasonSummary(
        seasonWeek: '2026-12-07',
        previousDivision: 'silver',
        newDivision: 'gold',
        rank: 1,
        weeklyXp: 820,
        outcome: 'promoted',
        rewardCrystals: 100,
        processedAt: DateTime.utc(2026, 12, 14, 0, 10),
      );
      final state = StreakState(
        leagueDivision: 'gold',
        seasonWeek: '2026-12-14',
        processedSeasonWeek: '2026-12-07',
        lastLeagueSummary: summary,
        seenLeagueSummaryWeek: '',
        pendingLeagueWeek: '2026-12-07',
        pendingLeagueXp: 820,
        pendingLeagueDivision: 'silver',
      );
      expect(state.hasUnreadLeagueSummary, isTrue);

      final json = state.toJson();
      expect(json['season_week'], '2026-12-14');
      expect(json['processed_season_week'], '2026-12-07');
      expect(json['last_league_summary'], isA<Map<String, dynamic>>());
      expect(json['pending_league_week'], '2026-12-07');
      expect(json['pending_league_xp'], 820);
      expect(json['pending_league_division'], 'silver');

      final restored = StreakState.fromJson(json);
      expect(restored.seasonWeek, '2026-12-14');
      expect(restored.processedSeasonWeek, '2026-12-07');
      expect(restored.lastLeagueSummary, summary);
      expect(restored.pendingLeagueWeek, '2026-12-07');
      expect(restored.pendingLeagueXp, 820);
      expect(restored.pendingLeagueDivision, 'silver');
      expect(restored.hasUnreadLeagueSummary, isTrue);

      final seen = restored.copyWith(seenLeagueSummaryWeek: '2026-12-07');
      expect(seen.hasUnreadLeagueSummary, isFalse);

      // Backward compatibility with v1.0 JSON missing new keys
      final legacyJson = const StreakState().toJson()
        ..remove('season_week')
        ..remove('processed_season_week')
        ..remove('last_league_summary')
        ..remove('seen_league_summary_week')
        ..remove('pending_league_week')
        ..remove('pending_league_xp')
        ..remove('pending_league_division');
      final legacyRestored = StreakState.fromJson(legacyJson);
      expect(legacyRestored.seasonWeek, '');
      expect(legacyRestored.processedSeasonWeek, '');
      expect(legacyRestored.lastLeagueSummary, isNull);
      expect(legacyRestored.hasUnreadLeagueSummary, isFalse);
      expect(legacyRestored.pendingLeagueWeek, isNull);
    });

    test('StreakCloudSync guards serverEconomyFields in Blaze and includes in Spark', () {
      final state = StreakState(
        seasonWeek: '2026-12-14',
        processedSeasonWeek: '2026-12-07',
        lastLeagueSummary: LeagueSeasonSummary(
          seasonWeek: '2026-12-07',
          previousDivision: 'bronze',
          newDivision: 'silver',
          rank: 1,
          weeklyXp: 400,
          outcome: 'promoted',
          rewardCrystals: 100,
          processedAt: DateTime.utc(2026, 12, 14, 0, 5),
        ),
      );

      final blazePayload = StreakCloudSync.buildClientCloudPayload(
        state,
        isCreate: false,
        includeEconomy: false,
      );
      expect(blazePayload.containsKey('season_week'), isFalse);
      expect(blazePayload.containsKey('processed_season_week'), isFalse);
      expect(blazePayload.containsKey('last_league_summary'), isFalse);

      final sparkPayload = StreakCloudSync.buildClientCloudPayload(
        state,
        isCreate: false,
        includeEconomy: true,
      );
      expect(sparkPayload['season_week'], '2026-12-14');
      expect(sparkPayload['processed_season_week'], '2026-12-07');
      expect(sparkPayload['last_league_summary'], isA<Map<String, dynamic>>());
    });
  });

  group('Offline Monday morning snapshot & idempotent settlement', () {
    late _MockRepo repo;

    setUp(() {
      repo = _MockRepo();
      when(() => repo.writeStateWithBackup(any())).thenAnswer((_) async {});
      when(() => repo.writeBackupState(any())).thenAnswer((_) async {});
      when(() => repo.readLastOwner()).thenAnswer((_) async => null);
      when(() => repo.writeLastOwner(any())).thenAnswer((_) async {});
    });

    ProviderContainer makeContainer(StreakState initial) {
      when(() => repo.readRawState()).thenAnswer((_) async => initial.toJson());
      return ProviderContainer(
        overrides: [
          streakRepositoryProvider.overrideWithValue(repo),
        ],
      );
    }

    test('Monday workout snapshots finished season without losing new week XP', () async {
      final monUtc = DateTime.utc(2026, 12, 14, 7, 30);
      await withClock(Clock.fixed(monUtc), () async {
        final container = makeContainer(
          const StreakState(
            leagueDivision: 'silver',
            seasonWeek: '2026-12-07',
            weeklyXp: 420,
            crystals: 50,
            weekStartDate: null,
          ),
        );
        addTearDown(container.dispose);

        final notifier = container.read(streakProvider.notifier);
        await notifier.ready;

        // Rollover happened on load: snapshot preserved, weeklyXp reset to 0 for new season
        var st = container.read(streakProvider);
        expect(st.seasonWeek, '2026-12-14');
        expect(st.weeklyXp, 0);
        expect(st.pendingLeagueWeek, '2026-12-07');
        expect(st.pendingLeagueXp, 420);
        expect(st.pendingLeagueDivision, 'silver');

        // Offline Monday morning workout adds XP to NEW season only
        await notifier.finishWorkout(300, 'Morning', type: 'Кардио');
        st = container.read(streakProvider);
        expect(st.seasonWeek, '2026-12-14');
        expect(st.weeklyXp, greaterThan(0));
        final mondayNewXp = st.weeklyXp;
        expect(st.pendingLeagueWeek, '2026-12-07');
        expect(st.pendingLeagueXp, 420);

        // First network sync settles the finished season without losing mondayNewXp
        final weakFinishedRoom = [
          for (var i = 0; i < 29; i++)
            LeagueMember(uid: 'other_$i', userName: 'O $i', weeklyXp: 100 + i),
        ];
        final summary = await notifier.settlePendingLeagueSeason(
          finishedSeasonMembers: weakFinishedRoom,
          userUid: 'me',
        );
        expect(summary, isNotNull);
        expect(summary!.seasonWeek, '2026-12-07');
        expect(summary.rank, 1);
        expect(summary.rewardCrystals, 100);
        expect(summary.outcome, 'promoted');
        expect(summary.newDivision, 'gold');

        st = container.read(streakProvider);
        expect(st.leagueDivision, 'gold');
        expect(st.crystals, 150); // 50 + 100
        expect(st.processedSeasonWeek, '2026-12-07');
        expect(st.pendingLeagueWeek, isNull);
        expect(st.pendingLeagueXp, isNull);
        expect(st.pendingLeagueDivision, isNull);
        expect(st.weeklyXp, mondayNewXp);
        expect(st.hasUnreadLeagueSummary, isTrue);

        // Calling settle a second time is strictly idempotent
        final duplicate = await notifier.settlePendingLeagueSeason(
          finishedSeasonMembers: weakFinishedRoom,
          userUid: 'me',
        );
        expect(duplicate, isNull);
        expect(container.read(streakProvider).crystals, 150);
        expect(container.read(streakProvider).leagueDivision, 'gold');

        // Marking summary seen clears unread badge flag
        await notifier.markLeagueSummarySeen();
        expect(container.read(streakProvider).hasUnreadLeagueSummary, isFalse);
      });
    });

    test('Blaze mode skips client-side season settlement', () async {
      final monUtc = DateTime.utc(2026, 12, 14, 9, 0);
      await withClock(Clock.fixed(monUtc), () async {
        final container = makeContainer(
          const StreakState(
            leagueDivision: 'silver',
            seasonWeek: '2026-12-07',
            weeklyXp: 500,
            crystals: 20,
          ),
        );
        addTearDown(container.dispose);

        final notifier = container.read(streakProvider.notifier);
        await notifier.ready;

        final summary = await notifier.settlePendingLeagueSeason(
          useCloudFunctions: true,
          userUid: 'me',
        );
        expect(summary, isNull);
        expect(container.read(streakProvider).crystals, 20);
        expect(container.read(streakProvider).leagueDivision, 'silver');
        expect(container.read(streakProvider).pendingLeagueWeek, '2026-12-07');
      });
    });
  });
}
