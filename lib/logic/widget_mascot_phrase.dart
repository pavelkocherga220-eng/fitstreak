import '../models/goal_config.dart';
import '../models/streak_state.dart';
import 'goal_logic.dart' as goal_logic;
import 'streak_logic.dart' as streak_logic;

/// Эмоциональное состояние маскота в нативном Живом виджете (зеркало Kotlin `WidgetMascotPose`).
enum WidgetMascotStatePose {
  welcome,
  ready,
  victory,
  urgent,
  freeze,
  sad,
}

/// Детерминированный выбор короткой реплики маскота для Живого виджета (без системных эмодзи).
class WidgetMascotPhraseSelection {
  final String key;
  final String text;

  const WidgetMascotPhraseSelection({
    required this.key,
    required this.text,
  });
}

const Map<WidgetMascotStatePose, List<String>> _ruPhrases = {
  WidgetMascotStatePose.welcome: [
    'Начнём серию сегодня!',
    'Две минуты — и ты в деле',
    'Первый шаг к привычке',
    'Готов к первому старту?',
  ],
  WidgetMascotStatePose.ready: [
    'Пора размяться!',
    'Огонёк ждёт твой старт',
    'Держим ритм сегодня',
    'Короткий рывок — и готово',
  ],
  WidgetMascotStatePose.victory: [
    'Стрик горит ярко!',
    'Отличная работа сегодня',
    'Так держат чемпионы!',
    'Цель закрыта, круто!',
  ],
  WidgetMascotStatePose.urgent: [
    'Успей спасти стрик!',
    '2 минуты спасут серию',
    'Не дай огню погаснуть',
    'Вечерний рывок — пора!',
  ],
  WidgetMascotStatePose.freeze: [
    'Стрик под защитой льда',
    'Заморозка спасла серию',
    'Передышка — и снова в бой',
    'Лёд держит твой стрик',
  ],
  WidgetMascotStatePose.sad: [
    'Вернёмся в ритм мягко',
    'Камбэк с одного шага',
    'Я рядом — начнём снова',
    'Новый старт уже ждёт',
  ],
};

const Map<WidgetMascotStatePose, List<String>> _enPhrases = {
  WidgetMascotStatePose.welcome: [
    'Start your streak today!',
    'Two minutes sparks the habit',
    'First step builds momentum',
    'Ready for day one?',
  ],
  WidgetMascotStatePose.ready: [
    'Time to move!',
    'Your flame is ready',
    'Keep your rhythm alive',
    'Quick session, big win',
  ],
  WidgetMascotStatePose.victory: [
    'Streak is burning bright!',
    'Awesome work today',
    'That is how champs train!',
    'Goal crushed for today!',
  ],
  WidgetMascotStatePose.urgent: [
    'Save your streak tonight!',
    '2 minutes keeps it alive',
    'Do not let the flame fade',
    'Evening boost — go now!',
  ],
  WidgetMascotStatePose.freeze: [
    'Streak safe under ice',
    'Freeze saved your streak',
    'Rest up, come back strong',
    'Ice shield held the line',
  ],
  WidgetMascotStatePose.sad: [
    'Let us bounce back gently',
    'Every comeback starts small',
    'Still cheering for you',
    'Fresh streak starts now',
  ],
};

int _utcEpochDay(DateTime d) {
  final utcDay = DateTime.utc(d.year, d.month, d.day);
  return utcDay.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
}

/// Read-only проекция позы маскота в Живом виджете, совпадающая с `WidgetStateProjection.project`.
WidgetMascotStatePose resolveWidgetMascotPose(
  StreakState state, {
  required DateTime now,
  int eveningHour = 19,
}) {
  final todayEpoch = _utcEpochDay(now);
  final lastComp = state.lastCompletionDate;
  final lastGap = state.lastGapProcessedDate;
  final lastCompEpoch = lastComp == null ? null : _utcEpochDay(lastComp);
  final lastGapEpoch = lastGap == null ? null : _utcEpochDay(lastGap);

  final doneToday = lastCompEpoch != null && lastCompEpoch == todayEpoch;
  final isWeeklyMode = state.goalConfig.streakMode == StreakMode.weekly;
  final weekly = goal_logic.computeWeeklyProgress(
    state.sessions,
    state.goalConfig,
    now,
  );
  final isWeeklyGoalDone =
      isWeeklyMode && weekly.workoutsDone >= state.goalConfig.weeklyWorkoutsTarget;

  var projectedStreak = state.streakCount;
  var projectedLostStreak = state.lostStreakCount;
  var usedFreeze = false;
  var streakLostInProjection = false;

  if (state.streakCount > 0 && lastComp != null) {
    if (isWeeklyMode) {
      final gap = goal_logic.processWeeklyStreakGap(
        sessions: state.sessions,
        lastCompletion: lastComp,
        lastGapProcessed: lastGap,
        now: now,
        streak: state.streakCount,
        freezes: state.streakFreezes,
        weeklyWorkoutsTarget: state.goalConfig.weeklyWorkoutsTarget,
      );
      if (gap.missed > 0) {
        if (gap.streakLost) {
          projectedLostStreak = state.streakCount;
          projectedStreak = 0;
          streakLostInProjection = true;
        } else {
          usedFreeze = true;
        }
      }
    } else {
      final gap = streak_logic.processGap(
        lastCompletion: lastComp,
        lastGapProcessed: lastGap,
        now: now,
        streak: state.streakCount,
        freezes: state.streakFreezes,
      );
      if (gap.missed > 0) {
        if (gap.streakLost) {
          projectedLostStreak = state.streakCount;
          projectedStreak = 0;
          streakLostInProjection = true;
        } else {
          usedFreeze = true;
        }
      }
    }
  }

  final freezeConsumedEarlierToday = !usedFreeze &&
      !doneToday &&
      projectedStreak > 0 &&
      lastCompEpoch != null &&
      lastGapEpoch != null &&
      lastGapEpoch == todayEpoch &&
      (todayEpoch - lastCompEpoch) > 1;
  if (freezeConsumedEarlierToday) {
    usedFreeze = true;
  }

  final hasLostState =
      streakLostInProjection || (projectedStreak == 0 && projectedLostStreak > 0);
  final isGoalCoveredToday =
      isWeeklyMode ? (doneToday || isWeeklyGoalDone) : doneToday;
  final isEveningUrgent = !isGoalCoveredToday &&
      !hasLostState &&
      !usedFreeze &&
      projectedStreak > 0 &&
      now.hour >= eveningHour;

  final isBrandNewUser = state.totalWorkoutsCompleted == 0 &&
      lastComp == null &&
      projectedStreak == 0 &&
      !hasLostState;

  if (isBrandNewUser) return WidgetMascotStatePose.welcome;
  if (isGoalCoveredToday) return WidgetMascotStatePose.victory;
  if (hasLostState) return WidgetMascotStatePose.sad;
  if (usedFreeze) return WidgetMascotStatePose.freeze;
  if (isEveningUrgent) return WidgetMascotStatePose.urgent;
  return WidgetMascotStatePose.ready;
}

/// Детерминированно выбирает короткую RU/EN фразу маскота для позы и календарного дня.
WidgetMascotPhraseSelection selectWidgetMascotPhrase(
  WidgetMascotStatePose pose, {
  required String localeCode,
  required DateTime now,
}) {
  final table = localeCode == 'en' ? _enPhrases : _ruPhrases;
  final pool = table[pose]!;
  final epochDay = _utcEpochDay(now);
  final idx = ((epochDay % pool.length) + pool.length) % pool.length;
  return WidgetMascotPhraseSelection(
    key: '${pose.name}_$idx',
    text: pool[idx],
  );
}
