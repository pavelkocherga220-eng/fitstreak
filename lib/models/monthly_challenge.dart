import 'package:flutter/foundation.dart';

import '../l10n/app_strings.dart';

/// Целевое количество выполненных дневных квестов в Месячном вызове (ADR 0013).
const int kMonthlyChallengeTargetQuests = 20;

/// Награда в кристаллах за завершение Месячного вызова (ADR 0013).
const int kMonthlyChallengeRewardCrystals = 100;

final RegExp _monthKeyPattern = RegExp(r'^\d{4}-(0[1-9]|1[0-2])$');

/// Проверяет корректность ключа календарного месяца (`YYYY-MM`).
bool isValidMonthKey(String value) => _monthKeyPattern.hasMatch(value);

/// Извлекает номер месяца (`1..12`) из ключа `YYYY-MM` (или `1` при сбое).
int monthNumberFromKey(String monthKey) {
  final parts = monthKey.split('-');
  if (parts.length == 2) {
    final m = int.tryParse(parts[1]);
    if (m != null && m >= 1 && m <= 12) return m;
  }
  return 1;
}

/// Путь к коллекционному векторному SVG-бейджу месяца (`assets/badges/monthly_01.svg`..`monthly_12.svg`).
String monthlyBadgeAssetPath(String monthKey) {
  final mm = monthNumberFromKey(monthKey).toString().padLeft(2, '0');
  return 'assets/badges/monthly_$mm.svg';
}

/// Локализованное название месяца и года для коллекционного бейджа (например, «Декабрь 2026»).
String monthlyBadgeTitle(String monthKey, AppStrings s) {
  final parts = monthKey.split('-');
  final year = parts.isNotEmpty ? parts.first : '';
  final month = monthNumberFromKey(monthKey);
  const ruMonths = [
    'Январь',
    'Февраль',
    'Март',
    'Апрель',
    'Май',
    'Июнь',
    'Июль',
    'Август',
    'Сентябрь',
    'Октябрь',
    'Ноябрь',
    'Декабрь',
  ];
  const enMonths = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  final label = s.isEn ? enMonths[month - 1] : ruMonths[month - 1];
  return year.isEmpty ? label : '$label $year';
}

/// Короткая подпись месяца для компактной плитки на полке бейджей (например, «Дек 2026»).
String monthlyBadgeShortLabel(String monthKey, AppStrings s) {
  final parts = monthKey.split('-');
  final year = parts.isNotEmpty ? parts.first : '';
  final month = monthNumberFromKey(monthKey);
  const ruShort = [
    'Янв',
    'Фев',
    'Мар',
    'Апр',
    'Май',
    'Июн',
    'Июл',
    'Авг',
    'Сен',
    'Окт',
    'Ноя',
    'Дек',
  ];
  const enShort = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final label = s.isEn ? enShort[month - 1] : ruShort[month - 1];
  return year.isEmpty ? label : '$label $year';
}

/// Тематическое название сезонной эмблемы месяца (`1..12`).
String monthlyChallengeEmblemName(int month, AppStrings s) {
  final idx = month.clamp(1, 12) - 1;
  const ru = [
    'Кристалл старта',
    'Зимний импульс',
    'Весенний рывок',
    'Темп ветра',
    'Майская вершина',
    'Солнцестояние',
    'Пламя июля',
    'Корона лета',
    'Щит упорства',
    'Точность октября',
    'Звезда закалки',
    'Триумф года',
  ];
  const en = [
    'Frost Crystal',
    'Winter Surge',
    'Spring Stride',
    'Velocity',
    'May Summit',
    'Solstice',
    'July Flame',
    'Summer Crown',
    'Iron Shield',
    'Bullseye',
    'Grit Star',
    'Year Triumph',
  ];
  return s.isEn ? en[idx] : ru[idx];
}

/// Прогресс Месячного вызова за текущий календарный месяц (`YYYY-MM`).
@immutable
class MonthlyChallengeProgress {
  final String monthKey;
  final int completedQuests;
  final bool isClaimed;

  const MonthlyChallengeProgress({
    required this.monthKey,
    this.completedQuests = 0,
    this.isClaimed = false,
  });

  bool get isCompleted => completedQuests >= kMonthlyChallengeTargetQuests;
  bool get canClaim => isCompleted && !isClaimed;
  int get remainingQuests => (kMonthlyChallengeTargetQuests - completedQuests)
      .clamp(0, kMonthlyChallengeTargetQuests);
  double get ratio =>
      (completedQuests / kMonthlyChallengeTargetQuests).clamp(0.0, 1.0);

  MonthlyChallengeProgress copyWith({
    String? monthKey,
    int? completedQuests,
    bool? isClaimed,
  }) {
    return MonthlyChallengeProgress(
      monthKey: monthKey ?? this.monthKey,
      completedQuests: completedQuests ?? this.completedQuests,
      isClaimed: isClaimed ?? this.isClaimed,
    );
  }

  Map<String, dynamic> toJson() => {
        'month_key': monthKey,
        'completed_quests': completedQuests,
        'is_claimed': isClaimed,
      };

  static MonthlyChallengeProgress? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final key = raw['month_key']?.toString() ?? '';
    if (!isValidMonthKey(key)) return null;
    final rawCount = raw['completed_quests'];
    final count = rawCount is num
        ? rawCount.toInt()
        : int.tryParse(rawCount?.toString() ?? '') ?? 0;
    final claimed = raw['is_claimed'] is bool ? raw['is_claimed'] as bool : false;
    return MonthlyChallengeProgress(
      monthKey: key,
      completedQuests: count.clamp(0, 1000),
      isClaimed: claimed,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is MonthlyChallengeProgress &&
      other.monthKey == monthKey &&
      other.completedQuests == completedQuests &&
      other.isClaimed == isClaimed;

  @override
  int get hashCode => Object.hash(monthKey, completedQuests, isClaimed);
}
