import 'package:flutter_test/flutter_test.dart';
import 'package:fitstreak/logic/league_engine.dart';
import 'package:fitstreak/models/league_division.dart';

void main() {
  group('UTC season_week', () {
    test('returns Monday YYYY-MM-DD in UTC matching Cloud Functions contract', () {
      // Mon 2026-12-07 00:00:00 UTC -> 2026-12-07
      expect(
        utcSeasonWeekKey(DateTime.utc(2026, 12, 7, 0, 0, 0)),
        '2026-12-07',
      );
      // Sun 2026-12-13 23:59:59 UTC -> still 2026-12-07
      expect(
        utcSeasonWeekKey(DateTime.utc(2026, 12, 13, 23, 59, 59)),
        '2026-12-07',
      );
      // Mon 2026-12-14 00:00:00 UTC -> new season 2026-12-14
      expect(
        utcSeasonWeekKey(DateTime.utc(2026, 12, 14, 0, 0, 0)),
        '2026-12-14',
      );
      // Local time with positive UTC offset that crosses midnight back to Sunday UTC
      final monLocalMoscow = DateTime.parse('2026-12-14T02:00:00+03:00');
      expect(utcSeasonWeekKey(monLocalMoscow), '2026-12-07');
    });

    test('computes weekProgressFraction clamped to [0.0, 1.0]', () {
      expect(
        weekProgressFraction(DateTime.utc(2026, 12, 7, 0, 0, 0)),
        closeTo(0.0, 0.001),
      );
      expect(
        weekProgressFraction(DateTime.utc(2026, 12, 10, 12, 0, 0)),
        closeTo(0.5, 0.01),
      );
      expect(
        weekProgressFraction(DateTime.utc(2026, 12, 13, 23, 59, 59)),
        closeTo(1.0, 0.001),
      );
    });
  });

  group('Deterministic seeded bots & 30-seat hybrid room', () {
    final midWeek = DateTime.utc(2026, 12, 10, 12, 0);

    test('generates identical bots for same division and season_week', () {
      final a = generateDivisionBots(
        division: 'gold',
        seasonWeek: '2026-12-07',
        count: 28,
        nowUtc: midWeek,
      );
      final b = generateDivisionBots(
        division: 'gold',
        seasonWeek: '2026-12-07',
        count: 28,
        nowUtc: midWeek,
      );

      expect(a.length, 28);
      expect(a.map((m) => m.uid).toList(), b.map((m) => m.uid).toList());
      expect(a.map((m) => m.userName).toList(), b.map((m) => m.userName).toList());
      expect(a.map((m) => m.weeklyXp).toList(), b.map((m) => m.weeklyXp).toList());
      expect(a.every((m) => m.isBot), isTrue);
    });

    test('generates different bot sets for different divisions or seasons', () {
      final goldW1 = generateDivisionBots(
        division: 'gold',
        seasonWeek: '2026-12-07',
        count: 10,
        nowUtc: midWeek,
      );
      final silverW1 = generateDivisionBots(
        division: 'silver',
        seasonWeek: '2026-12-07',
        count: 10,
        nowUtc: midWeek,
      );
      final goldW2 = generateDivisionBots(
        division: 'gold',
        seasonWeek: '2026-12-14',
        count: 10,
        nowUtc: DateTime.utc(2026, 12, 17, 12, 0),
      );

      expect(
        goldW1.map((m) => m.uid).toList(),
        isNot(equals(silverW1.map((m) => m.uid).toList())),
      );
      expect(
        goldW1.map((m) => m.userName).toList(),
        isNot(equals(goldW2.map((m) => m.userName).toList())),
      );
    });

    test('fills room to exactly 30 seats and pins current user outside top 30', () {
      final realMembers = [
        for (var i = 0; i < 3; i++)
          LeagueMember(
            uid: 'real_$i',
            userName: 'Real $i',
            weeklyXp: 400 - i * 50,
          ),
      ];
      const me = LeagueMember(
        uid: 'me',
        userName: 'Hero',
        weeklyXp: 120,
        isMe: true,
      );

      final room = buildHybridRoom(
        division: 'bronze',
        seasonWeek: '2026-12-07',
        realMembers: realMembers,
        currentUser: me,
        nowUtc: midWeek,
      );

      expect(room.length, leagueRoomSize);
      expect(room.any((m) => m.uid == 'me' && m.isMe), isTrue);
      expect(room.where((m) => !m.isBot).length, 4);
      expect(room.where((m) => m.isBot).length, 26);

      // Sorted descending by weeklyXp
      for (var i = 1; i < room.length; i++) {
        expect(room[i - 1].weeklyXp, greaterThanOrEqualTo(room[i].weeklyXp));
      }

      // When 30+ stronger real users exist, current user stays pinned inside the room
      final fullReal = [
        for (var i = 0; i < 32; i++)
          LeagueMember(
            uid: 'strong_$i',
            userName: 'Strong $i',
            weeklyXp: 900 - i * 10,
          ),
      ];
      final pinnedRoom = buildHybridRoom(
        division: 'diamond',
        seasonWeek: '2026-12-07',
        realMembers: fullReal,
        currentUser: const LeagueMember(
          uid: 'me',
          userName: 'Hero',
          weeklyXp: 5,
          isMe: true,
        ),
        nowUtc: midWeek,
      );
      expect(pinnedRoom.length, leagueRoomSize);
      expect(pinnedRoom.any((m) => m.uid == 'me' && m.isMe), isTrue);
      expect(pinnedRoom.where((m) => m.isBot), isEmpty);
    });

    test('bots adapt smoothly across the week and respect division tier', () {
      final bronze = generateDivisionBots(
        division: 'bronze',
        seasonWeek: '2026-12-07',
        count: 15,
        nowUtc: DateTime.utc(2026, 12, 13, 23, 0),
      );
      final diamond = generateDivisionBots(
        division: 'diamond',
        seasonWeek: '2026-12-07',
        count: 15,
        nowUtc: DateTime.utc(2026, 12, 13, 23, 0),
      );
      final bronzeAvg =
          bronze.fold<int>(0, (s, m) => s + m.weeklyXp) / bronze.length;
      final diamondAvg =
          diamond.fold<int>(0, (s, m) => s + m.weeklyXp) / diamond.length;
      expect(diamondAvg, greaterThan(bronzeAvg));
    });

    test('LeagueDivision exposes SVG badge path and light/dark display colors', () {
      for (final d in LeagueDivision.values) {
        expect(d.badgeAssetPath, 'assets/badges/league_${d.id}.svg');
        expect(d.displayColor(isDark: true), isNotNull);
        expect(d.displayColor(isDark: false), isNotNull);
      }
      // Gold light mode must be darker for contrast
      expect(
        LeagueDivision.gold.displayColor(isDark: false).computeLuminance(),
        lessThan(
          LeagueDivision.gold.displayColor(isDark: true).computeLuminance(),
        ),
      );
    });
  });

  group('Season settlement & rewards (100 / 60 / 30, soft demotion)', () {
    test('awards 100/60/30 crystals to Top-3 only when weeklyXp > 0', () {
      final stronger = [
        for (var i = 0; i < 29; i++)
          LeagueMember(
            uid: 'r_$i',
            userName: 'R $i',
            weeklyXp: 100 + i * 10,
          ),
      ];

      final first = computeUserSeasonSettlement(
        seasonWeek: '2026-12-07',
        divisionId: 'silver',
        userWeeklyXp: 9999,
        userUid: 'me',
        userName: 'Hero',
        realMembersFromFinishedSeason: stronger,
        settledAtUtc: DateTime.utc(2026, 12, 14, 1, 0),
      );
      expect(first.rank, 1);
      expect(first.rewardCrystals, 100);
      expect(first.outcome, 'promoted');
      expect(first.newDivision, 'gold');

      final second = computeUserSeasonSettlement(
        seasonWeek: '2026-12-07',
        divisionId: 'silver',
        userWeeklyXp: 380,
        userUid: 'me',
        userName: 'Hero',
        realMembersFromFinishedSeason: [
          const LeagueMember(uid: 'top1', userName: 'T1', weeklyXp: 500),
          for (var i = 0; i < 28; i++)
            LeagueMember(uid: 'low_$i', userName: 'L $i', weeklyXp: 100 + i),
        ],
        settledAtUtc: DateTime.utc(2026, 12, 14, 1, 0),
      );
      expect(second.rank, 2);
      expect(second.rewardCrystals, 60);
      expect(second.outcome, 'promoted');

      final third = computeUserSeasonSettlement(
        seasonWeek: '2026-12-07',
        divisionId: 'diamond',
        userWeeklyXp: 400,
        userUid: 'me',
        userName: 'Hero',
        realMembersFromFinishedSeason: [
          const LeagueMember(uid: 't1', userName: 'T1', weeklyXp: 900),
          const LeagueMember(uid: 't2', userName: 'T2', weeklyXp: 800),
          for (var i = 0; i < 27; i++)
            LeagueMember(uid: 'low_$i', userName: 'L $i', weeklyXp: 100 + i),
        ],
        settledAtUtc: DateTime.utc(2026, 12, 14, 1, 0),
      );
      expect(third.rank, 3);
      expect(third.rewardCrystals, 30);
      expect(third.outcome, 'stayed'); // already in diamond
      expect(third.newDivision, 'diamond');
    });

    test('soft demotion drops at most 1 division and never below bronze', () {
      final strong = [
        for (var i = 0; i < 29; i++)
          LeagueMember(uid: 's_$i', userName: 'S $i', weeklyXp: 500 + i * 20),
      ];

      final demotedFromDiamond = computeUserSeasonSettlement(
        seasonWeek: '2026-12-07',
        divisionId: 'diamond',
        userWeeklyXp: 10,
        userUid: 'me',
        userName: 'Hero',
        realMembersFromFinishedSeason: strong,
        settledAtUtc: DateTime.utc(2026, 12, 14, 1, 0),
      );
      expect(demotedFromDiamond.outcome, 'demoted');
      expect(demotedFromDiamond.newDivision, 'sapphire');
      expect(demotedFromDiamond.rewardCrystals, 0);

      final stayedInBronze = computeUserSeasonSettlement(
        seasonWeek: '2026-12-07',
        divisionId: 'bronze',
        userWeeklyXp: 10,
        userUid: 'me',
        userName: 'Hero',
        realMembersFromFinishedSeason: strong,
        settledAtUtc: DateTime.utc(2026, 12, 14, 1, 0),
      );
      expect(stayedInBronze.outcome, 'stayed');
      expect(stayedInBronze.newDivision, 'bronze');
    });

    test('zero XP yields no promotion and no crystals', () {
      final weak = [
        for (var i = 0; i < 29; i++)
          LeagueMember(uid: 'z_$i', userName: 'Z $i', weeklyXp: 0),
      ];
      final summary = computeUserSeasonSettlement(
        seasonWeek: '2026-12-07',
        divisionId: 'bronze',
        userWeeklyXp: 0,
        userUid: 'me',
        userName: 'Hero',
        realMembersFromFinishedSeason: weak,
        settledAtUtc: DateTime.utc(2026, 12, 14, 1, 0),
      );
      expect(summary.outcome, 'stayed');
      expect(summary.rewardCrystals, 0);
    });

    test('LeagueSeasonSummary round-trips JSON matching Cloud Functions schema', () {
      final original = LeagueSeasonSummary(
        seasonWeek: '2026-12-07',
        previousDivision: 'silver',
        newDivision: 'gold',
        rank: 2,
        weeklyXp: 640,
        outcome: 'promoted',
        rewardCrystals: 60,
        processedAt: DateTime.utc(2026, 12, 14, 0, 5),
      );
      final json = original.toJson();
      expect(json['previous_division'], 'silver');
      expect(json['new_division'], 'gold');
      expect(json['rank'], 2);
      expect(json['weekly_xp'], 640);
      expect(json['outcome'], 'promoted');
      expect(json['reward_crystals'], 60);
      expect(json['season_week'], '2026-12-07');

      final parsed = LeagueSeasonSummary.fromJson(json);
      expect(parsed, isNotNull);
      expect(parsed!.seasonWeek, '2026-12-07');
      expect(parsed.newDivision, 'gold');
      expect(parsed.rewardCrystals, 60);
    });
  });

  group('UGC report mailto URI', () {
    test('prefills pavelkocherga220@gmail.com with uid, name, division, season_week', () {
      final uri = buildUgcReportUri(
        uid: 'user_abc_123',
        userName: 'BadNick',
        division: 'gold',
        seasonWeek: '2026-12-07',
      );
      expect(uri.scheme, 'mailto');
      expect(uri.path, 'pavelkocherga220@gmail.com');
      final body = uri.queryParameters['body'] ?? '';
      final subject = uri.queryParameters['subject'] ?? '';
      expect(subject, contains('gold'));
      expect(subject, contains('2026-12-07'));
      expect(body, contains('user_abc_123'));
      expect(body, contains('BadNick'));
      expect(body, contains('gold'));
      expect(body, contains('2026-12-07'));
    });
  });
}
