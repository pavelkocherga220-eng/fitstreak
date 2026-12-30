import '../models/daily_quest.dart';
import '../models/goal_config.dart';
import '../models/streak_state.dart';
import '../models/workout_session.dart';
import 'monthly_challenge_logic.dart' as monthly_logic;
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

/// Строит словарь {weekKey: количество тренировок} за один проход O(N).
Map<String, int> _buildWeekCounts(List<WorkoutSession> sessions) {
  final map = <String, int>{};
  for (final s in sessions) {
    final k = weekKey(s.date);
    map[k] = (map[k] ?? 0) + 1;
  }
  return map;
}

/// Количество тренировок в той календарной неделе, куда попадает [anyDateInWeek].
int workoutsInWeekFor(List<WorkoutSession> sessions, DateTime anyDateInWeek) {
  final targetKey = weekKey(anyDateInWeek);
  var count = 0;
  for (final s in sessions) {
    if (weekKey(s.date) == targetKey) count++;
  }
  return count;
}

/// Считает актуальный дневной стрик по истории сессий (непрерывная цепочка дней
/// от сегодня или вчера назад).
int computeDailyStreakFromSessions(
  List<WorkoutSession> sessions,
  DateTime now,
) {
  if (sessions.isEmpty) return 0;
  final days = <DateTime>{};
  for (final s in sessions) {
    days.add(DateTime.utc(s.date.year, s.date.month, s.date.day));
  }

  final today = DateTime.utc(now.year, now.month, now.day);
  final yesterday = today.subtract(const Duration(days: 1));

  DateTime cursor;
  if (days.contains(today)) {
    cursor = today;
  } else if (days.contains(yesterday)) {
    cursor = yesterday;
  } else {
    return 0;
  }

  var streak = 0;
  while (days.contains(cursor)) {
    streak++;
    cursor = cursor.subtract(const Duration(days: 1));
  }
  return streak;
}

// ============================================================
// ВЕХИ ЕЖЕДНЕВНОГО СТРИКА (7 / 14 / 30 / 60 ДНЕЙ ПОДРЯД)
// ============================================================

class DailyStreakMilestone {
  final int days;
  final int rewardXp;
  final int rewardCrystals;

  const DailyStreakMilestone({
    required this.days,
    required this.rewardXp,
    required this.rewardCrystals,
  });
}

const List<DailyStreakMilestone> dailyStreakMilestones = [
  DailyStreakMilestone(days: 3, rewardXp: 50, rewardCrystals: 10),
  DailyStreakMilestone(days: 7, rewardXp: 100, rewardCrystals: 20),
  DailyStreakMilestone(days: 14, rewardXp: 200, rewardCrystals: 50),
  DailyStreakMilestone(days: 30, rewardXp: 500, rewardCrystals: 120),
  DailyStreakMilestone(days: 60, rewardXp: 1000, rewardCrystals: 250),
  DailyStreakMilestone(days: 100, rewardXp: 2000, rewardCrystals: 500),
];

class DailyMilestoneProgress {
  final DailyStreakMilestone milestone;
  final int currentStreak;
  final bool isClaimed;

  const DailyMilestoneProgress({
    required this.milestone,
    required this.currentStreak,
    required this.isClaimed,
  });

  bool get isCompleted => currentStreak >= milestone.days;
  bool get canClaim => isCompleted && !isClaimed;
  int get daysLeft => (milestone.days - currentStreak).clamp(0, milestone.days);
  double get ratio =>
      milestone.days <= 0 ? 1.0 : (currentStreak / milestone.days).clamp(0.0, 1.0);
}

List<DailyMilestoneProgress> computeDailyMilestones(
  int streakCount,
  GoalConfig config,
) {
  final safeStreak = streakCount < 0 ? 0 : streakCount;
  return dailyStreakMilestones
      .map(
        (m) => DailyMilestoneProgress(
          milestone: m,
          currentStreak: safeStreak,
          isClaimed: config.claimedDailyMilestones.contains(m.days),
        ),
      )
      .toList();
}

/// Возвращает главную веху для компактной карточки:
/// 1) первую готовую к получению; 2) иначе первую незавершённую; 3) иначе последнюю.
DailyMilestoneProgress activeDailyMilestone(
  int streakCount,
  GoalConfig config,
) {
  final all = computeDailyMilestones(streakCount, config);
  for (final m in all) {
    if (m.canClaim) return m;
  }
  for (final m in all) {
    if (m.milestone.days == config.dailyStreakTarget && !m.isClaimed) {
      return m;
    }
  }
  for (final m in all) {
    if (!m.isClaimed) return m;
  }
  return all.last;
}

/// Есть ли неполученные награды для коралловой точки на вкладке «Цели».
bool hasPendingGoalsBadge(StreakState state, DateTime now) {
  final hasQuestChest = state.dailyQuests.any(
    (q) => q.isCompleted && !q.isRewardClaimed && q.chestRarity != null,
  );
  if (hasQuestChest) return true;

  if (state.activeWager?.canClaim == true) return true;
  if (state.earlyBirdChest?.isOpenAt(now) ?? false) return true;
  if (state.nightOwlChest?.isOpenAt(now) ?? false) return true;
  if (monthly_logic.hasClaimableMonthlyChallenge(state, now)) return true;

  if (state.isWeeklyStreak) {
    final weekly = computeWeeklyProgress(state.sessions, state.goalConfig, now);
    final monthly = computeMonthlyProgress(state.sessions, state.goalConfig, now);
    return weekly.canClaim || monthly.canClaim;
  }

  return computeDailyMilestones(
    state.streakCount,
    state.goalConfig,
  ).any((m) => m.canClaim);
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
  int get rewardCrystals => 25;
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

/// Подсчитывает серию последовательно закрытых недель за O(N).
int computeWeeklyGoalStreak(
  List<WorkoutSession> sessions,
  GoalConfig config,
  DateTime now,
) {
  final counts = _buildWeekCounts(sessions);
  final currentMon = weekStart(now);
  var streak = 0;

  if ((counts[weekKey(currentMon)] ?? 0) >= config.weeklyWorkoutsTarget) {
    streak++;
  }

  var cursor = DateTime(currentMon.year, currentMon.month, currentMon.day - 7);
  for (var i = 0; i < 104; i++) {
    if ((counts[weekKey(cursor)] ?? 0) >= config.weeklyWorkoutsTarget) {
      streak++;
      cursor = DateTime(cursor.year, cursor.month, cursor.day - 7);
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
  final nextMon = DateTime(mon.year, mon.month, mon.day + 7);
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

/// Умная адаптация цели (используется только в понедельном режиме).
GoalAdaptationSuggestion? evaluateGoalAdaptation(
  List<WorkoutSession> sessions,
  GoalConfig config,
  DateTime now,
) {
  final currentKey = weekKey(now);
  if (config.dismissedAdaptationWeekKey == currentKey) return null;

  final counts = _buildWeekCounts(sessions);
  final curMon = weekStart(now);
  final prevMon = DateTime(curMon.year, curMon.month, curMon.day - 7);
  final prev2Mon = DateTime(curMon.year, curMon.month, curMon.day - 14);

  final curCount = counts[weekKey(curMon)] ?? 0;
  final prevCount = counts[weekKey(prevMon)] ?? 0;
  final prev2Count = counts[weekKey(prev2Mon)] ?? 0;
  final target = config.weeklyWorkoutsTarget;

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

  if (sessions.isNotEmpty && target > 2 && curCount < target) {
    final latest = sessions
        .map((s) => s.date)
        .reduce((a, b) => a.isAfter(b) ? a : b);
    final today = DateTime.utc(now.year, now.month, now.day);
    final latestDay = DateTime.utc(latest.year, latest.month, latest.day);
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

/// Проверка пропусков для ПОНЕДЕЛЬНОГО режима стрика.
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

  final counts = _buildWeekCounts(sessions);
  final currentWeek = weekStart(now);
  final lastCompWeek = weekStart(lastCompletion);
  final lastProcWeek =
      lastGapProcessed != null ? weekStart(lastGapProcessed) : null;

  DateTime checkWeek = (lastProcWeek != null && lastProcWeek.isAfter(lastCompWeek))
      ? lastProcWeek
      : lastCompWeek;

  if (!checkWeek.isBefore(currentWeek)) {
    return (missed: 0, streak: streak, freezes: freezes, streakLost: false);
  }

  var missedWeeks = 0;
  var cursor = checkWeek;
  var safety = 0;
  while (cursor.isBefore(currentWeek) && safety < 200) {
    final done = counts[weekKey(cursor)] ?? 0;
    if (done < weeklyWorkoutsTarget) {
      missedWeeks++;
    }
    cursor = DateTime(cursor.year, cursor.month, cursor.day + 7);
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
  return (missed: missedWeeks, streak: 0, freezes: freezes, streakLost: true);
}

// ============================================================
// МИКРО-ПРОГРЕСС КВЕСТОВ ДНЯ И ТАЙМЕР ДО ОБНОВЛЕНИЯ
// ============================================================

class DailyQuestProgress {
  final int current;
  final int target;
  final String labelRu;
  final String labelEn;

  const DailyQuestProgress({
    required this.current,
    required this.target,
    required this.labelRu,
    required this.labelEn,
  });

  double get ratio =>
      target <= 0 ? 1.0 : (current / target).clamp(0.0, 1.0);
}

/// Вычисляет реальный микро-прогресс дневного квеста по сегодняшним сессиям.
DailyQuestProgress computeQuestProgress(
  DailyQuest quest,
  List<WorkoutSession> sessions,
  DateTime now,
) {
  final todaySessions = sessions.where(
    (s) =>
        s.date.year == now.year &&
        s.date.month == now.month &&
        s.date.day == now.day,
  );

  final todayMinutes =
      todaySessions.fold<int>(0, (sum, s) => sum + s.durationSeconds) ~/ 60;
  final todayWorkouts = todaySessions.length;
  final id = quest.id;

  // Квесты на длительность в минутах
  int? targetMinutes;
  if (id == 'min_5' || id == 'duration_5') targetMinutes = 5;
  if (id == 'min_10' || id == 'duration_10') targetMinutes = 10;
  if (id == 'min_15' || id == 'duration_15') targetMinutes = 15;
  if (id == 'min_30' || id == 'duration_30') targetMinutes = 30;
  if (targetMinutes != null) {
    final cur = quest.isCompleted
        ? targetMinutes
        : todayMinutes.clamp(0, targetMinutes);
    return DailyQuestProgress(
      current: cur,
      target: targetMinutes,
      labelRu: '$cur / $targetMinutes мин',
      labelEn: '$cur / $targetMinutes min',
    );
  }

  // Квест на 2 тренировки за день
  if (id == 'double' || id == 'two_workouts') {
    final cur = quest.isCompleted ? 2 : todayWorkouts.clamp(0, 2);
    return DailyQuestProgress(
      current: cur,
      target: 2,
      labelRu: '$cur / 2 трен.',
      labelEn: '$cur / 2 workouts',
    );
  }

  // Квесты на прохождение урока по карте пути
  if (id.startsWith('lesson') ||
      id == 'path_lesson' ||
      id == 'no_skip' ||
      id == 'clean_lesson') {
    final cur = quest.isCompleted ? 1 : 0;
    return DailyQuestProgress(
      current: cur,
      target: 1,
      labelRu: '$cur / 1 урок',
      labelEn: '$cur / 1 lesson',
    );
  }

  // Все остальные (тип тренировки, утро/вечер, любая тренировка)
  final cur = quest.isCompleted ? 1 : 0;
  return DailyQuestProgress(
    current: cur,
    target: 1,
    labelRu: '$cur / 1 трен.',
    labelEn: '$cur / 1 workout',
  );
}

/// Время до локальной полуночи (обновление ежедневных квестов).
Duration timeUntilDayEnd(DateTime now) {
  final nextMidnight = DateTime(now.year, now.month, now.day + 1);
  final diff = nextMidnight.difference(now);
  return diff.isNegative ? Duration.zero : diff;
}

/// Компактный формат обратного отсчёта: «14ч 20м» / «14h 20m».
String formatDailyResetCountdown(Duration d, {required bool isEn}) {
  final hours = d.inHours;
  final mins = d.inMinutes % 60;
  if (isEn) {
    if (hours > 0) return '${hours}h ${mins}m';
    return '${mins}m';
  }
  if (hours > 0) return '$hoursч $minsм';
  return '$minsм';
}
