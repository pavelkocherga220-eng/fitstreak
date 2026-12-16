import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'error_reporter.dart';

/// Безопасная обёртка над Firebase Analytics для отслеживания продуктовой воронки.
/// В тестах и без инициализированного Firebase вызовы безопасно игнорируются.
class AnalyticsService {
  static bool get _canLog => !kIsWeb && Firebase.apps.isNotEmpty;

  static Future<void> _log(
    String name, [
    Map<String, Object>? parameters,
  ]) async {
    if (!_canLog) return;
    try {
      await FirebaseAnalytics.instance.logEvent(
        name: name,
        parameters: parameters,
      );
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'AnalyticsService._log($name)');
    }
  }

  static Future<void> setUserProperties({
    String? goal,
    String? level,
    bool? isPro,
    String? storeChannel,
    String? streakMode,
  }) async {
    if (!_canLog) return;
    try {
      final analytics = FirebaseAnalytics.instance;
      if (goal != null) {
        await analytics.setUserProperty(name: 'fitness_goal', value: goal);
      }
      if (level != null) {
        await analytics.setUserProperty(name: 'fitness_level', value: level);
      }
      if (isPro != null) {
        await analytics.setUserProperty(
          name: 'is_pro',
          value: isPro ? 'true' : 'false',
        );
      }
      if (storeChannel != null) {
        await analytics.setUserProperty(
          name: 'store_channel',
          value: storeChannel,
        );
      }
      if (streakMode != null) {
        await analytics.setUserProperty(
          name: 'streak_mode',
          value: streakMode,
        );
      }
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'AnalyticsService.setUserProperties',
      );
    }
  }

  static Future<void> logOnboardingStarted() => _log('onboarding_started');

  static Future<void> logOnboardingStepViewed({
    required int stepIndex,
    required String stepName,
  }) =>
      _log('onboarding_step_viewed', {
        'step_index': stepIndex,
        'step_name': stepName,
      });

  static Future<void> logOnboardingCompleted({
    required String goal,
    required String level,
    required int dailyMinutes,
  }) =>
      _log('onboarding_completed', {
        'goal': goal,
        'level': level,
        'daily_minutes': dailyMinutes,
      });

  static Future<void> logCourseSelected({
    required String courseId,
    required bool isProCourse,
  }) =>
      _log('course_selected', {
        'course_id': courseId,
        'is_pro_course': isProCourse ? 1 : 0,
      });

  static Future<void> logLessonPreviewViewed({
    required String lessonId,
    required bool lockedByPro,
  }) =>
      _log('lesson_preview_viewed', {
        'lesson_id': lessonId,
        'locked_by_pro': lockedByPro ? 1 : 0,
      });

  static Future<void> logLessonStarted({required String lessonId}) =>
      _log('lesson_started', {'lesson_id': lessonId});

  static Future<void> logLessonCompleted({
    required String lessonId,
    required int seconds,
    required bool skippedAny,
  }) =>
      _log('lesson_completed', {
        'lesson_id': lessonId,
        'duration_seconds': seconds,
        'skipped_any': skippedAny ? 1 : 0,
      });

  static Future<void> logStreakLost({required int lostStreak}) =>
      _log('streak_lost', {'lost_streak': lostStreak});

  static Future<void> logPaywallViewed({
    String trigger = 'general',
    String? courseTitle,
  }) =>
      _log('paywall_viewed', {
        'trigger': trigger,
        if (courseTitle != null && courseTitle.isNotEmpty)
          'course_title': courseTitle,
      });

  static Future<void> logPaywallPlanSelected({
    required String planId,
    required String trigger,
  }) =>
      _log('paywall_plan_selected', {
        'plan_id': planId,
        'trigger': trigger,
      });

  static Future<void> logPaywallDismissed({required String trigger}) =>
      _log('paywall_dismissed', {'trigger': trigger});

  static Future<void> logSubscriptionStarted({
    required String planId,
    String trigger = 'general',
  }) =>
      _log('subscription_started', {
        'plan_id': planId,
        'trigger': trigger,
      });

  static Future<void> logSubscriptionRestored() => _log('subscription_restored');

  static Future<void> logPurchaseFailed({
    required String planId,
    required String reason,
  }) =>
      _log('purchase_failed', {
        'plan_id': planId,
        'reason': reason.length > 80 ? reason.substring(0, 80) : reason,
      });

  static Future<void> logTrialReminderScheduled({required int trialDays}) =>
      _log('trial_reminder_scheduled', {'trial_days': trialDays});

  static Future<void> logNotificationOpened({required String payload}) =>
      _log('notification_opened', {'payload': payload});

  static Future<void> logHomeWidgetOpened() => _log('home_widget_opened');

  static Future<void> logVictoryShared({required int streakCount}) =>
      _log('victory_shared', {'streak_count': streakCount});

  static Future<void> logChestOpened({required String chestType}) =>
      _log('chest_opened', {'chest_type': chestType});

  static Future<void> logRewardedAdCompleted({required int rewardCrystals}) =>
      _log('rewarded_ad_completed', {'reward_crystals': rewardCrystals});
}
