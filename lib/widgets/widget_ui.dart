import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../logic/goal_logic.dart' as goal_logic;
import '../models/streak_state.dart';
import '../theme/app_theme.dart';

class FitStreakWidgetUI extends StatelessWidget {
  final StreakState state;
  final Color primaryColor;
  final bool isDark;

  const FitStreakWidgetUI({
    super.key,
    required this.state,
    required this.primaryColor,
    this.isDark = true,
  });

  bool _isSameDay(DateTime? a, DateTime? b) {
    if (a == null || b == null) return false;
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  Set<int> _fallbackCompletedWeekDayIndices(DateTime now) {
    final completed = <int>{};
    if (state.streakCount <= 0 || state.lastCompletionDate == null) {
      return completed;
    }

    final today = DateTime(now.year, now.month, now.day);
    final last = DateTime(
      state.lastCompletionDate!.year,
      state.lastCompletionDate!.month,
      state.lastCompletionDate!.day,
    );
    final daysAgo = today.difference(last).inDays;
    if (daysAgo < 0 || daysAgo > 6) return completed;

    final todayIdx = (now.weekday - 1).clamp(0, 6);
    final lastIdx = todayIdx - daysAgo;
    final count = state.isWeeklyStreak ? 1 : state.streakCount;
    for (var i = 0; i < count; i++) {
      final idx = lastIdx - i;
      if (idx >= 0 && idx <= 6) {
        completed.add(idx);
      }
    }
    return completed;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final now = DateTime.now();
    final todayIdx = (now.weekday - 1).clamp(0, 6);
    final doneToday = _isSameDay(state.lastCompletionDate, now);
    final isWeekly = state.isWeeklyStreak;

    final weekly = goal_logic.computeWeeklyProgress(
      state.sessions,
      state.goalConfig,
      now,
    );
    final completedDays = state.sessions.isNotEmpty
        ? weekly.completedDayIndices
        : _fallbackCompletedWeekDayIndices(now);

    final bgColor = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final elevatedColor = isDark
        ? AppColors.darkSurfaceElevated
        : AppColors.lightSurfaceElevated;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textPrimary = isDark
        ? AppColors.darkTextPrimary
        : AppColors.lightTextPrimary;
    final textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final textMuted = isDark
        ? AppColors.darkTextMuted
        : AppColors.lightTextMuted;

    final weekLabels = s.isEn
        ? const ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su']
        : const ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

    final streakHeadline = isWeekly
        ? s.t(
            '${state.streakCount} нед. стрик',
            '${state.streakCount} wk streak',
          )
        : s.t(
            '${state.streakCount} дн. стрик',
            '${state.streakCount} d streak',
          );

    final ctaDone = isWeekly ? (doneToday || weekly.isCompleted) : doneToday;
    final isEveningUrgent = !ctaDone && now.hour >= 19;

    final bottomStatus = isEveningUrgent
        ? s.t(
            'Вечер — успей закрыть день!',
            'Evening — keep your streak alive!',
          )
        : (isWeekly
              ? s.t(
                  'План недели: ${weekly.workoutsDone}/${weekly.workoutsTarget} · ${weekly.isCompleted ? 'Цель закрыта' : (doneToday ? 'Выполнено' : 'Ждёт сегодня')}',
                  'Weekly goal: ${weekly.workoutsDone}/${weekly.workoutsTarget} · ${weekly.isCompleted ? 'Completed' : (doneToday ? 'Done today' : 'Ready today')}',
                )
              : '${s.workoutType(state.selectedWorkoutType)} · ${doneToday ? s.t('Выполнено', 'Done') : s.t('Ждёт сегодня', 'Ready today')}');

    return Container(
      width: 800,
      height: 400,
      padding: const EdgeInsets.fromLTRB(40, 36, 40, 36),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(48),
        border: Border.all(color: borderColor, width: 3),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Верхняя строка: Стрик и XP
          Row(
            children: [
              const Icon(
                Icons.local_fire_department_rounded,
                color: AppColors.primary,
                size: 44,
              ),
              const SizedBox(width: 12),
              Text(
                streakHeadline,
                style: TextStyle(
                  color: textPrimary,
                  fontSize: 34,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                ),
              ),
              const Spacer(),
              const Icon(
                Icons.bolt_rounded,
                color: AppColors.warning,
                size: 36,
              ),
              const SizedBox(width: 8),
              Text(
                '${state.weeklyXp} XP',
                style: TextStyle(
                  color: textPrimary,
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),

          // Средняя строка: 7-дневная шкала активности
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(7, (i) {
              final isDone = completedDays.contains(i);
              final isToday = i == todayIdx;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isToday
                          ? (isDone
                                ? AppColors.primary
                                : AppColors.primary.withValues(alpha: 0.16))
                          : (isDone ? AppColors.success : elevatedColor),
                      border: Border.all(
                        color: isToday
                            ? AppColors.primary
                            : (isDone ? AppColors.success : borderColor),
                        width: isToday && !isDone ? 4 : 2,
                      ),
                    ),
                    child: isDone
                        ? const Icon(
                            Icons.check_rounded,
                            color: Colors.white,
                            size: 32,
                          )
                        : (isToday
                              ? Container(
                                  width: 20,
                                  height: 20,
                                  decoration: const BoxDecoration(
                                    color: AppColors.primary,
                                    shape: BoxShape.circle,
                                  ),
                                )
                              : null),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    weekLabels[i],
                    style: TextStyle(
                      color: isToday ? AppColors.primary : textMuted,
                      fontSize: 22,
                      fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ],
              );
            }),
          ),

          // Нижняя строка: статус дня/недели + кнопка Старт / Готово
          Row(
            children: [
              Expanded(
                child: Text(
                  bottomStatus,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: textSecondary,
                    fontSize: 26,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 24),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  color: ctaDone ? AppColors.success : AppColors.primary,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  ctaDone
                      ? s.t('Готово', 'Done')
                      : (isEveningUrgent
                            ? s.t('Спасти · 2м', 'Rescue · 2m')
                            : s.t('Старт', 'Start')),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}