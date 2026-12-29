import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:package_info_plus/package_info_plus.dart';

/// Юридические ссылки и версия приложения.
/// Перед публикацией в Google Play разместите страницы политики и условий
/// (например, через GitHub Pages) и при необходимости обновите URL ниже.
class LegalConfig {
  static const String fallbackAppVersion = '1.0.0';
  static String? _resolvedVersion;
  static String? _resolvedBuildNumber;
  static Future<String>? _pendingLoad;

  static String get appVersion => _resolvedVersion ?? fallbackAppVersion;
  static String get appBuildNumber => _resolvedBuildNumber ?? '';
  static String get displayVersion =>
      appBuildNumber.isEmpty ? appVersion : '$appVersion ($appBuildNumber)';

  static Future<String> loadAppVersion({
    Future<PackageInfo> Function()? loader,
  }) {
    if (loader == null && _resolvedVersion != null) {
      return Future.value(displayVersion);
    }
    if (loader == null && _pendingLoad != null) {
      return _pendingLoad!;
    }
    final future = () async {
      try {
        final info = await (loader ?? PackageInfo.fromPlatform)();
        final version = info.version.trim();
        final buildNumber = info.buildNumber.trim();
        if (version.isNotEmpty) {
          _resolvedVersion = version;
        }
        _resolvedBuildNumber = buildNumber;
      } catch (_) {
        // В тестовом окружении без платформенного канала остаётся fallbackAppVersion.
      } finally {
        if (loader == null) {
          _pendingLoad = null;
        }
      }
      return displayVersion;
    }();
    if (loader == null) {
      _pendingLoad = future;
    }
    return future;
  }

  @visibleForTesting
  static void resetVersionForTest() {
    _resolvedVersion = null;
    _resolvedBuildNumber = null;
    _pendingLoad = null;
  }

  static final Uri privacyPolicyUrl = Uri.parse(
    'https://pavelkocherga220-eng.github.io/fitstreak/privacy-policy.html',
  );

  static final Uri termsOfUseUrl = Uri.parse(
    'https://pavelkocherga220-eng.github.io/fitstreak/terms-of-use.html',
  );

  static final Uri accountDeletionUrl = Uri.parse(
    'https://pavelkocherga220-eng.github.io/fitstreak/delete-account.html',
  );

  static final Uri repdbUrl = Uri.parse('https://repdb.co');

  static const String supportEmail = 'support@fitstreak.app';
  static const String moderationEmail = 'pavelkocherga220@gmail.com';

  static Uri get bugReportUri => Uri(
        scheme: 'mailto',
        path: supportEmail,
        queryParameters: {
          'subject': 'FitStreak v$displayVersion — Сообщение об ошибке',
          'body': 'Опишите проблему и шаги для её воспроизведения:\n',
        },
      );
}
