import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../logic/goal_logic.dart' as goal_logic;
import '../logic/streak_logic.dart' as logic;
import '../models/course.dart';
import '../models/workout_lesson.dart';
import '../providers/course_provider.dart';
import '../providers/streak_provider.dart';
import '../services/cover_asset_resolver.dart';
import '../services/subscription_service.dart';
import '../theme/app_theme.dart';
import '../widgets/mascot_companion.dart';
import '../widgets/tactile_button.dart';
import 'lesson_preview_screen.dart';
import 'paywall_screen.dart';
import 'shop_screen.dart';
import 'workout_player_screen.dart';

/// Главная вкладка «Путь» (Редакционный стиль Nike / Ladder):
/// - Лаконичная шапка «Сегодня» без обрезки
/// - Открытая полоска ритма Пн–Вс прямо на тёмном фоне
/// - Полноразмерная редакционная карточка «Урок на сегодня» (поддерживает обложки assets/covers/)
/// - Блок «Быстрый старт»: 2-минутка и Программа курса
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
    HapticFeedback.mediumImpact();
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

  void _openLessonPreview(
    BuildContext context,
    WorkoutLesson lesson,
    String courseTitle,
    CourseCatalog catalog,
  ) {
    HapticFeedback.selectionClick();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LessonPreviewScreen(
          lesson: lesson,
          courseTitle: courseTitle,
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
                                  _openLessonPreview(
                                    context,
                                    lesson,
                                    course.title,
                                    catalog,
                                  );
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
    final now = DateTime.now();

    final weeklySnapshot = goal_logic.computeWeeklyProgress(
      state.sessions,
      state.goalConfig,
      now,
    );
    final todayIdx = (now.weekday - 1).clamp(0, 6);

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        titleSpacing: 20,
        title: Text(
          s.t('Сегодня', 'Today'),
          style: TextStyle(
            color: c.textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 24,
            letterSpacing: -0.6,
          ),
        ),
        actions: [
          _HeaderPill(
            icon: Icons.local_fire_department_rounded,
            color: c.primary,
            value: s.streakShort(
              state.streakCount,
              isWeekly: state.isWeeklyStreak,
            ),
            onTap: onOpenGoals,
          ),
          const SizedBox(width: 8),
          _HeaderPill(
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
          const SizedBox(width: 16),
        ],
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
          final nextLesson = CourseProgressHelper.nextLessonForCourse(
            course,
            state.completedLessonIds,
          );
          final displayLesson =
              nextLesson ?? (course.lessons.isNotEmpty ? course.lessons.first : null);
          final currentDayIndex = displayLesson != null
              ? (course.lessons.indexWhere((l) => l.id == displayLesson.id) + 1)
                  .clamp(1, totalCount.clamp(1, 999))
              : 1;

          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
            children: [
              // 1. Открытая полоска недельного ритма Пн–Вс (без лишней коробки)
              _OpenWeekStrip(
                completedDays: weeklySnapshot.completedDayIndices,
                todayIndex: todayIdx,
              ),
              const SizedBox(height: 16),

              // Баннер восстановления стрика (если доступен ремонт)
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
                      MascotCompanion(
                        pose: 'bear_freeze',
                        size: 46,
                        fallback: Container(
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

              // 2. Полноразмерная редакционная Hero-карточка «Урок на сегодня»
              if (displayLesson != null)
                _EditorialHeroCard(
                  course: course,
                  lesson: displayLesson,
                  dayNumber: currentDayIndex,
                  totalDays: totalCount,
                  isCourseCompleted: nextLesson == null,
                  onPickCourse: () =>
                      _showCoursePicker(context, ref, catalog, course.id),
                  onPreview: () => _openLessonPreview(
                    context,
                    displayLesson,
                    course.title,
                    catalog,
                  ),
                  onStart: () => _openLesson(context, displayLesson, catalog),
                ),

              const SizedBox(height: 22),

              // 3. Секция «Быстрый старт» — две чистые плитки
              Padding(
                padding: const EdgeInsets.only(left: 2, bottom: 12),
                child: Text(
                  s.t('Быстрый старт', 'Quick Start'),
                  style: TextStyle(
                    color: c.textSecondary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.1,
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: _QuickActionTile(
                      icon: Icons.bolt_rounded,
                      accent: c.warning,
                      title: s.t('2-минутка', '2-Min Rescue'),
                      subtitle: s.t('Спасти стрик', 'Save your streak'),
                      onTap: () => _openLesson(
                        context,
                        catalog.emergencyLesson,
                        catalog,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _QuickActionTile(
                      icon: Icons.route_rounded,
                      accent: c.primary,
                      title: s.t('Программа курса', 'Course Program'),
                      subtitle: s.t(
                        '$doneCount из $totalCount уроков',
                        '$doneCount of $totalCount lessons',
                      ),
                      onTap: () => _showCourseProgramSheet(
                        context,
                        course,
                        catalog,
                        state.completedLessonIds,
                        nextLesson,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Тактильная 7-дневная полоска ритма:
/// прошлые выполненные — зелёные, наступивший «Сегодня» — оранжевый огонь, будущие — графит.
class _OpenWeekStrip extends StatelessWidget {
  final Set<int> completedDays;
  final int todayIndex;

  const _OpenWeekStrip({
    required this.completedDays,
    required this.todayIndex,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final labels = s.isEn
        ? const ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su']
        : const ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
      child: Row(
        children: List.generate(7, (i) {
          final done = completedDays.contains(i);
          final isToday = i == todayIndex;
          final isPast = i < todayIndex;

          final Color fillColor;
          final Color borderColor;
          final Color? lipColor;
          final Color labelColor;

          if (isToday) {
            fillColor = done
                ? c.primary
                : c.primary.withValues(alpha: 0.16);
            borderColor = c.primary;
            lipColor = done
                ? Tactile3DButton.darkenLip(c.primary)
                : c.primary.withValues(alpha: 0.28);
            labelColor = c.primary;
          } else if (done) {
            fillColor = c.success;
            borderColor = c.success;
            lipColor = Tactile3DButton.darkenLip(c.success);
            labelColor = c.textSecondary;
          } else if (isPast) {
            fillColor = c.surfaceElevated;
            borderColor = c.border;
            lipColor = null;
            labelColor = c.textMuted;
          } else {
            fillColor = c.surface;
            borderColor = c.border;
            lipColor = null;
            labelColor = c.textMuted;
          }

          return Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  labels[i],
                  maxLines: 1,
                  style: TextStyle(
                    color: labelColor,
                    fontSize: 12,
                    fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: fillColor,
                    border: Border.all(
                      color: borderColor,
                      width: isToday && !done ? 2.2 : 1.3,
                    ),
                    boxShadow: lipColor != null
                        ? [
                            BoxShadow(
                              color: lipColor,
                              offset: const Offset(0, 2.5),
                              blurRadius: 0,
                            ),
                            if (isToday)
                              BoxShadow(
                                color: c.primary.withValues(alpha: 0.32),
                                blurRadius: 12,
                              ),
                          ]
                        : null,
                  ),
                  child: done
                      ? const Icon(
                          Icons.check_rounded,
                          color: Colors.white,
                          size: 17,
                        )
                      : (isToday
                            ? Center(
                                child: Container(
                                  width: 9,
                                  height: 9,
                                  decoration: BoxDecoration(
                                    color: c.primary,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              )
                            : null),
                ),
                const SizedBox(height: 6),
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isToday ? c.primary : Colors.transparent,
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

/// Полноразмерная редакционная карточка «Урок на сегодня».
class _EditorialHeroCard extends StatefulWidget {
  final Course course;
  final WorkoutLesson lesson;
  final int dayNumber;
  final int totalDays;
  final bool isCourseCompleted;
  final VoidCallback onPickCourse;
  final VoidCallback onPreview;
  final VoidCallback onStart;

  const _EditorialHeroCard({
    required this.course,
    required this.lesson,
    required this.dayNumber,
    required this.totalDays,
    required this.isCourseCompleted,
    required this.onPickCourse,
    required this.onPreview,
    required this.onStart,
  });

  @override
  State<_EditorialHeroCard> createState() => _EditorialHeroCardState();
}

class _EditorialHeroCardState extends State<_EditorialHeroCard> {
  String? _coverPath;

  @override
  void initState() {
    super.initState();
    _loadCover();
  }

  @override
  void didUpdateWidget(covariant _EditorialHeroCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.course.id != widget.course.id) {
      _loadCover();
    }
  }

  Future<void> _loadCover() async {
    final path = await CoverAssetResolver.courseCover(widget.course.id);
    if (mounted) setState(() => _coverPath = path);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final accent = widget.isCourseCompleted ? c.success : c.primary;
    final hasCover = _coverPath != null;

    return Container(
      constraints: const BoxConstraints(minHeight: 356),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: const Color(0xFF12151C),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.09),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // 1. Фон: реальная студийная обложка (если загружена) либо встроенный тёмный студийный свет
          Positioned.fill(
            child: hasCover
                ? Image.asset(_coverPath!, fit: BoxFit.cover)
                : _EditorialStudioBackdrop(
                    accent: accent,
                    dayNumber: widget.dayNumber,
                  ),
          ),

          // 2. Кинематографичное затемнение снизу для 100% читаемости текста
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.36, 0.72, 1.0],
                  colors: [
                    Colors.black.withValues(alpha: hasCover ? 0.30 : 0.08),
                    Colors.black.withValues(alpha: hasCover ? 0.25 : 0.14),
                    const Color(0xFF0E1015).withValues(alpha: 0.88),
                    const Color(0xFF0B0D11),
                  ],
                ),
              ),
            ),
          ),

          // 3. Контент карточки
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Верхний ряд: пилл «УРОК НА СЕГОДНЯ» + переключатель курса
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.50),
                        ),
                      ),
                      child: Text(
                        widget.isCourseCompleted
                            ? s.t('КУРС ПРОЙДЕН', 'COURSE COMPLETE')
                            : s.t('УРОК НА СЕГОДНЯ', "TODAY'S LESSON"),
                        style: TextStyle(
                          color: Color.lerp(accent, Colors.white, 0.28),
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.9,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: InkWell(
                          onTap: widget.onPickCourse,
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.12),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    widget.course.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 2),
                                const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  color: Colors.white70,
                                  size: 16,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 112),

                // Нижняя редакционная зона
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.t(
                        'ДЕНЬ ${widget.dayNumber} ИЗ ${widget.totalDays}',
                        'DAY ${widget.dayNumber} OF ${widget.totalDays}',
                      ),
                      style: TextStyle(
                        color: accent,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.isCourseCompleted
                          ? s.t('Курс полностью пройден!', 'Course Completed!')
                          : widget.lesson.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 25,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.6,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Стеклянные чипы метаданных
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _GlassMetaPill(
                          icon: Icons.schedule_rounded,
                          label: s.t(
                            '${widget.lesson.estimatedMinutes} мин',
                            '${widget.lesson.estimatedMinutes} min',
                          ),
                        ),
                        _GlassMetaPill(
                          icon: Icons.format_list_bulleted_rounded,
                          label: s.exercisesCount(widget.lesson.steps.length),
                          onTap: widget.onPreview,
                        ),
                        _GlassMetaPill(
                          label: '+${widget.lesson.xpReward} XP',
                          accent: accent,
                        ),
                      ],
                    ),

                    const SizedBox(height: 18),

                    // Главная кнопка + круглая кнопка предпросмотра упражнений
                    Row(
                      children: [
                        Expanded(
                          child: Tactile3DButton(
                            onPressed: widget.isCourseCompleted
                                ? widget.onPickCourse
                                : widget.onStart,
                            color: accent,
                            height: 50,
                            borderRadius: 18,
                            icon: widget.isCourseCompleted
                                ? Icons.explore_rounded
                                : Icons.play_arrow_rounded,
                            label: widget.isCourseCompleted
                                ? s.t('Выбрать новый курс', 'Choose Course')
                                : s.t('Начать урок', 'Start Lesson'),
                          ),
                        ),
                        if (!widget.isCourseCompleted) ...[
                          const SizedBox(width: 10),
                          Tooltip(
                            message: s.t('Программа урока', 'Lesson Briefing'),
                            child: InkWell(
                              onTap: widget.onPreview,
                              customBorder: const CircleBorder(),
                              child: Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white.withValues(alpha: 0.08),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.16),
                                  ),
                                ),
                                child: const Icon(
                                  Icons.format_list_bulleted_rounded,
                                  color: Colors.white,
                                  size: 21,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Атмосферный студийный фон по умолчанию (пока не добавлены фото-обложки или маскот).
class _EditorialStudioBackdrop extends StatelessWidget {
  final Color accent;
  final int dayNumber;

  const _EditorialStudioBackdrop({
    required this.accent,
    required this.dayNumber,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Container(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0.75, -0.55),
              radius: 1.25,
              colors: [
                accent.withValues(alpha: 0.34),
                const Color(0xFF1A1517),
                const Color(0xFF0E1016),
              ],
            ),
          ),
        ),
        // Крупный архитектурный номер дня в качестве тонкого editorial-акцента
        Positioned(
          right: 18,
          top: 46,
          child: Text(
            dayNumber.toString().padLeft(2, '0'),
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.06),
              fontSize: 124,
              fontWeight: FontWeight.w900,
              height: 0.9,
              letterSpacing: -6,
            ),
          ),
        ),
      ],
    );
  }
}

class _GlassMetaPill extends StatelessWidget {
  final IconData? icon;
  final String label;
  final Color? accent;
  final VoidCallback? onTap;

  const _GlassMetaPill({
    this.icon,
    required this.label,
    this.accent,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: accent != null
            ? accent!.withValues(alpha: 0.18)
            : Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accent != null
              ? accent!.withValues(alpha: 0.42)
              : Colors.white.withValues(alpha: 0.12),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 13,
              color: accent ?? Colors.white70,
            ),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              color: accent != null
                  ? Color.lerp(accent, Colors.white, 0.25)
                  : Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return pill;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: pill,
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _QuickActionTile({
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: accent, size: 22),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              title,
              maxLines: 1,
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: c.textSecondary,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderPill extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String value;
  final VoidCallback? onTap;

  const _HeaderPill({
    required this.icon,
    required this.color,
    required this.value,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final body = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 15),
          const SizedBox(width: 5),
          Text(
            value,
            style: TextStyle(
              color: c.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return body;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: body,
    );
  }
}