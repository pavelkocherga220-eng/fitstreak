import 'dart:math';

import '../models/achievement_tier.dart';
import '../models/league_division.dart';
import '../models/streak_state.dart';

/// Проверяет, относится ли время тренировки к утреннему (06:00–11:59)
/// или вечернему (18:00–23:59) окну.
bool isMorningOrEveningWorkout(DateTime dt) {
  final h = dt.hour;
  return (h >= 6 && h < 12) || (h >= 18 && h <= 23);
}

int _legacyStreakFloor(StreakState state) {
  if (state.regularUnlocked.contains('month')) return 30;
  if (state.regularUnlocked.contains('two_weeks')) return 14;
  if (state.regularUnlocked.contains('week')) return 7;
  return 0;
}

int _effectiveHighestDivision(StreakState state) {
  var best = state.highestLeagueDivision.clamp(0, 4);
  best = max(best, LeagueDivision.fromId(state.leagueDivision).index);
  final summary = state.lastLeagueSummary;
  if (summary != null) {
    best = max(best, LeagueDivision.fromId(summary.previousDivision).index);
    best = max(best, LeagueDivision.fromId(summary.newDivision).index);
  }
  return best;
}

int _effectiveLeaguePodiums(StreakState state) {
  final summary = state.lastLeagueSummary;
  final summaryHasPodium =
      (summary != null && summary.rewardCrystals > 0) ? 1 : 0;
  return max(state.leaguePodiums, summaryHasPodium);
}

/// Вычисляет текущую метрику для заданного [trackId] с учётом исторических данных и старых ID.
int computeTrackMetricValue(StreakState state, String trackId) {
  switch (trackId) {
    case AchievementTrackIds.streak:
      return max(
        max(state.maxStreak, state.streakCount),
        _legacyStreakFloor(state),
      );
    case AchievementTrackIds.totalXp:
      return state.xp;
    case AchievementTrackIds.workouts:
      final legacyFloor = state.regularUnlocked.contains('first') ? 1 : 0;
      return max(
        max(state.totalWorkoutsCompleted, state.sessions.length),
        legacyFloor,
      );
    case AchievementTrackIds.quests:
      final todayCompleted =
          state.dailyQuests.where((q) => q.isCompleted).length;
      return max(state.totalQuestsCompleted, todayCompleted);
    case AchievementTrackIds.league:
      final div = _effectiveHighestDivision(state);
      final podiums = _effectiveLeaguePodiums(state);
      final divWithDiamondPodium =
          div + (div >= 4 && podiums >= 1 ? 1 : 0);
      return max(divWithDiamondPodium, podiums).clamp(0, 5);
    case AchievementTrackIds.timeOfDay:
      final fromSessions =
          state.sessions.where((s) => isMorningOrEveningWorkout(s.date)).length;
      return max(state.morningEveningWorkoutsCount, fromSessions);
    case AchievementTrackIds.lessons:
      return state.completedLessonIds.length;
    default:
      return 0;
  }
}

/// Вычисляет прогресс по одной линейке [track].
AchievementTierProgress computeTrackProgress(
  StreakState state,
  AchievementTrack track,
) {
  final value = computeTrackMetricValue(state, track.id);
  var reached = 0;
  for (final threshold in track.thresholds) {
    if (value >= threshold) {
      reached++;
    } else {
      break;
    }
  }
  final claimed =
      (state.claimedAchievementTiers[track.id] ?? 0).clamp(0, track.thresholds.length);
  return AchievementTierProgress(
    track: track,
    currentValue: value,
    reachedTier: reached,
    claimedTier: claimed,
  );
}

/// Вычисляет прогресс по всем 7 многоуровневым линейкам достижений.
List<AchievementTierProgress> computeAllTrackProgress(StreakState state) {
  return [
    for (final track in defaultAchievementTracks)
      computeTrackProgress(state, track),
  ];
}

/// Возвращает количество готовых к получению наград (линеек с `canClaim == true`).
int countClaimableAchievementTracks(StreakState state) {
  var count = 0;
  for (final p in computeAllTrackProgress(state)) {
    if (p.canClaim) count++;
  }
  return count;
}

/// Идемпотентная миграция состояния достижений при загрузке/синхронизации:
/// - сохраняет все ранее разблокированные старые и секретные достижения;
/// - автозачитывает накопленную историю (квесты, утренние/вечерние сессии, лиги);
/// - не трогает уже забранные уровни [StreakState.claimedAchievementTiers] и не начисляет повторно кристаллы.
StreakState migrateAchievementState(StreakState state) {
  final nextQuests = computeTrackMetricValue(state, AchievementTrackIds.quests);
  final nextMorningEvening =
      computeTrackMetricValue(state, AchievementTrackIds.timeOfDay);
  final nextHighestDiv = _effectiveHighestDivision(state);
  final nextPodiums = _effectiveLeaguePodiums(state);

  final effectiveStreak =
      computeTrackMetricValue(state, AchievementTrackIds.streak);
  final effectiveWorkouts =
      computeTrackMetricValue(state, AchievementTrackIds.workouts);

  final nextRegular = Set<String>.from(state.regularUnlocked);
  if (effectiveWorkouts >= 1) nextRegular.add('first');
  if (effectiveStreak >= 7) nextRegular.add('week');
  if (effectiveStreak >= 14) nextRegular.add('two_weeks');
  if (effectiveStreak >= 30) nextRegular.add('month');

  // Санитизируем claimedAchievementTiers только в рамках известных треков 0..5.
  final sanitizedClaimed = <String, int>{};
  for (final entry in state.claimedAchievementTiers.entries) {
    final track = achievementTrackById(entry.key);
    if (track == null) continue;
    final clamped = entry.value.clamp(0, track.thresholds.length);
    if (clamped > 0) {
      sanitizedClaimed[entry.key] = clamped;
    }
  }

  return state.copyWith(
    totalQuestsCompleted: nextQuests,
    morningEveningWorkoutsCount: nextMorningEvening,
    highestLeagueDivision: nextHighestDiv,
    leaguePodiums: nextPodiums,
    regularUnlocked: nextRegular,
    claimedAchievementTiers: sanitizedClaimed,
  );
}

bool hasSameAchievementMigrationState(StreakState a, StreakState b) {
  if (a.totalQuestsCompleted != b.totalQuestsCompleted ||
      a.morningEveningWorkoutsCount != b.morningEveningWorkoutsCount ||
      a.highestLeagueDivision != b.highestLeagueDivision ||
      a.leaguePodiums != b.leaguePodiums) {
    return false;
  }
  if (a.regularUnlocked.length != b.regularUnlocked.length ||
      !a.regularUnlocked.containsAll(b.regularUnlocked)) {
    return false;
  }
  if (a.claimedAchievementTiers.length != b.claimedAchievementTiers.length) {
    return false;
  }
  for (final entry in a.claimedAchievementTiers.entries) {
    if (b.claimedAchievementTiers[entry.key] != entry.value) return false;
  }
  return true;
}

/// Разовая выдача награды за следующий достигнутый и ещё не забранный уровень [trackId].
/// Возвращает `crystals = 0, claimedTier = 0`, если награда недоступна или уже забрана.
({StreakState state, int crystals, int claimedTier}) claimAchievementTier({
  required StreakState state,
  required String trackId,
}) {
  final track = achievementTrackById(trackId);
  if (track == null) {
    return (state: state, crystals: 0, claimedTier: 0);
  }
  final progress = computeTrackProgress(state, track);
  final nextTier = progress.nextClaimTier;
  if (nextTier == null) {
    return (state: state, crystals: 0, claimedTier: 0);
  }
  final reward = achievementTierRewards[nextTier - 1];
  final nextClaimed = Map<String, int>.from(state.claimedAchievementTiers);
  nextClaimed[trackId] = nextTier;
  final nextState = state.copyWith(
    crystals: (state.crystals + reward).clamp(0, 1000000),
    claimedAchievementTiers: nextClaimed,
  );
  return (state: nextState, crystals: reward, claimedTier: nextTier);
}
