import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/cosmetic_item.dart';
import '../theme/app_theme.dart';
import 'mascot_companion.dart';
import 'user_avatar.dart';

/// Декоративный фон для Hero-карточки профиля по ID из каталога косметики.
class ProfileBackgroundOverlay extends StatelessWidget {
  final String? bgId;
  final double borderRadius;

  const ProfileBackgroundOverlay({
    super.key,
    required this.bgId,
    this.borderRadius = 19,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final item = cosmeticById(bgId);

    if (item == null || item.slot != CosmeticSlot.profileBackground) {
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(borderRadius),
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
      );
    }

    final colors = item.gradientColors;
    final first = colors.first;
    final last = colors.last;

    return DecoratedBox(
      key: Key('profile_bg_layer_${item.id}'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            first.withValues(alpha: isDark ? 0.34 : 0.18),
            last.withValues(alpha: isDark ? 0.24 : 0.08),
            Colors.transparent,
          ],
          stops: const [0.0, 0.58, 1.0],
        ),
      ),
      child: CustomPaint(
        painter: _ProfileBgAccentPainter(color: first, isDark: isDark),
      ),
    );
  }
}

class _ProfileBgAccentPainter extends CustomPainter {
  final Color color;
  final bool isDark;

  const _ProfileBgAccentPainter({
    required this.color,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final glowPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.85, -0.75),
        radius: 0.9,
        colors: [
          color.withValues(alpha: isDark ? 0.26 : 0.14),
          Colors.transparent,
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, glowPaint);

    final linePaint = Paint()
      ..color = color.withValues(alpha: isDark ? 0.16 : 0.12)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(
      Offset(size.width * 0.92, size.height * 0.18),
      size.height * 0.42,
      linePaint,
    );
    canvas.drawCircle(
      Offset(size.width * 0.92, size.height * 0.18),
      size.height * 0.65,
      linePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ProfileBgAccentPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.isDark != isDark;
}

/// Кастомный процедурный фон постера победы (`VictoryStoryCard`) по ID.
class VictoryBackgroundLayer extends StatelessWidget {
  final String bgId;

  const VictoryBackgroundLayer({super.key, required this.bgId});

  @override
  Widget build(BuildContext context) {
    final item = cosmeticById(bgId);
    final colors = (item != null && item.slot == CosmeticSlot.victoryBackground)
        ? item.gradientColors
        : const [Color(0xFFFF5A36), Color(0xFFFF9F1C)];

    return CustomPaint(
      key: Key('victory_bg_layer_$bgId'),
      painter: _VictoryBgPainter(bgId: bgId, colors: colors),
    );
  }
}

class _VictoryBgPainter extends CustomPainter {
  final String bgId;
  final List<Color> colors;

  const _VictoryBgPainter({required this.bgId, required this.colors});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final first = colors.first;
    final last = colors.last;

    // Глубокий базовый холст для высокого контраста белой типографики.
    canvas.drawRect(rect, Paint()..color = const Color(0xFF0C0E14));

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            first.withValues(alpha: 0.42),
            last.withValues(alpha: 0.24),
            const Color(0xFF0B0D12),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(rect),
    );

    if (bgId == 'victory_bg_neon_grid') {
      final gridPaint = Paint()
        ..color = last.withValues(alpha: 0.22)
        ..strokeWidth = 1.0;
      const step = 28.0;
      for (double x = 0; x <= size.width; x += step) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height * 0.78), gridPaint);
      }
      for (double y = 0; y <= size.height * 0.78; y += step) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
      }
      final glow = Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.75, -0.55),
          radius: 0.9,
          colors: [
            last.withValues(alpha: 0.36),
            Colors.transparent,
          ],
        ).createShader(rect);
      canvas.drawRect(rect, glow);
    } else if (bgId == 'victory_bg_aurora_veil') {
      final ribbon1 = Path()
        ..moveTo(0, size.height * 0.36)
        ..quadraticBezierTo(
          size.width * 0.35,
          size.height * 0.08,
          size.width,
          size.height * 0.28,
        )
        ..lineTo(size.width, 0)
        ..lineTo(0, 0)
        ..close();
      canvas.drawPath(
        ribbon1,
        Paint()
          ..shader = LinearGradient(
            colors: [
              first.withValues(alpha: 0.42),
              last.withValues(alpha: 0.32),
            ],
          ).createShader(rect),
      );
      final ribbon2 = Path()
        ..moveTo(0, size.height * 0.55)
        ..quadraticBezierTo(
          size.width * 0.65,
          size.height * 0.20,
          size.width,
          size.height * 0.52,
        )
        ..lineTo(size.width, size.height * 0.70)
        ..lineTo(0, size.height * 0.70)
        ..close();
      canvas.drawPath(
        ribbon2,
        Paint()
          ..color = first.withValues(alpha: 0.16),
      );
    } else if (bgId == 'victory_bg_gold_horizon') {
      final sunPaint = Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.62, -0.45),
          radius: 0.85,
          colors: [
            const Color(0xFFFDE047).withValues(alpha: 0.42),
            first.withValues(alpha: 0.28),
            last.withValues(alpha: 0.10),
            Colors.transparent,
          ],
          stops: const [0.0, 0.35, 0.68, 1.0],
        ).createShader(rect);
      canvas.drawRect(rect, sunPaint);

      final horizonPaint = Paint()
        ..color = const Color(0xFFFDE047).withValues(alpha: 0.30)
        ..strokeWidth = 1.2;
      canvas.drawLine(
        Offset(0, size.height * 0.56),
        Offset(size.width, size.height * 0.56),
        horizonPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _VictoryBgPainter oldDelegate) =>
      oldDelegate.bgId != bgId || oldDelegate.colors != colors;
}

/// Живой предпросмотр косметического предмета в магазине и Гардеробе.
class CosmeticLivePreviewCard extends StatelessWidget {
  final CosmeticItem item;
  final String userName;
  final int avatarIndex;
  final String? avatarB64;
  final String? avatarMime;
  final DateTime? avatarUpdatedAt;
  final String? equippedFrameId;
  final String? equippedBadgeId;
  final String? equippedProfileBgId;
  final int streakCount;
  final bool isWeeklyStreak;

  const CosmeticLivePreviewCard({
    super.key,
    required this.item,
    required this.userName,
    required this.avatarIndex,
    this.avatarB64,
    this.avatarMime,
    this.avatarUpdatedAt,
    this.equippedFrameId,
    this.equippedBadgeId,
    this.equippedProfileBgId,
    required this.streakCount,
    required this.isWeeklyStreak,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final isDark = context.isDarkTheme;

    Widget previewBody;
    switch (item.slot) {
      case CosmeticSlot.frame:
        previewBody = _buildHeroPreview(
          context,
          s,
          c,
          frameId: item.id,
          badgeId: equippedBadgeId,
          bgId: equippedProfileBgId,
        );
      case CosmeticSlot.badge:
        previewBody = _buildHeroPreview(
          context,
          s,
          c,
          frameId: equippedFrameId,
          badgeId: item.id,
          bgId: equippedProfileBgId,
        );
      case CosmeticSlot.profileBackground:
        previewBody = _buildHeroPreview(
          context,
          s,
          c,
          frameId: equippedFrameId,
          badgeId: equippedBadgeId,
          bgId: item.id,
        );
      case CosmeticSlot.accentTheme:
        previewBody = _buildAccentThemePreview(context, s, c, isDark);
      case CosmeticSlot.victoryBackground:
        previewBody = _buildVictoryPreview(context, s);
      case CosmeticSlot.mascotLook:
        previewBody = _buildMascotLookPreview(context, s, c, isDark);
      case CosmeticSlot.iconSkin:
        previewBody = _buildIconSkinPreview(context, s, c, isDark);
    }

    return Container(
      key: Key('cosmetic_live_preview_${item.id}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: item.gradientColors.first.withValues(alpha: isDark ? 0.36 : 0.28),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.visibility_rounded,
                size: 14,
                color: c.textSecondary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  s.t('Живой предпросмотр', 'Live preview'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: c.textSecondary,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              Flexible(
                child: Text(
                  item.title(s),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          previewBody,
        ],
      ),
    );
  }

  Widget _buildHeroPreview(
    BuildContext context,
    AppStrings s,
    AppThemeColors c, {
    required String? frameId,
    required String? badgeId,
    required String? bgId,
  }) {
    final badgeItem = cosmeticById(badgeId);
    return Container(
      decoration: BoxDecoration(
        color: c.surfaceElevated,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: ProfileBackgroundOverlay(bgId: bgId, borderRadius: 15),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                UserAvatar(
                  uid: 'preview',
                  displayName: userName,
                  avatarIndex: avatarIndex,
                  avatarB64: avatarB64,
                  avatarMime: avatarMime,
                  avatarUpdatedAt: avatarUpdatedAt,
                  size: 52,
                  accentColor: c.primary,
                  isMe: true,
                  frameId: frameId,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        userName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (badgeItem != null &&
                          badgeItem.slot == CosmeticSlot.badge)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: badgeItem.gradientColors,
                            ),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                badgeItem.icon,
                                size: 11,
                                color: const Color(0xFF1F1600),
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  badgeItem.shortLabel(s),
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
                        )
                      else
                        Text(
                          s.streakShort(streakCount, isWeekly: isWeeklyStreak),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: c.textSecondary,
                          ),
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
  }

  Widget _buildAccentThemePreview(
    BuildContext context,
    AppStrings s,
    AppThemeColors c,
    bool isDark,
  ) {
    final palette = resolveAccentPalette(
      item.id,
      brightness: isDark ? Brightness.dark : Brightness.light,
    );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surfaceElevated,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: palette.primary.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [palette.primary, palette.glow],
              ),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(item.icon, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title(s),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _SemanticDot(color: c.success),
                    const SizedBox(width: 6),
                    _SemanticDot(color: c.warning),
                    const SizedBox(width: 6),
                    _SemanticDot(color: c.danger),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: palette.primary,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          s.t('Акцент', 'Accent'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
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

  Widget _buildVictoryPreview(BuildContext context, AppStrings s) {
    return Container(
      height: 118,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: VictoryBackgroundLayer(bgId: item.id),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.12),
                    const Color(0xFF0A0C10).withValues(alpha: 0.85),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  s.t('ПОСТЕР ПОБЕДЫ', 'VICTORY POSTER'),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.72),
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${streakCount > 0 ? streakCount : 7}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 38,
                        fontWeight: FontWeight.w900,
                        height: 0.95,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          s.streakLong(
                            streakCount > 0 ? streakCount : 7,
                            isWeekly: isWeeklyStreak,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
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

  Widget _buildMascotLookPreview(
    BuildContext context,
    AppStrings s,
    AppThemeColors c,
    bool isDark,
  ) {
    final first = item.gradientColors.first;
    final last = item.gradientColors.last;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surfaceElevated,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: first.withValues(alpha: isDark ? 0.38 : 0.28)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            first.withValues(alpha: isDark ? 0.20 : 0.10),
            last.withValues(alpha: isDark ? 0.10 : 0.04),
            c.surfaceElevated,
          ],
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 78,
            height: 78,
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.black.withValues(alpha: 0.22)
                  : Colors.white.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: first.withValues(alpha: 0.35)),
            ),
            child: Center(
              child: MascotCompanion(
                key: Key('preview_mascot_look_${item.id}'),
                pose: 'bear_ready',
                lookId: item.id,
                size: 72,
                animate: false,
                enableIdle: false,
                fallback: Icon(item.icon, size: 34, color: first),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  s.t('Витринный комплект · 3 позы', 'Showcase kit · 3 poses'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: first,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  item.title(s),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  s.t(
                    'Старт, постер победы и мини-аватар',
                    'Ready, victory poster & mini avatar',
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: c.textSecondary,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIconSkinPreview(
    BuildContext context,
    AppStrings s,
    AppThemeColors c,
    bool isDark,
  ) {
    final first = item.gradientColors.first;
    final asset = item.previewAssetPath;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surfaceElevated,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: first.withValues(alpha: isDark ? 0.38 : 0.28)),
      ),
      child: Row(
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: first.withValues(alpha: isDark ? 0.32 : 0.20),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: asset != null
                      ? Image.asset(
                          asset,
                          key: Key('preview_icon_skin_${item.id}'),
                          width: 60,
                          height: 60,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: item.gradientColors,
                              ),
                            ),
                            child: Icon(item.icon, color: Colors.white, size: 28),
                          ),
                        )
                      : Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: item.gradientColors,
                            ),
                          ),
                          child: Icon(item.icon, color: Colors.white, size: 28),
                        ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'FitStreak',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: c.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  s.t('Ярлык на рабочем столе', 'Home screen launcher icon'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: first,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  item.title(s),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  s.t(
                    'Применяется вручную после подтверждения',
                    'Applied manually after confirmation',
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: c.textSecondary,
                    height: 1.25,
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

class _SemanticDot extends StatelessWidget {
  final Color color;
  const _SemanticDot({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

/// Компактный локализованный бейдж титула для карточки профиля, подиума и строк лиги.
/// При `null`, неизвестном ID или несоответствии слоту возвращает `SizedBox.shrink()`.
class CosmeticTitleBadgePill extends StatelessWidget {
  final String? badgeId;
  final bool compact;

  const CosmeticTitleBadgePill({
    super.key,
    required this.badgeId,
    this.compact = false,
  });

  static CosmeticItem? resolve(String? badgeId) {
    final item = cosmeticById(badgeId);
    if (item == null || item.slot != CosmeticSlot.badge) return null;
    return item;
  }

  @override
  Widget build(BuildContext context) {
    final badge = resolve(badgeId);
    if (badge == null) return const SizedBox.shrink();
    final s = AppStrings.of(context);
    final accent = badge.gradientColors.first;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 9,
        vertical: compact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: badge.gradientColors),
        borderRadius: BorderRadius.circular(20),
        boxShadow: compact
            ? null
            : [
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
          Icon(
            badge.icon,
            size: compact ? 10 : 12,
            color: const Color(0xFF1F1600),
          ),
          SizedBox(width: compact ? 3 : 4),
          Flexible(
            child: Text(
              badge.shortLabel(s),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: compact ? 9.5 : 10.5,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF1F1600),
                height: compact ? 1.15 : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
