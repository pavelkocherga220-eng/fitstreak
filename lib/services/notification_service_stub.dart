import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:flutter/material.dart';

import '../logic/notification_plan.dart';

final FlutterLocalNotificationsPlugin _localNotifications = FlutterLocalNotificationsPlugin();

Future<void> initNotifications({bool requestPermission = true}) async {
  try {
    // Инициализация часовых поясов
    tz.initializeTimeZones();
    final timezoneInfo = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(timezoneInfo.identifier));

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const InitializationSettings initializationSettings =
        InitializationSettings(android: initializationSettingsAndroid);

    await _localNotifications.initialize(initializationSettings);

    final androidImplementation = _localNotifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

    if (androidImplementation != null) {
      if (requestPermission) {
        // Запрашиваем разрешение на уведомления (Android 13+)
        await androidImplementation.requestNotificationsPermission();
      }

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
  } catch (e) {
    debugPrint('Ошибка инициализации уведомлений: $e');
  }
}

Future<bool> requestNotificationPermission() async {
  try {
    final androidImplementation = _localNotifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final granted = await androidImplementation?.requestNotificationsPermission();
    return granted ?? true;
  } catch (e) {
    debugPrint('Ошибка запроса разрешения уведомлений: $e');
    return false;
  }
}

Future<bool> areNotificationsEnabled() async {
  try {
    final androidImplementation = _localNotifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final enabled = await androidImplementation?.areNotificationsEnabled();
    return enabled ?? true;
  } catch (e) {
    debugPrint('Ошибка проверки разрешения уведомлений: $e');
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

    final title = isEn ? '🔥 FitStreak — test' : '🔥 FitStreak — тест';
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
  } catch (e) {
    debugPrint('Ошибка отправки тестового уведомления: $e');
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
  } catch (e) {
    debugPrint('Ошибка показа уведомления: $e');
  }
}

Future<void> scheduleReminders(
  List<TimeOfDay> times, {
  bool skipToday = false,
  bool isEn = false,
  int streakCount = 0,
  bool enableEveningRescue = true,
}) async {
  try {
    // Отменяем старые запланированные уведомления
    await _localNotifications.cancelAll();

    // Используем inexactAllowWhileIdle — разрешение SCHEDULE_EXACT_ALARM не требуется
    // и не вызывает отказ на модерации Google Play для фитнес-приложений.
    const scheduleMode = AndroidScheduleMode.inexactAllowWhileIdle;
    final channelDescription = isEn
        ? 'Workout reminders'
        : 'Напоминания о тренировках';

    final now = tz.TZDateTime.now(tz.local);
    final plan = buildNotificationPlan(
      now: now,
      dailyTimes: times,
      skipToday: skipToday,
      isEn: isEn,
      streakCount: streakCount,
      enableEveningRescue: enableEveningRescue,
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

      await _localNotifications.zonedSchedule(
        item.id,
        item.title,
        item.body,
        scheduledDate,
        NotificationDetails(android: androidDetails),
        androidScheduleMode: scheduleMode,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents:
            item.repeatsDaily ? DateTimeComponents.time : null,
      );
      debugPrint(
        'Запланировано уведомление #${item.id} на ${item.scheduledAt.hour}:${item.scheduledAt.minute} (rescue=${item.isRescue}, $scheduleMode)',
      );
    }
  } catch (e) {
    debugPrint('Ошибка планирования уведомлений: $e');
  }
}