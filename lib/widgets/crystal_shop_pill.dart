import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/store_config.dart';
import '../l10n/app_strings.dart';
import '../logic/monthly_challenge_logic.dart';
import '../logic/wager_and_timed_chests_logic.dart';
import '../models/cosmetic_item.dart';
import '../models/course_chest.dart';
import '../providers/course_provider.dart';
import '../providers/streak_provider.dart';
import '../screens/shop_screen.dart';
import '../theme/app_theme.dart';

/// Провайдер-хук для дополнительных готовых к получению сундуков
/// (сундуки утра/вечера #48 и сундуки на карте курса #52).
final extraUnclaimedChestProvider = Provider<bool>((ref) {
  final state = ref.watch(streakProvider);
  final now = clock.now();
  if (hasOpenTimedChest(state, now)) return true;
  if (hasClaimableMonthlyChallenge(state, now)) return true;
  if (state.completedLessonIds.isEmpty) return false;
  final catalog = ref.watch(courseCatalogProvider).valueOrNull;
  if (catalog == null) return false;
  return hasUnclaimedCourseChest(catalog, state);
});

/// Показывает ли точка-индикатор на кристальном пилле, что можно купить
/// новый предмет в текущей витрине ИЛИ ждёт доступный сундук.
final hasShopIndicatorProvider = Provider<bool>((ref) {
  final state = ref.watch(streakProvider);
  final hasQuestChest = state.dailyQuests.any(
    (q) => q.isCompleted && !q.isRewardClaimed && q.chestRarity != null,
  );
  if (hasQuestChest) return true;
  if (ref.watch(extraUnclaimedChestProvider)) return true;

  final storeConfig = ref.watch(storeConfigProvider);
  return canAffordAnyUnownedCosmetic(
    state,
    includeIconSkins: storeConfig.iconSkinsSupported,
  );
});

/// Общий кристальный пилл для шапки экранов «Путь», «Цели», «Лига» и «Профиль».
/// Открывает [ShopScreen] в 1 тап и отображает аккуратную точку-индикатор,
/// когда доступна новая покупка или несобранный сундук.
class CrystalShopPill extends ConsumerWidget {
  final bool compact;

  const CrystalShopPill({super.key, this.compact = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final crystals = ref.watch(streakProvider.select((st) => st.crystals));
    final showDot = ref.watch(hasShopIndicatorProvider);
    const iceSky = Color(0xFF38BDF8);
    final isDark = context.isDarkTheme;
    final iconColor = isDark ? iceSky : const Color(0xFF0284C7);

    final label = showDot
        ? s.t(
            'Магазин: $crystals кристаллов, есть новое',
            'Shop: $crystals crystals, new item or chest available',
          )
        : s.t(
            'Магазин: $crystals кристаллов',
            'Shop: $crystals crystals',
          );

    return Semantics(
      button: true,
      label: label,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: const Key('crystal_shop_pill'),
          borderRadius: BorderRadius.circular(18),
          onTap: () {
            HapticFeedback.selectionClick();
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ShopScreen(
                  primaryColor: c.primary,
                  secondaryColor: c.success,
                ),
              ),
            );
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Center(
              widthFactor: 1.0,
              heightFactor: 1.0,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 8 : 10,
                      vertical: compact ? 5 : 6,
                    ),
                    decoration: BoxDecoration(
                      color: iceSky.withValues(alpha: isDark ? 0.12 : 0.10),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: iceSky.withValues(alpha: isDark ? 0.35 : 0.42),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.diamond_rounded,
                          color: iconColor,
                          size: compact ? 13 : 15,
                        ),
                        SizedBox(width: compact ? 3 : 5),
                        Text(
                          '$crystals',
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: compact ? 12 : 13,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (showDot)
                    Positioned(
                      right: -2,
                      top: -2,
                      child: Container(
                        key: const Key('crystal_shop_indicator_dot'),
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: c.primary,
                          shape: BoxShape.circle,
                          border: Border.all(color: c.bg, width: 1.5),
                        ),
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
