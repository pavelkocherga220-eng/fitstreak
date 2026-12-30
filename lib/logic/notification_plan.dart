import 'package:flutter/material.dart';

import '../models/league_division.dart';
import '../models/streak_state.dart';
import '../models/streak_wager.dart';
import '../services/deep_link_service.dart';
import 'league_engine.dart' as league_engine;
import 'notification_phrases.dart';
import 'streak_logic.dart' as logic;

/// Фиксированные ID умных напоминаний (ADR 0006 + Ticket #53):
/// - 700: спасение стрика в 20:00
/// - 701: неоткрытый сундук квеста дня в 18:00
/// - 704: финальное спасение стрика в 22:00
/// - 705: финал Сезона лиги за ~4 ч до конца (вс ~19:59 UTC)
/// - 706: окно Утреннего сундука (06:00–12:00)
/// - 707: вчера сработала Заморозка стрика
/// - 708: близко к зоне повышения в Гибридной лиге
/// - 709: окно Вечернего сундука (18:00–23:59)
const int kStreakRescueNotificationId = 700;
const int kChestReminderNotificationId = 701;
const int kStreakRescueLateNotificationId = 704;
const int kLeagueFinaleNotificationId = 705;
const int kEarlyBirdChestNotificationId = 706;
const int kFreezeTriggeredNotificationId = 707;
const int kLeaguePromotionNotificationId = 708;
const int kNightOwlChestNotificationId = 709;

/// Фиксированные ID мягких Win-back уведомлений (День 3 и День 7 бездействия).
const int kWinBackDay3NotificationId = 702;
const int kWinBackDay7NotificationId = 703;

/// Фиксированный ID локального напоминания об окончании триала на День 5.
const int kTrialReminderNotificationId = 710;

/// Жёсткий суточный лимит системных уведомлений сверх пользовательского расписания.
const int kMaxSystemNotificationsPerDay = 2;

/// Порог XP до Топ-5 зоны повышения в Гибридной лиге для триггера уведомления.
const int kLeaguePromotionNearThresholdXp = 120;

/// Названия Android drawable-ресурсов Маскота-компаньона (`drawable-nodpi/bear_*.webp`).
const String kMascotDrawableReady = 'bear_ready';
const String kMascotDrawableUrgent = 'bear_urgent';
const String kMascotDrawableSad = 'bear_sad';
const String kMascotDrawableVictory = 'bear_victory';
const String kMascotDrawableFreeze = 'bear_freeze';

@immutable
class PlannedNotification {
  final int id;
  final DateTime scheduledAt;
  final String title;
  final String body;
  final String bigText;
  final bool repeatsDaily;
  final bool isRescue;
  final String payload;
  final String mascotDrawable;

  const PlannedNotification({
    required this.id,
    required this.scheduledAt,
    required this.title,
    required this.body,
    required this.bigText,
    required this.repeatsDaily,
    required this.isRescue,
    this.payload = kPayloadDailyLesson,
    this.mascotDrawable = kMascotDrawableReady,
  });
}

/// Возвращает `true`, если [lastFreezeUsedDate] соответствует вчерашнему календарному дню
/// относительно [now] (DST-safe через `DateTime.utc`).
bool wasFreezeTriggeredYesterday(
  DateTime? lastFreezeUsedDate,
  DateTime now,
) {
  if (lastFreezeUsedDate == null) return false;
  final todayUtc = DateTime.utc(now.year, now.month, now.day);
  final freezeUtc = DateTime.utc(
    lastFreezeUsedDate.year,
    lastFreezeUsedDate.month,
    lastFreezeUsedDate.day,
  );
  return todayUtc.difference(freezeUtc).inDays == 1;
}

/// Вычисляет, сколько XP не хватает пользователю до зоны повышения (Топ-5)
/// в текущем дивизионе Гибридной лиги. Возвращает `null`, если пользователь
/// ещё не набрал XP на этой неделе или уже в Алмазной лиге; `0` — если уже в Топ-5.
int? computeXpToLeaguePromotion({
  required StreakState state,
  required DateTime nowUtc,
}) {
  if (state.weeklyXp <= 0) return null;
  final division = LeagueDivision.fromId(state.leagueDivision);
  if (division.next == null) return null;

  final seasonWeek = state.seasonWeek.isNotEmpty
      ? state.seasonWeek
      : league_engine.utcSeasonWeekKey(nowUtc);
  final me = league_engine.LeagueMember(
    uid: 'local_user',
    userName: state.userName,
    weeklyXp: state.weeklyXp,
    isMe: true,
  );
  final room = league_engine.buildHybridRoom(
    division: division.id,
    seasonWeek: seasonWeek,
    realMembers: const [],
    currentUser: me,
    nowUtc: nowUtc,
  );
  final myIdx = room.indexWhere((m) => m.isMe);
  if (myIdx >= 0 && myIdx < LeagueDivision.promotionCount) {
    return 0;
  }
  if (room.length < LeagueDivision.promotionCount) return 0;
  final cutoffXp = room[LeagueDivision.promotionCount - 1].weeklyXp;
  final diff = (cutoffXp - state.weeklyXp) + 1;
  return diff > 0 ? diff : 0;
}

class _SystemCandidate {
  final int priority;
  final PlannedNotification notification;

  const _SystemCandidate({
    required this.priority,
    required this.notification,
  });
}

DateTime? _freezeReminderSlot(DateTime now) {
  final today1100 = DateTime(now.year, now.month, now.day, 11, 0);
  if (now.isBefore(today1100)) return today1100;
  final today1730 = DateTime(now.year, now.month, now.day, 17, 30);
  if (now.isBefore(today1730)) return today1730;
  final today2100 = DateTime(now.year, now.month, now.day, 21, 0);
  if (now.isBefore(today2100)) return today2100;
  return null;
}

DateTime? _leaguePromotionSlot(DateTime now) {
  final today1830 = DateTime(now.year, now.month, now.day, 18, 30);
  if (now.isBefore(today1830)) return today1830;
  final today2100 = DateTime(now.year, now.month, now.day, 21, 0);
  if (now.isBefore(today2100)) return today2100;
  return null;
}

DateTime? _timedChestSlot(TimedChest? chest, DateTime now) {
  if (chest == null || chest.isClaimed) return null;
  if (now.isBefore(chest.availableFrom)) {
    return chest.availableFrom;
  }
  if (chest.isOpenAt(now)) {
    final nudge = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
    ).add(const Duration(minutes: 15));
    if (nudge.isBefore(chest.availableUntil)) {
      return nudge;
    }
  }
  return null;
}

/// Строит детерминированный план умных уведомлений (ADR 0006 + Ticket #53):
/// - ежедневные пользовательские напоминания (id = 0..19)
/// - 18:00 напоминание о неоткрытом сундуке (id = [kChestReminderNotificationId])
/// - 20:00 / 22:00 спасение стрика (id = 700 / 704)
/// - финал Сезона лиги за ~4 ч до UTC 23:59 (id = [kLeagueFinaleNotificationId])
/// - 3 контекстных триггера:
///   - вчера сработала Заморозка стрика (id = [kFreezeTriggeredNotificationId])
///   - близко к зоне повышения в Гибридной лиге (id = [kLeaguePromotionNotificationId])
///   - открылось окно Сундуков утра/вечера (id = 706 / 709)
/// - мягкие Win-back пуши на День 3 и День 7 бездействия
///
/// Соблюдает тишину в дни отдыха (ADR 0006) и жёсткий суточный лимит
/// [kMaxSystemNotificationsPerDay] (не более 2 системных уведомлений сверх
/// пользовательского расписания в календарные сутки).
List<PlannedNotification> buildNotificationPlan({
  required DateTime now,
  required List<TimeOfDay> dailyTimes,
  required bool skipToday,
  required bool isEn,
  required int streakCount,
  required bool enableEveningRescue,
  bool enableWinBack = false,
  int streakFreezes = 0,
  bool isWeeklyStreak = false,
  Map<int, String> plannedWorkouts = const {},
  bool hasUnclaimedChest = false,
  int weeklyXp = 0,
  NotificationTone notificationTone = NotificationTone.energetic,
  bool freezeTriggeredYesterday = false,
  DateTime? lastFreezeUsedDate,
  int? xpToLeaguePromotion,
  TimedChest? earlyBirdChest,
  TimedChest? nightOwlChest,
  int? daySeed,
}) {
  final dailyPlan = <PlannedNotification>[];
  final candidates = <_SystemCandidate>[];

  final dailyStreakAtRisk =
      !isWeeklyStreak && streakCount > 0 && streakFreezes <= 0;

  bool isSuppressedRestDay(DateTime date) {
    if (plannedWorkouts.isEmpty) return false;
    final weekdayIdx = (date.weekday - 1).clamp(0, 6);
    final isRest = !plannedWorkouts.containsKey(weekdayIdx);
    return isRest && !dailyStreakAtRisk;
  }

  final suppressTodayForRestDay = isSuppressedRestDay(now);

  if (!suppressTodayForRestDay) {
    final limit = dailyTimes.length < 20 ? dailyTimes.length : 20;
    for (var i = 0; i < limit; i++) {
      final time = dailyTimes[i];
      final scheduledAt = logic.nextReminderDate(
        now,
        time.hour,
        time.minute,
        skipToday: skipToday,
      );
      final copy = pickNotificationCopy(
        scenario: NotificationScenario.dailyReminder,
        tone: notificationTone,
        isEn: isEn,
        day: scheduledAt,
        streakCount: streakCount,
        daySeed: daySeed,
      );
      dailyPlan.add(
        PlannedNotification(
          id: i,
          scheduledAt: scheduledAt,
          title: copy.title,
          body: copy.body,
          bigText: copy.bigText,
          repeatsDaily: true,
          isRescue: false,
          payload: kPayloadDailyLesson,
          mascotDrawable: kMascotDrawableReady,
        ),
      );
    }
  }

  // 18:00 — напоминание об открытии выполненного сундука квеста дня
  if (hasUnclaimedChest && !suppressTodayForRestDay) {
    final today1800 = DateTime(now.year, now.month, now.day, 18, 0);
    if (now.isBefore(today1800)) {
      final copy = pickNotificationCopy(
        scenario: NotificationScenario.chestReminder,
        tone: notificationTone,
        isEn: isEn,
        day: today1800,
        streakCount: streakCount,
        daySeed: daySeed,
      );
      candidates.add(
        _SystemCandidate(
          priority: 7,
          notification: PlannedNotification(
            id: kChestReminderNotificationId,
            scheduledAt: today1800,
            title: copy.title,
            body: copy.body,
            bigText: copy.bigText,
            repeatsDaily: false,
            isRescue: false,
            payload: kPayloadGoals,
            mascotDrawable: kMascotDrawableVictory,
          ),
        ),
      );
    }
  }

  // 20:00 / 22:00 — спасение стрика
  if (enableEveningRescue && !suppressTodayForRestDay) {
    final today2000 = DateTime(now.year, now.month, now.day, 20, 0);
    final today2200 = DateTime(now.year, now.month, now.day, 22, 0);
    final tomorrow2000 = DateTime(now.year, now.month, now.day + 1, 20, 0);

    final primaryScenario = streakCount > 0
        ? NotificationScenario.streakRescue
        : NotificationScenario.streakRescueStart;

    if (skipToday) {
      final copy = pickNotificationCopy(
        scenario: primaryScenario,
        tone: notificationTone,
        isEn: isEn,
        day: tomorrow2000,
        streakCount: streakCount,
        daySeed: daySeed,
      );
      candidates.add(
        _SystemCandidate(
          priority: 1,
          notification: PlannedNotification(
            id: kStreakRescueNotificationId,
            scheduledAt: tomorrow2000,
            title: copy.title,
            body: copy.body,
            bigText: copy.bigText,
            repeatsDaily: false,
            isRescue: true,
            payload: kPayloadRescue2Min,
            mascotDrawable: kMascotDrawableUrgent,
          ),
        ),
      );
    } else {
      if (now.isBefore(today2000)) {
        final copy = pickNotificationCopy(
          scenario: primaryScenario,
          tone: notificationTone,
          isEn: isEn,
          day: today2000,
          streakCount: streakCount,
          daySeed: daySeed,
        );
        candidates.add(
          _SystemCandidate(
            priority: 1,
            notification: PlannedNotification(
              id: kStreakRescueNotificationId,
              scheduledAt: today2000,
              title: copy.title,
              body: copy.body,
              bigText: copy.bigText,
              repeatsDaily: false,
              isRescue: true,
              payload: kPayloadRescue2Min,
              mascotDrawable: kMascotDrawableUrgent,
            ),
          ),
        );
      }
      if (now.isBefore(today2200)) {
        final lateScenario = streakCount > 0
            ? NotificationScenario.streakRescueLate
            : NotificationScenario.streakRescueStart;
        final lateCopy = pickNotificationCopy(
          scenario: lateScenario,
          tone: notificationTone,
          isEn: isEn,
          day: today2200,
          streakCount: streakCount,
          daySeed: daySeed,
        );
        candidates.add(
          _SystemCandidate(
            priority: 6,
            notification: PlannedNotification(
              id: kStreakRescueLateNotificationId,
              scheduledAt: today2200,
              title: lateCopy.title,
              body: lateCopy.body,
              bigText: lateCopy.bigText,
              repeatsDaily: false,
              isRescue: true,
              payload: kPayloadRescue2Min,
              mascotDrawable: kMascotDrawableUrgent,
            ),
          ),
        );
      }
      if (!now.isBefore(today2200)) {
        final copy = pickNotificationCopy(
          scenario: primaryScenario,
          tone: notificationTone,
          isEn: isEn,
          day: tomorrow2000,
          streakCount: streakCount,
          daySeed: daySeed,
        );
        candidates.add(
          _SystemCandidate(
            priority: 1,
            notification: PlannedNotification(
              id: kStreakRescueNotificationId,
              scheduledAt: tomorrow2000,
              title: copy.title,
              body: copy.body,
              bigText: copy.bigText,
              repeatsDaily: false,
              isRescue: true,
              payload: kPayloadRescue2Min,
              mascotDrawable: kMascotDrawableUrgent,
            ),
          ),
        );
      }
    }
  }

  // Триггер 1: Вчера сработала Заморозка стрика
  final didFreezeYesterday =
      freezeTriggeredYesterday ||
      wasFreezeTriggeredYesterday(lastFreezeUsedDate, now);
  if (didFreezeYesterday && !skipToday && !suppressTodayForRestDay) {
    final slot = _freezeReminderSlot(now);
    if (slot != null) {
      final copy = pickNotificationCopy(
        scenario: NotificationScenario.freezeTriggered,
        tone: notificationTone,
        isEn: isEn,
        day: slot,
        streakCount: streakCount,
        daySeed: daySeed,
      );
      candidates.add(
        _SystemCandidate(
          priority: 3,
          notification: PlannedNotification(
            id: kFreezeTriggeredNotificationId,
            scheduledAt: slot,
            title: copy.title,
            body: copy.body,
            bigText: copy.bigText,
            repeatsDaily: false,
            isRescue: false,
            payload: kPayloadDailyLesson,
            mascotDrawable: kMascotDrawableFreeze,
          ),
        ),
      );
    }
  }

  // Триггер 2: Близко к зоне повышения в Гибридной лиге
  if (!suppressTodayForRestDay &&
      xpToLeaguePromotion != null &&
      xpToLeaguePromotion > 0 &&
      xpToLeaguePromotion <= kLeaguePromotionNearThresholdXp) {
    final slot = _leaguePromotionSlot(now);
    if (slot != null) {
      final copy = pickNotificationCopy(
        scenario: NotificationScenario.leaguePromotion,
        tone: notificationTone,
        isEn: isEn,
        day: slot,
        streakCount: streakCount,
        xpToPromotion: xpToLeaguePromotion,
        daySeed: daySeed,
      );
      candidates.add(
        _SystemCandidate(
          priority: 4,
          notification: PlannedNotification(
            id: kLeaguePromotionNotificationId,
            scheduledAt: slot,
            title: copy.title,
            body: copy.body,
            bigText: copy.bigText,
            repeatsDaily: false,
            isRescue: false,
            payload: kPayloadLeague,
            mascotDrawable: kMascotDrawableVictory,
          ),
        ),
      );
    }
  }

  // Триггер 3: Открылось окно Сундуков утра и вечера
  for (final chestEntry in [
    (
      chest: earlyBirdChest,
      id: kEarlyBirdChestNotificationId,
      scenario: NotificationScenario.timedChestEarlyBird,
    ),
    (
      chest: nightOwlChest,
      id: kNightOwlChestNotificationId,
      scenario: NotificationScenario.timedChestNightOwl,
    ),
  ]) {
    final slot = _timedChestSlot(chestEntry.chest, now);
    if (slot == null) continue;
    if (isSuppressedRestDay(slot)) continue;
    final copy = pickNotificationCopy(
      scenario: chestEntry.scenario,
      tone: notificationTone,
      isEn: isEn,
      day: slot,
      streakCount: streakCount,
      daySeed: daySeed,
    );
    candidates.add(
      _SystemCandidate(
        priority: 2,
        notification: PlannedNotification(
          id: chestEntry.id,
          scheduledAt: slot,
          title: copy.title,
          body: copy.body,
          bigText: copy.bigText,
          repeatsDaily: false,
          isRescue: false,
          payload: kPayloadGoals,
          mascotDrawable: kMascotDrawableVictory,
        ),
      ),
    );
  }

  // Финал Сезона лиги за ~4 ч до окончания UTC-недели (вс 19:59 UTC) при weeklyXp > 0
  if (weeklyXp > 0) {
    final nowUtc = now.toUtc();
    final daysUntilSunday = DateTime.sunday - nowUtc.weekday;
    final finaleUtc = DateTime.utc(
      nowUtc.year,
      nowUtc.month,
      nowUtc.day + daysUntilSunday,
      19,
      59,
    );
    if (nowUtc.isBefore(finaleUtc)) {
      final finaleScheduled = now.isUtc ? finaleUtc : finaleUtc.toLocal();
      if (!isSuppressedRestDay(finaleScheduled)) {
        final copy = pickNotificationCopy(
          scenario: NotificationScenario.leagueFinale,
          tone: notificationTone,
          isEn: isEn,
          day: finaleScheduled,
          streakCount: streakCount,
          daySeed: daySeed,
        );
        candidates.add(
          _SystemCandidate(
            priority: 5,
            notification: PlannedNotification(
              id: kLeagueFinaleNotificationId,
              scheduledAt: finaleScheduled,
              title: copy.title,
              body: copy.body,
              bigText: copy.bigText,
              repeatsDaily: false,
              isRescue: false,
              payload: kPayloadLeague,
              mascotDrawable: kMascotDrawableVictory,
            ),
          ),
        );
      }
    }
  }

  if (enableWinBack) {
    final day3At = DateTime(now.year, now.month, now.day + 3, 19, 0);
    final day7At = DateTime(now.year, now.month, now.day + 7, 19, 0);

    final day3Copy = pickNotificationCopy(
      scenario: NotificationScenario.winBackDay3,
      tone: notificationTone,
      isEn: isEn,
      day: day3At,
      streakCount: streakCount,
      daySeed: daySeed,
    );
    final day7Copy = pickNotificationCopy(
      scenario: NotificationScenario.winBackDay7,
      tone: notificationTone,
      isEn: isEn,
      day: day7At,
      streakCount: streakCount,
      daySeed: daySeed,
    );

    candidates.add(
      _SystemCandidate(
        priority: 8,
        notification: PlannedNotification(
          id: kWinBackDay3NotificationId,
          scheduledAt: day3At,
          title: day3Copy.title,
          body: day3Copy.body,
          bigText: day3Copy.bigText,
          repeatsDaily: false,
          isRescue: false,
          payload: kPayloadWinBack,
          mascotDrawable: kMascotDrawableSad,
        ),
      ),
    );
    candidates.add(
      _SystemCandidate(
        priority: 8,
        notification: PlannedNotification(
          id: kWinBackDay7NotificationId,
          scheduledAt: day7At,
          title: day7Copy.title,
          body: day7Copy.body,
          bigText: day7Copy.bigText,
          repeatsDaily: false,
          isRescue: false,
          payload: kPayloadWinBack,
          mascotDrawable: kMascotDrawableSad,
        ),
      ),
    );
  }

  // Применяем жёсткий лимит антиспама: не более kMaxSystemNotificationsPerDay (2)
  // системных уведомлений на одни календарные сутки, выбирая по приоритету.
  candidates.sort((a, b) {
    final p = a.priority.compareTo(b.priority);
    if (p != 0) return p;
    return a.notification.scheduledAt.compareTo(b.notification.scheduledAt);
  });

  final perDayCounts = <DateTime, int>{};
  final acceptedSystem = <PlannedNotification>[];
  for (final candidate in candidates) {
    final dt = candidate.notification.scheduledAt;
    final dayKey = DateTime(dt.year, dt.month, dt.day);
    final count = perDayCounts[dayKey] ?? 0;
    if (count >= kMaxSystemNotificationsPerDay) continue;
    perDayCounts[dayKey] = count + 1;
    acceptedSystem.add(candidate.notification);
  }
  acceptedSystem.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));

  return [...dailyPlan, ...acceptedSystem];
}

/// Планирует локальное напоминание перед окончанием бесплатного триала (День 5 из 7).
PlannedNotification buildTrialReminderNotification({
  required DateTime now,
  required bool isEn,
  int trialDays = 7,
}) {
  final offsetDays = (trialDays - 2).clamp(1, 30);
  final scheduledAt = DateTime(now.year, now.month, now.day + offsetDays, 11, 0);
  final title = isEn
      ? 'FitStreak Pro trial reminder'
      : 'Напоминание о пробном периоде FitStreak Pro';
  final body = isEn
      ? 'Your $trialDays-day free trial ends in 2 days. Manage or cancel anytime in your store settings.'
      : 'Через 2 дня закончится $trialDays-дневный триал. Управлять подпиской можно в настройках магазина в любой момент.';

  return PlannedNotification(
    id: kTrialReminderNotificationId,
    scheduledAt: scheduledAt,
    title: title,
    body: body,
    bigText: body,
    repeatsDaily: false,
    isRescue: false,
    payload: kPayloadTrialReminder,
    mascotDrawable: kMascotDrawableReady,
  );
}
