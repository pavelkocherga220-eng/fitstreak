import 'dart:math';

import 'package:flutter/material.dart';

import '../models/achievement.dart';
import '../models/goal_config.dart';
import '../models/streak_state.dart';
import '../models/workout_note.dart';
import '../models/workout_session.dart';
import 'achievement_tier_logic.dart' as tier_logic;
import 'goal_logic.dart' as goal_logic;
import 'streak_logic.dart' as logic;

/// Базовый список достижений FitStreak.
const List<Achievement> defaultAchievements = [
  Achievement(
    id: 'first',
    title: 'Первый шаг',
    description: 'Завершите 1 тренировку',
    icon: Icons.flag,
    requiredStreak: 1,
  ),
  Achievement(
    id: 'week',
    title: 'Недельный ритм',
    description: 'Стрик в 7 дней подряд',
    icon: Icons.local_fire_department,
    requiredStreak: 7,
  ),
  Achievement(
    id: 'two_weeks',
    title: 'Железная воля',
    description: 'Стрик в 14 дней подряд',
    icon: Icons.bolt,
    requiredStreak: 14,
  ),
  Achievement(
    id: 'month',
    title: 'Легенда фитнеса',
    description: 'Стрик в 30 дней подряд',
    icon: Icons.military_tech,
    requiredStreak: 30,
  ),
  Achievement(
    id: 'monthly_goal_champ',
    title: 'Чемпион месяца',
    description: 'Выполните цель месяца',
    icon: Icons.workspace_premium,
    requiredStreak: 0,
  ),
  Achievement(
    id: 'night_owl',
    title: 'Ночная мотивация',
    description: 'Выполните тренировку с 22:00 до 04:00',
    icon: Icons.nightlight_round,
    isSecret: true,
  ),
  Achievement(
    id: 'marathoner',
    title: 'Марафонец',
    description: 'Выполните 2 тренировки за один день',
    icon: Icons.flash_on,
    isSecret: true,
  ),
];

/// Применяет завершённую тренировку к [state] и возвращает обновлённое состояние.
({StreakState state, bool boostApplied, int earnedXp}) applyFinishedWorkout({
  required StreakState state,
  required int seconds,
  required String note,
  required String type,
  required DateTime now,
  required DateTime weekStart,
  String? title,
  String? lessonId,
  String? courseId,
  int laps = 1,
  List<String> exerciseIds = const [],
}) {
  final cappedSeconds = seconds.clamp(0, logic.maxWorkoutSeconds);
  final wasCompletedToday =
      state.lastCompletionDate != null &&
      state.lastCompletionDate!.year == now.year &&
      state.lastCompletionDate!.month == now.month &&
      state.lastCompletionDate!.day == now.day;

  final baseXp = 10 + (cappedSeconds ~/ 60) * 10;
  var earnedXp = baseXp;
  final boostApplied = state.isXpBoostActive(now);
  if (boostApplied) earnedXp *= 2;
  final keepTimedBoost =
      state.xpBoostExpiresAt != null && now.isBefore(state.xpBoostExpiresAt!);

  final trimmedNote = note.trim();
  final newSession = WorkoutSession(
    id: '${now.microsecondsSinceEpoch}',
    date: now,
    type: type,
    durationSeconds: cappedSeconds,
    title: title,
    lessonId: lessonId,
    courseId: courseId,
    xpEarned: earnedXp,
    laps: laps,
    exerciseIds: exerciseIds,
    note: trimmedNote.isNotEmpty ? trimmedNote : null,
  );
  final newSessions = [...state.sessions, newSession];
  if (newSessions.length > 365) newSessions.removeAt(0);

  final newNotes = trimmedNote.isNotEmpty
      ? [WorkoutNote(type: type, text: trimmedNote, date: now), ...state.notes]
      : state.notes;

  final counts = Map<String, int>.from(state.workoutTypeCounts);
  counts[type] = (counts[type] ?? 0) + 1;

  final weeklyModeActive = state.goalConfig.streakMode == StreakMode.weekly;
  final int nextStreak;
  if (weeklyModeActive) {
    final target = state.goalConfig.weeklyWorkoutsTarget;
    final prevWeekWorkouts = goal_logic
        .computeWeeklyProgress(state.sessions, state.goalConfig, now)
        .workoutsDone;
    final afterWeekWorkouts = goal_logic
        .computeWeeklyProgress(newSessions, state.goalConfig, now)
        .workoutsDone;
    nextStreak = (prevWeekWorkouts < target && afterWeekWorkouts >= target)
        ? state.streakCount + 1
        : state.streakCount;
  } else {
    nextStreak = wasCompletedToday ? state.streakCount : state.streakCount + 1;
  }
  final nextMaxStreak =
      nextStreak > state.maxStreak ? nextStreak : state.maxStreak;
  final morningEveningDelta =
      tier_logic.isMorningOrEveningWorkout(now) ? 1 : 0;

  final nextState = state.copyWith(
    streakCount: nextStreak,
    maxStreak: nextMaxStreak,
    lastCompletionDate: now,
    totalWorkoutsCompleted: state.totalWorkoutsCompleted + 1,
    totalSecondsSpent: state.totalSecondsSpent + cappedSeconds,
    xp: state.xp + earnedXp,
    weeklyXp: state.weeklyXp + earnedXp,
    weekStartDate: state.weekStartDate ?? weekStart,
    hasXpBoost: keepTimedBoost,
    clearXpBoostExpiresAt: !keepTimedBoost,
    sessions: newSessions,
    notes: newNotes,
    todayWorkoutsCount: wasCompletedToday ? state.todayWorkoutsCount + 1 : 1,
    workoutTypeCounts: counts,
    morningEveningWorkoutsCount:
        state.morningEveningWorkoutsCount + morningEveningDelta,
  );

  return (state: nextState, boostApplied: boostApplied, earnedXp: earnedXp);
}

/// Вычисляет новые разблокированные достижения (обычные и секретные).
({
  Set<String> regularUnlocked,
  Set<String> secretUnlocked,
  List<Achievement> newlyUnlocked,
}) evaluateAchievements({
  required StreakState state,
  required List<Achievement> achievements,
  required DateTime now,
}) {
  final newlyUnlocked = <Achievement>[];
  final regUnlocked = Set<String>.from(state.regularUnlocked);

  for (final ach in achievements) {
    if (ach.isSecret) continue;
    final bool achMet;
    if (ach.id == 'first') {
      achMet = state.totalWorkoutsCompleted >= 1;
    } else if (ach.id == 'monthly_goal_champ') {
      achMet =
          state.goalConfig.claimedMonthlyKeys.isNotEmpty ||
          goal_logic
              .computeMonthlyProgress(state.sessions, state.goalConfig, now)
              .isCompleted;
    } else {
      achMet = state.streakCount >= ach.requiredStreak;
    }
    if (achMet && !regUnlocked.contains(ach.id)) {
      regUnlocked.add(ach.id);
      newlyUnlocked.add(ach);
    }
  }

  final secUnlocked = Set<String>.from(state.unlockedAchievements);
  if ((now.hour >= 22 || now.hour < 4) && !secUnlocked.contains('night_owl')) {
    secUnlocked.add('night_owl');
    newlyUnlocked.add(achievements.firstWhere((a) => a.id == 'night_owl'));
  }
  if (state.todayWorkoutsCount >= 2 && !secUnlocked.contains('marathoner')) {
    secUnlocked.add('marathoner');
    newlyUnlocked.add(achievements.firstWhere((a) => a.id == 'marathoner'));
  }

  return (
    regularUnlocked: regUnlocked,
    secretUnlocked: secUnlocked,
    newlyUnlocked: newlyUnlocked,
  );
}

/// Удаляет ошибочную запись тренировки [target] и пересчитывает агрегаты/стрик.
/// Возвращает `null`, если запись не найдена.
StreakState? applyDeletedSession({
  required StreakState state,
  required WorkoutSession target,
  required DateTime now,
  required DateTime currentWeek,
  required List<String> defaultWorkoutTypes,
}) {
  final idx = state.sessions.indexWhere(
    (s) =>
        s.id == target.id ||
        (s.date.isAtSameMomentAs(target.date) &&
            s.durationSeconds == target.durationSeconds &&
            s.type == target.type),
  );
  if (idx == -1) return null;

  final removed = state.sessions[idx];
  final updatedSessions = [...state.sessions]..removeAt(idx);

  bool sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  final wasToday = sameDay(removed.date, now);
  final remainingTodayCount =
      updatedSessions.where((s) => sameDay(s.date, now)).length;

  final counts = Map<String, int>.from(state.workoutTypeCounts);
  if (counts.containsKey(removed.type)) {
    counts[removed.type] = (counts[removed.type]! - 1).clamp(0, 100000);
  }
  counts.removeWhere(
    (k, v) =>
        v <= 0 &&
        !defaultWorkoutTypes.contains(k) &&
        !state.customWorkoutTypes.contains(k),
  );

  final isInCurrentWeek = !removed.date.isBefore(currentWeek);

  DateTime? nextLastCompletion;
  if (updatedSessions.isNotEmpty) {
    nextLastCompletion = updatedSessions
        .map((s) => s.date)
        .reduce((a, b) => a.isAfter(b) ? a : b);
  }

  final remainingRemovedDayCount =
      updatedSessions.where((s) => sameDay(s.date, removed.date)).length;
  var nextStreak = state.streakCount;
  if (state.goalConfig.streakMode == StreakMode.weekly) {
    final targetCount = state.goalConfig.weeklyWorkoutsTarget;
    final beforeRemovedWeek =
        goal_logic.workoutsInWeekFor(state.sessions, removed.date);
    final afterRemovedWeek =
        goal_logic.workoutsInWeekFor(updatedSessions, removed.date);
    if (beforeRemovedWeek >= targetCount && afterRemovedWeek < targetCount) {
      if (isInCurrentWeek) {
        nextStreak = (nextStreak - 1).clamp(0, 10000);
      } else {
        final recomputed = goal_logic.computeWeeklyGoalStreak(
          updatedSessions,
          state.goalConfig,
          now,
        );
        nextStreak = min(nextStreak, recomputed).clamp(0, 10000);
      }
    }
  } else if (remainingRemovedDayCount == 0 && nextStreak > 0) {
    final todayDate = DateTime.utc(now.year, now.month, now.day);
    final removedDate = DateTime.utc(
      removed.date.year,
      removed.date.month,
      removed.date.day,
    );
    final daysAgo = todayDate.difference(removedDate).inDays;
    final recomputed =
        goal_logic.computeDailyStreakFromSessions(updatedSessions, now);
    if (wasToday) {
      final yesterday = DateTime(now.year, now.month, now.day - 1);
      final hasYesterday =
          updatedSessions.any((s) => sameDay(s.date, yesterday));
      nextStreak = hasYesterday
          ? (nextStreak - 1).clamp(0, 10000)
          : min(nextStreak - 1, recomputed).clamp(0, 10000);
    } else if (daysAgo >= 0 && daysAgo <= nextStreak) {
      nextStreak = min(nextStreak, recomputed).clamp(0, 10000);
    }
  }

  final morningEveningDelta =
      tier_logic.isMorningOrEveningWorkout(removed.date) ? 1 : 0;

  return state.copyWith(
    sessions: updatedSessions,
    totalWorkoutsCompleted:
        (state.totalWorkoutsCompleted - 1).clamp(0, 100000),
    totalSecondsSpent:
        (state.totalSecondsSpent - removed.durationSeconds).clamp(0, 100000000),
    xp: (state.xp - removed.xpEarned).clamp(0, 10000000),
    weeklyXp: isInCurrentWeek
        ? (state.weeklyXp - removed.xpEarned).clamp(0, 1000000)
        : state.weeklyXp,
    workoutTypeCounts: counts,
    todayWorkoutsCount: remainingTodayCount,
    streakCount: nextStreak,
    lastCompletionDate: nextLastCompletion,
    clearLastCompletionDate: nextLastCompletion == null,
    morningEveningWorkoutsCount:
        (state.morningEveningWorkoutsCount - morningEveningDelta)
            .clamp(0, 100000),
  );
}
