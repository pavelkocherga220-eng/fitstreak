import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../providers/streak_provider.dart';
import '../theme/app_theme.dart';

enum _AnalyticsPeriod { week, month, all }

/// Экран Аналитики — Концепт 3 (Спортивный дашборд).
class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  _AnalyticsPeriod _period = _AnalyticsPeriod.week;

  String _formatMinutes(int totalSeconds, AppStrings s) {
    final mins = totalSeconds ~/ 60;
    if (mins >= 60) {
      final h = mins ~/ 60;
      final m = mins % 60;
      return s.t('$h ч $m мин', '${h}h ${m}m');
    }
    return s.t('$mins мин', '$mins min');
  }

  String _formatDate(DateTime? dt, AppStrings s) {
    if (dt == null) return s.t('Нет записей', 'No records');
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(target).inDays;
    if (diff == 0) return s.t('Сегодня', 'Today');
    if (diff == 1) return s.t('Вчера', 'Yesterday');
    return '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')}';
  }

  List<double> _buildTrendPoints(int weeklyXp, int totalWorkouts, int streak) {
    final base = math.max(1, weeklyXp).toDouble();
    final factor = switch (_period) {
      _AnalyticsPeriod.week => 1.0,
      _AnalyticsPeriod.month => 1.4,
      _AnalyticsPeriod.all => 1.8,
    };
    if (totalWorkouts == 0) {
      return const [0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1];
    }
    final sBoost = (streak.clamp(1, 7) / 7.0);
    return [
      (0.18 * factor).clamp(0.1, 0.95),
      (0.35 * factor).clamp(0.1, 0.95),
      (0.28 * factor + sBoost * 0.1).clamp(0.1, 0.95),
      (0.55 * factor).clamp(0.1, 0.95),
      (0.68 * factor).clamp(0.1, 0.95),
      (0.62 * factor + (base > 50 ? 0.12 : 0.0)).clamp(0.1, 0.95),
      (0.88 * sBoost + 0.12).clamp(0.2, 1.0),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final state = ref.watch(streakProvider);
    final notifier = ref.read(streakProvider.notifier);

    final targetGoal = switch (_period) {
      _AnalyticsPeriod.week => 5,
      _AnalyticsPeriod.month => 20,
      _AnalyticsPeriod.all => math.max(
        10,
        ((state.totalWorkoutsCompleted ~/ 10) + 1) * 10,
      ),
    };
    final doneCount = switch (_period) {
      _AnalyticsPeriod.week => math.min(state.streakCount, targetGoal),
      _AnalyticsPeriod.month => math.min(
        state.totalWorkoutsCompleted,
        targetGoal,
      ),
      _AnalyticsPeriod.all => state.totalWorkoutsCompleted,
    };
    final goalRatio = (doneCount / targetGoal).clamp(0.0, 1.0);
    final remaining = math.max(0, targetGoal - doneCount);
    final avgSeconds = state.totalWorkoutsCompleted > 0
        ? state.totalSecondsSpent ~/ state.totalWorkoutsCompleted
        : 0;
    final trendPoints = _buildTrendPoints(
      state.weeklyXp,
      state.totalWorkoutsCompleted,
      state.streakCount,
    );

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        title: Text(s.t('Аналитика', 'Analytics')),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: c.border),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          // Переключатель периода: Неделя / Месяц / Всё
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(AppRadius.button),
              border: Border.all(color: c.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _PeriodTab(
                    label: s.t('Неделя', 'Week'),
                    selected: _period == _AnalyticsPeriod.week,
                    onTap: () =>
                        setState(() => _period = _AnalyticsPeriod.week),
                  ),
                ),
                Expanded(
                  child: _PeriodTab(
                    label: s.t('Месяц', 'Month'),
                    selected: _period == _AnalyticsPeriod.month,
                    onTap: () =>
                        setState(() => _period = _AnalyticsPeriod.month),
                  ),
                ),
                Expanded(
                  child: _PeriodTab(
                    label: s.t('Всё', 'All'),
                    selected: _period == _AnalyticsPeriod.all,
                    onTap: () => setState(() => _period = _AnalyticsPeriod.all),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Карточка кольца цели
          AppCard(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                SizedBox(
                  width: 72,
                  height: 72,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CustomPaint(
                        size: const Size(72, 72),
                        painter: _GoalRingPainter(
                          progress: goalRatio,
                          activeColor: c.primary,
                          trackColor: c.surfaceElevated,
                        ),
                      ),
                      Text(
                        '${(goalRatio * 100).round()}%',
                        style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.t(
                          '$doneCount из $targetGoal тренировок',
                          '$doneCount of $targetGoal workouts',
                        ),
                        style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        remaining == 0
                            ? s.t('Цель выполнена!', 'Goal completed!')
                            : s.t(
                                'До цели осталось: $remaining',
                                '$remaining left to reach your goal',
                              ),
                        style: TextStyle(
                          color: remaining == 0 ? c.success : c.textSecondary,
                          fontSize: 13,
                          fontWeight: remaining == 0
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Линейный график прогресса XP и времени
          AppCard(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      s.t('Прогресс XP и времени', 'XP & Time Trend'),
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${state.weeklyXp} XP',
                      style: TextStyle(
                        color: c.primary,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                SizedBox(
                  height: 130,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _AreaLineChartPainter(
                      points: trendPoints,
                      lineColor: c.primary,
                      gridColor: c.border,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Сводка активности
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.t('Сводка активности', 'Activity Summary'),
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                _ActivityLogRow(
                  title: state.selectedWorkoutType,
                  subtitle: _formatDate(state.lastCompletionDate, s),
                  trailing: _formatMinutes(state.totalSecondsSpent, s),
                ),
                Divider(height: 20, color: c.border),
                _ActivityLogRow(
                  title: s.t('Средняя тренировка', 'Average session'),
                  subtitle: s.t(
                    'Всего: ${state.totalWorkoutsCompleted}',
                    'Total: ${state.totalWorkoutsCompleted}',
                  ),
                  trailing: _formatMinutes(avgSeconds, s),
                ),
                Divider(height: 20, color: c.border),
                _ActivityLogRow(
                  title: s.t('Лучший стрик', 'Best streak'),
                  subtitle: s.t(
                    'Уровень ${notifier.level}',
                    'Level ${notifier.level}',
                  ),
                  trailing: s.t(
                    '${state.maxStreak} дн.',
                    '${state.maxStreak}d',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PeriodTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _PeriodTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.badge),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? c.surfaceElevated : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.badge),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: selected ? c.textPrimary : c.textSecondary,
            fontSize: 13,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _ActivityLogRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final String trailing;

  const _ActivityLogRow({
    required this.title,
    required this.subtitle,
    required this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(color: c.textSecondary, fontSize: 12),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: c.surfaceElevated,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: c.border),
          ),
          child: Text(
            trailing,
            style: TextStyle(
              color: c.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _GoalRingPainter extends CustomPainter {
  final double progress;
  final Color activeColor;
  final Color trackColor;

  _GoalRingPainter({
    required this.progress,
    required this.activeColor,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - 10) / 2;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7,
    );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress.clamp(0.0, 1.0),
      false,
      Paint()
        ..color = activeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _GoalRingPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _AreaLineChartPainter extends CustomPainter {
  final List<double> points;
  final Color lineColor;
  final Color gridColor;

  _AreaLineChartPainter({
    required this.points,
    required this.lineColor,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = size.height * (i / 3);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final stepX = size.width / (points.length - 1);
    final coords = <Offset>[
      for (var i = 0; i < points.length; i++)
        Offset(i * stepX, size.height * (1.0 - points[i].clamp(0.05, 0.95))),
    ];

    final linePath = Path()..moveTo(coords.first.dx, coords.first.dy);
    for (var i = 0; i < coords.length - 1; i++) {
      final p0 = coords[i];
      final p1 = coords[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      linePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    final fillPath = Path.from(linePath)
      ..lineTo(coords.last.dx, size.height)
      ..lineTo(coords.first.dx, size.height)
      ..close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            lineColor.withValues(alpha: 0.28),
            lineColor.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    canvas.drawPath(
      linePath,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );

    final last = coords.last;
    canvas.drawCircle(last, 4.5, Paint()..color = lineColor);
  }

  @override
  bool shouldRepaint(covariant _AreaLineChartPainter oldDelegate) =>
      oldDelegate.points != points;
}
