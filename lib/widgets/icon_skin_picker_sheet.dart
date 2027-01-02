import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/store_config.dart';
import '../l10n/app_strings.dart';
import '../models/cosmetic_item.dart';
import '../providers/streak_provider.dart';
import '../services/icon_skin_service.dart';
import '../services/paywall_navigator.dart';
import '../services/subscription_service.dart';
import '../theme/app_theme.dart';

/// Единый безопасный диалог подтверждения перед переключением `<activity-alias>`.
/// Используется как в [IconSkinPickerSheet], так и в магазине/Гардеробе (`ShopScreen`).
Future<bool?> showIconSkinConfirmDialog(
  BuildContext context,
  IconSkin skin,
) {
  final s = AppStrings.of(context);
  final c = context.appColors;
  return showDialog<bool>(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: c.border),
      ),
      title: Text(
        s.t('Обновление иконки', 'Update app icon'),
        style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700),
      ),
      content: Text(
        s.t(
          'Система обновит ярлык на рабочем столе — приложение может на секунду свернуться. Применить «${skin.localizedTitle(s)}»?',
          'Android will refresh the home screen shortcut and the app may briefly minimize. Apply "${skin.localizedTitle(s)}"?',
        ),
        style: TextStyle(color: c.textSecondary, fontSize: 13.5),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogCtx, false),
          child: Text(s.t('Отмена', 'Cancel')),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(dialogCtx, true),
          child: Text(s.t('Применить', 'Apply')),
        ),
      ],
    ),
  );
}

/// Открывает модальный пикер ручных скинов иконки приложения (только `rustore`/`googlePlay`).
Future<void> showIconSkinPickerSheet(BuildContext context) {
  final c = context.appColors;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: c.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheetLg)),
    ),
    builder: (_) => const IconSkinPickerSheet(),
  );
}

class IconSkinPickerSheet extends ConsumerStatefulWidget {
  const IconSkinPickerSheet({super.key});

  @override
  ConsumerState<IconSkinPickerSheet> createState() =>
      _IconSkinPickerSheetState();
}

class _IconSkinPickerSheetState extends ConsumerState<IconSkinPickerSheet> {
  IconSkin _activeSkin = IconSkin.classic;
  IconSkin? _switchingTo;
  bool _isSwitching = false;
  bool _isLoading = true;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _loadActiveSkin();
  }

  Future<void> _loadActiveSkin() async {
    final active = await ref.read(iconSkinServiceProvider).getActiveSkin();
    if (!mounted) return;
    setState(() {
      _activeSkin = active;
      _isLoading = false;
    });
  }

  Future<void> _onTapSkin(IconSkin skin) async {
    if (_isSwitching || _isLoading) return;
    final s = AppStrings.of(context);
    final streakState = ref.read(streakProvider);
    final streakCount = streakState.streakCount;
    final hasProAccess = ref.read(hasProAccessProvider);
    final unlocked = skin.isUnlocked(
      streakCount: streakCount,
      hasProAccess: hasProAccess,
      streakSocietyUnlocked: streakState.streakSocietyUnlocked,
      ownedIconSkinIds: streakState.ownedIconSkinIds,
      ownedCosmetics: streakState.ownedCosmetics,
    );

    if (!unlocked) {
      if (skin.requiresStreakSociety) {
        setState(() {
          _statusMessage = s.t(
            'Откроется в Клубе стрика при стрике 30 дней или 4 недели подряд.',
            'Unlocks in Streak Society at a 30-day or 4-week streak.',
          );
        });
        return;
      }
      if (skin.requiresPurchase) {
        final shopItem = cosmeticById(skin.cosmeticId);
        final price = shopItem?.price ?? 0;
        setState(() {
          _statusMessage = s.t(
            'Откроется после покупки в магазине за $price кристаллов.',
            'Unlock by purchasing in the Shop for $price crystals.',
          );
        });
        return;
      }
      if (skin.requiresPro) {
        await PaywallNavigator.open(
          context,
          ref,
          trigger: PaywallTrigger.proPersonalization,
        );
        return;
      }
      final clamped = streakCount.clamp(0, skin.streakDaysRequired);
      setState(() {
        _statusMessage = s.t(
          'Откроется при стрике ${skin.streakDaysRequired} дн. Сейчас: $clamped/${skin.streakDaysRequired} дн.',
          'Unlocks at a ${skin.streakDaysRequired}-day streak. Current: $clamped/${skin.streakDaysRequired} d.',
        );
      });
      return;
    }

    if (skin == _activeSkin) return;

    final confirmed = await showIconSkinConfirmDialog(context, skin);
    if (confirmed != true || !mounted || _isSwitching) return;

    final messenger = ScaffoldMessenger.maybeOf(context);
    final navigator = Navigator.maybeOf(context);
    final service = ref.read(iconSkinServiceProvider);

    setState(() {
      _isSwitching = true;
      _switchingTo = skin;
      _statusMessage = null;
    });

    try {
      final applied = await service.setActiveSkin(skin);
      if (!mounted) return;
      setState(() {
        _activeSkin = applied;
        _isSwitching = false;
        _switchingTo = null;
      });
      if (navigator != null && navigator.canPop()) {
        navigator.pop();
      }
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
      setState(() {
        _isSwitching = false;
        _switchingTo = null;
      });
      if (navigator != null && navigator.canPop()) {
        navigator.pop();
      }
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
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final streakState = ref.watch(streakProvider);
    final streakCount = streakState.streakCount;
    final hasProAccess = ref.watch(hasProAccessProvider);
    final iconSkinsSupported = ref.watch(storeConfigProvider).iconSkinsSupported;
    final visibleSkins =
        iconSkinsSupported ? IconSkin.values : const <IconSkin>[];

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: c.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              s.t('Скин иконки', 'Icon skin'),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              s.t(
                'Выберите иконку на рабочем столе вручную. Автоматическая фоновая смена отключена.',
                'Choose your home screen icon manually. Automatic background switching is disabled.',
              ),
              style: TextStyle(fontSize: 13, color: c.textSecondary),
            ),
            if (_statusMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: c.warning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: c.warning.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.lock_outline_rounded, size: 18, color: c.warning),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _statusMessage!,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                const spacing = 10.0;
                final itemWidth = (constraints.maxWidth - spacing) / 2;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    for (final skin in visibleSkins)
                      SizedBox(
                        width: itemWidth,
                        child: _IconSkinTile(
                          skin: skin,
                          isSelected: skin == _activeSkin,
                          isSwitching: _switchingTo == skin,
                          disabled: _isSwitching,
                          streakCount: streakCount,
                          unlocked: skin.isUnlocked(
                            streakCount: streakCount,
                            hasProAccess: hasProAccess,
                            streakSocietyUnlocked:
                                streakState.streakSocietyUnlocked,
                            ownedIconSkinIds: streakState.ownedIconSkinIds,
                            ownedCosmetics: streakState.ownedCosmetics,
                          ),
                          onTap: () => _onTapSkin(skin),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _IconSkinTile extends StatelessWidget {
  final IconSkin skin;
  final bool isSelected;
  final bool isSwitching;
  final bool disabled;
  final int streakCount;
  final bool unlocked;
  final VoidCallback onTap;

  const _IconSkinTile({
    required this.skin,
    required this.isSelected,
    required this.isSwitching,
    required this.disabled,
    required this.streakCount,
    required this.unlocked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final proGold = isDark ? c.warning : const Color(0xFFB45309);

    String? badgeLabel;
    Color badgeColor = c.textMuted;
    if (!unlocked) {
      if (skin.requiresStreakSociety) {
        badgeLabel = s.t('30 дн. / 4 нед.', '30d / 4w');
        badgeColor = proGold;
      } else if (skin.requiresPurchase) {
        final price = cosmeticById(skin.cosmeticId)?.price;
        badgeLabel = price != null
            ? s.t('$price кр.', '$price cr')
            : s.t('Магазин', 'Shop');
        badgeColor = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
      } else if (skin.requiresPro) {
        badgeLabel = 'PRO';
        badgeColor = proGold;
      } else if (skin.streakDaysRequired > 0) {
        final clamped = streakCount.clamp(0, skin.streakDaysRequired);
        badgeLabel = s.t(
          '$clamped/${skin.streakDaysRequired} дн.',
          '$clamped/${skin.streakDaysRequired} d',
        );
        badgeColor = c.primary;
      }
    }

    final borderColor = isSelected ? c.primary : c.border;

    return Semantics(
      button: true,
      selected: isSelected,
      enabled: !disabled,
      label: skin.localizedTitle(s),
      child: Material(
        color: isSelected
            ? Color.alphaBlend(
                c.primary.withValues(alpha: isDark ? 0.12 : 0.06),
                c.surfaceElevated,
              )
            : c.surfaceElevated,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: disabled ? null : onTap,
          borderRadius: BorderRadius.circular(14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 112),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: borderColor,
                  width: isSelected ? 2 : 1,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      Opacity(
                        opacity: unlocked ? 1.0 : 0.55,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Image.asset(
                            skin.previewAsset,
                            width: 56,
                            height: 56,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(
                                color: c.surface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: c.border),
                              ),
                              child: Icon(
                                Icons.apps_rounded,
                                color: c.textMuted,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (isSwitching)
                        const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        )
                      else if (!unlocked)
                        Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.lock_rounded,
                            size: 14,
                            color: Colors.white,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    skin.localizedTitle(s),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (isSelected)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          size: 14,
                          color: c.primary,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            s.t('Активен', 'Active'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: c.primary,
                            ),
                          ),
                        ),
                      ],
                    )
                  else if (badgeLabel != null)
                    Text(
                      badgeLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: badgeColor,
                      ),
                    )
                  else
                    Text(
                      s.t('Доступен', 'Unlocked'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: c.textMuted,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
