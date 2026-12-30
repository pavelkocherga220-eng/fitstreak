import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitstreak/logic/league_engine.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/auth_provider.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/league_screen.dart';
import 'package:fitstreak/services/auth_service.dart';
import 'package:fitstreak/services/league_data_source.dart';
import 'package:fitstreak/services/ugc_moderation_service.dart';
import 'package:fitstreak/theme/app_theme.dart';

class _TestStreakNotifier extends StreakNotifier {
  final StreakState _initial;
  int markSeenCalls = 0;

  _TestStreakNotifier(this._initial);

  @override
  StreakState build() => _initial;

  @override
  Future<void> saveAll({bool cloud = true}) async {}

  @override
  Future<void> markLeagueSummarySeen() async {
    markSeenCalls++;
    final summary = state.lastLeagueSummary;
    if (summary == null) return;
    state = state.copyWith(seenLeagueSummaryWeek: summary.effectiveKey);
  }

  @override
  Future<LeagueSeasonSummary?> settlePendingLeagueSeason({
    List<LeagueMember> finishedSeasonMembers = const [],
    String? userUid,
    bool useCloudFunctions = false,
  }) async {
    return null;
  }
}

class _FakeLeagueDataSource implements LeagueDataSource {
  int watchCalls = 0;
  bool failNext = false;
  Object? nextError;
  List<LeagueMember> members;

  _FakeLeagueDataSource(this.members);

  @override
  Stream<List<LeagueMember>> watchDivision({
    required String division,
    required String seasonWeek,
  }) {
    watchCalls++;
    if (failNext || nextError != null) {
      final err = nextError ?? Exception('Network down');
      failNext = false;
      nextError = null;
      return Stream<List<LeagueMember>>.error(err);
    }
    return Stream<List<LeagueMember>>.value(members);
  }

  @override
  Future<List<LeagueMember>> fetchDivision({
    required String division,
    required String seasonWeek,
  }) async {
    return members;
  }
}

class _InMemoryUgcModerationNotifier extends UgcModerationNotifier {
  _InMemoryUgcModerationNotifier() : super(persistToPrefs: false);
}

const _signedInUser = AuthUserInfo(
  uid: 'me_uid',
  email: 'hero@fitstreak.app',
  isAnonymous: false,
);

Widget _buildLeagueApp({
  required StreakState state,
  required _FakeLeagueDataSource dataSource,
  Future<bool> Function(Uri)? urlLauncher,
  ThemeData? theme,
  double textScale = 1.0,
  _TestStreakNotifier? notifier,
}) {
  final streakNotifier = notifier ?? _TestStreakNotifier(state);
  return ProviderScope(
    overrides: [
      streakProvider.overrideWith(() => streakNotifier),
      authUserStreamProvider.overrideWith(
        (ref) => Stream<AuthUserInfo?>.value(_signedInUser),
      ),
      leagueDataSourceProvider.overrideWithValue(dataSource),
      ugcModerationProvider.overrideWith(
        (ref) => _InMemoryUgcModerationNotifier(),
      ),
      if (urlLauncher != null)
        externalUrlLauncherProvider.overrideWithValue(urlLauncher),
    ],
    child: MaterialApp(
      locale: const Locale('ru'),
      supportedLocales: const [Locale('ru'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: theme ?? AppTheme.dark(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: const LeagueScreen(
        primaryColor: AppColors.primary,
        secondaryColor: AppColors.success,
      ),
    ),
  );
}

void main() {
  final realMembers = [
    const LeagueMember(
      uid: 'real_top_1',
      userName: 'Ольга Лидер',
      weeklyXp: 1500,
    ),
    const LeagueMember(
      uid: 'real_2',
      userName: 'Борис Второй',
      weeklyXp: 1300,
    ),
  ];

  testWidgets('renders 30-seat room with toggleable olympic podium and SVG shields', (tester) async {
    final ds = _FakeLeagueDataSource(realMembers);
    await tester.pumpWidget(
      _buildLeagueApp(
        state: const StreakState(
          leagueDivision: 'gold',
          seasonWeek: '2026-12-07',
          weeklyXp: 250,
          userName: 'Герой',
        ),
        dataSource: ds,
      ),
    );
    await tester.pumpAndSettle();

    // Podium is visible by default with Top-3 toggle button
    expect(find.byKey(const Key('league_podium')), findsOneWidget);
    expect(find.text('Ольга Лидер'), findsOneWidget);

    // Toggle podium off to flat list
    await tester.tap(find.byKey(const Key('league_podium_toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('league_podium')), findsNothing);
    expect(find.text('Ольга Лидер'), findsOneWidget);

    // Toggle podium back on
    await tester.tap(find.byKey(const Key('league_podium_toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('league_podium')), findsOneWidget);
  });

  testWidgets('network error displays retry button and recovers on tap', (tester) async {
    final ds = _FakeLeagueDataSource(realMembers)..failNext = true;
    await tester.pumpWidget(
      _buildLeagueApp(
        state: const StreakState(
          leagueDivision: 'silver',
          seasonWeek: '2026-12-07',
          weeklyXp: 120,
        ),
        dataSource: ds,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Проверьте подключение к интернету'), findsOneWidget);
    expect(find.text('Повторить'), findsOneWidget);
    expect(ds.watchCalls, 1);

    await tester.tap(find.text('Повторить'));
    await tester.pumpAndSettle();

    expect(ds.watchCalls, 2);
    expect(find.text('Повторить'), findsNothing);
    expect(find.text('Ольга Лидер'), findsOneWidget);
  });

  testWidgets('failed-precondition shows server updating message and code', (tester) async {
    final ds = _FakeLeagueDataSource(realMembers)
      ..nextError = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'failed-precondition',
        message: 'The query requires an index.',
      );
    await tester.pumpWidget(
      _buildLeagueApp(
        state: const StreakState(
          leagueDivision: 'silver',
          seasonWeek: '2026-12-07',
          weeklyXp: 120,
        ),
        dataSource: ds,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Лига обновляется на сервере'), findsOneWidget);
    expect(find.text('Код: failed-precondition'), findsOneWidget);
    expect(find.textContaining('Проверьте подключение к интернету'), findsNothing);
    expect(find.text('Повторить'), findsOneWidget);

    await tester.tap(find.text('Повторить'));
    await tester.pumpAndSettle();

    expect(ds.watchCalls, 2);
    expect(find.text('Ольга Лидер'), findsOneWidget);
  });

  testWidgets('permission-denied shows access error message and code', (tester) async {
    final ds = _FakeLeagueDataSource(realMembers)
      ..nextError = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'Missing or insufficient permissions.',
      );
    await tester.pumpWidget(
      _buildLeagueApp(
        state: const StreakState(
          leagueDivision: 'silver',
          seasonWeek: '2026-12-07',
          weeklyXp: 120,
        ),
        dataSource: ds,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Нет доступа к таблице лиги'), findsOneWidget);
    expect(find.text('Код: permission-denied'), findsOneWidget);
    expect(find.textContaining('Проверьте подключение к интернету'), findsNothing);
    expect(find.text('Повторить'), findsOneWidget);
  });

  testWidgets('unavailable FirebaseException keeps internet message with code', (tester) async {
    final ds = _FakeLeagueDataSource(realMembers)
      ..nextError = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unavailable',
        message: 'Service unavailable.',
      );
    await tester.pumpWidget(
      _buildLeagueApp(
        state: const StreakState(
          leagueDivision: 'silver',
          seasonWeek: '2026-12-07',
          weeklyXp: 120,
        ),
        dataSource: ds,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Проверьте подключение к интернету'), findsOneWidget);
    expect(find.text('Код: unavailable'), findsOneWidget);
    expect(find.text('Повторить'), findsOneWidget);
  });

  testWidgets('UGC moderation menu hides photo, hides name to Участник, and handles mailto + fallback', (tester) async {
    final launchedUris = <Uri>[];
    var launcherResult = true;
    final ds = _FakeLeagueDataSource(realMembers);

    await tester.pumpWidget(
      _buildLeagueApp(
        state: const StreakState(
          leagueDivision: 'gold',
          seasonWeek: '2026-12-07',
          weeklyXp: 250,
          userName: 'Герой',
        ),
        dataSource: ds,
        urlLauncher: (uri) async {
          launchedUris.add(uri);
          return launcherResult;
        },
      ),
    );
    await tester.pumpAndSettle();

    // Tap real participant on podium
    await tester.tap(find.text('Ольга Лидер'));
    await tester.pumpAndSettle();

    expect(find.text('Скрыть фото'), findsOneWidget);
    expect(find.text('Скрыть имя'), findsOneWidget);
    expect(find.text('Пожаловаться'), findsOneWidget);

    // Hide photo
    await tester.tap(find.text('Скрыть фото'));
    await tester.pumpAndSettle();

    // Re-open sheet: button should now read "Показать фото"
    await tester.tap(find.text('Ольга Лидер'));
    await tester.pumpAndSettle();
    expect(find.text('Показать фото'), findsOneWidget);

    // Hide name -> replaced locally with "Участник"
    await tester.tap(find.text('Скрыть имя'));
    await tester.pumpAndSettle();
    expect(find.text('Ольга Лидер'), findsNothing);
    expect(find.text('Участник'), findsWidgets);

    // Report via mailto (success case) — uses original name & uid
    await tester.tap(find.text('Участник').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Пожаловаться'));
    await tester.pumpAndSettle();

    expect(launchedUris.length, 1);
    expect(launchedUris.first.scheme, 'mailto');
    expect(launchedUris.first.path, 'pavelkocherga220@gmail.com');
    expect(launchedUris.first.queryParameters['body'], contains('real_top_1'));
    expect(launchedUris.first.queryParameters['body'], contains('Ольга Лидер'));
    expect(launchedUris.first.queryParameters['body'], contains('gold'));
    expect(launchedUris.first.queryParameters['body'], contains('2026-12-07'));

    // Report fallback when mail client is unavailable
    launcherResult = false;
    await tester.tap(find.text('Участник').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Пожаловаться'));
    await tester.pumpAndSettle();

    expect(find.textContaining('pavelkocherga220@gmail.com'), findsOneWidget);
    expect(find.text('Скопировать email'), findsOneWidget);
    expect(find.text('Скопировать текст'), findsOneWidget);
  });

  testWidgets('tapping a bot competitor also opens identical UGC moderation sheet', (tester) async {
    final launchedUris = <Uri>[];
    final ds = _FakeLeagueDataSource(const []);
    final bots = generateDivisionBots(
      division: 'gold',
      seasonWeek: '2026-12-07',
      count: 29,
      nowUtc: DateTime.now().toUtc(),
      referenceUserWeeklyXp: 250,
    );
    bots.sort((a, b) {
      final c = b.weeklyXp.compareTo(a.weeklyXp);
      return c != 0 ? c : a.uid.compareTo(b.uid);
    });
    final topBot = bots.first;

    await tester.pumpWidget(
      _buildLeagueApp(
        state: const StreakState(
          leagueDivision: 'gold',
          seasonWeek: '2026-12-07',
          weeklyXp: 250,
          userName: 'Герой',
        ),
        dataSource: ds,
        urlLauncher: (uri) async {
          launchedUris.add(uri);
          return true;
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text(topBot.userName));
    await tester.pumpAndSettle();

    expect(find.text('Скрыть фото'), findsOneWidget);
    expect(find.text('Скрыть имя'), findsOneWidget);
    expect(find.text('Пожаловаться'), findsOneWidget);

    await tester.tap(find.text('Пожаловаться'));
    await tester.pumpAndSettle();

    expect(launchedUris.length, 1);
    expect(launchedUris.first.path, 'pavelkocherga220@gmail.com');
    expect(launchedUris.first.queryParameters['body'], contains(topBot.uid));
  });

  testWidgets('weekly results banner opens summary sheet and clears unread badge', (tester) async {
    final ds = _FakeLeagueDataSource(realMembers);
    final summary = LeagueSeasonSummary(
      seasonWeek: '2026-12-07',
      previousDivision: 'silver',
      newDivision: 'gold',
      rank: 2,
      weeklyXp: 640,
      outcome: 'promoted',
      rewardCrystals: 60,
      processedAt: DateTime.utc(2026, 12, 14, 0, 5),
    );
    final state = StreakState(
      leagueDivision: 'gold',
      seasonWeek: '2026-12-14',
      processedSeasonWeek: '2026-12-07',
      lastLeagueSummary: summary,
      weeklyXp: 80,
    );
    final notifier = _TestStreakNotifier(state);

    await tester.pumpWidget(
      _buildLeagueApp(state: state, dataSource: ds, notifier: notifier),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('league_results_banner')), findsOneWidget);
    await tester.tap(find.byKey(const Key('league_results_banner')));
    await tester.pumpAndSettle();

    expect(find.text('+60'), findsWidgets);
    expect(find.text('Продолжить'), findsOneWidget);

    await tester.tap(find.text('Продолжить'));
    await tester.pumpAndSettle();

    expect(notifier.markSeenCalls, 1);
    expect(find.byKey(const Key('league_results_banner')), findsNothing);
  });

  testWidgets('light mode at 360x800 with 1.3x text scale has no overflow', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final ds = _FakeLeagueDataSource(realMembers);
    await tester.pumpWidget(
      _buildLeagueApp(
        state: const StreakState(
          leagueDivision: 'sapphire',
          seasonWeek: '2026-12-07',
          weeklyXp: 300,
          streakCount: 12,
        ),
        dataSource: ds,
        theme: AppTheme.light(),
        textScale: 1.3,
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
