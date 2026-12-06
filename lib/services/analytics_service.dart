import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;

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
    } catch (e) {
      debugPrint('Analytics ($name) error: $e');
    }
  }

  static Future<void> logOnboardingStarted() => _log('onboarding_started');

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

  static Future<void> logPaywallViewed() => _log('paywall_viewed');

  static Future<void> logSubscriptionStarted({required String planId}) =>
      _log('subscription_started', {'plan_id': planId});
}
