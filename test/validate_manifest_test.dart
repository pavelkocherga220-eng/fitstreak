import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tools/validate_manifest.dart';

const String _cleanNonPlayManifest = '''
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.VIBRATE"/>
    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
    <application android:name="android.app.Application">
        <activity android:name=".MainActivity" android:exported="true"/>
    </application>
</manifest>
''';

void main() {
  group('validateMergedManifest', () {
    test('принимает чистый non-Play манифест для rustore и appGallery', () {
      for (final flavor in ['rustore', 'appGallery']) {
        final result = validateMergedManifest(
          _cleanNonPlayManifest,
          flavor: flavor,
        );
        expect(result.isValid, isTrue, reason: result.errors.join('\n'));
      }
    });

    test('отклоняет MobileAdsInitProvider, APPLICATION_ID и AD_ID в rustore/appGallery', () {
      const dirtyManifest = '''
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.VIBRATE"/>
    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
    <uses-permission android:name="com.google.android.gms.permission.AD_ID"/>
    <application>
        <provider
            android:name="com.google.android.gms.ads.MobileAdsInitProvider"
            android:authorities="com.fitstreak.app.mobileadsinitprovider"/>
        <meta-data
            android:name="com.google.android.gms.ads.APPLICATION_ID"
            android:value="ca-app-pub-1234567890123456~1234567890"/>
    </application>
</manifest>
''';
      for (final flavor in ['rustore', 'appGallery']) {
        final result = validateMergedManifest(dirtyManifest, flavor: flavor);
        expect(result.isValid, isFalse);
        expect(
          result.errors.join('\n'),
          allOf(
            contains('AD_ID'),
            contains('MobileAdsInitProvider'),
            contains('APPLICATION_ID'),
          ),
        );
      }
    });

    test('отклоняет лишние и недостающие разрешения в non-Play манифесте', () {
      const badPerms = '''
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.VIBRATE"/>
    <uses-permission android:name="android.permission.CAMERA"/>
    <application/>
</manifest>
''';
      final result = validateMergedManifest(badPerms, flavor: 'appGallery');
      expect(result.isValid, isFalse);
      expect(result.errors.join('\n'), contains('RECEIVE_BOOT_COMPLETED'));
      expect(result.errors.join('\n'), contains('CAMERA'));
    });

    test('проверяет googlePlay release на отсутствие тестового AdMob App ID', () {
      const testIdManifest = '''
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET"/>
    <application>
        <meta-data
            android:name="com.google.android.gms.ads.APPLICATION_ID"
            android:value="ca-app-pub-3940256099942544~3347511713"/>
    </application>
</manifest>
''';
      final debugRes = validateMergedManifest(
        testIdManifest,
        flavor: 'googlePlay',
        isRelease: false,
      );
      expect(debugRes.isValid, isTrue);

      final releaseRes = validateMergedManifest(
        testIdManifest,
        flavor: 'googlePlay',
        isRelease: true,
      );
      expect(releaseRes.isValid, isFalse);
      expect(releaseRes.errors.join('\n'), contains('test AdMob App ID'));
    });

    test('поддерживает проверку expectedAliases и игнорирует XML-комментарии', () {
      const manifestWithComment = '''
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <!-- com.google.android.gms.permission.AD_ID -->
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.VIBRATE"/>
    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
    <application>
        <activity-alias android:name=".MainActivityAlias"/>
    </application>
</manifest>
''';
      final resOk = validateMergedManifest(
        manifestWithComment,
        flavor: 'rustore',
        expectedAliases: 1,
      );
      expect(resOk.isValid, isTrue, reason: resOk.errors.join('\n'));

      final resBad = validateMergedManifest(
        manifestWithComment,
        flavor: 'appGallery',
        expectedAliases: 0,
      );
      expect(resBad.isValid, isFalse);
      expect(resBad.errors.join('\n'), contains('activity-alias'));
    });

    test('реальные source-манифесты rustore и appGallery явно удаляют GMS/AdMob, а main не содержит APPLICATION_ID', () {
      final mainXml = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(mainXml, isNot(contains('com.google.android.gms.ads.APPLICATION_ID')));

      final gpXml = File('android/app/src/googlePlay/AndroidManifest.xml').readAsStringSync();
      expect(gpXml, contains('com.google.android.gms.ads.APPLICATION_ID'));

      for (final flavor in ['rustore', 'appGallery']) {
        final xml = File('android/app/src/$flavor/AndroidManifest.xml').readAsStringSync();
        expect(hasRemovalDirective(xml, tag: 'uses-permission', name: 'com.google.android.gms.permission.AD_ID'), isTrue, reason: '$flavor missing AD_ID remove');
        expect(hasRemovalDirective(xml, tag: 'provider', name: 'com.google.android.gms.ads.MobileAdsInitProvider'), isTrue, reason: '$flavor missing MobileAdsInitProvider remove');
        expect(hasRemovalDirective(xml, tag: 'meta-data', name: 'com.google.android.gms.ads.APPLICATION_ID'), isTrue, reason: '$flavor missing APPLICATION_ID remove');
      }
    });
  });
}
