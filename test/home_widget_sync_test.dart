import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:fitstreak/logic/goal_logic.dart' as goal_logic;
import 'package:fitstreak/logic/streak_logic.dart' as streak_logic;
import 'package:fitstreak/models/daily_quest.dart';
import 'package:fitstreak/models/goal_config.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/workout_session.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/profile_screen.dart';
import 'package:fitstreak/services/home_widget_sync_service.dart';
import 'package:fitstreak/services/streak_repository.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _StubStreakNotifier extends StreakNotifier {
  final StreakState _initial;
  _StubStreakNotifier(this._initial);

  @override
  StreakState build() => _initial;
}

class _InMemoryRepo implements StreakRepository {
  Map<String, dynamic>? raw;
  dynamic backup;
  String? owner;
  String? proMonth;

  @override
  Future<void> clearAll({bool clearOwner = true}) async {
    raw = null;
    backup = null;
    if (clearOwner) owner = null;
  }

  @override
  Future<dynamic> readBackupState() async => backup;

  @override
  Future<String?> readLastOwner() async => owner;

  @override
  Future<String?> readProFreezesMonth() async => proMonth;

  @override
  Future<dynamic> readRawState() async => raw;

  @override
  Future<void> writeBackupState(dynamic data) async {
    backup = data;
  }

  @override
  Future<void> writeLastOwner(String uid) async {
    owner = uid;
  }

  @override
  Future<void> writePrevOwnerBackup([dynamic data]) async {
    backup = data ?? raw;
  }

  @override
  Future<void> writeProFreezesMonth(String monthKey) async {
    proMonth = monthKey;
  }

  @override
  Future<void> writeStateWithBackup(Map<String, dynamic> data) async {
    backup = raw == null ? null : Map<String, dynamic>.from(raw!);
    raw = Map<String, dynamic>.from(data);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('home_widget');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('widget_state_v2 JSON contract', () {
    test('serializes daily streak, week counts (capped to 8 weeks), and locale',
        () {
      // Tuesday, 2026-12-29 14:30
      final now = DateTime(2026, 12, 29, 14, 30);
      final sessions = <WorkoutSession>[
        // Current week (Mon 2026-12-28)
        WorkoutSession(
          date: DateTime(2026, 12, 28, 10, 0),
          type: 'Силовая',
          durationSeconds: 600,
        ),
        WorkoutSession(
          date: DateTime(2026, 12, 29, 8, 15),
          type: 'Кардио',
          durationSeconds: 900,
        ),
        // 10 distinct weeks back to verify 8-week cap
        for (var w = 1; w <= 10; w++)
          WorkoutSession(
            date: DateTime(2026, 12, 28).subtract(Duration(days: w * 7)),
            type: 'Растяжка',
            durationSeconds: 300,
          ),
      ];

      final state = StreakState(
        streakCount: 7,
        streakFreezes: 2,
        totalWorkoutsCompleted: 12,
        lastCompletionDate: DateTime(2026, 12, 29, 8, 15),
        lastGapProcessedDate: DateTime(2026, 12, 28, 0, 5),
        weeklyXp: 240,
        selectedWorkoutType: 'Растяжка',
        goalConfig: const GoalConfig(
          streakMode: StreakMode.daily,
          weeklyWorkoutsTarget: 4,
        ),
        sessions: sessions,
      );

      final raw = buildWidgetStateV2Json(
        state,
        localeCode: 'en',
        now: now,
      );
      final map = jsonDecode(raw) as Map<String, dynamic>;

      expect(map['v'], 3);
      expect(map['locale'], 'en');
      expect(map['streakMode'], 'daily');
      expect(map['streakCount'], 7);
      expect(map['streakFreezes'], 2);
      expect(map['totalWorkoutsCompleted'], 12);
      expect(map['lastCompletionDate'], '2026-12-29');
      expect(map['lastGapProcessedDate'], '2026-12-28');
      expect(map['lostStreakCount'], 0);
      expect(map['streakLostAtMs'], isNull);
      expect(map['repairWindowHours'], 48);
      expect(map['weeklyWorkoutsTarget'], 4);
      expect(map['weeklyWorkoutsDone'], 2);
      expect(map['weekStartDate'], '2026-12-28');
      expect(map['weeklyCompletedDays'], [0, 1]);
      expect(map['weeklyXp'], 240);
      expect(map['workoutLabel'], 'Stretch');
      expect(map['eveningHour'], 19);
      expect(map['updatedAtMs'], now.millisecondsSinceEpoch);
      // Backward-compatible v3 fields have clean defaults when unset.
      expect(map['accentThemeId'], 'coral');
      expect(map['mascotLookId'], isNull);
      expect(map['dailyQuestsDone'], 0);
      expect(map['dailyQuestsTotal'], 0);
      expect(map['mascotPhraseKey'], startsWith('victory_'));
      expect((map['mascotPhrase'] as String).isNotEmpty, isTrue);

      final weekCounts = map['weekCounts'] as Map<String, dynamic>;
      expect(weekCounts.length, 8);
      expect(weekCounts['2026-12-28'], 2);
      expect(weekCounts['2026-12-21'], 1);
      // Very old week (10 weeks ago = 2026-10-19) must be evicted by cap.
      expect(weekCounts.containsKey('2026-10-19'), isFalse);
    });

    test('serializes brand-new user and lost streak repair timestamp cleanly',
        () {
      final now = DateTime(2026, 12, 29, 19, 0);
      final lostAt = DateTime.utc(2026, 12, 28, 0, 0);

      final freshRaw = buildWidgetStateV2Json(
        const StreakState(streakFreezes: 0),
        localeCode: 'ru',
        now: now,
      );
      final fresh = jsonDecode(freshRaw) as Map<String, dynamic>;
      expect(fresh['locale'], 'ru');
      expect(fresh['totalWorkoutsCompleted'], 0);
      expect(fresh['lastCompletionDate'], isNull);
      expect(fresh['lastGapProcessedDate'], isNull);
      expect(fresh['streakCount'], 0);
      expect(fresh['streakFreezes'], 0);
      expect(fresh['weeklyCompletedDays'], isEmpty);
      expect(fresh['weekCounts'], isEmpty);

      final lostRaw = buildWidgetStateV2Json(
        StreakState(
          streakCount: 0,
          lostStreakCount: 9,
          streakLostAt: lostAt,
          totalWorkoutsCompleted: 9,
          goalConfig: const GoalConfig(
            streakMode: StreakMode.weekly,
            weeklyWorkoutsTarget: 3,
          ),
        ),
        localeCode: 'ru',
        now: now,
      );
      final lost = jsonDecode(lostRaw) as Map<String, dynamic>;
      expect(lost['streakMode'], 'weekly');
      expect(lost['lostStreakCount'], 9);
      expect(lost['streakLostAtMs'], lostAt.millisecondsSinceEpoch);
      expect(lost['weeklyWorkoutsTarget'], 3);
      expect(lost['repairWindowHours'], 48);
    });

    test('serializes accentThemeId, mascotLookId, daily quests, and deterministic emoji-free mascot phrases',
        () {
      final emojiRegex = RegExp(
        r'[\u2600-\u27BF\uFE0F\u200D\u23E9-\u23FA\u2B50\u2B55\u25AA-\u25FE'
        r'\u203C\u2049\u2139]|\uD83C[\uDC00-\uDFFF]|\uD83D[\uDC00-\uDFFF]'
        r'|\uD83E[\uDC00-\uDFFF]',
      );

      withClock(Clock.fixed(DateTime(2026, 12, 29, 14, 0)), () {
        final now = clock.now();
        final state = StreakState(
          streakCount: 5,
          totalWorkoutsCompleted: 5,
          lastCompletionDate: DateTime(2026, 12, 28, 10, 0),
          equippedAccentThemeId: 'emerald',
          equippedMascotLookId: 'mascot_fire_warrior',
          questDate: '2026-12-29',
          dailyQuests: [
            DailyQuest(id: 'lesson_1', title: 'Lesson', xpReward: 60, isCompleted: true),
            DailyQuest(id: 'min_15', title: '15 min', xpReward: 50, isCompleted: true),
            DailyQuest(id: 'double', title: 'Double', xpReward: 150, isCompleted: false),
          ],
        );

        final ruMap = jsonDecode(
          buildWidgetStateV2Json(
            state,
            localeCode: 'ru',
            now: now,
            accentThemeId: 'emerald',
          ),
        ) as Map<String, dynamic>;

        expect(ruMap['v'], 3);
        expect(ruMap['accentThemeId'], 'emerald');
        expect(ruMap['mascotLookId'], 'fire_warrior');
        expect(ruMap['dailyQuestsDone'], 2);
        expect(ruMap['dailyQuestsTotal'], 3);
        expect(ruMap['questDate'], '2026-12-29');
        expect(ruMap['mascotPhraseKey'], startsWith('ready_'));
        expect((ruMap['mascotPhrase'] as String).isNotEmpty, isTrue);
        expect(emojiRegex.hasMatch(ruMap['mascotPhrase'] as String), isFalse);

        // Same day produces identical deterministic phrase; next day rotates.
        final sameDayAgain = jsonDecode(
          buildWidgetStateV2Json(
            state,
            localeCode: 'ru',
            now: DateTime(2026, 12, 29, 17, 45),
            accentThemeId: 'emerald',
          ),
        ) as Map<String, dynamic>;
        expect(sameDayAgain['mascotPhraseKey'], ruMap['mascotPhraseKey']);
        expect(sameDayAgain['mascotPhrase'], ruMap['mascotPhrase']);

        // Evening (>= 19:00) switches phrase context to urgent.
        final eveningMap = jsonDecode(
          buildWidgetStateV2Json(
            state,
            localeCode: 'en',
            now: DateTime(2026, 12, 29, 19, 5),
            accentThemeId: 'emerald',
          ),
        ) as Map<String, dynamic>;
        expect(eveningMap['mascotPhraseKey'], startsWith('urgent_'));
        expect(emojiRegex.hasMatch(eveningMap['mascotPhrase'] as String), isFalse);

        // Stale questDate from yesterday resets dailyQuestsDone to 0.
        final staleQuestsMap = jsonDecode(
          buildWidgetStateV2Json(
            state.copyWith(questDate: '2026-12-28'),
            localeCode: 'ru',
            now: now,
          ),
        ) as Map<String, dynamic>;
        expect(staleQuestsMap['dailyQuestsDone'], 0);
        expect(staleQuestsMap['dailyQuestsTotal'], 3);

        // Unknown accent theme and mascot look fall back safely.
        final unknownMap = jsonDecode(
          buildWidgetStateV2Json(
            state.copyWith(
              equippedAccentThemeId: 'non_existent_theme',
              equippedMascotLookId: 'mascot_unknown',
            ),
            localeCode: 'ru',
            now: now,
          ),
        ) as Map<String, dynamic>;
        expect(unknownMap['accentThemeId'], 'coral');
        expect(unknownMap['mascotLookId'], isNull);
      });
    });
  });

  group('HomeWidgetSyncService MethodChannel contract', () {
    test('saves widget_state_v2 and updates both 2x2 and 4x2 providers, deduplicating repeats',
        () async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return true;
      });

      final service = HomeWidgetSyncService();
      final state = StreakState(
        streakCount: 5,
        totalWorkoutsCompleted: 5,
        lastCompletionDate: DateTime(2026, 12, 29, 9, 0),
      );

      final first = await service.sync(
        state,
        localeCode: 'ru',
        now: DateTime(2026, 12, 29, 10, 0),
      );
      expect(first, isTrue);
      expect(calls.length, 3);
      expect(calls[0].method, 'saveWidgetData');
      expect(calls[0].arguments['id'], kWidgetStateV2Key);
      expect(calls[0].arguments['data'], isA<String>());
      final saved =
          jsonDecode(calls[0].arguments['data'] as String) as Map<String, dynamic>;
      expect(saved['v'], 3);
      expect(saved['streakCount'], 5);

      expect(calls[1].method, 'updateWidget');
      expect(calls[1].arguments['android'], kCompactWidgetClassName);
      expect(calls[2].method, 'updateWidget');
      expect(calls[2].arguments['android'], kWideWidgetClassName);

      // Identical state at a later minute must be skipped when force == false.
      calls.clear();
      final duplicate = await service.sync(
        state,
        localeCode: 'ru',
        now: DateTime(2026, 12, 29, 10, 5),
      );
      expect(duplicate, isFalse);
      expect(calls, isEmpty);

      // force == true pushes again (e.g. app resume).
      final forced = await service.sync(
        state,
        localeCode: 'ru',
        now: DateTime(2026, 12, 29, 10, 5),
        force: true,
      );
      expect(forced, isTrue);
      expect(calls.length, 3);

      // Cosmetic or quest progress change breaks deduplication without force.
      calls.clear();
      final cosmeticChanged = await service.sync(
        state.copyWith(
          equippedAccentThemeId: 'ultraviolet',
          equippedMascotLookId: 'mascot_neon_sprinter',
        ),
        localeCode: 'ru',
        now: DateTime(2026, 12, 29, 10, 6),
      );
      expect(cosmeticChanged, isTrue);
      final updatedPayload =
          jsonDecode(calls[0].arguments['data'] as String) as Map<String, dynamic>;
      expect(updatedPayload['accentThemeId'], 'ultraviolet');
      expect(updatedPayload['mascotLookId'], 'neon_sprinter');
    });

    test('StreakNotifier triggers HomeWidgetSyncService when Accent Theme or Mascot Look changes',
        () async {
      final savedPayloads = <Map<String, dynamic>>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'saveWidgetData' &&
            call.arguments['id'] == kWidgetStateV2Key) {
          savedPayloads.add(
            jsonDecode(call.arguments['data'] as String) as Map<String, dynamic>,
          );
        }
        return true;
      });

      final repo = _InMemoryRepo()
        ..raw = const StreakState(
          crystals: 3000,
          streakCount: 5,
          totalWorkoutsCompleted: 5,
        ).toJson();

      final container = ProviderContainer(
        overrides: [
          streakRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      await withClock(Clock.fixed(DateTime(2026, 12, 29, 12, 0)), () async {
        final notifier = container.read(streakProvider.notifier);
        await notifier.ready;
        savedPayloads.clear();

        // Buying an accent theme equips it and syncs the widget immediately.
        final boughtTheme = await notifier.buyItem('emerald');
        expect(boughtTheme, isTrue);
        await pumpEventQueue();
        expect(savedPayloads, isNotEmpty);
        expect(savedPayloads.last['accentThemeId'], 'emerald');

        // Switching back to coral via equipCosmetic triggers another widget sync.
        savedPayloads.clear();
        notifier.equipCosmetic('coral');
        await pumpEventQueue();
        expect(savedPayloads, isNotEmpty);
        expect(savedPayloads.last['accentThemeId'], 'coral');

        // Buying and toggling a mascot look syncs mascotLookId -> null.
        savedPayloads.clear();
        final boughtLook = await notifier.buyItem('mascot_arctic_athlete');
        expect(boughtLook, isTrue);
        await pumpEventQueue();
        expect(savedPayloads, isNotEmpty);
        expect(savedPayloads.last['mascotLookId'], 'arctic_athlete');

        savedPayloads.clear();
        notifier.equipCosmetic('mascot_arctic_athlete');
        await pumpEventQueue();
        expect(savedPayloads, isNotEmpty);
        expect(savedPayloads.last['mascotLookId'], isNull);
      });
    });

    test('requestPinWidget checks support and pins requested 2x2 or 4x2 provider',
        () async {
      final calls = <MethodCall>[];
      var supported = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'isRequestPinWidgetSupported') return supported;
        return null;
      });

      final service = HomeWidgetSyncService();

      expect(await service.requestPinWidget(HomeWidgetFormat.compact2x2), isTrue);
      expect(calls.map((c) => c.method).toList(), [
        'isRequestPinWidgetSupported',
        'requestPinWidget',
      ]);
      expect(calls[1].arguments['android'], kCompactWidgetClassName);

      calls.clear();
      expect(await service.requestPinWidget(HomeWidgetFormat.wide4x2), isTrue);
      expect(calls[1].arguments['android'], kWideWidgetClassName);

      calls.clear();
      supported = false;
      expect(await service.requestPinWidget(HomeWidgetFormat.wide4x2), isFalse);
      expect(calls.map((c) => c.method).toList(), [
        'isRequestPinWidgetSupported',
      ]);
    });

    test('gracefully returns false on MissingPluginException', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        throw MissingPluginException('not registered');
      });

      final service = HomeWidgetSyncService();
      expect(
        await service.sync(const StreakState(), localeCode: 'ru'),
        isFalse,
      );
      expect(await service.isPinSupported(), isFalse);
      expect(await service.requestPinWidget(HomeWidgetFormat.compact2x2), isFalse);
    });
  });

  group('Dart/Kotlin projection parity vectors', () {
    test('daily gap with freeze vs streak loss and 48h repair window', () {
      // Vector A: last completed 2026-12-26, today 2026-12-28 00:01, 1 freeze -> saved
      final freezeGap = streak_logic.processGap(
        lastCompletion: DateTime(2026, 12, 26),
        lastGapProcessed: null,
        now: DateTime(2026, 12, 28, 0, 1),
        streak: 10,
        freezes: 1,
      );
      expect(freezeGap.missed, 1);
      expect(freezeGap.streak, 10);
      expect(freezeGap.freezes, 0);
      expect(freezeGap.streakLost, isFalse);

      // Vector B: last completed 2026-12-26, today 2026-12-28 00:01, 0 freezes -> lost
      final lostGap = streak_logic.processGap(
        lastCompletion: DateTime(2026, 12, 26),
        lastGapProcessed: null,
        now: DateTime(2026, 12, 28, 0, 1),
        streak: 10,
        freezes: 0,
      );
      expect(lostGap.missed, 1);
      expect(lostGap.streak, 0);
      expect(lostGap.freezes, 0);
      expect(lostGap.streakLost, isTrue);

      // Vector C: 48h repair window boundary
      final lostAt = DateTime.utc(2026, 12, 28, 0, 0);
      expect(
        streak_logic.canRepairStreak(
          lostStreak: 10,
          lostAt: lostAt,
          now: DateTime.utc(2026, 12, 30, 0, 0),
        ),
        isTrue,
      );
      expect(
        streak_logic.canRepairStreak(
          lostStreak: 10,
          lostAt: lostAt,
          now: DateTime.utc(2026, 12, 30, 0, 1),
        ),
        isFalse,
      );
    });

    test('weekly gap missed 1 week with 1 freeze vs 0 freezes', () {
      // Target = 3 workouts/week. Last week (2026-12-21) had only 2 workouts.
      final sessions = [
        WorkoutSession(
          date: DateTime(2026, 12, 21),
          type: 'Силовая',
          durationSeconds: 600,
        ),
        WorkoutSession(
          date: DateTime(2026, 12, 23),
          type: 'Кардио',
          durationSeconds: 600,
        ),
      ];
      final nowMonday = DateTime(2026, 12, 28, 0, 1);

      final saved = goal_logic.processWeeklyStreakGap(
        sessions: sessions,
        lastCompletion: DateTime(2026, 12, 23),
        lastGapProcessed: null,
        now: nowMonday,
        streak: 4,
        freezes: 1,
        weeklyWorkoutsTarget: 3,
      );
      expect(saved.missed, 1);
      expect(saved.streak, 4);
      expect(saved.freezes, 0);
      expect(saved.streakLost, isFalse);

      final lost = goal_logic.processWeeklyStreakGap(
        sessions: sessions,
        lastCompletion: DateTime(2026, 12, 23),
        lastGapProcessed: null,
        now: nowMonday,
        streak: 4,
        freezes: 0,
        weeklyWorkoutsTarget: 3,
      );
      expect(lost.missed, 1);
      expect(lost.streak, 0);
      expect(lost.streakLost, isTrue);
    });
  });

  group('ProfileScreen Live Widget pin action', () {
    testWidgets('opens 2x2 / 4x2 selector sheet and calls requestPinWidget',
        (tester) async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'isRequestPinWidgetSupported') return true;
        return null;
      });

      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            streakProvider.overrideWith(
              () => _StubStreakNotifier(const StreakState(streakCount: 3)),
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
        find.text('Виджет на рабочий стол'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Виджет на рабочий стол'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Виджет на рабочий стол'));
      await tester.pumpAndSettle();

      expect(find.text('2×2 · Компактный'), findsOneWidget);
      expect(find.text('4×2 · Широкий'), findsOneWidget);

      await tester.tap(find.text('4×2 · Широкий'));
      await tester.pumpAndSettle();

      expect(
        calls
            .where((c) => c.method == 'requestPinWidget')
            .map((c) => c.arguments['android'])
            .toList(),
        [kWideWidgetClassName],
      );
    });

    testWidgets('shows manual instructions SnackBar when pinning is unsupported',
        (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'isRequestPinWidgetSupported') return false;
        return true;
      });

      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            streakProvider.overrideWith(
              () => _StubStreakNotifier(const StreakState(streakCount: 3)),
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
        find.text('Виджет на рабочий стол'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Виджет на рабочий стол'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Виджет на рабочий стол'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2×2 · Компактный'));
      await tester.pumpAndSettle();

      expect(
        find.text('Добавьте виджет FitStreak вручную через меню рабочего стола.'),
        findsOneWidget,
      );
    });
  });
}
