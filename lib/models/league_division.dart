import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';

enum LeagueZone { promotion, safe, demotion }

/// Дивизионы еженедельных лиг FitStreak (от Бронзы до Алмаза).
enum LeagueDivision {
  bronze('bronze', 'Бронзовая лига', 'Бронза', 'Bronze League', 'Bronze', Color(0xFFCD7F32)),
  silver('silver', 'Серебряная лига', 'Серебро', 'Silver League', 'Silver', Color(0xFFC0C0C0)),
  gold('gold', 'Золотая лига', 'Золото', 'Gold League', 'Gold', Color(0xFFFFD700)),
  sapphire('sapphire', 'Сапфировая лига', 'Сапфир', 'Sapphire League', 'Sapphire', Color(0xFF29B6F6)),
  diamond('diamond', 'Алмазная лига', 'Алмаз', 'Diamond League', 'Diamond', Color(0xFF80DEEA));

  final String id;
  final String title;
  final String shortTitleRu;
  final String titleEn;
  final String shortTitleEn;
  final Color color;

  const LeagueDivision(
    this.id,
    this.title,
    this.shortTitleRu,
    this.titleEn,
    this.shortTitleEn,
    this.color,
  );

  String localizedTitle(AppStrings s) => s.isEn ? titleEn : title;

  String localizedShortTitle(AppStrings s) =>
      s.isEn ? shortTitleEn : shortTitleRu;

  /// Путь к металлическому SVG-щиту дивизиона (из пакета ассетов v2.0).
  String get badgeAssetPath => 'assets/badges/league_$id.svg';

  /// Контрастный акцент дивизиона для тёмной и светлой тем.
  Color displayColor({required bool isDark}) {
    switch (this) {
      case LeagueDivision.bronze:
        return isDark ? const Color(0xFFD97736) : const Color(0xFF9A3412);
      case LeagueDivision.silver:
        return isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
      case LeagueDivision.gold:
        return isDark ? const Color(0xFFF5B731) : const Color(0xFFB45309);
      case LeagueDivision.sapphire:
        return isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1);
      case LeagueDivision.diamond:
        return isDark ? const Color(0xFF67E8F9) : const Color(0xFF0E7490);
    }
  }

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

  static String formatCountdown(Duration d, {bool isEn = false}) {
    final days = d.inDays;
    final hours = d.inHours % 24;
    final mins = d.inMinutes % 60;
    if (isEn) {
      if (days > 0) return '${days}d ${hours}h';
      if (hours > 0) return '${hours}h ${mins}m';
      return '${mins}m';
    }
    if (days > 0) return '$days д $hours ч';
    if (hours > 0) return '$hours ч $mins мин';
    return '$mins мин';
  }
}