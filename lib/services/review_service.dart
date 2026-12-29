import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:in_app_review/in_app_review.dart';

import 'error_reporter.dart';
import 'storage_service.dart';

/// Запрос оценки приложения в Google Play после 3-й завершённой тренировки.
class ReviewService {
  static const String _requestedKey = 'in_app_review_requested';
  static const int triggerWorkoutCount = 3;

  static bool shouldRequestReview({
    required int totalWorkouts,
    required bool alreadyRequested,
  }) {
    return !alreadyRequested && totalWorkouts >= triggerWorkoutCount;
  }

  static Future<void> maybeRequestReview(int totalWorkouts) async {
    if (kIsWeb) return;
    try {
      final box = await StorageService.openPrefsBox();
      final alreadyRequested = (box.get(_requestedKey) as bool?) ?? false;
      if (!shouldRequestReview(
        totalWorkouts: totalWorkouts,
        alreadyRequested: alreadyRequested,
      )) {
        return;
      }

      final review = InAppReview.instance;
      if (await review.isAvailable()) {
        await review.requestReview();
        await box.put(_requestedKey, true);
      }
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'ReviewService.maybeRequestReview',
      );
    }
  }
}
