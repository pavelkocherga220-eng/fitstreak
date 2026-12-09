import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../l10n/app_strings.dart';
import '../models/course.dart';
import '../models/exercise.dart';
import '../models/workout_lesson.dart';
import '../models/workout_session.dart';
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

class ExerciseMuscleProfile {
  final Set<MuscleRegion> primary;
  final Set<MuscleRegion> secondary;

  const ExerciseMuscleProfile({
    required this.primary,
    this.secondary = const {},
  });

  Set<MuscleRegion> get all => {...primary, ...secondary};
}

class MuscleFocusItem {
  final MuscleRegion region;
  final int percent;

  const MuscleFocusItem({required this.region, required this.percent});
}

/// Анализатор целевых мышц (основные + вспомогательные) и процентного фокуса нагрузки.
class MuscleMapAnalyzer {
  /// Определяет основные (primary) и вспомогательные (secondary) группы мышц для одного упражнения.
  static ExerciseMuscleProfile profileForExercise(Exercise ex) {
    final id = ex.id.toLowerCase();
    final mg = ex.muscleGroup.toLowerCase();
    final key = '$id $mg ${ex.iconName}'.toLowerCase();

    final primary = <MuscleRegion>{};
    final secondary = <MuscleRegion>{};

    // Точные анатомические правила по популярным движениям
    if (id.contains('pushup') || id.contains('dip')) {
      primary.add(id.contains('pike') ? MuscleRegion.shoulders : MuscleRegion.chest);
      secondary.addAll(const {MuscleRegion.arms, MuscleRegion.shoulders, MuscleRegion.core});
    } else if (id.contains('plank') || id.contains('hollow') || id.contains('dead_bug')) {
      primary.add(MuscleRegion.core);
      secondary.addAll(const {MuscleRegion.shoulders, MuscleRegion.back});
    } else if (id.contains('squat') || id.contains('lunge') || id.contains('wall_sit')) {
      primary.add(MuscleRegion.legs);
      secondary.addAll(const {MuscleRegion.glutes, MuscleRegion.core});
    } else if (id.contains('bridge') || id.contains('glute') || id.contains('clamshell') || id.contains('hydrant')) {
      primary.add(MuscleRegion.glutes);
      secondary.addAll(const {MuscleRegion.legs, MuscleRegion.back});
    } else if (id.contains('cat_cow') || id.contains('bird_dog') || id.contains('superman') || id.contains('back_ext') || id.contains('thread') || id.contains('cobra') || id.contains('child_pose')) {
      primary.add(MuscleRegion.back);
      secondary.addAll(const {MuscleRegion.core, MuscleRegion.shoulders});
    } else if (id.contains('burpee') || id.contains('climber') || id.contains('jack') || id.contains('march') || id.contains('bear_crawl')) {
      primary.add(MuscleRegion.cardio);
      secondary.addAll(const {MuscleRegion.legs, MuscleRegion.core, MuscleRegion.shoulders});
    } else if (id.contains('crunch') || id.contains('situp') || id.contains('v_up') || id.contains('twist') || id.contains('flutter') || id.contains('scissor') || id.contains('leg_raise')) {
      primary.add(MuscleRegion.core);
      secondary.add(MuscleRegion.legs);
    }

    // Универсальный текстовый разбор RU/EN из muscle_group
    if (_matchesAny(key, const ['кардио', 'cardio', 'пульс', 'вынослив', 'hiit'])) {
      primary.add(MuscleRegion.cardio);
    }
    if (_matchesAny(key, const ['груд', 'chest', 'отжим'])) {
      primary.add(MuscleRegion.chest);
    }
    if (_matchesAny(key, const ['плеч', 'дельт', 'шея', 'трапец', 'shoulder', 'delt', 'neck'])) {
      if (primary.isEmpty) {
        primary.add(MuscleRegion.shoulders);
      } else {
        secondary.add(MuscleRegion.shoulders);
      }
    }
    if (_matchesAny(key, const ['рук', 'трицепс', 'бицепс', 'arm', 'tricep', 'bicep'])) {
      if (primary.isEmpty) {
        primary.add(MuscleRegion.arms);
      } else {
        secondary.add(MuscleRegion.arms);
      }
    }
    if (_matchesAny(key, const ['кор', 'пресс', 'косы', 'живот', 'тали', 'core', 'abs', 'oblique'])) {
      primary.add(MuscleRegion.core);
    }
    if (_matchesAny(key, const ['спин', 'осанк', 'позвоноч', 'поясниц', 'back', 'spine', 'posture'])) {
      primary.add(MuscleRegion.back);
    }
    if (_matchesAny(key, const ['ягодиц', 'тазобедр', 'таз', 'glute', 'hip'])) {
      primary.add(MuscleRegion.glutes);
    }
    if (_matchesAny(key, const ['ног', 'бедр', 'квадриц', 'икр', 'leg', 'quad', 'hamstring', 'calf'])) {
      primary.add(MuscleRegion.legs);
    }

    if (primary.isEmpty) {
      primary.addAll(const {MuscleRegion.core, MuscleRegion.legs});
    }
    secondary.removeAll(primary);

    return ExerciseMuscleProfile(primary: primary, secondary: secondary);
  }

  static ExerciseMuscleProfile profileForLesson(
    WorkoutLesson lesson,
    CourseCatalog catalog,
  ) {
    final counts = <MuscleRegion, double>{};
    for (final st in lesson.steps) {
      final ex = catalog.exerciseById(st.exerciseId);
      if (ex == null) continue;
      final p = profileForExercise(ex);
      for (final r in p.primary) {
        counts[r] = (counts[r] ?? 0) + 1.0;
      }
      for (final r in p.secondary) {
        counts[r] = (counts[r] ?? 0) + 0.45;
      }
    }
    if (counts.isEmpty) {
      return const ExerciseMuscleProfile(
        primary: {MuscleRegion.core, MuscleRegion.legs},
      );
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final maxScore = sorted.first.value;
    final primary = <MuscleRegion>{};
    final secondary = <MuscleRegion>{};
    for (final e in sorted) {
      if (e.value >= maxScore * 0.55) {
        primary.add(e.key);
      } else if (e.value >= maxScore * 0.22) {
        secondary.add(e.key);
      }
    }
    return ExerciseMuscleProfile(primary: primary, secondary: secondary);
  }

  static ExerciseMuscleProfile profileForSessions(
    List<WorkoutSession> sessions,
    CourseCatalog? catalog,
  ) {
    if (sessions.isEmpty) {
      return const ExerciseMuscleProfile(primary: {}, secondary: {});
    }
    final counts = <MuscleRegion, double>{};
    for (final s in sessions) {
      if (s.exerciseIds.isNotEmpty && catalog != null) {
        for (final exId in s.exerciseIds) {
          final ex = catalog.exerciseById(exId);
          if (ex == null) continue;
          final p = profileForExercise(ex);
          for (final r in p.primary) {
            counts[r] = (counts[r] ?? 0) + 1.0;
          }
          for (final r in p.secondary) {
            counts[r] = (counts[r] ?? 0) + 0.4;
          }
        }
      } else {
        for (final r in regionsForWorkoutType(s.type)) {
          counts[r] = (counts[r] ?? 0) + 1.0;
        }
      }
    }
    if (counts.isEmpty) {
      return const ExerciseMuscleProfile(primary: {}, secondary: {});
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final maxScore = sorted.first.value;
    final primary = <MuscleRegion>{};
    final secondary = <MuscleRegion>{};
    for (final e in sorted) {
      if (e.value >= maxScore * 0.5) {
        primary.add(e.key);
      } else if (e.value >= maxScore * 0.18) {
        secondary.add(e.key);
      }
    }
    return ExerciseMuscleProfile(primary: primary, secondary: secondary);
  }

  /// Топ-3 группы мышц урока в процентах (сумма = 100%) для блока «Фокус нагрузки».
  static List<MuscleFocusItem> focusBreakdownForLesson(
    WorkoutLesson lesson,
    CourseCatalog catalog, {
    int maxItems = 3,
  }) {
    final scores = <MuscleRegion, double>{};
    for (final st in lesson.steps) {
      final ex = catalog.exerciseById(st.exerciseId);
      if (ex == null) continue;
      final weight = st.workSeconds.clamp(10, 120).toDouble();
      final p = profileForExercise(ex);
      for (final r in p.primary) {
        scores[r] = (scores[r] ?? 0) + weight;
      }
      for (final r in p.secondary) {
        scores[r] = (scores[r] ?? 0) + weight * 0.35;
      }
    }
    if (scores.isEmpty) {
      return const [
        MuscleFocusItem(region: MuscleRegion.core, percent: 50),
        MuscleFocusItem(region: MuscleRegion.legs, percent: 50),
      ];
    }

    final sorted = scores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = sorted.take(maxItems).toList();
    final total = top.fold<double>(0, (sum, e) => sum + e.value);

    final percents = <int>[];
    var sumPct = 0;
    for (var i = 0; i < top.length; i++) {
      if (i == top.length - 1) {
        percents.add((100 - sumPct).clamp(1, 100));
      } else {
        final pct = ((top[i].value / total) * 100).round().clamp(1, 98);
        percents.add(pct);
        sumPct += pct;
      }
    }

    return [
      for (var i = 0; i < top.length; i++)
        MuscleFocusItem(region: top[i].key, percent: percents[i]),
    ];
  }

  static Set<MuscleRegion> regionsForExercises(Iterable<Exercise> exercises) {
    final result = <MuscleRegion>{};
    for (final ex in exercises) {
      result.addAll(profileForExercise(ex).primary);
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

  static String regionLabel(MuscleRegion region, AppStrings s) {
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

  /// Короткая строка целевых зон для тега (1–2 главные группы).
  static String summaryLabel(Set<MuscleRegion> regions, AppStrings s) {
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
        labels.add(regionLabel(r, s));
        if (labels.length == 2) break;
      }
    }
    return labels.isEmpty ? s.t('Всё тело', 'Full Body') : labels.join(' · ');
  }

  static bool _matchesAny(String source, List<String> needles) {
    for (final n in needles) {
      if (source.contains(n)) return true;
    }
    return false;
  }
}

/// Профессиональная многослойная анатомическая SVG-карта мышц (Спереди + Сзади)
/// с двухуровневой подсветкой: основные мышцы (коралловый) + синергисты (янтарный).
class AnatomicalMuscleMap extends StatelessWidget {
  final Set<MuscleRegion> primaryRegions;
  final Set<MuscleRegion> secondaryRegions;
  final double figureHeight;
  final bool showLabels;
  final bool showLegend;

  const AnatomicalMuscleMap({
    super.key,
    required this.primaryRegions,
    this.secondaryRegions = const {},
    this.figureHeight = 168,
    this.showLabels = true,
    this.showLegend = true,
  });

  factory AnatomicalMuscleMap.forExercise({
    Key? key,
    required Exercise exercise,
    double figureHeight = 152,
    bool showLabels = true,
    bool showLegend = true,
  }) {
    final profile = MuscleMapAnalyzer.profileForExercise(exercise);
    return AnatomicalMuscleMap(
      key: key,
      primaryRegions: profile.primary,
      secondaryRegions: profile.secondary,
      figureHeight: figureHeight,
      showLabels: showLabels,
      showLegend: showLegend,
    );
  }

  String _colorHex(Color color) {
    final r = (color.r * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
    final g = (color.g * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
    final b = (color.b * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
    return '#$r$g$b';
  }

  String _fillFor(
    MuscleRegion region, {
    required String inactiveHex,
    bool allowCardioFallback = false,
  }) {
    final isCardioPrimary = primaryRegions.contains(MuscleRegion.cardio);
    if (primaryRegions.contains(region)) return 'url(#primaryGrad)';
    if (secondaryRegions.contains(region)) return 'url(#secondaryGrad)';
    if (allowCardioFallback && isCardioPrimary) return 'url(#secondaryGrad)';
    return inactiveHex;
  }

  String _strokeFor(
    MuscleRegion region, {
    required String inactiveStroke,
    required String primaryStroke,
    required String secondaryStroke,
    bool allowCardioFallback = false,
  }) {
    final isCardioPrimary = primaryRegions.contains(MuscleRegion.cardio);
    if (primaryRegions.contains(region)) return primaryStroke;
    if (secondaryRegions.contains(region)) return secondaryStroke;
    if (allowCardioFallback && isCardioPrimary) return secondaryStroke;
    return inactiveStroke;
  }

  String _buildFrontSvg(bool isDark) {
    final bodyFill = isDark ? '#151923' : '#E2E8F0';
    final bodyStroke = isDark ? '#323B4E' : '#94A3B8';
    final inactive = isDark ? '#1F2534' : '#CBD5E1';
    final inactiveStroke = isDark ? '#2B3345' : '#94A3B8';
    final primaryTop = _colorHex(const Color(0xFFFF7A59));
    final primaryBot = _colorHex(AppColors.primary);
    final secTop = _colorHex(const Color(0xFFFBBF24));
    final secBot = _colorHex(const Color(0xFFD97706));
    const pStroke = '#FF9C82';
    const sStroke = '#FCD34D';

    final shFill = _fillFor(MuscleRegion.shoulders, inactiveHex: inactive);
    final shStroke = _strokeFor(MuscleRegion.shoulders, inactiveStroke: inactiveStroke, primaryStroke: pStroke, secondaryStroke: sStroke);
    final chFill = _fillFor(MuscleRegion.chest, inactiveHex: inactive);
    final chStroke = _strokeFor(MuscleRegion.chest, inactiveStroke: inactiveStroke, primaryStroke: pStroke, secondaryStroke: sStroke);
    final armFill = _fillFor(MuscleRegion.arms, inactiveHex: inactive);
    final armStroke = _strokeFor(MuscleRegion.arms, inactiveStroke: inactiveStroke, primaryStroke: pStroke, secondaryStroke: sStroke);
    final coreFill = _fillFor(MuscleRegion.core, inactiveHex: inactive);
    final coreStroke = _strokeFor(MuscleRegion.core, inactiveStroke: inactiveStroke, primaryStroke: pStroke, secondaryStroke: sStroke);
    final legFill = _fillFor(MuscleRegion.legs, inactiveHex: inactive, allowCardioFallback: true);
    final legStroke = _strokeFor(MuscleRegion.legs, inactiveStroke: inactiveStroke, primaryStroke: pStroke, secondaryStroke: sStroke, allowCardioFallback: true);
    final cardioActive = primaryRegions.contains(MuscleRegion.cardio) ||
        secondaryRegions.contains(MuscleRegion.cardio);

    return '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 420">
  <defs>
    <linearGradient id="primaryGrad" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="$primaryTop"/>
      <stop offset="100%" stop-color="$primaryBot"/>
    </linearGradient>
    <linearGradient id="secondaryGrad" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="$secTop" stop-opacity="0.78"/>
      <stop offset="100%" stop-color="$secBot" stop-opacity="0.70"/>
    </linearGradient>
  </defs>

  <!-- Базовый атлетический силуэт (Спереди) -->
  <path d="M100 14 C111 14 117 22 117 34 C117 44 111 53 107 55 L108 65 C119 68 134 73 144 82 C154 91 156 108 158 128 L166 174 C169 190 173 206 174 218 C175 227 171 236 166 236 C161 236 158 228 157 219 L147 176 L139 135 C137 148 134 166 132 184 C136 202 140 226 139 254 C138 278 133 296 131 312 C135 330 136 350 132 372 L127 396 C131 402 135 407 132 411 C127 414 114 413 111 406 L112 392 L109 354 C108 334 107 316 106 302 L102 232 L98 232 L94 302 C93 316 92 334 91 354 L88 392 L89 406 C86 413 73 414 68 411 C65 407 69 402 73 396 L68 372 C64 350 65 330 69 312 C67 296 62 278 61 254 C60 226 64 202 68 184 C66 166 63 148 61 135 L53 176 L43 219 C42 228 39 236 34 236 C29 236 25 227 26 218 C27 206 31 190 34 174 L42 128 C44 108 46 91 56 82 C66 73 81 68 92 65 L93 55 C89 53 83 44 83 34 C83 22 89 14 100 14 Z"
        fill="$bodyFill" stroke="$bodyStroke" stroke-width="1.6" stroke-linejoin="round"/>

  <!-- Плечи (Дельты + верх трапеций) -->
  <path d="M91 66 C81 69 72 73 65 78 L88 79 Z" fill="$shFill" stroke="$shStroke" stroke-width="0.9"/>
  <path d="M109 66 C119 69 128 73 135 78 L112 79 Z" fill="$shFill" stroke="$shStroke" stroke-width="0.9"/>
  <path d="M64 81 C51 86 45 100 46 116 C51 122 60 120 65 111 C67 101 67 90 64 81 Z" fill="$shFill" stroke="$shStroke" stroke-width="1.0"/>
  <path d="M136 81 C149 86 155 100 154 116 C149 122 140 120 135 111 C133 101 133 90 136 81 Z" fill="$shFill" stroke="$shStroke" stroke-width="1.0"/>

  <!-- Грудные мышцы -->
  <path d="M98 84 C87 82 74 84 68 91 C66 101 68 113 76 117 C85 120 94 119 98 115 Z" fill="$chFill" stroke="$chStroke" stroke-width="1.0"/>
  <path d="M102 84 C113 82 126 84 132 91 C134 101 132 113 124 117 C115 120 106 119 102 115 Z" fill="$chFill" stroke="$chStroke" stroke-width="1.0"/>

  <!-- Руки (Бицепсы и предплечья) -->
  <path d="M47 121 C44 136 44 152 48 164 C55 166 61 157 62 142 C63 130 61 122 55 119 Z" fill="$armFill" stroke="$armStroke" stroke-width="0.95"/>
  <path d="M153 121 C156 136 156 152 152 164 C145 166 139 157 138 142 C137 130 139 122 145 119 Z" fill="$armFill" stroke="$armStroke" stroke-width="0.95"/>
  <path d="M45 168 C40 183 36 198 35 212 C40 214 45 210 49 196 C52 184 53 174 50 168 Z" fill="$armFill" stroke="$armStroke" stroke-width="0.85"/>
  <path d="M155 168 C160 183 164 198 165 212 C160 214 155 210 151 196 C148 184 147 174 150 168 Z" fill="$armFill" stroke="$armStroke" stroke-width="0.85"/>

  <!-- Пресс и косые (Кор) -->
  <path d="M84 124 C89 123 94 123 98 124 L98 139 C93 140 88 140 84 138 Z" fill="$coreFill" stroke="$coreStroke" stroke-width="0.9"/>
  <path d="M102 124 C106 123 111 123 116 124 L116 138 C112 140 107 140 102 139 Z" fill="$coreFill" stroke="$coreStroke" stroke-width="0.9"/>
  <path d="M84 143 C89 142 94 142 98 143 L98 159 C93 160 88 160 85 158 Z" fill="$coreFill" stroke="$coreStroke" stroke-width="0.9"/>
  <path d="M102 143 C106 142 111 142 116 143 L115 158 C112 160 107 160 102 159 Z" fill="$coreFill" stroke="$coreStroke" stroke-width="0.9"/>
  <path d="M86 163 C90 162 94 162 98 163 L98 184 C93 187 89 183 87 176 Z" fill="$coreFill" stroke="$coreStroke" stroke-width="0.9"/>
  <path d="M102 163 C106 162 110 162 114 163 L113 176 C111 183 107 187 102 184 Z" fill="$coreFill" stroke="$coreStroke" stroke-width="0.9"/>
  <!-- Косые -->
  <path d="M71 126 C75 125 79 127 81 135 L82 175 C77 177 72 171 71 158 Z" fill="$coreFill" stroke="$coreStroke" stroke-width="0.85"/>
  <path d="M129 126 C125 125 121 127 119 135 L118 175 C123 177 128 171 129 158 Z" fill="$coreFill" stroke="$coreStroke" stroke-width="0.85"/>

  <!-- Ноги (Квадрицепсы + икры) -->
  <path d="M71 214 C65 236 65 268 72 298 C79 302 88 298 92 282 C95 260 95 236 90 218 Z" fill="$legFill" stroke="$legStroke" stroke-width="1.0"/>
  <path d="M129 214 C135 236 135 268 128 298 C121 302 112 298 108 282 C105 260 105 236 110 218 Z" fill="$legFill" stroke="$legStroke" stroke-width="1.0"/>
  <path d="M73 324 C68 342 69 364 75 384 C81 386 86 376 87 356 C88 338 84 324 73 324 Z" fill="$legFill" stroke="$legStroke" stroke-width="0.95"/>
  <path d="M127 324 C132 342 131 364 125 384 C119 386 114 376 113 356 C112 338 116 324 127 324 Z" fill="$legFill" stroke="$legStroke" stroke-width="0.95"/>

  ${cardioActive ? '<circle cx="111" cy="100" r="9" fill="#10B981" fill-opacity="0.28"/><circle cx="111" cy="100" r="4.5" fill="#10B981"/>' : ''}
</svg>
''';
  }

  String _buildBackSvg(bool isDark) {
    final bodyFill = isDark ? '#151923' : '#E2E8F0';
    final bodyStroke = isDark ? '#323B4E' : '#94A3B8';
    final inactive = isDark ? '#1F2534' : '#CBD5E1';
    final inactiveStroke = isDark ? '#2B3345' : '#94A3B8';
    final primaryTop = _colorHex(const Color(0xFFFF7A59));
    final primaryBot = _colorHex(AppColors.primary);
    final secTop = _colorHex(const Color(0xFFFBBF24));
    final secBot = _colorHex(const Color(0xFFD97706));
    const pStroke = '#FF9C82';
    const sStroke = '#FCD34D';

    final shFill = _fillFor(MuscleRegion.shoulders, inactiveHex: inactive);
    final shStroke = _strokeFor(MuscleRegion.shoulders, inactiveStroke: inactiveStroke, primaryStroke: pStroke, secondaryStroke: sStroke);
    final backFill = _fillFor(MuscleRegion.back, inactiveHex: inactive);
    final backStroke = _strokeFor(MuscleRegion.back, inactiveStroke: inactiveStroke, primaryStroke: pStroke, secondaryStroke: sStroke);
    final armFill = _fillFor(MuscleRegion.arms, inactiveHex: inactive);
    final armStroke = _strokeFor(MuscleRegion.arms, inactiveStroke: inactiveStroke, primaryStroke: pStroke, secondaryStroke: sStroke);
    final gluteFill = _fillFor(MuscleRegion.glutes, inactiveHex: inactive);
    final gluteStroke = _strokeFor(MuscleRegion.glutes, inactiveStroke: inactiveStroke, primaryStroke: pStroke, secondaryStroke: sStroke);
    final legFill = _fillFor(MuscleRegion.legs, inactiveHex: inactive, allowCardioFallback: true);
    final legStroke = _strokeFor(MuscleRegion.legs, inactiveStroke: inactiveStroke, primaryStroke: pStroke, secondaryStroke: sStroke, allowCardioFallback: true);

    return '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 420">
  <defs>
    <linearGradient id="primaryGrad" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="$primaryTop"/>
      <stop offset="100%" stop-color="$primaryBot"/>
    </linearGradient>
    <linearGradient id="secondaryGrad" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="$secTop" stop-opacity="0.78"/>
      <stop offset="100%" stop-color="$secBot" stop-opacity="0.70"/>
    </linearGradient>
  </defs>

  <!-- Базовый атлетический силуэт (Сзади) -->
  <path d="M100 14 C111 14 117 22 117 34 C117 44 111 53 107 55 L108 65 C119 68 134 73 144 82 C154 91 156 108 158 128 L166 174 C169 190 173 206 174 218 C175 227 171 236 166 236 C161 236 158 228 157 219 L147 176 L139 135 C137 148 134 166 132 184 C136 202 140 226 139 254 C138 278 133 296 131 312 C135 330 136 350 132 372 L127 396 C131 402 135 407 132 411 C127 414 114 413 111 406 L112 392 L109 354 C108 334 107 316 106 302 L102 232 L98 232 L94 302 C93 316 92 334 91 354 L88 392 L89 406 C86 413 73 414 68 411 C65 407 69 402 73 396 L68 372 C64 350 65 330 69 312 C67 296 62 278 61 254 C60 226 64 202 68 184 C66 166 63 148 61 135 L53 176 L43 219 C42 228 39 236 34 236 C29 236 25 227 26 218 C27 206 31 190 34 174 L42 128 C44 108 46 91 56 82 C66 73 81 68 92 65 L93 55 C89 53 83 44 83 34 C83 22 89 14 100 14 Z"
        fill="$bodyFill" stroke="$bodyStroke" stroke-width="1.6" stroke-linejoin="round"/>

  <!-- Задние дельты -->
  <path d="M64 81 C51 86 45 100 46 116 C51 122 60 120 65 111 C67 101 67 90 64 81 Z" fill="$shFill" stroke="$shStroke" stroke-width="1.0"/>
  <path d="M136 81 C149 86 155 100 154 116 C149 122 140 120 135 111 C133 101 133 90 136 81 Z" fill="$shFill" stroke="$shStroke" stroke-width="1.0"/>

  <!-- Трапеции, широчайшие и разгибатели спины -->
  <path d="M100 66 C90 68 78 74 71 84 C77 100 88 118 100 128 C112 118 123 100 129 84 C122 74 110 68 100 66 Z" fill="$backFill" stroke="$backStroke" stroke-width="1.0"/>
  <path d="M69 102 C65 124 68 148 79 168 L94 148 L92 120 Z" fill="$backFill" stroke="$backStroke" stroke-width="1.0"/>
  <path d="M131 102 C135 124 132 148 121 168 L106 148 L108 120 Z" fill="$backFill" stroke="$backStroke" stroke-width="1.0"/>
  <path d="M87 152 L98 152 L97 190 L85 186 Z" fill="$backFill" stroke="$backStroke" stroke-width="0.9"/>
  <path d="M102 152 L113 152 L115 186 L103 190 Z" fill="$backFill" stroke="$backStroke" stroke-width="0.9"/>

  <!-- Трицепсы и предплечья -->
  <path d="M47 121 C44 136 44 152 48 164 C55 166 61 157 62 142 C63 130 61 122 55 119 Z" fill="$armFill" stroke="$armStroke" stroke-width="0.95"/>
  <path d="M153 121 C156 136 156 152 152 164 C145 166 139 157 138 142 C137 130 139 122 145 119 Z" fill="$armFill" stroke="$armStroke" stroke-width="0.95"/>

  <!-- Ягодицы -->
  <path d="M72 194 C64 208 65 228 74 238 C84 242 94 238 98 228 L98 196 Z" fill="$gluteFill" stroke="$gluteStroke" stroke-width="1.0"/>
  <path d="M128 194 C136 208 135 228 126 238 C116 242 106 238 102 228 L102 196 Z" fill="$gluteFill" stroke="$gluteStroke" stroke-width="1.0"/>

  <!-- Задняя поверхность бедра + икры -->
  <path d="M70 242 C66 264 68 286 74 304 C82 306 90 300 93 284 C95 266 95 250 93 240 Z" fill="$legFill" stroke="$legStroke" stroke-width="1.0"/>
  <path d="M130 242 C134 264 132 286 126 304 C118 306 110 300 107 284 C105 266 105 250 107 240 Z" fill="$legFill" stroke="$legStroke" stroke-width="1.0"/>
  <path d="M73 320 C67 338 68 362 76 382 C83 384 89 372 89 350 C90 334 85 320 73 320 Z" fill="$legFill" stroke="$legStroke" stroke-width="0.95"/>
  <path d="M127 320 C133 338 132 362 124 382 C117 384 111 372 111 350 C110 334 115 320 127 320 Z" fill="$legFill" stroke="$legStroke" stroke-width="0.95"/>
</svg>
''';
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final figureWidth = figureHeight * (200 / 420);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SvgPicture.string(
                  _buildFrontSvg(isDark),
                  width: figureWidth,
                  height: figureHeight,
                ),
                if (showLabels) ...[
                  const SizedBox(height: 6),
                  Text(
                    s.t('Спереди', 'Front'),
                    style: TextStyle(
                      color: c.textMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(width: 28),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SvgPicture.string(
                  _buildBackSvg(isDark),
                  width: figureWidth,
                  height: figureHeight,
                ),
                if (showLabels) ...[
                  const SizedBox(height: 6),
                  Text(
                    s.t('Сзади', 'Back'),
                    style: TextStyle(
                      color: c.textMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
        if (showLegend &&
            (primaryRegions.isNotEmpty || secondaryRegions.isNotEmpty)) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              _LegendDot(
                color: c.primary,
                label: s.t('Основные', 'Primary'),
              ),
              if (secondaryRegions.isNotEmpty)
                _LegendDot(
                  color: c.warning,
                  label: s.t('Вспомогательные', 'Secondary'),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            color: c.textSecondary,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// Обратно совместимая обёртка: всегда рисует качественный анатомический SVG.
class MuscleMapWidget extends StatelessWidget {
  final Set<MuscleRegion> activeRegions;
  final Set<MuscleRegion> secondaryRegions;
  final double height;

  const MuscleMapWidget({
    super.key,
    required this.activeRegions,
    this.secondaryRegions = const {},
    this.height = 148,
  });

  @override
  Widget build(BuildContext context) {
    return AnatomicalMuscleMap(
      primaryRegions: activeRegions,
      secondaryRegions: secondaryRegions,
      figureHeight: height,
      showLabels: false,
      showLegend: false,
    );
  }
}