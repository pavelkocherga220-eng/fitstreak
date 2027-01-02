import 'package:fitstreak/config/legal_config.dart';
import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/profile_screen.dart';
import 'package:fitstreak/services/review_service.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mocktail/mocktail.dart';

class _MockBox extends Mock implements Box<dynamic> {}

class _FakeStreakNotifier extends StreakNotifier {
  @override
  StreakState build() => const StreakState();

  @override
  Future<void> get ready async {}

  @override
  Future<void> saveAll({bool cloud = true}) async {}
}

_MockBox _createInMemoryPrefsBox() {
  final store = <dynamic, dynamic>{};
  final box = _MockBox();
  when(() => box.get(any(), defaultValue: any(named: 'defaultValue')))
      .thenAnswer((inv) {
    final key = inv.positionalArguments.first;
    final defaultValue = inv.namedArguments[#defaultValue];
    return store.containsKey(key) ? store[key] : defaultValue;
  });
  when(() => box.put(any(), any())).thenAnswer((inv) async {
    store[inv.positionalArguments[0]] = inv.positionalArguments[1];
  });
  return box;
}

void main() {
  group('ReviewService', () {
    test('запрашивает оценку только начиная с 3-й тренировки и ровно один раз', () {
      expect(
        ReviewService.shouldRequestReview(
          totalWorkouts: 2,
          alreadyRequested: false,
        ),
        isFalse,
      );
      expect(
        ReviewService.shouldRequestReview(
          totalWorkouts: 3,
          alreadyRequested: false,
        ),
        isTrue,
      );
      expect(
        ReviewService.shouldRequestReview(
          totalWorkouts: 10,
          alreadyRequested: true,
        ),
        isFalse,
      );
    });

    test('маршрутизирует URI оценки по Стор-флавору', () {
      const rustore = StoreConfig(channel: 'rustore');
      final ruUris = ReviewService.storeReviewUris(rustore);
      expect(ruUris.first.scheme, 'rustore');
      expect(ruUris.last.toString(),
          'https://www.rustore.ru/catalog/app/com.fitstreak.app');
      expect(ReviewService.usesSoftDialog(rustore), isTrue);

      const appGalleryWithId = StoreConfig(
        channel: 'appgallery',
        appGalleryAppId: 'C123456789',
      );
      final agUris = ReviewService.storeReviewUris(appGalleryWithId);
      expect(agUris.first.toString(), 'appmarket://details?id=C123456789');
      expect(agUris.last.toString(),
          'https://appgallery.huawei.com/app/C123456789');
      expect(ReviewService.usesSoftDialog(appGalleryWithId), isTrue);

      const appGalleryNoId = StoreConfig(channel: 'appgallery');
      final agFallback = ReviewService.storeReviewUris(appGalleryNoId);
      expect(agFallback.first.toString(),
          'appmarket://details?id=com.fitstreak.app');
      expect(agFallback.last.toString(),
          'https://appgallery.huawei.com/search/FitStreak');

      const play = StoreConfig(channel: 'google_play');
      expect(ReviewService.usesSoftDialog(play), isFalse);
      expect(ReviewService.storeReviewUris(play).first.toString(),
          contains('play.google.com'));
    });

    test('openManualReview перебирает fallback URI для rustore и appGallery',
        () async {
      final tried = <Uri>[];
      final ok = await ReviewService.openManualReview(
        storeConfig: const StoreConfig(
          channel: 'appgallery',
          appGalleryAppId: 'C999',
        ),
        launcher: (uri) async {
          tried.add(uri);
          return uri.scheme == 'https';
        },
      );

      expect(ok, isTrue);
      expect(tried, [
        Uri.parse('appmarket://details?id=C999'),
        Uri.parse('https://appgallery.huawei.com/app/C999'),
      ]);
    });

    test('openManualReview для googlePlay использует openStoreListing', () async {
      var listingOpened = false;
      final ok = await ReviewService.openManualReview(
        storeConfig: const StoreConfig(channel: 'google_play'),
        openGooglePlayListing: () async {
          listingOpened = true;
        },
      );

      expect(ok, isTrue);
      expect(listingOpened, isTrue);
    });
  });

  group('ReviewService soft dialog & ProfileScreen button', () {
    setUp(() {
      final prefs = _createInMemoryPrefsBox();
      ReviewService.openPrefsBoxOverride = () async => prefs;
    });

    tearDown(() {
      ReviewService.openPrefsBoxOverride = null;
    });

    test('maybeRequestReview при < 3 тренировок не открывает Hive prefs box',
        () async {
      var opened = false;
      ReviewService.openPrefsBoxOverride = () async {
        opened = true;
        return _createInMemoryPrefsBox();
      };
      await ReviewService.maybeRequestReview(
        2,
        storeConfig: const StoreConfig(channel: 'rustore'),
      );
      expect(opened, isFalse);
    });

    test('maybeRequestReview для googlePlay вызывает in_app_review ровно один раз',
        () async {
      var requestedCount = 0;
      await ReviewService.maybeRequestReview(
        3,
        storeConfig: const StoreConfig(channel: 'google_play'),
        isInAppReviewAvailable: () async => true,
        requestInAppReview: () async {
          requestedCount++;
        },
      );
      await ReviewService.maybeRequestReview(
        4,
        storeConfig: const StoreConfig(channel: 'google_play'),
        isInAppReviewAvailable: () async => true,
        requestInAppReview: () async {
          requestedCount++;
        },
      );
      expect(requestedCount, 1);
    });

    testWidgets(
      'maybeRequestReview для rustore ставит мягкий диалог, который открывает ссылку RuStore',
      (tester) async {
        final launched = <Uri>[];
        await ReviewService.maybeRequestReview(
          3,
          storeConfig: const StoreConfig(channel: 'rustore'),
        );

        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('ru'),
            supportedLocales: const [Locale('ru'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: AppTheme.dark(),
            home: Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => ReviewService.maybeShowPendingSoftReview(
                    ctx,
                    storeConfig: const StoreConfig(channel: 'rustore'),
                    launcher: (uri) async {
                      launched.add(uri);
                      return true;
                    },
                  ),
                  child: const Text('Check'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Check'));
        await tester.pumpAndSettle();

        expect(find.text('Нравится FitStreak?'), findsOneWidget);
        await tester.tap(find.text('Оценить'));
        await tester.pumpAndSettle();

        expect(launched, [
          Uri.parse('rustore://apps.rustore.ru/app/com.fitstreak.app'),
        ]);

        // Повторный вызов больше не показывает диалог.
        await tester.tap(find.text('Check'));
        await tester.pumpAndSettle();
        expect(find.text('Нравится FitStreak?'), findsNothing);
      },
    );

    testWidgets('ProfileScreen содержит кнопку «Оценить приложение»',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            streakProvider.overrideWith(_FakeStreakNotifier.new),
            storeConfigProvider.overrideWithValue(
              const StoreConfig(channel: 'rustore'),
            ),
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
            home: ProfileScreen(
              primaryColor: AppColors.primary,
              secondaryColor: AppColors.success,
              onExport: () {},
              onImport: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Оценить приложение'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Оценить приложение'), findsOneWidget);
    });
  });

  group('LegalConfig.bugReportUri', () {
    test('формирует корректную mailto-ссылку с версией приложения', () {
      final uri = LegalConfig.bugReportUri;
      expect(uri.scheme, 'mailto');
      expect(uri.path, LegalConfig.supportEmail);
      expect(uri.queryParameters['subject'], contains(LegalConfig.appVersion));
    });
  });
}
