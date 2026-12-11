import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/screens/paywall_screen.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('StoreConfig по умолчанию настроен на Google Play с поддержкой рекламы', () {
    expect(StoreConfig.channel, 'google_play');
    expect(StoreConfig.isGooglePlay, isTrue);
    expect(StoreConfig.isRuStore, isFalse);
    expect(StoreConfig.storeName, 'Google Play');
    expect(StoreConfig.adsSupported, isTrue);
  });

  testWidgets('PaywallScreen подставляет имя целевого магазина в текст автопродления', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          locale: const Locale('ru'),
          supportedLocales: const [Locale('ru'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: AppTheme.dark(),
          home: const PaywallScreen(primaryColor: AppColors.primary),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Отмена в любой момент в ${StoreConfig.storeName}.'),
      findsOneWidget,
    );
  });
}