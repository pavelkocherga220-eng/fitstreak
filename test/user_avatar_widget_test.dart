import 'dart:convert';
import 'dart:typed_data';

import 'package:fitstreak/screens/avatar_crop_screen.dart';
import 'package:fitstreak/services/avatar_processor.dart';
import 'package:fitstreak/services/avatar_service.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:fitstreak/widgets/user_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// 1x1 valid transparent PNG (67 bytes)
final Uint8List _valid1x1Png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

Widget _wrap(Widget child, {AvatarLruCache? cache}) {
  return ProviderScope(
    overrides: [
      if (cache != null) avatarLruCacheProvider.overrideWithValue(cache),
    ],
    child: MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(body: Center(child: child)),
    ),
  );
}

void main() {
  group('UserAvatar widget', () {
    testWidgets('renders Image.memory for valid base64 photo and caches by uid + updatedAt', (tester) async {
      final cache = AvatarLruCache(maxEntries: 8);
      final updatedAt = DateTime.utc(2026, 12, 29, 10, 0);
      final b64 = base64Encode(_valid1x1Png);

      await tester.pumpWidget(
        _wrap(
          UserAvatar(
            uid: 'u1',
            displayName: 'Иван Петров',
            avatarB64: b64,
            avatarMime: kAvatarMimePng,
            avatarUpdatedAt: updatedAt,
            size: 48,
          ),
          cache: cache,
        ),
      );
      await tester.pump();

      expect(find.byType(Image), findsOneWidget);
      expect(cache.get('u1', updatedAt), equals(_valid1x1Png));
      expect(find.text('ИП'), findsNothing);
    });

    testWidgets('falls back to initials when base64 is invalid, wrong magic bytes, or oversized', (tester) async {
      final cache = AvatarLruCache(maxEntries: 8);

      // 1. Corrupt base64
      await tester.pumpWidget(
        _wrap(
          const UserAvatar(
            uid: 'bad1',
            displayName: 'Анна Ким',
            avatarB64: '!!!corrupt!!!',
            size: 48,
          ),
          cache: cache,
        ),
      );
      await tester.pump();
      expect(find.byType(Image), findsNothing);
      expect(find.text('АК'), findsOneWidget);

      // 2. Valid base64 of non-image bytes
      await tester.pumpWidget(
        _wrap(
          UserAvatar(
            uid: 'bad2',
            displayName: 'Анна Ким',
            avatarB64: base64Encode(utf8.encode('<svg>hack</svg>')),
            size: 48,
          ),
          cache: cache,
        ),
      );
      await tester.pump();
      expect(find.byType(Image), findsNothing);
      expect(find.text('АК'), findsOneWidget);

      // 3. Oversized (> 27 KB base64)
      final huge = List<int>.filled(kAvatarMaxBytes + 4096, 0x42);
      await tester.pumpWidget(
        _wrap(
          UserAvatar(
            uid: 'bad3',
            displayName: 'Анна Ким',
            avatarB64: base64Encode(huge),
            size: 48,
          ),
          cache: cache,
        ),
      );
      await tester.pump();
      expect(find.byType(Image), findsNothing);
      expect(find.text('АК'), findsOneWidget);
      expect(cache.length, 0);
    });

    testWidgets('hides photo and renders neutral icon when photoHidden is true (UGC moderation)', (tester) async {
      final cache = AvatarLruCache(maxEntries: 8);
      final b64 = base64Encode(_valid1x1Png);

      await tester.pumpWidget(
        _wrap(
          UserAvatar(
            uid: 'ugc_user',
            displayName: 'Ольга Лидер',
            avatarB64: b64,
            avatarMime: kAvatarMimePng,
            avatarUpdatedAt: DateTime.utc(2026, 12, 29, 10, 0),
            photoHidden: true,
            size: 48,
          ),
          cache: cache,
        ),
      );
      await tester.pump();

      expect(find.byType(Image), findsNothing);
      expect(find.byIcon(Icons.person_rounded), findsOneWidget);
      expect(find.text('ОЛ'), findsNothing);
      // Hidden photo must not even be decoded into cache.
      expect(cache.length, 0);
    });

    testWidgets('renders preset emblem when showPresetEmblem is true and no custom photo is set', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const UserAvatar(
            uid: 'me',
            displayName: 'Иван Петров',
            avatarIndex: 4, // shield_outlined emblem in kUserAvatarStyles
            showPresetEmblem: true,
            size: 64,
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(Image), findsNothing);
      expect(find.byIcon(Icons.shield_outlined), findsOneWidget);
    });
  });

  group('computeSquareCropRect', () {
    test('returns centered 1:1 square inside landscape image at identity transform', () {
      final rect = computeSquareCropRect(
        imageSize: const Size(800, 400),
        viewportSize: const Size(300, 300),
        matrix: Matrix4.identity(),
      );
      expect(rect.width, closeTo(rect.height, 0.5));
      expect(rect.width, closeTo(400, 0.5));
      expect(rect.left, closeTo(200, 0.5));
      expect(rect.top, closeTo(0, 0.5));
    });

    test('returns centered 1:1 square inside portrait image at identity transform', () {
      final rect = computeSquareCropRect(
        imageSize: const Size(400, 800),
        viewportSize: const Size(300, 300),
        matrix: Matrix4.identity(),
      );
      expect(rect.width, closeTo(rect.height, 0.5));
      expect(rect.width, closeTo(400, 0.5));
      expect(rect.left, closeTo(0, 0.5));
      expect(rect.top, closeTo(200, 0.5));
    });

    test('respects zoom scale and clamps crop rect inside image bounds', () {
      final zoomed = Matrix4.identity()
        ..translateByDouble(-150, -150, 0, 1)
        ..scaleByDouble(2.0, 2.0, 1.0, 1.0);
      final rect = computeSquareCropRect(
        imageSize: const Size(400, 400),
        viewportSize: const Size(300, 300),
        matrix: zoomed,
      );
      expect(rect.width, closeTo(200, 1.0));
      expect(rect.height, closeTo(200, 1.0));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(400));
      expect(rect.bottom, lessThanOrEqualTo(400));
    });
  });
}
