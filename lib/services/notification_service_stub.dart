import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:flutter/material.dart';

import '../logic/streak_logic.dart' as logic;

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

Future<void> requestNotificationPermission() async {
  try {
    final androidImplementation = _localNotifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await androidImplementation?.requestNotificationsPermission();
  } catch (e) {
    debugPrint('Ошибка запроса разрешения уведомлений: $e');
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
}) async {
  try {
    // Отменяем старые запланированные уведомления
    await _localNotifications.cancelAll();

    // Используем inexactAllowWhileIdle — разрешение SCHEDULE_EXACT_ALARM не требуется
    // и не вызывает отказ на модерации Google Play для фитнес-приложений.
    const scheduleMode = AndroidScheduleMode.inexactAllowWhileIdle;
    final title = isEn ? '🔥 FitStreak' : '🔥 FitStreak';
    final body = isEn
        ? "Don't forget your workout! Your streak is waiting."
        : 'Не забудь про тренировку! Твой стрик ждет.';
    final channelDescription = isEn
        ? 'Workout reminders'
        : 'Напоминания о тренировках';

    for (int i = 0; i < times.length; i++) {
      final time = times[i];
      final now = tz.TZDateTime.now(tz.local);
      final target = logic.nextReminderDate(
        now,
        time.hour,
        time.minute,
        skipToday: skipToday,
      );
      final scheduledDate = tz.TZDateTime(
        tz.local,
        target.year,
        target.month,
        target.day,
        target.hour,
        target.minute,
      );

      await _localNotifications.zonedSchedule(
        i,
        title,
        body,
        scheduledDate,
        NotificationDetails(
          android: AndroidNotificationDetails(
            'fitstreak_channel',
            'FitStreak Reminders',
            channelDescription: channelDescription,
            importance: Importance.max,
            priority: Priority.high,
          ),
        ),
        androidScheduleMode: scheduleMode,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time, // Повторять ежедневно
      );
      debugPrint('Запланировано уведомление #$i на ${time.hour}:${time.minute} ($scheduleMode)');
    }
  } catch (e) {
    debugPrint('Ошибка планирования уведомлений: $e');
  }
}