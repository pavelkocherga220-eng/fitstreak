import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/store_config.dart';
import '../l10n/app_strings.dart';
import '../models/course.dart';
import '../models/course_chest.dart';
import '../models/workout_lesson.dart';
import '../providers/course_provider.dart';
import '../providers/streak_provider.dart';
import '../services/analytics_service.dart';
import '../services/cover_asset_resolver.dart';
import '../services/paywall_helper.dart';
import '../services/review_service.dart';
import '../services/subscription_service.dart';
import '../theme/app_theme.dart';
import '../widgets/course_chest_node.dart';
import '../widgets/tactile_button.dart';
import 'lesson_preview_screen.dart';

/// Экран детальной программы курса:
/// - Студийная обложка или градиентная шапка с описанием, уровнем, прогрессом и выбором курса
/// - Полная извилистая лента всех дней курса с честным бесплатным Днём 1
/// - Открытый просмотр упражнений любого дня Pro-курса до оформления подписки
class CourseDetailScreen extends ConsumerStatefulWidget {
  final Course course;
  final CourseCatalog catalog;

  const CourseDetailScreen({
    super.key,
    required this.course,
    required this.catalog,
  });

  @override
  ConsumerState<CourseDetailScreen> createState() => _CourseDetailScreenState();
}

class _CourseDetailScreenState extends ConsumerState<CourseDetailScreen> {
  static const Color _proGoldDark = Color(0xFFF5B731);
  static const Color _proGoldLight = Color(0xFFB45309);

  Color _proGold(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? _proGoldDark
          : _proGoldLight;

  String? _coverPath;

  @override
  void initState() {
    super.initState();
    _loadCover();
  }

  @override
  void didUpdateWidget(covariant CourseDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.course.id != widget.course.id) {
      _loadCover();
    }
  }

  Future<void> _loadCover() async {
    final path = await CoverAssetResolver.courseCover(widget.course.id);
    if (mounted) setState(() => _coverPath = path);
  }

  Future<void> _openLessonPreview(
    WorkoutLesson lesson, {
    required bool lockedByPro,
  }) async {
    HapticFeedback.selectionClick();
    final completed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => LessonPreviewScreen(
          lesson: lesson,
          courseTitle: widget.course.title,
          catalog: widget.catalog,
          primaryColor: AppColors.primary,
          secondaryColor: AppColors.success,
          lockedByPro: lockedByPro,
        ),
      ),
    );
    if (completed == true && mounted) {
      await maybeShowPostFirstWorkoutPaywall(context, ref);
      if (mounted) {
        await ReviewService.maybeShowPendingSoftReview(
          context,
          storeConfig: ref.read(storeConfigProvider),
        );
      }
    }
  }

  void _setActiveCourse(AppStrings s) {
    HapticFeedback.mediumImpact();
    ref.read(streakProvider.notifier).setActiveCourse(widget.course.id);
    unawaited(
      AnalyticsService.logCourseSelected(
        courseId: widget.course.id,
        isProCourse: widget.course.isPro,
      ),
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          s.t(
            'Курс «${widget.course.title}» выбран основным',
            '“${widget.course.title}” is now your active course',
          ),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final state = ref.watch(streakProvider);
    final isPro = ref.watch(hasProAccessProvider);
    final showProBadges = ref.watch(storeConfigProvider).billingEnabled;

    final course = widget.course;
    final totalCount = course.lessons.length;
    final doneCount = course.lessons
        .where((l) => state.completedLessonIds.contains(l.id))
        .length;
    final ratio = CourseProgressHelper.completionRatio(
      course,
      state.completedLessonIds,
    );
    final nextLesson = CourseProgressHelper.nextLessonForCourse(
      course,
      state.completedLessonIds,
    );
    final isActive = state.activeCourseId == course.id;

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        title: Text(
          course.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: c.border),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 32),
        children: [
          _CourseDetailHeaderCard(
            course: course,
            coverPath: _coverPath,
            doneCount: doneCount,
            totalCount: totalCount,
            ratio: ratio,
            isActive: isActive,
            isProUser: isPro,
            showProBadges: showProBadges,
            onSetActive: () => _setActiveCourse(s),
          ),
          const SizedBox(height: 22),

          // Заголовок ленты дней
          Row(
            children: [
              Expanded(
                child: Text(
                  s.t('ПРОГРАММА КУРСА', 'COURSE SCHEDULE'),
                  style: TextStyle(
                    color: c.textMuted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
              Text(
                '$doneCount / $totalCount',
                style: TextStyle(
                  color: c.success,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          for (var i = 0; i < course.lessons.length; i++) ...[
            _buildLessonTimelineRow(
              context: context,
              s: s,
              c: c,
              course: course,
              index: i,
              completedLessonIds: state.completedLessonIds,
              nextLesson: nextLesson,
              isProUser: isPro,
            ),
            if (chestAtLessonIndex(course, i) case final chest?)
              CourseChestTimelineRow(
                chest: chest,
                isUnlocked: chest.isUnlocked(state.completedLessonIds),
                isClaimed: chest.isClaimed(state.claimedCourseChestIds),
                isLastInTimeline: i == course.lessons.length - 1,
                nextIsCompleted: i < course.lessons.length - 1 &&
                    state.completedLessonIds.contains(course.lessons[i + 1].id),
                windingShift: math.sin((i + 0.5) * 0.95) * 6.0,
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildLessonTimelineRow({
    required BuildContext context,
    required AppStrings s,
    required AppThemeColors c,
    required Course course,
    required int index,
    required Set<String> completedLessonIds,
    required WorkoutLesson? nextLesson,
    required bool isProUser,
  }) {
    final lesson = course.lessons[index];
    final isCompleted = completedLessonIds.contains(lesson.id);
    final isUnlocked = CourseProgressHelper.isLessonUnlocked(
      course,
      index,
      completedLessonIds,
    );
    final requiresPro = CourseProgressHelper.requiresProForLesson(
      course: course,
      index: index,
      isPro: isProUser,
    );
    final isDay1FreeOnPro = course.isPro && !isProUser && index == 0;
    final isCurrent = nextLesson?.id == lesson.id;
    final proGold = _proGold(context);
    final isLast = index == course.lessons.length - 1;
    final hasChestAfter = chestAtLessonIndex(course, index) != null;
    final nextIsCompleted =
        !isLast && completedLessonIds.contains(course.lessons[index + 1].id);
    final windingShift = math.sin(index * 0.95) * 8.0;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 54,
            child: Column(
              children: [
                Transform.translate(
                  offset: Offset(windingShift, 0),
                  child: _CourseDayNode(
                    size: 36,
                    dayNumber: index + 1,
                    isCompleted: isCompleted,
                    isCurrent: isCurrent && !requiresPro,
                    isUnlocked: isUnlocked,
                    requiresPro: requiresPro,
                    proGold: proGold,
                  ),
                ),
                if (!isLast || hasChestAfter)
                  Expanded(
                    child: Center(
                      child: Container(
                        width: 2.5,
                        margin: const EdgeInsets.symmetric(vertical: 4),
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
                borderColor: isCurrent && !requiresPro
                    ? c.primary.withValues(alpha: 0.7)
                    : (requiresPro
                        ? proGold.withValues(alpha: 0.28)
                        : c.border),
                backgroundColor: isCurrent && !requiresPro
                    ? c.primary.withValues(alpha: 0.08)
                    : c.surface,
                onTap: () {
                  if (requiresPro) {
                    _openLessonPreview(lesson, lockedByPro: true);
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
                  _openLessonPreview(lesson, lockedByPro: false);
                },
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            lesson.title,
                            style: TextStyle(
                              color: (isUnlocked || requiresPro)
                                  ? c.textPrimary
                                  : c.textMuted,
                              fontSize: 14.5,
                              fontWeight: isCurrent
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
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
                    const SizedBox(width: 8),
                    if (isDay1FreeOnPro)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: c.success.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: c.success.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          s.t('День 1 бесплатно', 'Day 1 Free'),
                          style: TextStyle(
                            color: c.success,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      )
                    else if (requiresPro)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            s.t('Обзор', 'Preview'),
                            style: TextStyle(
                              color: c.textSecondary,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: proGold.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(
                                color: proGold.withValues(alpha: 0.5),
                              ),
                            ),
                            child: Text(
                              'PRO',
                              style: TextStyle(
                                color: proGold,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ),
                        ],
                      )
                    else if (isCurrent)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: c.primary,
                          borderRadius: BorderRadius.circular(8),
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
  }
}

class _CourseDetailHeaderCard extends StatelessWidget {
  static const Color _proGold = Color(0xFFF5B731);

  final Course course;
  final String? coverPath;
  final int doneCount;
  final int totalCount;
  final double ratio;
  final bool isActive;
  final bool isProUser;
  final bool showProBadges;
  final VoidCallback onSetActive;

  const _CourseDetailHeaderCard({
    required this.course,
    required this.coverPath,
    required this.doneCount,
    required this.totalCount,
    required this.ratio,
    required this.isActive,
    required this.isProUser,
    this.showProBadges = true,
    required this.onSetActive,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final hasCover = coverPath != null;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        color: const Color(0xFF141820),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.10),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: hasCover
                ? Image.asset(coverPath!, fit: BoxFit.cover)
                : DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          c.primary.withValues(alpha: 0.24),
                          const Color(0xFF171B24),
                          const Color(0xFF11141B),
                        ],
                      ),
                    ),
                  ),
          ),
          if (hasCover)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    stops: const [0.0, 0.55, 1.0],
                    colors: [
                      const Color(0xFF0C0E14).withValues(alpha: 0.88),
                      const Color(0xFF0D1017).withValues(alpha: 0.78),
                      const Color(0xFF0B0D12).withValues(alpha: 0.94),
                    ],
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _HeaderBadge(
                      label: CourseProgressHelper.localizedLevel(course.level, s),
                      bgColor: Colors.white.withValues(alpha: 0.10),
                      borderColor: Colors.white.withValues(alpha: 0.16),
                      textColor: Colors.white,
                    ),
                    _HeaderBadge(
                      label: s.lessonsCount(totalCount),
                      bgColor: Colors.white.withValues(alpha: 0.10),
                      borderColor: Colors.white.withValues(alpha: 0.16),
                      textColor: Colors.white,
                    ),
                    if (showProBadges && course.isPro && !isProUser)
                      _HeaderBadge(
                        label: s.t('День 1 бесплатно · PRO', 'Day 1 Free · PRO'),
                        bgColor: _proGold.withValues(alpha: 0.18),
                        borderColor: _proGold.withValues(alpha: 0.48),
                        textColor: _proGold,
                      )
                    else if (!showProBadges || !course.isPro)
                      _HeaderBadge(
                        label: s.t('Бесплатно', 'Free'),
                        bgColor: c.success.withValues(alpha: 0.18),
                        borderColor: c.success.withValues(alpha: 0.45),
                        textColor: Color.lerp(c.success, Colors.white, 0.25)!,
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  course.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  course.description,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.82),
                    fontSize: 13.5,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),

                // Прогресс-бар курса
                Row(
                  children: [
                    Text(
                      s.t('Прогресс', 'Progress'),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.72),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '$doneCount / $totalCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: ratio.clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: Colors.white.withValues(alpha: 0.14),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      doneCount > 0 ? c.success : c.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                if (isActive)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: c.success.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: c.success.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          color: c.success,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            s.t('Активный курс', 'Active Course'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Color.lerp(c.success, Colors.white, 0.25),
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Tactile3DButton(
                    height: 48,
                    borderRadius: 14,
                    color: c.primary,
                    icon: Icons.flag_rounded,
                    label: s.t(
                      'Выбрать как основной курс',
                      'Set as Active Course',
                    ),
                    onPressed: onSetActive,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderBadge extends StatelessWidget {
  final String label;
  final Color bgColor;
  final Color borderColor;
  final Color textColor;

  const _HeaderBadge({
    required this.label,
    required this.bgColor,
    required this.borderColor,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: textColor,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _CourseDayNode extends StatelessWidget {
  final double size;
  final int dayNumber;
  final bool isCompleted;
  final bool isCurrent;
  final bool isUnlocked;
  final bool requiresPro;
  final Color proGold;

  const _CourseDayNode({
    required this.size,
    required this.dayNumber,
    required this.isCompleted,
    required this.isCurrent,
    required this.isUnlocked,
    required this.requiresPro,
    required this.proGold,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;

    if (isCompleted) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: c.success,
          boxShadow: [
            BoxShadow(
              color: c.success.withValues(alpha: 0.28),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Icon(
          Icons.check_rounded,
          color: Colors.white,
          size: size * 0.5,
        ),
      );
    }

    if (isCurrent) {
      final haloSize = size + 8;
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
                color: c.primary.withValues(alpha: 0.16),
                border: Border.all(
                  color: c.primary.withValues(alpha: 0.44),
                  width: 1.4,
                ),
              ),
            ),
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.primary,
                boxShadow: [
                  BoxShadow(
                    color: c.primary.withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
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

    if (requiresPro) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: proGold.withValues(alpha: 0.14),
          border: Border.all(
            color: proGold.withValues(alpha: 0.52),
            width: 1.3,
          ),
        ),
        child: Icon(
          Icons.workspace_premium_rounded,
          color: proGold,
          size: size * 0.48,
        ),
      );
    }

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
