import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../l10n/app_strings.dart';
import '../models/achievement.dart';
import '../models/achievement_tier.dart';
import '../providers/streak_provider.dart';
import '../theme/app_theme.dart';

/// Экран достижений в стиле Editorial Bento:
/// 7 многоуровневых линеек (1/5 → 5/5) с прогресс-барами, векторными SVG-бейджами
/// и кнопкой разовой выдачи кристаллов + сохранённые секретные достижения.
class AchievementsScreen extends ConsumerStatefulWidget {
  const AchievementsScreen({super.key});

  @override
  ConsumerState<AchievementsScreen> createState() => _AchievementsScreenState();
}

class _AchievementsScreenState extends ConsumerState<AchievementsScreen> {
  String? _claimingTrackId;

  Future<void> _handleClaim(String trackId) async {
    if (_claimingTrackId != null) return;
    setState(() => _claimingTrackId = trackId);
    try {
      final result =
          await ref.read(streakProvider.notifier).claimAchievementTier(trackId);
      if (!mounted || result.crystals <= 0) return;
      final s = AppStrings.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.t(
              'Уровень ${result.claimedTier}/5: +${result.crystals} кристаллов',
              'Tier ${result.claimedTier}/5: +${result.crystals} crystals',
            ),
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _claimingTrackId = null);
      } else {
        _claimingTrackId = null;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final state = ref.watch(streakProvider);
    final notifier = ref.read(streakProvider.notifier);
    final tiers = notifier.achievementTiers;
    final secrets =
        notifier.achievements.where((a) => a.isSecret).toList(growable: false);

    var reachedTiersTotal = 0;
    var maxTiersTotal = 0;
    var totalClaimableCrystals = 0;
    for (final p in tiers) {
      reachedTiersTotal += p.reachedTier;
      maxTiersTotal += p.totalTiers;
      totalClaimableCrystals += p.totalClaimableCrystals;
    }

    var unlockedSecretsCount = 0;
    for (final ach in secrets) {
      if (state.unlockedAchievements.contains(ach.id)) {
        unlockedSecretsCount++;
      }
    }

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        title: Text(s.t('Достижения', 'Achievements')),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: c.surfaceElevated,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: Border.all(color: c.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SvgPicture.asset(
                      'assets/icons/gem.svg',
                      width: 15,
                      height: 15,
                      placeholderBuilder: (_) => const Icon(
                        Icons.diamond_rounded,
                        size: 15,
                        color: AppColors.sky,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '${state.crystals}',
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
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
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          _SummaryHeroCard(
            reachedTiersTotal: reachedTiersTotal,
            maxTiersTotal: maxTiersTotal,
            totalClaimableCrystals: totalClaimableCrystals,
            unlockedSecretsCount: unlockedSecretsCount,
            totalSecretsCount: secrets.length,
          ),
          const SizedBox(height: 18),
          _SectionLabel(
            text: s.t('МНОГОУРОВНЕВЫЕ ЛИНЕЙКИ', 'MULTI-TIER TRACKS'),
          ),
          const SizedBox(height: 10),
          for (final progress in tiers) ...[
            _TierTrackCard(
              progress: progress,
              isWeeklyStreak: state.isWeeklyStreak,
              isDark: isDark,
              isBusy: _claimingTrackId == progress.track.id,
              onClaim: progress.canClaim
                  ? () => _handleClaim(progress.track.id)
                  : null,
            ),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 8),
          _SectionLabel(
            text: s.t('СЕКРЕТНЫЕ ДОСТИЖЕНИЯ', 'SECRET ACHIEVEMENTS'),
          ),
          const SizedBox(height: 10),
          for (final ach in secrets) ...[
            _SecretAchievementCard(
              achievement: ach,
              unlocked: state.unlockedAchievements.contains(ach.id),
              isWeeklyStreak: state.isWeeklyStreak,
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel({required this.text});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Text(
      text,
      style: TextStyle(
        color: c.textMuted,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.1,
      ),
    );
  }
}

class _SummaryHeroCard extends StatelessWidget {
  final int reachedTiersTotal;
  final int maxTiersTotal;
  final int totalClaimableCrystals;
  final int unlockedSecretsCount;
  final int totalSecretsCount;

  const _SummaryHeroCard({
    required this.reachedTiersTotal,
    required this.maxTiersTotal,
    required this.totalClaimableCrystals,
    required this.unlockedSecretsCount,
    required this.totalSecretsCount,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final ratio = maxTiersTotal <= 0
        ? 0.0
        : (reachedTiersTotal / maxTiersTotal).clamp(0.0, 1.0);

    return AppBentoCard(
      accentColor: totalClaimableCrystals > 0 ? c.primary : c.success,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  s.t('Уровни мастерства', 'Mastery Tiers'),
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: c.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: Border.all(
                    color: c.primary.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  '$reachedTiersTotal / $maxTiersTotal',
                  style: TextStyle(
                    color: c.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 8,
              backgroundColor: c.surface,
              valueColor: AlwaysStoppedAnimation<Color>(c.primary),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                s.t(
                  'Секретные: $unlockedSecretsCount из $totalSecretsCount',
                  'Secrets: $unlockedSecretsCount of $totalSecretsCount',
                ),
                style: TextStyle(
                  color: c.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (totalClaimableCrystals > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: c.success.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(
                      color: c.success.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SvgPicture.asset(
                        'assets/icons/gem.svg',
                        width: 13,
                        height: 13,
                        placeholderBuilder: (_) => Icon(
                          Icons.diamond_rounded,
                          size: 13,
                          color: c.success,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        s.t(
                          'Ждёт: +$totalClaimableCrystals',
                          'Ready: +$totalClaimableCrystals',
                        ),
                        style: TextStyle(
                          color: c.success,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TierTrackCard extends StatelessWidget {
  final AchievementTierProgress progress;
  final bool isWeeklyStreak;
  final bool isDark;
  final bool isBusy;
  final VoidCallback? onClaim;

  const _TierTrackCard({
    required this.progress,
    required this.isWeeklyStreak,
    required this.isDark,
    required this.isBusy,
    required this.onClaim,
  });

  Color _effectiveAccent(AppThemeColors c) {
    final base = Color(progress.track.accentColorValue);
    if (isDark) return base;
    // Чуть темним яркие акценты на светлом фоне ради читаемости текста/рамок.
    return Color.lerp(base, const Color(0xFF0F172A), 0.22) ?? base;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final accent = _effectiveAccent(c);
    final activeBorder = progress.canClaim
        ? accent.withValues(alpha: 0.65)
        : (progress.reachedTier > 0
            ? accent.withValues(alpha: 0.30)
            : c.border);

    final String goalLine;
    if (progress.isMaxed) {
      goalLine = s.t('Все 5 уровней пройдены', 'All 5 tiers completed');
    } else if (progress.canClaim) {
      goalLine = progress.track.localizedTierGoal(
        s,
        progress.nextClaimTier!,
        isWeeklyStreak: isWeeklyStreak,
      );
    } else {
      goalLine = progress.track.localizedTierGoal(
        s,
        progress.reachedTier + 1,
        isWeeklyStreak: isWeeklyStreak,
      );
    }

    final counterText = progress.reachedTier >= progress.totalTiers
        ? s.t('МАКС · ${progress.currentValue}', 'MAX · ${progress.currentValue}')
        : '${progress.currentValue} / ${progress.displayTarget}';

    return AppBentoCard(
      accentColor: (progress.canClaim || progress.reachedTier > 0) ? accent : null,
      borderColor: activeBorder,
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _TierVectorBadge(
                svgAsset: progress.track.svgIconAsset,
                accent: accent,
                reachedTier: progress.reachedTier,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Text(
                            progress.track.localizedTitle(s),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: c.textPrimary,
                              fontSize: 15,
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
                            color: progress.reachedTier > 0
                                ? accent.withValues(alpha: 0.14)
                                : c.surface,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            border: Border.all(
                              color: progress.reachedTier > 0
                                  ? accent.withValues(alpha: 0.45)
                                  : c.border,
                            ),
                          ),
                          child: Text(
                            '${progress.reachedTier}/5',
                            style: TextStyle(
                              color: progress.reachedTier > 0
                                  ? accent
                                  : c.textSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      goalLine,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 12,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  child: LinearProgressIndicator(
                    value: progress.progressRatio,
                    minHeight: 8,
                    backgroundColor: c.surface,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      progress.reachedTier > 0 ? accent : c.primary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                counterText,
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (var idx = 0; idx < achievementTierRewards.length; idx++) ...[
                if (idx > 0) const SizedBox(width: 6),
                Expanded(
                  child: _TierStepChip(
                    tierNumber: idx + 1,
                    reward: achievementTierRewards[idx],
                    isClaimed: (idx + 1) <= progress.claimedTier,
                    isReached: (idx + 1) <= progress.reachedTier,
                    accent: accent,
                  ),
                ),
              ],
            ],
          ),
          if (progress.canClaim) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: Key('claim_tier_${progress.track.id}'),
                onPressed: isBusy ? null : onClaim,
                style: FilledButton.styleFrom(
                  backgroundColor: c.primary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.button),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        s.t(
                          'Забрать +${progress.nextClaimReward}',
                          'Claim +${progress.nextClaimReward}',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    SvgPicture.asset(
                      'assets/icons/gem.svg',
                      width: 16,
                      height: 16,
                      placeholderBuilder: (_) => const Icon(
                        Icons.diamond_rounded,
                        size: 16,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TierStepChip extends StatelessWidget {
  final int tierNumber;
  final int reward;
  final bool isClaimed;
  final bool isReached;
  final Color accent;

  const _TierStepChip({
    required this.tierNumber,
    required this.reward,
    required this.isClaimed,
    required this.isReached,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final Color bg;
    final Color border;
    final Color fg;
    if (isClaimed) {
      bg = c.success.withValues(alpha: 0.14);
      border = c.success.withValues(alpha: 0.45);
      fg = c.success;
    } else if (isReached) {
      bg = accent.withValues(alpha: 0.14);
      border = accent.withValues(alpha: 0.55);
      fg = accent;
    } else {
      bg = c.surface;
      border = c.border;
      fg = c.textMuted;
    }

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.badge),
        border: Border.all(color: border),
      ),
      child: Center(
        child: isClaimed
            ? Icon(Icons.check_rounded, size: 14, color: fg)
            : Text(
                '+$reward',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: fg,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
      ),
    );
  }
}

/// Векторный SVG-бейдж с щитом и точками прогресса тира (1..5).
class _TierVectorBadge extends StatelessWidget {
  final String svgAsset;
  final Color accent;
  final int reachedTier;

  const _TierVectorBadge({
    required this.svgAsset,
    required this.accent,
    required this.reachedTier,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final active = reachedTier > 0;
    return SizedBox(
      width: 52,
      height: 54,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: const Size(52, 54),
            painter: _ShieldBadgePainter(
              fillColor: active
                  ? accent.withValues(alpha: 0.16)
                  : c.surface,
              strokeColor: active
                  ? accent.withValues(alpha: 0.72)
                  : c.border,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: SvgPicture.asset(
              svgAsset,
              width: 22,
              height: 22,
              colorFilter: active
                  ? null
                  : ColorFilter.mode(c.textMuted, BlendMode.srcIn),
              placeholderBuilder: (_) => Icon(
                Icons.military_tech_rounded,
                size: 22,
                color: active ? accent : c.textMuted,
              ),
            ),
          ),
          Positioned(
            bottom: 6,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 1; i <= 5; i++) ...[
                  if (i > 1) const SizedBox(width: 2),
                  Container(
                    width: 4,
                    height: 4,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i <= reachedTier
                          ? accent
                          : c.textMuted.withValues(alpha: 0.35),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ShieldBadgePainter extends CustomPainter {
  final Color fillColor;
  final Color strokeColor;

  const _ShieldBadgePainter({
    required this.fillColor,
    required this.strokeColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.5, 2)
      ..lineTo(w - 3, h * 0.18)
      ..lineTo(w - 3, h * 0.56)
      ..quadraticBezierTo(w - 3, h * 0.84, w * 0.5, h - 2)
      ..quadraticBezierTo(3, h * 0.84, 3, h * 0.56)
      ..lineTo(3, h * 0.18)
      ..close();

    final fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = strokeColor
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(path, fillPaint);
    canvas.drawPath(path, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _ShieldBadgePainter oldDelegate) =>
      oldDelegate.fillColor != fillColor ||
      oldDelegate.strokeColor != strokeColor;
}

class _SecretAchievementCard extends StatelessWidget {
  final Achievement achievement;
  final bool unlocked;
  final bool isWeeklyStreak;

  const _SecretAchievementCard({
    required this.achievement,
    required this.unlocked,
    required this.isWeeklyStreak,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final accent =
        context.isDarkTheme ? AppColors.violet : const Color(0xFF6D28D9);
    final svgPath = unlocked
        ? (achievement.id == 'night_owl'
            ? 'assets/icons/sparkles.svg'
            : 'assets/icons/bolt.svg')
        : 'assets/icons/shield.svg';

    final title = unlocked
        ? achievement.localizedTitle(s)
        : s.t('Секретный бейдж', 'Secret Badge');
    final subtitle = unlocked
        ? achievement.localizedDescription(s, isWeeklyStreak: isWeeklyStreak)
        : s.t('Закрыто · ???', 'Locked · ???');

    return AppCard(
      padding: const EdgeInsets.all(14),
      borderColor: unlocked ? accent.withValues(alpha: 0.5) : c.border,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: unlocked
                  ? accent.withValues(alpha: 0.14)
                  : c.surfaceElevated,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: unlocked ? accent.withValues(alpha: 0.45) : c.border,
              ),
            ),
            child: Center(
              child: SvgPicture.asset(
                svgPath,
                width: 22,
                height: 22,
                colorFilter: unlocked
                    ? null
                    : ColorFilter.mode(c.textMuted, BlendMode.srcIn),
                placeholderBuilder: (_) => Icon(
                  unlocked
                      ? achievement.icon
                      : Icons.help_outline_rounded,
                  size: 22,
                  color: unlocked ? accent : c.textMuted,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: unlocked ? c.textPrimary : c.textSecondary,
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
                    color: c.textMuted,
                    fontSize: 12,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            unlocked ? Icons.check_circle_rounded : Icons.lock_outline_rounded,
            size: 20,
            color: unlocked ? c.success : c.textMuted,
          ),
        ],
      ),
    );
  }
}
