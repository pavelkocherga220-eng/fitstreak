import '../l10n/app_strings.dart';

/// Разовые награды в Кристаллах за каждый уровень (1/5 → 5/5) многоуровневого достижения.
const List<int> achievementTierRewards = [10, 20, 35, 50, 80];

/// Идентификаторы 7 многоуровневых линеек достижений.
abstract final class AchievementTrackIds {
  static const String streak = 'streak';
  static const String totalXp = 'total_xp';
  static const String workouts = 'workouts';
  static const String quests = 'quests';
  static const String league = 'league';
  static const String timeOfDay = 'time_of_day';
  static const String lessons = 'lessons';
}

/// Описание одной многоуровневой линейки достижений (5 уровней).
class AchievementTrack {
  final String id;
  final String svgIconAsset;
  final List<int> thresholds;
  final String titleRu;
  final String titleEn;
  final String subtitleRu;
  final String subtitleEn;
  final int accentColorValue;

  const AchievementTrack({
    required this.id,
    required this.svgIconAsset,
    required this.thresholds,
    required this.titleRu,
    required this.titleEn,
    required this.subtitleRu,
    required this.subtitleEn,
    required this.accentColorValue,
  });

  String localizedTitle(AppStrings s) => s.isEn ? titleEn : titleRu;

  String localizedSubtitle(AppStrings s) => s.isEn ? subtitleEn : subtitleRu;

  /// Локализованное описание цели для конкретного тира [tier] (1..5).
  String localizedTierGoal(
    AppStrings s,
    int tier, {
    bool isWeeklyStreak = false,
  }) {
    final target = thresholds[(tier - 1).clamp(0, thresholds.length - 1)];
    switch (id) {
      case AchievementTrackIds.streak:
        return s.streakAchievementDesc(target, isWeekly: isWeeklyStreak);
      case AchievementTrackIds.totalXp:
        return s.t('Накопить $target XP', 'Earn $target XP');
      case AchievementTrackIds.workouts:
        return s.t('Завершить $target трен.', 'Complete $target workouts');
      case AchievementTrackIds.quests:
        return s.t('Выполнить $target квест.', 'Complete $target quests');
      case AchievementTrackIds.league:
        return _leagueTierGoal(s, tier);
      case AchievementTrackIds.timeOfDay:
        return s.t(
          '$target трен. утром или вечером',
          '$target morning or evening workouts',
        );
      case AchievementTrackIds.lessons:
        return s.t(
          'Пройти ${s.lessonsCount(target)}',
          'Complete ${s.lessonsCount(target)}',
        );
      default:
        return localizedSubtitle(s);
    }
  }

  String _leagueTierGoal(AppStrings s, int tier) {
    switch (tier) {
      case 1:
        return s.t('Серебро или 1 призовое место', 'Reach Silver or 1 podium');
      case 2:
        return s.t('Золото или 2 призовых места', 'Reach Gold or 2 podiums');
      case 3:
        return s.t('Сапфир или 3 призовых места', 'Reach Sapphire or 3 podiums');
      case 4:
        return s.t('Алмаз или 4 призовых места', 'Reach Diamond or 4 podiums');
      case 5:
        return s.t('Призёр Алмаза или 5 подиумов', 'Diamond podium or 5 podiums');
      default:
        return localizedSubtitle(s);
    }
  }
}

/// Каталог из 7 многоуровневых линеек достижений по 5 уровней каждая.
const List<AchievementTrack> defaultAchievementTracks = [
  AchievementTrack(
    id: AchievementTrackIds.streak,
    svgIconAsset: 'assets/icons/flame.svg',
    thresholds: [3, 7, 14, 30, 60],
    titleRu: 'Мастер серии',
    titleEn: 'Streak Master',
    subtitleRu: 'Удерживай непрерывный стрик',
    subtitleEn: 'Keep an unbroken streak',
    accentColorValue: 0xFFFF5A36,
  ),
  AchievementTrack(
    id: AchievementTrackIds.totalXp,
    svgIconAsset: 'assets/icons/bolt.svg',
    thresholds: [500, 2000, 5000, 15000, 30000],
    titleRu: 'Коллекционер XP',
    titleEn: 'XP Collector',
    subtitleRu: 'Набирай суммарный опыт',
    subtitleEn: 'Accumulate total XP',
    accentColorValue: 0xFFF59E0B,
  ),
  AchievementTrack(
    id: AchievementTrackIds.workouts,
    svgIconAsset: 'assets/icons/dumbbell.svg',
    thresholds: [1, 10, 25, 50, 100],
    titleRu: 'Железный атлет',
    titleEn: 'Iron Athlete',
    subtitleRu: 'Завершай тренировки регулярно',
    subtitleEn: 'Complete workouts consistently',
    accentColorValue: 0xFF10B981,
  ),
  AchievementTrack(
    id: AchievementTrackIds.quests,
    svgIconAsset: 'assets/icons/check_circle.svg',
    thresholds: [3, 15, 35, 75, 150],
    titleRu: 'Охотник за квестами',
    titleEn: 'Quest Hunter',
    subtitleRu: 'Закрывай дневные задания',
    subtitleEn: 'Finish daily quests',
    accentColorValue: 0xFF38BDF8,
  ),
  AchievementTrack(
    id: AchievementTrackIds.league,
    svgIconAsset: 'assets/icons/trophy.svg',
    thresholds: [1, 2, 3, 4, 5],
    titleRu: 'Покоритель лиг',
    titleEn: 'League Conqueror',
    subtitleRu: 'Повышай дивизион и бери призы',
    subtitleEn: 'Climb divisions & win podiums',
    accentColorValue: 0xFFA78BFA,
  ),
  AchievementTrack(
    id: AchievementTrackIds.timeOfDay,
    svgIconAsset: 'assets/icons/clock.svg',
    thresholds: [3, 10, 25, 50, 100],
    titleRu: 'Ритм утра и вечера',
    titleEn: 'Dawn & Dusk Rhythm',
    subtitleRu: 'Тренируйся в 06:00–12:00 или 18:00–24:00',
    subtitleEn: 'Train in 06:00–12:00 or 18:00–24:00',
    accentColorValue: 0xFFF97316,
  ),
  AchievementTrack(
    id: AchievementTrackIds.lessons,
    svgIconAsset: 'assets/icons/flag.svg',
    thresholds: [1, 5, 15, 30, 60],
    titleRu: 'Выпускник курсов',
    titleEn: 'Course Scholar',
    subtitleRu: 'Проходи уроки на карте пути',
    subtitleEn: 'Complete lessons on the path',
    accentColorValue: 0xFF06B6D4,
  ),
];

AchievementTrack? achievementTrackById(String id) {
  for (final t in defaultAchievementTracks) {
    if (t.id == id) return t;
  }
  return null;
}

/// Снимок прогресса пользователя по конкретной линейке [track].
class AchievementTierProgress {
  final AchievementTrack track;
  final int currentValue;
  final int reachedTier;
  final int claimedTier;

  const AchievementTierProgress({
    required this.track,
    required this.currentValue,
    required this.reachedTier,
    required this.claimedTier,
  });

  int get totalTiers => track.thresholds.length;

  /// Следующий неполученный достигнутый уровень (1..5), либо `null`.
  int? get nextClaimTier {
    if (claimedTier >= reachedTier || claimedTier >= totalTiers) return null;
    return claimedTier + 1;
  }

  bool get canClaim => nextClaimTier != null;

  int get nextClaimReward {
    final tier = nextClaimTier;
    if (tier == null) return 0;
    return achievementTierRewards[tier - 1];
  }

  int get totalClaimableCrystals {
    if (!canClaim) return 0;
    var sum = 0;
    for (var t = claimedTier + 1; t <= reachedTier && t <= totalTiers; t++) {
      sum += achievementTierRewards[t - 1];
    }
    return sum;
  }

  bool get isMaxed => reachedTier >= totalTiers && claimedTier >= totalTiers;

  /// Целевой порог для отображения прогресс-бара (следующий недостигнутый уровень или последний).
  int get displayTarget {
    if (reachedTier >= totalTiers) return track.thresholds.last;
    return track.thresholds[reachedTier];
  }

  /// Доля заполнения прогресс-бара к следующему уровню (0.0..1.0).
  double get progressRatio {
    if (reachedTier >= totalTiers) return 1.0;
    final target = displayTarget;
    if (target <= 0) return 1.0;
    return (currentValue / target).clamp(0.0, 1.0);
  }
}
