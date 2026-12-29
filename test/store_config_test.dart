import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/screens/paywall_screen.dart';
import 'package:fitstreak/services/billing_adapter.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('StoreConfig', () {
    test('по умолчанию настроен на Google Play со Спящим биллингом', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final config = container.read(storeConfigProvider);
      expect(config.channel, 'google_play');
      expect(config.billingEnabled, isFalse);
      expect(config.enableCloudFunctions, isFalse);
      expect(config.appGalleryAppId, '');
      expect(config.isGooglePlay, isTrue);
      expect(config.isRuStore, isFalse);
      expect(config.isAppGallery, isFalse);
      expect(config.storeName, 'Google Play');
      expect(config.adsSupported, isTrue);
      expect(config.iconSkinsSupported, isTrue);
    });

    test('корректно вычисляет флаги для rustore, appGallery и googlePlay', () {
      for (final billingEnabled in [false, true]) {
        final rustore = StoreConfig(
          channel: 'rustore',
          billingEnabled: billingEnabled,
        );
        expect(rustore.isRuStore, isTrue);
        expect(rustore.isAppGallery, isFalse);
        expect(rustore.isGooglePlay, isFalse);
        expect(rustore.storeName, 'RuStore');
        expect(rustore.adsSupported, isFalse);
        expect(rustore.iconSkinsSupported, isTrue);
        expect(rustore.billingEnabled, billingEnabled);

        final appGallery = StoreConfig(
          channel: 'appGallery',
          billingEnabled: billingEnabled,
          appGalleryAppId: 'C123456789',
        );
        expect(appGallery.isRuStore, isFalse);
        expect(appGallery.isAppGallery, isTrue);
        expect(appGallery.isGooglePlay, isFalse);
        expect(appGallery.storeName, 'AppGallery');
        expect(appGallery.adsSupported, isFalse);
        expect(appGallery.iconSkinsSupported, isFalse);
        expect(appGallery.appGalleryAppId, 'C123456789');
        expect(appGallery.billingEnabled, billingEnabled);

        final googlePlay = StoreConfig(
          channel: 'google_play',
          billingEnabled: billingEnabled,
          enableCloudFunctions: billingEnabled,
        );
        expect(googlePlay.isRuStore, isFalse);
        expect(googlePlay.isAppGallery, isFalse);
        expect(googlePlay.isGooglePlay, isTrue);
        expect(googlePlay.storeName, 'Google Play');
        expect(googlePlay.adsSupported, isTrue);
        expect(googlePlay.iconSkinsSupported, isTrue);
        expect(googlePlay.billingEnabled, billingEnabled);
        expect(googlePlay.enableCloudFunctions, billingEnabled);
      }
    });

    test('storeConfigProvider поддерживает override для разных флаворов', () {
      final container = ProviderContainer(
        overrides: [
          storeConfigProvider.overrideWithValue(
            const StoreConfig(
              channel: 'appgallery',
              billingEnabled: true,
              enableCloudFunctions: true,
              appGalleryAppId: 'C999999',
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final config = container.read(storeConfigProvider);
      expect(config.isAppGallery, isTrue);
      expect(config.billingEnabled, isTrue);
      expect(config.enableCloudFunctions, isTrue);
      expect(config.appGalleryAppId, 'C999999');
      expect(config.iconSkinsSupported, isFalse);
      expect(config.adsSupported, isFalse);
    });

    test('billingAdapterProvider возвращает null для appGallery', () {
      final container = ProviderContainer(
        overrides: [
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'appgallery'),
          ),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(billingAdapterProvider), isNull);
    });
  });

  group('PaywallScreen с storeConfigProvider', () {
    Widget buildPaywall(StoreConfig config) {
      return ProviderScope(
        overrides: [
          storeConfigProvider.overrideWithValue(config),
        ],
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
      );
    }

    testWidgets('подставляет имя Google Play и показывает пункт без рекламы', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildPaywall(const StoreConfig(channel: 'google_play')),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Отмена в любой момент в Google Play.'),
        findsOneWidget,
      );
      expect(find.text('Никакой рекламы'), findsOneWidget);
    });

    testWidgets('подставляет имя RuStore и скрывает пункт без рекламы', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildPaywall(const StoreConfig(channel: 'rustore')),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Отмена в любой момент в RuStore.'),
        findsOneWidget,
      );
      expect(find.text('Никакой рекламы'), findsNothing);
    });
  });
}
