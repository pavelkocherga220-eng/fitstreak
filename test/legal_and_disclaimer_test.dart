import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fitstreak/config/legal_config.dart';
import 'package:fitstreak/screens/disclaimer_screen.dart';

void main() {
  group('LegalConfig', () {
    test('все юридические ссылки используют HTTPS и имеют хост', () {
      for (final uri in [
        LegalConfig.privacyPolicyUrl,
        LegalConfig.termsOfUseUrl,
        LegalConfig.accountDeletionUrl,
        LegalConfig.privacyPolicyUrlForLocale(const Locale('ru')),
        LegalConfig.privacyPolicyUrlForLocale(const Locale('en')),
        LegalConfig.termsOfUseUrlForLocale(const Locale('ru')),
        LegalConfig.termsOfUseUrlForLocale(const Locale('en')),
        LegalConfig.accountDeletionUrlForLocale(const Locale('ru')),
        LegalConfig.accountDeletionUrlForLocale(const Locale('en')),
        LegalConfig.repdbUrl,
      ]) {
        expect(uri.scheme, 'https');
        expect(uri.host.isNotEmpty, true);
      }
      expect(LegalConfig.fallbackAppVersion, '2.0.0');
      expect(LegalConfig.appVersion.isNotEmpty, true);
      expect(LegalConfig.supportEmail, 'pavelkocherga220@gmail.com');
      expect(LegalConfig.moderationEmail, 'pavelkocherga220@gmail.com');
    });

    test('выбирает RU или EN юридические URL по локали приложения', () {
      expect(
        LegalConfig.privacyPolicyUrlForLocale(const Locale('ru')).path,
        endsWith('/privacy-policy.html'),
      );
      expect(
        LegalConfig.privacyPolicyUrlForLocale(const Locale('en')).path,
        endsWith('/privacy-policy-en.html'),
      );
      expect(
        LegalConfig.termsOfUseUrlForLocale(const Locale('ru')).path,
        endsWith('/terms-of-use.html'),
      );
      expect(
        LegalConfig.termsOfUseUrlForLocale(const Locale('en')).path,
        endsWith('/terms-of-use-en.html'),
      );
      expect(
        LegalConfig.accountDeletionUrlForLocale(const Locale('ru')).path,
        endsWith('/delete-account.html'),
      );
      expect(
        LegalConfig.accountDeletionUrlForLocale(const Locale('en')).path,
        endsWith('/delete-account-en.html'),
      );
    });
  });

  group('DisclaimerScreen', () {
    testWidgets('кнопка заблокирована до отметки чекбокса и вызывает onAccepted',
        (tester) async {
      var accepted = false;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ru'),
          supportedLocales: const [Locale('ru'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: DisclaimerScreen(
            primaryColor: Colors.orange,
            onAccepted: () => accepted = true,
          ),
        ),
      );

      final buttonFinder = find.widgetWithText(
        ElevatedButton,
        'Принять и продолжить',
      );
      expect(tester.widget<ElevatedButton>(buttonFinder).onPressed, isNull);

      await tester.tap(find.byType(Checkbox));
      await tester.pump();

      expect(tester.widget<ElevatedButton>(buttonFinder).onPressed, isNotNull);

      await tester.tap(buttonFinder);
      await tester.pump();

      expect(accepted, isTrue);
    });
  });
}