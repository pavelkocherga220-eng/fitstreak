import 'package:flutter_test/flutter_test.dart';
import 'package:fitstreak/models/league_division.dart';
import 'package:fitstreak/models/streak_state.dart';

void main() {
  group('LeagueDivision', () {
    test('преобразование из id и цепочка повышений/понижений', () {
      expect(LeagueDivision.fromId('gold'), LeagueDivision.gold);
      expect(LeagueDivision.fromId('unknown'), LeagueDivision.bronze);
      expect(LeagueDivision.fromId(null), LeagueDivision.bronze);

      expect(LeagueDivision.bronze.previous, isNull);
      expect(LeagueDivision.bronze.next, LeagueDivision.silver);
      expect(LeagueDivision.diamond.next, isNull);
      expect(LeagueDivision.diamond.previous, LeagueDivision.sapphire);
    });

    test('корректно определяет зоны повышения, сохранения и вылета', () {
      // В Бронзе нет зоны вылета, есть зона повышения (индексы 0..4)
      expect(LeagueDivision.bronze.zoneForRank(0, 20), LeagueZone.promotion);
      expect(LeagueDivision.bronze.zoneForRank(4, 20), LeagueZone.promotion);
      expect(LeagueDivision.bronze.zoneForRank(5, 20), LeagueZone.safe);
      expect(LeagueDivision.bronze.zoneForRank(19, 20), LeagueZone.safe);

      // В Серебре есть обе зоны
      expect(LeagueDivision.silver.zoneForRank(0, 20), LeagueZone.promotion);
      expect(LeagueDivision.silver.zoneForRank(10, 20), LeagueZone.safe);
      expect(LeagueDivision.silver.zoneForRank(15, 20), LeagueZone.demotion);
      expect(LeagueDivision.silver.zoneForRank(19, 20), LeagueZone.demotion);

      // В Алмазе нет зоны повышения
      expect(LeagueDivision.diamond.zoneForRank(0, 20), LeagueZone.safe);
      expect(LeagueDivision.diamond.zoneForRank(19, 20), LeagueZone.demotion);
    });

    test('считает и форматирует таймер до конца недели', () {
      // Воскресенье 12:00 UTC → до 23:59:59 осталось 11 ч 59 мин
      final sunNoon = DateTime.utc(2026, 12, 6, 12, 0);
      final left = LeagueDivision.timeUntilWeekEnd(sunNoon);
      expect(left.inHours, 11);
      expect(LeagueDivision.formatCountdown(left), '11 ч 59 мин');

      // Понедельник 00:00 UTC → осталось 6 д 23 ч
      final monStart = DateTime.utc(2026, 12, 7, 0, 0);
      final leftMon = LeagueDivision.timeUntilWeekEnd(monStart);
      expect(leftMon.inDays, 6);
      expect(LeagueDivision.formatCountdown(leftMon), '6 д 23 ч');
    });
  });

  group('StreakState.leagueDivision', () {
    test('сохраняется в JSON и имеет дефолт bronze', () {
      final json = const StreakState().toJson()..remove('league_division');
      expect(StreakState.fromJson(json).leagueDivision, 'bronze');

      final s = const StreakState().copyWith(leagueDivision: 'sapphire');
      expect(StreakState.fromJson(s.toJson()).leagueDivision, 'sapphire');
    });
  });
}
