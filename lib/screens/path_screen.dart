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
import 'paywall_screen.dart';
import 'quests_screen.dart';
import 'shop_screen.dart';
import '../widgets/weekly_goal_card.dart';
import 'workout_player_screen.dart';

/// Главная вкладка «Путь»: вертикальная карта уроков активного курса,
/// выделенная карточка «Урок на сегодня» и быстрый доступ к 2-минутке.
class PathScreen extends ConsumerWidget {
  final Color primaryColor;
  final Color secondaryColor;

  const PathScreen({
    super.key,
    required this.primaryColor,
    required this.secondaryColor,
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
                                      fontWeight: FontWeight.w600,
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
                                      color: c.warning.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: c.warning),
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
                      const SizedBox(width: 12),
                      Icon(
                        course.id == activeCourseId
                            ? Icons.check_circle_rounded
                            : Icons.chevron_right_rounded,
                        color: course.id == activeCourseId
                            ? c.primary
                            : c.textMuted,
                        size: 22,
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(streakProvider);
    final catalogAsync = ref.watch(courseCatalogProvider);
    final s = AppStrings.of(context);
    final c = context.appColors;

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        title: const Text('FitStreak'),
        actions: [
          _StatChip(
            icon: Icons.local_fire_department_rounded,
            color: c.primary,
            value: '${state.streakCount}',
          ),
          const SizedBox(width: 8),
          _StatChip(
            icon: Icons.bolt_rounded,
            color: c.warning,
            value: '${state.crystals}',
          ),
          if (state.streakFreezes > 0) ...[
            const SizedBox(width: 8),
            _StatChip(
              icon: Icons.ac_unit_rounded,
              color: const Color(0xFF38BDF8),
              value: '${state.streakFreezes}',
            ),
          ],
          const SizedBox(width: 4),
          IconButton(
            tooltip: s.t('Квесты', 'Quests'),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const QuestsScreen()),
            ),
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(
                  Icons.track_changes_rounded,
                  color: c.textSecondary,
                  size: 22,
                ),
                if (state.dailyQuests.any(
                  (q) => q.isCompleted && !q.isRewardClaimed,
                ))
                  Positioned(
                    right: -2,
                    top: -2,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: c.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 6),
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

          final ratio = CourseProgressHelper.completionRatio(
            course,
            state.completedLessonIds,
          );
          final nextLesson = CourseProgressHelper.nextLessonForCourse(
            course,
            state.completedLessonIds,
          );

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              // Карточка активного курса
              AppCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            course.title,
                            style: TextStyle(
                              color: c.textPrimary,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => _showCoursePicker(
                            context,
                            ref,
                            catalog,
                            course.id,
                          ),
                          style: TextButton.styleFrom(
                            foregroundColor: c.primary,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                          label: Text(
                            s.t('Сменить', 'Change'),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      course.description,
                      style: TextStyle(color: c.textSecondary, fontSize: 13),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: ratio,
                              minHeight: 6,
                              backgroundColor: c.surfaceElevated,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                c.success,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          '${(ratio * 100).round()}%',
                          style: TextStyle(
                            color: c.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Карточка «Цель недели» с прогрессом и умным тренером
              const WeeklyGoalCard(),
              const SizedBox(height: 12),

              // Баннер восстановления стрика (если доступен)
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
                              s.t(
                                'Стрик ${state.lostStreakCount} дн. прерван',
                                '${state.lostStreakCount}-day streak lost',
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
                const SizedBox(height: 12),
              ],

              // Быстрая 2-минутная тренировка
              AppCard(
                padding: const EdgeInsets.all(14),
                onTap: () =>
                    _openLesson(context, catalog.emergencyLesson, catalog),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: c.warning.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.bolt_rounded,
                        color: c.warning,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            catalog.emergencyLesson.title,
                            style: TextStyle(
                              color: c.textPrimary,
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            catalog.emergencyLesson.subtitle,
                            style: TextStyle(
                              color: c.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.play_arrow_rounded, color: c.primary, size: 26),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Вертикальный путь уроков
              for (var i = 0; i < course.lessons.length; i++)
                _buildPathStep(
                  context: context,
                  index: i,
                  total: course.lessons.length,
                  lesson: course.lessons[i],
                  isCompleted: state.completedLessonIds.contains(
                    course.lessons[i].id,
                  ),
                  isUnlocked: CourseProgressHelper.isLessonUnlocked(
                    course,
                    i,
                    state.completedLessonIds,
                  ),
                  isCurrent: nextLesson?.id == course.lessons[i].id,
                  catalog: catalog,
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPathStep({
    required BuildContext context,
    required int index,
    required int total,
    required WorkoutLesson lesson,
    required bool isCompleted,
    required bool isUnlocked,
    required bool isCurrent,
    required CourseCatalog catalog,
  }) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final hasNext = index < total - 1;

    // Выделенная карточка «Урок на сегодня»
    if (isCurrent) {
      return Column(
        children: [
          AppCard(
            padding: const EdgeInsets.all(18),
            borderColor: c.primary.withValues(alpha: 0.7),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.t('УРОК НА СЕГОДНЯ', "TODAY'S LESSON"),
                            style: TextStyle(
                              color: c.primary,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            lesson.title,
                            style: TextStyle(
                              color: c.textPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            s.t(
                              '${lesson.estimatedMinutes} мин · +${lesson.xpReward} XP',
                              '${lesson.estimatedMinutes} min · +${lesson.xpReward} XP',
                            ),
                            style: TextStyle(
                              color: c.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: c.surfaceElevated,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: c.border),
                      ),
                      child: Icon(
                        Icons.fitness_center_rounded,
                        color: c.textSecondary,
                        size: 24,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => _openLesson(context, lesson, catalog),
                    child: Text(s.t('Начать урок', 'Start Lesson')),
                  ),
                ),
              ],
            ),
          ),
          if (hasNext) Container(width: 2, height: 22, color: c.border),
        ],
      );
    }

    // Компактный узел (пройденный или заблокированный)
    final circleColor = isCompleted
        ? c.success
        : (isUnlocked ? c.surfaceElevated : c.surface);
    final iconColor = isCompleted
        ? Colors.white
        : (isUnlocked ? c.textPrimary : c.textMuted);

    return Column(
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: isUnlocked
              ? () => _openLesson(context, lesson, catalog)
              : () {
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
                },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
            child: Column(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: circleColor,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isCompleted ? c.success : c.border,
                      width: 1.5,
                    ),
                  ),
                  child: Icon(
                    isCompleted
                        ? Icons.check_rounded
                        : (isUnlocked
                              ? Icons.play_arrow_rounded
                              : Icons.lock_outline_rounded),
                    color: iconColor,
                    size: 24,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  lesson.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isUnlocked ? c.textPrimary : c.textMuted,
                    fontSize: 13,
                    fontWeight: isCompleted ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
                Text(
                  s.t(
                    '${lesson.estimatedMinutes} мин · +${lesson.xpReward} XP',
                    '${lesson.estimatedMinutes} min · +${lesson.xpReward} XP',
                  ),
                  style: TextStyle(color: c.textMuted, fontSize: 11),
                ),
              ],
            ),
          ),
        ),
        if (hasNext)
          Container(
            width: 2,
            height: 22,
            color: isCompleted ? c.success.withValues(alpha: 0.6) : c.border,
          ),
      ],
    );
  }
}

class _StatChip extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String value;

  const _StatChip({
    required this.icon,
    required this.color,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(width: 4),
        Text(
          value,
          style: TextStyle(
            color: c.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
