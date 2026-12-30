import '../models/monthly_challenge.dart';
import '../models/streak_state.dart';
import 'goal_logic.dart' as goal_logic;

/// Ключ текущего календарного месяца (`YYYY-MM`).
String monthlyChallengeKeyFor(DateTime now) => goal_logic.monthKey(now);

/// Возвращает актуальный прогресс Месячного вызова для календарного месяца [now].
/// При смене календарного месяца счётчик автоматически сбрасывается в `0`.
MonthlyChallengeProgress resolveMonthlyChallenge(
  MonthlyChallengeProgress? current,
  DateTime now, {
  Iterable<String> unlockedMonthlyBadges = const [],
}) {
  final key = monthlyChallengeKeyFor(now);
  final alreadyHasBadge = unlockedMonthlyBadges.contains(key);
  if (current == null || current.monthKey != key) {
    return MonthlyChallengeProgress(
      monthKey: key,
      completedQuests: alreadyHasBadge ? kMonthlyChallengeTargetQuests : 0,
      isClaimed: alreadyHasBadge,
    );
  }
  if (alreadyHasBadge && !current.isClaimed) {
    return current.copyWith(isClaimed: true);
  }
  return current;
}

/// Увеличивает счётчик выполненных дневных квестов в текущем календарном месяце.
/// Если наступил новый месяц, начинает отсчёт с нуля и прибавляет [delta].
MonthlyChallengeProgress recordCompletedDailyQuests(
  MonthlyChallengeProgress? current,
  int delta,
  DateTime now, {
  Iterable<String> unlockedMonthlyBadges = const [],
}) {
  final resolved = resolveMonthlyChallenge(
    current,
    now,
    unlockedMonthlyBadges: unlockedMonthlyBadges,
  );
  if (delta <= 0) return resolved;
  return resolved.copyWith(
    completedQuests: (resolved.completedQuests + delta).clamp(0, 1000),
  );
}

/// Готова ли награда Месячного вызова к получению в текущем календарном месяце.
bool hasClaimableMonthlyChallenge(StreakState state, DateTime now) {
  final progress = resolveMonthlyChallenge(
    state.monthlyQuestProgress,
    now,
    unlockedMonthlyBadges: state.unlockedMonthlyBadges,
  );
  return progress.canClaim &&
      !state.unlockedMonthlyBadges.contains(progress.monthKey);
}

/// Единоразово выдаёт награду Месячного вызова (`+100` кристаллов и постоянный
/// коллекционный SVG-бейдж `YYYY-MM`) за текущий календарный месяц.
({
  StreakState state,
  int crystalsEarned,
  String? unlockedBadgeMonthKey,
}) claimMonthlyChallenge(StreakState state, DateTime now) {
  final progress = resolveMonthlyChallenge(
    state.monthlyQuestProgress,
    now,
    unlockedMonthlyBadges: state.unlockedMonthlyBadges,
  );
  if (!progress.canClaim ||
      state.unlockedMonthlyBadges.contains(progress.monthKey)) {
    return (state: state, crystalsEarned: 0, unlockedBadgeMonthKey: null);
  }

  final nextBadges = <String>{
    ...state.unlockedMonthlyBadges,
    progress.monthKey,
  }.toList()
    ..sort();

  final nextState = state.copyWith(
    crystals: state.crystals + kMonthlyChallengeRewardCrystals,
    monthlyQuestProgress: progress.copyWith(isClaimed: true),
    unlockedMonthlyBadges: nextBadges,
  );

  return (
    state: nextState,
    crystalsEarned: kMonthlyChallengeRewardCrystals,
    unlockedBadgeMonthKey: progress.monthKey,
  );
}
