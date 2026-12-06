import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../models/daily_quest.dart';
import '../providers/streak_provider.dart';
import '../sound/sound_player.dart';
import '../theme/app_theme.dart';
import '../widgets/chest_opening_dialog.dart';

/// Экран ежедневных квестов в стиле FitStreak (Dark/Light, 0 эмодзи).
class QuestsScreen extends ConsumerWidget {
  const QuestsScreen({super.key});

  String _timeLeftToday(AppStrings s) {
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final diff = tomorrow.difference(now);
    final hours = diff.inHours;
    final mins = diff.inMinutes % 60;
    return s.t('$hoursч $minsм', '${hours}h ${mins}m left');
  }

  Color _rarityColor(ChestRarity? rarity, AppThemeColors c) {
    switch (rarity) {
      case ChestRarity.legendary:
        return const Color(0xFF38BDF8);
      case ChestRarity.epic:
        return c.warning;
      case ChestRarity.rare:
        return c.success;
      case ChestRarity.common:
      case null:
        return const Color(0xFFCD7F32);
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
      case null:
        return s.t('Бронзовый сундук', 'Bronze Chest');
    }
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

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        title: Text(s.t('Ежедневные квесты', 'Daily Quests')),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.schedule_rounded, size: 15, color: c.textMuted),
                const SizedBox(width: 4),
                Text(
                  _timeLeftToday(s),
                  style: TextStyle(
                    color: c.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: c.border),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          if (state.dailyQuests.isEmpty)
            AppCard(
              padding: const EdgeInsets.all(24),
              child: Text(
                s.t(
                  'Новые квесты появятся завтра.',
                  'New quests will appear tomorrow.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(color: c.textSecondary, fontSize: 14),
              ),
            )
          else
            for (final quest in state.dailyQuests) ...[
              _buildQuestCard(context, ref, quest, s, c),
              const SizedBox(height: 12),
            ],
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
    final progress = quest.isCompleted ? 1.0 : 0.0;

    return AppCard(
      padding: const EdgeInsets.all(16),
      borderColor: canClaim ? c.primary : c.border,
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
                      quest.title,
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_rarityLabel(quest.chestRarity, s)} · +${quest.xpReward} XP',
                      style: TextStyle(color: c.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: chestColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: chestColor.withValues(alpha: 0.45)),
                ),
                child: Icon(
                  quest.isRewardClaimed
                      ? Icons.check_rounded
                      : Icons.inventory_2_rounded,
                  color: quest.isRewardClaimed ? c.success : chestColor,
                  size: 22,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: c.surfaceElevated,
              valueColor: AlwaysStoppedAnimation<Color>(
                quest.isCompleted ? c.success : c.primary,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                quest.isCompleted
                    ? s.t('Выполнено', 'Completed')
                    : s.t('В процессе', 'In progress'),
                style: TextStyle(
                  color: quest.isCompleted ? c.success : c.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (quest.isRewardClaimed)
                Text(
                  s.t('Награда получена', 'Claimed'),
                  style: TextStyle(
                    color: c.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          if (canClaim) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _claimQuest(context, ref, quest),
                icon: const Icon(Icons.card_giftcard_rounded, size: 18),
                label: Text(s.t('Открыть сундук', 'Claim Reward')),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
