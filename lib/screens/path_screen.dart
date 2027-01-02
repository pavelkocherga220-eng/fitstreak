import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/store_config.dart';
import '../l10n/app_strings.dart';
import '../logic/goal_logic.dart' as goal_logic;
import '../logic/streak_society_logic.dart' as streak_society_logic;
import '../models/course.dart';
import '../models/course_chest.dart';
import '../models/workout_lesson.dart';
import '../providers/course_provider.dart';
import '../providers/streak_provider.dart';
import '../services/cover_asset_resolver.dart';
import '../services/paywall_helper.dart';
import '../services/paywall_navigator.dart';
import '../services/remote_config_service.dart';
import '../services/review_service.dart';
import '../services/subscription_service.dart';
import '../theme/app_theme.dart';
import '../widgets/course_chest_node.dart';
import '../widgets/crystal_shop_pill.dart';
import '../widgets/mascot_companion.dart';
import '../widgets/storage_failure_banner.dart';
import '../widgets/tactile_button.dart';
import 'course_detail_screen.dart';
import 'lesson_preview_screen.dart';
import 'shop_screen.dart';
import 'workout_player_screen.dart';

part 'path_screen_hero.dart';
part 'path_screen_map.dart';
part 'path_screen_sheets.dart';
part 'path_screen_showcase.dart';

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
  static const Color _proGoldDark = Color(0xFFF5B731);
  static const Color _proGoldLight = Color(0xFFB45309);

  static Color _proGoldFor(BuildContext context) =>
      context.isDarkTheme ? _proGoldDark : _proGoldLight;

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
      if (context.mounted) {
        await ReviewService.maybeShowPendingSoftReview(
          context,
          storeConfig: ref.read(storeConfigProvider),
        );
      }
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
      if (context.mounted) {
        await ReviewService.maybeShowPendingSoftReview(
          context,
          storeConfig: ref.read(storeConfigProvider),
        );
      }
    }
  }

  Future<void> _openPaywall(BuildContext context, {String? courseTitle}) async {
    HapticFeedback.selectionClick();
    await PaywallNavigator.open(
      context,
      ref,
      trigger: PaywallTrigger.lockedCourseDay,
      courseTitle: courseTitle,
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


  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final state = ref.watch(streakProvider);
    final isPro = ref.watch(hasProAccessProvider);
    final showProBadges = ref.watch(storeConfigProvider).billingEnabled;
    final catalogAsync = ref.watch(courseCatalogProvider);
    final now = clock.now();
    final isSocietyActive = streak_society_logic.isStreakSocietyActive(
      state,
      now: now,
    );
    final goldFlameColor = _proGoldFor(context);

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
            key: isSocietyActive
                ? const Key('streak_society_gold_flame')
                : const Key('header_streak_pill'),
            icon: Icons.local_fire_department_rounded,
            color: isSocietyActive ? goldFlameColor : c.primary,
            isGoldSociety: isSocietyActive,
            semanticLabel: isSocietyActive
                ? s.t(
                    'Клуб стрика: ${s.streakShort(state.streakCount, isWeekly: state.isWeeklyStreak)}',
                    'Streak Society: ${s.streakShort(state.streakCount, isWeekly: state.isWeeklyStreak)}',
                  )
                : null,
            value: s.streakShort(
              state.streakCount,
              isWeekly: state.isWeeklyStreak,
            ),
            onTap: widget.onOpenGoals,
          ),
          const SizedBox(width: 8),
          const Center(child: CrystalShopPill()),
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
              if (ref.watch(loadFailedProvider)) const StorageFailureBanner(),
              // 1. Открытая полоска недельного ритма Пн–Вс (без лишней коробки)
              _OpenWeekStrip(
                completedDays: weeklySnapshot.completedDayIndices,
                todayIndex: todayIdx,
              ),
              const SizedBox(height: 16),

              // Баннер восстановления стрика (если доступен ремонт)
              if (ref.read(streakProvider.notifier).canRepairStreak) ...[
                Builder(
                  builder: (_) {
                    final repairCost =
                        RemoteConfigService.current.streakRepairCost;
                    final hasFreeProRepair = ref
                        .read(streakProvider.notifier)
                        .hasFreeProRepairAvailable();
                    return AppCard(
                      padding: const EdgeInsets.all(14),
                      borderColor: c.primary,
                      backgroundColor: c.primary.withValues(alpha: 0.08),
                      onTap: () async {
                        if (!hasFreeProRepair &&
                            state.crystals < repairCost &&
                            ref.read(storeConfigProvider).billingEnabled &&
                            !ref.read(subscriptionProvider).isPro) {
                          final opened = await PaywallNavigator.open(
                            context,
                            ref,
                            trigger: PaywallTrigger.streakRepairOffer,
                          );
                          if (opened || !context.mounted) return;
                        }
                        if (!context.mounted) return;
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const ShopScreen(
                              primaryColor: AppColors.primary,
                              secondaryColor: AppColors.success,
                            ),
                          ),
                        );
                      },
                      child: Row(
                        children: [
                          MascotCompanion(
                            pose: 'bear_freeze',
                            size: 46,
                            interactive: true,
                            showFloatingBubble: true,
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
                                  hasFreeProRepair
                                      ? s.t(
                                          'Бесплатно (Pro) · 48 ч',
                                          'Free (Pro) · 48h',
                                        )
                                      : s.t(
                                          'Восстановить за $repairCost (48 ч)',
                                          'Repair for $repairCost (48h)',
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
                    );
                  },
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
                      ? () => _openPaywall(context, courseTitle: course.title)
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
                  claimedCourseChestIds: state.claimedCourseChestIds,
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
                  onTapChest: (chest, isUnlocked, isClaimed) {
                    handleCourseChestTap(
                      context,
                      ref,
                      chest,
                      isUnlocked: isUnlocked,
                      isClaimed: isClaimed,
                    );
                  },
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
                  showProBadges: showProBadges,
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
class _HeaderPill extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String value;
  final bool isGoldSociety;
  final String? semanticLabel;
  final VoidCallback? onTap;

  const _HeaderPill({
    super.key,
    required this.icon,
    required this.color,
    required this.value,
    this.isGoldSociety = false,
    this.semanticLabel,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final body = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        gradient: isGoldSociety
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? const [Color(0x38FDE047), Color(0x26B45309)]
                    : const [Color(0x26F59E0B), Color(0x1AB45309)],
              )
            : null,
        color: isGoldSociety ? null : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: color.withValues(alpha: isGoldSociety ? 0.65 : 0.35),
          width: isGoldSociety ? 1.3 : 1.0,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 15),
          const SizedBox(width: 5),
          Text(
            value,
            style: TextStyle(
              color: isGoldSociety ? color : c.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
    final wrapped = semanticLabel != null
        ? Semantics(label: semanticLabel, button: onTap != null, child: body)
        : body;
    if (onTap == null) return wrapped;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: wrapped,
    );
  }
}
