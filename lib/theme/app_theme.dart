import 'package:flutter/material.dart';

import '../models/cosmetic_item.dart' show resolveAccentPalette;

/// Цветовые токены дизайн-системы FitStreak.
class AppColors {
  AppColors._();

  // Акценты
  static const Color primary = Color(0xFFFF5A36); // Кораллово-оранжевый
  static const Color primaryPressed = Color(0xFFE04826);
  static const Color success = Color(0xFF10B981); // Изумрудный
  static const Color warning = Color(0xFFF59E0B);
  static const Color danger = Color(0xFFEF4444);
  static const Color sky = Color(0xFF38BDF8);
  static const Color violet = Color(0xFFA78BFA);

  // Тёмная тема (глубокий графит)
  static const Color darkBg = Color(0xFF0F1115);
  static const Color darkSurface = Color(0xFF181B22);
  static const Color darkSurfaceElevated = Color(0xFF20242E);
  static const Color darkBorder = Color(0x1AFFFFFF); // 10% white
  static const Color darkTextPrimary = Color(0xFFF8FAFC);
  static const Color darkTextSecondary = Color(0xFF94A3B8);
  static const Color darkTextMuted = Color(0xFF8B9BB4);

  // Светлая тема (чистый off-white)
  static const Color lightBg = Color(0xFFF7F8FA);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceElevated = Color(0xFFF1F5F9);
  static const Color lightBorder = Color(0xFFE2E8F0);
  static const Color lightTextPrimary = Color(0xFF0F172A);
  static const Color lightTextSecondary = Color(0xFF475569);
  static const Color lightTextMuted = Color(0xFF64748B);
}

/// Спортивная геометрия скруглений.
class AppRadius {
  AppRadius._();

  static const double card = 14.0;
  static const double tile = 16.0;
  static const double cardLg = 18.0;
  static const double button = 14.0;
  static const double input = 12.0;
  static const double badge = 10.0;
  static const double sheet = 20.0;
  static const double sheetLg = 24.0;
  static const double pill = 999.0;
}

/// Семантические цвета активной темы (доступны через `context.appColors`).
@immutable
class AppThemeColors extends ThemeExtension<AppThemeColors> {
  final Color bg;
  final Color surface;
  final Color surfaceElevated;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color primary;
  final Color primaryPressed;
  final Color accentGlow;
  final Color success;
  final Color warning;
  final Color danger;

  const AppThemeColors({
    required this.bg,
    required this.surface,
    required this.surfaceElevated,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.primary,
    this.primaryPressed = AppColors.primaryPressed,
    this.accentGlow = const Color(0xFFFF9F1C),
    required this.success,
    required this.warning,
    required this.danger,
  });

  static const AppThemeColors dark = AppThemeColors(
    bg: AppColors.darkBg,
    surface: AppColors.darkSurface,
    surfaceElevated: AppColors.darkSurfaceElevated,
    border: AppColors.darkBorder,
    textPrimary: AppColors.darkTextPrimary,
    textSecondary: AppColors.darkTextSecondary,
    textMuted: AppColors.darkTextMuted,
    primary: AppColors.primary,
    primaryPressed: AppColors.primaryPressed,
    accentGlow: Color(0xFFFF9F1C),
    success: AppColors.success,
    warning: AppColors.warning,
    danger: AppColors.danger,
  );

  static const AppThemeColors light = AppThemeColors(
    bg: AppColors.lightBg,
    surface: AppColors.lightSurface,
    surfaceElevated: AppColors.lightSurfaceElevated,
    border: AppColors.lightBorder,
    textPrimary: AppColors.lightTextPrimary,
    textSecondary: AppColors.lightTextSecondary,
    textMuted: AppColors.lightTextMuted,
    primary: AppColors.primary,
    primaryPressed: AppColors.primaryPressed,
    accentGlow: Color(0xFFFF9F1C),
    success: AppColors.success,
    warning: AppColors.warning,
    danger: AppColors.danger,
  );

  @override
  AppThemeColors copyWith({
    Color? bg,
    Color? surface,
    Color? surfaceElevated,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? primary,
    Color? primaryPressed,
    Color? accentGlow,
    Color? success,
    Color? warning,
    Color? danger,
  }) {
    return AppThemeColors(
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      primary: primary ?? this.primary,
      primaryPressed: primaryPressed ?? this.primaryPressed,
      accentGlow: accentGlow ?? this.accentGlow,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
    );
  }

  @override
  AppThemeColors lerp(ThemeExtension<AppThemeColors>? other, double t) {
    if (other is! AppThemeColors) return this;
    return AppThemeColors(
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      primaryPressed: Color.lerp(primaryPressed, other.primaryPressed, t)!,
      accentGlow: Color.lerp(accentGlow, other.accentGlow, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
    );
  }
}

extension AppThemeContext on BuildContext {
  AppThemeColors get appColors =>
      Theme.of(this).extension<AppThemeColors>() ?? AppThemeColors.dark;

  bool get isDarkTheme => Theme.of(this).brightness == Brightness.dark;
}

/// Фабрика тем FitStreak (Тёмная и Светлая).
class AppTheme {
  AppTheme._();

  static ThemeData dark({String? accentThemeId}) {
    final palette = resolveAccentPalette(
      accentThemeId,
      brightness: Brightness.dark,
    );
    return _build(
      Brightness.dark,
      AppThemeColors.dark.copyWith(
        primary: palette.primary,
        primaryPressed: palette.primaryPressed,
        accentGlow: palette.glow,
      ),
    );
  }

  static ThemeData light({String? accentThemeId}) {
    final palette = resolveAccentPalette(
      accentThemeId,
      brightness: Brightness.light,
    );
    return _build(
      Brightness.light,
      AppThemeColors.light.copyWith(
        primary: palette.primary,
        primaryPressed: palette.primaryPressed,
        accentGlow: palette.glow,
      ),
    );
  }

  static ThemeData _build(Brightness brightness, AppThemeColors c) {
    final isDark = brightness == Brightness.dark;

    final colorScheme = isDark
        ? ColorScheme.dark(
            primary: c.primary,
            secondary: c.success,
            surface: c.surface,
            onPrimary: Colors.white,
            onSecondary: Colors.white,
            onSurface: c.textPrimary,
            error: c.danger,
          )
        : ColorScheme.light(
            primary: c.primary,
            secondary: c.success,
            surface: c.surface,
            onPrimary: Colors.white,
            onSecondary: Colors.white,
            onSurface: c.textPrimary,
            error: c.danger,
          );

    return ThemeData(
      fontFamily: 'Onest',
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: c.bg,
      primaryColor: c.primary,
      dividerColor: c.border,
      extensions: [c],
      appBarTheme: AppBarTheme(
        backgroundColor: c.bg,
        foregroundColor: c.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: c.textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: c.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          shadowColor: Colors.transparent,
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.textPrimary,
          backgroundColor: c.surface,
          elevation: 0,
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          side: BorderSide(color: c.border, width: 1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.textSecondary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surfaceElevated,
        hintStyle: TextStyle(color: c.textMuted, fontSize: 14),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.input),
          borderSide: BorderSide(color: c.border, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.input),
          borderSide: BorderSide(color: c.border, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.input),
          borderSide: BorderSide(color: c.primary, width: 1.5),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          return Colors.white;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return c.primary;
          return isDark ? const Color(0xFF2C313D) : const Color(0xFFCBD5E1);
        }),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.sheet),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark
            ? const Color(0xFF262B36)
            : const Color(0xFF0F172A),
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.input),
        ),
      ),
    );
  }
}

/// Тактильная 3D-карточка дизайн-системы (1px контур + плотная нижняя 2.5px грань).
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final Color? backgroundColor;
  final VoidCallback? onTap;

  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
    this.backgroundColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final radius = BorderRadius.circular(AppRadius.card);
    final lipColor = borderColor != null
        ? Color.alphaBlend(
            borderColor!.withValues(alpha: isDark ? 0.36 : 0.28),
            isDark ? const Color(0xFF0A0C10) : const Color(0xFFD8E0EA),
          )
        : (isDark ? const Color(0xFF0A0C10) : const Color(0xFFD8E0EA));
    final ambientShadowColor = isDark
        ? Colors.black.withValues(alpha: 0.24)
        : const Color(0xFF0F172A).withValues(alpha: 0.05);

    final content = Padding(padding: padding, child: child);

    return Container(
      decoration: BoxDecoration(
        color: backgroundColor ?? c.surface,
        borderRadius: radius,
        border: Border.all(color: borderColor ?? c.border, width: 1),
        boxShadow: [
          BoxShadow(
            color: lipColor,
            offset: const Offset(0, 2.5),
            blurRadius: 0,
          ),
          BoxShadow(
            color: ambientShadowColor,
            offset: const Offset(0, 6),
            blurRadius: 14,
            spreadRadius: -2,
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: onTap == null
            ? content
            : InkWell(
                onTap: onTap,
                splashColor: Colors.transparent,
                highlightColor: c.primary.withValues(alpha: 0.06),
                borderRadius: radius,
                child: content,
              ),
      ),
    );
  }
}

/// Bento-плитка дизайн-системы: приподнятая стеклянная поверхность в тёмной
/// теме (с опциональным радиальным акцентом) и чистая светлая карточка днём.
class AppBentoCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? accentColor;
  final Color? borderColor;
  final Color? backgroundColor;
  final VoidCallback? onTap;

  const AppBentoCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = AppRadius.tile,
    this.accentColor,
    this.borderColor,
    this.backgroundColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final br = BorderRadius.circular(radius);
    final baseSurface =
        backgroundColor ?? (isDark ? c.surfaceElevated : c.surface);
    final effectiveBorder =
        borderColor ??
        (isDark
            ? (accentColor != null
                  ? accentColor!.withValues(alpha: 0.28)
                  : Colors.white.withValues(alpha: 0.11))
            : (accentColor != null
                  ? accentColor!.withValues(alpha: 0.22)
                  : c.border));

    final gradient = isDark && accentColor != null
        ? RadialGradient(
            center: Alignment.topLeft,
            radius: 1.35,
            colors: [
              Color.alphaBlend(
                accentColor!.withValues(alpha: 0.16),
                baseSurface,
              ),
              baseSurface,
            ],
            stops: const [0.0, 0.88],
          )
        : null;

    final content = Padding(padding: padding, child: child);

    return Container(
      decoration: BoxDecoration(
        color: gradient == null ? baseSurface : null,
        gradient: gradient,
        borderRadius: br,
        border: Border.all(color: effectiveBorder, width: 1),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.26)
                : const Color(0xFF0F172A).withValues(alpha: 0.05),
            offset: const Offset(0, 4),
            blurRadius: isDark ? 14 : 12,
            spreadRadius: isDark ? -2 : 0,
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: br,
        clipBehavior: Clip.antiAlias,
        child: onTap == null
            ? content
            : InkWell(
                onTap: onTap,
                splashColor: Colors.transparent,
                highlightColor: (accentColor ?? c.primary).withValues(
                  alpha: 0.07,
                ),
                borderRadius: br,
                child: content,
              ),
      ),
    );
  }
}
