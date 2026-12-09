import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../logic/goal_logic.dart' as goal_logic;
import '../models/daily_quest.dart';
import '../models/goal_config.dart';
import '../providers/streak_provider.dart';
import '../sound/sound_player.dart';
import '../theme/app_theme.dart';
import '../widgets/chest_opening_dialog.dart';

/// Вкладка «Цели» (Вариант 1):
/// - Переключатель режима «Ежедневный / Понедельный»
/// - Компактная карточка цели строго под выбранный режим (никакого смешивания)
/// - Блок «Квесты дня» с сундуками
class GoalsScreen extends ConsumerWidget {
  final bool showBackButton;

  const GoalsScreen({super.key, this.showBackButton = true});

  Color _rarityColor(ChestRarity? rarity, AppThemeColors c) {
    switch (rarity) {
      case ChestRarity.legendary:
        return const Color(0xFF38BDF8);
      case ChestRarity.epic:
        return c.warning;
      case ChestRarity.rare:
        return c.success;
      case ChestRarity.common:
        return const Color(0xFFCD7F32);
      case null:
        return c.primary;
    }
  }

  String _rarityLabel(ChestRarity? rarity, AppStrings s) {
    switch (rarity) {
      case ChestRarity.legendary:
        return s.t('Легендарный сундук', 'Legendary Chest');
      case ChestRarity.epic:
        return s.t('Золотой сундук', 'Gold Chest');
      case ChestRarity.rare:
        return s.t('Серебряный сундук', 'Silver Chest');
      case ChestRarity.common:
        return s.t('Бронзовый сундук', 'Bronze Chest');
      case null:
        return s.t('Случайный сундук', 'Mystery Chest');
    }
  }

  String _formatQuestTitle(DailyQuest quest, AppStrings s) {
    final raw = quest.localizedTitle(s);
    if (s.isEn) return raw;
    return raw.replaceAllMapped(
      RegExp(r'"([^"]+)"'),
      (m) => '«${m.group(1)}»',
    );
  }

  Future<void> _claimDailyMilestone(
    BuildContext context,
    WidgetRef ref,
    int milestoneDays,
  ) async {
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final state = ref.watch(streakProvider);
    final notifier = ref.read(streakProvider.notifier);
    final config = state.goalConfig;
    final isWeekly = state.isWeeklyStreak;
    final now = DateTime.now();

    final doneQuests = state.dailyQuests.where((q) => q.isCompleted).length;
    final totalQuests = state.dailyQuests.length;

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
                    onTap: () => notifier.updateGoalConfig(
                      config.copyWith(streakMode: StreakMode.daily),
                    ),
                  ),
                ),
                Expanded(
                  child: _ModePill(
                    label: s.t('Понедельный', 'Weekly'),
                    selected: isWeekly,
                    activeColor: c.success,
                    onTap: () => notifier.updateGoalConfig(
                      config.copyWith(streakMode: StreakMode.weekly),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 2. Компактная карточка цели строго под выбранный режим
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

          // 3. Секция «КВЕСТЫ ДНЯ»
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
              Text(
                '$doneQuests / $totalQuests',
                style: TextStyle(
                  color: c.primary,
                  fontSize: 13,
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
            for (final quest in state.dailyQuests) ...[
              _buildQuestCard(context, ref, quest, s, c),
              const SizedBox(height: 10),
            ],
        ],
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
    final active = goal_logic.activeDailyMilestone(streakCount, config);
    final m = active.milestone;

    return AppCard(
      onTap: onOpenAll,
      padding: const EdgeInsets.all(16),
      borderColor: active.canClaim ? c.primary : c.border,
      child: Row(
        children: [
          _CompactGoalRing(
            progress: active.ratio,
            color: c.primary,
            centerTop: '${active.currentStreak}',
            centerBottom: s.t('/ ${m.days} дн.', '/ ${m.days} d'),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.t(
                    'Цель: ${m.days} дней подряд',
                    'Goal: ${m.days}-day streak',
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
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
                                'Выполнено! +${m.rewardXp} XP · ${m.rewardCrystals}',
                                'Reached! +${m.rewardXp} XP · ${m.rewardCrystals}',
                              )
                            : s.t(
                                'Осталось ${active.daysLeft} дн. · +${m.rewardXp} XP · ${m.rewardCrystals}',
                                '${active.daysLeft} d left · +${m.rewardXp} XP · ${m.rewardCrystals}',
                              ),
                        style: TextStyle(color: c.textSecondary, fontSize: 12.5),
                      ),
                      const Icon(
                        Icons.diamond_rounded,
                        size: 13,
                        color: Color(0xFF38BDF8),
                      ),
                    ],
                  ),
                const SizedBox(height: 8),
                if (active.canClaim)
                  ElevatedButton(
                    onPressed: () => _claimDailyMilestone(context, ref, m.days),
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
                      Text(
                        s.t('Все вехи', 'All milestones'),
                        style: TextStyle(
                          color: c.primary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 3),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 14,
                        color: c.primary,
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

  Widget _buildWeeklySummaryCard(
    BuildContext context,
    WidgetRef ref,
    goal_logic.WeeklyGoalProgress weekly,
    DateTime now, {
    required VoidCallback onOpenSettings,
  }) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final todayIdx = (now.weekday - 1).clamp(0, 6);
    final dayLabels = s.isEn
        ? const ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su']
        : const ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

    return AppCard(
      onTap: onOpenSettings,
      padding: const EdgeInsets.all(16),
      borderColor: weekly.canClaim ? c.success : c.border,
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
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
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
                                  fontWeight: FontWeight.w600,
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
                                  ? c.primary.withValues(alpha: 0.12)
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
                        fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildQuestCard(
    BuildContext context,
    WidgetRef ref,
    DailyQuest quest,
    AppStrings s,
    AppThemeColors c,
  ) {
    final canClaim =
        quest.isCompleted &&
        !quest.isRewardClaimed &&
        quest.chestRarity != null;
    final chestColor = _rarityColor(quest.chestRarity, c);
    final isMystery = !quest.isCompleted && quest.chestRarity == null;

    return AppCard(
      padding: const EdgeInsets.all(14),
      borderColor: canClaim ? c.primary : c.border,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: (isMystery ? c.surfaceElevated : chestColor.withValues(alpha: 0.14)),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isMystery ? c.border : chestColor.withValues(alpha: 0.45),
              ),
            ),
            child: Icon(
              quest.isRewardClaimed
                  ? Icons.check_rounded
                  : (isMystery
                        ? Icons.card_giftcard_rounded
                        : Icons.inventory_2_rounded),
              color: quest.isRewardClaimed
                  ? c.success
                  : (isMystery ? c.primary : chestColor),
              size: 21,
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
                    color: c.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${_rarityLabel(quest.chestRarity, s)} · +${quest.xpReward} XP',
                  style: TextStyle(color: c.textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (canClaim)
            ElevatedButton(
              onPressed: () => _claimQuest(context, ref, quest),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              child: Text(
                s.t('Открыть', 'Open'),
                style: const TextStyle(fontSize: 13),
              ),
            )
          else if (quest.isRewardClaimed)
            Icon(Icons.check_circle_rounded, color: c.success, size: 22)
          else
            Icon(
              Icons.radio_button_unchecked_rounded,
              color: c.textMuted,
              size: 21,
            ),
        ],
      ),
    );
  }
}

/// Внутренний экран «Вехи ежедневного стрика» (7 / 14 / 30 / 60 дней подряд).
class DailyMilestonesScreen extends ConsumerWidget {
  const DailyMilestonesScreen({super.key});

  Future<void> _claim(
    BuildContext context,
    WidgetRef ref,
    int days,
  ) async {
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
                          onPressed: () =>
                              notifier.acceptGoalAdaptation(adaptation),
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

  const _CompactGoalRing({
    required this.progress,
    required this.color,
    required this.centerTop,
    required this.centerBottom,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    return SizedBox(
      width: 68,
      height: 68,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: const Size(68, 68),
            painter: _CompactRingPainter(
              progress: progress,
              color: color,
              trackColor: isDark
                  ? Colors.white.withValues(alpha: 0.12)
                  : c.border,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                centerTop,
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  height: 1.0,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                centerBottom,
                style: TextStyle(
                  color: c.textSecondary,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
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

  _CompactRingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 6.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - stroke) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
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
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _CompactRingPainter old) =>
      old.progress != progress || old.color != color || old.trackColor != trackColor;
}