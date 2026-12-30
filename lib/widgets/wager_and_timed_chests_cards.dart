import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_strings.dart';
import '../logic/wager_and_timed_chests_logic.dart';
import '../models/goal_config.dart';
import '../models/streak_state.dart';
import '../models/streak_wager.dart';
import '../theme/app_theme.dart';

/// Карточка **Пари на стрик**: старт ставки за 100 Кристаллов, предупреждение о заморозке,
/// отслеживание прогресса, получение 200 Кристаллов или статус провала.
class StreakWagerCard extends StatelessWidget {
  final StreakState state;
  final VoidCallback onStartWager;
  final VoidCallback onClaimWager;
  final VoidCallback onDismissFailed;

  const StreakWagerCard({
    super.key,
    required this.state,
    required this.onStartWager,
    required this.onClaimWager,
    required this.onDismissFailed,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final wager = state.activeWager;
    final isWeeklyMode = state.goalConfig.streakMode == StreakMode.weekly;

    if (wager == null) {
      return _buildOfferCard(
        context,
        s: s,
        c: c,
        isWeeklyMode: isWeeklyMode,
        canAfford: state.crystals >= wagerCostCrystals,
        isRetry: false,
      );
    }

    if (wager.canClaim) {
      return AppCard(
        padding: const EdgeInsets.all(16),
        borderColor: c.success,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.emoji_events_rounded, color: c.success, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.t('Пари на стрик выиграно!', 'Streak Wager Won!'),
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              wager.mode == StreakMode.weekly
                  ? s.t(
                      'Вы закрыли ${wager.targetCount} недели Недельного челленджа подряд.',
                      'You completed ${wager.targetCount} consecutive Weekly Challenge weeks.',
                    )
                  : s.t(
                      'Вы держали ритм ${wager.targetCount} дней подряд без единого пропуска.',
                      'You trained ${wager.targetCount} consecutive days without a miss.',
                    ),
              style: TextStyle(color: c.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                key: const Key('wager_claim_btn'),
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  onClaimWager();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: c.success,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 44),
                ),
                icon: const Icon(Icons.diamond_rounded, size: 18),
                label: Text(
                  s.t(
                    'Забрать ${wager.rewardCrystals} Кристаллов',
                    'Claim ${wager.rewardCrystals} Crystals',
                  ),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (wager.isFailed) {
      final isFreeze = wager.failureReason == WagerFailureReason.freezeTriggered;
      return AppCard(
        padding: const EdgeInsets.all(16),
        borderColor: c.danger.withValues(alpha: 0.6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isFreeze
                      ? Icons.ac_unit_rounded
                      : Icons.heart_broken_rounded,
                  color: c.danger,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.t('Пари на стрик сгорело', 'Streak Wager Burned'),
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                TextButton(
                  key: const Key('wager_dismiss_btn'),
                  onPressed: onDismissFailed,
                  child: Text(s.t('Скрыть', 'Dismiss')),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              isFreeze
                  ? s.t(
                      'Заморозка стрика спасла вашу серию, но пари сгорело без возврата ставки.',
                      'Streak Freeze saved your streak, but burned the wager with no refund.',
                    )
                  : s.t(
                      'Серия прервалась — ставка $wagerCostCrystals Кристаллов не возвращается.',
                      'Your streak broke — the $wagerCostCrystals Crystals stake is not refunded.',
                    ),
              style: TextStyle(color: c.textSecondary, fontSize: 13),
            ),
            if (state.crystals >= wagerCostCrystals) ...[
              const SizedBox(height: 12),
              _buildFreezeWarningBanner(s: s, c: c),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  key: const Key('wager_start_btn'),
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    onStartWager();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.primary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 44),
                  ),
                  icon: const Icon(Icons.diamond_rounded, size: 17),
                  label: Text(
                    s.t(
                      'Новое пари · $wagerCostCrystals',
                      'New Wager · $wagerCostCrystals',
                    ),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    // Активное пари
    final unitLabel = wager.mode == StreakMode.weekly
        ? s.t('нед.', 'wk')
        : s.t('дн.', 'd');

    return AppCard(
      padding: const EdgeInsets.all(16),
      borderColor: c.warning.withValues(alpha: 0.7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.local_fire_department_rounded,
                color: c.warning,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.t('Пари на стрик активно', 'Streak Wager Active'),
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: c.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${wager.rewardCrystals}',
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 3),
                    const Icon(
                      Icons.diamond_rounded,
                      size: 12,
                      color: AppColors.sky,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: wager.ratio,
              minHeight: 7,
              backgroundColor: c.surfaceElevated,
              valueColor: AlwaysStoppedAnimation<Color>(c.warning),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${wager.progressCount} / ${wager.targetCount} $unitLabel',
            style: TextStyle(
              color: c.textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 10),
          _buildFreezeWarningBanner(s: s, c: c),
        ],
      ),
    );
  }

  Widget _buildOfferCard(
    BuildContext context, {
    required AppStrings s,
    required AppThemeColors c,
    required bool isWeeklyMode,
    required bool canAfford,
    required bool isRetry,
  }) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.local_fire_department_rounded,
                color: c.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.t('Пари на стрик', 'Streak Wager'),
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$wagerCostCrystals -> $wagerRewardCrystals',
                    style: TextStyle(
                      color: c.textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 3),
                  const Icon(
                    Icons.diamond_rounded,
                    size: 13,
                    color: AppColors.sky,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            isWeeklyMode
                ? s.t(
                    'Закройте $wagerWeeklyTargetWeeks недели Недельного челленджа подряд и удвойте ставку до $wagerRewardCrystals Кристаллов.',
                    'Complete $wagerWeeklyTargetWeeks consecutive Weekly Challenge weeks to double your stake to $wagerRewardCrystals Crystals.',
                  )
                : s.t(
                    'Занимайтесь $wagerDailyTargetDays дней подряд и удвойте ставку до $wagerRewardCrystals Кристаллов.',
                    'Train $wagerDailyTargetDays consecutive days to double your stake to $wagerRewardCrystals Crystals.',
                  ),
            style: TextStyle(color: c.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 10),
          _buildFreezeWarningBanner(s: s, c: c),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              key: const Key('wager_start_btn'),
              onPressed: canAfford
                  ? () {
                      HapticFeedback.mediumImpact();
                      onStartWager();
                    }
                  : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: c.primary,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 44),
              ),
              icon: const Icon(Icons.diamond_rounded, size: 17),
              label: Text(
                canAfford
                    ? s.t(
                        'Поставить $wagerCostCrystals Кристаллов',
                        'Stake $wagerCostCrystals Crystals',
                      )
                    : s.t(
                        'Нужно $wagerCostCrystals Кристаллов',
                        'Need $wagerCostCrystals Crystals',
                      ),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFreezeWarningBanner({
    required AppStrings s,
    required AppThemeColors c,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: c.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.warning.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, size: 16, color: c.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              s.t(
                'Заморозка стрика спасёт серию, но сожжёт пари без возврата ставки.',
                'Streak Freeze saves your streak, but burns the wager with no refund.',
              ),
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Карточка **Сундуков утра и вечера** (Early Bird / Night Owl) на буст 2x XP на 15 мин.
class TimedChestsCard extends StatelessWidget {
  final StreakState state;
  final DateTime now;
  final ValueChanged<TimedChestKind> onClaimChest;

  const TimedChestsCard({
    super.key,
    required this.state,
    required this.now,
    required this.onClaimChest,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final hasAnyOpen = hasOpenTimedChest(state, now);

    return AppCard(
      padding: const EdgeInsets.all(16),
      borderColor: hasAnyOpen ? c.primary : c.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.bolt_rounded, color: c.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.t(
                    'Сундуки утра и вечера',
                    'Early Bird & Night Owl Chests',
                  ),
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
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
                  color: c.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.border),
                ),
                child: Text(
                  s.t('2x XP · 15м', '2x XP · 15m'),
                  style: TextStyle(
                    color: c.textSecondary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _TimedChestSlot(
            kind: TimedChestKind.earlyBird,
            chest: state.earlyBirdChest,
            now: now,
            buttonKey: const Key('claim_early_bird_chest_btn'),
            onClaim: () => onClaimChest(TimedChestKind.earlyBird),
          ),
          const SizedBox(height: 10),
          _TimedChestSlot(
            kind: TimedChestKind.nightOwl,
            chest: state.nightOwlChest,
            now: now,
            buttonKey: const Key('claim_night_owl_chest_btn'),
            onClaim: () => onClaimChest(TimedChestKind.nightOwl),
          ),
        ],
      ),
    );
  }
}

class _TimedChestSlot extends StatelessWidget {
  final TimedChestKind kind;
  final TimedChest? chest;
  final DateTime now;
  final Key buttonKey;
  final VoidCallback onClaim;

  const _TimedChestSlot({
    required this.kind,
    required this.chest,
    required this.now,
    required this.buttonKey,
    required this.onClaim,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final isMorning = kind == TimedChestKind.earlyBird;

    final title = isMorning
        ? s.t('Утренний сундук (06:00–12:00)', 'Early Bird Chest (06:00–12:00)')
        : s.t('Вечерний сундук (18:00–23:59)', 'Night Owl Chest (18:00–23:59)');

    final icon = isMorning
        ? Icons.wb_sunny_outlined
        : Icons.nightlight_outlined;

    final availability = chest?.availabilityAt(now);
    final String statusText;
    final Color statusColor;

    switch (availability) {
      case null:
        statusText = isMorning
            ? s.t(
                'Занимайтесь вечером (18:00–23:59), чтобы открыть завтра утром',
                'Train 18:00–23:59 to unlock for tomorrow morning',
              )
            : s.t(
                'Занимайтесь утром (06:00–12:00), чтобы открыть вечером',
                'Train 06:00–12:00 to unlock for tonight',
              );
        statusColor = c.textSecondary;
      case TimedChestAvailability.upcoming:
        statusText = isMorning
            ? s.t(
                'Разблокирован — откроется утром в 06:00–12:00',
                'Unlocked — opens tomorrow 06:00–12:00',
              )
            : s.t(
                'Разблокирован — откроется сегодня в 18:00–23:59',
                'Unlocked — opens tonight 18:00–23:59',
              );
        statusColor = c.warning;
      case TimedChestAvailability.open:
        statusText = s.t(
          'Окно открыто! Заберите буст 2x XP на 15 мин.',
          'Window open! Claim 2x XP boost for 15 min.',
        );
        statusColor = c.success;
      case TimedChestAvailability.claimed:
        statusText = s.t(
          'Получен — буст 2x XP на 15 мин выдан',
          'Claimed — 15m 2x XP boost granted',
        );
        statusColor = c.textSecondary;
      case TimedChestAvailability.expired:
        statusText = s.t(
          'Окно сундука истекло',
          'Chest window expired',
        );
        statusColor = c.textMuted;
    }

    final isOpen = availability == TimedChestAvailability.open;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isOpen ? c.success : c.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                icon,
                size: 18,
                color: isOpen ? c.success : c.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      statusText,
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 12,
                        fontWeight: isOpen ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (isOpen) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                key: buttonKey,
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  onClaim();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: c.success,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 40),
                ),
                icon: const Icon(Icons.bolt_rounded, size: 17),
                label: Text(
                  s.t('Открыть · 2x XP (15м)', 'Open · 2x XP (15m)'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
