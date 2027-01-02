import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../logic/goal_logic.dart' as goal_logic;
import '../providers/streak_provider.dart';
import '../widgets/muscle_map_widget.dart';
import '../widgets/victory_ritual_overlay.dart';
import '../widgets/victory_story_card.dart';

/// Экран завершения свободной тренировки: короткий ритуал победы (если включён),
/// карточка победы для сторис, чек-ин нагрузки и опциональная заметка.
/// Возвращает `true` после закрытия.
class WorkoutSummaryScreen extends ConsumerStatefulWidget {
  final String workoutType;
  final int durationSeconds;
  final String? sessionId;
  final int? earnedXp;
  final int? streakCount;
  final String? title;
  final int laps;
  final bool leveledUp;
  final int? currentLevel;
  final bool showVictoryRitual;
  final int? previousStreakCount;
  final bool boostApplied;
  final int completedQuestsCount;
  final int readyChestsCount;

  const WorkoutSummaryScreen({
    super.key,
    required this.workoutType,
    required this.durationSeconds,
    this.sessionId,
    this.earnedXp,
    this.streakCount,
    this.title,
    this.laps = 1,
    this.leveledUp = false,
    this.currentLevel,
    this.showVictoryRitual = false,
    this.previousStreakCount,
    this.boostApplied = false,
    this.completedQuestsCount = 0,
    this.readyChestsCount = 0,
  });

  @override
  ConsumerState<WorkoutSummaryScreen> createState() =>
      _WorkoutSummaryScreenState();
}

class _WorkoutSummaryScreenState extends ConsumerState<WorkoutSummaryScreen> {
  late bool _ritualDone = !widget.showVictoryRitual;

  String _formatDuration(int seconds, AppStrings s) {
    final mins = seconds ~/ 60;
    final secs = seconds % 60;
    if (mins == 0) return s.t('$secs сек', '${secs}s');
    if (secs == 0) return s.t('$mins мин', '$mins min');
    return s.t('$minsм $secsс', '${mins}m ${secs}s');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final state = ref.watch(streakProvider);
    final now = clock.now();
    final clampedSeconds =
        widget.durationSeconds.clamp(0, StreakNotifier.maxWorkoutSeconds);
    final baseXp = 10 + (clampedSeconds ~/ 60) * 10;
    final displayXp = widget.earnedXp ??
        (state.isXpBoostActive(now) ? baseXp * 2 : baseXp);
    final isWeekly = state.isWeeklyStreak;
    final int nextStreak;
    if (widget.streakCount != null) {
      nextStreak = widget.streakCount!;
    } else if (isWeekly) {
      final weekly = goal_logic.computeWeeklyProgress(
        state.sessions,
        state.goalConfig,
        now,
      );
      nextStreak = (weekly.workoutsDone < weekly.workoutsTarget &&
              weekly.workoutsDone + 1 >= weekly.workoutsTarget)
          ? state.streakCount + 1
          : state.streakCount;
    } else {
      final wasCompletedToday = state.lastCompletionDate != null &&
          state.lastCompletionDate!.year == now.year &&
          state.lastCompletionDate!.month == now.month &&
          state.lastCompletionDate!.day == now.day;
      nextStreak =
          wasCompletedToday ? state.streakCount : state.streakCount + 1;
    }

    final resolvedLevel =
        widget.currentLevel ?? ref.read(streakProvider.notifier).level;

    if (!_ritualDone) {
      return VictoryRitualOverlay(
        previousStreak: widget.previousStreakCount ?? nextStreak,
        streakCount: nextStreak,
        isWeeklyStreak: isWeekly,
        earnedXp: displayXp,
        boostApplied: widget.boostApplied,
        completedQuestsCount: widget.completedQuestsCount,
        readyChestsCount: widget.readyChestsCount,
        leveledUp: widget.leveledUp,
        currentLevel: resolvedLevel,
        onCompleted: () {
          if (mounted) setState(() => _ritualDone = true);
        },
      );
    }

    final regions =
        MuscleMapAnalyzer.regionsForWorkoutType(widget.workoutType);
    final displayTitle = (widget.title != null && widget.title!.isNotEmpty)
        ? widget.title!
        : s.workoutType(widget.workoutType);

    return VictoryScreenBody(
      streakCount: nextStreak,
      isWeeklyStreak: isWeekly,
      title: displayTitle,
      subtitle:
          s.t('Свободная тренировка · Выполнено', 'Free workout · Completed'),
      durationValue: _formatDuration(widget.durationSeconds, s),
      xpValue: '+$displayXp XP',
      thirdValue: widget.laps > 1
          ? s.t('${widget.laps} кр.', '${widget.laps} laps')
          : s.t('Свободная', 'Free'),
      thirdLabel: widget.laps > 1
          ? s.t('Круги', 'Laps')
          : s.t('Формат', 'Mode'),
      activeRegions: regions,
      workoutType: widget.workoutType,
      leveledUp: widget.leveledUp,
      currentLevel: resolvedLevel,
      showNoteField: true,
      onSaveNote: widget.sessionId == null
          ? null
          : (note) => ref
              .read(streakProvider.notifier)
              .updateSessionNote(widget.sessionId!, note),
      onDone: (_, _) {
        if (Navigator.canPop(context)) {
          Navigator.pop(context, true);
        }
      },
    );
  }
}
