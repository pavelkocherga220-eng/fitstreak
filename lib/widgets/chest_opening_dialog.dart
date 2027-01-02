import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_strings.dart';
import '../models/daily_quest.dart';
import '../theme/app_theme.dart';

/// Открывает полноэкранный модал анимации сундука под конкретный грейд.
Future<void> showChestOpeningDialog(
  BuildContext context, {
  required ChestRarity rarity,
  required int gems,
  required int xpReward,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black.withValues(alpha: 0.90),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, _, _) =>
        _ChestOpeningOverlay(rarity: rarity, gems: gems, xpReward: xpReward),
    transitionBuilder: (ctx, anim, _, child) =>
        FadeTransition(opacity: anim, child: child),
  );
}

class _ChestVisualConfig {
  final String tierRu;
  final String tierEn;
  final Color bodyDark;
  final Color bodyColor;
  final Color bodyHighlight;
  final Color trimShadow;
  final Color trimColor;
  final Color trimHighlight;
  final Color glowColor;
  final Color secondaryGlow;
  final Duration duration;
  final int particleCount;

  const _ChestVisualConfig({
    required this.tierRu,
    required this.tierEn,
    required this.bodyDark,
    required this.bodyColor,
    required this.bodyHighlight,
    required this.trimShadow,
    required this.trimColor,
    required this.trimHighlight,
    required this.glowColor,
    required this.secondaryGlow,
    required this.duration,
    required this.particleCount,
  });

  static _ChestVisualConfig of(ChestRarity rarity) {
    switch (rarity) {
      case ChestRarity.common:
        return const _ChestVisualConfig(
          tierRu: 'БРОНЗОВЫЙ СУНДУК',
          tierEn: 'BRONZE CHEST',
          bodyDark: Color(0xFF281A12),
          bodyColor: Color(0xFF4A3426),
          bodyHighlight: Color(0xFF6B4D3A),
          trimShadow: Color(0xFF7D491B),
          trimColor: Color(0xFFCD7F32),
          trimHighlight: Color(0xFFF3BA7A),
          glowColor: Color(0xFFE09F5A),
          secondaryGlow: Color(0xFFFFD59E),
          duration: Duration(milliseconds: 800),
          particleCount: 16,
        );
      case ChestRarity.rare:
        return const _ChestVisualConfig(
          tierRu: 'СЕРЕБРЯНЫЙ СУНДУК',
          tierEn: 'SILVER CHEST',
          bodyDark: Color(0xFF151B24),
          bodyColor: Color(0xFF2B3442),
          bodyHighlight: Color(0xFF435066),
          trimShadow: Color(0xFF475569),
          trimColor: Color(0xFFA8B8CC),
          trimHighlight: Color(0xFFF1F5F9),
          glowColor: Color(0xFF10B981),
          secondaryGlow: Color(0xFF34D399),
          duration: Duration(milliseconds: 1200),
          particleCount: 24,
        );
      case ChestRarity.epic:
        return const _ChestVisualConfig(
          tierRu: 'ЗОЛОТОЙ СУНДУК',
          tierEn: 'GOLD CHEST',
          bodyDark: Color(0xFF221709),
          bodyColor: Color(0xFF423114),
          bodyHighlight: Color(0xFF6A4E1E),
          trimShadow: Color(0xFF9A5B06),
          trimColor: Color(0xFFF59E0B),
          trimHighlight: Color(0xFFFEF08A),
          glowColor: Color(0xFFFF5A36),
          secondaryGlow: Color(0xFFFBBF24),
          duration: Duration(milliseconds: 1800),
          particleCount: 34,
        );
      case ChestRarity.legendary:
        return const _ChestVisualConfig(
          tierRu: 'ЛЕГЕНДАРНЫЙ СУНДУК',
          tierEn: 'LEGENDARY CHEST',
          bodyDark: Color(0xFF0C1018),
          bodyColor: Color(0xFF1A202E),
          bodyHighlight: Color(0xFF2F3A52),
          trimShadow: Color(0xFF0369A1),
          trimColor: Color(0xFF38BDF8),
          trimHighlight: Color(0xFFE0F2FE),
          glowColor: Color(0xFFFF5A36),
          secondaryGlow: Color(0xFF38BDF8),
          duration: Duration(milliseconds: 2400),
          particleCount: 44,
        );
    }
  }
}

class _ParticleSeed {
  final double angle;
  final double speed;
  final double gravity;
  final double spin;
  final double size;
  final int shapeKind; // 0 = diamond shard, 1 = confetti ribbon, 2 = spark orb
  final bool useSecondary;
  final bool isWhiteCore;

  const _ParticleSeed({
    required this.angle,
    required this.speed,
    required this.gravity,
    required this.spin,
    required this.size,
    required this.shapeKind,
    required this.useSecondary,
    required this.isWhiteCore,
  });

  static List<_ParticleSeed> generate(int count, ChestRarity rarity) {
    final rng = math.Random(rarity.index * 997 + 42);
    return List<_ParticleSeed>.generate(count, (i) {
      // Fan upward (-pi * 0.92 .. -pi * 0.08) with a few wider bursts
      final isWide = i % 5 == 0;
      final baseAngle = isWide
          ? -math.pi * (0.05 + rng.nextDouble() * 0.90)
          : -math.pi * (0.16 + rng.nextDouble() * 0.68);
      final speedScale = switch (rarity) {
        ChestRarity.common => 0.82,
        ChestRarity.rare => 1.0,
        ChestRarity.epic => 1.15,
        ChestRarity.legendary => 1.30,
      };
      return _ParticleSeed(
        angle: baseAngle,
        speed: (125.0 + rng.nextDouble() * 145.0) * speedScale,
        gravity: 220.0 + rng.nextDouble() * 150.0,
        spin: (rng.nextDouble() - 0.5) * 14.0,
        size: (3.2 + rng.nextDouble() * 4.2) *
            (rarity == ChestRarity.legendary ? 1.15 : 1.0),
        shapeKind: i % 3,
        useSecondary: i.isOdd,
        isWhiteCore: i % 7 == 0,
      );
    }, growable: false);
  }
}

enum _ChestPhase { ready, opening, claimed }

class _ChestOpeningOverlay extends StatefulWidget {
  final ChestRarity rarity;
  final int gems;
  final int xpReward;

  const _ChestOpeningOverlay({
    required this.rarity,
    required this.gems,
    required this.xpReward,
  });

  @override
  State<_ChestOpeningOverlay> createState() => _ChestOpeningOverlayState();
}

class _ChestOpeningOverlayState extends State<_ChestOpeningOverlay>
    with TickerProviderStateMixin {
  late final _ChestVisualConfig _cfg;
  late final List<_ParticleSeed> _particles;
  late final AnimationController _idleCtrl;
  late final AnimationController _openCtrl;
  late final AnimationController _claimCtrl;

  _ChestPhase _phase = _ChestPhase.ready;
  int _hapticStage = 0;

  @override
  void initState() {
    super.initState();
    _cfg = _ChestVisualConfig.of(widget.rarity);
    _particles = _ParticleSeed.generate(_cfg.particleCount, widget.rarity);

    _idleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();

    _openCtrl = AnimationController(vsync: this, duration: _cfg.duration);
    _openCtrl.addListener(_onOpenTick);
    _openCtrl.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _phase = _ChestPhase.claimed);
        _claimCtrl.forward(from: 0.0);
      }
    });

    _claimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
  }

  @override
  void dispose() {
    _idleCtrl.dispose();
    _openCtrl.removeListener(_onOpenTick);
    _openCtrl.dispose();
    _claimCtrl.dispose();
    super.dispose();
  }

  /// Frame-driven haptics synchronized to anticipation and burst milestones
  /// without spawning pending Future/Timer callbacks.
  void _onOpenTick() {
    if (_phase != _ChestPhase.opening) return;
    final t = _openCtrl.value;

    if (_hapticStage < 1 && t >= 0.01) {
      _hapticStage = 1;
      if (widget.rarity == ChestRarity.common ||
          widget.rarity == ChestRarity.epic) {
        HapticFeedback.lightImpact();
      } else {
        HapticFeedback.selectionClick();
      }
    }
    if (_hapticStage < 2 &&
        t >= 0.22 &&
        (widget.rarity == ChestRarity.epic ||
            widget.rarity == ChestRarity.legendary)) {
      _hapticStage = 2;
      HapticFeedback.lightImpact();
    }
    if (_hapticStage < 3 && t >= 0.42) {
      _hapticStage = 3;
      switch (widget.rarity) {
        case ChestRarity.common:
          HapticFeedback.lightImpact();
        case ChestRarity.rare:
          HapticFeedback.mediumImpact();
        case ChestRarity.epic:
        case ChestRarity.legendary:
          HapticFeedback.heavyImpact();
      }
    }
    if (_hapticStage < 4 &&
        t >= 0.56 &&
        widget.rarity == ChestRarity.legendary) {
      _hapticStage = 4;
      HapticFeedback.mediumImpact();
    }
  }

  void _startOpening() {
    if (_phase != _ChestPhase.ready) return;
    _idleCtrl.stop();
    _hapticStage = 0;
    setState(() => _phase = _ChestPhase.opening);
    _openCtrl.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;

    return Material(
      color: const Color(0xE8080B11),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: _phase == _ChestPhase.claimed
                ? _buildClaimedView(s, c)
                : _buildChestStage(s, c),
          ),
        ),
      ),
    );
  }

  Widget _buildChestStage(AppStrings s, AppThemeColors c) {
    final isOpening = _phase == _ChestPhase.opening;

    return Semantics(
      button: true,
      enabled: !isOpening,
      label: isOpening
          ? s.t('Открываем сундук', 'Opening chest')
          : s.t(
              '${_cfg.tierRu}. Сундук разблокирован. Нажмите, чтобы открыть',
              '${_cfg.tierEn}. Chest unlocked. Tap to open',
            ),
      child: GestureDetector(
        key: const ValueKey('chest_stage'),
        behavior: HitTestBehavior.opaque,
        onTap: _startOpening,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              s.t(_cfg.tierRu, _cfg.tierEn),
              style: TextStyle(
                color: _cfg.glowColor,
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.6,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isOpening
                  ? s.t('Открываем...', 'Opening...')
                  : s.t('Сундук разблокирован', 'Chest Unlocked'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 28),
            RepaintBoundary(
              child: SizedBox(
                width: 280,
                height: 280,
                child: AnimatedBuilder(
                  animation: Listenable.merge([_idleCtrl, _openCtrl]),
                  builder: (context, _) {
                    return CustomPaint(
                      painter: _ChestScenePainter(
                        rarity: widget.rarity,
                        cfg: _cfg,
                        particles: _particles,
                        idle: _idleCtrl.value,
                        openT: _openCtrl.value,
                        isOpening: isOpening,
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 28),
            Text(
              isOpening ? '' : s.t('Нажмите, чтобы открыть', 'Tap to Open'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              isOpening ? '' : s.t('Заберите вашу награду', 'Unlock your reward'),
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.55),
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildClaimedView(AppStrings s, AppThemeColors c) {
    final xpPillAnim = CurvedAnimation(
      parent: _claimCtrl,
      curve: const Interval(0.05, 0.68, curve: Curves.easeOutBack),
    );
    final gemsPillAnim = CurvedAnimation(
      parent: _claimCtrl,
      curve: const Interval(0.22, 0.85, curve: Curves.easeOutBack),
    );
    final ctaAnim = CurvedAnimation(
      parent: _claimCtrl,
      curve: const Interval(0.35, 1.0, curve: Curves.easeOutCubic),
    );

    final isDark = context.isDarkTheme;
    return Column(
      key: const ValueKey('claimed_stage'),
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDark
                  ? [
                      c.surface.withValues(alpha: 0.96),
                      const Color(0xFF121620).withValues(alpha: 0.98),
                    ]
                  : [c.surface, c.surfaceElevated],
            ),
            border: Border.all(
              color: _cfg.glowColor.withValues(alpha: isDark ? 0.50 : 0.65),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: _cfg.glowColor.withValues(alpha: isDark ? 0.22 : 0.18),
                blurRadius: 34,
                spreadRadius: 2,
              ),
              BoxShadow(
                color: isDark
                    ? const Color(0xAA05070B)
                    : const Color(0x1F0F172A),
                offset: const Offset(0, 6),
                blurRadius: 16,
              ),
            ],
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: _cfg.glowColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: _cfg.glowColor.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  s.t('НАГРАДЫ ПОЛУЧЕНЫ', 'REWARDS EARNED'),
                  style: TextStyle(
                    color: _cfg.glowColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                s.t('Сундук открыт!', 'Rewards Claimed!'),
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 23,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 22),
              if (widget.xpReward > 0) ...[
                _StaggeredEntrance(
                  animation: xpPillAnim,
                  child: _GlassRewardPill(
                    icon: Icons.bolt_rounded,
                    glowColor: AppColors.primary,
                    accentSecondary: AppColors.warning,
                    targetValue: widget.xpReward,
                    valueSuffix: ' XP',
                    subtitle: s.t('Очки опыта', 'Experience Points'),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              _StaggeredEntrance(
                animation: gemsPillAnim,
                child: _GlassRewardPill(
                  icon: Icons.diamond_rounded,
                  glowColor: AppColors.success,
                  accentSecondary: const Color(0xFF38BDF8),
                  targetValue: widget.gems,
                  valueSuffix: '',
                  subtitle: s.t('Кристаллы для магазина', 'Shop Crystals'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        AnimatedBuilder(
          animation: ctaAnim,
          builder: (context, child) {
            final t = ctaAnim.value.clamp(0.0, 1.0);
            return Opacity(
              opacity: t,
              child: Transform.translate(
                offset: Offset(0, (1.0 - t) * 14.0),
                child: child,
              ),
            );
          },
          child: _TactileCtaButton(
            label: s.t('Продолжить', 'Continue'),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
      ],
    );
  }
}

class _StaggeredEntrance extends StatelessWidget {
  final Animation<double> animation;
  final Widget child;

  const _StaggeredEntrance({
    required this.animation,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, inner) {
        final raw = animation.value;
        final opacity = raw.clamp(0.0, 1.0);
        final scale = 0.86 + raw * 0.14;
        final dy = (1.0 - raw) * 18.0;
        return Opacity(
          opacity: opacity,
          child: Transform.translate(
            offset: Offset(0, dy),
            child: Transform.scale(scale: scale, child: inner),
          ),
        );
      },
      child: child,
    );
  }
}

class _GlassRewardPill extends StatelessWidget {
  final IconData icon;
  final Color glowColor;
  final Color accentSecondary;
  final int targetValue;
  final String valueSuffix;
  final String subtitle;

  const _GlassRewardPill({
    required this.icon,
    required this.glowColor,
    required this.accentSecondary,
    required this.targetValue,
    required this.valueSuffix,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [
                  glowColor.withValues(alpha: 0.16),
                  Colors.white.withValues(alpha: 0.04),
                  accentSecondary.withValues(alpha: 0.08),
                ]
              : [
                  glowColor.withValues(alpha: 0.10),
                  c.surface,
                  accentSecondary.withValues(alpha: 0.08),
                ],
        ),
        border: Border.all(
          color: glowColor.withValues(alpha: isDark ? 0.42 : 0.48),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: glowColor.withValues(alpha: isDark ? 0.20 : 0.10),
            blurRadius: 18,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  glowColor.withValues(alpha: isDark ? 0.34 : 0.20),
                  accentSecondary.withValues(alpha: isDark ? 0.18 : 0.14),
                ],
              ),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.20)
                    : glowColor.withValues(alpha: 0.30),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: glowColor.withValues(alpha: isDark ? 0.35 : 0.16),
                  blurRadius: 12,
                ),
              ],
            ),
            child: Icon(
              icon,
              color: isDark ? accentSecondary : glowColor,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TweenAnimationBuilder<int>(
                  tween: IntTween(begin: 0, end: targetValue),
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) {
                    return Text(
                      '+$value$valueSuffix',
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    );
                  },
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: c.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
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

class _TactileCtaButton extends StatefulWidget {
  final String label;
  final VoidCallback onPressed;

  const _TactileCtaButton({
    required this.label,
    required this.onPressed,
  });

  @override
  State<_TactileCtaButton> createState() => _TactileCtaButtonState();
}

class _TactileCtaButtonState extends State<_TactileCtaButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final dy = _pressed ? 3.0 : 0.0;
    final lipHeight = _pressed ? 1.0 : 4.0;

    return Semantics(
      button: true,
      enabled: true,
      label: widget.label,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 70),
          curve: Curves.easeOut,
          transform: Matrix4.translationValues(0, dy, 0),
          height: 54,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.button),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFFFF7250),
                AppColors.primary,
                AppColors.primaryPressed,
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.24),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFA82F14),
                offset: Offset(0, lipHeight),
                blurRadius: 0,
              ),
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.38),
                offset: const Offset(0, 8),
                blurRadius: 20,
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Text(
            widget.label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.1,
            ),
          ),
        ),
      ),
    );
  }
}

/// 4-фазная 60-120fps сцена сундука:
/// Ready (Idle) -> Anticipation (0.0..0.42) -> Burst/Lid Pop (0.42..0.68) -> Settle (0.68..1.0).
class _ChestScenePainter extends CustomPainter {
  final ChestRarity rarity;
  final _ChestVisualConfig cfg;
  final List<_ParticleSeed> particles;
  final double idle;
  final double openT;
  final bool isOpening;

  static const double _anticipationEnd = 0.42;
  static const double _burstEnd = 0.68;

  _ChestScenePainter({
    required this.rarity,
    required this.cfg,
    required this.particles,
    required this.idle,
    required this.openT,
    required this.isOpening,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2 + 8);

    // Phase normalized values
    final anticipationT =
        isOpening ? (openT / _anticipationEnd).clamp(0.0, 1.0) : 0.0;
    final burstT = isOpening
        ? ((openT - _anticipationEnd) / (_burstEnd - _anticipationEnd))
            .clamp(0.0, 1.0)
        : 0.0;
    final postBurstT = isOpening
        ? ((openT - _anticipationEnd) / (1.0 - _anticipationEnd))
            .clamp(0.0, 1.0)
        : 0.0;
    final settleT = isOpening
        ? ((openT - _burstEnd) / (1.0 - _burstEnd)).clamp(0.0, 1.0)
        : 0.0;

    final hasPopped = isOpening && openT >= _anticipationEnd;
    final pulse = 0.5 + 0.5 * math.sin(idle * math.pi * 2);

    // 1. Ambient radial halo behind the chest
    _paintAmbientHalo(
      canvas,
      center,
      pulse: pulse,
      anticipationT: anticipationT,
      burstT: burstT,
      postBurstT: postBurstT,
      hasPopped: hasPopped,
    );

    // 2. Idle floating sparkle motes (Ready phase)
    if (!isOpening) {
      _paintIdleSparkles(canvas, center);
    }

    // 3. Anticipation converging energy ring
    if (isOpening && !hasPopped) {
      final contractR = 124.0 * (1.0 - Curves.easeInQuad.transform(anticipationT) * 0.68);
      final ringAlpha = (0.18 + anticipationT * 0.55).clamp(0.0, 0.75);
      canvas.drawCircle(
        center,
        contractR,
        Paint()
          ..color = cfg.secondaryGlow.withValues(alpha: ringAlpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6 + anticipationT * 2.0,
      );
    }

    // 4. Volumetric god-rays & shockwave rings during Burst & Settle
    if (hasPopped) {
      _paintGodRays(canvas, center, postBurstT: postBurstT, settleT: settleT);
      _paintShockwaves(canvas, center, postBurstT: postBurstT);
    }

    // 5. Compute chest squash/stretch, levitation, and rhythmic wiggle
    var dx = 0.0;
    var dy = 0.0;
    var scaleX = 1.0;
    var scaleY = 1.0;
    var tilt = 0.0;

    if (!isOpening) {
      final bob = math.sin(idle * math.pi * 2);
      dy = bob * 5.0;
      tilt = math.cos(idle * math.pi * 2) * 0.015;
      scaleX = 1.0 + pulse * 0.014;
      scaleY = 1.0 + pulse * 0.014;
    } else if (!hasPopped) {
      // Anticipation: escalating wiggle + squash compression
      final squash = Curves.easeInOutCubic.transform(anticipationT);
      final wiggleFreq = switch (rarity) {
        ChestRarity.common => 8.0,
        ChestRarity.rare => 11.0,
        ChestRarity.epic => 13.0,
        ChestRarity.legendary => 15.0,
      };
      final maxAmp = switch (rarity) {
        ChestRarity.common => 3.5,
        ChestRarity.rare => 5.0,
        ChestRarity.epic => 6.8,
        ChestRarity.legendary => 8.2,
      };
      final ramp = Curves.easeInQuad.transform(anticipationT);
      final wave = math.sin(anticipationT * math.pi * wiggleFreq);
      dx = wave * maxAmp * ramp;
      tilt = wave * 0.045 * ramp;
      scaleX = 1.0 + squash * 0.11;
      scaleY = 1.0 - squash * 0.13;
      dy = squash * 7.0;
    } else {
      // Burst pop -> settle
      final popCurve = math.sin(burstT * math.pi);
      final settleDecay = 1.0 - Curves.easeOut.transform(settleT);
      dy = -popCurve * 15.0;
      scaleX = 1.0 - popCurve * 0.06 + settleDecay * 0.02;
      scaleY = 1.0 + popCurve * 0.13;
    }

    // 6. Depth ground shadow
    _paintGroundShadow(canvas, center, dy: dy, scaleX: scaleX, hasPopped: hasPopped);

    // 7. Layered metallic chest (body, trim, rivets, sheen, seam crack, hinged lid, keyhole)
    final lidOpen = hasPopped
        ? Curves.easeOutBack.transform(burstT.clamp(0.0, 1.0))
        : 0.0;

    canvas.save();
    canvas.translate(center.dx + dx, center.dy + dy);
    canvas.rotate(tilt);
    canvas.scale(scaleX, scaleY);
    _paintLayeredChest(
      canvas,
      anticipationT: anticipationT,
      lidOpen: lidOpen,
      burstT: burstT,
      postBurstT: postBurstT,
      isOpening: isOpening,
      hasPopped: hasPopped,
    );
    canvas.restore();

    // 8. Physics-based crystal-shard & confetti particles
    if (hasPopped) {
      _paintParticles(canvas, center + const Offset(0, -14), postBurstT);
    }

    // 9. Brief radial light-bloom flash right at lid pop
    if (hasPopped && burstT < 0.55) {
      final flashT = (1.0 - burstT / 0.55).clamp(0.0, 1.0);
      final flashAlpha = math.pow(flashT, 1.8).toDouble() * 0.65;
      final flashRadius = 70.0 + (1.0 - flashT) * 75.0;
      final flashRect = Rect.fromCircle(
        center: center + const Offset(0, -10),
        radius: flashRadius,
      );
      canvas.drawCircle(
        center + const Offset(0, -10),
        flashRadius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white.withValues(alpha: flashAlpha),
              cfg.secondaryGlow.withValues(alpha: flashAlpha * 0.55),
              Colors.transparent,
            ],
            stops: const [0.0, 0.42, 1.0],
          ).createShader(flashRect),
      );
    }
  }

  void _paintAmbientHalo(
    Canvas canvas,
    Offset center, {
    required double pulse,
    required double anticipationT,
    required double burstT,
    required double postBurstT,
    required bool hasPopped,
  }) {
    final haloRadius = hasPopped
        ? 112.0 + burstT * 28.0
        : 92.0 + pulse * 10.0 + anticipationT * 14.0;
    final haloAlpha = hasPopped
        ? (0.48 - postBurstT * 0.16).clamp(0.18, 0.52)
        : 0.22 + pulse * 0.10 + anticipationT * 0.25;

    final rect = Rect.fromCircle(center: center, radius: haloRadius);
    canvas.drawCircle(
      center,
      haloRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            cfg.glowColor.withValues(alpha: haloAlpha),
            cfg.secondaryGlow.withValues(alpha: haloAlpha * 0.42),
            Colors.transparent,
          ],
          stops: const [0.0, 0.48, 1.0],
        ).createShader(rect),
    );

    if (!isOpening) {
      for (var i = 1; i <= 2; i++) {
        final ringR = 64.0 + i * 24.0 + pulse * 5.0;
        canvas.drawCircle(
          center,
          ringR,
          Paint()
            ..color = cfg.glowColor.withValues(alpha: 0.17 - i * 0.05)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
      }
    }
  }

  void _paintIdleSparkles(Canvas canvas, Offset center) {
    const moteCount = 10;
    for (var i = 0; i < moteCount; i++) {
      final phase = (idle + i / moteCount) % 1.0;
      final angle = (i / moteCount) * math.pi * 2 + phase * 0.6;
      final radiusX = 68.0 + (i % 3) * 14.0;
      final driftY = (0.5 - phase) * 56.0;
      final pos = Offset(
        center.dx + math.cos(angle) * radiusX,
        center.dy + math.sin(angle) * 34.0 + driftY - 6.0,
      );
      final alpha = math.sin(phase * math.pi).clamp(0.0, 1.0) * 0.72;
      final sz = 2.0 + (i % 3) * 0.9;
      final paint = Paint()
        ..color = (i.isEven ? cfg.secondaryGlow : Colors.white)
            .withValues(alpha: alpha);

      final path = Path()
        ..moveTo(pos.dx, pos.dy - sz * 1.35)
        ..lineTo(pos.dx + sz * 0.8, pos.dy)
        ..lineTo(pos.dx, pos.dy + sz * 1.35)
        ..lineTo(pos.dx - sz * 0.8, pos.dy)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  void _paintGodRays(
    Canvas canvas,
    Offset center, {
    required double postBurstT,
    required double settleT,
  }) {
    final origin = center + const Offset(0, -10);
    final rayCount = switch (rarity) {
      ChestRarity.common => 6,
      ChestRarity.rare => 8,
      ChestRarity.epic => 10,
      ChestRarity.legendary => 12,
    };
    final fadeIn = (postBurstT / 0.18).clamp(0.0, 1.0);
    final fadeOut = 1.0 - Curves.easeIn.transform(settleT) * 0.45;
    final alpha = fadeIn * fadeOut * 0.42;
    final rotation = postBurstT * 0.55;
    final maxR = 132.0 + postBurstT * 18.0;

    for (var i = 0; i < rayCount; i++) {
      final a = rotation + (i / rayCount) * math.pi * 2;
      final halfSpread = (i.isEven ? 0.11 : 0.07);
      final p1 = origin + Offset(math.cos(a - halfSpread) * maxR, math.sin(a - halfSpread) * maxR);
      final p2 = origin + Offset(math.cos(a + halfSpread) * maxR, math.sin(a + halfSpread) * maxR);

      final rayPath = Path()
        ..moveTo(origin.dx, origin.dy)
        ..lineTo(p1.dx, p1.dy)
        ..lineTo(p2.dx, p2.dy)
        ..close();

      final rayColor = i.isEven ? cfg.secondaryGlow : cfg.glowColor;
      final rect = Rect.fromCircle(center: origin, radius: maxR);
      canvas.drawPath(
        rayPath,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white.withValues(alpha: alpha * 0.85),
              rayColor.withValues(alpha: alpha * 0.45),
              Colors.transparent,
            ],
            stops: const [0.0, 0.45, 1.0],
          ).createShader(rect),
      );
    }
  }

  void _paintShockwaves(
    Canvas canvas,
    Offset center, {
    required double postBurstT,
  }) {
    final eased = Curves.easeOutCubic.transform(postBurstT);
    final alpha = (1.0 - postBurstT).clamp(0.0, 1.0);
    final radius = 42.0 + eased * 102.0;

    canvas.drawCircle(
      center + const Offset(0, -6),
      radius,
      Paint()
        ..color = cfg.glowColor.withValues(alpha: alpha * 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (1.0 - eased * 0.6) * 4.0,
    );

    if (rarity == ChestRarity.epic || rarity == ChestRarity.legendary) {
      final delayed = ((postBurstT - 0.12) / 0.88).clamp(0.0, 1.0);
      if (delayed > 0) {
        final dEased = Curves.easeOut.transform(delayed);
        final dAlpha = (1.0 - delayed).clamp(0.0, 1.0);
        canvas.drawCircle(
          center + const Offset(0, -6),
          32.0 + dEased * 94.0,
          Paint()
            ..color = cfg.secondaryGlow.withValues(alpha: dAlpha * 0.65)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4,
        );
      }
    }
  }

  void _paintGroundShadow(
    Canvas canvas,
    Offset center, {
    required double dy,
    required double scaleX,
    required bool hasPopped,
  }) {
    final heightFactor = (1.0 - (-dy / 26.0)).clamp(0.65, 1.15);
    final shadowWidth = 118.0 * scaleX * heightFactor;
    final shadowRect = Rect.fromCenter(
      center: Offset(center.dx, center.dy + 54),
      width: shadowWidth,
      height: 22.0 * heightFactor,
    );
    canvas.drawOval(
      shadowRect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.black.withValues(alpha: hasPopped ? 0.42 : 0.60),
            Colors.black.withValues(alpha: 0.22),
            Colors.transparent,
          ],
          stops: const [0.0, 0.58, 1.0],
        ).createShader(shadowRect),
    );
  }

  void _paintLayeredChest(
    Canvas canvas, {
    required double anticipationT,
    required double lidOpen,
    required double burstT,
    required double postBurstT,
    required bool isOpening,
    required bool hasPopped,
  }) {
    const halfW = 60.0;
    const baseTop = -6.0;
    const baseBottom = 48.0;

    // 1. Inner cavity & light spilling out when lid opens
    if (lidOpen > 0.02) {
      final openFactor = lidOpen.clamp(0.0, 1.25);
      final spillHeight = 52.0 * openFactor;
      final cavityRect = RRect.fromRectAndRadius(
        const Rect.fromLTRB(-52, -16, 52, 12),
        const Radius.circular(8),
      );
      canvas.drawRRect(cavityRect, Paint()..color = const Color(0xFF07090D));

      // Upward light beam spilling out from chest interior
      final beamPath = Path()
        ..moveTo(-48, baseTop)
        ..lineTo(-74 * (0.7 + openFactor * 0.3), baseTop - spillHeight - 36)
        ..lineTo(74 * (0.7 + openFactor * 0.3), baseTop - spillHeight - 36)
        ..lineTo(48, baseTop)
        ..close();
      final beamBounds = beamPath.getBounds();
      canvas.drawPath(
        beamPath,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              Colors.white.withValues(alpha: 0.78 * openFactor.clamp(0.0, 1.0)),
              cfg.secondaryGlow.withValues(alpha: 0.52 * openFactor.clamp(0.0, 1.0)),
              Colors.transparent,
            ],
            stops: const [0.0, 0.45, 1.0],
          ).createShader(beamBounds),
      );

      // Core treasure glow inside the opening
      final innerGlowRect = Rect.fromCenter(
        center: const Offset(0, -10),
        width: 96,
        height: 44,
      );
      canvas.drawOval(
        innerGlowRect,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white.withValues(alpha: 0.90 * openFactor.clamp(0.0, 1.0)),
              cfg.glowColor.withValues(alpha: 0.65 * openFactor.clamp(0.0, 1.0)),
              Colors.transparent,
            ],
          ).createShader(innerGlowRect),
      );
    }

    // 2. Beveled 3D-style Base Body
    final basePath = Path()
      ..moveTo(-halfW, baseTop + 4)
      ..lineTo(halfW, baseTop + 4)
      ..lineTo(halfW - 6, baseBottom - 8)
      ..quadraticBezierTo(halfW - 7, baseBottom, halfW - 15, baseBottom)
      ..lineTo(-halfW + 15, baseBottom)
      ..quadraticBezierTo(-halfW + 7, baseBottom, -halfW + 6, baseBottom - 8)
      ..close();

    final baseRect = const Rect.fromLTRB(-halfW, baseTop, halfW, baseBottom);
    canvas.drawPath(
      basePath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            cfg.bodyHighlight,
            cfg.bodyColor,
            cfg.bodyDark,
          ],
          stops: const [0.0, 0.45, 1.0],
        ).createShader(baseRect),
    );

    // Recessed side bevel shadows + panel lines inside body
    canvas.save();
    canvas.clipPath(basePath);

    // Subtle horizontal plank / obsidian facet lines
    final groovePaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.28)
      ..strokeWidth = 1.2;
    canvas.drawLine(const Offset(-58, 12), const Offset(58, 12), groovePaint);
    canvas.drawLine(const Offset(-56, 30), const Offset(56, 30), groovePaint);

    // Left & right 3D side shading
    canvas.drawRect(
      const Rect.fromLTRB(-halfW, baseTop, -halfW + 14, baseBottom),
      Paint()
        ..shader = LinearGradient(
          colors: [Colors.black.withValues(alpha: 0.35), Colors.transparent],
        ).createShader(
          const Rect.fromLTRB(-halfW, baseTop, -halfW + 14, baseBottom),
        ),
    );
    canvas.drawRect(
      const Rect.fromLTRB(halfW - 14, baseTop, halfW, baseBottom),
      Paint()
        ..shader = LinearGradient(
          colors: [Colors.transparent, Colors.black.withValues(alpha: 0.35)],
        ).createShader(
          const Rect.fromLTRB(halfW - 14, baseTop, halfW, baseBottom),
        ),
    );

    // Vertical metallic trim straps on base
    _drawMetallicStrap(canvas, x: -32, top: baseTop, bottom: baseBottom, width: 11);
    _drawMetallicStrap(canvas, x: 32, top: baseTop, bottom: baseBottom, width: 11);

    // Top horizontal metallic rim band on base
    final rimRect = const Rect.fromLTRB(-halfW, baseTop - 1, halfW, baseTop + 9);
    canvas.drawRect(
      rimRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [cfg.trimHighlight, cfg.trimColor, cfg.trimShadow],
        ).createShader(rimRect),
    );
    canvas.restore();

    // Crisp outer beveled border around base
    canvas.drawPath(
      basePath,
      Paint()
        ..color = cfg.trimColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );

    // Base corner rivets
    _drawRivet(canvas, const Offset(-32, 19), 2.3);
    _drawRivet(canvas, const Offset(-32, 37), 2.3);
    _drawRivet(canvas, const Offset(32, 19), 2.3);
    _drawRivet(canvas, const Offset(32, 37), 2.3);
    _drawRivet(canvas, const Offset(-48, 3), 2.0);
    _drawRivet(canvas, const Offset(48, 3), 2.0);

    // 3. Anticipation glowing crack of light along the lid seam
    if (isOpening && !hasPopped && anticipationT > 0.05) {
      final crackIntensity = Curves.easeInQuad.transform(anticipationT);
      final seamGlowRect = const Rect.fromLTRB(-58, -12, 58, 0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(seamGlowRect, const Radius.circular(6)),
        Paint()
          ..color = cfg.glowColor.withValues(alpha: 0.78 * crackIntensity)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
      canvas.drawLine(
        const Offset(-52, -6),
        const Offset(52, -6),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.95 * crackIntensity)
          ..strokeWidth = 1.6 + crackIntensity * 2.2
          ..strokeCap = StrokeCap.round,
      );
    }

    // 4. Hinged Lid (lifts up, tilts backward, and reveals underside lip)
    final lidLift = lidOpen * 26.0;
    final lidTilt = -lidOpen * 0.34;

    canvas.save();
    // Pivot around back-top hinge area
    canvas.translate(-8 * lidOpen, -6 - lidLift);
    canvas.rotate(lidTilt);

    // Underside dark metallic bevel when lid opens
    if (lidOpen > 0.05) {
      final underRect = RRect.fromRectAndRadius(
        const Rect.fromLTRB(-59, -4, 59, 6),
        const Radius.circular(4),
      );
      canvas.drawRRect(underRect, Paint()..color = cfg.trimShadow);
    }

    const lidTop = -44.0;
    const lidBottom = 0.0;
    final lidPath = Path()
      ..moveTo(-62, lidBottom)
      ..lineTo(-56, lidTop + 14)
      ..quadraticBezierTo(-53, lidTop, -34, lidTop)
      ..lineTo(34, lidTop)
      ..quadraticBezierTo(53, lidTop, 56, lidTop + 14)
      ..lineTo(62, lidBottom)
      ..close();

    final lidRect = const Rect.fromLTRB(-62, lidTop, 62, lidBottom);
    canvas.drawPath(
      lidPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            cfg.bodyHighlight,
            cfg.bodyColor,
            cfg.bodyDark,
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(lidRect),
    );

    canvas.save();
    canvas.clipPath(lidPath);

    // Top dome highlight strip
    canvas.drawRect(
      const Rect.fromLTRB(-62, lidTop, 62, lidTop + 10),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.16),
            Colors.transparent,
          ],
        ).createShader(const Rect.fromLTRB(-62, lidTop, 62, lidTop + 10)),
    );

    // Metallic straps on lid
    _drawMetallicStrap(canvas, x: -32, top: lidTop, bottom: lidBottom, width: 11);
    _drawMetallicStrap(canvas, x: 32, top: lidTop, bottom: lidBottom, width: 11);

    // Lower lid rim band
    final lidRimRect = const Rect.fromLTRB(-62, lidBottom - 9, 62, lidBottom);
    canvas.drawRect(
      lidRimRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [cfg.trimHighlight, cfg.trimColor, cfg.trimShadow],
        ).createShader(lidRimRect),
    );

    // Specular light sweep (sheen) across lid during Idle or Settle
    if (!isOpening || postBurstT > 0.65) {
      final sweepT = !isOpening
          ? ((idle * 1.4) % 1.0)
          : ((postBurstT - 0.65) / 0.35);
      final sweepX = -95.0 + sweepT * 190.0;
      final sheenPath = Path()
        ..moveTo(sweepX - 18, lidTop - 6)
        ..lineTo(sweepX + 8, lidTop - 6)
        ..lineTo(sweepX - 12, lidBottom + 6)
        ..lineTo(sweepX - 38, lidBottom + 6)
        ..close();
      canvas.drawPath(
        sheenPath,
        Paint()
          ..shader = LinearGradient(
            colors: [
              Colors.transparent,
              Colors.white.withValues(alpha: 0.28),
              Colors.transparent,
            ],
          ).createShader(sheenPath.getBounds()),
      );
    }

    canvas.restore();

    // Lid metallic border
    canvas.drawPath(
      lidPath,
      Paint()
        ..color = cfg.trimHighlight.withValues(alpha: 0.90)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );

    // Lid rivets
    _drawRivet(canvas, const Offset(-32, -28), 2.3);
    _drawRivet(canvas, const Offset(32, -28), 2.3);
    _drawRivet(canvas, const Offset(-48, -4.5), 2.0);
    _drawRivet(canvas, const Offset(48, -4.5), 2.0);

    // 5. Ornate Lock Plate & Glowing Keyhole (attached to lid front lip)
    _drawKeyholeLock(
      canvas,
      center: const Offset(0, -3),
      anticipationT: anticipationT,
      isOpening: isOpening,
      hasPopped: hasPopped,
    );

    canvas.restore();
  }

  void _drawMetallicStrap(
    Canvas canvas, {
    required double x,
    required double top,
    required double bottom,
    required double width,
  }) {
    final rect = Rect.fromLTRB(x - width / 2, top, x + width / 2, bottom);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            cfg.trimShadow,
            cfg.trimColor,
            cfg.trimHighlight,
            cfg.trimColor,
            cfg.trimShadow,
          ],
          stops: const [0.0, 0.25, 0.5, 0.75, 1.0],
        ).createShader(rect),
    );
  }

  void _drawRivet(Canvas canvas, Offset pos, double r) {
    canvas.drawCircle(
      pos + const Offset(0, 0.8),
      r + 0.6,
      Paint()..color = Colors.black.withValues(alpha: 0.45),
    );
    canvas.drawCircle(
      pos,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.35),
          colors: [cfg.trimHighlight, cfg.trimColor, cfg.trimShadow],
        ).createShader(Rect.fromCircle(center: pos, radius: r)),
    );
  }

  void _drawKeyholeLock(
    Canvas canvas, {
    required Offset center,
    required double anticipationT,
    required bool isOpening,
    required bool hasPopped,
  }) {
    final pulse = 0.5 + 0.5 * math.sin(idle * math.pi * 2);
    final glowStrength = hasPopped
        ? 0.9
        : isOpening
            ? 0.45 + anticipationT * 0.55
            : 0.35 + pulse * 0.35;

    // Glow aura behind lock
    canvas.drawCircle(
      center,
      16,
      Paint()
        ..color = cfg.glowColor.withValues(alpha: 0.45 * glowStrength)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    // Shield escutcheon plate
    final plate = Path()
      ..moveTo(center.dx - 11, center.dy - 11)
      ..lineTo(center.dx + 11, center.dy - 11)
      ..lineTo(center.dx + 12, center.dy + 2)
      ..lineTo(center.dx, center.dy + 13)
      ..lineTo(center.dx - 12, center.dy + 2)
      ..close();

    final plateRect = plate.getBounds();
    canvas.drawPath(
      plate,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [cfg.trimHighlight, cfg.trimColor, cfg.trimShadow],
        ).createShader(plateRect),
    );
    canvas.drawPath(
      plate,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.50)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // Glowing keyhole core
    final keyholeColor = Color.lerp(
      cfg.glowColor,
      Colors.white,
      glowStrength * 0.7,
    )!;
    final keyholePaint = Paint()..color = keyholeColor;
    canvas.drawCircle(center + const Offset(0, -2.5), 3.3, keyholePaint);
    final slot = Path()
      ..moveTo(center.dx - 1.7, center.dy - 1.5)
      ..lineTo(center.dx + 1.7, center.dy - 1.5)
      ..lineTo(center.dx + 2.5, center.dy + 5.8)
      ..lineTo(center.dx - 2.5, center.dy + 5.8)
      ..close();
    canvas.drawPath(slot, keyholePaint);
  }

  void _paintParticles(Canvas canvas, Offset origin, double postBurstT) {
    final t = postBurstT;
    final fade = (1.0 - Curves.easeInQuad.transform(t)).clamp(0.0, 1.0);
    if (fade <= 0.01) return;

    // Air drag slows horizontal expansion smoothly
    final dragFactor = 1.0 - t * 0.25;

    for (final p in particles) {
      final vx = math.cos(p.angle) * p.speed;
      final vy = math.sin(p.angle) * p.speed;
      final px = origin.dx + vx * t * dragFactor;
      final py = origin.dy + vy * t + 0.5 * p.gravity * t * t;

      final color = p.isWhiteCore
          ? Colors.white.withValues(alpha: fade)
          : (p.useSecondary ? cfg.secondaryGlow : cfg.glowColor)
              .withValues(alpha: fade);
      final paint = Paint()..color = color;

      canvas.save();
      canvas.translate(px, py);
      canvas.rotate(p.spin * t);

      switch (p.shapeKind) {
        case 0:
          // Faceted crystal shard
          final sz = p.size;
          final shard = Path()
            ..moveTo(0, -sz * 1.3)
            ..lineTo(sz * 0.72, 0)
            ..lineTo(0, sz * 1.3)
            ..lineTo(-sz * 0.72, 0)
            ..close();
          canvas.drawPath(shard, paint);
        case 1:
          // Confetti ribbon tumbling in 2D
          final tumble = math.cos(p.spin * t * 1.4).abs().clamp(0.25, 1.0);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: Offset.zero,
                width: p.size * 1.7,
                height: p.size * 0.85 * tumble,
              ),
              const Radius.circular(1.5),
            ),
            paint,
          );
        default:
          // Glowing spark orb
          canvas.drawCircle(Offset.zero, p.size * 0.55, paint);
      }

      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ChestScenePainter oldDelegate) {
    return oldDelegate.idle != idle ||
        oldDelegate.openT != openT ||
        oldDelegate.isOpening != isOpening ||
        oldDelegate.rarity != rarity;
  }
}
