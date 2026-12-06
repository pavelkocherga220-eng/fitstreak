import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logic/streak_logic.dart' as logic;
import '../providers/streak_provider.dart';
import '../services/ad_service.dart';
import '../services/subscription_service.dart';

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
    final messenger = ScaffoldMessenger.of(context);
    try {
      final earned = await AdService.showRewardedAd();
      if (!mounted) return;
      if (earned) {
        final credited =
            await ref.read(streakProvider.notifier).claimAdReward();
        if (credited) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text('+${logic.rewardedAdCrystals} 💎 начислено!'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Видео недоступно или просмотр не завершён.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingAd = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(streakProvider);
    final notifier = ref.read(streakProvider.notifier);
    final isPro = ref.watch(subscriptionProvider).isPro;
    final canRepair = notifier.canRepairStreak;
    final adsLeft = notifier.remainingAdRewardsToday;

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        title: const Text('🛒 Магазин'),
        centerTitle: true,
        backgroundColor: const Color(0xFF1E1E1E),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Row(
                children: [
                  const Icon(Icons.diamond, color: Colors.cyanAccent, size: 20),
                  const SizedBox(width: 4),
                  Text(
                    '${state.crystals}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                      color: Colors.cyanAccent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if (canRepair) ...[
            _buildShopItem(
              context: context,
              title: 'Восстановить стрик (${state.lostStreakCount} дн.) 🔥',
              description:
                  'Верните сгоревший стрик в течение 48 часов и продолжите серию без потерь.',
              price: logic.streakRepairCost,
              icon: Icons.restore,
              color: Colors.deepOrangeAccent,
              isBought: false,
              onBuy: () async {
                final ok = await notifier.repairStreak();
                if (!context.mounted) return;
                _showMessage(context, ok, 'Стрик восстановлен! 🔥');
              },
            ),
            const SizedBox(height: 16),
          ],
          _buildShopItem(
            context: context,
            title: 'Заморозка стрика 🛡️',
            description:
                'Спасает твой стрик, если ты пропустишь один день тренировок.',
            price: 100,
            icon: Icons.ac_unit,
            color: Colors.lightBlueAccent,
            isBought: false,
            onBuy: () async {
              final success = await notifier.buyItem('freeze');
              if (!context.mounted) return;
              _showMessage(context, success, 'Заморозка куплена!');
            },
          ),
          const SizedBox(height: 16),
          _buildShopItem(
            context: context,
            title: 'Двойной опыт (одна тренировка) ⚡',
            description:
                'Следующая тренировка принесёт в 2 раза больше XP.',
            price: 150,
            icon: Icons.flash_on,
            color: Colors.amberAccent,
            isBought: state.hasXpBoost,
            onBuy: () async {
              final success = await notifier.buyItem('xp_boost');
              if (!context.mounted) return;
              _showMessage(context, success, 'Буст активирован!');
            },
          ),
          if (!isPro) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1E1E1E),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.cyanAccent.withValues(alpha: 0.4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.cyanAccent.withValues(alpha: 0.18),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.play_circle_outline,
                          color: Colors.cyanAccent,
                          size: 28,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Бесплатные кристаллы 💎',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Посмотрите короткое видео и получите +${logic.rewardedAdCrystals} 💎 (осталось сегодня: $adsLeft)',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.white54,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.cyanAccent,
                        side: const BorderSide(color: Colors.cyanAccent),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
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
                                  ? 'Посмотреть видео → +${logic.rewardedAdCrystals} 💎'
                                  : 'Лимит на сегодня исчерпан',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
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

  void _showMessage(BuildContext context, bool success, String successMsg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(success ? successMsg : 'Недостаточно кристаллов!'),
        backgroundColor: success ? Colors.green : Colors.redAccent,
      ),
    );
  }

  Widget _buildShopItem({
    required BuildContext context,
    required String title,
    required String description,
    required int price,
    required IconData icon,
    required Color color,
    required bool isBought,
    required VoidCallback onBuy,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey[850]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 28),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.white54,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: isBought ? Colors.grey[800] : widget.primaryColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: isBought ? null : onBuy,
              child: Text(
                isBought ? 'Уже активно' : 'Купить за $price 💎',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
