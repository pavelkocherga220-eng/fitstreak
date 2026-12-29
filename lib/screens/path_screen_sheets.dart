part of 'path_screen.dart';

extension _PathScreenSheets on _PathScreenState {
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
                                if (course.isPro &&
                                    ref
                                        .read(storeConfigProvider)
                                        .billingEnabled) ...[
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
        builder: (_, scrollCtrl) => ScaffoldMessenger(
          child: Builder(
            builder: (sheetInnerCtx) => Scaffold(
              backgroundColor: Colors.transparent,
              body: SafeArea(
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
                                    ScaffoldMessenger.of(
                                      sheetInnerCtx,
                                    ).showSnackBar(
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
                                      Builder(
                                        builder: (badgeCtx) {
                                          final proGold =
                                              _PathScreenState._proGoldFor(
                                                badgeCtx,
                                              );
                                          return Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: proGold.withValues(
                                                alpha: 0.16,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(7),
                                              border: Border.all(
                                                color: proGold.withValues(
                                                  alpha: 0.5,
                                                ),
                                              ),
                                            ),
                                            child: Text(
                                              'PRO',
                                              style: TextStyle(
                                                color: proGold,
                                                fontSize: 10,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          );
                                        },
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
          ),
        ),
      ),
    );
  }
}
