import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../models/course_chest.dart';
import '../providers/streak_provider.dart';
import '../theme/app_theme.dart';
import 'chest_opening_dialog.dart';

/// Единый обработчик нажатия на сундук карты курса:
/// проверяет открытие, применяет защиту от повторного получения и открывает [ChestOpeningDialog].
Future<bool> handleCourseChestTap(
  BuildContext context,
  WidgetRef ref,
  CourseChest chest, {
  required bool isUnlocked,
  required bool isClaimed,
}) async {
  final s = AppStrings.of(context);
  if (isClaimed) {
    HapticFeedback.selectionClick();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(s.t('Сундук уже получен', 'Chest already claimed')),
        duration: const Duration(seconds: 2),
      ),
    );
    return false;
  }
  if (!isUnlocked) {
    HapticFeedback.selectionClick();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          s.t(
            'Сначала завершите ${chest.lessonNumber}-й урок курса',
            'Complete day ${chest.lessonNumber} first',
          ),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
    return false;
  }

  HapticFeedback.mediumImpact();
  final result = await ref.read(streakProvider.notifier).claimCourseChest(chest);
  if (!result.claimed || result.crystals <= 0 || !context.mounted) {
    return false;
  }
  await showChestOpeningDialog(
    context,
    rarity: chest.rarity,
    gems: result.crystals,
    xpReward: 0,
  );
  return true;
}

/// Компактный значок сундука поверх 5-го узла на мини-карте главного экрана.
class CourseChestMiniBadge extends StatelessWidget {
  final CourseChest chest;
  final bool isUnlocked;
  final bool isClaimed;
  final VoidCallback onTap;

  const CourseChestMiniBadge({
    super.key,
    required this.chest,
    required this.isUnlocked,
    required this.isClaimed,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final isReady = isUnlocked && !isClaimed;

    final Color bg;
    final Color border;
    final Color iconColor;
    final IconData icon;

    if (isClaimed) {
      bg = c.success;
      border = Colors.white.withValues(alpha: 0.7);
      iconColor = Colors.white;
      icon = Icons.check_rounded;
    } else if (isReady) {
      bg = c.warning;
      border = Colors.white.withValues(alpha: 0.85);
      iconColor = const Color(0xFF1E1304);
      icon = Icons.card_giftcard_rounded;
    } else {
      bg = isDark ? c.surfaceElevated : c.surface;
      border = c.border;
      iconColor = c.textMuted;
      icon = Icons.card_giftcard_rounded;
    }

    final semantic = isClaimed
        ? s.t('Сундук дня ${chest.lessonNumber} получен', 'Day ${chest.lessonNumber} chest claimed')
        : (isReady
            ? s.t(
                'Открыть сундук дня ${chest.lessonNumber}: +${chest.rewardCrystals} кристаллов',
                'Open day ${chest.lessonNumber} chest: +${chest.rewardCrystals} crystals',
              )
            : s.t(
                'Сундук после дня ${chest.lessonNumber}: +${chest.rewardCrystals} кристаллов',
                'Day ${chest.lessonNumber} chest: +${chest.rewardCrystals} crystals',
              ));

    return Semantics(
      button: true,
      label: semantic,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: Key('path_map_chest_${chest.id}'),
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: bg,
              shape: BoxShape.circle,
              border: Border.all(color: border, width: 1.4),
              boxShadow: isReady
                  ? [
                      BoxShadow(
                        color: c.warning.withValues(alpha: 0.48),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Icon(icon, size: 12, color: iconColor),
          ),
        ),
      ),
    );
  }
}

/// Строка сундука на ленте программы курса (`CourseDetailScreen`) после каждого 5-го урока.
class CourseChestTimelineRow extends StatefulWidget {
  final CourseChest chest;
  final bool isUnlocked;
  final bool isClaimed;
  final bool isLastInTimeline;
  final bool nextIsCompleted;
  final double windingShift;

  const CourseChestTimelineRow({
    super.key,
    required this.chest,
    required this.isUnlocked,
    required this.isClaimed,
    required this.isLastInTimeline,
    required this.nextIsCompleted,
    this.windingShift = 0,
  });

  @override
  State<CourseChestTimelineRow> createState() => _CourseChestTimelineRowState();
}

class _CourseChestTimelineRowState extends State<CourseChestTimelineRow> {
  bool _opening = false;

  Future<void> _onTap(WidgetRef ref) async {
    if (_opening) return;
    _opening = true;
    try {
      await handleCourseChestTap(
        context,
        ref,
        widget.chest,
        isUnlocked: widget.isUnlocked,
        isClaimed: widget.isClaimed,
      );
    } finally {
      if (mounted) _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final isReady = widget.isUnlocked && !widget.isClaimed;
    final chest = widget.chest;

    final Color nodeFill;
    final Color nodeBorder;
    final Color nodeIconColor;
    final IconData nodeIcon;

    if (widget.isClaimed) {
      nodeFill = c.success;
      nodeBorder = c.success;
      nodeIconColor = Colors.white;
      nodeIcon = Icons.check_rounded;
    } else if (isReady) {
      nodeFill = c.warning;
      nodeBorder = Colors.white.withValues(alpha: 0.45);
      nodeIconColor = const Color(0xFF1E1304);
      nodeIcon = Icons.card_giftcard_rounded;
    } else {
      nodeFill = isDark ? c.surfaceElevated : c.surface;
      nodeBorder = c.border;
      nodeIconColor = c.textMuted;
      nodeIcon = Icons.card_giftcard_rounded;
    }

    final Color cardBorder;
    final Color cardBg;
    if (isReady) {
      cardBorder = c.warning.withValues(alpha: 0.72);
      cardBg = c.warning.withValues(alpha: isDark ? 0.12 : 0.08);
    } else if (widget.isClaimed) {
      cardBorder = c.success.withValues(alpha: 0.42);
      cardBg = c.surface;
    } else {
      cardBorder = c.border;
      cardBg = c.surface;
    }

    final subtitle = widget.isClaimed
        ? s.t(
            'Получено · +${chest.rewardCrystals} кристаллов',
            'Claimed · +${chest.rewardCrystals} crystals',
          )
        : (isReady
            ? s.t(
                'Готов к открытию · +${chest.rewardCrystals} кристаллов',
                'Ready to open · +${chest.rewardCrystals} crystals',
              )
            : s.t(
                'Откроется после ${chest.lessonNumber}-го урока · +${chest.rewardCrystals}',
                'Unlocks after day ${chest.lessonNumber} · +${chest.rewardCrystals}',
              ));

    return Consumer(
      builder: (context, ref, _) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 54,
              child: Column(
                children: [
                  Transform.translate(
                    offset: Offset(widget.windingShift, 0),
                    child: Container(
                      key: Key('course_chest_node_${chest.id}'),
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: nodeFill,
                        border: Border.all(color: nodeBorder, width: 1.4),
                        boxShadow: isReady
                            ? [
                                BoxShadow(
                                  color: c.warning.withValues(alpha: 0.35),
                                  blurRadius: 10,
                                  offset: const Offset(0, 2),
                                ),
                              ]
                            : null,
                      ),
                      child: Icon(nodeIcon, color: nodeIconColor, size: 18),
                    ),
                  ),
                  if (!widget.isLastInTimeline)
                    Expanded(
                      child: Center(
                        child: Container(
                          width: 2.5,
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(2),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                widget.isClaimed
                                    ? c.success.withValues(alpha: 0.65)
                                    : (isReady
                                        ? c.warning.withValues(alpha: 0.55)
                                        : c.border),
                                widget.nextIsCompleted
                                    ? c.success.withValues(alpha: 0.65)
                                    : c.border,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: AppCard(
                  key: Key('course_chest_card_${chest.id}'),
                  padding: const EdgeInsets.all(14),
                  borderColor: cardBorder,
                  backgroundColor: cardBg,
                  onTap: () => _onTap(ref),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.t(
                                'Сундук после Дня ${chest.lessonNumber}',
                                'Day ${chest.lessonNumber} Chest',
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: (widget.isUnlocked || widget.isClaimed)
                                    ? c.textPrimary
                                    : c.textSecondary,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              subtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isReady ? c.warning : c.textSecondary,
                                fontSize: 12,
                                fontWeight:
                                    isReady ? FontWeight.w600 : FontWeight.w400,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (isReady)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: c.warning,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Text(
                            s.t('Открыть', 'Open'),
                            style: const TextStyle(
                              color: Color(0xFF1E1304),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        )
                      else if (widget.isClaimed)
                        Icon(
                          Icons.check_circle_rounded,
                          color: c.success,
                          size: 20,
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: c.surfaceElevated,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: c.border),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.diamond_rounded,
                                size: 12,
                                color: const Color(0xFF38BDF8),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                '+${chest.rewardCrystals}',
                                style: TextStyle(
                                  color: c.textSecondary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
