/// Чистые правила стриков, XP, недель и лимитов: без Riverpod, Hive и Firebase,
/// чтобы их можно было проверять обычными unit-тестами.
library;

/// Максимум секунд, засчитываемых за одну тренировку.
const int maxWorkoutSeconds = 3 * 60 * 60;

int clampWorkoutSeconds(int seconds) => seconds.clamp(0, maxWorkoutSeconds);

/// Сколько XP нужно, чтобы перейти с уровня [level] на следующий.
int xpRequirement(int level) {
  if (level <= 10) return level * 100;
  if (level <= 20) return 1000 + (level - 10) * 500;
  return 6000 + (level - 20) * 1000;
}

/// Верхний порог XP для защиты цикла расчёта уровня от зависания.
const int maxXp = 10000000;

({int level, int currentXp, int requiredXp}) levelFromXp(int xp) {
  var level = 1;
  var remaining = xp.clamp(0, maxXp);
  while (true) {
    final req = xpRequirement(level);
    if (remaining >= req) {
      remaining -= req;
      level++;
    } else {
      return (level: level, currentXp: remaining, requiredXp: req);
    }
  }
}

/// Понедельник той недели, в которую попадает [now] (время 00:00).
DateTime weekStart(DateTime now) =>
    DateTime(now.year, now.month, now.day - (now.weekday - 1));

/// Нужно ли обнулить недельный XP: неделя не сохранена или уже прошла.
bool needsWeekReset(DateTime? savedWeekStart, DateTime currentWeekStart) {
  if (savedWeekStart == null) return true;
  final saved =
      DateTime(savedWeekStart.year, savedWeekStart.month, savedWeekStart.day);
  return saved.isBefore(currentWeekStart);
}

typedef GapResult = ({
  int missed, // сколько полных дней пропущено (0 — ничего)
  int streak,
  int freezes,
  bool streakLost, // стрик сгорел (заморозок не хватило)
});

/// Считает пропущенные дни и тратит заморозки либо сжигает стрик.
/// [lastCompletion] — дата последней тренировки, [lastGapProcessed] — день,
/// когда пропуски уже учитывались (чтобы не списывать заморозки дважды).
GapResult processGap({
  required DateTime lastCompletion,
  required DateTime? lastGapProcessed,
  required DateTime now,
  required int streak,
  required int freezes,
}) {
  DateTime dateOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);
  final today = dateOnly(now);
  final lastDay = dateOnly(lastCompletion);

  final charged = lastGapProcessed == null
      ? lastDay
      : dateOnly(lastGapProcessed).subtract(const Duration(days: 1));

  final anchor = charged.isAfter(lastDay) ? charged : lastDay;
  final missed = today.difference(anchor).inDays - 1;

  if (missed <= 0 || streak <= 0) {
    return (missed: 0, streak: streak, freezes: freezes, streakLost: false);
  }
  if (freezes >= missed) {
    return (
      missed: missed,
      streak: streak,
      freezes: freezes - missed,
      streakLost: false
    );
  }
  return (missed: missed, streak: 0, freezes: freezes, streakLost: true);
}

/// Возвращает ближайшую дату/время срабатывания напоминания.
/// Если [skipToday] == true (тренировка сегодня уже выполнена) или время уже прошло,
/// переносит напоминание на завтра.
DateTime nextReminderDate(
  DateTime now,
  int hour,
  int minute, {
  bool skipToday = false,
}) {
  final todayTarget = DateTime(now.year, now.month, now.day, hour, minute);
  if (skipToday || !todayTarget.isAfter(now)) {
    return DateTime(now.year, now.month, now.day + 1, hour, minute);
  }
  return todayTarget;
}

/// Стоимость восстановления сгоревшего стрика в кристаллах.
const int streakRepairCost = 500;

/// Окно восстановления сгоревшего стрика (48 часов).
const Duration streakRepairWindow = Duration(hours: 48);

/// Награда за просмотр одного Rewarded-видео и дневной лимит.
const int rewardedAdCrystals = 10;
const int maxRewardedAdsPerDay = 2;

/// Кап запаса заморозок стрика (Free / FitStreak Pro).
const int maxFreeFreezes = 2;
const int maxProFreezes = 4;

/// Длительность буста 2x XP.
const Duration xpBoostDuration = Duration(minutes: 30);

/// Можно ли восстановить недавно сгоревший стрик.
bool canRepairStreak({
  required int lostStreak,
  required DateTime? lostAt,
  required DateTime now,
}) {
  if (lostStreak <= 0 || lostAt == null) return false;
  final elapsed = now.difference(lostAt);
  return !elapsed.isNegative && elapsed <= streakRepairWindow;
}
