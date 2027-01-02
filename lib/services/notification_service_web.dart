import 'dart:js_interop';
import 'package:flutter/material.dart';

import '../logic/league_engine.dart' show LeagueMember;
import '../logic/notification_phrases.dart';
import '../models/streak_state.dart';
import '../models/streak_wager.dart';
import '../theme/app_theme.dart';
import 'error_reporter.dart';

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
  } catch (e, stack) {
    ErrorReporter.record(e, stack, reason: 'NotificationServiceWeb.init');
  }
}

Future<bool> requestNotificationPermission() async {
  try {
    if (JSNotification.permission == 'granted') return true;
    if (JSNotification.permission == 'default') {
      await JSNotification.requestPermission().toDart;
    }
    return JSNotification.permission == 'granted';
  } catch (e, stack) {
    ErrorReporter.record(
      e,
      stack,
      reason: 'NotificationServiceWeb.requestPermission',
    );
    return false;
  }
}

Future<bool> areNotificationsEnabled() async {
  try {
    return JSNotification.permission == 'granted';
  } catch (e, stack) {
    ErrorReporter.record(
      e,
      stack,
      reason: 'NotificationServiceWeb.areNotificationsEnabled',
    );
    return false;
  }
}

Future<bool> sendTestNotification({
  bool isEn = false,
  Color accentColor = AppColors.primary,
}) async {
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
    showNotification(title, body);
    return true;
  } catch (e, stack) {
    ErrorReporter.record(
      e,
      stack,
      reason: 'NotificationServiceWeb.sendTestNotification',
    );
    return false;
  }
}

void showNotification(String title, String body) {
  try {
    if (JSNotification.permission == 'granted') {
      JSNotification(title, JSNotificationOptions(body: body));
    }
  } catch (e, stack) {
    ErrorReporter.record(
      e,
      stack,
      reason: 'NotificationServiceWeb.showNotification',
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
  NotificationTone notificationTone = NotificationTone.energetic,
  bool freezeTriggeredYesterday = false,
  DateTime? lastFreezeUsedDate,
  int? xpToLeaguePromotion,
  TimedChest? earlyBirdChest,
  TimedChest? nightOwlChest,
  Color accentColor = AppColors.primary,
}) async {}

Future<void> scheduleRemindersForState(
  StreakState state, {
  required bool isEn,
  bool? skipToday,
  List<TimeOfDay>? overrideTimes,
  bool? overrideRescue,
  NotificationTone? overrideTone,
  bool hasProAccess = false,
  String? accentThemeId,
  Color? accentColor,
  int? overrideXpToLeaguePromotion,
  List<LeagueMember> leagueRealMembers = const [],
  String? currentUserUid,
}) async {}

Future<void> scheduleTrialReminder({
  bool isEn = false,
  int trialDays = 7,
  Color accentColor = AppColors.primary,
}) async {}

Future<void> cancelTrialReminder() async {}
