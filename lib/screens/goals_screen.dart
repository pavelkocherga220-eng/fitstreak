import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../logic/goal_logic.dart' as goal_logic;
import '../models/daily_quest.dart';
import '../models/goal_config.dart';
import '../providers/streak_provider.dart';
import '../sound/sound_player.dart';
import '../theme/app_theme.dart';
import '../widgets/chest_opening_dialog.dart';

/// Экран «Цели и награды»:
/// недельная цель + сундук, умная адаптация, цель месяца и переключатель режима стрика.
class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});

  Future<void> _claimWeekly(BuildContext context, WidgetRef ref) async {
    final res = await ref.read(streakProvider.notifier).claimWeeklyGoalReward();
    if (res.xp <= 0 || !context.mounted) return;
    playSound('achievement');
    await showChestOpeningDialog(
      context,
      rarity: ChestRarity.epic,
      gems: res.crystals,
      xpReward: res.xp,
    );
  }

  Future<void> _claimMonthly(BuildContext context, WidgetRef ref) async {
    final res = await ref.read(streakProvider.notifier).claimMonthlyGoalReward();
    if (res.xp <= 0 || !context.mounted) return;
    playSound('achievement');
    await showChestOpeningDialog(
      context,
      rarity: ChestRarity.legendary,
      gems: res.crystals,
      xpReward: res.xp,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(streakProvider);
    final notifier = ref.read(streakProvider.notifier);
    final s = AppStrings.of(context);
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final now = DateTime.now();

    final config = state.goalConfig;
    final weekly = goal_logic.computeWeeklyProgress(state.sessions, config, now);
    final monthly = goal_logic.computeMonthlyProgress(state.sessions, config, now);
    final adaptation = goal_logic.evaluateGoalAdaptation(state.sessions, config, now);

    final remaining = (weekly.workoutsTarget - weekly.workoutsDone).clamp(0, 7);

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        title: Text(s.t('Цели и награды', 'Goals & Rewards')),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: c.border),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          // 1. НЕДЕЛЬНАЯ ЦЕЛЬ
          _SectionLabel(
            icon: Icons.local_fire_department_rounded,
            iconColor: c.primary,
            title: s.t('НЕДЕЛЬНАЯ ЦЕЛЬ', 'WEEKLY GOAL'),
          ),
          const SizedBox(height: 10),
          AppCard(
            padding: const EdgeInsets.all(18),
            borderColor: weekly.canClaim
                ? c.primary.withValues(alpha: 0.65)
                : c.border,
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: (weekly.isCompleted ? c.success : c.surfaceElevated)
                          .withValues(alpha: weekly.isCompleted ? 0.16 : 1.0),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: weekly.isCompleted
                            ? c.success.withValues(alpha: 0.55)
                            : c.border,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          weekly.isCompleted
                              ? Icons.check_rounded
                              : Icons.timelapse_rounded,
                          size: 13,
                          color: weekly.isCompleted ? c.success : c.textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          weekly.isCompleted
                              ? s.t('Выполнено!', 'Completed!')
                              : s.t(
                                  'Осталось $remaining',
                                  '$remaining left',
                                ),
                          style: TextStyle(
                            color: weekly.isCompleted
                                ? c.success
                                : c.textSecondary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: 136,
                  height: 136,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CustomPaint(
                        size: const Size(136, 136),
                        painter: _HeroGoalRingPainter(
                          progress: weekly.workoutsRatio,
                          color: weekly.isCompleted ? c.success : c.primary,
                          trackColor: isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : c.surfaceElevated,
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          RichText(
                            text: TextSpan(
                              children: [
                                TextSpan(
                                  text: '${weekly.workoutsDone}',
                                  style: TextStyle(
                                    color: c.textPrimary,
                                    fontSize: 32,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                TextSpan(
                                  text: ' / ${weekly.workoutsTarget}',
                                  style: TextStyle(
                                    color: c.textSecondary,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            s.t('тренировки', 'workouts'),
                            style: TextStyle(
                              color: c.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.local_fire_department_rounded,
                      color: c.primary,
                      size: 16,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      s.t(
                        'Серия целей: ${weekly.goalStreakWeeks} нед. подряд',
                        'Goal streak: ${weekly.goalStreakWeeks} wk in a row',
                      ),
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  s.t(
                    'Активность за неделю: ${weekly.activeMinutes} / ${weekly.minutesTarget} мин',
                    'Weekly activity: ${weekly.activeMinutes} / ${weekly.minutesTarget} min',
                  ),
                  style: TextStyle(color: c.textMuted, fontSize: 12),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: weekly.canClaim
                        ? () => _claimWeekly(context, ref)
                        : null,
                    icon: Icon(
                      weekly.isClaimed
                          ? Icons.check_circle_rounded
                          : Icons.card_giftcard_rounded,
                      size: 19,
                    ),
                    label: Text(
                      weekly.isClaimed
                          ? s.t('Сундук недели получен', 'Weekly chest claimed')
                          : (weekly.canClaim
                                ? s.t(
                                    'Забрать сундук (+${weekly.rewardXp} XP · +${weekly.rewardCrystals})',
                                    'Claim Chest (+${weekly.rewardXp} XP · +${weekly.rewardCrystals})',
                                  )
                                : s.t(
                                    'Награда: +${weekly.rewardXp} XP · +${weekly.rewardCrystals}',
                                    'Reward: +${weekly.rewardXp} XP · +${weekly.rewardCrystals}',
                                  )),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 2. УМНАЯ АДАПТАЦИЯ
          if (adaptation != null) ...[
            const SizedBox(height: 22),
            _SectionLabel(
              icon: Icons.auto_awesome_rounded,
              iconColor: c.warning,
              title: s.t('УМНАЯ АДАПТАЦИЯ', 'SMART ADAPTATION'),
            ),
            const SizedBox(height: 10),
            AppCard(
              padding: const EdgeInsets.all(16),
              borderColor: c.warning.withValues(alpha: 0.45),
              backgroundColor: c.warning.withValues(alpha: 0.06),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        adaptation.kind == goal_logic.GoalAdaptationKind.increase
                            ? Icons.trending_up_rounded
                            : Icons.spa_rounded,
                        color: c.warning,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.isEn ? adaptation.titleEn : adaptation.titleRu,
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.isEn ? adaptation.bodyEn : adaptation.bodyRu,
                    style: TextStyle(
                      color: c.textSecondary,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => notifier.dismissGoalAdaptation(),
                          child: Text(s.t('Оставить', 'Keep')),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () =>
                              notifier.acceptGoalAdaptation(adaptation),
                          child: Text(
                            adaptation.kind ==
                                    goal_logic.GoalAdaptationKind.increase
                                ? s.t('Повысить', 'Raise')
                                : s.t('Снизить', 'Adjust'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],

          // 3. ЦЕЛЬ МЕСЯЦА
          const SizedBox(height: 22),
          _SectionLabel(
            icon: Icons.calendar_month_rounded,
            iconColor: c.warning,
            title: s.t('ЦЕЛЬ МЕСЯЦА', 'MONTHLY GOAL'),
          ),
          const SizedBox(height: 10),
          AppCard(
            padding: const EdgeInsets.all(16),
            borderColor: monthly.canClaim
                ? c.success.withValues(alpha: 0.65)
                : c.border,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _MonthlyProgressBar(
                  label: s.t(
                    '${monthly.workoutsDone} / ${monthly.workoutsTarget} тренировок',
                    '${monthly.workoutsDone} / ${monthly.workoutsTarget} workouts',
                  ),
                  ratio: monthly.workoutsRatio,
                  color: c.success,
                ),
                const SizedBox(height: 12),
                _MonthlyProgressBar(
                  label: s.t(
                    '${monthly.activeMinutes} / ${monthly.minutesTarget} мин',
                    '${monthly.activeMinutes} / ${monthly.minutesTarget} min',
                  ),
                  ratio: monthly.minutesRatio,
                  color: c.success,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: c.warning.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: c.warning.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.emoji_events_rounded,
                            color: c.warning,
                            size: 14,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            s.t(
                              '+${monthly.rewardXp} XP · +${monthly.rewardCrystals} · Бейдж',
                              '+${monthly.rewardXp} XP · +${monthly.rewardCrystals} · Badge',
                            ),
                            style: TextStyle(
                              color: c.warning,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    if (monthly.canClaim)
                      ElevatedButton(
                        onPressed: () => _claimMonthly(context, ref),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(0, 38),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                        child: Text(s.t('Забрать', 'Claim')),
                      )
                    else if (monthly.isClaimed)
                      Text(
                        s.t('Получено', 'Claimed'),
                        style: TextStyle(
                          color: c.success,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),

          // 4. РЕЖИМ СТРИКА И РУЧНАЯ НАСТРОЙКА ПЛАНА
          const SizedBox(height: 22),
          _SectionLabel(
            icon: Icons.tune_rounded,
            iconColor: c.primary,
            title: s.t('РЕЖИМ СТРИКА И ПЛАН', 'STREAK MODE & PLAN'),
          ),
          const SizedBox(height: 10),
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.t('Как отсчитывать стрик', 'How to count your streak'),
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _ModeOptionButton(
                        icon: Icons.today_rounded,
                        title: s.t('Ежедневно', 'Daily'),
                        subtitle: s.t('Каждый день', 'Every day'),
                        selected: config.streakMode == StreakMode.daily,
                        onTap: () => notifier.updateGoalConfig(
                          config.copyWith(streakMode: StreakMode.daily),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ModeOptionButton(
                        icon: Icons.date_range_rounded,
                        title: s.t('Понедельно', 'Weekly'),
                        subtitle: s.t(
                          '${config.weeklyWorkoutsTarget} раз в нед.',
                          '${config.weeklyWorkoutsTarget}x / week',
                        ),
                        selected: config.streakMode == StreakMode.weekly,
                        onTap: () => notifier.updateGoalConfig(
                          config.copyWith(streakMode: StreakMode.weekly),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  config.streakMode == StreakMode.weekly
                      ? s.t(
                          'Выполняйте ${config.weeklyWorkoutsTarget} тренировок в любые удобные дни недели — выходные не сжигают стрик.',
                          'Complete ${config.weeklyWorkoutsTarget} workouts any days of the week — rest days never break your streak.',
                        )
                      : s.t(
                          'Классический режим: тренируйтесь каждый день (от 2 минут), а заморозка спасёт при пропуске дня.',
                          'Classic mode: train every day (2+ min), with Streak Freeze protecting a missed day.',
                        ),
                  style: TextStyle(
                    color: c.textSecondary,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                Divider(height: 1, color: c.border),
                const SizedBox(height: 14),
                Text(
                  s.t('Тренировок в неделю', 'Workouts per week'),
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (var n = 2; n <= 7; n++) ...[
                      Expanded(
                        child: _NumberChip(
                          label: '$n',
                          selected: config.weeklyWorkoutsTarget == n,
                          onTap: () => notifier.updateGoalConfig(
                            config.copyWith(weeklyWorkoutsTarget: n),
                          ),
                        ),
                      ),
                      if (n < 7) const SizedBox(width: 6),
                    ],
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  s.t('Активных минут в неделю', 'Active minutes per week'),
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final mins in const [30, 45, 60, 75, 90, 120, 150])
                      ChoiceChip(
                        label: Text(s.t('$mins мин', '${mins}m')),
                        selected: config.weeklyMinutesTarget == mins,
                        selectedColor: c.primary.withValues(alpha: 0.2),
                        side: BorderSide(
                          color: config.weeklyMinutesTarget == mins
                              ? c.primary
                              : c.border,
                        ),
                        labelStyle: TextStyle(
                          color: config.weeklyMinutesTarget == mins
                              ? c.primary
                              : c.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                        onSelected: (_) => notifier.updateGoalConfig(
                          config.copyWith(weeklyMinutesTarget: mins),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;

  const _SectionLabel({
    required this.icon,
    required this.iconColor,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Row(
      children: [
        Icon(icon, size: 15, color: iconColor),
        const SizedBox(width: 6),
        Text(
          title,
          style: TextStyle(
            color: c.textSecondary,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.0,
          ),
        ),
      ],
    );
  }
}

class _MonthlyProgressBar extends StatelessWidget {
  final String label;
  final double ratio;
  final Color color;

  const _MonthlyProgressBar({
    required this.label,
    required this.ratio,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              '${(ratio * 100).round()}%',
              style: TextStyle(
                color: color,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 7,
            backgroundColor: c.surfaceElevated,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}

class _ModeOptionButton extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _ModeOptionButton({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? c.primary.withValues(alpha: 0.12) : c.surfaceElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? c.primary : c.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: selected ? c.primary : c.textSecondary),
                const Spacer(),
                if (selected)
                  Icon(Icons.check_circle_rounded, size: 16, color: c.primary),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(color: c.textSecondary, fontSize: 11.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _NumberChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _NumberChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? c.primary : c.surfaceElevated,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: selected ? c.primary : c.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : c.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _HeroGoalRingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color trackColor;

  _HeroGoalRingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 10.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - stroke) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );

    final p = progress.clamp(0.0, 1.0);
    if (p <= 0.001) return;

    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * p,
      false,
      Paint()
        ..color = color.withValues(alpha: 0.38)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke + 6
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * p,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _HeroGoalRingPainter old) =>
      old.progress != progress || old.color != color || old.trackColor != trackColor;
}