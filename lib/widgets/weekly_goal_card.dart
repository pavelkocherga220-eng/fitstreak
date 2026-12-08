import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../logic/goal_logic.dart' as goal_logic;
import '../models/goal_config.dart';
import '../providers/streak_provider.dart';
import '../screens/goals_screen.dart';
import '../theme/app_theme.dart';

/// Компактная премиальная карточка «Цель недели» на главном экране «Путь».
class WeeklyGoalCard extends ConsumerWidget {
  const WeeklyGoalCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(streakProvider);
    final s = AppStrings.of(context);
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final now = DateTime.now();

    final weekly = goal_logic.computeWeeklyProgress(
      state.sessions,
      state.goalConfig,
      now,
    );
    final adaptation = goal_logic.evaluateGoalAdaptation(
      state.sessions,
      state.goalConfig,
      now,
    );
    final isWeeklyStreak = state.goalConfig.streakMode == StreakMode.weekly;
    final todayIdx = (now.weekday - 1).clamp(0, 6);
    final dayLabels = s.isEn
        ? const ['M', 'T', 'W', 'T', 'F', 'S', 'S']
        : const ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

    void openGoals() {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const GoalsScreen()),
      );
    }

    return AppCard(
      onTap: openGoals,
      padding: const EdgeInsets.all(16),
      borderColor: weekly.canClaim
          ? c.primary.withValues(alpha: 0.65)
          : c.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Заголовок и плашка награды (адаптивно без переполнения на узких экранах)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          s.t('ЦЕЛЬ НЕДЕЛИ', 'WEEKLY GOAL'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: c.textMuted,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: (isWeeklyStreak ? c.success : c.primary)
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            isWeeklyStreak
                                ? s.t('Неделя', 'Weekly')
                                : s.t('День', 'Daily'),
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: isWeeklyStreak ? c.success : c.primary,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      s.t('Цель недели', 'Weekly Goal'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: weekly.canClaim
                      ? c.primary
                      : (weekly.isClaimed
                            ? c.success.withValues(alpha: 0.14)
                            : c.primary.withValues(alpha: 0.12)),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: weekly.canClaim
                        ? c.primary
                        : (weekly.isClaimed
                              ? c.success.withValues(alpha: 0.45)
                              : c.warning.withValues(alpha: 0.55)),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      weekly.isClaimed
                          ? Icons.check_rounded
                          : Icons.card_giftcard_rounded,
                      size: 14,
                      color: weekly.canClaim
                          ? Colors.white
                          : (weekly.isClaimed ? c.success : c.primary),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      weekly.canClaim
                          ? s.t('Забрать!', 'Claim!')
                          : (weekly.isClaimed
                                ? s.t('Получено', 'Claimed')
                                : '+${weekly.rewardXp} XP · ${weekly.rewardCrystals}'),
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        color: weekly.canClaim
                            ? Colors.white
                            : (weekly.isClaimed ? c.success : c.textPrimary),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (!weekly.canClaim && !weekly.isClaimed) ...[
                      const SizedBox(width: 3),
                      const Icon(
                        Icons.diamond_rounded,
                        size: 12,
                        color: Color(0xFF38BDF8),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // Два блока прогресса: кольцо тренировок и шкала минут
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: c.surfaceElevated,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: c.border),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 58,
                          height: 58,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              CustomPaint(
                                size: const Size(58, 58),
                                painter: _MiniGoalRingPainter(
                                  progress: weekly.workoutsRatio,
                                  color: weekly.isCompleted
                                      ? c.success
                                      : c.primary,
                                  trackColor: isDark
                                      ? Colors.white.withValues(alpha: 0.08)
                                      : c.border,
                                ),
                              ),
                              RichText(
                                text: TextSpan(
                                  children: [
                                    TextSpan(
                                      text: '${weekly.workoutsDone}',
                                      style: TextStyle(
                                        color: c.textPrimary,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    TextSpan(
                                      text: '/${weekly.workoutsTarget}',
                                      style: TextStyle(
                                        color: c.textSecondary,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          s.t('Тренировки', 'Workouts'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: c.textSecondary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: c.surfaceElevated,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: c.border),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        RichText(
                          text: TextSpan(
                            children: [
                              TextSpan(
                                text: '${weekly.activeMinutes}',
                                style: TextStyle(
                                  color: c.textPrimary,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              TextSpan(
                                text: s.t(
                                  ' / ${weekly.minutesTarget} мин',
                                  ' / ${weekly.minutesTarget} min',
                                ),
                                style: TextStyle(
                                  color: c.textSecondary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: weekly.minutesRatio,
                            minHeight: 7,
                            backgroundColor: isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : c.border,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              c.success,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          s.t('Активность', 'Active time'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: c.textSecondary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Недельная лента Пн–Вс
          Row(
            children: [
              for (var i = 0; i < 7; i++) ...[
                Expanded(
                  child: _WeekDayBadge(
                    label: dayLabels[i],
                    done: weekly.completedDayIndices.contains(i),
                    isToday: i == todayIdx,
                  ),
                ),
                if (i < 6) const SizedBox(width: 5),
              ],
            ],
          ),

          // Умная подсказка тренера (если есть повод адаптировать цель)
          if (adaptation != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: c.warning.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: c.warning.withValues(alpha: 0.38),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.bolt_rounded, color: c.warning, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.isEn
                          ? '${adaptation.titleEn}: ${adaptation.suggestedWorkouts}/wk?'
                          : '${adaptation.titleRu}: ${adaptation.suggestedWorkouts}/нед?',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    s.t('Настроить', 'Adjust'),
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      color: c.warning,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: c.warning, size: 16),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WeekDayBadge extends StatelessWidget {
  final String label;
  final bool done;
  final bool isToday;

  const _WeekDayBadge({
    required this.label,
    required this.done,
    required this.isToday,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final borderColor = done
        ? c.primary.withValues(alpha: 0.7)
        : (isToday ? c.success.withValues(alpha: 0.75) : c.border);
    final bgColor = done
        ? c.primary.withValues(alpha: 0.12)
        : (isToday ? c.success.withValues(alpha: 0.12) : c.surfaceElevated);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: isToday || done ? 1.2 : 1),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done
                  ? c.primary
                  : (isToday
                        ? c.success.withValues(alpha: 0.28)
                        : Colors.transparent),
              border: Border.all(
                color: done
                    ? c.primary
                    : (isToday ? c.success : c.textMuted.withValues(alpha: 0.45)),
                width: 1.3,
              ),
            ),
            child: done
                ? const Icon(Icons.check_rounded, size: 12, color: Colors.white)
                : (isToday
                      ? Center(
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: c.success,
                              shape: BoxShape.circle,
                            ),
                          ),
                        )
                      : null),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              color: done || isToday ? c.textPrimary : c.textMuted,
              fontSize: 10.5,
              fontWeight: done || isToday ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniGoalRingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color trackColor;

  _MiniGoalRingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 5.5;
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
        ..color = color.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke + 3
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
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
  bool shouldRepaint(covariant _MiniGoalRingPainter old) =>
      old.progress != progress || old.color != color || old.trackColor != trackColor;
}