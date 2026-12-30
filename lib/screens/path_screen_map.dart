part of 'path_screen.dart';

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
  final Set<String> claimedCourseChestIds;
  final WorkoutLesson? nextLesson;
  final bool isPro;
  final VoidCallback onOpenProgram;
  final void Function(
    CourseChest chest,
    bool isUnlocked,
    bool isClaimed,
  )? onTapChest;
  final void Function(
    WorkoutLesson lesson,
    bool isUnlocked,
    bool requiresPro,
  ) onTapLesson;

  const _WindingWorkoutMapCard({
    required this.course,
    required this.completedLessonIds,
    this.claimedCourseChestIds = const {},
    required this.nextLesson,
    required this.isPro,
    required this.onOpenProgram,
    this.onTapChest,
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
                          final chest = chestAtLessonIndex(course, idx);
                          final chestUnlocked =
                              chest != null && chest.isUnlocked(completedLessonIds);
                          final chestClaimed =
                              chest != null && chest.isClaimed(claimedCourseChestIds);
                          final chestReady = chestUnlocked && !chestClaimed;

                          return Positioned(
                            left: center.dx - 26,
                            top: center.dy - boxHalf,
                            width: 52,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    InkWell(
                                      onTap: () {
                                        if (chest != null &&
                                            chestReady &&
                                            onTapChest != null) {
                                          onTapChest!(
                                            chest,
                                            chestUnlocked,
                                            chestClaimed,
                                          );
                                          return;
                                        }
                                        onTapLesson(
                                          lesson,
                                          isUnlocked,
                                          requiresPro,
                                        );
                                      },
                                      customBorder: const CircleBorder(),
                                      child: _WorkoutMapNode(
                                        size: nodeSize,
                                        isCompleted: isCompleted,
                                        isCurrent: isCurrent && !requiresPro,
                                        isUnlocked: isUnlocked && !requiresPro,
                                        dayNumber: idx + 1,
                                      ),
                                    ),
                                    if (chest != null)
                                      Positioned(
                                        right: -5,
                                        top: -5,
                                        child: CourseChestMiniBadge(
                                          chest: chest,
                                          isUnlocked: chestUnlocked,
                                          isClaimed: chestClaimed,
                                          onTap: () => onTapChest?.call(
                                            chest,
                                            chestUnlocked,
                                            chestClaimed,
                                          ),
                                        ),
                                      ),
                                  ],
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
