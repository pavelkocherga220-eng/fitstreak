import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/course.dart';
import '../models/exercise.dart';
import '../models/workout_lesson.dart';
import '../theme/app_theme.dart';

enum MuscleRegion {
  shoulders,
  chest,
  arms,
  core,
  back,
  glutes,
  legs,
  cardio,
}

/// Анализатор целевых групп мышц по упражнениям урока.
class MuscleMapAnalyzer {
  static Set<MuscleRegion> regionsForExercises(Iterable<Exercise> exercises) {
    final result = <MuscleRegion>{};
    for (final ex in exercises) {
      final key = '${ex.id} ${ex.muscleGroup} ${ex.iconName}'.toLowerCase();

      if (_matchesAny(key, const [
        'кардио', 'cardio', 'burpee', 'climber', 'jack', 'march', 'jump',
        'box', 'вынослив', 'пульс', 'bear_crawl', 'hiit',
      ])) {
        result.add(MuscleRegion.cardio);
      }
      if (_matchesAny(key, const [
        'плеч', 'дельт', 'шея', 'shoulder', 'delt', 'neck', 'pike', 'lateral',
      ])) {
        result.add(MuscleRegion.shoulders);
      }
      if (_matchesAny(key, const [
        'груд', 'chest', 'pushup', 'push-up', 'отжим',
      ])) {
        result.add(MuscleRegion.chest);
      }
      if (_matchesAny(key, const [
        'рук', 'трицепс', 'бицепс', 'arm', 'tricep', 'bicep', 'dip', 'pushup',
      ])) {
        result.add(MuscleRegion.arms);
      }
      if (_matchesAny(key, const [
        'кор', 'пресс', 'косы', 'живот', 'core', 'abs', 'oblique', 'plank',
        'crunch', 'dead_bug', 'hollow', 'v_up', 'jackknife', 'scissor',
        'flutter', 'twist', 'side_bend',
      ])) {
        result.add(MuscleRegion.core);
      }
      if (_matchesAny(key, const [
        'спин', 'осанк', 'позвоноч', 'поясниц', 'back', 'spine', 'posture',
        'cat_cow', 'bird_dog', 'superman', 'cobra', 'child_pose', 'thread',
        'good_morning', 'inchworm',
      ])) {
        result.add(MuscleRegion.back);
      }
      if (_matchesAny(key, const [
        'ягодиц', 'тазобедр', 'glute', 'hip', 'bridge', 'clamshell',
        'fire_hydrant', 'kickback', 'pigeon',
      ])) {
        result.add(MuscleRegion.glutes);
      }
      if (_matchesAny(key, const [
        'ног', 'бедр', 'квадриц', 'икр', 'leg', 'quad', 'hamstring', 'calf',
        'squat', 'lunge', 'wall_sit', 'присед', 'выпад',
      ])) {
        result.add(MuscleRegion.legs);
      }
    }

    if (result.isEmpty) {
      result.addAll(const {MuscleRegion.core, MuscleRegion.legs});
    }
    return result;
  }

  static Set<MuscleRegion> regionsForWorkoutType(String workoutType) {
    final t = workoutType.toLowerCase();
    if (t.contains('кардио') || t.contains('cardio') || t.contains('бег') || t.contains('run')) {
      return const {MuscleRegion.cardio, MuscleRegion.legs};
    }
    if (t.contains('йог') || t.contains('yoga') || t.contains('растяж') || t.contains('stretch') || t.contains('пилатес')) {
      return const {MuscleRegion.back, MuscleRegion.core};
    }
    if (t.contains('спин') || t.contains('back')) {
      return const {MuscleRegion.back, MuscleRegion.shoulders};
    }
    if (t.contains('ног') || t.contains('leg') || t.contains('ягодиц')) {
      return const {MuscleRegion.legs, MuscleRegion.glutes};
    }
    return const {MuscleRegion.chest, MuscleRegion.core, MuscleRegion.legs};
  }

  static Set<MuscleRegion> regionsForLesson(
    WorkoutLesson lesson,
    CourseCatalog catalog,
  ) {
    final exercises = lesson.steps
        .map((st) => catalog.exerciseById(st.exerciseId))
        .whereType<Exercise>();
    return regionsForExercises(exercises);
  }

  /// Короткая строка целевых зон для тега на карточке урока (1–2 главные группы).
  static String summaryLabel(
    Set<MuscleRegion> regions,
    AppStrings s,
  ) {
    final nonCardio = regions.where((r) => r != MuscleRegion.cardio).toList();
    if (nonCardio.length >= 4) {
      return s.t('Всё тело', 'Full Body');
    }
    if (nonCardio.isEmpty && regions.contains(MuscleRegion.cardio)) {
      return s.t('Кардио', 'Cardio');
    }

    const priority = [
      MuscleRegion.core,
      MuscleRegion.back,
      MuscleRegion.legs,
      MuscleRegion.glutes,
      MuscleRegion.chest,
      MuscleRegion.shoulders,
      MuscleRegion.arms,
      MuscleRegion.cardio,
    ];

    final labels = <String>[];
    for (final r in priority) {
      if (regions.contains(r)) {
        labels.add(_regionLabel(r, s));
        if (labels.length == 2) break;
      }
    }
    return labels.isEmpty ? s.t('Всё тело', 'Full Body') : labels.join(' · ');
  }

  static String _regionLabel(MuscleRegion region, AppStrings s) {
    switch (region) {
      case MuscleRegion.shoulders:
        return s.t('Плечи', 'Shoulders');
      case MuscleRegion.chest:
        return s.t('Грудь', 'Chest');
      case MuscleRegion.arms:
        return s.t('Руки', 'Arms');
      case MuscleRegion.core:
        return s.t('Кор', 'Core');
      case MuscleRegion.back:
        return s.t('Спина', 'Back');
      case MuscleRegion.glutes:
        return s.t('Ягодицы', 'Glutes');
      case MuscleRegion.legs:
        return s.t('Ноги', 'Legs');
      case MuscleRegion.cardio:
        return s.t('Кардио', 'Cardio');
    }
  }

  static bool _matchesAny(String source, List<String> needles) {
    for (final n in needles) {
      if (source.contains(n)) return true;
    }
    return false;
  }
}

/// Векторная анатомическая карта мышц FitStreak (Dark/Light, без внешних PNG).
class MuscleMapWidget extends StatelessWidget {
  final Set<MuscleRegion> activeRegions;
  final double width;
  final double height;
  final Color? primaryGlow;
  final Color? secondaryGlow;
  final bool showAmbientHalo;

  const MuscleMapWidget({
    super.key,
    required this.activeRegions,
    this.width = 92,
    this.height = 128,
    this.primaryGlow,
    this.secondaryGlow,
    this.showAmbientHalo = true,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final primary = primaryGlow ?? c.primary;
    final secondary = secondaryGlow ?? c.success;

    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _MuscleSilhouettePainter(
          activeRegions: activeRegions,
          primary: primary,
          secondary: secondary,
          bodyFill: isDark ? const Color(0xFF1E2330) : const Color(0xFFE2E8F0),
          bodyStroke: isDark
              ? const Color(0xFF3A4356)
              : const Color(0xFF94A3B8),
          inactiveMuscle: isDark
              ? const Color(0xFF282F40)
              : const Color(0xFFCBD5E1),
          showAmbientHalo: showAmbientHalo,
        ),
      ),
    );
  }
}

class _MuscleSilhouettePainter extends CustomPainter {
  final Set<MuscleRegion> activeRegions;
  final Color primary;
  final Color secondary;
  final Color bodyFill;
  final Color bodyStroke;
  final Color inactiveMuscle;
  final bool showAmbientHalo;

  _MuscleSilhouettePainter({
    required this.activeRegions,
    required this.primary,
    required this.secondary,
    required this.bodyFill,
    required this.bodyStroke,
    required this.inactiveMuscle,
    required this.showAmbientHalo,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;

    final isCardioOnly =
        activeRegions.length == 1 && activeRegions.contains(MuscleRegion.cardio);

    // 1. Мягкое радиальное свечение позади силуэта
    if (showAmbientHalo) {
      final haloColor = isCardioOnly ? secondary : primary;
      final haloPaint = Paint()
        ..shader = RadialGradient(
          colors: [
            haloColor.withValues(alpha: 0.24),
            haloColor.withValues(alpha: 0.0),
          ],
        ).createShader(
          Rect.fromCircle(center: Offset(cx, h * 0.44), radius: w * 0.62),
        );
      canvas.drawCircle(Offset(cx, h * 0.44), w * 0.62, haloPaint);
    }

    final fillPaint = Paint()
      ..color = bodyFill
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = bodyStroke
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..strokeJoin = StrokeJoin.round;

    // 2. Голова и шея
    final headRect = Rect.fromCenter(
      center: Offset(cx, h * 0.11),
      width: w * 0.20,
      height: h * 0.145,
    );
    canvas.drawOval(headRect, fillPaint);
    canvas.drawOval(headRect, strokePaint);

    final neckRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx, h * 0.20),
        width: w * 0.11,
        height: h * 0.06,
      ),
      const Radius.circular(3),
    );
    canvas.drawRRect(neckRect, fillPaint);

    // 3. Торс (анатомический контур V-формы)
    final torsoPath = Path()
      ..moveTo(cx - w * 0.24, h * 0.23)
      ..quadraticBezierTo(cx, h * 0.205, cx + w * 0.24, h * 0.23)
      ..lineTo(cx + w * 0.19, h * 0.48)
      ..lineTo(cx + w * 0.17, h * 0.56)
      ..lineTo(cx - w * 0.17, h * 0.56)
      ..lineTo(cx - w * 0.19, h * 0.48)
      ..close();
    canvas.drawPath(torsoPath, fillPaint);
    canvas.drawPath(torsoPath, strokePaint);

    // 4. Руки (левая и правая)
    void drawArm(double dir) {
      final armPath = Path()
        ..moveTo(cx + dir * w * 0.23, h * 0.235)
        ..quadraticBezierTo(
          cx + dir * w * 0.34,
          h * 0.26,
          cx + dir * w * 0.37,
          h * 0.39,
        )
        ..lineTo(cx + dir * w * 0.41, h * 0.54)
        ..quadraticBezierTo(
          cx + dir * w * 0.38,
          h * 0.57,
          cx + dir * w * 0.33,
          h * 0.55,
        )
        ..lineTo(cx + dir * w * 0.27, h * 0.41)
        ..lineTo(cx + dir * w * 0.21, h * 0.34)
        ..close();
      canvas.drawPath(armPath, fillPaint);
      canvas.drawPath(armPath, strokePaint);
    }

    drawArm(-1);
    drawArm(1);

    // 5. Ноги (левая и правая)
    void drawLeg(double dir) {
      final legPath = Path()
        ..moveTo(cx + dir * w * 0.015, h * 0.555)
        ..lineTo(cx + dir * w * 0.17, h * 0.555)
        ..lineTo(cx + dir * w * 0.18, h * 0.74)
        ..lineTo(cx + dir * w * 0.145, h * 0.935)
        ..quadraticBezierTo(
          cx + dir * w * 0.10,
          h * 0.96,
          cx + dir * w * 0.06,
          h * 0.935,
        )
        ..lineTo(cx + dir * w * 0.055, h * 0.75)
        ..lineTo(cx + dir * w * 0.025, h * 0.59)
        ..close();
      canvas.drawPath(legPath, fillPaint);
      canvas.drawPath(legPath, strokePaint);
    }

    drawLeg(-1);
    drawLeg(1);

    // Хелпер отрисовки мышечной зоны с опциональным неоновым свечением
    void drawMuscleRRect(
      Rect rect,
      double radius, {
      required bool active,
      Color? color,
    }) {
      final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
      if (!active) {
        canvas.drawRRect(rrect, Paint()..color = inactiveMuscle);
        return;
      }
      final col = color ?? primary;
      canvas.drawRRect(
        rrect.inflate(1.5),
        Paint()
          ..color = col.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawRRect(
        rrect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.lerp(col, Colors.white, 0.22)!,
              col,
            ],
          ).createShader(rect),
      );
    }

    final hasShoulders = activeRegions.contains(MuscleRegion.shoulders);
    final hasChest = activeRegions.contains(MuscleRegion.chest);
    final hasArms = activeRegions.contains(MuscleRegion.arms);
    final hasCore = activeRegions.contains(MuscleRegion.core);
    final hasBack = activeRegions.contains(MuscleRegion.back);
    final hasGlutes = activeRegions.contains(MuscleRegion.glutes);
    final hasLegs = activeRegions.contains(MuscleRegion.legs);
    final hasCardio = activeRegions.contains(MuscleRegion.cardio);

    // Плечи / дельты
    for (final dir in const [-1.0, 1.0]) {
      final rect = Rect.fromCenter(
        center: Offset(cx + dir * w * 0.245, h * 0.265),
        width: w * 0.11,
        height: h * 0.075,
      );
      drawMuscleRRect(
        rect,
        6,
        active: hasShoulders || (hasBack && !hasChest),
        color: hasShoulders ? primary : secondary,
      );
    }

    // Грудь
    for (final dir in const [-1.0, 1.0]) {
      final rect = Rect.fromCenter(
        center: Offset(cx + dir * w * 0.088, h * 0.285),
        width: w * 0.145,
        height: h * 0.08,
      );
      drawMuscleRRect(
        rect,
        5,
        active: hasChest || (hasCardio && isCardioOnly),
        color: hasChest ? primary : secondary,
      );
    }

    // Руки (верхняя часть)
    for (final dir in const [-1.0, 1.0]) {
      final rect = Rect.fromCenter(
        center: Offset(cx + dir * w * 0.305, h * 0.365),
        width: w * 0.085,
        height: h * 0.11,
      );
      drawMuscleRRect(rect, 5, active: hasArms, color: primary);
    }

    // Спина / широчайшие (боковые дуги торса, чтобы спина красиво читалась на фронтальном силуэте)
    for (final dir in const [-1.0, 1.0]) {
      final rect = Rect.fromCenter(
        center: Offset(cx + dir * w * 0.155, h * 0.375),
        width: w * 0.055,
        height: h * 0.115,
      );
      drawMuscleRRect(
        rect,
        4,
        active: hasBack,
        color: hasCore ? secondary : primary,
      );
    }

    // Кор / пресс (3 пары сегментов)
    for (var row = 0; row < 3; row++) {
      final y = h * (0.365 + row * 0.054);
      final segW = w * (0.074 - row * 0.004);
      for (final dir in const [-1.0, 1.0]) {
        final rect = Rect.fromCenter(
          center: Offset(cx + dir * (segW * 0.62), y),
          width: segW,
          height: h * 0.04,
        );
        drawMuscleRRect(rect, 3, active: hasCore, color: primary);
      }
    }

    // Ягодицы / бёдра по бокам таза
    for (final dir in const [-1.0, 1.0]) {
      final rect = Rect.fromCenter(
        center: Offset(cx + dir * w * 0.125, h * 0.555),
        width: w * 0.095,
        height: h * 0.07,
      );
      drawMuscleRRect(
        rect,
        5,
        active: hasGlutes,
        color: hasLegs ? secondary : primary,
      );
    }

    // Ноги (квадрицепсы + икры)
    for (final dir in const [-1.0, 1.0]) {
      final quadRect = Rect.fromCenter(
        center: Offset(cx + dir * w * 0.11, h * 0.665),
        width: w * 0.105,
        height: h * 0.15,
      );
      drawMuscleRRect(
        quadRect,
        6,
        active: hasLegs || isCardioOnly,
        color: hasLegs ? primary : secondary,
      );

      final calfRect = Rect.fromCenter(
        center: Offset(cx + dir * w * 0.105, h * 0.835),
        width: w * 0.075,
        height: h * 0.135,
      );
      drawMuscleRRect(
        calfRect,
        5,
        active: hasLegs || hasCardio,
        color: hasLegs ? primary : secondary,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MuscleSilhouettePainter old) =>
      old.activeRegions != activeRegions ||
      old.primary != primary ||
      old.secondary != secondary ||
      old.bodyFill != bodyFill;
}