part of 'profile_screen.dart';

class _HeroAthleteCard extends StatelessWidget {
  final String uid;
  final String userName;
  final int avatarIndex;
  final String? avatarB64;
  final String? avatarMime;
  final DateTime? avatarUpdatedAt;
  final int level;
  final int currentLevelXp;
  final int requiredLevelXp;
  final double levelProgress;
  final bool isPro;
  final bool showProBadge;
  final String? equippedFrameId;
  final String? equippedBadgeId;
  final LeagueDivision division;
  final AppStrings s;
  final VoidCallback onTapAvatar;
  final VoidCallback onTapName;
  final VoidCallback onTapPro;

  const _HeroAthleteCard({
    required this.uid,
    required this.userName,
    required this.avatarIndex,
    this.avatarB64,
    this.avatarMime,
    this.avatarUpdatedAt,
    required this.level,
    required this.currentLevelXp,
    required this.requiredLevelXp,
    required this.levelProgress,
    required this.isPro,
    this.showProBadge = true,
    this.equippedFrameId,
    this.equippedBadgeId,
    required this.division,
    required this.s,
    required this.onTapAvatar,
    required this.onTapName,
    required this.onTapPro,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final clampedProgress = levelProgress.clamp(0.0, 1.0);

    final innerCard = Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(19),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(19),
                gradient: RadialGradient(
                  center: const Alignment(-0.9, -1.0),
                  radius: 1.45,
                  colors: [
                    c.primary.withValues(alpha: isDark ? 0.16 : 0.08),
                    c.primary.withValues(alpha: isDark ? 0.04 : 0.015),
                    Colors.transparent,
                  ],
                  stops: const [0.0, 0.45, 1.0],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _XpAvatarRing(
                  uid: uid,
                  userName: userName,
                  avatarIndex: avatarIndex,
                  avatarB64: avatarB64,
                  avatarMime: avatarMime,
                  avatarUpdatedAt: avatarUpdatedAt,
                  level: level,
                  progress: clampedProgress,
                  frameId: equippedFrameId,
                  onTap: onTapAvatar,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        button: true,
                        label: s.t('Изменить имя профиля', 'Edit profile name'),
                        child: GestureDetector(
                          onTap: onTapName,
                          behavior: HitTestBehavior.opaque,
                          child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                userName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.4,
                                  color: c.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: c.surfaceElevated,
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(color: c.border),
                              ),
                              child: Icon(
                                Icons.edit_rounded,
                                size: 12,
                                color: c.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (showProBadge)
                            _ProPill(isPro: isPro, s: s, onTap: onTapPro),
                          _LeaguePill(division: division, s: s),
                          if (cosmeticById(equippedBadgeId) case final badge?
                              when badge.slot == CosmeticSlot.badge)
                            _CosmeticBadgePill(badge: badge, s: s),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              '$currentLevelXp / $requiredLevelXp XP',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: c.textSecondary,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            s.t('Ур. ${level + 1}', 'Lvl ${level + 1}'),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: c.textMuted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: clampedProgress),
                        duration: const Duration(milliseconds: 600),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, _) {
                          return ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: value,
                              minHeight: 5,
                              backgroundColor: isDark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : c.surfaceElevated,
                              valueColor:
                                  AlwaysStoppedAnimation<Color>(c.primary),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.all(1),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [
                  c.primary.withValues(alpha: 0.45),
                  Colors.white.withValues(alpha: 0.14),
                  Colors.white.withValues(alpha: 0.05),
                ]
              : [
                  c.primary.withValues(alpha: 0.25),
                  c.border,
                  c.border,
                ],
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.35)
                : const Color(0xFF0F172A).withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: innerCard,
    );
  }
}

class _XpAvatarRing extends StatelessWidget {
  final String uid;
  final String userName;
  final int avatarIndex;
  final String? avatarB64;
  final String? avatarMime;
  final DateTime? avatarUpdatedAt;
  final int level;
  final double progress;
  final String? frameId;
  final VoidCallback onTap;

  const _XpAvatarRing({
    required this.uid,
    required this.userName,
    required this.avatarIndex,
    this.avatarB64,
    this.avatarMime,
    this.avatarUpdatedAt,
    required this.level,
    required this.progress,
    this.frameId,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;

    return Semantics(
      button: true,
      label: AppStrings.of(context).t('Изменить фото профиля', 'Change profile photo'),
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
        width: 86,
        height: 94,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            SizedBox(
              width: 82,
              height: 82,
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: progress),
                duration: const Duration(milliseconds: 650),
                curve: Curves.easeOutCubic,
                builder: (context, animValue, child) {
                  return CustomPaint(
                    painter: _XpRingPainter(
                      progress: animValue,
                      trackColor: isDark
                          ? Colors.white.withValues(alpha: 0.09)
                          : c.border,
                      startColor: c.primary,
                      endColor: c.warning,
                    ),
                    child: child,
                  );
                },
                child: Center(
                  child: UserAvatar(
                    uid: uid,
                    displayName: userName,
                    avatarIndex: avatarIndex,
                    avatarB64: avatarB64,
                    avatarMime: avatarMime,
                    avatarUpdatedAt: avatarUpdatedAt,
                    showPresetEmblem: true,
                    useTwoCharInitials: true,
                    borderWidth: 1.5,
                    frameId: frameId,
                    size: 64,
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [c.primary, const Color(0xFFFF7A52)],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: c.surface, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: c.primary.withValues(alpha: 0.35),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  'LVL $level',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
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

class _XpRingPainter extends CustomPainter {
  final double progress;
  final Color trackColor;
  final Color startColor;
  final Color endColor;

  _XpRingPainter({
    required this.progress,
    required this.trackColor,
    required this.startColor,
    required this.endColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 4.5;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);

    if (progress <= 0) return;

    const startAngle = -math.pi / 2;
    final sweepAngle = 2 * math.pi * progress.clamp(0.0, 1.0);

    final progressPaint = Paint()
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: 2 * math.pi,
        colors: [startColor, endColor, startColor],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, startAngle, sweepAngle, false, progressPaint);
  }

  @override
  bool shouldRepaint(covariant _XpRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.startColor != startColor ||
        oldDelegate.endColor != endColor;
  }
}

class _ProPill extends StatelessWidget {
  final bool isPro;
  final AppStrings s;
  final VoidCallback onTap;

  const _ProPill({
    required this.isPro,
    required this.s,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;

    return Semantics(
      button: true,
      label: isPro ? 'FitStreak Pro' : s.t('Базовый план', 'Free plan'),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          gradient: isPro
              ? const LinearGradient(
                  colors: [Color(0xFFF59E0B), Color(0xFFFDE047)],
                )
              : null,
          color: isPro ? null : c.surfaceElevated,
          borderRadius: BorderRadius.circular(20),
          border: isPro ? null : Border.all(color: c.border, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isPro
                  ? Icons.workspace_premium_rounded
                  : Icons.person_outline_rounded,
              size: 12,
              color: isPro ? const Color(0xFF1F1600) : c.textSecondary,
            ),
            const SizedBox(width: 4),
            Text(
              isPro ? 'PRO' : s.t('Базовый', 'Free'),
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: isPro ? FontWeight.w800 : FontWeight.w600,
                letterSpacing: isPro ? 0.5 : 0.2,
                color: isPro ? const Color(0xFF1F1600) : c.textSecondary,
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _CosmeticBadgePill extends StatelessWidget {
  final CosmeticItem badge;
  final AppStrings s;

  const _CosmeticBadgePill({required this.badge, required this.s});

  @override
  Widget build(BuildContext context) {
    final accent = badge.gradientColors.first;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: badge.gradientColors),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.25),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(badge.icon, size: 12, color: const Color(0xFF1F1600)),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              s.t('Стальная воля', 'Iron Will'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFF1F1600),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LeaguePill extends StatelessWidget {
  final LeagueDivision division;
  final AppStrings s;

  const _LeaguePill({required this.division, required this.s});

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDarkTheme;
    final divColor = division.displayColor(isDark: isDark);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: divColor.withValues(alpha: isDark ? 0.14 : 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: divColor.withValues(alpha: isDark ? 0.35 : 0.45),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.shield_rounded, size: 12, color: divColor),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              division.localizedTitle(s),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: divColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
