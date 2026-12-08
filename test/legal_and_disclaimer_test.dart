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
      ]) {
        expect(uri.scheme, 'https');
        expect(uri.host.isNotEmpty, true);
      }
      expect(LegalConfig.appVersion.isNotEmpty, true);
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