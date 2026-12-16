import 'dart:js_interop';
import 'package:flutter/material.dart';

@JS('Notification')
extension type JSNotification._(JSObject _) implements JSObject {
  external factory JSNotification(String title, [JSNotificationOptions options]);
  external static JSPromise<JSString> requestPermission();
  external static String get permission;
}

@JS()
extension type JSNotificationOptions._(JSObject _) implements JSObject {
  external factory JSNotificationOptions({String body});
}

Future<void> initNotifications({bool requestPermission = true}) async {
  if (!requestPermission) return;
  try {
    if (JSNotification.permission == 'default') {
      await JSNotification.requestPermission().toDart;
    }
  } catch (e) {
    debugPrint('Ошибка при запросе разрешения: $e'); // <-- ИСПРАВЛЕНО
  }
}

Future<bool> requestNotificationPermission() async {
  try {
    if (JSNotification.permission == 'granted') return true;
    if (JSNotification.permission == 'default') {
      await JSNotification.requestPermission().toDart;
    }
    return JSNotification.permission == 'granted';
  } catch (e) {
    debugPrint('Ошибка при запросе разрешения: $e');
    return false;
  }
}

Future<bool> areNotificationsEnabled() async {
  try {
    return JSNotification.permission == 'granted';
  } catch (e) {
    debugPrint('Ошибка при проверке разрешения: $e');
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
    showNotification(title, body);
    return true;
  } catch (e) {
    debugPrint('Ошибка при отправке тестового уведомления: $e');
    return false;
  }
}

void showNotification(String title, String body) {
  try {
    if (JSNotification.permission == 'granted') {
      JSNotification(title, JSNotificationOptions(body: body));
    }
  } catch (e) {
    debugPrint('Ошибка при показе уведомления: $e'); // <-- ИСПРАВЛЕНО
  }
}
Future<void> scheduleReminders(
  List<TimeOfDay> times, {
  bool skipToday = false,
  bool isEn = false,
  int streakCount = 0,
  bool enableEveningRescue = true,
  bool enableWinBack = true,
}) async {}

Future<void> scheduleTrialReminder({
  bool isEn = false,
  int trialDays = 7,
}) async {}

Future<void> cancelTrialReminder() async {}
