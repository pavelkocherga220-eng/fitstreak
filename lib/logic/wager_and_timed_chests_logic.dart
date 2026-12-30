import '../models/goal_config.dart';
import '../models/streak_state.dart';
import '../models/streak_wager.dart';
import 'goal_logic.dart' as goal_logic;

/// Стоимость старта **Пари на стрик** в Кристаллах.
const int wagerCostCrystals = 100;

/// Награда за успешное завершение **Пари на стрик** в Кристаллах.
const int wagerRewardCrystals = 200;

/// Цель **Пари на стрик** в ежедневном режиме (календарных дней подряд).
const int wagerDailyTargetDays = 7;

/// Цель **Пари на стрик** в понедельном режиме (закрытых недель подряд).
const int wagerWeeklyTargetWeeks = 2;

/// Длительность буста 2x XP из **Сундуков утра и вечера**.
const Duration timedChestBoostDuration = Duration(minutes: 15);

/// Границы локальных окон утреннего (`06:00–12:00`) и вечернего (`18:00–23:59`) сундуков.
const int morningWindowStartHour = 6;
const int morningWindowEndHour = 12;
const int eveningWindowStartHour = 18;
const int eveningWindowEndHour = 24;

/// Календарный ключ `YYYY-MM-DD` по локальным компонентам даты.
String utcDayKey(DateTime dt) {
  final mm = dt.month.toString().padLeft(2, '0');
  final dd = dt.day.toString().padLeft(2, '0');
  return '${dt.year}-$mm-$dd';
}

/// Разбирает `YYYY-MM-DD` в полуночную дату UTC (DST-безопасно).
DateTime? parseDayKeyUtc(String key) {
  final parts = key.split('-');
  if (parts.length != 3) return null;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null || m == null || d == null) return null;
  return DateTime.utc(y, m, d);
}

/// Разница в календарных днях (`toKey - fromKey`), устойчивая к переходу летнего времени.
int calendarDayDiffKeys(String fromKey, String toKey) {
  final from = parseDayKeyUtc(fromKey);
  final to = parseDayKeyUtc(toKey);
  if (from == null || to == null) return 0;
  return to.difference(from).inDays;
}

/// Разница в календарных неделях (`toWeekKey - fromWeekKey`) по ключам понедельников.
int calendarWeekDiffKeys(String fromWeekKey, String toWeekKey) {
  final from = parseDayKeyUtc(fromWeekKey);
  final to = parseDayKeyUtc(toWeekKey);
  if (from == null || to == null) return 0;
  return to.difference(from).inDays ~/ 7;
}

/// Можно ли сейчас запустить новое **Пари на стрик**.
/// Запрещено, если уже есть активное или ещё не забранное выполненное пари, либо не хватает Кристаллов.
bool canStartWager(StreakState state) {
  final current = state.activeWager;
  if (current != null && !current.isFailed) return false;
  return state.crystals >= wagerCostCrystals;
}

/// Запускает новое **Пари на стрик** за 100 Кристаллов в текущем режиме цели.
({StreakState state, bool started}) startStreakWager(
  StreakState state,
  DateTime now,
) {
  if (!canStartWager(state)) {
    return (state: state, started: false);
  }

  final mode = state.goalConfig.streakMode;
  final int targetCount;
  final String startPeriodKey;
  final String? lastProgressKey;

  if (mode == StreakMode.weekly) {
    targetCount = wagerWeeklyTargetWeeks;
    final currentWeek = goal_logic.weekKey(now);
    startPeriodKey = currentWeek;
    final weekAlreadyDone = goal_logic
        .computeWeeklyProgress(state.sessions, state.goalConfig, now)
        .isCompleted;
    lastProgressKey = weekAlreadyDone ? currentWeek : null;
  } else {
    targetCount = wagerDailyTargetDays;
    final todayKey = utcDayKey(now);
    startPeriodKey = todayKey;
    final workedOutToday =
        state.lastCompletionDate != null &&
        utcDayKey(state.lastCompletionDate!) == todayKey;
    lastProgressKey = workedOutToday ? todayKey : null;
  }

  final wager = StreakWager(
    stakeCrystals: wagerCostCrystals,
    rewardCrystals: wagerRewardCrystals,
    mode: mode,
    targetCount: targetCount,
    progressCount: 0,
    status: WagerStatus.active,
    startedAt: now,
    startPeriodKey: startPeriodKey,
    lastProgressKey: lastProgressKey,
  );

  return (
    state: state.copyWith(
      crystals: state.crystals - wagerCostCrystals,
      activeWager: wager,
    ),
    started: true,
  );
}

/// Проверяет, не сгорело ли активное **Пари на стрик** из-за пропуска или срабатывания **Заморозки стрика**.
StreakWager evaluateWagerOnGapOrFreeze({
  required StreakWager wager,
  required DateTime now,
  required int gapMissed,
  required int freezesBefore,
  required int freezesAfter,
  required bool streakLost,
}) {
  if (!wager.isActive) return wager;

  if (gapMissed > 0) {
    if (freezesAfter < freezesBefore) {
      return wager.copyWith(
        status: WagerStatus.failed,
        failureReason: WagerFailureReason.freezeTriggered,
      );
    }
    if (streakLost) {
      return wager.copyWith(
        status: WagerStatus.failed,
        failureReason: WagerFailureReason.streakBroken,
      );
    }
  }

  if (wager.mode == StreakMode.weekly) {
    final curWeek = goal_logic.weekKey(now);
    if (wager.lastProgressKey == null) {
      if (calendarWeekDiffKeys(wager.startPeriodKey, curWeek) >= 1) {
        return wager.copyWith(
          status: WagerStatus.failed,
          failureReason: WagerFailureReason.streakBroken,
        );
      }
    } else if (calendarWeekDiffKeys(wager.lastProgressKey!, curWeek) >= 2) {
      return wager.copyWith(
        status: WagerStatus.failed,
        failureReason: WagerFailureReason.streakBroken,
      );
    }
    return wager;
  }

  final todayKey = utcDayKey(now);
  final anchorKey = wager.lastProgressKey ?? wager.startPeriodKey;
  if (calendarDayDiffKeys(anchorKey, todayKey) >= 2) {
    return wager.copyWith(
      status: WagerStatus.failed,
      failureReason: WagerFailureReason.streakBroken,
    );
  }
  return wager;
}

/// Обновляет прогресс активного **Пари на стрик** после завершённой тренировки.
StreakWager advanceWagerAfterWorkout({
  required StreakWager wager,
  required StreakState updatedState,
  required DateTime now,
}) {
  if (!wager.isActive) return wager;

  if (wager.mode == StreakMode.weekly) {
    final curWeek = goal_logic.weekKey(now);
    final weeklyDone = goal_logic
        .computeWeeklyProgress(updatedState.sessions, updatedState.goalConfig, now)
        .isCompleted;

    if (!weeklyDone) {
      final expired = wager.lastProgressKey == null
          ? calendarWeekDiffKeys(wager.startPeriodKey, curWeek) >= 1
          : calendarWeekDiffKeys(wager.lastProgressKey!, curWeek) >= 2;
      if (expired) {
        return wager.copyWith(
          status: WagerStatus.failed,
          failureReason: WagerFailureReason.streakBroken,
        );
      }
      return wager;
    }

    if (wager.lastProgressKey == curWeek) {
      return wager;
    }

    final int nextProgress;
    if (wager.lastProgressKey == null) {
      final wDiff = calendarWeekDiffKeys(wager.startPeriodKey, curWeek);
      if (wDiff != 0) {
        return wager.copyWith(
          status: WagerStatus.failed,
          failureReason: WagerFailureReason.streakBroken,
        );
      }
      nextProgress = 1;
    } else {
      final wDiff = calendarWeekDiffKeys(wager.lastProgressKey!, curWeek);
      if (wDiff <= 0) return wager;
      if (wDiff > 1) {
        return wager.copyWith(
          status: WagerStatus.failed,
          failureReason: WagerFailureReason.streakBroken,
        );
      }
      nextProgress = (wager.progressCount + 1).clamp(0, wager.targetCount);
    }

    return wager.copyWith(
      progressCount: nextProgress,
      lastProgressKey: curWeek,
      status: nextProgress >= wager.targetCount
          ? WagerStatus.completed
          : WagerStatus.active,
    );
  }

  // Ежедневный режим
  final todayKey = utcDayKey(now);
  if (wager.lastProgressKey == todayKey) {
    return wager;
  }

  final int nextProgress;
  if (wager.lastProgressKey == null) {
    final diff = calendarDayDiffKeys(wager.startPeriodKey, todayKey);
    if (diff < 0 || diff > 1) {
      return wager.copyWith(
        status: WagerStatus.failed,
        failureReason: WagerFailureReason.streakBroken,
      );
    }
    nextProgress = 1;
  } else {
    final diff = calendarDayDiffKeys(wager.lastProgressKey!, todayKey);
    if (diff <= 0) return wager;
    if (diff > 1) {
      return wager.copyWith(
        status: WagerStatus.failed,
        failureReason: WagerFailureReason.streakBroken,
      );
    }
    nextProgress = (wager.progressCount + 1).clamp(0, wager.targetCount);
  }

  return wager.copyWith(
    progressCount: nextProgress,
    lastProgressKey: todayKey,
    status: nextProgress >= wager.targetCount
        ? WagerStatus.completed
        : WagerStatus.active,
  );
}

/// Выдаёт 200 Кристаллов за выполненное **Пари на стрик** и очищает слот.
({StreakState state, int crystalsEarned}) claimStreakWagerReward(
  StreakState state,
) {
  final wager = state.activeWager;
  if (wager == null || !wager.canClaim) {
    return (state: state, crystalsEarned: 0);
  }
  final reward = wager.rewardCrystals;
  return (
    state: state.copyWith(
      crystals: state.crystals + reward,
      clearActiveWager: true,
    ),
    crystalsEarned: reward,
  );
}

/// Попадает ли локальное время в утреннее окно `06:00–12:00`.
bool isInMorningWindow(DateTime now) =>
    now.hour >= morningWindowStartHour && now.hour < morningWindowEndHour;

/// Попадает ли локальное время в вечернее окно `18:00–23:59`.
bool isInEveningWindow(DateTime now) =>
    now.hour >= eveningWindowStartHour && now.hour < eveningWindowEndHour;

/// Разблокирует противоположный сундук при завершении тренировки в окнах утра или вечера.
({TimedChest? earlyBirdChest, TimedChest? nightOwlChest})
    unlockTimedChestForWorkout({
  required DateTime now,
  TimedChest? currentEarlyBird,
  TimedChest? currentNightOwl,
}) {
  var nextEarlyBird = currentEarlyBird;
  var nextNightOwl = currentNightOwl;

  if (isInMorningWindow(now)) {
    final from = DateTime(now.year, now.month, now.day, eveningWindowStartHour);
    final until = DateTime(now.year, now.month, now.day + 1);
    if (nextNightOwl == null || nextNightOwl.availableFrom != from) {
      nextNightOwl = TimedChest(
        kind: TimedChestKind.nightOwl,
        unlockedAt: now,
        availableFrom: from,
        availableUntil: until,
      );
    }
  } else if (isInEveningWindow(now)) {
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final from = DateTime(
      tomorrow.year,
      tomorrow.month,
      tomorrow.day,
      morningWindowStartHour,
    );
    final until = DateTime(
      tomorrow.year,
      tomorrow.month,
      tomorrow.day,
      morningWindowEndHour,
    );
    if (nextEarlyBird == null || nextEarlyBird.availableFrom != from) {
      nextEarlyBird = TimedChest(
        kind: TimedChestKind.earlyBird,
        unlockedAt: now,
        availableFrom: from,
        availableUntil: until,
      );
    }
  }

  return (earlyBirdChest: nextEarlyBird, nightOwlChest: nextNightOwl);
}

/// Открывает доступный сундук утра/вечера и активирует/продлевает буст `2x XP` ровно на 15 минут.
({StreakState state, bool claimed, DateTime? boostExpiresAt}) claimTimedChest({
  required StreakState state,
  required TimedChestKind kind,
  required DateTime now,
}) {
  final chest = kind == TimedChestKind.earlyBird
      ? state.earlyBirdChest
      : state.nightOwlChest;
  if (chest == null || !chest.isOpenAt(now)) {
    return (state: state, claimed: false, boostExpiresAt: null);
  }

  final currentExpiry = state.xpBoostExpiresAt;
  final base = (currentExpiry != null && now.isBefore(currentExpiry))
      ? currentExpiry
      : now;
  final nextExpiry = base.add(timedChestBoostDuration);
  final claimedChest = chest.copyWith(isClaimed: true);

  return (
    state: state.copyWith(
      hasXpBoost: true,
      xpBoostExpiresAt: nextExpiry,
      earlyBirdChest:
          kind == TimedChestKind.earlyBird ? claimedChest : state.earlyBirdChest,
      nightOwlChest:
          kind == TimedChestKind.nightOwl ? claimedChest : state.nightOwlChest,
    ),
    claimed: true,
    boostExpiresAt: nextExpiry,
  );
}

/// Есть ли хотя бы один открытый прямо сейчас (непросроченный и неполученный) сундук утра/вечера.
bool hasOpenTimedChest(StreakState state, DateTime now) {
  final earlyOpen = state.earlyBirdChest?.isOpenAt(now) ?? false;
  final nightOpen = state.nightOwlChest?.isOpenAt(now) ?? false;
  return earlyOpen || nightOpen;
}
