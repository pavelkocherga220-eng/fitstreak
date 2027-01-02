import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../l10n/app_strings.dart';
import '../models/monthly_challenge.dart';
import '../theme/app_theme.dart';
import 'tactile_button.dart';

/// Карточка «Месячный вызов» на экране «Цели» (ADR 0013).
/// Отслеживает `20` выполненных дневных квестов в текущем календарном месяце (`YYYY-MM`)
/// и позволяет забрать `+100` кристаллов + постоянный коллекционный SVG-бейдж месяца.
class MonthlyChallengeCard extends StatelessWidget {
  final MonthlyChallengeProgress progress;
  final bool isClaiming;
  final VoidCallback onClaim;

  const MonthlyChallengeCard({
    super.key,
    required this.progress,
    this.isClaiming = false,
    required this.onClaim,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    const iceSky = Color(0xFF38BDF8);
    final iceColor = isDark ? iceSky : const Color(0xFF0284C7);
    final monthNum = monthNumberFromKey(progress.monthKey);
    final monthLabel = monthlyBadgeTitle(progress.monthKey, s);
    final emblemName = monthlyChallengeEmblemName(monthNum, s);
    final assetPath = monthlyBadgeAssetPath(progress.monthKey);

    final accentColor = progress.isClaimed
        ? c.success
        : (progress.canClaim ? c.primary : c.primary);
    final borderColor = progress.canClaim
        ? c.primary.withValues(alpha: 0.45)
        : (progress.isClaimed ? c.success.withValues(alpha: 0.35) : c.border);

    return AppCard(
      key: const Key('monthly_challenge_card'),
      borderColor: borderColor,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: isDark ? 0.14 : 0.10),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.32),
                  ),
                ),
                alignment: Alignment.center,
                child: SvgPicture.asset(
                  assetPath,
                  width: 34,
                  height: 34,
                  placeholderBuilder: (_) => Icon(
                    Icons.workspace_premium_rounded,
                    color: accentColor,
                    size: 26,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.t('МЕСЯЧНЫЙ ВЫЗОВ', 'MONTHLY CHALLENGE'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.textMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      monthLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      emblemName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: iceSky.withValues(alpha: isDark ? 0.12 : 0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: iceSky.withValues(alpha: isDark ? 0.35 : 0.40),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.diamond_rounded, size: 13, color: iceColor),
                    const SizedBox(width: 4),
                    Text(
                      '+$kMonthlyChallengeRewardCrystals',
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  s.t('Выполнено дневных квестов', 'Daily quests completed'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.textSecondary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${progress.completedQuests} / $kMonthlyChallengeTargetQuests',
                style: TextStyle(
                  color: progress.isCompleted ? c.success : c.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress.ratio,
              minHeight: 8,
              backgroundColor: c.surfaceElevated,
              valueColor: AlwaysStoppedAnimation<Color>(
                progress.isCompleted ? c.success : c.primary,
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (progress.canClaim)
            Tactile3DButton(
              key: const Key('monthly_challenge_claim_btn'),
              height: 44,
              lipHeight: 3,
              borderRadius: 12,
              color: c.primary,
              foregroundColor: Colors.white,
              isLoading: isClaiming,
              onPressed: isClaiming ? null : onClaim,
              icon: Icons.card_giftcard_rounded,
              label: s.t('Забрать', 'Claim'),
            )
          else if (progress.isClaimed)
            Row(
              children: [
                Icon(Icons.verified_rounded, size: 17, color: c.success),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    s.t(
                      'Награда получена · Бейдж добавлен в профиль',
                      'Reward claimed · Badge added to your profile',
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: c.success,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            )
          else
            Text(
              s.t(
                'Осталось ${progress.remainingQuests} квестов до бейджа месяца и $kMonthlyChallengeRewardCrystals кристаллов.',
                '${progress.remainingQuests} more quests to unlock the monthly badge and $kMonthlyChallengeRewardCrystals crystals.',
              ),
              style: TextStyle(
                color: c.textSecondary,
                fontSize: 12,
                height: 1.35,
              ),
            ),
        ],
      ),
    );
  }
}
