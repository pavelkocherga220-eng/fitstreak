import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final emojiRe = RegExp(
    r'[\u2600-\u27BF\uFE0F\u200D\u23E9-\u23FA\u2B50\u2B55\u25AA-\u25FE'
    r'\u203C\u2049\u2139]|\uD83C[\uDC00-\uDFFF]|\uD83D[\uDC00-\uDFFF]'
    r'|\uD83E[\uDC00-\uDFFF]',
  );

  group('Bilingual 152-FZ legal docs & landing v2.0', () {
    const legalPairs = [
      ('docs/privacy-policy.html', 'docs/privacy-policy-en.html'),
      ('docs/terms-of-use.html', 'docs/terms-of-use-en.html'),
      ('docs/delete-account.html', 'docs/delete-account-en.html'),
    ];

    test('all RU/EN legal pages exist, use new email and cross-link', () {
      for (final (ruPath, enPath) in legalPairs) {
        final ruFile = File(ruPath);
        final enFile = File(enPath);
        expect(ruFile.existsSync(), isTrue, reason: 'Missing $ruPath');
        expect(enFile.existsSync(), isTrue, reason: 'Missing $enPath');

        final ru = ruFile.readAsStringSync();
        final en = enFile.readAsStringSync();

        expect(ru, contains('pavelkocherga220@gmail.com'));
        expect(en, contains('pavelkocherga220@gmail.com'));
        expect(ru, isNot(contains('support@fitstreak.app')));
        expect(en, isNot(contains('support@fitstreak.app')));
        expect(ru, contains(enPath.replaceFirst('docs/', '')));
        expect(en, contains(ruPath.replaceFirst('docs/', '')));
        expect(emojiRe.hasMatch(ru), isFalse, reason: 'Emoji in $ruPath');
        expect(emojiRe.hasMatch(en), isFalse, reason: 'Emoji in $enPath');
      }
    });

    test('privacy policy covers 152-FZ, individual developer and UGC avatar',
        () {
      final ru = File('docs/privacy-policy.html').readAsStringSync();
      final en = File('docs/privacy-policy-en.html').readAsStringSync();

      expect(ru, contains('152-ФЗ'));
      expect(ru, contains('физическое лицо'));
      expect(ru, contains('EXIF'));
      expect(ru, contains('UGC'));

      expect(en, contains('152-FZ'));
      expect(en, contains('individual'));
      expect(en, contains('EXIF'));
      expect(en, contains('UGC'));
    });

    test('terms of use include 12+ and UGC rules', () {
      final ru = File('docs/terms-of-use.html').readAsStringSync();
      final en = File('docs/terms-of-use-en.html').readAsStringSync();

      expect(ru, contains('12+'));
      expect(ru, contains('UGC'));
      expect(en, contains('12+'));
      expect(en, contains('UGC'));
    });

    test('landing index.html targets v2.0 RuStore & AppGallery without broken v1 APK',
        () {
      final html = File('docs/index.html').readAsStringSync();
      expect(html, contains('v2.0'));
      expect(html, contains('10'));
      expect(html, contains('164'));
      expect(html, contains('83'));
      expect(html, contains('rustore.ru'));
      expect(html, contains('appgallery.huawei.com'));
      expect(html, isNot(contains('v1.0.0')));
      expect(emojiRe.hasMatch(html), isFalse);
    });
  });

  group('ASO package', () {
    test('RU and EN listings follow ADR-0009 restrictions', () {
      final ruFile = File('docs/aso/store-listing-ru.md');
      final enFile = File('docs/aso/store-listing-en.md');
      final shotsFile = File('docs/aso/screenshots-brief.md');

      expect(ruFile.existsSync(), isTrue);
      expect(enFile.existsSync(), isTrue);
      expect(shotsFile.existsSync(), isTrue);

      final ru = ruFile.readAsStringSync();
      final en = enFile.readAsStringSync();
      final shots = shotsFile.readAsStringSync();

      expect(ru, contains('FitStreak — тренировки дома'));
      expect(ru, contains('12+'));
      expect(ru.toLowerCase(), isNot(contains('duolingo')));
      expect(ru.toLowerCase(), isNot(contains('fitstreak pro')));

      expect(en, contains('FitStreak: Home Workouts'));
      expect(en, contains('12+'));
      expect(en.toLowerCase(), isNot(contains('duolingo')));
      expect(en.toLowerCase(), isNot(contains('fitstreak pro')));

      expect(shots, contains('1080'));
      expect(shots, contains('1920'));
      expect(shots, contains('appGallery'));
      expect(shots, contains('6'));
    });
  });

  group('CI/CD workflows & emoji validator', () {
    test('tools/validate_no_emoji.dart exists', () {
      expect(File('tools/validate_no_emoji.dart').existsSync(), isTrue);
    });

    test('ci.yml includes required checks for all 3 flavors', () {
      final ci = File('.github/workflows/ci.yml').readAsStringSync();
      expect(ci, contains('flutter analyze'));
      expect(ci, contains('flutter test'));
      expect(ci, contains('validate_no_emoji.dart'));
      expect(ci, contains('validate.mjs'));
      expect(ci, contains('validate_manifest.dart'));
      expect(ci, contains('--expected-aliases=4'));
      expect(ci, contains('--expected-aliases=0'));
      expect(ci, contains('rustoreDebug'));
      expect(ci, contains('appGalleryDebug'));
      expect(ci, contains('googlePlayDebug'));
      expect(ci, contains('WidgetStateProjectionTest'));
      expect(ci, contains('npm run build'));
      expect(ci, contains('npm test'));
      expect(ci, contains('STORE_CHANNEL'));
      expect(ci, contains('BILLING_ENABLED'));
    });

    test('release.yml signs rustore/appGallery and conditionally builds googlePlay without API upload',
        () {
      final relFile = File('.github/workflows/release.yml');
      expect(relFile.existsSync(), isTrue);
      final rel = relFile.readAsStringSync();
      expect(rel, contains('workflow_dispatch'));
      expect(rel, contains('ANDROID_KEYSTORE_BASE64'));
      expect(rel, contains('ANDROID_KEY_PROPERTIES'));
      expect(rel, contains('GOOGLE_SERVICES_JSON_BASE64'));
      expect(rel, contains('rustore'));
      expect(rel, contains('appGallery'));
      expect(rel, contains('googlePlay'));
      expect(rel, contains('validate_manifest.dart'));
      expect(rel, contains('--release'));
      expect(rel, isNot(contains('RUSTORE_API_TOKEN')));
      expect(rel, isNot(contains('APPGALLERY_CLIENT_SECRET')));
    });
  });
}
