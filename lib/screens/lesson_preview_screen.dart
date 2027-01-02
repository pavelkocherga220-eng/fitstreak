import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../models/course.dart';
import '../models/exercise.dart';
import '../models/workout_lesson.dart';
import '../services/analytics_service.dart';
import '../services/paywall_navigator.dart';
import '../services/remote_config_service.dart';
import '../theme/app_theme.dart';
import '../widgets/muscle_map_widget.dart';
import '../widgets/tactile_button.dart';
import 'workout_player_screen.dart';

/// Экран «Программа урока» перед стартом тренировки:
/// - Блок «Фокус нагрузки» с процентным распределением по группам мышц
/// - Интерактивный переключатель на многослойный анатомический SVG (Спереди + Сзади)
/// - Чистый список упражнений с кнопкой «Упростить» и детальной анатомией по тапу
class LessonPreviewScreen extends ConsumerStatefulWidget {
  final WorkoutLesson lesson;
  final String courseTitle;
  final CourseCatalog catalog;
  final Color primaryColor;
  final Color secondaryColor;
  final bool lockedByPro;

  const LessonPreviewScreen({
    super.key,
    required this.lesson,
    required this.courseTitle,
    required this.catalog,
    required this.primaryColor,
    required this.secondaryColor,
    this.lockedByPro = false,
  });

  @override
  ConsumerState<LessonPreviewScreen> createState() =>
      _LessonPreviewScreenState();
}

class _LessonPreviewScreenState extends ConsumerState<LessonPreviewScreen> {
  static const Color _proGoldDark = Color(0xFFF5B731);
  static const Color _proGoldLight = Color(0xFFB45309);

  final Map<int, String> _simplifiedOverrides = {};
  bool _showAnatomyExpanded = false;
  bool _unlockedNow = false;

  bool get _isLocked => widget.lockedByPro && !_unlockedNow;

  @override
  void initState() {
    super.initState();
    unawaited(
      AnalyticsService.logLessonPreviewViewed(
        lessonId: widget.lesson.id,
        lockedByPro: widget.lockedByPro,
      ),
    );
  }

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

  Future<void> _openPaywall() async {
    HapticFeedback.selectionClick();
    final unlocked = await PaywallNavigator.open(
      context,
      ref,
      trigger: PaywallTrigger.lockedCourseDay,
      courseTitle: widget.courseTitle,
    );
    if (unlocked && mounted) {
      setState(() => _unlockedNow = true);
    }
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

  void _showExerciseDetailSheet(Exercise exercise) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final profile = MuscleMapAnalyzer.profileForExercise(exercise);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 26),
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
              Text(
                exercise.name,
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                exercise.muscleGroup,
                style: TextStyle(color: c.textSecondary, fontSize: 13.5),
              ),
              const SizedBox(height: 18),

              // Анатомическая карта мышц (Спереди + Сзади) для конкретного упражнения
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  color: c.bg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: c.border),
                ),
                child: AnatomicalMuscleMap(
                  primaryRegions: profile.primary,
                  secondaryRegions: profile.secondary,
                  figureHeight: 164,
                ),
              ),

              const SizedBox(height: 20),
              Text(
                s.t('ТЕХНИКА ВЫПОЛНЕНИЯ', 'FORM TIPS'),
                style: TextStyle(
                  color: c.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                ),
              ),
              const SizedBox(height: 10),
              for (final tip in exercise.tips) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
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
                          height: 1.45,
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
    if (laps % 10 >= 2 &&
        laps % 10 <= 4 &&
        (laps % 100 < 10 || laps % 100 >= 20)) {
      return '$laps круга';
    }
    return '$laps кругов';
  }

  IconData _exerciseIcon(Exercise? ex) {
    switch (ex?.iconName) {
      case 'pushup':
        return Icons.fitness_center_rounded;
      case 'squat':
        return Icons.directions_walk_rounded;
      case 'plank':
      case 'core':
        return Icons.shield_outlined;
      case 'cardio':
        return Icons.directions_run_rounded;
      case 'back':
      case 'stretch':
        return Icons.self_improvement_rounded;
      default:
        return Icons.accessibility_new_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final effectiveLesson = _buildEffectiveLesson();
    final focusItems = MuscleMapAnalyzer.focusBreakdownForLesson(
      effectiveLesson,
      widget.catalog,
    );
    final lessonProfile = MuscleMapAnalyzer.profileForLesson(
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
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
              children: [
                // 1. Шапка урока + Фокус нагрузки + опциональная анатомическая SVG-карта
                AppCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: c.success.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          widget.courseTitle.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: c.success,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        widget.lesson.title,
                        style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        s.t(
                          '${_lapsLabel(widget.lesson.laps, s)} · Без инвентаря · ${widget.lesson.estimatedMinutes} мин · +${widget.lesson.xpReward} XP',
                          '${_lapsLabel(widget.lesson.laps, s)} · No equipment · ${widget.lesson.estimatedMinutes} min · +${widget.lesson.xpReward} XP',
                        ),
                        style: TextStyle(
                          color: c.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Divider(height: 1, color: c.border),
                      const SizedBox(height: 14),

                      // Заголовок «ФОКУС НАГРУЗКИ» + кнопка «Анатомия»
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              s.t('ФОКУС НАГРУЗКИ', 'WORKLOAD FOCUS'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: c.textMuted,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.9,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          InkWell(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(
                                () => _showAnatomyExpanded =
                                    !_showAnatomyExpanded,
                              );
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.accessibility_new_rounded,
                                    size: 14,
                                    color: c.primary,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _showAnatomyExpanded
                                        ? s.t('Скрыть карту', 'Hide map')
                                        : s.t('Карта мышц', 'Muscle map'),
                                    style: TextStyle(
                                      color: c.primary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Горизонтальные шкалы «Фокус нагрузки»
                      Row(
                        children: [
                          for (var i = 0; i < focusItems.length; i++) ...[
                            Expanded(
                              child: _FocusBarColumn(
                                label: MuscleMapAnalyzer.regionLabel(
                                  focusItems[i].region,
                                  s,
                                ),
                                percent: focusItems[i].percent,
                                color: i == 0 ? c.primary : c.success,
                              ),
                            ),
                            if (i < focusItems.length - 1)
                              const SizedBox(width: 12),
                          ],
                        ],
                      ),

                      // Раскрываемая многослойная SVG-карта мышц всего урока
                      AnimatedSize(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOut,
                        child: _showAnatomyExpanded
                            ? Padding(
                                padding: const EdgeInsets.only(top: 18),
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  decoration: BoxDecoration(
                                    color: c.bg,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: c.border),
                                  ),
                                  child: AnatomicalMuscleMap(
                                    primaryRegions: lessonProfile.primary,
                                    secondaryRegions: lessonProfile.secondary,
                                    figureHeight: 152,
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 22),

                if (_isLocked) ...[
                  Builder(
                    builder: (context) {
                      final proGold =
                          Theme.of(context).brightness == Brightness.dark
                              ? _proGoldDark
                              : _proGoldLight;
                      final trialDays =
                          RemoteConfigService.current.paywallTrialDays;
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: proGold.withValues(alpha: 0.11),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: proGold.withValues(alpha: 0.42),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.workspace_premium_rounded,
                              color: proGold,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                trialDays > 0
                                    ? s.t(
                                        'Просмотр упражнений открыт · Запуск с FitStreak Pro ($trialDays дн. бесплатно)',
                                        'Exercise preview open · Start this day with FitStreak Pro ($trialDays days free)',
                                      )
                                    : s.t(
                                        'Просмотр упражнений открыт · Запуск с FitStreak Pro',
                                        'Exercise preview open · Start this day with FitStreak Pro',
                                      ),
                                style: TextStyle(
                                  color: c.textPrimary,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                ],

                // 2. Заголовок списка упражнений
                Text(
                  s.t(
                    'УПРАЖНЕНИЯ · ${widget.lesson.steps.length}',
                    'EXERCISES · ${widget.lesson.steps.length}',
                  ),
                  style: TextStyle(
                    color: c.textMuted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
                const SizedBox(height: 12),

                // 3. Карточки упражнений (спокойные тёмные квадраты, без белых кругов)
                for (var i = 0; i < widget.lesson.steps.length; i++) ...[
                  _buildExerciseRow(i, s, c),
                  const SizedBox(height: 10),
                ],
              ],
            ),
          ),

          // 4. Липкая нижняя кнопка старта / разблокировки Pro
          Container(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
            decoration: BoxDecoration(
              color: c.surface,
              border: Border(top: BorderSide(color: c.border, width: 1)),
            ),
            child: SafeArea(
              top: false,
              child: Tactile3DButton(
                height: 52,
                color: c.primary,
                icon: _isLocked
                    ? Icons.workspace_premium_rounded
                    : Icons.play_arrow_rounded,
                label: _isLocked
                    ? (RemoteConfigService.current.paywallTrialDays > 0
                        ? s.t(
                            'Открыть с Pro · ${RemoteConfigService.current.paywallTrialDays} дн. бесплатно',
                            'Unlock with Pro · ${RemoteConfigService.current.paywallTrialDays} days free',
                          )
                        : s.t(
                            'Открыть с FitStreak Pro',
                            'Unlock with FitStreak Pro',
                          ))
                    : s.t('Начать тренировку', 'Start Workout'),
                onPressed: _isLocked ? _openPaywall : _startWorkout,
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
        : s.t('${step.workSeconds} сек · Без отдыха', '${step.workSeconds}s · No rest');

    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      borderColor: isSimplified ? c.success.withValues(alpha: 0.55) : c.border,
      onTap: exercise != null ? () => _showExerciseDetailSheet(exercise) : null,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: c.surfaceElevated,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSimplified
                    ? c.success.withValues(alpha: 0.5)
                    : c.border,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Center(
              child: Icon(
                _exerciseIcon(exercise),
                color: isSimplified ? c.success : c.textSecondary,
                size: 21,
              ),
            ),
          ),
          const SizedBox(width: 13),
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
                  horizontal: 12,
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

class _FocusBarColumn extends StatelessWidget {
  final String label;
  final int percent;
  final Color color;

  const _FocusBarColumn({
    required this.label,
    required this.percent,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Text(
              '$percent%',
              style: TextStyle(
                color: color,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: (percent / 100).clamp(0.0, 1.0),
            minHeight: 5,
            backgroundColor: c.surfaceElevated,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}