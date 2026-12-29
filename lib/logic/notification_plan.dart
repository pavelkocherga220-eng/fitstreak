import 'package:flutter/material.dart';

import '../services/deep_link_service.dart';
import 'streak_logic.dart' as logic;

/// Фиксированные ID умных напоминаний (ADR 0006):
/// - 700: спасение стрика в 20:00
/// - 701: неоткрытый сундук в 18:00
/// - 704: финальное спасение стрика в 22:00
/// - 705: финал Сезона лиги за ~4 ч до конца (вс ~19:59 UTC)
const int kStreakRescueNotificationId = 700;
const int kChestReminderNotificationId = 701;
const int kStreakRescueLateNotificationId = 704;
const int kLeagueFinaleNotificationId = 705;

/// Фиксированные ID мягких Win-back уведомлений (День 3 и День 7 бездействия).
const int kWinBackDay3NotificationId = 702;
const int kWinBackDay7NotificationId = 703;

/// Фиксированный ID локального напоминания об окончании триала на День 5.
const int kTrialReminderNotificationId = 710;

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

  const PlannedNotification({
    required this.id,
    required this.scheduledAt,
    required this.title,
    required this.body,
    required this.bigText,
    required this.repeatsDaily,
    required this.isRescue,
    this.payload = kPayloadDailyLesson,
  });
}

/// Строит детерминированный план умных уведомлений (ADR 0006):
/// - ежедневные пользовательские напоминания (id = 0..19)
/// - 18:00 напоминание о неоткрытом сундуке (id = [kChestReminderNotificationId])
/// - 20:00 / 22:00 спасение стрика (id = 700 / 704)
/// - финал Сезона лиги за ~4 ч до UTC 23:59 (id = [kLeagueFinaleNotificationId])
/// - мягкие Win-back пуши на День 3 и День 7 бездействия
///
/// В дни отдыха (когда [plannedWorkouts] непустой и текущий день недели не входит в него)
/// соблюдается тишина — кроме риска потерять активный дневной стрик при 0 заморозок.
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
}) {
  final plan = <PlannedNotification>[];
  final todayWeekdayIdx = (now.weekday - 1).clamp(0, 6);
  final isRestDay = plannedWorkouts.isNotEmpty &&
      !plannedWorkouts.containsKey(todayWeekdayIdx);
  final dailyStreakAtRisk = !isWeeklyStreak && streakCount > 0 && streakFreezes <= 0;
  final suppressForRestDay = isRestDay && !dailyStreakAtRisk;

  const reminderTitle = 'FitStreak';
  final reminderBody = isEn
      ? "Don't forget your workout! Your streak awaits."
      : 'Не забудь про тренировку! Твой стрик ждёт.';

  if (!suppressForRestDay) {
    final limit = dailyTimes.length < 20 ? dailyTimes.length : 20;
    for (var i = 0; i < limit; i++) {
      final time = dailyTimes[i];
      final scheduledAt = logic.nextReminderDate(
        now,
        time.hour,
        time.minute,
        skipToday: skipToday,
      );
      plan.add(
        PlannedNotification(
          id: i,
          scheduledAt: scheduledAt,
          title: reminderTitle,
          body: reminderBody,
          bigText: reminderBody,
          repeatsDaily: true,
          isRescue: false,
          payload: kPayloadDailyLesson,
        ),
      );
    }
  }

  // 18:00 — напоминание об открытии выполненного сундука
  if (hasUnclaimedChest && !suppressForRestDay) {
    final today1800 = DateTime(now.year, now.month, now.day, 18, 0);
    if (now.isBefore(today1800)) {
      final title = isEn ? 'Unclaimed chest waiting' : 'Ждёт неоткрытый сундук';
      final body = isEn
          ? 'Open today\'s quest chest to claim your crystals and XP.'
          : 'Открой сундук квеста дня, чтобы забрать кристаллы и XP.';
      plan.add(
        PlannedNotification(
          id: kChestReminderNotificationId,
          scheduledAt: today1800,
          title: title,
          body: body,
          bigText: body,
          repeatsDaily: false,
          isRescue: false,
          payload: kPayloadGoals,
        ),
      );
    }
  }

  // 20:00 / 22:00 — спасение стрика
  if (enableEveningRescue && !suppressForRestDay) {
    final today2000 = DateTime(now.year, now.month, now.day, 20, 0);
    final today2200 = DateTime(now.year, now.month, now.day, 22, 0);
    final tomorrow2000 = DateTime(now.year, now.month, now.day + 1, 20, 0);

    final String rescueTitle;
    final String rescueBody;
    final String rescueBigText;

    if (streakCount > 0) {
      if (isEn) {
        rescueTitle = 'Save your $streakCount-day streak!';
        rescueBody =
            'Only a short window left today — do a quick 2-min workout!';
        rescueBigText =
            "Your $streakCount-day streak is about to break! Take just 2 minutes right now to protect your progress and close today's goal.";
      } else {
        rescueTitle = 'Спаси стрик ($streakCount дн.)!';
        rescueBody =
            'До конца дня осталось мало времени — сделай 2-минутную зарядку!';
        rescueBigText =
            'Твой стрик $streakCount дн. под угрозой! Удели всего 2 минуты разминке прямо сейчас, чтобы сохранить серию и не потерять прогресс.';
      }
    } else {
      if (isEn) {
        rescueTitle = 'Start your streak today!';
        rescueBody =
            'Just 2 minutes to kick off Day 1 — you still have time!';
        rescueBigText =
            "Midnight isn't here yet! Pick any 2-minute quick routine and lock in Day 1 of your streak tonight.";
      } else {
        rescueTitle = 'Начни серию сегодня!';
        rescueBody =
            'Всего 2 минуты до первого дня стрика — ещё успеваешь!';
        rescueBigText =
            'До полуночи ещё есть время! Открой любую короткую разминку на 2 минуты и запусти свой стрик уже сегодня.';
      }
    }

    if (skipToday) {
      plan.add(
        PlannedNotification(
          id: kStreakRescueNotificationId,
          scheduledAt: tomorrow2000,
          title: rescueTitle,
          body: rescueBody,
          bigText: rescueBigText,
          repeatsDaily: false,
          isRescue: true,
          payload: kPayloadRescue2Min,
        ),
      );
    } else {
      if (now.isBefore(today2000)) {
        plan.add(
          PlannedNotification(
            id: kStreakRescueNotificationId,
            scheduledAt: today2000,
            title: rescueTitle,
            body: rescueBody,
            bigText: rescueBigText,
            repeatsDaily: false,
            isRescue: true,
            payload: kPayloadRescue2Min,
          ),
        );
      }
      if (now.isBefore(today2200)) {
        final lateTitle = streakCount > 0
            ? (isEn
                  ? 'Last chance: $streakCount-day streak!'
                  : 'Последний шанс: стрик $streakCount дн.!')
            : rescueTitle;
        plan.add(
          PlannedNotification(
            id: kStreakRescueLateNotificationId,
            scheduledAt: today2200,
            title: lateTitle,
            body: rescueBody,
            bigText: rescueBigText,
            repeatsDaily: false,
            isRescue: true,
            payload: kPayloadRescue2Min,
          ),
        );
      }
      if (!now.isBefore(today2200)) {
        plan.add(
          PlannedNotification(
            id: kStreakRescueNotificationId,
            scheduledAt: tomorrow2000,
            title: rescueTitle,
            body: rescueBody,
            bigText: rescueBigText,
            repeatsDaily: false,
            isRescue: true,
            payload: kPayloadRescue2Min,
          ),
        );
      }
    }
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
      final title = isEn
          ? 'League season ends in ~4 hours'
          : 'Финал сезона лиги через ~4 часа';
      final body = isEn
          ? 'Hold your rank and earn bonus crystals before Sunday closes.'
          : 'Удержи место в таблице и забери призовые кристаллы до конца недели.';
      plan.add(
        PlannedNotification(
          id: kLeagueFinaleNotificationId,
          scheduledAt: finaleScheduled,
          title: title,
          body: body,
          bigText: body,
          repeatsDaily: false,
          isRescue: false,
          payload: kPayloadLeague,
        ),
      );
    }
  }

  if (enableWinBack) {
    final day3At = DateTime(now.year, now.month, now.day + 3, 19, 0);
    final day7At = DateTime(now.year, now.month, now.day + 7, 19, 0);

    final day3Title = isEn
        ? '🐻 Bear misses your workouts'
        : '🐻 Медведь скучает по твоим тренировкам';
    final day3Body = isEn
        ? 'Just 2 minutes for a gentle comeback — ready?'
        : 'Всего 2 минуты на мягкое возвращение — начнём прямо сейчас?';

    final day7Title = isEn
        ? '🔥 Start a fresh streak with a quick warm-up'
        : '🔥 Собери новую серию с короткой разминки';
    final day7Body = isEn
        ? 'Zero pressure: one 2-minute session brings your rhythm back.'
        : 'Без давления: одна 2-минутная зарядка вернёт ритм.';

    plan.add(
      PlannedNotification(
        id: kWinBackDay3NotificationId,
        scheduledAt: day3At,
        title: day3Title,
        body: day3Body,
        bigText: day3Body,
        repeatsDaily: false,
        isRescue: false,
        payload: kPayloadWinBack,
      ),
    );
    plan.add(
      PlannedNotification(
        id: kWinBackDay7NotificationId,
        scheduledAt: day7At,
        title: day7Title,
        body: day7Body,
        bigText: day7Body,
        repeatsDaily: false,
        isRescue: false,
        payload: kPayloadWinBack,
      ),
    );
  }

  return plan;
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
      ? '⏳ FitStreak Pro trial reminder'
      : '⏳ Напоминание о пробном периоде FitStreak Pro';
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
  );
}
