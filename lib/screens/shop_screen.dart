import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/store_config.dart';
import '../l10n/app_strings.dart';
import '../logic/streak_logic.dart' as logic;
import '../providers/streak_provider.dart';
import '../services/ad_service.dart';
import '../services/remote_config_service.dart';
import '../services/subscription_service.dart';
import '../theme/app_theme.dart';

class ShopScreen extends ConsumerStatefulWidget {
  final Color primaryColor;
  final Color secondaryColor;

  const ShopScreen({
    super.key,
    required this.primaryColor,
    required this.secondaryColor,
  });

  @override
  ConsumerState<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends ConsumerState<ShopScreen> {
  bool _loadingAd = false;

  Future<void> _watchAdForCrystals() async {
    if (_loadingAd) return;
    setState(() => _loadingAd = true);
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final streakNotifier = ref.read(streakProvider.notifier);
    try {
      final earned = await AdService.showRewardedAd();
      // Claim reward even if user navigated away while the ad was playing.
      final credited = earned ? await streakNotifier.claimAdReward() : false;
      if (!mounted) return;
      if (earned) {
        if (credited) {
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                s.t(
                  '+${logic.rewardedAdCrystals} кристаллов начислено',
                  '+${logic.rewardedAdCrystals} crystals credited',
                ),
              ),
            ),
          );
        }
      } else {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              s.t(
                'Видео недоступно или просмотр не завершён.',
                'Video unavailable or not completed.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingAd = false);
    }
  }

  void _showMessage(BuildContext context, bool success, String successMsg) {
    final s = AppStrings.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? successMsg
              : s.t('Недостаточно кристаллов', 'Not enough crystals'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final state = ref.watch(streakProvider);
    final notifier = ref.read(streakProvider.notifier);
    final isPro = ref.watch(subscriptionProvider).isPro;
    final canRepair = notifier.canRepairStreak;
    final adsLeft = notifier.remainingAdRewardsToday;
    final rc = RemoteConfigService.current;

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        title: Text(s.t('Магазин', 'Shop')),
        actions: [
          Center(
            child: Container(
              margin: const EdgeInsets.only(right: 16),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(AppRadius.badge),
                border: Border.all(color: c.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.diamond_rounded,
                    color: Color(0xFF38BDF8),
                    size: 16,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${state.crystals}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: c.textPrimary,
                    ),
                  ),
                ],
              ),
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
          if (canRepair) ...[
            _ShopItemCard(
              title: s.repairStreakTitle(
                state.lostStreakCount,
                isWeekly: state.isWeeklyStreak,
              ),
              description: s.t(
                'Верните прерванную серию в течение 48 часов.',
                'Restore your lost streak within 48 hours.',
              ),
              priceLabel: '${rc.streakRepairCost}',
              icon: Icons.restore_rounded,
              iconColor: c.primary,
              isBought: false,
              onBuy: () async {
                final ok = await notifier.repairStreak();
                if (!context.mounted) return;
                _showMessage(
                  context,
                  ok,
                  s.t('Стрик восстановлен!', 'Streak repaired!'),
                );
              },
            ),
            const SizedBox(height: 12),
          ],
          _ShopItemCard(
            title: s.t('Заморозка стрика', 'Streak Freeze'),
            description: s.streakFreezeDesc(isWeekly: state.isWeeklyStreak),
            priceLabel: '${rc.freezePrice}',
            icon: Icons.shield_outlined,
            iconColor: const Color(0xFF38BDF8),
            isBought: false,
            onBuy: () async {
              final success = await notifier.buyItem('freeze');
              if (!context.mounted) return;
              _showMessage(
                context,
                success,
                s.t('Заморозка куплена', 'Streak Freeze purchased'),
              );
            },
          ),
          const SizedBox(height: 12),
          _ShopItemCard(
            title: s.t('Двойной опыт (2x XP)', '2x XP Boost'),
            description: s.t(
              'Следующая тренировка принесёт в 2 раза больше XP.',
              'Double XP for your next workout.',
            ),
            priceLabel: '${rc.xpBoostPrice}',
            icon: Icons.bolt_rounded,
            iconColor: c.warning,
            isBought: state.hasXpBoost,
            boughtLabel: s.t('Активно', 'Active'),
            onBuy: () async {
              final success = await notifier.buyItem('xp_boost');
              if (!context.mounted) return;
              _showMessage(
                context,
                success,
                s.t('Буст 2x XP активирован', '2x XP Boost activated'),
              );
            },
          ),
          if (!isPro && rc.rewardedAdsEnabled && StoreConfig.adsSupported) ...[
            const SizedBox(height: 12),
            AppCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: const Color(0xFF38BDF8)
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: const Icon(
                          Icons.play_circle_outline_rounded,
                          color: Color(0xFF38BDF8),
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.t('Бесплатные кристаллы', 'Free Crystals'),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: c.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              s.t(
                                'Короткое видео · +${logic.rewardedAdCrystals} (осталось сегодня: $adsLeft)',
                                'Short video · +${logic.rewardedAdCrystals} (left today: $adsLeft)',
                              ),
                              style: TextStyle(
                                fontSize: 12,
                                color: c.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: (adsLeft <= 0 || _loadingAd)
                          ? null
                          : _watchAdForCrystals,
                      child: _loadingAd
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              adsLeft > 0
                                  ? s.t(
                                      'Смотреть (+${logic.rewardedAdCrystals})',
                                      'Watch (+${logic.rewardedAdCrystals})',
                                    )
                                  : s.t(
                                      'Лимит на сегодня исчерпан',
                                      'Daily limit reached',
                                    ),
                            ),
                    ),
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

class _ShopItemCard extends StatelessWidget {
  final String title;
  final String description;
  final String priceLabel;
  final IconData icon;
  final Color iconColor;
  final bool isBought;
  final String? boughtLabel;
  final VoidCallback onBuy;

  const _ShopItemCard({
    required this.title,
    required this.description,
    required this.priceLabel,
    required this.icon,
    required this.iconColor,
    required this.isBought,
    this.boughtLabel,
    required this.onBuy,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: iconColor, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 12,
                    color: c.textSecondary,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          ElevatedButton(
            onPressed: isBought ? null : onBuy,
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(74, 40),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              backgroundColor: isBought ? c.surfaceElevated : c.primary,
              foregroundColor: isBought ? c.textMuted : Colors.white,
            ),
            child: isBought
                ? Text(
                    boughtLabel ?? 'OK',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.diamond_rounded, size: 13),
                      const SizedBox(width: 4),
                      Text(
                        priceLabel,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
