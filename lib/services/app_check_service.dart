import '../config/store_config.dart';
import 'error_reporter.dart';

/// Активирует Firebase App Check исключительно для Google Play (`googlePlay`),
/// изолируя любые сбои (например, недоступность Play Integrity), чтобы они
/// не прерывали остальную инициализацию Firebase.
Future<void> activateAppCheckIfSupported({
  required StoreConfig storeConfig,
  required Future<void> Function() activate,
  void Function(Object error, StackTrace stack)? onError,
}) async {
  if (!storeConfig.isGooglePlay) return;
  try {
    await activate();
  } catch (e, stack) {
    if (onError != null) {
      onError(e, stack);
    } else {
      ErrorReporter.record(e, stack, reason: 'FirebaseAppCheck.activate');
    }
  }
}
