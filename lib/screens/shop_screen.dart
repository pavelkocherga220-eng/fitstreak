import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/store_config.dart';
import '../l10n/app_strings.dart';
import '../logic/mascot_phrases.dart';
import '../logic/streak_logic.dart' as logic;
import '../logic/streak_society_logic.dart' as streak_society_logic;
import '../models/cosmetic_item.dart';
import '../models/streak_state.dart';
import '../providers/streak_provider.dart';
import '../services/ad_service.dart';
import '../services/avatar_service.dart';
import '../services/icon_skin_service.dart';
import '../services/paywall_navigator.dart';
import '../services/remote_config_service.dart';
import '../services/subscription_service.dart';
import '../theme/app_theme.dart';
import '../widgets/cosmetic_backgrounds.dart';
import '../widgets/icon_skin_picker_sheet.dart';
import '../widgets/mascot_companion.dart';
import '../widgets/tactile_button.dart';

class ShopScreen extends ConsumerStatefulWidget {
  final Color primaryColor;
  final Color secondaryColor;
  final int initialTabIndex;

  const ShopScreen({
    super.key,
    required this.primaryColor,
    required this.secondaryColor,
    this.initialTabIndex = 0,
  });

  @override
  ConsumerState<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends ConsumerState<ShopScreen> {
  bool _loadingAd = false;
  bool _isBuying = false;
  bool _isSwitchingIconSkin = false;
  IconSkin _activeIconSkin = IconSkin.classic;
  late int _tabIndex;
  CosmeticSlot? _selectedSlotFilter;
  String? _previewItemId;

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialTabIndex.clamp(0, 2);
    _loadActiveIconSkin();
  }

  Future<void> _loadActiveIconSkin() async {
    if (!ref.read(storeConfigProvider).iconSkinsSupported) return;
    final active = await ref.read(iconSkinServiceProvider).getActiveSkin();
    if (!mounted) return;
    setState(() => _activeIconSkin = active);
  }

  Future<void> _applyOwnedIconSkin(CosmeticItem item) async {
    if (_isSwitchingIconSkin) return;
    if (!ref.read(storeConfigProvider).iconSkinsSupported) return;
    final skin = IconSkin.fromId(item.iconSkinId);
    if (skin == _activeIconSkin) return;

    final confirmed = await showIconSkinConfirmDialog(context, skin);
    if (confirmed != true || !mounted || _isSwitchingIconSkin) return;

    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final service = ref.read(iconSkinServiceProvider);

    setState(() => _isSwitchingIconSkin = true);
    try {
      final applied = await service.setActiveSkin(skin);
      if (!mounted) return;
      setState(() => _activeIconSkin = applied);
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            s.t(
              'Иконка «${applied.localizedTitle(s)}» выбрана. Лаунчер обновит ярлык.',
              'Icon "${applied.localizedTitle(s)}" selected. Your launcher will refresh the shortcut.',
            ),
          ),
        ),
      );
    } on PlatformException {
      if (!mounted) return;
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            s.t(
              'Не удалось обновить иконку. Попробуйте ещё раз.',
              'Could not update the app icon. Please try again.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSwitchingIconSkin = false);
    }
  }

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

  bool _isItemEquipped(
    StreakState state,
    CosmeticItem item, {
    required bool hasProAccess,
  }) {
    switch (item.slot) {
      case CosmeticSlot.frame:
        return state.equippedFrameId == item.id;
      case CosmeticSlot.badge:
        return state.equippedBadgeId == item.id;
      case CosmeticSlot.accentTheme:
        final active = resolveEffectiveAccentThemeId(
          state,
          hasProAccess: hasProAccess,
        );
        return active == item.id;
      case CosmeticSlot.profileBackground:
        return state.equippedProfileBgId == item.id;
      case CosmeticSlot.victoryBackground:
        return state.equippedVictoryBgId == item.id;
      case CosmeticSlot.mascotLook:
        return state.equippedMascotLookId == item.id;
      case CosmeticSlot.iconSkin:
        return item.iconSkinId != null && _activeIconSkin.id == item.iconSkinId;
    }
  }

  bool _isItemUnlocked(
    StreakState state,
    CosmeticItem item,
    bool hasProAccess,
  ) {
    if (item.isFreeDefault) return true;
    if (item.isProExclusive) return hasProAccess;
    if (item.isRewardOnly) {
      if (item.id == streak_society_logic.kStreakSocietyFrameId) {
        return state.streakSocietyUnlocked ||
            state.ownedCosmetics.contains(item.id);
      }
      if (item.slot == CosmeticSlot.iconSkin && item.iconSkinId != null) {
        return state.streakSocietyUnlocked ||
            state.ownedCosmetics.contains(item.id) ||
            state.ownedIconSkinIds.contains(item.iconSkinId);
      }
      return state.ownedCosmetics.contains(item.id);
    }
    if (item.slot == CosmeticSlot.iconSkin && item.iconSkinId != null) {
      return state.ownedCosmetics.contains(item.id) ||
          state.ownedIconSkinIds.contains(item.iconSkinId);
    }
    return state.ownedCosmetics.contains(item.id);
  }

  CosmeticItem _resolvePreviewItem(List<CosmeticItem> items) {
    final id = _previewItemId;
    if (id != null) {
      for (final item in items) {
        if (item.id == id) return item;
      }
    }
    return items.first;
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
    final boostActive = state.isXpBoostActive(clock.now());
    final canRepair = notifier.canRepairStreak;
    final hasFreeProRepair = notifier.hasFreeProRepairAvailable();
    final adsLeft = notifier.remainingAdRewardsToday;
    final rc = RemoteConfigService.current;
    final avatarRecord = ref.watch(userAvatarProvider);

    final visibleCosmetics = visibleShopCosmetics(
      includeIconSkins: storeConfig.iconSkinsSupported,
    );
    final wardrobeCatalog = visibleShopCosmetics(
      includeIconSkins: storeConfig.iconSkinsSupported,
      includeRewardOnly: true,
    );
    final wardrobeItems = wardrobeCatalog
        .where((i) => _isItemUnlocked(state, i, hasProAccess))
        .toList(growable: false);

    const iceSky = Color(0xFF38BDF8);
    final isDark = context.isDarkTheme;
    final iceIconColor = isDark ? iceSky : const Color(0xFF0284C7);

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
                  Icon(
                    Icons.diamond_rounded,
                    color: iceIconColor,
                    size: 15,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '${state.crystals}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      color: c.textPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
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
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: _ShopSegmentedTabs(
              selectedIndex: _tabIndex,
              onSelect: (index) {
                HapticFeedback.selectionClick();
                setState(() => _tabIndex = index);
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
            child: _ShopkeeperBanner(
              s: s,
              tabIndex: _tabIndex,
              equippedMascotLookId: state.equippedMascotLookId,
            ),
          ),
          Expanded(
            child: switch (_tabIndex) {
              0 => _buildBonusesTab(
                  context,
                  s: s,
                  c: c,
                  state: state,
                  notifier: notifier,
                  hasProAccess: hasProAccess,
                  storeConfig: storeConfig,
                  isRealPro: isRealPro,
                  freezeCap: freezeCap,
                  atFreezeCap: atFreezeCap,
                  boostActive: boostActive,
                  canRepair: canRepair,
                  hasFreeProRepair: hasFreeProRepair,
                  adsLeft: adsLeft,
                  rc: rc,
                  iceSky: iceSky,
                ),
              1 => _buildCosmeticsTab(
                  context,
                  s: s,
                  c: c,
                  state: state,
                  notifier: notifier,
                  hasProAccess: hasProAccess,
                  storeConfig: storeConfig,
                  visibleCosmetics: visibleCosmetics,
                  avatarB64:
                      avatarRecord?.hasPhoto == true ? avatarRecord!.base64 : null,
                  avatarMime:
                      avatarRecord?.hasPhoto == true ? avatarRecord!.mime : null,
                  avatarUpdatedAt: avatarRecord?.updatedAt,
                ),
              _ => _buildWardrobeTab(
                  context,
                  s: s,
                  c: c,
                  state: state,
                  notifier: notifier,
                  hasProAccess: hasProAccess,
                  storeConfig: storeConfig,
                  wardrobeItems: wardrobeItems,
                  avatarB64:
                      avatarRecord?.hasPhoto == true ? avatarRecord!.base64 : null,
                  avatarMime:
                      avatarRecord?.hasPhoto == true ? avatarRecord!.mime : null,
                  avatarUpdatedAt: avatarRecord?.updatedAt,
                ),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildBonusesTab(
    BuildContext context, {
    required AppStrings s,
    required AppThemeColors c,
    required StreakState state,
    required StreakNotifier notifier,
    required bool hasProAccess,
    required StoreConfig storeConfig,
    required bool isRealPro,
    required int freezeCap,
    required bool atFreezeCap,
    required bool boostActive,
    required bool canRepair,
    required bool hasFreeProRepair,
    required int adsLeft,
    required dynamic rc,
    required Color iceSky,
  }) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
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
            storeConfig.adsSupported) ...[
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
                        color: Color(0xFF38BDF8),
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
      ],
    );
  }

  Widget _buildCosmeticsTab(
    BuildContext context, {
    required AppStrings s,
    required AppThemeColors c,
    required StreakState state,
    required StreakNotifier notifier,
    required bool hasProAccess,
    required StoreConfig storeConfig,
    required List<CosmeticItem> visibleCosmetics,
    String? avatarB64,
    String? avatarMime,
    DateTime? avatarUpdatedAt,
  }) {
    final visibleSlots = [
      CosmeticSlot.frame,
      CosmeticSlot.badge,
      CosmeticSlot.accentTheme,
      CosmeticSlot.profileBackground,
      CosmeticSlot.victoryBackground,
      CosmeticSlot.mascotLook,
      if (storeConfig.iconSkinsSupported) CosmeticSlot.iconSkin,
    ];
    final effectiveFilter =
        (!storeConfig.iconSkinsSupported &&
                _selectedSlotFilter == CosmeticSlot.iconSkin)
            ? null
            : _selectedSlotFilter;
    final filtered = effectiveFilter == null
        ? visibleCosmetics
        : visibleCosmetics
            .where((i) => i.slot == effectiveFilter)
            .toList(growable: false);
    final previewItem = filtered.isNotEmpty
        ? _resolvePreviewItem(filtered)
        : visibleCosmetics.first;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: CosmeticLivePreviewCard(
            item: previewItem,
            userName: state.userName,
            avatarIndex: state.avatarIndex,
            avatarB64: avatarB64,
            avatarMime: avatarMime,
            avatarUpdatedAt: avatarUpdatedAt,
            equippedFrameId: state.equippedFrameId,
            equippedBadgeId: state.equippedBadgeId,
            equippedProfileBgId: state.equippedProfileBgId,
            streakCount: state.streakCount,
            isWeeklyStreak: state.isWeeklyStreak,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _FilterChipPill(
                  label: s.t('Все', 'All'),
                  selected: effectiveFilter == null,
                  onTap: () => setState(() => _selectedSlotFilter = null),
                ),
                for (final slot in visibleSlots) ...[
                  const SizedBox(width: 8),
                  _FilterChipPill(
                    chipKey: Key('shop_filter_${slot.name}'),
                    label: slot.localizedLabel(s),
                    selected: effectiveFilter == slot,
                    onTap: () => setState(() => _selectedSlotFilter = slot),
                  ),
                ],
              ],
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            children: [
              for (final item in filtered) ...[
                _buildCosmeticCard(
                  context,
                  s: s,
                  state: state,
                  notifier: notifier,
                  hasProAccess: hasProAccess,
                  storeConfig: storeConfig,
                  item: item,
                  isSelectedForPreview: previewItem.id == item.id,
                ),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWardrobeTab(
    BuildContext context, {
    required AppStrings s,
    required AppThemeColors c,
    required StreakState state,
    required StreakNotifier notifier,
    required bool hasProAccess,
    required StoreConfig storeConfig,
    required List<CosmeticItem> wardrobeItems,
    String? avatarB64,
    String? avatarMime,
    DateTime? avatarUpdatedAt,
  }) {
    final previewItem = wardrobeItems.isNotEmpty
        ? _resolvePreviewItem(wardrobeItems)
        : cosmeticById(kDefaultAccentThemeId)!;

    final wardrobeSlots = [
      CosmeticSlot.accentTheme,
      CosmeticSlot.mascotLook,
      if (storeConfig.iconSkinsSupported) CosmeticSlot.iconSkin,
      CosmeticSlot.frame,
      CosmeticSlot.badge,
      CosmeticSlot.profileBackground,
      CosmeticSlot.victoryBackground,
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
      children: [
        CosmeticLivePreviewCard(
          item: previewItem,
          userName: state.userName,
          avatarIndex: state.avatarIndex,
          avatarB64: avatarB64,
          avatarMime: avatarMime,
          avatarUpdatedAt: avatarUpdatedAt,
          equippedFrameId: state.equippedFrameId,
          equippedBadgeId: state.equippedBadgeId,
          equippedProfileBgId: state.equippedProfileBgId,
          streakCount: state.streakCount,
          isWeeklyStreak: state.isWeeklyStreak,
        ),
        const SizedBox(height: 14),
        for (final slot in wardrobeSlots) ...[
          Builder(
            builder: (_) {
              final slotItems = wardrobeItems
                  .where((i) => i.slot == slot)
                  .toList(growable: false);
              if (slotItems.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8, left: 2),
                    child: Text(
                      slot.localizedLabel(s),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: c.textSecondary,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                  for (final item in slotItems) ...[
                    _buildCosmeticCard(
                      context,
                      s: s,
                      state: state,
                      notifier: notifier,
                      hasProAccess: hasProAccess,
                      storeConfig: ref.read(storeConfigProvider),
                      item: item,
                      isSelectedForPreview: previewItem.id == item.id,
                    ),
                    const SizedBox(height: 10),
                  ],
                  const SizedBox(height: 6),
                ],
              );
            },
          ),
        ],
        if (wardrobeItems.length <= 1)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
            child: Text(
              s.t(
                'Загляните во вкладку «Косметика», чтобы открыть рамки, титулы и фоны за кристаллы.',
                'Check the Cosmetics tab to unlock frames, titles, and backgrounds with crystals.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: c.textSecondary,
                height: 1.4,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildCosmeticCard(
    BuildContext context, {
    required AppStrings s,
    required StreakState state,
    required StreakNotifier notifier,
    required bool hasProAccess,
    required StoreConfig storeConfig,
    required CosmeticItem item,
    required bool isSelectedForPreview,
  }) {
    final unlocked = _isItemUnlocked(state, item, hasProAccess);
    final equipped = _isItemEquipped(state, item, hasProAccess: hasProAccess);

    String priceLabel;
    bool hideCrystalIcon = false;
    bool isBought = false;
    String? boughtLabel;
    VoidCallback onAction;

    if (item.isProExclusive && !hasProAccess) {
      priceLabel = s.t('Pro', 'Pro');
      hideCrystalIcon = true;
      onAction = () => _runPurchase(() async {
            if (storeConfig.billingEnabled) {
              await PaywallNavigator.open(
                context,
                ref,
                trigger: PaywallTrigger.proPersonalization,
              );
            }
          });
    } else if (unlocked) {
      hideCrystalIcon = true;
      if (item.slot == CosmeticSlot.iconSkin) {
        priceLabel = equipped
            ? s.t('Активна', 'Active')
            : s.t('Применить', 'Apply');
        isBought = equipped;
        boughtLabel = s.t('Активна', 'Active');
        onAction = () {
          setState(() => _previewItemId = item.id);
          _applyOwnedIconSkin(item);
        };
      } else {
        priceLabel = equipped
            ? s.t('Надето', 'Equipped')
            : s.t('Надеть', 'Equip');
        isBought = equipped && item.slot == CosmeticSlot.accentTheme;
        boughtLabel = s.t('Активно', 'Active');
        onAction = () {
          setState(() => _previewItemId = item.id);
          notifier.equipCosmetic(item.id);
        };
      }
    } else {
      priceLabel = '${item.price}';
      onAction = () => _runPurchase(() async {
            setState(() => _previewItemId = item.id);
            final ok = await notifier.buyItem(item.id);
            if (!context.mounted) return;
            _showMessage(
              context,
              ok,
              item.slot == CosmeticSlot.iconSkin
                  ? s.t(
                      '${item.title(s)} — куплено! Нажмите «Применить».',
                      '${item.title(s)} — unlocked! Tap Apply to use.',
                    )
                  : s.t(
                      '${item.title(s)} — куплено и надето',
                      '${item.title(s)} — unlocked & equipped',
                    ),
            );
          });
    }

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _previewItemId = item.id);
      },
      child: _ShopItemCard(
        cardKey: Key('cosmetic_card_${item.id}'),
        title: item.title(s),
        description: item.description(s),
        priceLabel: priceLabel,
        hideCrystalIcon: hideCrystalIcon,
        icon: item.icon,
        iconColor: item.gradientColors.first,
        iconGradient: item.gradientColors,
        previewAssetPath: item.previewAssetPath,
        isSelected: isSelectedForPreview,
        isBought: isBought,
        isBusy: _isBuying || _isSwitchingIconSkin,
        boughtLabel: boughtLabel,
        badgeLabel: item.isProExclusive
            ? 'PRO'
            : (item.isRewardOnly
                ? s.t('Клуб стрика', 'Streak Society')
                : (item.isFreeDefault ? s.t('Базовая', 'Default') : null)),
        onBuy: onAction,
      ),
    );
  }
}

class _ShopSegmentedTabs extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  const _ShopSegmentedTabs({
    required this.selectedIndex,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final labels = [
      (key: const Key('shop_tab_bonuses'), text: s.t('Бонусы', 'Bonuses')),
      (key: const Key('shop_tab_cosmetics'), text: s.t('Косметика', 'Cosmetics')),
      (key: const Key('shop_tab_wardrobe'), text: s.t('Гардероб', 'Wardrobe')),
    ];

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                button: true,
                selected: selectedIndex == i,
                label: labels[i].text,
                child: GestureDetector(
                  key: labels[i].key,
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelect(i),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOut,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 4,
                      ),
                      decoration: BoxDecoration(
                        color: selectedIndex == i
                            ? c.primary
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          labels[i].text,
                          maxLines: 1,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: selectedIndex == i
                                ? Colors.white
                                : c.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ShopkeeperBanner extends StatefulWidget {
  final AppStrings s;
  final int tabIndex;
  final String? equippedMascotLookId;

  const _ShopkeeperBanner({
    required this.s,
    required this.tabIndex,
    this.equippedMascotLookId,
  });

  @override
  State<_ShopkeeperBanner> createState() => _ShopkeeperBannerState();
}

class _ShopkeeperBannerState extends State<_ShopkeeperBanner> {
  final Map<int, int> _lineIndexByTab = {};

  MascotPhraseContext _contextForTab(int tabIndex) {
    return switch (tabIndex) {
      0 => MascotPhraseContext.shopBonuses,
      1 => MascotPhraseContext.shopCosmetics,
      _ => MascotPhraseContext.shopWardrobe,
    };
  }

  void _rotateLine() {
    final ctx = _contextForTab(widget.tabIndex);
    final pool = mascotPhrasesFor(ctx, widget.s);
    setState(() {
      final prev = _lineIndexByTab[widget.tabIndex] ?? 0;
      _lineIndexByTab[widget.tabIndex] = (prev + 1) % pool.length;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final ctx = _contextForTab(widget.tabIndex);
    final pool = mascotPhrasesFor(ctx, widget.s);
    final idx = (_lineIndexByTab[widget.tabIndex] ?? 0) % pool.length;
    final line = pool[idx];
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final roleTitle = switch (widget.tabIndex) {
      0 => widget.s.t('Лавка бонусов', 'Bonus Shop'),
      1 => widget.s.t('Витрина стиля', 'Style Showcase'),
      _ => widget.s.t('Ваш гардероб', 'Your Wardrobe'),
    };

    return Container(
      key: const Key('shopkeeper_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            c.primary.withValues(alpha: isDark ? 0.14 : 0.08),
            c.surface,
          ],
        ),
      ),
      child: Row(
        children: [
          MascotCompanion(
            key: const Key('shopkeeper_mascot'),
            pose: 'bear_ready',
            lookId: widget.equippedMascotLookId,
            size: 46,
            animate: !disableAnim,
            enableIdle: !disableAnim,
            interactive: true,
            showFloatingBubble: false,
            phraseContext: ctx,
            customPhrases: pool,
            onTapReaction: (_) => _rotateLine(),
            fallback: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: c.primary.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.storefront_rounded,
                size: 20,
                color: c.primary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.lightImpact();
                _rotateLine();
              },
              child: Container(
                key: const Key('shopkeeper_speech_bubble'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? c.surfaceElevated.withValues(alpha: 0.85)
                      : c.bg.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: c.primary.withValues(alpha: isDark ? 0.28 : 0.22),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      roleTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: c.primary,
                        letterSpacing: 0.2,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      line,
                      key: const Key('shopkeeper_speech_text'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                        height: 1.22,
                      ),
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

class _FilterChipPill extends StatelessWidget {
  final Key? chipKey;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChipPill({
    this.chipKey,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return GestureDetector(
      key: chipKey,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? c.primary.withValues(alpha: 0.16)
              : c.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? c.primary : c.border,
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? c.primary : c.textSecondary,
          ),
        ),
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
  final Key? cardKey;
  final String title;
  final String description;
  final String priceLabel;
  final bool hideCrystalIcon;
  final IconData icon;
  final Color iconColor;
  final List<Color>? iconGradient;
  final String? previewAssetPath;
  final bool isSelected;
  final bool isBought;
  final bool isBusy;
  final String? boughtLabel;
  final String? badgeLabel;
  final VoidCallback onBuy;

  const _ShopItemCard({
    this.cardKey,
    required this.title,
    required this.description,
    required this.priceLabel,
    this.hideCrystalIcon = false,
    required this.icon,
    required this.iconColor,
    this.iconGradient,
    this.previewAssetPath,
    this.isSelected = false,
    required this.isBought,
    this.isBusy = false,
    this.boughtLabel,
    this.badgeLabel,
    required this.onBuy,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    return Container(
      key: cardKey,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isSelected ? c.primary : c.border,
          width: isSelected ? 1.5 : 1,
        ),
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
              gradient: iconGradient != null && iconGradient!.length >= 2
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: iconGradient!,
                    )
                  : null,
              color: iconGradient == null
                  ? iconColor.withValues(alpha: 0.14)
                  : null,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: iconColor.withValues(alpha: 0.28)),
            ),
            clipBehavior: Clip.antiAlias,
            child: previewAssetPath != null
                ? Image.asset(
                    previewAssetPath!,
                    width: 38,
                    height: 38,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Icon(
                      icon,
                      color: iconGradient != null ? Colors.white : iconColor,
                      size: 20,
                    ),
                  )
                : Icon(
                    icon,
                    color: iconGradient != null ? Colors.white : iconColor,
                    size: 20,
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    if (badgeLabel != null) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: c.warning.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          badgeLabel!,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: isDark ? c.warning : const Color(0xFFB45309),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: c.textSecondary,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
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
        ? FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              widget.boughtLabel ?? 'OK',
              style: TextStyle(
                color: fgColor,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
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
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    widget.priceLabel,
                    maxLines: 1,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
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
              constraints: const BoxConstraints(
                minWidth: 74,
                maxWidth: 108,
                minHeight: height,
              ),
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
                  padding: const EdgeInsets.symmetric(horizontal: 10),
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
