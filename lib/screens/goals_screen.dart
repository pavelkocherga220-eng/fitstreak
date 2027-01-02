import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../logic/goal_logic.dart' as goal_logic;
import '../logic/monthly_challenge_logic.dart' as monthly_logic;
import '../models/daily_quest.dart';
import '../models/goal_config.dart';
import '../models/streak_wager.dart';
import '../providers/streak_provider.dart';
import '../services/paywall_navigator.dart';
import '../services/subscription_service.dart';
import '../sound/sound_player.dart';
import '../theme/app_theme.dart';
import '../widgets/chest_opening_dialog.dart';
import '../widgets/crystal_shop_pill.dart';
import '../widgets/monthly_challenge_card.dart';
import '../widgets/wager_and_timed_chests_cards.dart';

/// Вкладка «Цели» (FitStreak 2.0):
/// - Переключатель режима «Ежедневный / Понедельный»
/// - Тёплая карточка ритма строго под выбранный режим
/// - Единая карточка «Квесты дня» с треком 3 сундуков, таймером сброса и микро-прогрессом
class GoalsScreen extends ConsumerWidget {
  final bool showBackButton;

  const GoalsScreen({super.key, this.showBackButton = true});

  String _formatQuestTitle(DailyQuest quest, AppStrings s) {
    final raw = quest.localizedTitle(s);
    if (s.isEn) return raw;
    return raw.replaceAllMapped(
      RegExp(r'"([^"]+)"'),
      (m) => '«${m.group(1)}»',
    );
  }

  IconData _questIcon(DailyQuest quest) {
    final id = quest.id;
    if (id.startsWith('lesson') ||
        id == 'path_lesson' ||
        id == 'no_skip' ||
        id == 'clean_lesson') {
      return Icons.route_rounded;
    }
    if (id.startsWith('min_') || id.startsWith('duration_')) {
      return Icons.timer_outlined;
    }
    if (id == 'double' || id == 'two_workouts') {
      return Icons.bolt_rounded;
    }
    if (id == 'early' || id == 'morning') {
      return Icons.wb_sunny_outlined;
    }
    if (id == 'night' || id == 'evening') {
      return Icons.nightlight_outlined;
    }
    if (id.startsWith('type_')) {
      final t = id.substring(5).toLowerCase();
      if (t.contains('кардио') || t.contains('cardio')) {
        return Icons.favorite_border_rounded;
      }
      if (t.contains('йог') ||
          t.contains('yoga') ||
          t.contains('растяж') ||
          t.contains('stretch')) {
        return Icons.self_improvement_rounded;
      }
      return Icons.fitness_center_rounded;
    }
    return Icons.flag_outlined;
  }

  String _dailyHeadline(
    int streakCount,
    goal_logic.DailyMilestoneProgress active,
    AppStrings s,
  ) {
    if (active.canClaim) return s.t('Веха достигнута!', 'Milestone Reached!');
    if (active.isClaimed) return s.t('Легенда серии!', 'Streak Legend!');
    if (streakCount == 0) return s.t('Зажги свой огонь!', 'Light Your Flame!');
    if (active.daysLeft <= 2) return s.t('Почти у цели!', 'Almost There!');
    return s.t('Отличный ритм!', 'Great Momentum!');
  }

  Future<void> _claimDailyMilestone(
    BuildContext context,
    WidgetRef ref,
    int milestoneDays,
  ) async {
    HapticFeedback.mediumImpact();
    final res = await ref
        .read(streakProvider.notifier)
        .claimDailyMilestoneReward(milestoneDays);
    if (res.xp == 0 && res.crystals == 0) return;
    if (!context.mounted) return;
    playSound('achievement');
    await showChestOpeningDialog(
      context,
      rarity: milestoneDays >= 30 ? ChestRarity.epic : ChestRarity.rare,
      gems: res.crystals,
      xpReward: res.xp,
    );
  }

  Future<void> _claimWeekly(BuildContext context, WidgetRef ref) async {
    HapticFeedback.mediumImpact();
    final res = await ref
        .read(streakProvider.notifier)
        .claimWeeklyGoalReward();
    if (res.xp == 0 && res.crystals == 0) return;
    if (!context.mounted) return;
    playSound('achievement');
    await showChestOpeningDialog(
      context,
      rarity: ChestRarity.epic,
      gems: res.crystals,
      xpReward: res.xp,
    );
  }

  Future<void> _claimQuest(
    BuildContext context,
    WidgetRef ref,
    DailyQuest quest,
  ) async {
    HapticFeedback.mediumImpact();
    final result = await ref.read(streakProvider.notifier).openChest(quest);
    if (result.gems == 0 || !context.mounted) return;

    playSound('achievement');
    await showChestOpeningDialog(
      context,
      rarity: quest.chestRarity ?? ChestRarity.common,
      gems: result.gems,
      xpReward: quest.xpReward,
    );

    if (result.leveledUp && context.mounted) {
      final s = AppStrings.of(context);
      final lvl = ref.read(streakProvider.notifier).level;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.t('Новый уровень: $lvl!', 'Level Up: $lvl!'))),
      );
    }
  }

  Future<void> _claimWager(BuildContext context, WidgetRef ref) async {
    HapticFeedback.mediumImpact();
    final earned = await ref.read(streakProvider.notifier).claimWagerReward();
    if (earned <= 0 || !context.mounted) return;
    playSound('achievement');
    await showChestOpeningDialog(
      context,
      rarity: ChestRarity.epic,
      gems: earned,
      xpReward: 0,
    );
  }

  Future<void> _claimMonthlyChallenge(
    BuildContext context,
    WidgetRef ref,
  ) async {
    HapticFeedback.mediumImpact();
    final res = await ref
        .read(streakProvider.notifier)
        .claimMonthlyChallengeReward();
    if (res.crystals <= 0 || !context.mounted) return;
    playSound('achievement');
    await showChestOpeningDialog(
      context,
      rarity: ChestRarity.legendary,
      gems: res.crystals,
      xpReward: 0,
    );
  }

  Future<void> _claimTimedChest(
    BuildContext context,
    WidgetRef ref,
    TimedChestKind kind,
  ) async {
    HapticFeedback.mediumImpact();
    final claimed =
        await ref.read(streakProvider.notifier).claimTimedChest(kind);
    if (!claimed || !context.mounted) return;
    playSound('achievement');
    final s = AppStrings.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          s.t(
            'Буст 2x XP активирован на 15 минут!',
            '2x XP boost activated for 15 minutes!',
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
    final notifier = ref.read(streakProvider.notifier);
    final config = state.goalConfig;
    final isWeekly = state.isWeeklyStreak;
    final now = clock.now();

    final doneQuests = state.dailyQuests.where((q) => q.isCompleted).length;
    final claimedQuests =
        state.dailyQuests.where((q) => q.isRewardClaimed).length;
    final totalQuests = state.dailyQuests.length;
    final resetCountdown = goal_logic.formatDailyResetCountdown(
      goal_logic.timeUntilDayEnd(now),
      isEn: s.isEn,
    );

    final firstReadyQuest = state.dailyQuests
        .where(
          (q) => q.isCompleted && !q.isRewardClaimed && q.chestRarity != null,
        )
        .firstOrNull;

    void openDetails() {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => isWeekly
              ? const WeeklyPlanScreen()
              : const DailyMilestonesScreen(),
        ),
      );
    }

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        automaticallyImplyLeading: showBackButton,
        title: Text(
          s.tabGoals,
          style: TextStyle(
            color: c.textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 20,
            letterSpacing: -0.3,
          ),
        ),
        actions: [
          if (isWeekly) ...[
            IconButton(
              tooltip: s.t('План недели', 'Weekly Plan'),
              icon: Icon(Icons.tune_rounded, color: c.textSecondary),
              onPressed: openDetails,
            ),
            const SizedBox(width: 4),
          ],
          const Center(child: CrystalShopPill()),
          const SizedBox(width: 16),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: c.border),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          // 1. Сегментированный пилл-переключатель «Ежедневный / Понедельный»
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: c.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _ModePill(
                    label: s.t('Ежедневный', 'Daily'),
                    selected: !isWeekly,
                    activeColor: c.primary,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      notifier.updateGoalConfig(
                        config.copyWith(streakMode: StreakMode.daily),
                      );
                    },
                  ),
                ),
                Expanded(
                  child: _ModePill(
                    label: s.t('Понедельный', 'Weekly'),
                    selected: isWeekly,
                    activeColor: c.success,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      notifier.updateGoalConfig(
                        config.copyWith(streakMode: StreakMode.weekly),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 2. Hero Momentum Card строго под выбранный режим
          if (!isWeekly)
            _buildDailySummaryCard(
              context,
              ref,
              state.streakCount,
              config,
              onOpenAll: openDetails,
            )
          else
            _buildWeeklySummaryCard(
              context,
              ref,
              goal_logic.computeWeeklyProgress(state.sessions, config, now),
              now,
              onOpenSettings: openDetails,
            ),

          const SizedBox(height: 22),

          // 3. Секция «КВЕСТЫ ДНЯ» с обратным отсчётом
          Row(
            children: [
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 2,
                  children: [
                    Text(
                      s.t('КВЕСТЫ ДНЯ', 'DAILY QUESTS'),
                      style: TextStyle(
                        color: c.textMuted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.9,
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.schedule_rounded, size: 13, color: c.textMuted),
                        const SizedBox(width: 4),
                        Text(
                          resetCountdown,
                          style: TextStyle(
                            color: c.textSecondary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$doneQuests / $totalQuests',
                style: TextStyle(
                  color: doneQuests > 0 ? c.success : c.primary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (state.dailyQuests.isEmpty)
            AppCard(
              padding: const EdgeInsets.all(20),
              child: Text(
                s.t(
                  'Новые квесты появятся завтра.',
                  'New quests will appear tomorrow.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(color: c.textSecondary, fontSize: 13.5),
              ),
            )
          else
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  // Горизонтальный трек 3 сундуков
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                    child: _DailyTreasureTrack(
                      completedCount: doneQuests,
                      claimedCount: claimedQuests,
                      totalCount: totalQuests,
                      onTapReadyChest: firstReadyQuest != null
                          ? () => _claimQuest(context, ref, firstReadyQuest)
                          : null,
                    ),
                  ),
                  Divider(height: 1, color: c.border),
                  // 3 строки квестов с микро-прогрессом внутри единой карточки
                  for (var i = 0; i < state.dailyQuests.length; i++) ...[
                    _buildQuestRow(
                      context,
                      ref,
                      state.dailyQuests[i],
                      goal_logic.computeQuestProgress(
                        state.dailyQuests[i],
                        state.sessions,
                        now,
                      ),
                      s,
                      c,
                    ),
                    if (i < state.dailyQuests.length - 1)
                      Divider(
                        height: 1,
                        indent: 16,
                        endIndent: 16,
                        color: c.border,
                      ),
                  ],
                ],
              ),
            ),

          const SizedBox(height: 18),
          MonthlyChallengeCard(
            progress: monthly_logic.resolveMonthlyChallenge(
              state.monthlyQuestProgress,
              now,
              unlockedMonthlyBadges: state.unlockedMonthlyBadges,
            ),
            onClaim: () => _claimMonthlyChallenge(context, ref),
          ),

          if (!isWeekly) ...[
            const SizedBox(height: 18),
            _buildWeeklyChallengeCard(
              context,
              ref,
              goal_logic.computeWeeklyProgress(state.sessions, config, now),
              now,
              onOpenSettings: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const WeeklyPlanScreen()),
              ),
            ),
          ],

          const SizedBox(height: 18),
          _buildWeeklyScheduleCard(context, ref, state.plannedWorkouts, now),

          const SizedBox(height: 18),
          StreakWagerCard(
            state: state,
            onStartWager: () => notifier.startWager(),
            onClaimWager: () => _claimWager(context, ref),
            onDismissFailed: () => notifier.dismissFailedWager(),
          ),

          const SizedBox(height: 18),
          TimedChestsCard(
            state: state,
            now: now,
            onClaimChest: (kind) => _claimTimedChest(context, ref, kind),
          ),
        ],
      ),
    );
  }

  Widget _buildWeeklyChallengeCard(
    BuildContext context,
    WidgetRef ref,
    goal_logic.WeeklyGoalProgress weekly,
    DateTime now, {
    required VoidCallback onOpenSettings,
  }) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    return AppCard(
      onTap: onOpenSettings,
      padding: const EdgeInsets.all(16),
      borderColor: weekly.canClaim ? c.success : c.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.emoji_events_outlined, color: c.success, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.t('Недельный челлендж', 'Weekly Challenge'),
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (weekly.canClaim)
                ElevatedButton(
                  onPressed: () => _claimWeekly(context, ref),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.success,
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  child: Text(
                    s.t('Забрать', 'Claim'),
                    style: const TextStyle(fontSize: 12.5),
                  ),
                )
              else if (weekly.isClaimed)
                Text(
                  s.t('Получено', 'Claimed'),
                  style: TextStyle(
                    color: c.success,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                )
              else
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '+${weekly.rewardXp} XP · ${weekly.rewardCrystals}',
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 3),
                    const Icon(
                      Icons.diamond_rounded,
                      size: 12,
                      color: Color(0xFF38BDF8),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: weekly.workoutsRatio,
              minHeight: 6,
              backgroundColor: c.surfaceElevated,
              valueColor: AlwaysStoppedAnimation<Color>(c.success),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            s.t(
              '${weekly.workoutsDone} / ${weekly.workoutsTarget} трен. за неделю (Пн–Вс)',
              '${weekly.workoutsDone} / ${weekly.workoutsTarget} workouts this week (Mon–Sun)',
            ),
            style: TextStyle(color: c.textSecondary, fontSize: 12.5),
          ),
        ],
      ),
    );
  }

  Widget _buildWeeklyScheduleCard(
    BuildContext context,
    WidgetRef ref,
    Map<int, String> plannedWorkouts,
    DateTime now,
  ) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final dayLabels = s.isEn
        ? const ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su']
        : const ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
    final todayIdx = (now.weekday - 1).clamp(0, 6);

    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.calendar_month_outlined, color: c.primary, size: 19),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.t('Расписание тренировок', 'Workout Schedule'),
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                s.t(
                  '${plannedWorkouts.length} дн./нед.',
                  '${plannedWorkouts.length} d/wk',
                ),
                style: TextStyle(
                  color: c.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: List.generate(7, (dayIdx) {
              final planned = plannedWorkouts[dayIdx];
              final isActive = planned != null;
              final isToday = dayIdx == todayIdx;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Semantics(
                    button: true,
                    selected: isActive,
                    label: isActive
                        ? '${dayLabels[dayIdx]}: $planned'
                        : '${dayLabels[dayIdx]}: ${s.t("День отдыха", "Rest day")}',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _openDayScheduleSheet(
                        context,
                        ref,
                        dayIdx,
                        dayLabels[dayIdx],
                        planned,
                      ),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isActive
                              ? c.primary.withValues(alpha: 0.14)
                              : c.surfaceElevated,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isActive
                                ? c.primary
                                : (isToday ? c.textSecondary : c.border),
                            width: isToday ? 1.5 : 1,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              dayLabels[dayIdx],
                              style: TextStyle(
                                color: isActive ? c.primary : c.textSecondary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Icon(
                              isActive
                                  ? Icons.fitness_center_rounded
                                  : Icons.bedtime_outlined,
                              size: 14,
                              color: isActive ? c.primary : c.textMuted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Future<void> _openDayScheduleSheet(
    BuildContext context,
    WidgetRef ref,
    int dayIdx,
    String dayLabel,
    String? currentType,
  ) async {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final notifier = ref.read(streakProvider.notifier);
    final types = notifier.workoutTypes;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                s.t('План на $dayLabel', 'Plan for $dayLabel'),
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(s.t('День отдыха', 'Rest day')),
                    selected: currentType == null,
                    onSelected: (_) {
                      notifier.planWorkout(dayIdx, null);
                      Navigator.pop(sheetCtx);
                    },
                  ),
                  for (final type in types)
                    ChoiceChip(
                      label: Text(type),
                      selected: currentType == type,
                      onSelected: (_) {
                        notifier.planWorkout(dayIdx, type);
                        Navigator.pop(sheetCtx);
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDailySummaryCard(
    BuildContext context,
    WidgetRef ref,
    int streakCount,
    GoalConfig config, {
    required VoidCallback onOpenAll,
  }) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final active = goal_logic.activeDailyMilestone(streakCount, config);
    final m = active.milestone;
    final headline = _dailyHeadline(streakCount, active, s);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onOpenAll,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: isDark
                  ? [
                      c.primary.withValues(alpha: 0.16),
                      c.surface,
                    ]
                  : [
                      c.primary.withValues(alpha: 0.08),
                      c.surface,
                    ],
            ),
            border: Border.all(
              color: active.canClaim
                  ? c.primary
                  : c.primary.withValues(alpha: isDark ? 0.34 : 0.25),
              width: active.canClaim ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              _CompactGoalRing(
                progress: active.ratio,
                color: c.primary,
                centerTop: '${active.currentStreak}',
                centerBottom: s.t('/ ${m.days} дн.', '/ ${m.days} d'),
                showFlameBadge: true,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      headline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      s.t(
                        'Цель: ${m.days} дней подряд',
                        'Goal: ${m.days}-day streak',
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 5),
                    if (active.isClaimed && !active.canClaim)
                      Text(
                        s.t('Все вехи получены!', 'All milestones claimed!'),
                        style: TextStyle(color: c.success, fontSize: 12.5),
                      )
                    else
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 4,
                        runSpacing: 2,
                        children: [
                          Text(
                            active.canClaim
                                ? s.t(
                                    'Награда: +${m.rewardXp} XP · ${m.rewardCrystals}',
                                    'Reward: +${m.rewardXp} XP · ${m.rewardCrystals}',
                                  )
                                : s.t(
                                    'Ещё ${active.daysLeft} дн. · +${m.rewardXp} XP · ${m.rewardCrystals}',
                                    '${active.daysLeft} d left · +${m.rewardXp} XP · ${m.rewardCrystals}',
                                  ),
                            style: TextStyle(
                              color: c.textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                          const Icon(
                            Icons.diamond_rounded,
                            size: 13,
                            color: Color(0xFF38BDF8),
                          ),
                        ],
                      ),
                    const SizedBox(height: 10),
                    if (active.canClaim)
                      ElevatedButton(
                        onPressed: () =>
                            _claimDailyMilestone(context, ref, m.days),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(0, 34),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                        child: Text(
                          s.t('Забрать награду', 'Claim Reward'),
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      )
                    else
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              s.t('Все вехи', 'All milestones'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: c.primary,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 15,
                            color: c.primary,
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWeeklySummaryCard(
    BuildContext context,
    WidgetRef ref,
    goal_logic.WeeklyGoalProgress weekly,
    DateTime now, {
    required VoidCallback onOpenSettings,
  }) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final todayIdx = (now.weekday - 1).clamp(0, 6);
    final dayLabels = s.isEn
        ? const ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su']
        : const ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onOpenSettings,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: isDark
                  ? [
                      c.success.withValues(alpha: 0.14),
                      c.surface,
                    ]
                  : [
                      c.success.withValues(alpha: 0.08),
                      c.surface,
                    ],
            ),
            border: Border.all(
              color: weekly.canClaim
                  ? c.success
                  : c.success.withValues(alpha: isDark ? 0.34 : 0.25),
              width: weekly.canClaim ? 1.5 : 1,
            ),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  _CompactGoalRing(
                    progress: weekly.workoutsRatio,
                    color: c.success,
                    centerTop: '${weekly.workoutsDone}',
                    centerBottom: s.t(
                      '/ ${weekly.workoutsTarget} трен.',
                      '/ ${weekly.workoutsTarget}x',
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                s.t('Цель недели', 'Weekly Goal'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: c.textPrimary,
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (weekly.canClaim)
                              ElevatedButton(
                                onPressed: () => _claimWeekly(context, ref),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: c.success,
                                  minimumSize: const Size(0, 32),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                ),
                                child: Text(
                                  s.t('Забрать', 'Claim'),
                                  style: const TextStyle(fontSize: 12),
                                ),
                              )
                            else
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    s.t('Настроить', 'Plan'),
                                    style: TextStyle(
                                      color: c.success,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 14,
                                    color: c.success,
                                  ),
                                ],
                              ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 4,
                          runSpacing: 2,
                          children: [
                            Text(
                              s.t(
                                '${weekly.activeMinutes} / ${weekly.minutesTarget} мин · +${weekly.rewardXp} XP · ${weekly.rewardCrystals}',
                                '${weekly.activeMinutes} / ${weekly.minutesTarget} min · +${weekly.rewardXp} XP · ${weekly.rewardCrystals}',
                              ),
                              style: TextStyle(
                                color: c.textSecondary,
                                fontSize: 12.5,
                              ),
                            ),
                            const Icon(
                              Icons.diamond_rounded,
                              size: 13,
                              color: Color(0xFF38BDF8),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: List.generate(7, (i) {
                  final done = weekly.completedDayIndices.contains(i);
                  final isToday = i == todayIdx;
                  return Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: done
                                ? c.success
                                : (isToday
                                      ? c.primary.withValues(alpha: 0.14)
                                      : c.surfaceElevated),
                            border: Border.all(
                              color: done
                                  ? c.success
                                  : (isToday ? c.primary : c.border),
                              width: isToday && !done ? 1.8 : 1.2,
                            ),
                          ),
                          child: done
                              ? const Icon(
                                  Icons.check_rounded,
                                  color: Colors.white,
                                  size: 14,
                                )
                              : (isToday
                                    ? Center(
                                        child: Container(
                                          width: 6,
                                          height: 6,
                                          decoration: BoxDecoration(
                                            color: c.primary,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                      )
                                    : null),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          dayLabels[i],
                          maxLines: 1,
                          style: TextStyle(
                            color: isToday ? c.textPrimary : c.textMuted,
                            fontSize: 11,
                            fontWeight:
                                isToday ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuestRow(
    BuildContext context,
    WidgetRef ref,
    DailyQuest quest,
    goal_logic.DailyQuestProgress progress,
    AppStrings s,
    AppThemeColors c,
  ) {
    final canClaim =
        quest.isCompleted &&
        !quest.isRewardClaimed &&
        quest.chestRarity != null;
    final progressLabel = s.isEn ? progress.labelEn : progress.labelRu;
    final iconColor = quest.isRewardClaimed
        ? c.success
        : (canClaim ? c.primary : c.textSecondary);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: canClaim
                  ? c.primary.withValues(alpha: 0.14)
                  : (quest.isRewardClaimed
                        ? c.success.withValues(alpha: 0.14)
                        : c.surfaceElevated),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: canClaim
                    ? c.primary.withValues(alpha: 0.45)
                    : (quest.isRewardClaimed
                          ? c.success.withValues(alpha: 0.4)
                          : c.border),
              ),
            ),
            child: Icon(
              quest.isRewardClaimed ? Icons.check_rounded : _questIcon(quest),
              color: iconColor,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _formatQuestTitle(quest, s),
                  style: TextStyle(
                    color: quest.isRewardClaimed
                        ? c.textSecondary
                        : c.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: progress.ratio,
                    minHeight: 4,
                    backgroundColor: c.surfaceElevated,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      canClaim ? c.primary : c.success,
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      progressLabel,
                      style: TextStyle(
                        color: progress.current > 0
                            ? c.textPrimary
                            : c.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      ' · +${quest.xpReward} XP',
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (canClaim)
            ElevatedButton(
              onPressed: () => _claimQuest(context, ref, quest),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              child: Text(
                s.t('Открыть', 'Open'),
                style: const TextStyle(fontSize: 13),
              ),
            )
          else if (quest.isRewardClaimed)
            Icon(Icons.check_circle_rounded, color: c.success, size: 24)
          else
            _MiniProgressRing(
              progress: progress.ratio,
              color: c.success,
              trackColor: c.border,
            ),
        ],
      ),
    );
  }
}

/// Горизонтальный игровой трек 3 сундуков (Бронзовый -> Серебряный -> Золотой).
class _DailyTreasureTrack extends StatelessWidget {
  final int completedCount;
  final int claimedCount;
  final int totalCount;
  final VoidCallback? onTapReadyChest;

  const _DailyTreasureTrack({
    required this.completedCount,
    required this.claimedCount,
    required this.totalCount,
    this.onTapReadyChest,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final tiers = [
      (
        label: s.t('Бронзовый', 'Bronze'),
        body: const Color(0xFF6B4226),
        trim: const Color(0xFFCD7F32),
        glow: const Color(0xFFE09F5A),
      ),
      (
        label: s.t('Серебряный', 'Silver'),
        body: const Color(0xFF475569),
        trim: const Color(0xFFCBD5E1),
        glow: c.success,
      ),
      (
        label: s.t('Золотой', 'Gold'),
        body: const Color(0xFF785114),
        trim: const Color(0xFFFBBF24),
        glow: c.warning,
      ),
    ];

    final denom = totalCount <= 0 ? 3 : totalCount;
    final fillRatio = (completedCount / denom).clamp(0.0, 1.0);

    return Column(
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            // Трек-полоса позади сундуков
            Positioned(
              left: 20,
              right: 20,
              top: 16,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  height: 6,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Container(color: c.surfaceElevated),
                      FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: fillRatio,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [c.primary, c.success],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Row(
              children: List.generate(tiers.length, (i) {
                final tier = tiers[i];
                final isClaimed = i < claimedCount;
                final isReady = !isClaimed && i < completedCount;
                final isReached = i < completedCount;

                return Expanded(
                  child: GestureDetector(
                    onTap: isReady ? onTapReadyChest : null,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.center,
                          children: [
                            if (isReady)
                              Container(
                                width: 46,
                                height: 40,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  boxShadow: [
                                    BoxShadow(
                                      color: tier.glow.withValues(alpha: 0.48),
                                      blurRadius: 16,
                                      spreadRadius: 1,
                                    ),
                                  ],
                                ),
                              ),
                            Opacity(
                              opacity: isReached ? 1.0 : 0.55,
                              child: _MiniChestGlyph(
                                bodyColor: tier.body,
                                trimColor: tier.trim,
                                highlighted: isReady,
                              ),
                            ),
                            if (isClaimed)
                              Positioned(
                                right: -4,
                                top: -4,
                                child: Container(
                                  width: 16,
                                  height: 16,
                                  decoration: BoxDecoration(
                                    color: c.success,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: c.surface,
                                      width: 1.5,
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.check_rounded,
                                    color: Colors.white,
                                    size: 10,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          tier.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isReady
                                ? c.textPrimary
                                : (isClaimed ? c.success : c.textMuted),
                            fontSize: 11.5,
                            fontWeight: (isReady || isClaimed)
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ],
        ),
      ],
    );
  }
}

class _MiniChestGlyph extends StatelessWidget {
  final Color bodyColor;
  final Color trimColor;
  final bool highlighted;

  const _MiniChestGlyph({
    required this.bodyColor,
    required this.trimColor,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(40, 34),
      painter: _MiniChestPainter(
        bodyColor: bodyColor,
        trimColor: trimColor,
        highlighted: highlighted,
      ),
    );
  }
}

class _MiniChestPainter extends CustomPainter {
  final Color bodyColor;
  final Color trimColor;
  final bool highlighted;

  _MiniChestPainter({
    required this.bodyColor,
    required this.trimColor,
    required this.highlighted,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(2, 4, w - 4, h - 6),
      const Radius.circular(7),
    );
    canvas.drawRRect(bodyRect, Paint()..color = bodyColor);

    // Крышка
    final lidRect = RRect.fromRectAndCorners(
      Rect.fromLTWH(2, 4, w - 4, h * 0.38),
      topLeft: const Radius.circular(7),
      topRight: const Radius.circular(7),
    );
    canvas.drawRRect(
      lidRect,
      Paint()..color = Color.lerp(bodyColor, Colors.white, 0.14)!,
    );

    // Вертикальные полосы-обручи
    final bandPaint = Paint()..color = trimColor.withValues(alpha: 0.85);
    canvas.drawRect(Rect.fromLTWH(w * 0.22, 4, 3.2, h - 6), bandPaint);
    canvas.drawRect(Rect.fromLTWH(w * 0.78 - 3.2, 4, 3.2, h - 6), bandPaint);

    // Горизонтальная линия шва
    canvas.drawRect(
      Rect.fromLTWH(2, h * 0.42, w - 4, 2.4),
      Paint()..color = trimColor,
    );

    // Металлическая окантовка
    canvas.drawRRect(
      bodyRect,
      Paint()
        ..color = highlighted
            ? Color.lerp(trimColor, Colors.white, 0.25)!
            : trimColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = highlighted ? 2.0 : 1.5,
    );

    // Замочная скважина в центре
    final clasp = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(w / 2, h * 0.48), width: 8, height: 9),
      const Radius.circular(2.5),
    );
    canvas.drawRRect(clasp, Paint()..color = trimColor);
    canvas.drawCircle(
      Offset(w / 2, h * 0.47),
      1.6,
      Paint()..color = const Color(0xFF0F1115),
    );
  }

  @override
  bool shouldRepaint(covariant _MiniChestPainter old) =>
      old.bodyColor != bodyColor ||
      old.trimColor != trimColor ||
      old.highlighted != highlighted;
}

class _MiniProgressRing extends StatelessWidget {
  final double progress;
  final Color color;
  final Color trackColor;

  const _MiniProgressRing({
    required this.progress,
    required this.color,
    required this.trackColor,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 26,
      height: 26,
      child: CustomPaint(
        painter: _CompactRingPainter(
          progress: progress,
          color: color,
          trackColor: trackColor,
          strokeWidth: 3.0,
        ),
      ),
    );
  }
}

/// Внутренний экран «Вехи ежедневного стрика» (3 / 7 / 14 / 30 / 60 / 100 дней подряд).
class DailyMilestonesScreen extends ConsumerWidget {
  const DailyMilestonesScreen({super.key});

  Future<void> _claim(
    BuildContext context,
    WidgetRef ref,
    int days,
  ) async {
    HapticFeedback.mediumImpact();
    final res = await ref
        .read(streakProvider.notifier)
        .claimDailyMilestoneReward(days);
    if (res.xp == 0 && res.crystals == 0) return;
    if (!context.mounted) return;
    playSound('achievement');
    await showChestOpeningDialog(
      context,
      rarity: days >= 30 ? ChestRarity.epic : ChestRarity.rare,
      gems: res.crystals,
      xpReward: res.xp,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final state = ref.watch(streakProvider);
    final milestones = goal_logic.computeDailyMilestones(
      state.streakCount,
      state.goalConfig,
    );
    final active = goal_logic.activeDailyMilestone(
      state.streakCount,
      state.goalConfig,
    );

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        title: Text(s.t('Вехи ежедневного стрика', 'Daily Streak Milestones')),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: c.border),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                _CompactGoalRing(
                  progress: active.ratio,
                  color: c.primary,
                  centerTop: '${active.currentStreak}',
                  centerBottom: s.t(
                    '/ ${active.milestone.days} дн.',
                    '/ ${active.milestone.days} d',
                  ),
                  showFlameBadge: true,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.t(
                          'Текущая серия: ${state.streakCount} дн.',
                          'Current streak: ${state.streakCount} d',
                        ),
                        style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        active.canClaim
                            ? s.t(
                                'Награда за ${active.milestone.days} дн. готова!',
                                '${active.milestone.days}-day reward is ready!',
                              )
                            : s.t(
                                'До следующей награды осталось ${active.daysLeft} дн.',
                                '${active.daysLeft} days left to next reward',
                              ),
                        style: TextStyle(color: c.textSecondary, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Text(
            s.t('ВСЕ ВЕХИ СТРИКА', 'ALL MILESTONES'),
            style: TextStyle(
              color: c.textMuted,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
            ),
          ),
          const SizedBox(height: 12),
          for (final item in milestones) ...[
            _buildMilestoneCard(
              context,
              ref,
              item,
              isHighlighted: item.milestone.days == active.milestone.days &&
                  !item.isClaimed,
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }

  Widget _buildMilestoneCard(
    BuildContext context,
    WidgetRef ref,
    goal_logic.DailyMilestoneProgress item, {
    required bool isHighlighted,
  }) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final m = item.milestone;
    final pct = (item.ratio * 100).round();

    return AppCard(
      padding: const EdgeInsets.all(16),
      borderColor: (isHighlighted || item.canClaim) ? c.primary : c.border,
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
                      s.t('${m.days} дней подряд', '${m.days} days in a row'),
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(
                          '+${m.rewardXp} XP · ${m.rewardCrystals}',
                          style: TextStyle(
                            color: isHighlighted ? c.primary : c.textSecondary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.diamond_rounded,
                          size: 13,
                          color: Color(0xFF38BDF8),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (item.isClaimed)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: c.success.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_rounded, size: 15, color: c.success),
                      const SizedBox(width: 4),
                      Text(
                        s.t('Получено', 'Claimed'),
                        style: TextStyle(
                          color: c.success,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                )
              else if (item.canClaim)
                ElevatedButton(
                  onPressed: () => _claim(context, ref, m.days),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  child: Text(s.t('Забрать', 'Claim')),
                )
              else if (!isHighlighted)
                Icon(Icons.lock_outline_rounded, color: c.textMuted, size: 20),
            ],
          ),
          if (isHighlighted && !item.isClaimed) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  s.t(
                    '${item.currentStreak} / ${m.days} дн. ($pct%)',
                    '${item.currentStreak} / ${m.days} d ($pct%)',
                  ),
                  style: TextStyle(color: c.textSecondary, fontSize: 12),
                ),
                Text(
                  s.t('В процессе', 'In progress'),
                  style: TextStyle(
                    color: c.primary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: item.ratio,
                minHeight: 6,
                backgroundColor: c.surfaceElevated,
                valueColor: AlwaysStoppedAnimation<Color>(c.primary),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Внутренний экран «План недели»: норма тренировок (2–7), минуты (20–180),
/// цель месяца и умный тренер.
class WeeklyPlanScreen extends ConsumerWidget {
  const WeeklyPlanScreen({super.key});

  Future<void> _claimMonthly(BuildContext context, WidgetRef ref) async {
    HapticFeedback.mediumImpact();
    final res = await ref
        .read(streakProvider.notifier)
        .claimMonthlyGoalReward();
    if (res.xp == 0 && res.crystals == 0) return;
    if (!context.mounted) return;
    playSound('achievement');
    await showChestOpeningDialog(
      context,
      rarity: ChestRarity.legendary,
      gems: res.crystals,
      xpReward: res.xp,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final state = ref.watch(streakProvider);
    final notifier = ref.read(streakProvider.notifier);
    final hasProAccess = ref.watch(hasProAccessProvider);
    final config = state.goalConfig;
    final now = DateTime.now();

    final monthly = goal_logic.computeMonthlyProgress(
      state.sessions,
      config,
      now,
    );
    final adaptation = goal_logic.evaluateGoalAdaptation(
      state.sessions,
      config,
      now,
    );
    final leftMonth =
        (monthly.workoutsTarget - monthly.workoutsDone).clamp(0, 999);

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        title: Text(s.t('План недели', 'Weekly Plan')),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: c.border),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.t('Тренировок в неделю', 'Workouts per week'),
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var n = 2; n <= 7; n++)
                      _NumberCircleChip(
                        value: n,
                        selected: config.weeklyWorkoutsTarget == n,
                        onTap: () => notifier.updateGoalConfig(
                          config.copyWith(weeklyWorkoutsTarget: n),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      s.t(
                        'Минут активности в неделю',
                        'Active minutes per week',
                      ),
                      style: TextStyle(color: c.textSecondary, fontSize: 13.5),
                    ),
                    Text(
                      s.t(
                        '${config.weeklyMinutesTarget} мин',
                        '${config.weeklyMinutesTarget} min',
                      ),
                      style: TextStyle(
                        color: c.success,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: config.weeklyMinutesTarget.toDouble().clamp(20, 180),
                  min: 20,
                  max: 180,
                  divisions: 16,
                  activeColor: c.success,
                  onChanged: (v) => notifier.updateGoalConfig(
                    config.copyWith(weeklyMinutesTarget: v.round()),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          AppCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.t('Цель месяца', 'Monthly Goal'),
                        style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: c.surfaceElevated,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: c.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '+${monthly.rewardXp} XP · ${monthly.rewardCrystals}',
                            style: TextStyle(
                              color: c.textPrimary,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 3),
                          const Icon(
                            Icons.diamond_rounded,
                            size: 12,
                            color: Color(0xFF38BDF8),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  s.t(
                    '${monthly.workoutsDone} / ${monthly.workoutsTarget} трен.',
                    '${monthly.workoutsDone} / ${monthly.workoutsTarget} workouts',
                  ),
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: monthly.workoutsRatio,
                    minHeight: 7,
                    backgroundColor: c.surfaceElevated,
                    valueColor: AlwaysStoppedAnimation<Color>(c.success),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        monthly.isCompleted
                            ? s.t(
                                'Месячный план выполнен!',
                                'Monthly target completed!',
                              )
                            : s.t(
                                'Осталось $leftMonth трен. до конца месяца',
                                '$leftMonth workouts left this month',
                              ),
                        style: TextStyle(color: c.textSecondary, fontSize: 12.5),
                      ),
                    ),
                    if (monthly.canClaim)
                      ElevatedButton(
                        onPressed: () => _claimMonthly(context, ref),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: c.success,
                          minimumSize: const Size(0, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                        child: Text(s.t('Забрать', 'Claim')),
                      )
                    else if (monthly.isClaimed)
                      Text(
                        s.t('Получено', 'Claimed'),
                        style: TextStyle(
                          color: c.success,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),

          if (adaptation != null) ...[
            const SizedBox(height: 14),
            AppCard(
              padding: const EdgeInsets.all(16),
              borderColor: c.warning.withValues(alpha: 0.55),
              backgroundColor: c.warning.withValues(alpha: 0.08),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.bolt_rounded, color: c.warning, size: 20),
                      const SizedBox(width: 6),
                      Text(
                        s.t('Умный тренер', 'Smart Coach'),
                        style: TextStyle(
                          color: c.warning,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    s.isEn ? adaptation.bodyEn : adaptation.bodyRu,
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 13.5,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () {
                            if (adaptation.kind ==
                                    goal_logic.GoalAdaptationKind.increase &&
                                !hasProAccess) {
                              PaywallNavigator.open(
                                context,
                                ref,
                                trigger: PaywallTrigger.smartCoach,
                              );
                              return;
                            }
                            notifier.acceptGoalAdaptation(adaptation);
                          },
                          child: Text(
                            adaptation.kind ==
                                    goal_logic.GoalAdaptationKind.increase
                                ? s.t('Повысить', 'Raise')
                                : s.t('Снизить', 'Ease'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => notifier.dismissGoalAdaptation(),
                          child: Text(s.t('Оставить', 'Keep')),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ModePill extends StatelessWidget {
  final String label;
  final bool selected;
  final Color activeColor;
  final VoidCallback onTap;

  const _ModePill({
    required this.label,
    required this.selected,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? activeColor : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: selected ? Colors.white : c.textSecondary,
            fontSize: 14,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _NumberCircleChip extends StatelessWidget {
  final int value;
  final bool selected;
  final VoidCallback onTap;

  const _NumberCircleChip({
    required this.value,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected ? c.success : c.surfaceElevated,
          border: Border.all(
            color: selected ? c.success : c.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: Text(
          '$value',
          style: TextStyle(
            color: selected ? Colors.white : c.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _CompactGoalRing extends StatelessWidget {
  final double progress;
  final Color color;
  final String centerTop;
  final String centerBottom;
  final bool showFlameBadge;

  const _CompactGoalRing({
    required this.progress,
    required this.color,
    required this.centerTop,
    required this.centerBottom,
    this.showFlameBadge = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    return SizedBox(
      width: 76,
      height: 76,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: const Size(76, 76),
            painter: _CompactRingPainter(
              progress: progress,
              color: color,
              trackColor: isDark
                  ? Colors.white.withValues(alpha: 0.12)
                  : c.border,
              strokeWidth: 6.5,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                centerTop,
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  height: 1.0,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                centerBottom,
                style: TextStyle(
                  color: c.textSecondary,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          if (showFlameBadge)
            Positioned(
              right: 0,
              top: 2,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: c.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: c.surface, width: 2),
                ),
                child: const Icon(
                  Icons.local_fire_department_rounded,
                  color: Colors.white,
                  size: 13,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CompactRingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color trackColor;
  final double strokeWidth;

  _CompactRingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
    this.strokeWidth = 6.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );

    final p = progress.clamp(0.0, 1.0);
    if (p <= 0.001) return;

    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * p,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _CompactRingPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.trackColor != trackColor ||
      old.strokeWidth != strokeWidth;
}