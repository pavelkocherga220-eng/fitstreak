import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../models/achievement.dart';
import '../providers/streak_provider.dart';
import '../theme/app_theme.dart';

/// Экран достижений: чистая сетка 2xN в стиле FitStreak (Dark/Light).
class AchievementsScreen extends ConsumerWidget {
  const AchievementsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final state = ref.watch(streakProvider);
    final notifier = ref.read(streakProvider.notifier);
    final all = notifier.achievements;

    var unlockedCount = 0;
    for (final ach in all) {
      final isUnlocked = ach.isSecret
          ? state.unlockedAchievements.contains(ach.id)
          : state.regularUnlocked.contains(ach.id);
      if (isUnlocked) unlockedCount++;
    }

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        title: Text(s.t('Достижения', 'Achievements')),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text(
                s.t(
                  '$unlockedCount из ${all.length}',
                  '$unlockedCount of ${all.length} unlocked',
                ),
                style: TextStyle(
                  color: c.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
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
      body: GridView.builder(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.92,
        ),
        itemCount: all.length,
        itemBuilder: (context, index) {
          final ach = all[index];
          final unlocked = ach.isSecret
              ? state.unlockedAchievements.contains(ach.id)
              : state.regularUnlocked.contains(ach.id);
          return _AchievementCard(
            achievement: ach,
            unlocked: unlocked,
            useEmerald: index % 3 == 2,
            isWeeklyStreak: state.isWeeklyStreak,
          );
        },
      ),
    );
  }
}

class _AchievementCard extends StatelessWidget {
  final Achievement achievement;
  final bool unlocked;
  final bool useEmerald;
  final bool isWeeklyStreak;

  const _AchievementCard({
    required this.achievement,
    required this.unlocked,
    required this.useEmerald,
    required this.isWeeklyStreak,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final accent = useEmerald ? c.success : c.primary;

    final resolvedDesc = (!achievement.isSecret && achievement.requiredStreak > 1)
        ? s.streakAchievementDesc(
            achievement.requiredStreak,
            isWeekly: isWeeklyStreak,
          )
        : achievement.description;

    final title = unlocked
        ? achievement.title
        : (achievement.isSecret
              ? s.t('Секретный бейдж', 'Secret Badge')
              : achievement.title);
    final subtitle = unlocked
        ? resolvedDesc
        : (achievement.isSecret
              ? s.t('Закрыто · ???', 'Locked · ???')
              : resolvedDesc);

    return AppCard(
      padding: const EdgeInsets.all(14),
      borderColor: unlocked ? accent.withValues(alpha: 0.45) : c.border,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: unlocked
                  ? accent.withValues(alpha: 0.14)
                  : c.surfaceElevated,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: unlocked ? accent.withValues(alpha: 0.5) : c.border,
              ),
            ),
            child: Icon(
              unlocked
                  ? achievement.icon
                  : (achievement.isSecret
                        ? Icons.help_outline_rounded
                        : Icons.lock_outline_rounded),
              color: unlocked ? accent : c.textMuted,
              size: 26,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: unlocked ? c.textPrimary : c.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: c.textMuted, fontSize: 11, height: 1.3),
          ),
        ],
      ),
    );
  }
}
