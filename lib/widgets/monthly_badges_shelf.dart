import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../l10n/app_strings.dart';
import '../models/monthly_challenge.dart';
import '../theme/app_theme.dart';

/// Коллекционная полка постоянных векторных SVG-бейджей «Месячного вызова» в профиле (ADR 0013).
class MonthlyBadgesShelf extends StatelessWidget {
  final List<String> unlockedBadges;
  final MonthlyChallengeProgress currentProgress;

  const MonthlyBadgesShelf({
    super.key,
    required this.unlockedBadges,
    required this.currentProgress,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final goldColor = isDark ? const Color(0xFFF5B731) : const Color(0xFFB45309);
    final sortedBadges = [...unlockedBadges]..sort((a, b) => b.compareTo(a));

    return AppCard(
      key: const Key('monthly_badges_shelf'),
      padding: const EdgeInsets.all(16),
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
                      s.t('Полка бейджей месяца', 'Monthly Badge Shelf'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      s.t(
                        'Постоянная коллекция за Месячный вызов',
                        'Permanent collectibles from Monthly Challenges',
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: goldColor.withValues(alpha: isDark ? 0.14 : 0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: goldColor.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.workspace_premium_rounded,
                      size: 14,
                      color: goldColor,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${sortedBadges.length}',
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (sortedBadges.isEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.surfaceElevated,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.border),
              ),
              child: Row(
                children: [
                  Opacity(
                    opacity: 0.45,
                    child: SvgPicture.asset(
                      monthlyBadgeAssetPath(currentProgress.monthKey),
                      width: 38,
                      height: 38,
                      placeholderBuilder: (_) => Icon(
                        Icons.shield_outlined,
                        size: 30,
                        color: c.textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          monthlyBadgeTitle(currentProgress.monthKey, s),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          s.t(
                            'Прогресс: ${currentProgress.completedQuests}/$kMonthlyChallengeTargetQuests квестов — откройте первый бейдж.',
                            'Progress: ${currentProgress.completedQuests}/$kMonthlyChallengeTargetQuests quests — earn your first badge.',
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: c.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                const spacing = 10.0;
                final cols = constraints.maxWidth >= 270 ? 3 : 2;
                final itemWidth =
                    (constraints.maxWidth - spacing * (cols - 1)) / cols;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    for (final key in sortedBadges)
                      SizedBox(
                        width: itemWidth,
                        child: _MonthlyBadgeTile(monthKey: key),
                      ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

class _MonthlyBadgeTile extends StatelessWidget {
  final String monthKey;

  const _MonthlyBadgeTile({required this.monthKey});

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final monthNum = monthNumberFromKey(monthKey);
    final shortLabel = monthlyBadgeShortLabel(monthKey, s);
    final emblem = monthlyChallengeEmblemName(monthNum, s);

    return Semantics(
      label: '${monthlyBadgeTitle(monthKey, s)} — $emblem',
      child: Container(
        key: Key('monthly_badge_tile_$monthKey'),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: c.surfaceElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SvgPicture.asset(
              monthlyBadgeAssetPath(monthKey),
              width: 40,
              height: 40,
              placeholderBuilder: (_) => Icon(
                Icons.workspace_premium_rounded,
                size: 32,
                color: c.primary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              shortLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              emblem,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: c.textMuted,
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
