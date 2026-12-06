/// Юридические ссылки и версия приложения.
/// Перед публикацией в Google Play разместите страницы политики и условий
/// (например, через GitHub Pages) и при необходимости обновите URL ниже.
class LegalConfig {
  static const String appVersion = '1.0.0';

  static final Uri privacyPolicyUrl = Uri.parse(
    'https://pavelkocherga220-eng.github.io/fitstreak/privacy-policy.html',
  );

  static final Uri termsOfUseUrl = Uri.parse(
    'https://pavelkocherga220-eng.github.io/fitstreak/terms-of-use.html',
  );

  static final Uri accountDeletionUrl = Uri.parse(
    'https://pavelkocherga220-eng.github.io/fitstreak/delete-account.html',
  );

  static const String supportEmail = 'support@fitstreak.app';

  static Uri get bugReportUri => Uri(
        scheme: 'mailto',
        path: supportEmail,
        queryParameters: {
          'subject': 'FitStreak v$appVersion — Сообщение об ошибке',
          'body': 'Опишите проблему и шаги для её воспроизведения:\n',
        },
      );
}
