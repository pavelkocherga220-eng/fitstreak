import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/store_config.dart';
import '../l10n/app_strings.dart';
import '../logic/streak_logic.dart' as logic;
import '../models/cosmetic_item.dart';
import '../providers/streak_provider.dart';
import '../services/ad_service.dart';
import '../services/paywall_navigator.dart';
import '../services/remote_config_service.dart';
import '../services/subscription_service.dart';
import '../theme/app_theme.dart';
import '../widgets/tactile_button.dart';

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
  bool _isBuying = false;

  Future<void> _runPurchase(Future<void> Function() action) async {
    if (_isBuying) return;
    setState(() => _isBuying = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _isBuying = false);
    }
  }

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
    final hasProAccess = ref.watch(hasProAccessProvider);
    final storeConfig = ref.watch(storeConfigProvider);
    final isRealPro =
        storeConfig.billingEnabled && ref.watch(subscriptionProvider).isPro;
    final freezeCap = isRealPro ? logic.maxProFreezes : logic.maxFreeFreezes;
    final atFreezeCap = state.streakFreezes >= freezeCap;
    final boostActive = state.isXpBoostActive(DateTime.now());
    final canRepair = notifier.canRepairStreak;
    final hasFreeProRepair = notifier.hasFreeProRepairAvailable();
    final adsLeft = notifier.remainingAdRewardsToday;
    final rc = RemoteConfigService.current;

    const iceSky = Color(0xFF38BDF8);

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        title: Text(s.t('Магазин', 'Shop')),
        actions: [
          Center(
            child: Container(
              margin: const EdgeInsets.only(right: 16),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                color: iceSky.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: iceSky.withValues(alpha: 0.35)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.diamond_rounded,
                    color: iceSky,
                    size: 15,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '${state.crystals}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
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
          _FreezeInventoryHeroCard(
            freezesCount: state.streakFreezes,
            freezeCap: freezeCap,
            isWeekly: state.isWeeklyStreak,
          ),
          const SizedBox(height: 14),
          if (canRepair) ...[
            _ShopItemCard(
              title: s.repairStreakTitle(
                state.lostStreakCount,
                isWeekly: state.isWeeklyStreak,
              ),
              description: hasFreeProRepair
                  ? s.t(
                      '1 бесплатная починка в месяц по подписке FitStreak Pro.',
                      '1 free monthly repair included with FitStreak Pro.',
                    )
                  : s.t(
                      'Верните прерванную серию в течение 48 часов.',
                      'Restore your lost streak within 48 hours.',
                    ),
              priceLabel: hasFreeProRepair
                  ? s.t('Бесплатно (Pro)', 'Free (Pro)')
                  : '${rc.streakRepairCost}',
              hideCrystalIcon: hasFreeProRepair,
              icon: Icons.restore_rounded,
              iconColor: c.primary,
              isBought: false,
              isBusy: _isBuying,
              onBuy: () => _runPurchase(() async {
                if (!hasFreeProRepair &&
                    state.crystals < rc.streakRepairCost &&
                    storeConfig.billingEnabled &&
                    !isRealPro) {
                  final opened = await PaywallNavigator.open(
                    context,
                    ref,
                    trigger: PaywallTrigger.streakRepairOffer,
                  );
                  if (opened || !context.mounted) return;
                }
                final ok = await notifier.repairStreak();
                if (!context.mounted) return;
                _showMessage(
                  context,
                  ok,
                  s.t('Стрик восстановлен!', 'Streak repaired!'),
                );
              }),
            ),
            const SizedBox(height: 12),
          ],
          _ShopItemCard(
            title: s.t('Заморозка стрика', 'Streak Freeze'),
            description: s.streakFreezeDesc(isWeekly: state.isWeeklyStreak),
            priceLabel: '${rc.freezePrice}',
            icon: Icons.shield_outlined,
            iconColor: const Color(0xFF38BDF8),
            isBought: atFreezeCap,
            boughtLabel: s.t('Лимит', 'Max'),
            isBusy: _isBuying,
            onBuy: () => _runPurchase(() async {
              final success = await notifier.buyItem('freeze');
              if (!context.mounted) return;
              _showMessage(
                context,
                success,
                s.t('Заморозка куплена', 'Streak Freeze purchased'),
              );
            }),
          ),
          const SizedBox(height: 12),
          _ShopItemCard(
            title: s.t('Двойной опыт (2x XP)', '2x XP Boost'),
            description: s.t(
              '2× XP на 30 минут для всех тренировок.',
              '2× XP for 30 minutes across workouts.',
            ),
            priceLabel: '${rc.xpBoostPrice}',
            icon: Icons.bolt_rounded,
            iconColor: c.warning,
            isBought: boostActive,
            boughtLabel: s.t('Активно', 'Active'),
            isBusy: _isBuying,
            onBuy: () => _runPurchase(() async {
              final success = await notifier.buyItem('xp_boost');
              if (!context.mounted) return;
              _showMessage(
                context,
                success,
                s.t('Буст 2x XP активирован', '2x XP Boost activated'),
              );
            }),
          ),
          if (!hasProAccess &&
              rc.rewardedAdsEnabled &&
              ref.watch(storeConfigProvider).adsSupported) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: c.border, width: 1),
                boxShadow: [
                  BoxShadow(
                    color: context.isDarkTheme
                        ? const Color(0xFF090B0E)
                        : const Color(0xFFD5DCE6),
                    offset: const Offset(0, 2.5),
                    blurRadius: 0,
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: iceSky.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: iceSky.withValues(alpha: 0.28),
                          ),
                        ),
                        child: const Icon(
                          Icons.play_circle_outline_rounded,
                          color: iceSky,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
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
                  Tactile3DButton(
                    height: 44,
                    lipHeight: 3,
                    borderRadius: 12,
                    color: adsLeft > 0 ? iceSky : c.surfaceElevated,
                    foregroundColor: adsLeft > 0
                        ? const Color(0xFF09131C)
                        : c.textMuted,
                    isLoading: _loadingAd,
                    onPressed: (adsLeft <= 0 || _loadingAd)
                        ? null
                        : _watchAdForCrystals,
                    icon: Icons.play_arrow_rounded,
                    label: adsLeft > 0
                        ? s.t(
                            'Смотреть (+${logic.rewardedAdCrystals})',
                            'Watch (+${logic.rewardedAdCrystals})',
                          )
                        : s.t(
                            'Лимит на сегодня исчерпан',
                            'Daily limit reached',
                          ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          Text(
            s.t('Оформление профиля', 'Profile Cosmetics'),
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: c.textSecondary,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 10),
          for (final item in kCosmeticItems) ...[
            Builder(
              builder: (_) {
                final owned = state.ownedCosmetics.contains(item.id);
                final equipped = item.slot == CosmeticSlot.frame
                    ? state.equippedFrameId == item.id
                    : state.equippedBadgeId == item.id;
                return _ShopItemCard(
                  title: item.title(s),
                  description: item.description(s),
                  priceLabel: owned
                      ? (equipped
                            ? s.t('Надето', 'Equipped')
                            : s.t('Надеть', 'Equip'))
                      : '${item.price}',
                  hideCrystalIcon: owned,
                  icon: item.icon,
                  iconColor: item.gradientColors.first,
                  isBought: false,
                  isBusy: _isBuying,
                  onBuy: owned
                      ? () => notifier.equipCosmetic(item.id)
                      : () => _runPurchase(() async {
                            final ok = await notifier.buyItem(item.id);
                            if (!context.mounted) return;
                            _showMessage(
                              context,
                              ok,
                              s.t(
                                '${item.title(s)} — куплено и надето',
                                '${item.title(s)} — unlocked & equipped',
                              ),
                            );
                          }),
                );
              },
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

class _FreezeInventoryHeroCard extends StatelessWidget {
  final int freezesCount;
  final int freezeCap;
  final bool isWeekly;

  const _FreezeInventoryHeroCard({
    required this.freezesCount,
    required this.freezeCap,
    required this.isWeekly,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    const iceSky = Color(0xFF38BDF8);
    final iceAccent = isDark ? iceSky : const Color(0xFF0369A1);
    final hasStock = freezesCount > 0;

    final statusText = hasStock
        ? (isWeekly
              ? s.t(
                  'Защита активна · сработает при пропуске недели',
                  'Shield ready · auto-protects a missed week',
                )
              : s.t(
                  'Защита активна · сработает при пропуске дня',
                  'Shield ready · auto-protects a missed day',
                ))
        : s.t(
            'Нет в запасе · купите ниже для защиты серии',
            'Empty stock · grab one below to stay protected',
          );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            iceSky.withValues(alpha: isDark ? 0.14 : 0.12),
            c.surface,
          ],
        ),
        border: Border.all(
          color: iceSky.withValues(alpha: hasStock ? 0.42 : 0.24),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: iceSky.withValues(alpha: hasStock ? 0.16 : 0.08),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: iceSky.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: iceSky.withValues(alpha: 0.35),
              ),
            ),
            child: Icon(
              Icons.ac_unit_rounded,
              color: iceAccent,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.t('Заморозки в запасе', 'Streak Freezes'),
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.1,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  statusText,
                  style: TextStyle(
                    color: c.textSecondary,
                    fontSize: 12,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: hasStock
                  ? iceSky.withValues(alpha: 0.18)
                  : c.surfaceElevated,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: hasStock ? iceSky.withValues(alpha: 0.45) : c.border,
              ),
            ),
            child: Text(
              '×$freezesCount / $freezeCap',
              style: TextStyle(
                color: hasStock ? iceAccent : c.textMuted,
                fontSize: 15,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShopItemCard extends StatelessWidget {
  final String title;
  final String description;
  final String priceLabel;
  final bool hideCrystalIcon;
  final IconData icon;
  final Color iconColor;
  final bool isBought;
  final bool isBusy;
  final String? boughtLabel;
  final VoidCallback onBuy;

  const _ShopItemCard({
    required this.title,
    required this.description,
    required this.priceLabel,
    this.hideCrystalIcon = false,
    required this.icon,
    required this.iconColor,
    required this.isBought,
    this.isBusy = false,
    this.boughtLabel,
    required this.onBuy,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border, width: 1),
        boxShadow: [
          BoxShadow(
            color: isDark ? const Color(0xFF090B0E) : const Color(0xFFD5DCE6),
            offset: const Offset(0, 2.5),
            blurRadius: 0,
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: iconColor.withValues(alpha: 0.28)),
            ),
            child: Icon(icon, color: iconColor, size: 20),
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
          _TactilePriceButton(
            priceLabel: priceLabel,
            hideCrystalIcon: hideCrystalIcon,
            isBought: isBought,
            isBusy: isBusy,
            boughtLabel: boughtLabel,
            onPressed: onBuy,
          ),
        ],
      ),
    );
  }
}

class _TactilePriceButton extends StatefulWidget {
  final String priceLabel;
  final bool hideCrystalIcon;
  final bool isBought;
  final bool isBusy;
  final String? boughtLabel;
  final VoidCallback onPressed;

  const _TactilePriceButton({
    required this.priceLabel,
    this.hideCrystalIcon = false,
    required this.isBought,
    this.isBusy = false,
    this.boughtLabel,
    required this.onPressed,
  });

  @override
  State<_TactilePriceButton> createState() => _TactilePriceButtonState();
}

class _TactilePriceButtonState extends State<_TactilePriceButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final enabled = !widget.isBought && !widget.isBusy;
    final faceColor = enabled ? c.primary : c.surfaceElevated;
    final lipColor = enabled
        ? Tactile3DButton.darkenLip(c.primary)
        : c.border;
    final fgColor = enabled ? Colors.white : c.textMuted;
    const lip = 3.0;
    const height = 38.0;
    final isDown = _pressed && enabled;

    final content = widget.isBought
        ? Text(
            widget.boughtLabel ?? 'OK',
            style: TextStyle(
              color: fgColor,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!widget.hideCrystalIcon) ...[
                const Icon(
                  Icons.diamond_rounded,
                  size: 13,
                  color: Colors.white,
                ),
                const SizedBox(width: 4),
              ],
              Text(
                widget.priceLabel,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          );

    return Semantics(
      button: true,
      enabled: enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled
            ? (_) {
                HapticFeedback.lightImpact();
                setState(() => _pressed = true);
              }
            : null,
        onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
        onTap: enabled ? widget.onPressed : null,
        child: SizedBox(
          height: height + lip,
          child: AnimatedPadding(
            duration: const Duration(milliseconds: 70),
            curve: Curves.easeOut,
            padding: EdgeInsets.only(
              top: isDown ? lip : 0,
              bottom: isDown ? 0 : lip,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 78, minHeight: height),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: faceColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: enabled
                        ? Colors.white.withValues(alpha: 0.16)
                        : c.border,
                    width: 1,
                  ),
                  boxShadow: [
                    if (!isDown)
                      BoxShadow(
                        color: lipColor,
                        offset: const Offset(0, lip),
                        blurRadius: 0,
                      ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Center(widthFactor: 1, child: content),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
