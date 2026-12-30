import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../l10n/app_strings.dart';
import '../logic/league_engine.dart';
import '../models/league_division.dart';
import '../theme/app_theme.dart';
import 'cosmetic_backgrounds.dart';
import 'user_avatar.dart';

/// Металлический SVG-щит дивизиона с fallback-иконкой на случай отсутствия ассета.
class LeagueDivisionShield extends StatelessWidget {
  final LeagueDivision division;
  final double size;
  final bool dimmed;

  const LeagueDivisionShield({
    super.key,
    required this.division,
    this.size = 36,
    this.dimmed = false,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isDark = context.isDarkTheme;
    return Opacity(
      opacity: dimmed ? 0.45 : 1.0,
      child: SvgPicture.asset(
        division.badgeAssetPath,
        width: size,
        height: size,
        semanticsLabel: division.localizedTitle(s),
        placeholderBuilder: (_) => Icon(
          Icons.shield_rounded,
          size: size * 0.85,
          color: division.displayColor(isDark: isDark),
        ),
      ),
    );
  }
}

/// Олимпийский подиум Топ-3 (2 место слева, 1 по центру выше, 3 справа).
class LeagueOlympicPodium extends StatelessWidget {
  final List<LeagueMember> topThree;
  final Set<String> hiddenPhotoUids;
  final Set<String> hiddenNameUids;
  final ValueChanged<LeagueMember> onMemberTap;

  const LeagueOlympicPodium({
    super.key,
    required this.topThree,
    required this.hiddenPhotoUids,
    required this.hiddenNameUids,
    required this.onMemberTap,
  });

  @override
  Widget build(BuildContext context) {
    if (topThree.isEmpty) return const SizedBox.shrink();
    final isDark = context.isDarkTheme;

    // Порядок на подиуме: [2-е, 1-е, 3-е]
    final slots = <({LeagueMember member, int rank, double pedestalHeight, Color accent})>[
      if (topThree.length >= 2)
        (
          member: topThree[1],
          rank: 2,
          pedestalHeight: 68,
          accent: LeagueDivision.silver.displayColor(isDark: isDark),
        ),
      (
        member: topThree[0],
        rank: 1,
        pedestalHeight: 86,
        accent: LeagueDivision.gold.displayColor(isDark: isDark),
      ),
      if (topThree.length >= 3)
        (
          member: topThree[2],
          rank: 3,
          pedestalHeight: 56,
          accent: LeagueDivision.bronze.displayColor(isDark: isDark),
        ),
    ];

    return Container(
      key: const Key('league_podium'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(10, 14, 10, 0),
      decoration: BoxDecoration(
        color: context.appColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.appColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final slot in slots)
            Expanded(
              child: _PodiumColumn(
                member: slot.member,
                rank: slot.rank,
                pedestalHeight: slot.pedestalHeight,
                accent: slot.accent,
                photoHidden: hiddenPhotoUids.contains(slot.member.uid),
                nameHidden: hiddenNameUids.contains(slot.member.uid),
                onTap: slot.member.isMe ? null : () => onMemberTap(slot.member),
              ),
            ),
        ],
      ),
    );
  }
}

class _PodiumColumn extends StatelessWidget {
  final LeagueMember member;
  final int rank;
  final double pedestalHeight;
  final Color accent;
  final bool photoHidden;
  final bool nameHidden;
  final VoidCallback? onTap;

  const _PodiumColumn({
    required this.member,
    required this.rank,
    required this.pedestalHeight,
    required this.accent,
    required this.photoHidden,
    required this.nameHidden,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final displayName = nameHidden
        ? s.t('Участник', 'Participant')
        : member.userName;
    final label = member.isMe
        ? s.t('$displayName (вы)', '$displayName (You)')
        : displayName;
    final reward = rank <= leagueTopRewards.length
        ? leagueTopRewards[rank - 1]
        : 0;

    return Semantics(
      button: onTap != null,
      label: '$rank ${s.t("место", "place")}, $label, ${member.weeklyXp} XP',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (rank == 1)
                Icon(Icons.workspace_premium_rounded, size: 20, color: accent)
              else
                const SizedBox(height: 12),
              const SizedBox(height: 4),
              UserAvatar(
                uid: member.uid,
                displayName: displayName,
                avatarIndex: member.avatarIndex,
                avatarB64: member.avatarB64,
                avatarMime: member.avatarMime,
                avatarUpdatedAt: member.avatarUpdatedAt,
                isMe: member.isMe,
                photoHidden: photoHidden,
                accentColor: accent,
                borderWidth: 1.4,
                size: rank == 1 ? 48 : 40,
                frameId: member.equippedFrameId,
              ),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (CosmeticTitleBadgePill.resolve(member.equippedBadgeId) !=
                  null) ...[
                const SizedBox(height: 3),
                CosmeticTitleBadgePill(
                  badgeId: member.equippedBadgeId,
                  compact: true,
                ),
              ],
              const SizedBox(height: 2),
              Text(
                '${member.weeklyXp} XP',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: accent,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                height: pedestalHeight,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(12),
                  ),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.45),
                    width: 1.2,
                  ),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$rank',
                        style: TextStyle(
                          color: accent,
                          fontSize: rank == 1 ? 22 : 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      if (reward > 0)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.diamond_rounded,
                              size: 11,
                              color: context.isDarkTheme
                                  ? AppColors.sky
                                  : const Color(0xFF0369A1),
                            ),
                            const SizedBox(width: 2),
                            Text(
                              '+$reward',
                              style: TextStyle(
                                color: c.textSecondary,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
