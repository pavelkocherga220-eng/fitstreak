import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../logic/goal_logic.dart' as goal_logic;
import '../providers/streak_provider.dart';
import '../theme/app_theme.dart';

/// Экран завершения свободной тренировки со встроенным полем заметки
/// (без всплывающих диалогов). Возвращает текст заметки при нажатии «Готово».
class WorkoutSummaryScreen extends ConsumerStatefulWidget {
  final String workoutType;
  final int durationSeconds;

  const WorkoutSummaryScreen({
    super.key,
    required this.workoutType,
    required this.durationSeconds,
  });

  @override
  ConsumerState<WorkoutSummaryScreen> createState() =>
      _WorkoutSummaryScreenState();
}

class _WorkoutSummaryScreenState extends ConsumerState<WorkoutSummaryScreen> {
  String _note = '';

  String _formatDuration(int seconds, AppStrings s) {
    final mins = seconds ~/ 60;
    final secs = seconds % 60;
    if (mins == 0) return s.t('$secs сек', '${secs}s');
    if (secs == 0) return s.t('$mins мин', '$mins min');
    return s.t('$mins мин $secs сек', '${mins}m ${secs}s');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final state = ref.watch(streakProvider);
    final estimatedXp = 10 + (widget.durationSeconds ~/ 60) * 10;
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
      nextStreak = state.streakCount == 0 ? 1 : state.streakCount;
    }

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              Center(
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: c.success,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    color: Colors.white,
                    size: 38,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                s.t('Тренировка завершена', 'Workout Complete'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${s.workoutType(widget.workoutType)} · ${_formatDuration(widget.durationSeconds, s)}',
                textAlign: TextAlign.center,
                style: TextStyle(color: c.textSecondary, fontSize: 14),
              ),
              const SizedBox(height: 28),
              Row(
                children: [
                  Expanded(
                    child: AppCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 18,
                      ),
                      child: Column(
                        children: [
                          Icon(Icons.bolt_rounded, color: c.warning, size: 26),
                          const SizedBox(height: 10),
                          Text(
                            '+$estimatedXp XP',
                            style: TextStyle(
                              color: c.textPrimary,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            s.t('Опыт', 'Experience Points'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: c.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 18,
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Icons.local_fire_department_rounded,
                            color: c.primary,
                            size: 26,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            s.streakLong(nextStreak, isWeekly: isWeekly),
                            style: TextStyle(
                              color: c.textPrimary,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            s.t('Стрик', 'Current Streak'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: c.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              AppCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.t('ЗАМЕТКА К ТРЕНИРОВКЕ', 'WORKOUT NOTE'),
                      style: TextStyle(
                        color: c.textMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      onChanged: (v) => _note = v,
                      maxLines: 2,
                      minLines: 1,
                      style: TextStyle(color: c.textPrimary, fontSize: 14),
                      decoration: InputDecoration(
                        prefixIcon: Icon(
                          Icons.edit_note_rounded,
                          color: c.textMuted,
                          size: 20,
                        ),
                        hintText: s.t(
                          'Добавить заметку (необязательно)...',
                          'Add a quick note (optional)...',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, _note.trim()),
                child: Text(s.t('Готово', 'Done')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
