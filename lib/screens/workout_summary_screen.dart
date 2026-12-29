import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../logic/goal_logic.dart' as goal_logic;
import '../providers/streak_provider.dart';
import '../widgets/muscle_map_widget.dart';
import '../widgets/victory_story_card.dart';

/// Экран завершения свободной тренировки: карточка победы для сторис,
/// чек-ин нагрузки и опциональная заметка. Возвращает текст заметки.
class WorkoutSummaryScreen extends ConsumerWidget {
  final String workoutType;
  final int durationSeconds;

  const WorkoutSummaryScreen({
    super.key,
    required this.workoutType,
    required this.durationSeconds,
  });

  String _formatDuration(int seconds, AppStrings s) {
    final mins = seconds ~/ 60;
    final secs = seconds % 60;
    if (mins == 0) return s.t('$secs сек', '${secs}s');
    if (secs == 0) return s.t('$mins мин', '$mins min');
    return s.t('$minsм $secsс', '${mins}m ${secs}s');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final state = ref.watch(streakProvider);
    final clampedSeconds =
        durationSeconds.clamp(0, StreakNotifier.maxWorkoutSeconds);
    final baseXp = 10 + (clampedSeconds ~/ 60) * 10;
    final estimatedXp = state.isXpBoostActive(DateTime.now()) ? baseXp * 2 : baseXp;
    final isWeekly = state.isWeeklyStreak;
    final int nextStreak;
    if (isWeekly) {
      final weekly = goal_logic.computeWeeklyProgress(
        state.sessions,
        state.goalConfig,
        DateTime.now(),
      );
      nextStreak = (weekly.workoutsDone < weekly.workoutsTarget &&
              weekly.workoutsDone + 1 >= weekly.workoutsTarget)
          ? state.streakCount + 1
          : state.streakCount;
    } else {
      final now = DateTime.now();
      final wasCompletedToday = state.lastCompletionDate != null &&
          state.lastCompletionDate!.year == now.year &&
          state.lastCompletionDate!.month == now.month &&
          state.lastCompletionDate!.day == now.day;
      nextStreak =
          wasCompletedToday ? state.streakCount : state.streakCount + 1;
    }

    final regions = MuscleMapAnalyzer.regionsForWorkoutType(workoutType);

    return VictoryScreenBody(
      streakCount: nextStreak,
      isWeeklyStreak: isWeekly,
      title: s.workoutType(workoutType),
      subtitle: s.t('Свободная тренировка · Выполнено', 'Free workout · Completed'),
      durationValue: _formatDuration(durationSeconds, s),
      xpValue: '+$estimatedXp XP',
      thirdValue: s.t('Свободная', 'Free'),
      thirdLabel: s.t('Формат', 'Mode'),
      activeRegions: regions,
      workoutType: workoutType,
      showNoteField: true,
      onDone: (note, _) => Navigator.pop(context, note),
    );
  }
}