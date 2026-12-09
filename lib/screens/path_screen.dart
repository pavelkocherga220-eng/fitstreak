import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../logic/streak_logic.dart' as logic;
import '../models/course.dart';
import '../models/workout_lesson.dart';
import '../providers/course_provider.dart';
import '../providers/streak_provider.dart';
import '../services/subscription_service.dart';
import '../theme/app_theme.dart';
import '../widgets/exercise_visual.dart';
import 'paywall_screen.dart';
import 'shop_screen.dart';
import 'workout_player_screen.dart';

/// Главная вкладка «Путь»: 100% фокуса на активном уроке курса.
/// Крупная карточка-обложка «Урок на сегодня» и шторка «Программа курса».
class PathScreen extends ConsumerWidget {
  final Color primaryColor;
  final Color secondaryColor;
  final VoidCallback? onOpenGoals;

  const PathScreen({
    super.key,
    required this.primaryColor,
    required this.secondaryColor,
    this.onOpenGoals,
  });

  void _openLesson(
    BuildContext context,
    WorkoutLesson lesson,
    CourseCatalog catalog,
  ) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => WorkoutPlayerScreen(
          lesson: lesson,
          catalog: catalog,
          primaryColor: AppColors.primary,
          secondaryColor: AppColors.success,
        ),
      ),
    );
  }

  void _showCoursePicker(
    BuildContext context,
    WidgetRef ref,
    CourseCatalog catalog,
    String activeCourseId,
  ) {
    final s = AppStrings.of(context);
    final c = context.appColors;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: SingleChildScrollView(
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
              Text(
                s.t('Выберите курс', 'Choose a course'),
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              for (final course in catalog.courses) ...[
                AppCard(
                  padding: const EdgeInsets.all(14),
                  borderColor: course.id == activeCourseId
                      ? c.primary
                      : c.border,
                  backgroundColor: course.id == activeCourseId
                      ? c.primary.withValues(alpha: 0.08)
                      : c.surfaceElevated,
                  onTap: () {
                    final isPro = ref.read(subscriptionProvider).isPro;
                    Navigator.pop(sheetCtx);
                    if (course.isPro && !isPro) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const PaywallScreen(
                            primaryColor: AppColors.primary,
                          ),
                        ),
                      );
                      return;
                    }
                    ref
                        .read(streakProvider.notifier)
                        .setActiveCourse(course.id);
                  },
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    course.title,
                                    style: TextStyle(
                                      color: c.textPrimary,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (course.isPro) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: c.warning.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: c.warning.withValues(alpha: 0.5),
                                      ),
                                    ),
                                    child: Text(
                                      'PRO',
                                      style: TextStyle(
                                        color: c.warning,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${s.lessonsCount(course.lessons.length)} · ${course.description}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: c.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Icon(
                        course.id == activeCourseId
                            ? Icons.check_circle_rounded
                            : Icons.chevron_right_rounded,
                        color: course.id == activeCourseId
                            ? c.primary
                            : c.textMuted,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showCourseProgramSheet(
    BuildContext context,
    Course course,
    CourseCatalog catalog,
    Set<String> completedLessonIds,
    WorkoutLesson? nextLesson,
  ) {
    final s = AppStrings.of(context);
    final c = context.appColors;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        builder: (_, scrollCtrl) => SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: c.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.t('Программа курса', 'Course Program'),
                            style: TextStyle(
                              color: c.textPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            course.title,
                            style: TextStyle(
                              color: c.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${course.lessons.where((l) => completedLessonIds.contains(l.id)).length} / ${course.lessons.length}',
                      style: TextStyle(
                        color: c.success,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: c.border),
              Expanded(
                child: ListView.builder(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                  itemCount: course.lessons.length,
                  itemBuilder: (_, i) {
                    final lesson = course.lessons[i];
                    final isCompleted = completedLessonIds.contains(lesson.id);
                    final isUnlocked = CourseProgressHelper.isLessonUnlocked(
                      course,
                      i,
                      completedLessonIds,
                    );
                    final isCurrent = nextLesson?.id == lesson.id;
                    final isLast = i == course.lessons.length - 1;

                    return IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: 34,
                            child: Column(
                              children: [
                                Container(
                                  width: 30,
                                  height: 30,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isCompleted
                                        ? c.success
                                        : (isCurrent
                                              ? c.primary
                                              : c.surfaceElevated),
                                    border: Border.all(
                                      color: isCompleted
                                          ? c.success
                                          : (isCurrent ? c.primary : c.border),
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Icon(
                                    isCompleted
                                        ? Icons.check_rounded
                                        : (isUnlocked
                                              ? Icons.play_arrow_rounded
                                              : Icons.lock_outline_rounded),
                                    color: (isCompleted || isCurrent)
                                        ? Colors.white
                                        : c.textMuted,
                                    size: 16,
                                  ),
                                ),
                                if (!isLast)
                                  Expanded(
                                    child: Container(
                                      width: 2,
                                      margin: const EdgeInsets.symmetric(
                                        vertical: 4,
                                      ),
                                      color: isCompleted
                                          ? c.success.withValues(alpha: 0.5)
                                          : c.border,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: AppCard(
                                padding: const EdgeInsets.all(14),
                                borderColor: isCurrent
                                    ? c.primary.withValues(alpha: 0.7)
                                    : c.border,
                                backgroundColor: isCurrent
                                    ? c.primary.withValues(alpha: 0.08)
                                    : c.surfaceElevated,
                                onTap: () {
                                  if (!isUnlocked) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          s.t(
                                            'Сначала пройдите предыдущий урок',
                                            'Complete the previous lesson first',
                                          ),
                                        ),
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                    return;
                                  }
                                  Navigator.pop(sheetCtx);
                                  _openLesson(context, lesson, catalog);
                                },
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            lesson.title,
                                            style: TextStyle(
                                              color: isUnlocked
                                                  ? c.textPrimary
                                                  : c.textMuted,
                                              fontSize: 14,
                                              fontWeight: isCurrent
                                                  ? FontWeight.w700
                                                  : FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            s.t(
                                              '${lesson.estimatedMinutes} мин · +${lesson.xpReward} XP · ${s.exercisesCount(lesson.steps.length)}',
                                              '${lesson.estimatedMinutes} min · +${lesson.xpReward} XP · ${s.exercisesCount(lesson.steps.length)}',
                                            ),
                                            style: TextStyle(
                                              color: c.textSecondary,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (isCurrent)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: c.primary,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          s.t('Старт', 'Start'),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      )
                                    else if (isCompleted)
                                      Icon(
                                        Icons.replay_rounded,
                                        color: c.success,
                                        size: 18,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final state = ref.watch(streakProvider);
    final catalogAsync = ref.watch(courseCatalogProvider);

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        title: Text(
          'FitStreak',
          style: TextStyle(
            color: c.textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 20,
            letterSpacing: -0.4,
          ),
        ),
        actions: [
          _StatChip(
            icon: Icons.local_fire_department_rounded,
            color: c.primary,
            value: s.streakShort(
              state.streakCount,
              isWeekly: state.isWeeklyStreak,
            ),
            onTap: onOpenGoals,
          ),
          const SizedBox(width: 8),
          _StatChip(
            icon: Icons.diamond_rounded,
            color: const Color(0xFF38BDF8),
            value: '${state.crystals}',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const ShopScreen(
                  primaryColor: AppColors.primary,
                  secondaryColor: AppColors.success,
                ),
              ),
            ),
          ),
          if (state.streakFreezes > 0) ...[
            const SizedBox(width: 8),
            _StatChip(
              icon: Icons.ac_unit_rounded,
              color: const Color(0xFFA5F3FC),
              value: '${state.streakFreezes}',
              tintedBg: const Color(0xFF38BDF8).withValues(alpha: 0.12),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const ShopScreen(
                    primaryColor: AppColors.primary,
                    secondaryColor: AppColors.success,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(width: 12),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: c.border),
        ),
      ),
      body: catalogAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              s.t(
                'Не удалось загрузить курсы: $err',
                'Failed to load courses: $err',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(color: c.textSecondary),
            ),
          ),
        ),
        data: (catalog) {
          final course = catalog.courseById(state.activeCourseId);
          if (course == null) {
            return Center(
              child: Text(
                s.t('Курсы не найдены', 'No courses found'),
                style: TextStyle(color: c.textSecondary),
              ),
            );
          }

          final doneCount = course.lessons
              .where((l) => state.completedLessonIds.contains(l.id))
              .length;
          final totalCount = course.lessons.length;
          final ratio = CourseProgressHelper.completionRatio(
            course,
            state.completedLessonIds,
          );
          final nextLesson = CourseProgressHelper.nextLessonForCourse(
            course,
            state.completedLessonIds,
          );
          final displayLesson =
              nextLesson ?? (course.lessons.isNotEmpty ? course.lessons.first : null);
          final firstExId = (displayLesson != null && displayLesson.steps.isNotEmpty)
              ? displayLesson.steps.first.exerciseId
              : null;

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            children: [
              // 1. Компактная шапка курса (полное название без обрезки + тонкая полоса прогресса)
              InkWell(
                onTap: () =>
                    _showCoursePicker(context, ref, catalog, course.id),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    course.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: c.textPrimary,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  color: c.textSecondary,
                                  size: 22,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: c.success.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: c.success.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Text(
                              '${(ratio * 100).round()}%',
                              style: TextStyle(
                                color: c.success,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 3,
                          backgroundColor: c.surfaceElevated,
                          valueColor: AlwaysStoppedAnimation<Color>(c.success),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Баннер восстановления стрика (показывается только если доступен ремонт)
              if (ref.read(streakProvider.notifier).canRepairStreak) ...[
                AppCard(
                  padding: const EdgeInsets.all(14),
                  borderColor: c.primary,
                  backgroundColor: c.primary.withValues(alpha: 0.08),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const ShopScreen(
                        primaryColor: AppColors.primary,
                        secondaryColor: AppColors.success,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: c.primary.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.restore_rounded,
                          color: c.primary,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.streakLostTitle(
                                state.lostStreakCount,
                                isWeekly: state.isWeeklyStreak,
                              ),
                              style: TextStyle(
                                color: c.textPrimary,
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              s.t(
                                'Восстановить за ${logic.streakRepairCost} (48 ч)',
                                'Repair for ${logic.streakRepairCost} (48h)',
                              ),
                              style: TextStyle(
                                color: c.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: c.primary),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],

              // 2. Крупная карточка-обложка «УРОК НА СЕГОДНЯ»
              if (displayLesson != null)
                _HeroLessonCoverCard(
                  lesson: displayLesson,
                  isCourseCompleted: nextLesson == null,
                  firstExerciseId: firstExId,
                  onStart: () => _openLesson(context, displayLesson, catalog),
                  onPickAnotherCourse: () =>
                      _showCoursePicker(context, ref, catalog, course.id),
                ),

              const SizedBox(height: 16),

              // 3. Компактная кнопка-пилл «Программа курса · 4 из 10 уроков →»
              AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 15,
                ),
                onTap: () => _showCourseProgramSheet(
                  context,
                  course,
                  catalog,
                  state.completedLessonIds,
                  nextLesson,
                ),
                child: Row(
                  children: [
                    Text(
                      s.t('Программа курса', 'Course Program'),
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.t(
                          '· $doneCount из $totalCount уроков',
                          '· $doneCount of $totalCount lessons',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: c.textSecondary,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward_rounded,
                      color: c.textSecondary,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _HeroLessonCoverCard extends StatelessWidget {
  final WorkoutLesson lesson;
  final bool isCourseCompleted;
  final String? firstExerciseId;
  final VoidCallback onStart;
  final VoidCallback onPickAnotherCourse;

  const _HeroLessonCoverCard({
    required this.lesson,
    required this.isCourseCompleted,
    required this.firstExerciseId,
    required this.onStart,
    required this.onPickAnotherCourse,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final accent = isCourseCompleted ? c.success : c.primary;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: accent.withValues(alpha: 0.55), width: 1.2),
        boxShadow: [
          if (isDark)
            BoxShadow(
              color: accent.withValues(alpha: 0.14),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Верхняя студийная зона с иллюстрацией упражнения
          Container(
            height: 215,
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.1, -0.15),
                radius: 0.95,
                colors: [
                  accent.withValues(alpha: isDark ? 0.22 : 0.14),
                  isDark ? const Color(0xFF141821) : c.surfaceElevated,
                ],
              ),
            ),
            child: Center(
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: accent.withValues(alpha: 0.55),
                    width: 2.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: isDark ? 0.28 : 0.16),
                      blurRadius: 24,
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: firstExerciseId != null
                    ? ExerciseVisual(
                        exerciseId: firstExerciseId!,
                        accentColor: accent,
                        isAnimating: false,
                        circular: true,
                        size: 162,
                        backgroundColor: ExerciseVisual.studioBackdrop,
                        fallback: _CoverFallbackIcon(accent: accent),
                      )
                    : _CoverFallbackIcon(accent: accent),
              ),
            ),
          ),

          // Нижняя контентная часть карточки
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    isCourseCompleted
                        ? s.t('КУРС ПРОЙДЕН', 'COURSE COMPLETE')
                        : s.t('УРОК НА СЕГОДНЯ', "TODAY'S LESSON"),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  isCourseCompleted
                      ? s.t('Отличная работа!', 'Great job!')
                      : lesson.title,
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isCourseCompleted
                      ? s.t(
                          'Все уроки завершены. Выберите новый курс или повторите тренировку.',
                          'All lessons completed. Pick a new course or repeat a workout.',
                        )
                      : s.t(
                          '${lesson.estimatedMinutes} мин · +${lesson.xpReward} XP · ${s.exercisesCount(lesson.steps.length)}',
                          '${lesson.estimatedMinutes} min · +${lesson.xpReward} XP · ${s.exercisesCount(lesson.steps.length)}',
                        ),
                  style: TextStyle(color: c.textSecondary, fontSize: 14),
                ),
                const SizedBox(height: 20),
                if (isCourseCompleted) ...[
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: onPickAnotherCourse,
                      child: Text(s.t('Выбрать новый курс', 'Choose New Course')),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: onStart,
                      child: Text(s.t('Повторить урок 1', 'Repeat Lesson 1')),
                    ),
                  ),
                ] else
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: onStart,
                      icon: const Icon(Icons.play_arrow_rounded, size: 22),
                      label: Text(s.t('Начать урок', 'Start Lesson')),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CoverFallbackIcon extends StatelessWidget {
  final Color accent;
  const _CoverFallbackIcon({required this.accent});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 96,
      height: 96,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: accent.withValues(alpha: 0.14),
        border: Border.all(color: accent.withValues(alpha: 0.4), width: 1.5),
      ),
      child: Icon(Icons.fitness_center_rounded, color: accent, size: 42),
    );
  }
}

class _StatChip extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String value;
  final Color? tintedBg;
  final VoidCallback? onTap;

  const _StatChip({
    required this.icon,
    required this.color,
    required this.value,
    this.tintedBg,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final content = Container(
      padding: EdgeInsets.symmetric(
        horizontal: tintedBg != null ? 8 : 4,
        vertical: 4,
      ),
      decoration: tintedBg != null
          ? BoxDecoration(
              color: tintedBg,
              borderRadius: BorderRadius.circular(10),
            )
          : null,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 17),
          const SizedBox(width: 4),
          Text(
            value,
            style: TextStyle(
              color: c.textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return content;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: content,
    );
  }
}