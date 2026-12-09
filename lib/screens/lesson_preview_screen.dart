import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_strings.dart';
import '../models/course.dart';
import '../models/exercise.dart';
import '../models/workout_lesson.dart';
import '../theme/app_theme.dart';
import '../widgets/exercise_visual.dart';
import '../widgets/muscle_map_widget.dart';
import 'workout_player_screen.dart';

/// Премиальный экран «Программа урока» перед стартом тренировки:
/// анатомическая карта целевых мышц, список упражнений и кнопка «Упростить».
class LessonPreviewScreen extends StatefulWidget {
  final WorkoutLesson lesson;
  final String courseTitle;
  final CourseCatalog catalog;
  final Color primaryColor;
  final Color secondaryColor;

  const LessonPreviewScreen({
    super.key,
    required this.lesson,
    required this.courseTitle,
    required this.catalog,
    required this.primaryColor,
    required this.secondaryColor,
  });

  @override
  State<LessonPreviewScreen> createState() => _LessonPreviewScreenState();
}

class _LessonPreviewScreenState extends State<LessonPreviewScreen> {
  /// Замены exerciseId по индексу шага, сделанные кнопкой «Упростить».
  final Map<int, String> _simplifiedOverrides = {};

  String _effectiveExerciseId(int index) =>
      _simplifiedOverrides[index] ?? widget.lesson.steps[index].exerciseId;

  WorkoutLesson _buildEffectiveLesson() {
    if (_simplifiedOverrides.isEmpty) return widget.lesson;
    final steps = [
      for (var i = 0; i < widget.lesson.steps.length; i++)
        LessonStep(
          exerciseId: _effectiveExerciseId(i),
          workSeconds: widget.lesson.steps[i].workSeconds,
          restSeconds: widget.lesson.steps[i].restSeconds,
        ),
    ];
    return WorkoutLesson(
      id: widget.lesson.id,
      title: widget.lesson.title,
      subtitle: widget.lesson.subtitle,
      workoutType: widget.lesson.workoutType,
      xpReward: widget.lesson.xpReward,
      laps: widget.lesson.laps,
      steps: steps,
    );
  }

  void _toggleSimplify(int index) {
    final originalId = widget.lesson.steps[index].exerciseId;
    final regression = widget.catalog.regressionFor(originalId);
    if (regression == null) return;

    HapticFeedback.selectionClick();
    setState(() {
      if (_simplifiedOverrides.containsKey(index)) {
        _simplifiedOverrides.remove(index);
      } else {
        _simplifiedOverrides[index] = regression.id;
      }
    });
  }

  void _startWorkout() {
    HapticFeedback.mediumImpact();
    final effective = _buildEffectiveLesson();
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => WorkoutPlayerScreen(
          lesson: effective,
          catalog: widget.catalog,
          primaryColor: widget.primaryColor,
          secondaryColor: widget.secondaryColor,
        ),
      ),
    );
  }

  void _showExerciseTipsSheet(Exercise exercise) {
    final s = AppStrings.of(context);
    final c = context.appColors;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: c.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  ExerciseVisual(
                    exerciseId: exercise.id,
                    accentColor: c.primary,
                    isAnimating: false,
                    circular: true,
                    size: 62,
                    backgroundColor: ExerciseVisual.studioBackdrop,
                    fallback: Container(
                      width: 62,
                      height: 62,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: c.surfaceElevated,
                      ),
                      child: Icon(
                        Icons.fitness_center_rounded,
                        color: c.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          exercise.name,
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          exercise.muscleGroup,
                          style: TextStyle(
                            color: c.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                s.t('ТЕХНИКА ВЫПОЛНЕНИЯ', 'FORM TIPS'),
                style: TextStyle(
                  color: c.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 10),
              for (final tip in exercise.tips) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: c.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        tip,
                        style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 14,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _lapsLabel(int laps, AppStrings s) {
    if (s.isEn) return laps == 1 ? '1 round' : '$laps rounds';
    if (laps % 10 == 1 && laps % 100 != 11) return '$laps круг';
    if (laps % 10 >= 2 && laps % 10 <= 4 && (laps % 100 < 10 || laps % 100 >= 20)) {
      return '$laps круга';
    }
    return '$laps кругов';
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final effectiveLesson = _buildEffectiveLesson();
    final activeRegions = MuscleMapAnalyzer.regionsForLesson(
      effectiveLesson,
      widget.catalog,
    );

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        title: Text(s.t('Программа урока', 'Lesson Briefing')),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: c.border),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              children: [
                // 1. Шапка с анатомической картой мышц и мета-чипами
                AppCard(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      MuscleMapWidget(
                        activeRegions: activeRegions,
                        width: 92,
                        height: 128,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3.5,
                              ),
                              decoration: BoxDecoration(
                                color: c.success.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: c.success.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Text(
                                widget.courseTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: c.success,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              widget.lesson.title,
                              style: TextStyle(
                                color: c.textPrimary,
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                                height: 1.2,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                _MetaPill(
                                  icon: Icons.schedule_rounded,
                                  label: s.t(
                                    '${widget.lesson.estimatedMinutes} мин',
                                    '${widget.lesson.estimatedMinutes} min',
                                  ),
                                ),
                                _MetaPill(
                                  icon: Icons.bolt_rounded,
                                  label: '+${widget.lesson.xpReward} XP',
                                  accent: c.success,
                                ),
                                _MetaPill(
                                  icon: Icons.accessibility_new_rounded,
                                  label: s.t('Без инвентаря', 'No equipment'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 22),

                // 2. Заголовок списка упражнений
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      s.t(
                        'УПРАЖНЕНИЯ (${widget.lesson.steps.length})',
                        'EXERCISES (${widget.lesson.steps.length})',
                      ),
                      style: TextStyle(
                        color: c.textMuted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.9,
                      ),
                    ),
                    Text(
                      _lapsLabel(widget.lesson.laps, s),
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 3. Карточки упражнений с кнопкой «Упростить»
                for (var i = 0; i < widget.lesson.steps.length; i++) ...[
                  _buildExerciseRow(i, s, c),
                  const SizedBox(height: 10),
                ],
              ],
            ),
          ),

          // 4. Липкая нижняя кнопка старта
          Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            decoration: BoxDecoration(
              color: c.surface,
              border: Border(top: BorderSide(color: c.border, width: 1)),
            ),
            child: SafeArea(
              top: false,
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _startWorkout,
                  icon: const Icon(Icons.play_arrow_rounded, size: 22),
                  label: Text(s.t('Начать тренировку', 'Start Workout')),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExerciseRow(int index, AppStrings s, AppThemeColors c) {
    final step = widget.lesson.steps[index];
    final originalId = step.exerciseId;
    final effectiveId = _effectiveExerciseId(index);
    final exercise = widget.catalog.exerciseById(effectiveId);
    final hasRegression = widget.catalog.regressionFor(originalId) != null;
    final isSimplified = _simplifiedOverrides.containsKey(index);

    final durationText = step.restSeconds > 0
        ? s.t(
            '${step.workSeconds} сек · Отдых ${step.restSeconds} сек',
            '${step.workSeconds}s · Rest ${step.restSeconds}s',
          )
        : s.t('${step.workSeconds} сек', '${step.workSeconds}s');

    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      borderColor: isSimplified ? c.success.withValues(alpha: 0.55) : c.border,
      onTap: exercise != null ? () => _showExerciseTipsSheet(exercise) : null,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: isSimplified ? c.success : c.border,
                width: 1.2,
              ),
            ),
            child: ExerciseVisual(
              exerciseId: effectiveId,
              accentColor: isSimplified ? c.success : c.primary,
              isAnimating: false,
              circular: true,
              size: 46,
              backgroundColor: ExerciseVisual.studioBackdrop,
              fallback: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.surfaceElevated,
                ),
                child: Icon(
                  Icons.fitness_center_rounded,
                  color: c.textSecondary,
                  size: 20,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  exercise?.name ?? effectiveId,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  durationText,
                  style: TextStyle(color: c.textSecondary, fontSize: 12.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (hasRegression)
            InkWell(
              onTap: () => _toggleSimplify(index),
              borderRadius: BorderRadius.circular(18),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: isSimplified
                      ? c.success.withValues(alpha: 0.16)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isSimplified
                        ? c.success
                        : c.primary.withValues(alpha: 0.75),
                    width: 1.2,
                  ),
                ),
                child: Text(
                  isSimplified
                      ? s.t('Упрощено ↺', 'Easier ↺')
                      : s.t('Упростить', 'Simplify'),
                  style: TextStyle(
                    color: isSimplified ? c.success : c.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            )
          else
            Icon(
              Icons.chevron_right_rounded,
              color: c.textMuted,
              size: 20,
            ),
        ],
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? accent;

  const _MetaPill({
    required this.icon,
    required this.label,
    this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final fg = accent ?? c.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: accent != null
            ? accent!.withValues(alpha: 0.14)
            : c.surfaceElevated,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: accent != null ? accent!.withValues(alpha: 0.35) : c.border,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: accent ?? c.textPrimary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}