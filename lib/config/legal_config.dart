import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:package_info_plus/package_info_plus.dart';

/// Юридические ссылки (RU/EN, 152-ФЗ) и версия приложения.
class LegalConfig {
  static const String fallbackAppVersion = '2.0.0';
  static const String _pagesBaseUrl =
      'https://pavelkocherga220-eng.github.io/fitstreak';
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

  static final Uri privacyPolicyUrl =
      Uri.parse('$_pagesBaseUrl/privacy-policy.html');
  static final Uri privacyPolicyEnUrl =
      Uri.parse('$_pagesBaseUrl/privacy-policy-en.html');

  static final Uri termsOfUseUrl =
      Uri.parse('$_pagesBaseUrl/terms-of-use.html');
  static final Uri termsOfUseEnUrl =
      Uri.parse('$_pagesBaseUrl/terms-of-use-en.html');

  static final Uri accountDeletionUrl =
      Uri.parse('$_pagesBaseUrl/delete-account.html');
  static final Uri accountDeletionEnUrl =
      Uri.parse('$_pagesBaseUrl/delete-account-en.html');

  static bool _isEnglish(Locale? locale) =>
      (locale?.languageCode ?? '').toLowerCase() == 'en';

  static Uri privacyPolicyUrlForLocale(Locale? locale) =>
      _isEnglish(locale) ? privacyPolicyEnUrl : privacyPolicyUrl;

  static Uri termsOfUseUrlForLocale(Locale? locale) =>
      _isEnglish(locale) ? termsOfUseEnUrl : termsOfUseUrl;

  static Uri accountDeletionUrlForLocale(Locale? locale) =>
      _isEnglish(locale) ? accountDeletionEnUrl : accountDeletionUrl;

  static final Uri repdbUrl = Uri.parse('https://repdb.co');

  static const String supportEmail = 'pavelkocherga220@gmail.com';
  static const String moderationEmail = 'pavelkocherga220@gmail.com';

  static Uri get bugReportUri {
    final subject = 'FitStreak v$displayVersion — Сообщение об ошибке';
    const body = 'Опишите проблему и шаги для её воспроизведения:\n';
    return Uri(
      scheme: 'mailto',
      path: supportEmail,
      query:
          'subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(body)}',
    );
  }
}
