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

    test('принимает non-Play манифест с 4 разрешёнными AndroidX/WorkManager runtime-разрешениями', () {
      const mergedWithAndroidX = '''
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.VIBRATE"/>
    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>
    <uses-permission android:name="android.permission.WAKE_LOCK"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
    <uses-permission android:name="com.fitstreak.app.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION"/>
    <application android:name="android.app.Application">
        <activity android:name=".MainActivity" android:exported="true"/>
    </application>
</manifest>
''';
      for (final flavor in ['rustore', 'appGallery']) {
        final result = validateMergedManifest(
          mergedWithAndroidX,
          flavor: flavor,
        );
        expect(result.isValid, isTrue, reason: result.errors.join('\n'));
      }
    });

    test('явно отклоняет все запрещённые GMS/Ads/Billing/ExactAlarm разрешения в rustore и appGallery', () {
      const forbiddenPerms = [
        'com.google.android.gms.permission.AD_ID',
        'android.permission.ACCESS_ADSERVICES_AD_ID',
        'android.permission.ACCESS_ADSERVICES_ATTRIBUTION',
        'android.permission.ACCESS_ADSERVICES_TOPICS',
        'com.android.vending.BILLING',
        'com.google.android.finsky.permission.BIND_GET_INSTALL_REFERRER_SERVICE',
        'com.google.android.c2dm.permission.RECEIVE',
        'com.google.android.providers.gsf.permission.READ_GSERVICES',
        'android.permission.SCHEDULE_EXACT_ALARM',
        'android.permission.USE_EXACT_ALARM',
      ];
      final permLines = forbiddenPerms
          .map((p) => '    <uses-permission android:name="$p"/>')
          .join('\n');
      final dirtyManifest = '''
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.VIBRATE"/>
    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
$permLines
    <application/>
</manifest>
''';
      for (final flavor in ['rustore', 'appGallery']) {
        final result = validateMergedManifest(dirtyManifest, flavor: flavor);
        expect(result.isValid, isFalse);
        final combined = result.errors.join('\n');
        for (final perm in forbiddenPerms) {
          expect(
            combined,
            contains('Forbidden permission present: $perm'),
            reason: '$flavor must explicitly reject $perm',
          );
        }
        expect(
          combined,
          isNot(contains('Unexpected extra permissions')),
          reason: '$flavor should report forbidden permissions explicitly, not as generic extras',
        );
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
        <activity-alias android:name=".MainActivityAlias" android:enabled="true" android:targetActivity=".MainActivity"/>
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

      const strippedTransitivePerms = [
        'com.google.android.gms.permission.AD_ID',
        'android.permission.ACCESS_ADSERVICES_AD_ID',
        'android.permission.ACCESS_ADSERVICES_ATTRIBUTION',
        'android.permission.ACCESS_ADSERVICES_TOPICS',
        'com.android.vending.BILLING',
        'com.google.android.finsky.permission.BIND_GET_INSTALL_REFERRER_SERVICE',
        'com.google.android.c2dm.permission.RECEIVE',
        'com.google.android.providers.gsf.permission.READ_GSERVICES',
      ];
      const preservedRuntimePerms = [
        'android.permission.ACCESS_NETWORK_STATE',
        'android.permission.WAKE_LOCK',
        'android.permission.FOREGROUND_SERVICE',
        'com.fitstreak.app.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION',
      ];

      for (final flavor in ['rustore', 'appGallery']) {
        final xml = File('android/app/src/$flavor/AndroidManifest.xml').readAsStringSync();
        for (final perm in strippedTransitivePerms) {
          expect(
            hasRemovalDirective(xml, tag: 'uses-permission', name: perm),
            isTrue,
            reason: '$flavor missing $perm remove',
          );
        }
        for (final perm in preservedRuntimePerms) {
          expect(
            hasRemovalDirective(xml, tag: 'uses-permission', name: perm),
            isFalse,
            reason: '$flavor must not strip runtime permission $perm',
          );
        }
        expect(hasRemovalDirective(xml, tag: 'provider', name: 'com.google.android.gms.ads.MobileAdsInitProvider'), isTrue, reason: '$flavor missing MobileAdsInitProvider remove');
        expect(hasRemovalDirective(xml, tag: 'meta-data', name: 'com.google.android.gms.ads.APPLICATION_ID'), isTrue, reason: '$flavor missing APPLICATION_ID remove');
      }
    });

    test('отклоняет некорректное число включённых activity-alias и неверный targetActivity', () {
      const twoEnabled = '''
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.VIBRATE"/>
    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
    <application>
        <activity-alias android:name=".MainActivityClassic" android:enabled="true" android:targetActivity=".MainActivity"/>
        <activity-alias android:name=".MainActivityDarkAthlete" android:enabled="true" android:targetActivity=".OtherActivity"/>
    </application>
</manifest>
''';
      final res = validateMergedManifest(
        twoEnabled,
        flavor: 'rustore',
        expectedAliases: 2,
      );
      expect(res.isValid, isFalse);
      final combined = res.errors.join('\n');
      expect(combined, contains('exactly 1 enabled'));
      expect(combined, contains('targetActivity'));
    });

    test('реальные манифесты разделяют MAIN/LAUNCHER между appGallery и 8 алиасами iconSkins', () {
      final mainXml = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(mainXml, isNot(contains('android.intent.action.MAIN')));
      expect(mainXml, isNot(contains('android.intent.category.LAUNCHER')));
      expect(mainXml, isNot(contains('<activity-alias')));

      final appGalleryXml = File('android/app/src/appGallery/AndroidManifest.xml').readAsStringSync();
      expect(appGalleryXml, isNot(contains('<activity-alias')));
      expect(appGalleryXml, contains('android.intent.action.MAIN'));
      expect(appGalleryXml, contains('android.intent.category.LAUNCHER'));

      final iconSkinsXml = File('android/app/src/iconSkins/AndroidManifest.xml').readAsStringSync();
      expect(iconSkinsXml, contains('android:name=".FitStreakApplication"'));
      final res = validateMergedManifest(
        '''
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.VIBRATE"/>
    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
    <application>
      ${RegExp(r'<activity-alias[\s\S]*?</activity-alias>').allMatches(iconSkinsXml).map((m) => m.group(0)!).join('\n')}
    </application>
</manifest>
''',
        flavor: 'rustore',
        expectedAliases: 8,
      );
      expect(res.isValid, isTrue, reason: res.errors.join('\n'));
    });
  });
}
