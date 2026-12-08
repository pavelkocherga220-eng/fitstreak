import '../models/goal_config.dart';
import '../models/workout_session.dart';
import 'streak_logic.dart';

/// Ключ недели в формате YYYY-MM-DD (понедельник этой недели).
String weekKey(DateTime dt) {
  final mon = weekStart(dt);
  final mm = mon.month.toString().padLeft(2, '0');
  final dd = mon.day.toString().padLeft(2, '0');
  return '${mon.year}-$mm-$dd';
}

/// Ключ месяца в формате YYYY-MM.
String monthKey(DateTime dt) {
  final mm = dt.month.toString().padLeft(2, '0');
  return '${dt.year}-$mm';
}

class WeeklyGoalProgress {
  final String key;
  final int workoutsDone;
  final int workoutsTarget;
  final int activeMinutes;
  final int minutesTarget;
  final Set<int> completedDayIndices; // 0 = Пн ... 6 = Вс
  final int goalStreakWeeks;
  final bool isClaimed;

  const WeeklyGoalProgress({
    required this.key,
    required this.workoutsDone,
    required this.workoutsTarget,
    required this.activeMinutes,
    required this.minutesTarget,
    required this.completedDayIndices,
    required this.goalStreakWeeks,
    required this.isClaimed,
  });

  double get workoutsRatio =>
      workoutsTarget <= 0 ? 1.0 : (workoutsDone / workoutsTarget).clamp(0.0, 1.0);

  double get minutesRatio =>
      minutesTarget <= 0 ? 1.0 : (activeMinutes / minutesTarget).clamp(0.0, 1.0);

  bool get isCompleted => workoutsDone >= workoutsTarget;
  bool get canClaim => isCompleted && !isClaimed;

  int get rewardXp => 150;
  int get rewardCrystals => goalStreakWeeks >= 2 ? 40 : 35;
}

class MonthlyGoalProgress {
  final String key;
  final int workoutsDone;
  final int workoutsTarget;
  final int activeMinutes;
  final int minutesTarget;
  final bool isClaimed;

  const MonthlyGoalProgress({
    required this.key,
    required this.workoutsDone,
    required this.workoutsTarget,
    required this.activeMinutes,
    required this.minutesTarget,
    required this.isClaimed,
  });

  double get workoutsRatio =>
      workoutsTarget <= 0 ? 1.0 : (workoutsDone / workoutsTarget).clamp(0.0, 1.0);

  double get minutesRatio =>
      minutesTarget <= 0 ? 1.0 : (activeMinutes / minutesTarget).clamp(0.0, 1.0);

  bool get isCompleted => workoutsDone >= workoutsTarget;
  bool get canClaim => isCompleted && !isClaimed;

  int get rewardXp => 500;
  int get rewardCrystals => 100;
}

enum GoalAdaptationKind { increase, decrease }

class GoalAdaptationSuggestion {
  final GoalAdaptationKind kind;
  final int suggestedWorkouts;
  final int suggestedMinutes;
  final String titleRu;
  final String titleEn;
  final String bodyRu;
  final String bodyEn;

  const GoalAdaptationSuggestion({
    required this.kind,
    required this.suggestedWorkouts,
    required this.suggestedMinutes,
    required this.titleRu,
    required this.titleEn,
    required this.bodyRu,
    required this.bodyEn,
  });
}

int _workoutsInWeek(List<WorkoutSession> sessions, DateTime monday) {
  final nextMonday = monday.add(const Duration(days: 7));
  var count = 0;
  for (final s in sessions) {
    final d = DateTime(s.date.year, s.date.month, s.date.day);
    if (!d.isBefore(monday) && d.isBefore(nextMonday)) {
      count++;
    }
  }
  return count;
}

/// Подсчитывает серию последовательно закрытых недель (с учётом текущей, если она уже закрыта).
int computeWeeklyGoalStreak(
  List<WorkoutSession> sessions,
  GoalConfig config,
  DateTime now,
) {
  final currentMon = weekStart(now);
  var streak = 0;

  if (_workoutsInWeek(sessions, currentMon) >= config.weeklyWorkoutsTarget) {
    streak++;
  }

  var cursor = currentMon.subtract(const Duration(days: 7));
  for (var i = 0; i < 104; i++) {
    if (_workoutsInWeek(sessions, cursor) >= config.weeklyWorkoutsTarget) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 7));
    } else {
      break;
    }
  }
  return streak;
}

WeeklyGoalProgress computeWeeklyProgress(
  List<WorkoutSession> sessions,
  GoalConfig config,
  DateTime now,
) {
  final mon = weekStart(now);
  final nextMon = mon.add(const Duration(days: 7));
  final key = weekKey(now);

  var workouts = 0;
  var totalSeconds = 0;
  final dayIndices = <int>{};

  for (final s in sessions) {
    final d = DateTime(s.date.year, s.date.month, s.date.day);
    if (!d.isBefore(mon) && d.isBefore(nextMon)) {
      workouts++;
      totalSeconds += s.durationSeconds;
      dayIndices.add((s.date.weekday - 1).clamp(0, 6));
    }
  }

  final activeMinutes = totalSeconds ~/ 60;
  final goalStreak = computeWeeklyGoalStreak(sessions, config, now);

  return WeeklyGoalProgress(
    key: key,
    workoutsDone: workouts,
    workoutsTarget: config.weeklyWorkoutsTarget,
    activeMinutes: activeMinutes,
    minutesTarget: config.weeklyMinutesTarget,
    completedDayIndices: dayIndices,
    goalStreakWeeks: goalStreak,
    isClaimed: config.claimedWeeklyKeys.contains(key),
  );
}

MonthlyGoalProgress computeMonthlyProgress(
  List<WorkoutSession> sessions,
  GoalConfig config,
  DateTime now,
) {
  final key = monthKey(now);
  var workouts = 0;
  var totalSeconds = 0;

  for (final s in sessions) {
    if (s.date.year == now.year && s.date.month == now.month) {
      workouts++;
      totalSeconds += s.durationSeconds;
    }
  }

  return MonthlyGoalProgress(
    key: key,
    workoutsDone: workouts,
    workoutsTarget: config.monthlyWorkoutsTarget,
    activeMinutes: totalSeconds ~/ 60,
    minutesTarget: config.monthlyMinutesTarget,
    isClaimed: config.claimedMonthlyKeys.contains(key),
  );
}

/// Умная адаптация цели: повышение после 2 закрытых недель подряд,
/// мягкое снижение после слабой недели (<50%) или долгой паузы (4+ дней).
GoalAdaptationSuggestion? evaluateGoalAdaptation(
  List<WorkoutSession> sessions,
  GoalConfig config,
  DateTime now,
) {
  final currentKey = weekKey(now);
  if (config.dismissedAdaptationWeekKey == currentKey) return null;

  final curMon = weekStart(now);
  final prevMon = curMon.subtract(const Duration(days: 7));
  final prev2Mon = curMon.subtract(const Duration(days: 14));

  final curCount = _workoutsInWeek(sessions, curMon);
  final prevCount = _workoutsInWeek(sessions, prevMon);
  final prev2Count = _workoutsInWeek(sessions, prev2Mon);
  final target = config.weeklyWorkoutsTarget;

  // 1. Повышение: 2 недели подряд >= 100%
  final twoWeeksStrong =
      (curCount >= target && prevCount >= target) ||
      (prevCount >= target && prev2Count >= target);
  if (twoWeeksStrong && target < 7) {
    final nextWorkouts = (target + 1).clamp(2, 7);
    final nextMinutes = (config.weeklyMinutesTarget + 15).clamp(20, 300);
    return GoalAdaptationSuggestion(
      kind: GoalAdaptationKind.increase,
      suggestedWorkouts: nextWorkouts,
      suggestedMinutes: nextMinutes,
      titleRu: 'Вы готовы к большему',
      titleEn: 'Ready to level up',
      bodyRu:
          '2 недели подряд план закрыт на 100%. Поднять цель до $nextWorkouts тренировок и $nextMinutes мин?',
      bodyEn:
          'You hit 100% two weeks in a row. Raise goal to $nextWorkouts workouts & $nextMinutes min?',
    );
  }

  // 2. Мягкое снижение: есть история, текущая неделя ещё не закрыта,
  // и либо прошлая неделя < 50%, либо простой 4+ полных дней.
  if (sessions.isNotEmpty && target > 2 && curCount < target) {
    final latest = sessions
        .map((s) => s.date)
        .reduce((a, b) => a.isAfter(b) ? a : b);
    final today = DateTime(now.year, now.month, now.day);
    final latestDay = DateTime(latest.year, latest.month, latest.day);
    final idleDays = today.difference(latestDay).inDays;

    final hadOlderHistory = sessions.any((s) => s.date.isBefore(curMon));
    final weakPrevWeek = hadOlderHistory && (prevCount * 2 < target);

    if (weakPrevWeek || idleDays >= 4) {
      final nextWorkouts = (target - 1).clamp(2, 7);
      final nextMinutes = (config.weeklyMinutesTarget - 15).clamp(20, 300);
      return GoalAdaptationSuggestion(
        kind: GoalAdaptationKind.decrease,
        suggestedWorkouts: nextWorkouts,
        suggestedMinutes: nextMinutes,
        titleRu: 'Сохраним темп без стресса',
        titleEn: 'Keep the habit stress-free',
        bodyRu:
            'Была напряжённая неделя — снизим планку до $nextWorkouts тренировок и $nextMinutes мин, чтобы не сбиться с ритма?',
        bodyEn:
            'Busy stretch — ease the target to $nextWorkouts workouts & $nextMinutes min to stay consistent?',
      );
    }
  }

  return null;
}

/// Проверка пропусков для ПОНЕДЕЛЬНОГО режима стрика:
/// - Дни отдыха внутри текущей недели НИКОГДА не сжигают стрик и не тратят заморозки.
/// - Проверяются только полностью завершившиеся прошлые недели.
/// - 1 незакрытая прошлая неделя = 1 заморозка; если заморозок не хватает — стрик сгорает.
GapResult processWeeklyStreakGap({
  required List<WorkoutSession> sessions,
  required DateTime lastCompletion,
  required DateTime? lastGapProcessed,
  required DateTime now,
  required int streak,
  required int freezes,
  required int weeklyWorkoutsTarget,
}) {
  if (streak <= 0) {
    return (missed: 0, streak: 0, freezes: freezes, streakLost: false);
  }

  final currentWeek = weekStart(now);
  final lastCompWeek = weekStart(lastCompletion);
  final lastProcWeek =
      lastGapProcessed != null ? weekStart(lastGapProcessed) : null;

  DateTime checkWeek = (lastProcWeek != null && lastProcWeek.isAfter(lastCompWeek))
      ? lastProcWeek
      : lastCompWeek;

  // Если последняя проверка была уже на текущей неделе — пропусков нет
  if (!checkWeek.isBefore(currentWeek)) {
    return (missed: 0, streak: streak, freezes: freezes, streakLost: false);
  }

  var missedWeeks = 0;
  var cursor = checkWeek;
  var safety = 0;
  while (cursor.isBefore(currentWeek) && safety < 200) {
    final done = _workoutsInWeek(sessions, cursor);
    if (done < weeklyWorkoutsTarget) {
      missedWeeks++;
    }
    cursor = cursor.add(const Duration(days: 7));
    safety++;
  }

  if (missedWeeks <= 0) {
    return (missed: 0, streak: streak, freezes: freezes, streakLost: false);
  }
  if (freezes >= missedWeeks) {
    return (
      missed: missedWeeks,
      streak: streak,
      freezes: freezes - missedWeeks,
      streakLost: false,
    );
  }
  return (missed: missedWeeks, streak: 0, freezes: 0, streakLost: true);
}