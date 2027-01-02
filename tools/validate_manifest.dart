import 'dart:io';

/// Обязательные app-declared разрешения для non-GMS сборок (`rustore`, `appGallery`).
const Set<String> kRequiredNonPlayPermissions = {
  'android.permission.INTERNET',
  'android.permission.POST_NOTIFICATIONS',
  'android.permission.VIBRATE',
  'android.permission.RECEIVE_BOOT_COMPLETED',
};

/// Разрешённые runtime-разрешения платформы (AndroidX / WorkManager / Network),
/// которые допустимы в итоговом merged non-Play манифесте.
const Set<String> kAllowedAndroidXRuntimePermissions = {
  'android.permission.ACCESS_NETWORK_STATE',
  'android.permission.WAKE_LOCK',
  'android.permission.FOREGROUND_SERVICE',
  'com.fitstreak.app.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION',
};

/// Явно запрещённые разрешения для non-GMS сборок (`rustore`, `appGallery`).
const Set<String> kForbiddenNonPlayPermissions = {
  kAdIdPermission,
  'android.permission.ACCESS_ADSERVICES_AD_ID',
  'android.permission.ACCESS_ADSERVICES_ATTRIBUTION',
  'android.permission.ACCESS_ADSERVICES_TOPICS',
  'com.android.vending.BILLING',
  'com.google.android.finsky.permission.BIND_GET_INSTALL_REFERRER_SERVICE',
  'com.google.android.c2dm.permission.RECEIVE',
  'com.google.android.providers.gsf.permission.READ_GSERVICES',
  'android.permission.SCHEDULE_EXACT_ALARM',
  'android.permission.USE_EXACT_ALARM',
};

const String kAdIdPermission = 'com.google.android.gms.permission.AD_ID';
const String kMobileAdsInitProvider =
    'com.google.android.gms.ads.MobileAdsInitProvider';
const String kAdmobAppIdMeta = 'com.google.android.gms.ads.APPLICATION_ID';
const String kTestAdmobAppId = 'ca-app-pub-3940256099942544~3347511713';

class ManifestValidationResult {
  final List<String> errors;

  const ManifestValidationResult(this.errors);

  bool get isValid => errors.isEmpty;
}

class _XmlTag {
  final String name;
  final Map<String, String> attributes;

  const _XmlTag(this.name, this.attributes);

  bool get isRemoveDirective => attributes['tools:node'] == 'remove';
}

String _stripXmlComments(String xml) =>
    xml.replaceAll(RegExp(r'<!--[\s\S]*?-->'), '');

List<_XmlTag> _extractTags(String xml, String tagName) {
  final cleaned = _stripXmlComments(xml);
  final tagPattern = RegExp('<$tagName\\b([^>]*)>', multiLine: true);
  final attrPattern = RegExp(r'''([\w:.-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')''');
  final tags = <_XmlTag>[];

  for (final match in tagPattern.allMatches(cleaned)) {
    final rawAttrs = match.group(1) ?? '';
    final attrs = <String, String>{};
    for (final attr in attrPattern.allMatches(rawAttrs)) {
      final key = attr.group(1);
      final value = attr.group(2) ?? attr.group(3) ?? '';
      if (key != null) {
        attrs[key] = value;
      }
    }
    tags.add(_XmlTag(tagName, attrs));
  }
  return tags;
}

/// Проверяет, что исходный flavor-манифест явно содержит `tools:node="remove"`
/// для указанного элемента и `android:name`.
bool hasRemovalDirective(
  String xml, {
  required String tag,
  required String name,
}) {
  return _extractTags(xml, tag).any(
    (entry) => entry.isRemoveDirective && entry.attributes['android:name'] == name,
  );
}

/// Валидирует итоговый merged `AndroidManifest.xml` для указанного стор-флавора.
ManifestValidationResult validateMergedManifest(
  String xml, {
  required String flavor,
  bool isRelease = false,
  int? expectedAliases,
}) {
  final errors = <String>[];
  final normalizedFlavor = flavor.trim().toLowerCase();

  final permissions = _extractTags(xml, 'uses-permission')
      .where((t) => !t.isRemoveDirective)
      .map((t) => t.attributes['android:name'] ?? '')
      .where((name) => name.isNotEmpty)
      .toSet();
  final providers = _extractTags(xml, 'provider')
      .where((t) => !t.isRemoveDirective)
      .map((t) => t.attributes['android:name'] ?? '')
      .where((name) => name.isNotEmpty)
      .toSet();
  final metaData = _extractTags(xml, 'meta-data')
      .where((t) => !t.isRemoveDirective)
      .toList();
  final aliasTags = _extractTags(xml, 'activity-alias')
      .where((t) => !t.isRemoveDirective)
      .toList();
  final aliasCount = aliasTags.length;

  final isNonPlay = normalizedFlavor == 'rustore' || normalizedFlavor == 'appgallery';
  if (isNonPlay) {
    if (providers.contains(kMobileAdsInitProvider)) {
      errors.add('[$flavor] Forbidden provider present: $kMobileAdsInitProvider');
    }
    if (metaData.any((m) => m.attributes['android:name'] == kAdmobAppIdMeta)) {
      errors.add('[$flavor] Forbidden meta-data present: $kAdmobAppIdMeta');
    }
    for (final forbidden in kForbiddenNonPlayPermissions) {
      if (permissions.contains(forbidden)) {
        errors.add('[$flavor] Forbidden permission present: $forbidden');
      }
    }

    final allowed = {
      ...kRequiredNonPlayPermissions,
      ...kAllowedAndroidXRuntimePermissions,
    };
    final missing = kRequiredNonPlayPermissions.difference(permissions);
    final extra = permissions
        .difference(allowed)
        .difference(kForbiddenNonPlayPermissions);
    if (missing.isNotEmpty) {
      errors.add('[$flavor] Missing required permissions: ${missing.join(', ')}');
    }
    if (extra.isNotEmpty) {
      errors.add('[$flavor] Unexpected extra permissions: ${extra.join(', ')}');
    }
  } else if (normalizedFlavor == 'googleplay' || normalizedFlavor == 'google_play') {
    final admobMeta = metaData.where(
      (m) => m.attributes['android:name'] == kAdmobAppIdMeta,
    );
    if (admobMeta.isEmpty) {
      errors.add('[$flavor] Missing required meta-data: $kAdmobAppIdMeta');
    } else if (isRelease) {
      final value = (admobMeta.first.attributes['android:value'] ?? '').trim();
      if (value == kTestAdmobAppId) {
        errors.add('[$flavor] Forbidden test AdMob App ID in release manifest: $kTestAdmobAppId');
      }
    }
  } else {
    errors.add('Unknown flavor "$flavor". Expected rustore, appGallery, or googlePlay.');
  }

  if (expectedAliases != null) {
    if (aliasCount != expectedAliases) {
      errors.add(
        '[$flavor] Expected $expectedAliases <activity-alias> entries, found $aliasCount.',
      );
    }
    if (expectedAliases > 0 && aliasCount > 0) {
      final enabledAliases = aliasTags
          .where((t) => t.attributes['android:enabled'] == 'true')
          .toList();
      if (enabledAliases.length != 1) {
        errors.add(
          '[$flavor] Expected exactly 1 enabled <activity-alias>, found ${enabledAliases.length}.',
        );
      }
      for (final alias in aliasTags) {
        final target = alias.attributes['android:targetActivity'] ?? '';
        if (target != '.MainActivity' &&
            target != 'com.fitstreak.app.MainActivity') {
          errors.add(
            '[$flavor] <activity-alias android:name="${alias.attributes['android:name'] ?? ''}"> '
            'has invalid android:targetActivity "$target".',
          );
        }
      }
    }
  }

  return ManifestValidationResult(errors);
}

void main(List<String> args) {
  String? flavor;
  String? manifestPath;
  var isRelease = false;
  int? expectedAliases;

  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == '--flavor' && i + 1 < args.length) {
      flavor = args[++i];
    } else if (arg.startsWith('--flavor=')) {
      flavor = arg.substring('--flavor='.length);
    } else if (arg == '--manifest' && i + 1 < args.length) {
      manifestPath = args[++i];
    } else if (arg.startsWith('--manifest=')) {
      manifestPath = arg.substring('--manifest='.length);
    } else if (arg == '--release') {
      isRelease = true;
    } else if (arg.startsWith('--expected-aliases=')) {
      expectedAliases = int.tryParse(arg.substring('--expected-aliases='.length));
    } else if (arg == '--expected-aliases' && i + 1 < args.length) {
      expectedAliases = int.tryParse(args[++i]);
    }
  }

  if (flavor == null || manifestPath == null) {
    stderr.writeln(
      'Usage: dart run tools/validate_manifest.dart '
      '--flavor <rustore|appGallery|googlePlay> '
      '--manifest <path/to/AndroidManifest.xml> '
      '[--release] [--expected-aliases=<N>]',
    );
    exitCode = 2;
    return;
  }

  final file = File(manifestPath);
  if (!file.existsSync()) {
    stderr.writeln('Manifest file not found: $manifestPath');
    exitCode = 2;
    return;
  }

  final result = validateMergedManifest(
    file.readAsStringSync(),
    flavor: flavor,
    isRelease: isRelease,
    expectedAliases: expectedAliases,
  );

  if (!result.isValid) {
    for (final error in result.errors) {
      stderr.writeln('ERROR: $error');
    }
    exitCode = 1;
    return;
  }

  stdout.writeln(
    'OK: $manifestPath satisfies $flavor${isRelease ? ' (release)' : ''} manifest rules.',
  );
}
