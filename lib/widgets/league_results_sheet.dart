import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../logic/league_engine.dart';
import '../models/league_division.dart';
import '../theme/app_theme.dart';
import 'league_podium.dart';
import 'tactile_button.dart';

/// Экран/модалка итогов завершённого UTC-сезона лиги.
Future<void> showLeagueResultsSheet({
  required BuildContext context,
  required LeagueSeasonSummary summary,
  required Future<void> Function() onDismiss,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.appColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => _LeagueResultsSheetBody(
      summary: summary,
      onContinue: () async {
        await onDismiss();
        if (sheetCtx.mounted) Navigator.pop(sheetCtx);
      },
    ),
  );
}

class _LeagueResultsSheetBody extends StatelessWidget {
  final LeagueSeasonSummary summary;
  final VoidCallback onContinue;

  const _LeagueResultsSheetBody({
    required this.summary,
    required this.onContinue,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final prevDiv = LeagueDivision.fromId(summary.previousDivision);
    final nextDiv = LeagueDivision.fromId(summary.newDivision);

    final (String headline, Color accent, IconData badgeIcon) =
        switch (summary.outcome) {
      'promoted' => (
          s.t('Повышение в дивизионе!', 'Division promoted!'),
          c.success,
          Icons.trending_up_rounded,
        ),
      'demoted' => (
          s.t('Итоги недели', 'Weekly results'),
          c.warning,
          Icons.trending_down_rounded,
        ),
      _ => (
          s.t('Позиция сохранена!', 'Division held!'),
          c.primary,
          Icons.verified_rounded,
        ),
    };

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 18),
              decoration: BoxDecoration(
                color: c.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: accent.withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(badgeIcon, size: 16, color: accent),
                  const SizedBox(width: 6),
                  Text(
                    s.t(
                      'Сезон ${summary.effectiveKey}',
                      'Season ${summary.effectiveKey}',
                    ),
                    style: TextStyle(
                      color: accent,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              headline,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Column(
                  children: [
                    LeagueDivisionShield(division: prevDiv, size: 52),
                    const SizedBox(height: 6),
                    Text(
                      prevDiv.localizedShortTitle(s),
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Icon(
                    Icons.arrow_forward_rounded,
                    color: accent,
                    size: 26,
                  ),
                ),
                Column(
                  children: [
                    LeagueDivisionShield(division: nextDiv, size: 60),
                    const SizedBox(height: 6),
                    Text(
                      nextDiv.localizedShortTitle(s),
                      style: TextStyle(
                        color: nextDiv.displayColor(isDark: isDark),
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: _SummaryStatCard(
                    label: s.t('Место', 'Rank'),
                    value: '#${summary.rank}',
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SummaryStatCard(
                    label: s.t('Опыт недели', 'Weekly XP'),
                    value: '${summary.weeklyXp} XP',
                    color: c.warning,
                  ),
                ),
                if (summary.rewardCrystals > 0) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: _SummaryStatCard(
                      label: s.t('Награда', 'Reward'),
                      value: '+${summary.rewardCrystals}',
                      icon: Icons.diamond_rounded,
                      color: context.isDarkTheme
                          ? AppColors.sky
                          : const Color(0xFF0369A1),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 22),
            Tactile3DButton(
              onPressed: onContinue,
              color: c.primary,
              label: s.t('Продолжить', 'Continue'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryStatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final IconData? icon;

  const _SummaryStatCard({
    required this.label,
    required this.value,
    required this.color,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: c.surfaceElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.border),
      ),
      child: Column(
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: c.textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: color),
                const SizedBox(width: 3),
              ],
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    style: TextStyle(
                      color: color,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
