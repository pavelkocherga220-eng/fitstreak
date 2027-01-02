import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';
import 'mascot_companion.dart';

/// Короткий (`1.5–2.5` с) эмоциональный ритуал победы после сохранения тренировки
/// и до раскрытия [VictoryStoryCard]: зажигание огня стрика (`N -> N+1`), хаптик,
/// ролл-ап `+XP` и краткая сводка открытых квестов/сундуков.
/// Тап по любому месту экрана мгновенно пропускает ритуал.
class VictoryRitualOverlay extends StatefulWidget {
  final int previousStreak;
  final int streakCount;
  final bool isWeeklyStreak;
  final int earnedXp;
  final bool boostApplied;
  final int completedQuestsCount;
  final int readyChestsCount;
  final int? unlockedCourseChestCrystals;
  final bool leveledUp;
  final int currentLevel;
  final Duration duration;
  final VoidCallback onCompleted;

  const VictoryRitualOverlay({
    super.key,
    required this.previousStreak,
    required this.streakCount,
    required this.isWeeklyStreak,
    required this.earnedXp,
    this.boostApplied = false,
    this.completedQuestsCount = 0,
    this.readyChestsCount = 0,
    this.unlockedCourseChestCrystals,
    this.leveledUp = false,
    this.currentLevel = 1,
    this.duration = const Duration(milliseconds: 2200),
    required this.onCompleted,
  });

  @override
  State<VictoryRitualOverlay> createState() => _VictoryRitualOverlayState();
}

class _VictoryRitualOverlayState extends State<VictoryRitualOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _reducedMotionTimer;
  bool _started = false;
  bool _finished = false;
  bool _ignitionHapticFired = false;
  bool _disableAnimations = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    )
      ..addListener(() {
        if (!_ignitionHapticFired && _controller.value >= 0.35) {
          _ignitionHapticFired = true;
          HapticFeedback.mediumImpact();
        }
      })
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _finish();
        }
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (_started) return;
    _started = true;

    if (_disableAnimations) {
      _controller.value = 1.0;
      _reducedMotionTimer = Timer(
        const Duration(milliseconds: 100),
        _finish,
      );
    } else {
      HapticFeedback.lightImpact();
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _reducedMotionTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _skipImmediately() {
    HapticFeedback.selectionClick();
    _finish();
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    _reducedMotionTimer?.cancel();
    if (_controller.isAnimating) {
      _controller.stop();
    }
    widget.onCompleted();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final streakDidIgnite = widget.streakCount > widget.previousStreak;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _skipImmediately();
      },
      child: GestureDetector(
        key: const Key('victory_ritual_overlay'),
        behavior: HitTestBehavior.opaque,
        onTap: _skipImmediately,
        child: Scaffold(
          backgroundColor: c.bg,
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 20,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (constraints.maxHeight - 40).clamp(0.0, 4000.0),
                    ),
                    child: AnimatedBuilder(
                      animation: _controller,
                      builder: (context, _) {
                        final t = _disableAnimations ? 1.0 : _controller.value;
                        final ignited = t >= 0.35;
                        final displayedStreak =
                            (streakDidIgnite && !ignited)
                                ? widget.previousStreak
                                : widget.streakCount;
                        final xpT = ((t - 0.15) / 0.65).clamp(0.0, 1.0);
                        final easedXpT = Curves.easeOutCubic.transform(xpT);
                        final displayedXp =
                            (widget.earnedXp * easedXpT).round();

                        final flameScale = _disableAnimations
                            ? 1.0
                            : (ignited
                                ? 1.0 +
                                    0.14 *
                                        math.sin(
                                          ((t - 0.35) / 0.35).clamp(0.0, 1.0) *
                                              math.pi,
                                        )
                                : 0.88 + 0.12 * (t / 0.35));

                        final statusLabel = streakDidIgnite
                            ? s.t('СТРИК ЗАЖЖЁН', 'STREAK IGNITED')
                            : s.t('СЕРИЯ ЖИВА', 'STREAK ALIVE');

                        return Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: c.primary.withValues(
                                  alpha: isDark ? 0.18 : 0.12,
                                ),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: c.primary.withValues(alpha: 0.45),
                                ),
                              ),
                              child: Text(
                                statusLabel,
                                style: TextStyle(
                                  color: c.primary,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.1,
                                ),
                              ),
                            ),
                            const SizedBox(height: 20),
                            Transform.scale(
                              scale: flameScale,
                              child: Container(
                                key: const Key('victory_ritual_flame'),
                                width: 116,
                                height: 116,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: RadialGradient(
                                    colors: [
                                      (ignited ? c.warning : c.primary)
                                          .withValues(alpha: ignited ? 0.34 : 0.16),
                                      c.primary.withValues(alpha: 0.04),
                                      Colors.transparent,
                                    ],
                                  ),
                                  border: Border.all(
                                    color: (ignited ? c.warning : c.primary)
                                        .withValues(alpha: ignited ? 0.72 : 0.35),
                                    width: 2.2,
                                  ),
                                ),
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Icon(
                                      Icons.local_fire_department_rounded,
                                      size: 64,
                                      color: ignited ? c.primary : c.textMuted,
                                    ),
                                    if (ignited)
                                      Positioned(
                                        right: 12,
                                        bottom: 12,
                                        child: MascotCompanion(
                                          pose: 'bear_victory',
                                          size: 32,
                                          animate: false,
                                          fallback: const SizedBox.shrink(),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              '$displayedStreak',
                              key: const Key('victory_ritual_streak_value'),
                              style: TextStyle(
                                color: c.textPrimary,
                                fontSize: 56,
                                fontWeight: FontWeight.w900,
                                height: 1.0,
                                letterSpacing: -2.0,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              s.streakLong(
                                displayedStreak,
                                isWeekly: widget.isWeeklyStreak,
                              ),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: c.textSecondary,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 22),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: c.surface,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: c.primary.withValues(alpha: 0.42),
                                ),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.bolt_rounded,
                                      color: c.primary,
                                      size: 22,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      '+$displayedXp XP',
                                      key: const Key('victory_ritual_xp_value'),
                                      style: TextStyle(
                                        color: c.textPrimary,
                                        fontSize: 22,
                                        fontWeight: FontWeight.w800,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    if (widget.boostApplied) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color:
                                              c.warning.withValues(alpha: 0.2),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          '2x',
                                          style: TextStyle(
                                            color: c.warning,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            if (widget.completedQuestsCount > 0 ||
                                widget.readyChestsCount > 0 ||
                                (widget.unlockedCourseChestCrystals ?? 0) > 0 ||
                                widget.leveledUp) ...[
                              const SizedBox(height: 16),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                alignment: WrapAlignment.center,
                                children: [
                                  if (widget.completedQuestsCount > 0)
                                    _RitualSummaryChip(
                                      icon: Icons.task_alt_rounded,
                                      color: c.success,
                                      label: s.t(
                                        'Квесты: +${widget.completedQuestsCount}',
                                        'Quests: +${widget.completedQuestsCount}',
                                      ),
                                    ),
                                  if (widget.readyChestsCount > 0)
                                    _RitualSummaryChip(
                                      icon: Icons.card_giftcard_rounded,
                                      color: c.warning,
                                      label: s.t(
                                        'Сундуки: ${widget.readyChestsCount}',
                                        'Chests: ${widget.readyChestsCount}',
                                      ),
                                    ),
                                  if ((widget.unlockedCourseChestCrystals ?? 0) >
                                      0)
                                    _RitualSummaryChip(
                                      icon: Icons.diamond_rounded,
                                      color: const Color(0xFF38BDF8),
                                      label: s.t(
                                        'Сундук курса: +${widget.unlockedCourseChestCrystals}',
                                        'Course chest: +${widget.unlockedCourseChestCrystals}',
                                      ),
                                    ),
                                  if (widget.leveledUp)
                                    _RitualSummaryChip(
                                      icon: Icons.trending_up_rounded,
                                      color: c.primary,
                                      label: s.t(
                                        'Уровень ${widget.currentLevel}',
                                        'Level ${widget.currentLevel}',
                                      ),
                                    ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 28),
                            Text(
                              s.t(
                                'Нажмите в любом месте, чтобы продолжить',
                                'Tap anywhere to continue',
                              ),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: c.textMuted,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _RitualSummaryChip extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;

  const _RitualSummaryChip({
    required this.icon,
    required this.color,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
