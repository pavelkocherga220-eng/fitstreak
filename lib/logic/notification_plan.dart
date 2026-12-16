import 'package:flutter/material.dart';

import 'streak_logic.dart' as logic;

/// Фиксированный ID вечернего «спасательного» уведомления (Duolingo-style).
const int kStreakRescueNotificationId = 700;

@immutable
class PlannedNotification {
  final int id;
  final DateTime scheduledAt;
  final String title;
  final String body;
  final String bigText;
  final bool repeatsDaily;
  final bool isRescue;

  const PlannedNotification({
    required this.id,
    required this.scheduledAt,
    required this.title,
    required this.body,
    required this.bigText,
    required this.repeatsDaily,
    required this.isRescue,
  });
}

/// Строит детерминированный план уведомлений:
/// - ежедневные пользовательские напоминания (id = 0, 1, ..., до 20 штук)
/// - одно вечернее спасательное уведомление (id = [kStreakRescueNotificationId])
List<PlannedNotification> buildNotificationPlan({
  required DateTime now,
  required List<TimeOfDay> dailyTimes,
  required bool skipToday,
  required bool isEn,
  required int streakCount,
  required bool enableEveningRescue,
}) {
  final plan = <PlannedNotification>[];

  const reminderTitle = '🔥 FitStreak';
  final reminderBody = isEn
      ? "Don't forget your workout! Your streak awaits."
      : 'Не забудь про тренировку! Твой стрик ждёт.';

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
      ),
    );
  }

  if (enableEveningRescue) {
    final today2100 = DateTime(now.year, now.month, now.day, 21, 0);
    final today2230 = DateTime(now.year, now.month, now.day, 22, 30);
    final tomorrow2100 = DateTime(now.year, now.month, now.day + 1, 21, 0);

    final DateTime rescueAt;
    if (skipToday) {
      rescueAt = tomorrow2100;
    } else if (now.isBefore(today2100)) {
      rescueAt = today2100;
    } else if (now.isBefore(today2230)) {
      rescueAt = today2230;
    } else {
      rescueAt = tomorrow2100;
    }

    final String rescueTitle;
    final String rescueBody;
    final String rescueBigText;

    if (streakCount > 0) {
      if (isEn) {
        rescueTitle = '🔥 Save your $streakCount-day streak!';
        rescueBody =
            'Only a short window left today — do a quick 2-min workout!';
        rescueBigText =
            "🔥 Your $streakCount-day streak is about to break! Take just 2 minutes right now to protect your progress and close today's goal.";
      } else {
        rescueTitle = '🔥 Спаси стрик ($streakCount дн.)!';
        rescueBody =
            'До конца дня осталось мало времени — сделай 2-минутную зарядку!';
        rescueBigText =
            '🔥 Твой стрик $streakCount дн. под угрозой! Удели всего 2 минуты разминке прямо сейчас, чтобы сохранить серию и не потерять прогресс.';
      }
    } else {
      if (isEn) {
        rescueTitle = '⚡ Start your streak today!';
        rescueBody =
            'Just 2 minutes to kick off Day 1 — you still have time!';
        rescueBigText =
            "⚡ Midnight isn't here yet! Pick any 2-minute quick routine and lock in Day 1 of your streak tonight.";
      } else {
        rescueTitle = '⚡ Начни серию сегодня!';
        rescueBody =
            'Всего 2 минуты до первого дня стрика — ещё успеваешь!';
        rescueBigText =
            '⚡ До полуночи ещё есть время! Открой любую короткую разминку на 2 минуты и запусти свой стрик уже сегодня.';
      }
    }

    plan.add(
      PlannedNotification(
        id: kStreakRescueNotificationId,
        scheduledAt: rescueAt,
        title: rescueTitle,
        body: rescueBody,
        bigText: rescueBigText,
        repeatsDaily: false,
        isRescue: true,
      ),
    );
  }

  return plan;
}
