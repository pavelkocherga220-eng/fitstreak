import 'package:flutter/material.dart';

enum LeagueZone { promotion, safe, demotion }

/// Дивизионы еженедельных лиг FitStreak (от Бронзы до Алмаза).
enum LeagueDivision {
  bronze('bronze', 'Бронзовая лига', Color(0xFFCD7F32)),
  silver('silver', 'Серебряная лига', Color(0xFFC0C0C0)),
  gold('gold', 'Золотая лига', Color(0xFFFFD700)),
  sapphire('sapphire', 'Сапфировая лига', Color(0xFF29B6F6)),
  diamond('diamond', 'Алмазная лига', Color(0xFF80DEEA));

  final String id;
  final String title;
  final Color color;

  const LeagueDivision(this.id, this.title, this.color);

  static const int promotionCount = 5;
  static const int demotionCount = 5;

  static LeagueDivision fromId(String? id) {
    for (final d in LeagueDivision.values) {
      if (d.id == id) return d;
    }
    return LeagueDivision.bronze;
  }

  LeagueDivision? get next {
    final i = index + 1;
    return i < LeagueDivision.values.length ? LeagueDivision.values[i] : null;
  }

  LeagueDivision? get previous {
    final i = index - 1;
    return i >= 0 ? LeagueDivision.values[i] : null;
  }

  /// Определяет зону участника (повышение / сохранение / вылет) по месту в списке.
  LeagueZone zoneForRank(int zeroBasedIndex, int totalParticipants) {
    if (next != null && zeroBasedIndex < promotionCount) {
      return LeagueZone.promotion;
    }
    if (previous != null &&
        totalParticipants >= 10 &&
        zeroBasedIndex >= totalParticipants - demotionCount) {
      return LeagueZone.demotion;
    }
    return LeagueZone.safe;
  }

  /// Время до конца текущей недели (воскресенье 23:59:59 UTC).
  static Duration timeUntilWeekEnd(DateTime nowUtc) {
    final utc = nowUtc.toUtc();
    final daysUntilSunday = DateTime.sunday - utc.weekday;
    final weekEnd = DateTime.utc(
      utc.year,
      utc.month,
      utc.day + daysUntilSunday,
      23,
      59,
      59,
    );
    final diff = weekEnd.difference(utc);
    return diff.isNegative ? Duration.zero : diff;
  }

  static String formatCountdown(Duration d) {
    final days = d.inDays;
    final hours = d.inHours % 24;
    final mins = d.inMinutes % 60;
    if (days > 0) return '$days д $hours ч';
    if (hours > 0) return '$hours ч $mins мин';
    return '$mins мин';
  }
}
