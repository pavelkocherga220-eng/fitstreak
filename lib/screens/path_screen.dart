import '../l10n/app_strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/course.dart';
import '../models/workout_lesson.dart';
import '../providers/course_provider.dart';
import '../providers/streak_provider.dart';
import '../services/subscription_service.dart';
import '../logic/streak_logic.dart' as logic;
import 'paywall_screen.dart';
import 'shop_screen.dart';
import 'workout_player_screen.dart';

/// Главная вкладка «Путь» в стиле Duolingo: карта уроков активного курса
/// + кнопка «Аварийная 2-минутка» для сохранения стрика.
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
          primaryColor: primaryColor,
          secondaryColor: secondaryColor,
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
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(AppStrings.of(context).t('Выберите курс', 'Choose a course'),
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            for (final course in catalog.courses)
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                tileColor: course.id == activeCourseId
                    ? primaryColor.withValues(alpha: 0.18)
                    : Colors.transparent,
                title: Row(
                  children: [
                    Expanded(
                      child: Text(
                        course.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (course.isPro)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.amber),
                        ),
                        child: const Text(
                          'PRO',
                          style: TextStyle(
                            color: Colors.amber,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                  ],
                ),
                subtitle: Text(
                  '${AppStrings.of(context).lessonsCount(course.lessons.length)} · ${course.description}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
                trailing: course.id == activeCourseId
                    ? Icon(Icons.check_circle, color: primaryColor)
                    : const Icon(Icons.chevron_right, color: Colors.white38),
                onTap: () {
                  final isPro = ref.read(subscriptionProvider).isPro;
                  Navigator.pop(sheetCtx);
                  if (course.isPro && !isPro) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PaywallScreen(primaryColor: primaryColor),
                      ),
                    );
                    return;
                  }
                  ref.read(streakProvider.notifier).setActiveCourse(course.id);
                },
              ),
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

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E1E1E),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.local_fire_department,
                color: Colors.orange, size: 22),
            const SizedBox(width: 4),
            Text('${state.streakCount}',
                style: const TextStyle(
                    fontWeight: FontWeight.bold, color: Colors.orange)),
            const SizedBox(width: 16),
            const Icon(Icons.diamond, color: Colors.cyanAccent, size: 18),
            const SizedBox(width: 4),
            Text('${state.crystals}',
                style: const TextStyle(
                    fontWeight: FontWeight.bold, color: Colors.cyanAccent)),
            const SizedBox(width: 16),
            const Icon(Icons.ac_unit, color: Colors.lightBlueAccent, size: 18),
            const SizedBox(width: 4),
            Text('${state.streakFreezes}',
                style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.lightBlueAccent)),
          ],
        ),
        centerTitle: true,
      ),
      body: catalogAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Text(
            AppStrings.of(context).t('Не удалось загрузить курсы: $err', 'Failed to load courses: $err'),
            style: const TextStyle(color: Colors.white70),
          ),
        ),
        data: (catalog) {
          final course = catalog.courseById(state.activeCourseId);
          if (course == null) {
            return Center(
              child: Text(AppStrings.of(context).t('Курсы не найдены', 'No courses found'),
                  style: TextStyle(color: Colors.white70)),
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
            padding: const EdgeInsets.all(20),
            children: [
              // Карточка активного курса
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      primaryColor.withValues(alpha: 0.25),
                      const Color(0xFF1E1E1E),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  border:
                      Border.all(color: primaryColor.withValues(alpha: 0.6)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            course.title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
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
                          icon: const Icon(Icons.swap_horiz, size: 18),
                          label: Text(AppStrings.of(context).t('Сменить', 'Change')),
                        ),
                      ],
                    ),
                    Text(
                      course.description,
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 8,
                        backgroundColor: Colors.grey[800],
                        valueColor: AlwaysStoppedAnimation<Color>(primaryColor),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      AppStrings.of(context).t('Пройдено: ${(ratio * 100).round()}%', 'Completed: ${(ratio * 100).round()}%'),
                      style:
                          const TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              if (ref.read(streakProvider.notifier).canRepairStreak) ...[
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ShopScreen(
                        primaryColor: primaryColor,
                        secondaryColor: secondaryColor,
                      ),
                    ),
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.deepOrange.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.deepOrangeAccent),
                    ),
                    child: Row(
                      children: [
                        const CircleAvatar(
                          backgroundColor: Colors.deepOrangeAccent,
                          child: Icon(Icons.restore, color: Colors.white),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppStrings.of(context).t('Стрик ${state.lostStreakCount} дн. сгорел!', '${state.lostStreakCount}-day streak lost!'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                              Text(AppStrings.of(context).t('Можно восстановить за ${logic.streakRepairCost} 💎 (48 ч)', 'Repair for ${logic.streakRepairCost} 💎 (48h)'),
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right,
                            color: Colors.deepOrangeAccent),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Аварийная 2-минутка
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _openLesson(
                  context,
                  catalog.emergencyLesson,
                  catalog,
                ),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E1E1E),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: Colors.amberAccent.withValues(alpha: 0.5)),
                  ),
                  child: Row(
                    children: [
                      const CircleAvatar(
                        backgroundColor: Colors.amber,
                        child: Icon(Icons.bolt, color: Colors.black),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              catalog.emergencyLesson.title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            Text(
                              catalog.emergencyLesson.subtitle,
                              style: const TextStyle(
                                color: Colors.white60,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.play_circle_fill,
                          color: Colors.amberAccent, size: 32),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Змейка узлов курса
              for (var i = 0; i < course.lessons.length; i++)
                _buildPathNode(
                  context: context,
                  index: i,
                  lesson: course.lessons[i],
                  isCompleted:
                      state.completedLessonIds.contains(course.lessons[i].id),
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

  Widget _buildPathNode({
    required BuildContext context,
    required int index,
    required WorkoutLesson lesson,
    required bool isCompleted,
    required bool isUnlocked,
    required bool isCurrent,
    required CourseCatalog catalog,
  }) {
    final alignments = [
      Alignment.center,
      Alignment.centerRight,
      Alignment.center,
      Alignment.centerLeft,
    ];
    final align = alignments[index % alignments.length];

    final nodeColor = isCompleted
        ? Colors.green
        : (isCurrent
            ? primaryColor
            : (isUnlocked ? secondaryColor : Colors.grey[800]!));

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Align(
        alignment: align,
        child: SizedBox(
          width: 280,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: isUnlocked
                ? () => _openLesson(context, lesson, catalog)
                : () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(AppStrings.of(context).t('Сначала пройдите предыдущий урок', 'Complete the previous lesson first')),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isCurrent
                    ? primaryColor.withValues(alpha: 0.16)
                    : const Color(0xFF1E1E1E),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isCurrent
                      ? primaryColor
                      : (isCompleted ? Colors.green : Colors.grey[850]!),
                  width: isCurrent ? 2 : 1,
                ),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: nodeColor,
                    child: Icon(
                      isCompleted
                          ? Icons.check
                          : (isUnlocked ? Icons.play_arrow : Icons.lock),
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          lesson.title,
                          style: TextStyle(
                            color: isUnlocked ? Colors.white : Colors.white38,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          AppStrings.of(context).t('~${lesson.estimatedMinutes} мин · +${lesson.xpReward} XP', '~${lesson.estimatedMinutes} min · +${lesson.xpReward} XP'),
                          style: TextStyle(
                            color: isUnlocked ? Colors.white60 : Colors.white24,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
