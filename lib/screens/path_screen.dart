import 'dart:math' as math;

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
import '../services/paywall_helper.dart';
import '../services/subscription_service.dart';
import '../theme/app_theme.dart';
import '../widgets/mascot_companion.dart';
import '../widgets/tactile_button.dart';
import 'course_detail_screen.dart';
import 'lesson_preview_screen.dart';
import 'paywall_screen.dart';
import 'shop_screen.dart';
import 'workout_player_screen.dart';

/// Главная вкладка «Путь» (Редакционный стиль Nike / Ladder):
/// - Лаконичная шапка «Сегодня» без обрезки
/// - Открытая полоска ритма Пн–Вс прямо на тёмном фоне
/// - Полноразмерная редакционная карточка «Урок на сегодня» (поддерживает обложки assets/covers/)
/// - Компактная 2-минутка, извилистая карта курса и витрина всех программ тренировок
class PathScreen extends ConsumerStatefulWidget {
  final Color primaryColor;
  final Color secondaryColor;
  final VoidCallback? onOpenGoals;

  const PathScreen({
    super.key,
    required this.primaryColor,
    required this.secondaryColor,
    this.onOpenGoals,
  });

  @override
  ConsumerState<PathScreen> createState() => _PathScreenState();
}

class _PathScreenState extends ConsumerState<PathScreen> {
  static const Color _proGold = Color(0xFFF5B731);

  String _selectedCategory = 'all';
  String _loadedCoursesKey = '';
  final Map<String, String?> _courseCovers = {};

  void _ensureCoversPreloaded(List<Course> courses) {
    final key = courses.map((c) => c.id).join(',');
    if (key == _loadedCoursesKey) return;
    _loadedCoursesKey = key;
    _preloadCovers(courses);
  }

  Future<void> _preloadCovers(List<Course> courses) async {
    final entries = await Future.wait(
      courses.map((course) async {
        final path = await CoverAssetResolver.courseCover(course.id);
        return MapEntry(course.id, path);
      }),
    );
    if (!mounted) return;
    setState(() {
      for (final entry in entries) {
        _courseCovers[entry.key] = entry.value;
      }
    });
  }

  Future<void> _openLesson(
    BuildContext context,
    WorkoutLesson lesson,
    CourseCatalog catalog,
  ) async {
    HapticFeedback.mediumImpact();
    final completed = await Navigator.push<bool>(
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
    if (completed == true && context.mounted) {
      await maybeShowPostFirstWorkoutPaywall(context, ref);
    }
  }

  Future<void> _openLessonPreview(
    BuildContext context,
    WorkoutLesson lesson,
    String courseTitle,
    CourseCatalog catalog, {
    bool lockedByPro = false,
  }) async {
    HapticFeedback.selectionClick();
    final completed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => LessonPreviewScreen(
          lesson: lesson,
          courseTitle: courseTitle,
          catalog: catalog,
          primaryColor: AppColors.primary,
          secondaryColor: AppColors.success,
          lockedByPro: lockedByPro,
        ),
      ),
    );
    if (completed == true && context.mounted) {
      await maybeShowPostFirstWorkoutPaywall(context, ref);
    }
  }

  void _openPaywall(BuildContext context) {
    HapticFeedback.selectionClick();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const PaywallScreen(
          primaryColor: AppColors.primary,
          trigger: PaywallTrigger.homeBanner,
        ),
      ),
    );
  }

  void _openCourseDetail(
    BuildContext context,
    Course course,
    CourseCatalog catalog,
  ) {
    HapticFeedback.selectionClick();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CourseDetailScreen(
          course: course,
          catalog: catalog,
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
                    Navigator.pop(sheetCtx);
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
    bool isPro,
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
                    final requiresPro = CourseProgressHelper.requiresProForLesson(
                      course: course,
                      index: i,
                      isPro: isPro,
                    );
                    final isCurrent = nextLesson?.id == lesson.id;
                    final isLast = i == course.lessons.length - 1;
                    final nextIsCompleted =
                        !isLast &&
                        completedLessonIds.contains(course.lessons[i + 1].id);
                    final windingShift = math.sin(i * 0.95) * 9.0;

                    return IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: 56,
                            child: Column(
                              children: [
                                Transform.translate(
                                  offset: Offset(windingShift, 0),
                                  child: _WorkoutMapNode(
                                    size: 36,
                                    isCompleted: isCompleted,
                                    isCurrent: isCurrent,
                                    isUnlocked: isUnlocked,
                                    dayNumber: i + 1,
                                  ),
                                ),
                                if (!isLast)
                                  Expanded(
                                    child: Center(
                                      child: Container(
                                        width: 2.5,
                                        margin: const EdgeInsets.symmetric(
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(2),
                                          gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [
                                              isCompleted
                                                  ? c.success.withValues(alpha: 0.65)
                                                  : (isCurrent
                                                      ? c.primary.withValues(alpha: 0.45)
                                                      : c.border),
                                              nextIsCompleted
                                                  ? c.success.withValues(alpha: 0.65)
                                                  : c.border,
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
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
                                  if (requiresPro) {
                                    Navigator.pop(sheetCtx);
                                    _openLessonPreview(
                                      context,
                                      lesson,
                                      course.title,
                                      catalog,
                                      lockedByPro: true,
                                    );
                                    return;
                                  }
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
                                              color: (isUnlocked || requiresPro)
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
                                    if (requiresPro)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _proGold.withValues(alpha: 0.16),
                                          borderRadius:
                                              BorderRadius.circular(7),
                                          border: Border.all(
                                            color: _proGold.withValues(alpha: 0.5),
                                          ),
                                        ),
                                        child: const Text(
                                          'PRO',
                                          style: TextStyle(
                                            color: _proGold,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      )
                                    else if (isCurrent)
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
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final state = ref.watch(streakProvider);
    final isPro = ref.watch(subscriptionProvider).isPro;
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
            onTap: widget.onOpenGoals,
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
          _ensureCoversPreloaded(catalog.courses);

          final course = catalog.courseById(state.activeCourseId);
          if (course == null) {
            return Center(
              child: Text(
                s.t('Курсы не найдены', 'No courses found'),
                style: TextStyle(color: c.textSecondary),
              ),
            );
          }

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
          final nextProLocked = CourseProgressHelper.requiresProForLesson(
            course: course,
            index: currentDayIndex - 1,
            isPro: isPro,
          );

          final filteredCourses = _selectedCategory == 'all'
              ? catalog.courses
              : catalog.courses
                  .where(
                    (item) =>
                        CourseProgressHelper.courseCategory(item) ==
                        _selectedCategory,
                  )
                  .toList();

          final categories = <(String id, String label)>[
            ('all', s.t('Все', 'All')),
            ('starter', s.t('Старт и утро', 'Starter & Morning')),
            ('back', s.t('Спина', 'Back')),
            ('legs', s.t('Ноги', 'Legs')),
            ('upper_core', s.t('Верх и пресс', 'Upper & Core')),
            ('cardio_strength', s.t('Кардио и сила', 'Cardio & Strength')),
          ];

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

              // 2. Карточка «Урок на сегодня» (адаптивна под Dark и Light темы)
              if (displayLesson != null)
                _EditorialHeroCard(
                  course: course,
                  lesson: displayLesson,
                  dayNumber: currentDayIndex,
                  totalDays: totalCount,
                  isCourseCompleted: nextLesson == null,
                  nextProLocked: nextProLocked,
                  onPickCourse: () =>
                      _showCoursePicker(context, ref, catalog, course.id),
                  onPreview: () => _openLessonPreview(
                    context,
                    displayLesson,
                    course.title,
                    catalog,
                    lockedByPro: nextProLocked,
                  ),
                  onStart: nextProLocked
                      ? () => _openPaywall(context)
                      : () => _openLesson(context, displayLesson, catalog),
                ),

              const SizedBox(height: 12),

              // 3. Компактный баннер «Быстрая 2-минутка»
              _QuickRescueBar(
                onTap: () => _openLesson(
                  context,
                  catalog.emergencyLesson,
                  catalog,
                ),
              ),

              // 4. Компактная извилистая карта тренировок курса
              if (course.lessons.isNotEmpty) ...[
                const SizedBox(height: 14),
                _WindingWorkoutMapCard(
                  course: course,
                  completedLessonIds: state.completedLessonIds,
                  nextLesson: nextLesson,
                  isPro: isPro,
                  onOpenProgram: () => _showCourseProgramSheet(
                    context,
                    course,
                    catalog,
                    state.completedLessonIds,
                    nextLesson,
                    isPro,
                  ),
                  onTapLesson: (lesson, isUnlocked, requiresPro) {
                    if (requiresPro) {
                      _openLessonPreview(
                        context,
                        lesson,
                        course.title,
                        catalog,
                        lockedByPro: true,
                      );
                      return;
                    }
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
                    _openLessonPreview(
                      context,
                      lesson,
                      course.title,
                      catalog,
                    );
                  },
                ),
              ],

              // 5. Витрина всех программ тренировок
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s.t('Программы тренировок', 'Training Programs'),
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: c.surfaceElevated,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: c.border),
                    ),
                    child: Text(
                      '${catalog.courses.length}',
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Горизонтальные фильтры категорий
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: categories.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) {
                    final cat = categories[idx];
                    final selected = _selectedCategory == cat.$1;
                    return InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _selectedCategory = cat.$1);
                      },
                      borderRadius: BorderRadius.circular(18),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? c.primary
                              : c.surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: selected ? c.primary : c.border,
                          ),
                        ),
                        child: Center(
                          child: Text(
                            cat.$2,
                            style: TextStyle(
                              color: selected ? Colors.white : c.textSecondary,
                              fontSize: 12.5,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),

              for (final item in filteredCourses) ...[
                _CourseShowcaseCard(
                  course: item,
                  coverPath: _courseCovers[item.id],
                  isActive: item.id == state.activeCourseId,
                  isProUser: isPro,
                  doneCount: item.lessons
                      .where((l) => state.completedLessonIds.contains(l.id))
                      .length,
                  onTap: () => _openCourseDetail(context, item, catalog),
                ),
                const SizedBox(height: 12),
              ],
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
  final bool nextProLocked;
  final VoidCallback onPickCourse;
  final VoidCallback onPreview;
  final VoidCallback onStart;

  const _EditorialHeroCard({
    required this.course,
    required this.lesson,
    required this.dayNumber,
    required this.totalDays,
    required this.isCourseCompleted,
    required this.nextProLocked,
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
    final isDark = context.isDarkTheme;
    final accent = widget.isCourseCompleted ? c.success : c.primary;
    final hasCover = _coverPath != null;
    final onPhoto = hasCover || isDark;

    final cardColor = hasCover
        ? const Color(0xFF12151C)
        : (isDark ? const Color(0xFF181B22) : c.surface);

    final borderColor = hasCover
        ? Colors.white.withValues(alpha: 0.10)
        : (isDark
              ? Colors.white.withValues(alpha: 0.10)
              : accent.withValues(alpha: 0.18));

    final shadows = hasCover || isDark
        ? [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.34),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ]
        : [
            BoxShadow(
              color: accent.withValues(alpha: 0.10),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
            const BoxShadow(
              color: Color(0x0D0F172A),
              blurRadius: 10,
              offset: Offset(0, 2),
            ),
          ];

    return Container(
      constraints: hasCover ? const BoxConstraints(minHeight: 260) : null,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: cardColor,
        border: Border.all(color: borderColor, width: 1),
        boxShadow: shadows,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // 1. Фон: фото-обложка либо адаптивный студийный фон (Dark glass / Light airy)
          Positioned.fill(
            child: hasCover
                ? Image.asset(_coverPath!, fit: BoxFit.cover)
                : _EditorialStudioBackdrop(
                    accent: accent,
                    dayNumber: widget.dayNumber,
                    isDark: isDark,
                  ),
          ),

          // 2. Затемнение только для фото-обложки, чтобы текст всегда читался контрастно
          if (hasCover)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.0, 0.36, 0.72, 1.0],
                    colors: [
                      Colors.black.withValues(alpha: 0.30),
                      Colors.black.withValues(alpha: 0.25),
                      const Color(0xFF0E1015).withValues(alpha: 0.88),
                      const Color(0xFF0B0D11),
                    ],
                  ),
                ),
              ),
            ),

          // 3. Контент карточки
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Верхний ряд: пилл «УРОК НА СЕГОДНЯ» + переключатель курса + мини-значок медведя
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: onPhoto ? 0.18 : 0.11),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: accent.withValues(alpha: onPhoto ? 0.50 : 0.35),
                        ),
                      ),
                      child: Text(
                        widget.isCourseCompleted
                            ? s.t('КУРС ПРОЙДЕН', 'COURSE COMPLETE')
                            : s.t('УРОК НА СЕГОДНЯ', "TODAY'S LESSON"),
                        style: TextStyle(
                          color: onPhoto
                              ? Color.lerp(accent, Colors.white, 0.28)
                              : accent,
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
                              color: onPhoto
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : c.surfaceElevated,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: onPhoto
                                    ? Colors.white.withValues(alpha: 0.12)
                                    : c.border,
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
                                    style: TextStyle(
                                      color: onPhoto
                                          ? Colors.white
                                          : c.textPrimary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  color: onPhoto
                                      ? Colors.white70
                                      : c.textSecondary,
                                  size: 16,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: onPhoto
                            ? Colors.white.withValues(alpha: 0.10)
                            : c.surfaceElevated,
                        border: Border.all(
                          color: accent.withValues(alpha: 0.55),
                          width: 1.4,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: accent.withValues(
                              alpha: isDark ? 0.22 : 0.12,
                            ),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: MascotCompanion(
                          pose: 'bear_icon',
                          size: 32,
                          animate: false,
                          fit: BoxFit.cover,
                          fallback: Icon(
                            Icons.pets_rounded,
                            size: 16,
                            color: accent,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                SizedBox(height: hasCover ? 48 : 16),

                // Информация об уроке и старт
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
                    const SizedBox(height: 5),
                    Text(
                      widget.isCourseCompleted
                          ? s.t('Курс полностью пройден!', 'Course Completed!')
                          : widget.lesson.title,
                      style: TextStyle(
                        color: onPhoto ? Colors.white : c.textPrimary,
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Чипы метаданных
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
                          onPhoto: onPhoto,
                        ),
                        _GlassMetaPill(
                          icon: Icons.format_list_bulleted_rounded,
                          label: s.exercisesCount(widget.lesson.steps.length),
                          onTap: widget.onPreview,
                          onPhoto: onPhoto,
                        ),
                        _GlassMetaPill(
                          label: '+${widget.lesson.xpReward} XP',
                          accent: accent,
                          onPhoto: onPhoto,
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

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
                                : (widget.nextProLocked
                                    ? Icons.workspace_premium_rounded
                                    : Icons.play_arrow_rounded),
                            label: widget.isCourseCompleted
                                ? s.t('Выбрать новый курс', 'Choose Course')
                                : (widget.nextProLocked
                                    ? s.t('Открыть с Pro', 'Continue with Pro')
                                    : s.t('Начать урок', 'Start Lesson')),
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
                                  color: onPhoto
                                      ? Colors.white.withValues(alpha: 0.08)
                                      : c.surfaceElevated,
                                  border: Border.all(
                                    color: onPhoto
                                        ? Colors.white.withValues(alpha: 0.16)
                                        : c.border,
                                  ),
                                ),
                                child: Icon(
                                  Icons.format_list_bulleted_rounded,
                                  color: onPhoto ? Colors.white : c.textPrimary,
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

/// Студийный адаптивный фон карточки «Урок на сегодня» (Dark glass + Light airy).
class _EditorialStudioBackdrop extends StatelessWidget {
  final Color accent;
  final int dayNumber;
  final bool isDark;

  const _EditorialStudioBackdrop({
    required this.accent,
    required this.dayNumber,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final baseColor = isDark ? const Color(0xFF181B22) : Colors.white;
    return Stack(
      fit: StackFit.expand,
      children: [
        Container(
          decoration: BoxDecoration(
            color: baseColor,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              stops: const [0.0, 0.55, 1.0],
              colors: [
                accent.withValues(alpha: isDark ? 0.15 : 0.09),
                baseColor.withValues(alpha: isDark ? 0.96 : 0.98),
                baseColor,
              ],
            ),
          ),
        ),
        Positioned(
          right: 16,
          bottom: 8,
          child: Text(
            dayNumber.toString().padLeft(2, '0'),
            style: TextStyle(
              color: (isDark ? Colors.white : accent).withValues(alpha: 0.03),
              fontSize: 96,
              fontWeight: FontWeight.w900,
              height: 0.9,
              letterSpacing: -5,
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
  final bool onPhoto;

  const _GlassMetaPill({
    this.icon,
    required this.label,
    this.accent,
    this.onTap,
    required this.onPhoto,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final bgColor = accent != null
        ? accent!.withValues(alpha: onPhoto ? 0.18 : 0.11)
        : (onPhoto ? Colors.white.withValues(alpha: 0.08) : c.surfaceElevated);
    final borderColor = accent != null
        ? accent!.withValues(alpha: onPhoto ? 0.42 : 0.34)
        : (onPhoto ? Colors.white.withValues(alpha: 0.12) : c.border);
    final iconColor = accent ?? (onPhoto ? Colors.white70 : c.textSecondary);
    final textColor = accent != null
        ? (onPhoto ? Color.lerp(accent, Colors.white, 0.25) : accent)
        : (onPhoto ? Colors.white : c.textPrimary);

    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: iconColor),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              color: textColor,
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

/// Узел карты тренировок: выполненный (изумрудный градиент + свечение + галочка),
/// активный (коралловый градиент + мягкое внешнее кольцо-ореол) или предстоящий.
class _WorkoutMapNode extends StatelessWidget {
  final double size;
  final bool isCompleted;
  final bool isCurrent;
  final bool isUnlocked;
  final int dayNumber;

  const _WorkoutMapNode({
    required this.size,
    required this.isCompleted,
    required this.isCurrent,
    required this.isUnlocked,
    required this.dayNumber,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;

    if (isCompleted) {
      final emeraldLight =
          Color.lerp(c.success, Colors.white, 0.22) ?? c.success;
      final emeraldDark =
          Color.lerp(c.success, Colors.black, 0.14) ?? c.success;
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [emeraldLight, emeraldDark],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: isDark ? 0.26 : 0.45),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: c.success.withValues(alpha: isDark ? 0.34 : 0.24),
              blurRadius: 12,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Icon(
          Icons.check_rounded,
          color: Colors.white,
          size: size * 0.50,
        ),
      );
    }

    if (isCurrent) {
      final coralLight =
          Color.lerp(c.primary, Colors.white, 0.20) ?? c.primary;
      final coralDark =
          Color.lerp(c.primary, Colors.black, 0.08) ?? c.primary;
      final haloSize = size + 10;
      return SizedBox(
        width: haloSize,
        height: haloSize,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: haloSize,
              height: haloSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.primary.withValues(alpha: isDark ? 0.18 : 0.14),
                border: Border.all(
                  color: c.primary.withValues(alpha: isDark ? 0.48 : 0.40),
                  width: 1.4,
                ),
              ),
            ),
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [coralLight, coralDark],
                ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.30),
                  width: 1.4,
                ),
                boxShadow: [
                  BoxShadow(
                    color: c.primary.withValues(alpha: isDark ? 0.38 : 0.28),
                    blurRadius: 14,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Icon(
                Icons.play_arrow_rounded,
                color: Colors.white,
                size: size * 0.54,
              ),
            ),
          ],
        ),
      );
    }

    // Предстоящий или открытый невыполненный узел
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isDark ? c.surfaceElevated : c.surface,
        border: Border.all(
          color: isUnlocked ? c.primary.withValues(alpha: 0.45) : c.border,
          width: 1.4,
        ),
        boxShadow: isDark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x0A0F172A),
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ],
      ),
      child: Center(
        child: isUnlocked
            ? Text(
                '$dayNumber',
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: size * 0.36,
                  fontWeight: FontWeight.w700,
                ),
              )
            : Icon(
                Icons.lock_outline_rounded,
                color: c.textMuted,
                size: size * 0.42,
              ),
      ),
    );
  }
}

/// Компактная извилистая карта тренировок на главном экране «Сегодня».
class _WindingWorkoutMapCard extends StatelessWidget {
  final Course course;
  final Set<String> completedLessonIds;
  final WorkoutLesson? nextLesson;
  final bool isPro;
  final VoidCallback onOpenProgram;
  final void Function(
    WorkoutLesson lesson,
    bool isUnlocked,
    bool requiresPro,
  ) onTapLesson;

  const _WindingWorkoutMapCard({
    required this.course,
    required this.completedLessonIds,
    required this.nextLesson,
    required this.isPro,
    required this.onOpenProgram,
    required this.onTapLesson,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final total = course.lessons.length;
    final doneCount =
        course.lessons.where((l) => completedLessonIds.contains(l.id)).length;
    final currentIdx = nextLesson != null
        ? course.lessons.indexWhere((l) => l.id == nextLesson!.id).clamp(0, total - 1)
        : (total - 1).clamp(0, total);

    const maxVisible = 5;
    final visibleCount = total.clamp(1, maxVisible);
    final startIdx = (currentIdx - 2).clamp(0, (total - visibleCount).clamp(0, total));
    final endIdx = (startIdx + visibleCount).clamp(0, total);
    final visibleIndices = [for (var i = startIdx; i < endIdx; i++) i];

    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: onOpenProgram,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Icon(Icons.alt_route_rounded, size: 17, color: c.primary),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      s.t('Карта тренировок', 'Workout Map'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: c.surfaceElevated,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: c.border),
                    ),
                    child: Text(
                      '$doneCount / $total',
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: c.textMuted,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              const stageHeight = 88.0;
              const centerY = 36.0;
              const nodeSize = 38.0;
              const wavePattern = [-9.0, 9.0, -7.0, 9.0, -9.0];

              final count = visibleIndices.length;
              final stepW = constraints.maxWidth / count;
              final centers = <Offset>[
                for (var k = 0; k < count; k++)
                  Offset(
                    (k + 0.5) * stepW,
                    centerY + wavePattern[k % wavePattern.length],
                  ),
              ];

              final completedFlags = [
                for (final idx in visibleIndices)
                  completedLessonIds.contains(course.lessons[idx].id),
              ];

              return SizedBox(
                height: stageHeight,
                width: constraints.maxWidth,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _WindingPathPainter(
                          centers: centers,
                          completedFlags: completedFlags,
                          completedColor: c.success,
                          upcomingColor: c.border,
                        ),
                      ),
                    ),
                    for (var k = 0; k < count; k++) ...[
                      Builder(
                        builder: (_) {
                          final idx = visibleIndices[k];
                          final lesson = course.lessons[idx];
                          final isCompleted = completedFlags[k];
                          final isCurrent = nextLesson?.id == lesson.id;
                          final isUnlocked =
                              CourseProgressHelper.isLessonUnlocked(
                            course,
                            idx,
                            completedLessonIds,
                          );
                          final requiresPro =
                              CourseProgressHelper.requiresProForLesson(
                            course: course,
                            index: idx,
                            isPro: isPro,
                          );
                          final center = centers[k];
                          final boxHalf = (isCurrent && !requiresPro) ? 24.0 : 19.0;

                          return Positioned(
                            left: center.dx - 26,
                            top: center.dy - boxHalf,
                            width: 52,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                InkWell(
                                  onTap: () => onTapLesson(
                                    lesson,
                                    isUnlocked,
                                    requiresPro,
                                  ),
                                  customBorder: const CircleBorder(),
                                  child: _WorkoutMapNode(
                                    size: nodeSize,
                                    isCompleted: isCompleted,
                                    isCurrent: isCurrent && !requiresPro,
                                    isUnlocked: isUnlocked && !requiresPro,
                                    dayNumber: idx + 1,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  s.t('Д${idx + 1}', 'D${idx + 1}'),
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: isCurrent
                                        ? c.primary
                                        : (isCompleted
                                            ? c.success
                                            : c.textMuted),
                                    fontSize: 10.5,
                                    fontWeight: isCurrent
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _WindingPathPainter extends CustomPainter {
  final List<Offset> centers;
  final List<bool> completedFlags;
  final Color completedColor;
  final Color upcomingColor;

  _WindingPathPainter({
    required this.centers,
    required this.completedFlags,
    required this.completedColor,
    required this.upcomingColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (centers.length < 2) return;
    for (var i = 0; i < centers.length - 1; i++) {
      final p0 = centers[i];
      final p1 = centers[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      final path = Path()
        ..moveTo(p0.dx, p0.dy)
        ..cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);

      final isDoneSeg = completedFlags[i];
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isDoneSeg ? 3.0 : 2.2
        ..strokeCap = StrokeCap.round
        ..color = isDoneSeg
            ? completedColor.withValues(alpha: 0.65)
            : upcomingColor;

      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WindingPathPainter oldDelegate) {
    return oldDelegate.centers != centers ||
        oldDelegate.completedFlags != completedFlags ||
        oldDelegate.completedColor != completedColor ||
        oldDelegate.upcomingColor != upcomingColor;
  }
}

class _QuickRescueBar extends StatelessWidget {
  final VoidCallback onTap;

  const _QuickRescueBar({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: c.warning.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: c.warning.withValues(alpha: 0.35)),
            ),
            child: Icon(Icons.bolt_rounded, color: c.warning, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.t(
                    'Быстрая 2-минутка · Спасти стрик',
                    '2-Min Rescue · Save your streak',
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  s.t(
                    'Короткая разминка для сохранения серии',
                    'Quick warm-up to protect your streak',
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            Icons.play_circle_fill_rounded,
            color: c.warning,
            size: 24,
          ),
        ],
      ),
    );
  }
}

class _CourseShowcaseCard extends StatelessWidget {
  static const Color _proGold = Color(0xFFF5B731);

  final Course course;
  final String? coverPath;
  final bool isActive;
  final bool isProUser;
  final int doneCount;
  final VoidCallback onTap;

  const _CourseShowcaseCard({
    required this.course,
    required this.coverPath,
    required this.isActive,
    required this.isProUser,
    required this.doneCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final hasCover = coverPath != null;
    final onPhoto = hasCover || isDark;
    final total = course.lessons.length;
    final ratio = total > 0 ? (doneCount / total).clamp(0.0, 1.0) : 0.0;

    final String badgeLabel;
    final Color badgeBg;
    final Color badgeBorder;
    final Color badgeText;

    if (isActive) {
      badgeLabel = s.t('Активный', 'Active');
      badgeBg = c.success.withValues(alpha: onPhoto ? 0.22 : 0.14);
      badgeBorder = c.success.withValues(alpha: 0.55);
      badgeText = onPhoto ? Color.lerp(c.success, Colors.white, 0.25)! : c.success;
    } else if (!course.isPro) {
      badgeLabel = s.t('Бесплатно', 'Free');
      badgeBg = onPhoto
          ? Colors.white.withValues(alpha: 0.12)
          : c.surfaceElevated;
      badgeBorder = onPhoto ? Colors.white.withValues(alpha: 0.22) : c.border;
      badgeText = onPhoto ? Colors.white : c.textSecondary;
    } else if (!isProUser) {
      badgeLabel = s.t('День 1 бесплатно · PRO', 'Day 1 Free · PRO');
      badgeBg = _proGold.withValues(alpha: 0.18);
      badgeBorder = _proGold.withValues(alpha: 0.50);
      badgeText = _proGold;
    } else {
      badgeLabel = 'PRO';
      badgeBg = _proGold.withValues(alpha: 0.18);
      badgeBorder = _proGold.withValues(alpha: 0.50);
      badgeText = _proGold;
    }

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: hasCover
            ? const Color(0xFF12151C)
            : (isDark ? c.surface : c.surface),
        border: Border.all(
          color: isActive
              ? c.success.withValues(alpha: 0.65)
              : (onPhoto ? Colors.white.withValues(alpha: 0.10) : c.border),
          width: isActive ? 1.4 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.26)
                : const Color(0xFF0F172A).withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          if (hasCover) ...[
            Positioned.fill(
              child: Image.asset(coverPath!, fit: BoxFit.cover),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    stops: const [0.0, 0.62, 1.0],
                    colors: [
                      const Color(0xFF0C0E14).withValues(alpha: 0.94),
                      const Color(0xFF0D1017).withValues(alpha: 0.80),
                      const Color(0xFF0B0D12).withValues(alpha: 0.58),
                    ],
                  ),
                ),
              ),
            ),
          ],
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            course.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: onPhoto ? Colors.white : c.textPrimary,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: badgeBorder),
                          ),
                          child: Text(
                            badgeLabel,
                            style: TextStyle(
                              color: badgeText,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      course.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: onPhoto
                            ? Colors.white.withValues(alpha: 0.78)
                            : c.textSecondary,
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: onPhoto
                                ? Colors.white.withValues(alpha: 0.10)
                                : c.surfaceElevated,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: onPhoto
                                  ? Colors.white.withValues(alpha: 0.14)
                                  : c.border,
                            ),
                          ),
                          child: Text(
                            '${s.lessonsCount(total)} · ${CourseProgressHelper.localizedLevel(course.level, s)}',
                            style: TextStyle(
                              color: onPhoto ? Colors.white : c.textPrimary,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const Spacer(),
                        if (doneCount > 0) ...[
                          Text(
                            '$doneCount/$total',
                            style: TextStyle(
                              color: c.success,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Icon(
                          Icons.chevron_right_rounded,
                          color: onPhoto ? Colors.white70 : c.textMuted,
                          size: 20,
                        ),
                      ],
                    ),
                    if (doneCount > 0) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 4,
                          backgroundColor: onPhoto
                              ? Colors.white.withValues(alpha: 0.14)
                              : c.surfaceElevated,
                          valueColor: AlwaysStoppedAnimation<Color>(c.success),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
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