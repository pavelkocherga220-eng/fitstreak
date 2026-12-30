import '../models/goal_config.dart';
import '../models/streak_state.dart';
import 'goal_logic.dart' as goal_logic;
import 'streak_logic.dart' as streak_logic;

/// Порог активации Клуба стрика в дневном режиме (ADR 0013).
const int kStreakSocietyDailyThreshold = 30;

/// Порог активации Клуба стрика в понедельном режиме (ADR 0013).
const int kStreakSocietyWeeklyThreshold = 4;

/// Постоянная наградная рамка Клуба стрика (не продаётся за кристаллы).
const String kStreakSocietyFrameId = 'frame_streak_society';

/// Нативный идентификатор скина иконки Клуба стрика.
const String kStreakSocietyIconSkinId = 'streak_society';

/// Косметический идентификатор скина иконки Клуба стрика в Гардеробе.
const String kStreakSocietyCosmeticIconId = 'skin_streak_society';

/// Возвращает порог Клуба стрика для текущего режима (`30` дней / `4` недели).
int streakSocietyThresholdFor(StreakState state) => state.isWeeklyStreak
    ? kStreakSocietyWeeklyThreshold
    : kStreakSocietyDailyThreshold;

/// Активен ли почётный статус Клуба стрика (золотое пламя в шапке) в момент [now].
///
/// Возвращает `true`, только если текущий стрик `>= 30` дней (`daily`) или
/// `>= 4` недель (`weekly`) и серия не потеряна / не истекла на момент [now].
bool isStreakSocietyActive(StreakState state, {DateTime? now}) {
  final threshold = streakSocietyThresholdFor(state);
  if (state.streakCount < threshold) return false;

  final lastCompletion = state.lastCompletionDate;
  if (lastCompletion != null && now != null) {
    final gap = state.goalConfig.streakMode == StreakMode.weekly
        ? goal_logic.processWeeklyStreakGap(
            sessions: state.sessions,
            lastCompletion: lastCompletion,
            lastGapProcessed: state.lastGapProcessedDate,
            now: now,
            streak: state.streakCount,
            freezes: state.streakFreezes,
            weeklyWorkoutsTarget: state.goalConfig.weeklyWorkoutsTarget,
          )
        : streak_logic.processGap(
            lastCompletion: lastCompletion,
            lastGapProcessed: state.lastGapProcessedDate,
            now: now,
            streak: state.streakCount,
            freezes: state.streakFreezes,
          );
    if (gap.streakLost || gap.streak < threshold) {
      return false;
    }
  }

  return true;
}

/// Идемпотентно синхронизирует вечную разблокировку наград Клуба стрика
/// (`frame_streak_society` и `skin_streak_society` / `streak_society`).
///
/// При потере серии флаг `streakSocietyUnlocked` и выданные предметы
/// НИКОГДА не отзываются и остаются в Гардеробе навсегда.
StreakState syncStreakSocietyRewards(StreakState state, {DateTime? now}) {
  final shouldBeUnlocked =
      state.streakSocietyUnlocked || isStreakSocietyActive(state, now: now);
  if (!shouldBeUnlocked) return state;

  final hasFrame = state.ownedCosmetics.contains(kStreakSocietyFrameId);
  final hasIconCosmetic =
      state.ownedCosmetics.contains(kStreakSocietyCosmeticIconId);
  final hasIconSkin =
      state.ownedIconSkinIds.contains(kStreakSocietyIconSkinId);

  if (state.streakSocietyUnlocked &&
      hasFrame &&
      hasIconCosmetic &&
      hasIconSkin) {
    return state;
  }

  final nextOwnedCosmetics = <String>[
    ...state.ownedCosmetics,
    if (!hasFrame) kStreakSocietyFrameId,
    if (!hasIconCosmetic) kStreakSocietyCosmeticIconId,
  ];
  final nextOwnedIconSkins = <String>[
    ...state.ownedIconSkinIds,
    if (!hasIconSkin) kStreakSocietyIconSkinId,
  ];

  return state.copyWith(
    streakSocietyUnlocked: true,
    ownedCosmetics: nextOwnedCosmetics,
    ownedIconSkinIds: nextOwnedIconSkins,
  );
}
