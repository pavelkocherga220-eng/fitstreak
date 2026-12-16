import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;

/// Lightweight error telemetry helper that logs in debug mode and forwards
/// non-fatal errors to Crashlytics when Firebase is initialized.
class ErrorReporter {
  ErrorReporter._();

  static void record(
    Object error,
    StackTrace? stack, {
    String? reason,
  }) {
    if (kDebugMode) {
      final prefix = reason != null ? '[$reason] ' : '';
      debugPrint('$prefix$error');
    }
    try {
      if (Firebase.apps.isNotEmpty) {
        FirebaseCrashlytics.instance
            .recordError(error, stack, reason: reason, fatal: false)
            .catchError((Object _) {});
      }
    } catch (_) {
      // Safe no-op when Crashlytics is unavailable (e.g. unit tests / web).
    }
  }

  static void log(String message) {
    if (kDebugMode) {
      debugPrint(message);
    }
    try {
      if (Firebase.apps.isNotEmpty) {
        FirebaseCrashlytics.instance.log(message).catchError((Object _) {});
      }
    } catch (_) {
      // Safe no-op when Crashlytics is unavailable (e.g. unit tests / web).
    }
  }
}
