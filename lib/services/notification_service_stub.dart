import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../logic/notification_plan.dart';
import 'deep_link_service.dart';
import 'error_reporter.dart';
import 'remote_config_service.dart';

final FlutterLocalNotificationsPlugin _localNotifications =
    FlutterLocalNotificationsPlugin();

Future<void>? _initFuture;
bool _initialized = false;
bool _timeZonesReady = false;

void _ensureTimeZonesReady() {
  if (_timeZonesReady) return;
  tz.initializeTimeZones();
  _timeZonesReady = true;
}

bool _isManagedReminderId(int id) =>
    (id >= 0 && id < 20) ||
    id == kStreakRescueNotificationId ||
    id == kChestReminderNotificationId ||
    id == kStreakRescueLateNotificationId ||
    id == kLeagueFinaleNotificationId ||
    id == kWinBackDay3NotificationId ||
    id == kWinBackDay7NotificationId;

Future<void> _cancelManagedReminders() async {
  try {
    final pending = await _localNotifications.pendingNotificationRequests();
    for (final req in pending) {
      if (_isManagedReminderId(req.id)) {
        await _localNotifications.cancel(req.id);
      }
    }
    return;
  } catch (e, stack) {
    ErrorReporter.record(
      e,
      stack,
      reason: 'NotificationService.pendingNotificationRequests',
    );
  }

  for (var i = 0; i < 20; i++) {
    await _localNotifications.cancel(i);
  }
  await _localNotifications.cancel(kStreakRescueNotificationId);
  await _localNotifications.cancel(kChestReminderNotificationId);
  await _localNotifications.cancel(kStreakRescueLateNotificationId);
  await _localNotifications.cancel(kLeagueFinaleNotificationId);
  await _localNotifications.cancel(kWinBackDay3NotificationId);
  await _localNotifications.cancel(kWinBackDay7NotificationId);
}

Future<void> initNotifications({bool requestPermission = true}) async {
  if (!_initialized) {
    _initFuture ??= _doInitNotifications();
    await _initFuture;
  }
  if (requestPermission && _initialized) {
    await requestNotificationPermission();
  }
}

Future<void> _doInitNotifications() async {
  try {
    // Инициализация часовых поясов
    _ensureTimeZonesReady();
    try {
      final timezoneInfo = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(timezoneInfo.identifier));
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'NotificationService.timezoneLookup',
      );
      tz.setLocalLocation(tz.UTC);
    }

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const InitializationSettings initializationSettings =
        InitializationSettings(android: initializationSettingsAndroid);

    await _localNotifications.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        final payload = response.payload;
        if (payload != null && payload.isNotEmpty) {
          DeepLinkService.emit(payload);
        }
      },
    );

    final launchDetails =
        await _localNotifications.getNotificationAppLaunchDetails();
    final launchPayload = launchDetails?.notificationResponse?.payload;
    if ((launchDetails?.didNotificationLaunchApp ?? false) &&
        launchPayload != null &&
        launchPayload.isNotEmpty) {
      DeepLinkService.emit(launchPayload);
    }

    final androidImplementation = _localNotifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

    if (androidImplementation != null) {
      // Создаем канал для уведомлений
      const AndroidNotificationChannel channel = AndroidNotificationChannel(
        'fitstreak_channel',
        'FitStreak Reminders',
        description: 'Напоминания о тренировках',
        importance: Importance.max,
        playSound: true,
      );
      await androidImplementation.createNotificationChannel(channel);
    }
    _initialized = true;
  } catch (e, stack) {
    _initFuture = null;
    ErrorReporter.record(e, stack, reason: 'NotificationService.init');
  }
}

Future<bool> requestNotificationPermission() async {
  try {
    final androidImplementation = _localNotifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final granted = await androidImplementation?.requestNotificationsPermission();
    return granted ?? true;
  } catch (e, stack) {
    ErrorReporter.record(
      e,
      stack,
      reason: 'NotificationService.requestPermission',
    );
    return false;
  }
}

Future<bool> areNotificationsEnabled() async {
  try {
    final androidImplementation = _localNotifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final enabled = await androidImplementation?.areNotificationsEnabled();
    return enabled ?? true;
  } catch (e, stack) {
    ErrorReporter.record(
      e,
      stack,
      reason: 'NotificationService.areNotificationsEnabled',
    );
    return false;
  }
}

Future<bool> sendTestNotification({bool isEn = false}) async {
  try {
    var enabled = await areNotificationsEnabled();
    if (!enabled) {
      enabled = await requestNotificationPermission();
    }
    if (!enabled) return false;

    final title = isEn ? 'FitStreak — test' : 'FitStreak — тест';
    final body = isEn
        ? 'Notifications are active! We will remind you before your streak is at risk.'
        : 'Уведомления работают! Напомним вовремя, чтобы ты не потерял стрик.';
    final channelDescription = isEn
        ? 'Workout reminders'
        : 'Напоминания о тренировках';

    final androidDetails = AndroidNotificationDetails(
      'fitstreak_channel',
      'FitStreak Reminders',
      channelDescription: channelDescription,
      importance: Importance.max,
      priority: Priority.high,
      styleInformation: BigTextStyleInformation(
        body,
        contentTitle: title,
        summaryText: 'FitStreak',
      ),
    );
    await _localNotifications.show(
      701,
      title,
      body,
      NotificationDetails(android: androidDetails),
    );
    return true;
  } catch (e, stack) {
    ErrorReporter.record(
      e,
      stack,
      reason: 'NotificationService.sendTestNotification',
    );
    return false;
  }
}

// Для сиюминутных показов используем id 999, чтобы не затирать запланированные (они под id 0..N)
void showNotification(String title, String body) async {
  try {
    const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'fitstreak_channel',
      'FitStreak Reminders',
      channelDescription: 'Напоминания о тренировках',
      importance: Importance.max,
      priority: Priority.high,
    );
    const NotificationDetails platformDetails = NotificationDetails(android: androidDetails);
    
    await _localNotifications.show(999, title, body, platformDetails);
  } catch (e, stack) {
    ErrorReporter.record(
      e,
      stack,
      reason: 'NotificationService.showNotification',
    );
  }
}

Future<void> scheduleReminders(
  List<TimeOfDay> times, {
  bool skipToday = false,
  bool isEn = false,
  int streakCount = 0,
  bool enableEveningRescue = true,
  bool enableWinBack = true,
  int streakFreezes = 0,
  bool isWeeklyStreak = false,
  Map<int, String> plannedWorkouts = const {},
  bool hasUnclaimedChest = false,
  int weeklyXp = 0,
}) async {
  try {
    if (_initFuture != null) {
      await _initFuture;
    }
    if (!_timeZonesReady) {
      _ensureTimeZonesReady();
      tz.setLocalLocation(tz.UTC);
    }
    // Отменяем только активные ежедневные, спасательные, сундук, финал лиги и win-back уведомления,
    // не затирая активное напоминание о триале (kTrialReminderNotificationId = 710).
    await _cancelManagedReminders();

    // Используем inexactAllowWhileIdle — разрешение SCHEDULE_EXACT_ALARM не требуется
    // и не вызывает отказ на модерации Google Play для фитнес-приложений.
    const scheduleMode = AndroidScheduleMode.inexactAllowWhileIdle;
    final channelDescription = isEn
        ? 'Workout reminders'
        : 'Напоминания о тренировках';

    final now = tz.TZDateTime.now(tz.local);
    final allowWinBack =
        enableWinBack && RemoteConfigService.current.winBackEnabled;
    final plan = buildNotificationPlan(
      now: now,
      dailyTimes: times,
      skipToday: skipToday,
      isEn: isEn,
      streakCount: streakCount,
      enableEveningRescue: enableEveningRescue,
      enableWinBack: allowWinBack,
      streakFreezes: streakFreezes,
      isWeeklyStreak: isWeeklyStreak,
      plannedWorkouts: plannedWorkouts,
      hasUnclaimedChest: hasUnclaimedChest,
      weeklyXp: weeklyXp,
    );

    for (final item in plan) {
      final scheduledDate = tz.TZDateTime(
        tz.local,
        item.scheduledAt.year,
        item.scheduledAt.month,
        item.scheduledAt.day,
        item.scheduledAt.hour,
        item.scheduledAt.minute,
      );

      final androidDetails = item.isRescue
          ? AndroidNotificationDetails(
              'fitstreak_channel',
              'FitStreak Reminders',
              channelDescription: channelDescription,
              importance: Importance.max,
              priority: Priority.high,
              styleInformation: BigTextStyleInformation(
                item.bigText,
                contentTitle: item.title,
                summaryText: 'FitStreak',
              ),
            )
          : AndroidNotificationDetails(
              'fitstreak_channel',
              'FitStreak Reminders',
              channelDescription: channelDescription,
              importance: Importance.max,
              priority: Priority.high,
            );

      final isFutureDaySkip =
          skipToday &&
          (item.scheduledAt.year != now.year ||
              item.scheduledAt.month != now.month ||
              item.scheduledAt.day != now.day);
      await _localNotifications.zonedSchedule(
        item.id,
        item.title,
        item.body,
        scheduledDate,
        NotificationDetails(android: androidDetails),
        payload: item.payload,
        androidScheduleMode: scheduleMode,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents:
            (item.repeatsDaily && !isFutureDaySkip)
                ? DateTimeComponents.time
                : null,
      );
      ErrorReporter.log(
        'Запланировано уведомление #${item.id} на ${item.scheduledAt.hour}:${item.scheduledAt.minute} (rescue=${item.isRescue}, payload=${item.payload}, $scheduleMode)',
      );
    }
  } catch (e, stack) {
    ErrorReporter.record(
      e,
      stack,
      reason: 'NotificationService.scheduleReminders',
    );
  }
}

/// Планирует локальное напоминание на День 5 триала (за 2 дня до первого списания).
Future<void> scheduleTrialReminder({
  bool isEn = false,
  int trialDays = 7,
}) async {
  if (trialDays < 3) return;
  try {
    if (_initFuture != null) {
      await _initFuture;
    }
    if (!_timeZonesReady) {
      _ensureTimeZonesReady();
      tz.setLocalLocation(tz.UTC);
    }
    await _localNotifications.cancel(kTrialReminderNotificationId);
    final now = tz.TZDateTime.now(tz.local);
    final item = buildTrialReminderNotification(
      now: now,
      isEn: isEn,
      trialDays: trialDays,
    );
    final scheduledDate = tz.TZDateTime(
      tz.local,
      item.scheduledAt.year,
      item.scheduledAt.month,
      item.scheduledAt.day,
      item.scheduledAt.hour,
      item.scheduledAt.minute,
    );
    final channelDescription = isEn
        ? 'Workout reminders'
        : 'Напоминания о тренировках';
    final androidDetails = AndroidNotificationDetails(
      'fitstreak_channel',
      'FitStreak Reminders',
      channelDescription: channelDescription,
      importance: Importance.max,
      priority: Priority.high,
      styleInformation: BigTextStyleInformation(
        item.bigText,
        contentTitle: item.title,
        summaryText: 'FitStreak Pro',
      ),
    );
    await _localNotifications.zonedSchedule(
      item.id,
      item.title,
      item.body,
      scheduledDate,
      NotificationDetails(android: androidDetails),
      payload: item.payload,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  } catch (e, stack) {
    ErrorReporter.record(
      e,
      stack,
      reason: 'NotificationService.scheduleTrialReminder',
    );
  }
}

Future<void> cancelTrialReminder() async {
  try {
    await _localNotifications.cancel(kTrialReminderNotificationId);
  } catch (e, stack) {
    ErrorReporter.record(
      e,
      stack,
      reason: 'NotificationService.cancelTrialReminder',
    );
  }
}