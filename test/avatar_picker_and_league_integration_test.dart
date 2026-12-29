import 'dart:convert';
import 'dart:typed_data';

import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/logic/league_engine.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/auth_provider.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/avatar_picker_sheet.dart';
import 'package:fitstreak/screens/league_screen.dart';
import 'package:fitstreak/screens/profile_screen.dart';
import 'package:fitstreak/services/auth_service.dart';
import 'package:fitstreak/services/avatar_processor.dart';
import 'package:fitstreak/services/avatar_service.dart';
import 'package:fitstreak/services/league_data_source.dart';
import 'package:fitstreak/services/ugc_moderation_service.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

// 1x1 valid transparent PNG
final Uint8List _validPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

class _FakeBox implements Box<dynamic> {
  final Map<dynamic, dynamic> _data = {};

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      _data.containsKey(key) ? _data[key] : defaultValue;

  @override
  Future<void> put(dynamic key, dynamic value) async {
    _data[key] = value;
  }

  @override
  Future<void> delete(dynamic key) async {
    _data.remove(key);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLeagueDataSource implements LeagueDataSource {
  final List<LeagueMember> members;
  _FakeLeagueDataSource(this.members);

  @override
  Stream<List<LeagueMember>> watchDivision({
    required String division,
    required String seasonWeek,
  }) =>
      Stream<List<LeagueMember>>.value(members);

  @override
  Future<List<LeagueMember>> fetchDivision({
    required String division,
    required String seasonWeek,
  }) async =>
      members;
}

class _InMemoryUgcModerationNotifier extends UgcModerationNotifier {
  _InMemoryUgcModerationNotifier() : super(persistToPrefs: false);
}

class _TestStreakNotifier extends StreakNotifier {
  final StreakState _initial;
  _TestStreakNotifier(this._initial);

  @override
  StreakState build() => _initial;

  @override
  Future<void> saveAll({bool cloud = true}) async {}

  @override
  Future<LeagueSeasonSummary?> settlePendingLeagueSeason({
    List<LeagueMember> finishedSeasonMembers = const [],
    String? userUid,
    bool useCloudFunctions = false,
  }) async =>
      null;
}

class _FakeAvatarCloudSync implements AvatarCloudSync {
  final List<AvatarRecord> pushes = [];

  @override
  Future<void> pushAvatar({
    required String uid,
    required AvatarRecord record,
  }) async {
    pushes.add(record);
  }

  @override
  Future<AvatarRecord?> fetchAvatar(String uid) async => null;
}

void main() {
  const googleUser = AuthUserInfo(
    uid: 'google_u1',
    email: 'user@gmail.com',
    displayName: 'Иван Петров',
    photoUrl: 'https://lh3.googleusercontent.com/avatar.jpg',
    isAnonymous: false,
    providerIds: ['google.com'],
  );

  testWidgets('AvatarPickerSheet shows Google photo import only in googlePlay and supports reset tombstone', (tester) async {
    final fakeBox = _FakeBox();
    final cloud = _FakeAvatarCloudSync();
    final cache = AvatarLruCache();
    final b64 = base64Encode(_validPng);
    final t1 = DateTime.utc(2026, 12, 29, 9, 0);
    final t2 = DateTime.utc(2026, 12, 29, 9, 5);
    await fakeBox.put(
      kUserAvatarStorageKey,
      AvatarRecord(base64: b64, mime: kAvatarMimePng, updatedAt: t1).toJson(),
    );

    Widget buildSheet(StoreConfig storeConfig, AvatarNotifier avatarNotifier) {
      return ProviderScope(
        overrides: [
          storeConfigProvider.overrideWithValue(storeConfig),
          authUserStreamProvider.overrideWith(
            (ref) => Stream<AuthUserInfo?>.value(googleUser),
          ),
          streakProvider.overrideWith(
            () => _TestStreakNotifier(const StreakState(userName: 'Иван')),
          ),
          userAvatarProvider.overrideWith((ref) => avatarNotifier),
          avatarLruCacheProvider.overrideWithValue(cache),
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
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => ElevatedButton(
                onPressed: () => showAvatarPickerSheet(context, ref),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
    }

    // 1. In ruStore: Google import button MUST be hidden
    final ruNotifier = AvatarNotifier(
      openSecureBox: () async => fakeBox,
      cloudSync: cloud,
      cache: cache,
      nowUtc: () => t2,
    );
    await tester.pumpWidget(
      buildSheet(
        const StoreConfig(channel: 'rustore', billingEnabled: false),
        ruNotifier,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('import_google_photo_btn')), findsNothing);
    expect(find.byKey(const Key('reset_avatar_photo_btn')), findsOneWidget);
    Navigator.of(tester.element(find.byKey(const Key('reset_avatar_photo_btn')))).pop();
    await tester.pumpAndSettle();

    // 2. In googlePlay: Google import button IS visible; tapping reset writes tombstone
    final gpNotifier = AvatarNotifier(
      openSecureBox: () async => fakeBox,
      cloudSync: cloud,
      cache: cache,
      nowUtc: () => t2,
    );
    await tester.pumpWidget(
      buildSheet(
        const StoreConfig(channel: 'google_play', billingEnabled: false),
        gpNotifier,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('import_google_photo_btn')), findsOneWidget);
    expect(find.byKey(const Key('reset_avatar_photo_btn')), findsOneWidget);

    await tester.tap(find.byKey(const Key('reset_avatar_photo_btn')));
    await tester.pumpAndSettle();

    expect(cloud.pushes, isNotEmpty);
    expect(cloud.pushes.last.isTombstone, isTrue);
    expect(cloud.pushes.last.updatedAt, t2);
  });

  testWidgets('LeagueScreen renders member inline avatar photo and hides it via UGC moderation', (tester) async {
    final fakeBox = _FakeBox();
    final b64 = base64Encode(_validPng);
    final updatedAt = DateTime.utc(2026, 12, 29, 10, 0);
    final ds = _FakeLeagueDataSource([
      LeagueMember(
        uid: 'photo_leader',
        userName: 'Ольга Фото',
        weeklyXp: 2500,
        avatarB64: b64,
        avatarMime: kAvatarMimePng,
        avatarUpdatedAt: updatedAt,
      ),
    ]);
    final avatarNotifier = AvatarNotifier(
      openSecureBox: () async => fakeBox,
      cloudSync: _FakeAvatarCloudSync(),
      cache: AvatarLruCache(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          streakProvider.overrideWith(
            () => _TestStreakNotifier(
              const StreakState(
                leagueDivision: 'gold',
                seasonWeek: '2026-12-07',
                weeklyXp: 100,
                userName: 'Герой',
              ),
            ),
          ),
          authUserStreamProvider.overrideWith(
            (ref) => Stream<AuthUserInfo?>.value(googleUser),
          ),
          leagueDataSourceProvider.overrideWithValue(ds),
          ugcModerationProvider.overrideWith(
            (ref) => _InMemoryUgcModerationNotifier(),
          ),
          userAvatarProvider.overrideWith((ref) => avatarNotifier),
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
          home: const LeagueScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Valid member photo is rendered via Image.memory
    expect(find.byType(Image), findsOneWidget);

    // Open UGC sheet and hide photo
    await tester.tap(find.text('Ольга Фото'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Скрыть фото'));
    await tester.pumpAndSettle();

    // Image is gone immediately!
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('ProfileScreen account row uses unified UserAvatar and never NetworkImage(photoURL)', (tester) async {
    final fakeBox = _FakeBox();
    final avatarNotifier = AvatarNotifier(
      openSecureBox: () async => fakeBox,
      cloudSync: _FakeAvatarCloudSync(),
      cache: AvatarLruCache(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storeConfigProvider.overrideWithValue(
            const StoreConfig(
              channel: 'google_play',
              billingEnabled: false,
            ),
          ),
          streakProvider.overrideWith(
            () => _TestStreakNotifier(
              const StreakState(userName: 'Иван Петров'),
            ),
          ),
          authUserStreamProvider.overrideWith(
            (ref) => Stream<AuthUserInfo?>.value(googleUser),
          ),
          userAvatarProvider.overrideWith((ref) => avatarNotifier),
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
            onTheme: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Scroll down to account section
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();

    // No NetworkImage anywhere in ProfileScreen!
    final images = tester.widgetList<Image>(find.byType(Image));
    for (final img in images) {
      expect(img.image, isNot(isA<NetworkImage>()));
    }
    final avatars = tester.widgetList<CircleAvatar>(find.byType(CircleAvatar));
    for (final av in avatars) {
      expect(av.backgroundImage, isNot(isA<NetworkImage>()));
    }
  });
}
