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
    barrierColor: Colors.black.withValues(alpha: 0.88),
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
  final Color bodyColor;
  final Color trimColor;
  final Color glowColor;
  final Color secondaryGlow;
  final Duration duration;
  final int particleCount;

  const _ChestVisualConfig({
    required this.tierRu,
    required this.tierEn,
    required this.bodyColor,
    required this.trimColor,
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
          bodyColor: Color(0xFF4A3426),
          trimColor: Color(0xFFCD7F32),
          glowColor: Color(0xFFE09F5A),
          secondaryGlow: Color(0xFFFFC178),
          duration: Duration(milliseconds: 800),
          particleCount: 10,
        );
      case ChestRarity.rare:
        return const _ChestVisualConfig(
          tierRu: 'СЕРЕБРЯНЫЙ СУНДУК',
          tierEn: 'SILVER CHEST',
          bodyColor: Color(0xFF2B3442),
          trimColor: Color(0xFF94A3B8),
          glowColor: Color(0xFF10B981),
          secondaryGlow: Color(0xFF34D399),
          duration: Duration(milliseconds: 1200),
          particleCount: 16,
        );
      case ChestRarity.epic:
        return const _ChestVisualConfig(
          tierRu: 'ЗОЛОТОЙ СУНДУК',
          tierEn: 'GOLD CHEST',
          bodyColor: Color(0xFF423114),
          trimColor: Color(0xFFF59E0B),
          glowColor: Color(0xFFFF5A36),
          secondaryGlow: Color(0xFFFBBF24),
          duration: Duration(milliseconds: 1800),
          particleCount: 24,
        );
      case ChestRarity.legendary:
        return const _ChestVisualConfig(
          tierRu: 'ЛЕГЕНДАРНЫЙ СУНДУК',
          tierEn: 'LEGENDARY CHEST',
          bodyColor: Color(0xFF1A1F2B),
          trimColor: Color(0xFF38BDF8),
          glowColor: Color(0xFFFF5A36),
          secondaryGlow: Color(0xFF38BDF8),
          duration: Duration(milliseconds: 2400),
          particleCount: 34,
        );
    }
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
  late final AnimationController _pulseCtrl;
  late final AnimationController _openCtrl;

  _ChestPhase _phase = _ChestPhase.ready;

  @override
  void initState() {
    super.initState();
    _cfg = _ChestVisualConfig.of(widget.rarity);
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _openCtrl = AnimationController(vsync: this, duration: _cfg.duration);
    _openCtrl.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _phase = _ChestPhase.claimed);
      }
    });
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _openCtrl.dispose();
    super.dispose();
  }

  Future<void> _triggerHaptics() async {
    switch (widget.rarity) {
      case ChestRarity.common:
        HapticFeedback.lightImpact();
      case ChestRarity.rare:
        HapticFeedback.selectionClick();
        await Future<void>.delayed(const Duration(milliseconds: 350));
        if (mounted) HapticFeedback.mediumImpact();
      case ChestRarity.epic:
        HapticFeedback.lightImpact();
        await Future<void>.delayed(const Duration(milliseconds: 250));
        if (mounted) HapticFeedback.lightImpact();
        await Future<void>.delayed(const Duration(milliseconds: 350));
        if (mounted) HapticFeedback.heavyImpact();
      case ChestRarity.legendary:
        HapticFeedback.selectionClick();
        await Future<void>.delayed(const Duration(milliseconds: 250));
        if (mounted) HapticFeedback.lightImpact();
        await Future<void>.delayed(const Duration(milliseconds: 250));
        if (mounted) HapticFeedback.mediumImpact();
        await Future<void>.delayed(const Duration(milliseconds: 500));
        if (mounted) HapticFeedback.heavyImpact();
        await Future<void>.delayed(const Duration(milliseconds: 180));
        if (mounted) HapticFeedback.mediumImpact();
    }
  }

  void _startOpening() {
    if (_phase != _ChestPhase.ready) return;
    _pulseCtrl.stop();
    setState(() => _phase = _ChestPhase.opening);
    _triggerHaptics();
    _openCtrl.forward();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;

    return Material(
      color: const Color(0xE60B0E14),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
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
            const SizedBox(height: 36),
            SizedBox(
              width: 280,
              height: 280,
              child: AnimatedBuilder(
                animation: Listenable.merge([_pulseCtrl, _openCtrl]),
                builder: (context, _) {
                  return CustomPaint(
                    painter: _ChestScenePainter(
                      rarity: widget.rarity,
                      cfg: _cfg,
                      pulse: _pulseCtrl.value,
                      openT: _openCtrl.value,
                      isOpening: isOpening,
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 36),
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
    return Column(
      key: const ValueKey('claimed_stage'),
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          backgroundColor: c.surface,
          borderColor: _cfg.glowColor.withValues(alpha: 0.55),
          padding: const EdgeInsets.all(22),
          child: Column(
            children: [
              Text(
                s.t('НАГРАДЫ ПОЛУЧЕНЫ', 'REWARDS EARNED'),
                style: TextStyle(
                  color: _cfg.glowColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.4,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                s.t('Сундук открыт!', 'Rewards Claimed!'),
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 20),
              _RewardRow(
                icon: Icons.bolt_rounded,
                iconColor: AppColors.warning,
                title: '+${widget.xpReward} XP',
                subtitle: s.t('Очки опыта', 'Experience Points'),
              ),
              const SizedBox(height: 10),
              _RewardRow(
                icon: Icons.diamond_rounded,
                iconColor: const Color(0xFF38BDF8),
                title: '+${widget.gems}',
                subtitle: s.t('Кристаллы для магазина', 'Shop Crystals'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        ElevatedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.t('Продолжить', 'Continue')),
        ),
      ],
    );
  }
}

class _RewardRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;

  const _RewardRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: c.surfaceElevated,
        borderRadius: BorderRadius.circular(AppRadius.input),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 12,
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

/// Векторная сцена сундука с 4-уровневой хореографией открытия.
class _ChestScenePainter extends CustomPainter {
  final ChestRarity rarity;
  final _ChestVisualConfig cfg;
  final double pulse;
  final double openT;
  final bool isOpening;

  _ChestScenePainter({
    required this.rarity,
    required this.cfg,
    required this.pulse,
    required this.openT,
    required this.isOpening,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    // Порог момента открытия крышки зависит от редкости (у Legendary дольше напряжение)
    final burstStart = switch (rarity) {
      ChestRarity.common => 0.15,
      ChestRarity.rare => 0.28,
      ChestRarity.epic => 0.40,
      ChestRarity.legendary => 0.50,
    };

    final chargeT = isOpening ? (openT / burstStart).clamp(0.0, 1.0) : 0.0;
    final burstT = isOpening
        ? ((openT - burstStart) / (1.0 - burstStart)).clamp(0.0, 1.0)
        : 0.0;

    // 1. Фоновые кольца (пульсация в покое / стягивание при зарядке / ударная волна)
    if (!isOpening) {
      for (var i = 1; i <= 3; i++) {
        final r = 56.0 + i * 24.0 + pulse * 6.0;
        final paint = Paint()
          ..color = cfg.glowColor.withValues(
            alpha: (0.22 - i * 0.05).clamp(0.03, 0.25),
          )
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5;
        canvas.drawCircle(center, r, paint);
      }
    } else {
      // Стягивание энергии (Gold & Legendary)
      if (chargeT < 1.0 &&
          (rarity == ChestRarity.epic || rarity == ChestRarity.legendary)) {
        final contractR = 125.0 * (1.0 - chargeT * 0.65);
        final ringPaint = Paint()
          ..color = cfg.secondaryGlow.withValues(alpha: 0.45 * chargeT)
          ..style = PaintingStyle.stroke
          ..strokeWidth = rarity == ChestRarity.legendary ? 2.5 : 1.5;
        canvas.drawCircle(center, contractR, ringPaint);
      }

      // Ударная волна (Silver, Gold, Legendary)
      if (burstT > 0) {
        final shockR = 45.0 + Curves.easeOutCubic.transform(burstT) * 110.0;
        final shockAlpha = (1.0 - burstT).clamp(0.0, 1.0);
        final shockPaint = Paint()
          ..color = cfg.glowColor.withValues(alpha: shockAlpha * 0.75)
          ..style = PaintingStyle.stroke
          ..strokeWidth = rarity == ChestRarity.legendary ? 4.0 : 2.2;
        canvas.drawCircle(center, shockR, shockPaint);

        if (rarity == ChestRarity.legendary) {
          final innerShockR = 30.0 + Curves.easeOut.transform(burstT) * 95.0;
          canvas.drawCircle(
            center,
            innerShockR,
            Paint()
              ..color = cfg.secondaryGlow.withValues(alpha: shockAlpha * 0.65)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.5,
          );
        }
      }
    }

    // 2. Вертикальный столб света (Legendary) и радиальные лучи (Gold / Legendary)
    if (burstT > 0) {
      final rayAlpha = math.sin(burstT * math.pi).clamp(0.0, 1.0);

      if (rarity == ChestRarity.legendary) {
        final pillarWidth =
            44.0 * Curves.easeOutBack.transform(burstT.clamp(0.0, 1.0));
        final pillarRect = Rect.fromCenter(
          center: Offset(center.dx, center.dy - 24),
          width: pillarWidth,
          height: size.height * 0.9,
        );
        final pillarPaint = Paint()
          ..shader = LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              Colors.white.withValues(alpha: rayAlpha * 0.65),
              cfg.secondaryGlow.withValues(alpha: rayAlpha * 0.35),
              Colors.transparent,
            ],
          ).createShader(pillarRect);
        canvas.drawRect(pillarRect, pillarPaint);
      }

      if (rarity == ChestRarity.epic || rarity == ChestRarity.legendary) {
        final rayCount = rarity == ChestRarity.legendary ? 12 : 8;
        final rayPaint = Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 2.5;
        for (var i = 0; i < rayCount; i++) {
          final angle = (i / rayCount) * math.pi * 2 + burstT * 0.25;
          final inner = 42.0;
          final outer = 85.0 + burstT * 48.0;
          rayPaint.color = (i.isEven ? cfg.glowColor : cfg.secondaryGlow)
              .withValues(alpha: rayAlpha * 0.75);
          canvas.drawLine(
            center + Offset(math.cos(angle) * inner, math.sin(angle) * inner),
            center + Offset(math.cos(angle) * outer, math.sin(angle) * outer),
            rayPaint,
          );
        }
      }
    }

    // 3. Корпус сундука (тряска при зарядке + пружинный масштаб при открытии)
    double dx = 0;
    double scale = 1.0 + (isOpening ? 0.0 : pulse * 0.025);
    if (isOpening && burstT == 0) {
      final amp = switch (rarity) {
        ChestRarity.common => 2.0,
        ChestRarity.rare => 3.5,
        ChestRarity.epic => 5.5,
        ChestRarity.legendary =>
          chargeT > 0.75 ? 1.0 : 7.0, // пауза напряжения перед взрывом
      };
      dx = math.sin(chargeT * math.pi * 10) * amp;
      scale = 1.0 - chargeT * 0.07;
    } else if (burstT > 0) {
      scale = 1.0 + math.sin(burstT * math.pi) * 0.12;
    }

    canvas.save();
    canvas.translate(center.dx + dx, center.dy);
    canvas.scale(scale);
    _drawGeometricChest(canvas, burstT);
    canvas.restore();

    // 4. Геометрические частицы (искры / ромбы / призмы)
    if (burstT > 0) {
      final particleAlpha = (1.0 - Curves.easeIn.transform(burstT)).clamp(
        0.0,
        1.0,
      );
      for (var i = 0; i < cfg.particleCount; i++) {
        final angle = (i / cfg.particleCount) * math.pi * 2 + (i % 3) * 0.18;
        final speed = 55.0 + (i % 5) * 18.0;
        final dist = 28.0 + Curves.easeOutCubic.transform(burstT) * speed;
        final pos =
            center +
            Offset(
              math.cos(angle) * dist,
              math.sin(angle) * dist - burstT * 18,
            );
        final pColor = (i.isEven ? cfg.glowColor : cfg.secondaryGlow)
            .withValues(alpha: particleAlpha);
        final pPaint = Paint()..color = pColor;

        if (rarity == ChestRarity.common) {
          canvas.drawCircle(pos, 3.0, pPaint);
        } else {
          final sz = rarity == ChestRarity.legendary ? 6.5 : 4.5;
          final path = Path()
            ..moveTo(pos.dx, pos.dy - sz)
            ..lineTo(pos.dx + sz * 0.7, pos.dy)
            ..lineTo(pos.dx, pos.dy + sz)
            ..lineTo(pos.dx - sz * 0.7, pos.dy)
            ..close();
          canvas.drawPath(path, pPaint);
        }
      }
    }
  }

  void _drawGeometricChest(Canvas canvas, double burstT) {
    final lidLift = Curves.easeOutBack.transform(burstT.clamp(0.0, 1.0));

    // Свечение изнутри щели
    if (burstT > 0) {
      final glowPaint = Paint()
        ..color = cfg.glowColor.withValues(alpha: 0.45 * burstT)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18);
      canvas.drawCircle(const Offset(0, -6), 44, glowPaint);
    }

    // Нижняя часть корпуса
    final baseRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-46, -6, 92, 50),
      const Radius.circular(10),
    );
    canvas.drawRRect(baseRect, Paint()..color = cfg.bodyColor);
    canvas.drawRRect(
      baseRect,
      Paint()
        ..color = cfg.trimColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );

    // Вертикальные ребра жёсткости
    final ribPaint = Paint()
      ..color = cfg.trimColor.withValues(alpha: 0.45)
      ..strokeWidth = 2;
    canvas.drawLine(const Offset(-24, -6), const Offset(-24, 44), ribPaint);
    canvas.drawLine(const Offset(24, -6), const Offset(24, 44), ribPaint);

    // Крышка (поднимается и слегка отклоняется при открытии)
    canvas.save();
    canvas.translate(0, -8 - lidLift * 20);
    canvas.rotate(-lidLift * 0.22);
    final lidRect = RRect.fromRectAndCorners(
      const Rect.fromLTWH(-48, -28, 96, 26),
      topLeft: const Radius.circular(12),
      topRight: const Radius.circular(12),
      bottomLeft: const Radius.circular(4),
      bottomRight: const Radius.circular(4),
    );
    canvas.drawRRect(lidRect, Paint()..color = cfg.bodyColor);
    canvas.drawRRect(
      lidRect,
      Paint()
        ..color = cfg.trimColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    canvas.restore();

    // Центральный замок
    final lockRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(0, -6 - lidLift * 6),
        width: 18,
        height: 18,
      ),
      const Radius.circular(5),
    );
    canvas.drawRRect(lockRect, Paint()..color = cfg.glowColor);
    canvas.drawCircle(
      Offset(0, -6 - lidLift * 6),
      3,
      Paint()..color = cfg.bodyColor,
    );
  }

  @override
  bool shouldRepaint(covariant _ChestScenePainter oldDelegate) {
    return oldDelegate.pulse != pulse ||
        oldDelegate.openT != openT ||
        oldDelegate.isOpening != isOpening;
  }
}
