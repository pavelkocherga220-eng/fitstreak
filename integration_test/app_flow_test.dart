import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:integration_test/integration_test.dart';

import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/l10n/app_strings.dart';
import 'package:fitstreak/logic/league_engine.dart';
import 'package:fitstreak/main.dart';
import 'package:fitstreak/models/course.dart';
import 'package:fitstreak/models/goal_config.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/auth_provider.dart';
import 'package:fitstreak/providers/course_provider.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/providers/theme_provider.dart';
import 'package:fitstreak/screens/main_shell.dart';
import 'package:fitstreak/screens/onboarding_screen.dart';
import 'package:fitstreak/screens/paywall_screen.dart';
import 'package:fitstreak/screens/profile_screen.dart';
import 'package:fitstreak/screens/workout_player_screen.dart';
import 'package:fitstreak/services/auth_service.dart';
import 'package:fitstreak/services/league_data_source.dart';
import 'package:fitstreak/services/pro_cache_service.dart';
import 'package:fitstreak/services/secure_key_store.dart';
import 'package:fitstreak/services/storage_service.dart';
import 'package:fitstreak/services/streak_repository.dart';
import 'package:fitstreak/services/ugc_moderation_service.dart';
import 'package:fitstreak/widgets/victory_story_card.dart';

const _guestUser = AuthUserInfo(
  uid: 'guest_v2_uid',
  isAnonymous: true,
);

const _rustoreDormantConfig = StoreConfig(
  channel: 'rustore',
  billingEnabled: false,
  enableCloudFunctions: false,
);

/// Deterministic in-memory [SecureKeyStore] so device/emulator integration tests
/// exercise real `HiveAesCipher` encryption in `fitstreak_secure` without Keystore flakiness.
class _InMemorySecureKeyStore implements SecureKeyStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

/// Uses real encrypted Hive persistence in [StreakNotifier] while disabling
/// cloud sync timers so integration tests run deterministically without Firebase.
class _LocalStreakNotifier extends StreakNotifier {
  @override
  Future<void> saveAll({bool cloud = true}) => super.saveAll(cloud: false);
}

class _TestThemeModeNotifier extends ThemeModeNotifier {
  @override
  Future<void> setThemeMode(ThemeMode mode) async {
    if (state == mode) return;
    state = mode;
  }
}

class _FixedLocaleNotifier extends LocaleNotifier {
  @override
  Locale? build() => const Locale('ru');
}

class _FakeAuthGateway implements AuthGateway {
  AuthUserInfo? _user;
  final _controller = StreamController<AuthUserInfo?>.broadcast();

  _FakeAuthGateway(this._user);

  @override
  AuthUserInfo? get currentUser => _user;

  @override
  Stream<AuthUserInfo?> get userChanges => _controller.stream;

  @override
  Future<AuthUserInfo?> signInAnonymously() async {
    _user ??= _guestUser;
    _controller.add(_user);
    return _user;
  }

  @override
  Future<AuthActionResult> linkWithEmailPassword({
    required String email,
    required String password,
  }) async =>
      const AuthActionResult(status: AuthActionStatus.unsupported);

  @override
  Future<AuthActionResult> signInWithEmailPassword({
    required String email,
    required String password,
  }) async =>
      const AuthActionResult(status: AuthActionStatus.unsupported);

  @override
  Future<AuthActionResult> signInWithGoogle() async =>
      const AuthActionResult(status: AuthActionStatus.unsupported);

  @override
  Future<AuthActionResult> sendPasswordResetEmail(String email) async =>
      const AuthActionResult(status: AuthActionStatus.unsupported);

  @override
  Future<AuthActionResult> signInWithCustomToken(String customToken) async =>
      const AuthActionResult(status: AuthActionStatus.unsupported);

  @override
  Future<ReauthOutcome> reauthenticateWithGoogle() async =>
      ReauthOutcome.cancelled;

  @override
  Future<ReauthOutcome> reauthenticateWithEmailPassword({
    required String email,
    required String password,
  }) async =>
      ReauthOutcome.cancelled;

  @override
  Future<void> deleteCloudDataBatch(String uid) async {}

  @override
  Future<DeleteAccountResult> deleteCurrentUser() async =>
      DeleteAccountResult.cancelled;

  @override
  Future<void> disconnectGoogleSafely() async {}

  @override
  Future<void> signOut() async {
    _user = null;
    _controller.add(null);
  }
}

class _EmptyLeagueDataSource implements LeagueDataSource {
  @override
  Stream<List<LeagueMember>> watchDivision({
    required String division,
    required String seasonWeek,
  }) =>
      Stream<List<LeagueMember>>.value(const []);

  @override
  Future<List<LeagueMember>> fetchDivision({
    required String division,
    required String seasonWeek,
  }) async =>
      const [];
}

class _InMemoryUgcModerationNotifier extends UgcModerationNotifier {
  _InMemoryUgcModerationNotifier() : super(persistToPrefs: false);
}

CourseCatalog _testCatalog() => CourseCatalog.fromJson({
  'exercises': [
    {
      'id': 'plank',
      'name': 'Планка',
      'muscle_group': 'Кор',
      'tips': ['Держите корпус ровно'],
      'icon': 'plank',
    },
  ],
  'emergency_lesson': {
    'id': 'emergency_2min',
    'title': 'Аварийная 2-минутка',
    'subtitle': 'Быстрый старт',
    'workout_type': 'Растяжка',
    'xp_reward': 30,
    'laps': 1,
    'steps': [
      {'exercise_id': 'plank', 'work_seconds': 11, 'rest_seconds': 0},
    ],
  },
  'courses': [
    {
      'id': 'starter_habit',
      'title': 'Базовая привычка',
      'description': 'Мягкий старт',
      'level': 'zero',
      'goal_tag': 'habit',
      'is_pro': false,
      'lessons': [
        {
          'id': 'd1',
          'title': 'День 1: Разминка',
          'subtitle': 'Вводный',
          'workout_type': 'Растяжка',
          'xp_reward': 50,
          'laps': 1,
          'steps': [
            {'exercise_id': 'plank', 'work_seconds': 11, 'rest_seconds': 0},
          ],
        },
      ],
    },
  ],
});

Widget _buildTestApp({
  required CourseCatalog catalog,
  required StorageService storage,
  required _InMemorySecureKeyStore keyStore,
  required _FakeAuthGateway authGateway,
}) {
  return ProviderScope(
    overrides: [
      storeConfigProvider.overrideWithValue(_rustoreDormantConfig),
      storageServiceProvider.overrideWithValue(storage),
      secureKeyStoreProvider.overrideWithValue(keyStore),
      proCacheServiceProvider.overrideWithValue(
        ProCacheService(keyStore: keyStore),
      ),
      preloadedProStatusProvider.overrideWithValue(false),
      streakRepositoryProvider.overrideWithValue(
        StreakRepository(openBox: storage.openSecure),
      ),
      streakProvider.overrideWith(_LocalStreakNotifier.new),
      themeModeProvider.overrideWith((_) => _TestThemeModeNotifier()),
      localeProvider.overrideWith(_FixedLocaleNotifier.new),
      courseCatalogProvider.overrideWith((ref) async => catalog),
      authGatewayProvider.overrideWithValue(authGateway),
      authUserStreamProvider.overrideWith(
        (ref) => Stream<AuthUserInfo?>.value(authGateway.currentUser),
      ),
      leagueDataSourceProvider.overrideWithValue(_EmptyLeagueDataSource()),
      ugcModerationProvider.overrideWith(
        (ref) => _InMemoryUgcModerationNotifier(),
      ),
    ],
    child: const FitStreakApp(),
  );
}

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 15),
  Duration step = const Duration(milliseconds: 200),
  void Function(Duration)? onPump,
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    onPump?.call(step);
    await tester.pump(step);
    if (finder.evaluate().isNotEmpty) return;
  }
  throw TestFailure('Timed out waiting for $finder');
}

void _registerNoOpPluginMocks() {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  const justAudioMain = MethodChannel('com.ryanheise.just_audio.methods');
  messenger.setMockMethodCallHandler(justAudioMain, (call) async {
    if (call.method == 'init' && call.arguments is Map) {
      final id = (call.arguments as Map)['id']?.toString();
      if (id != null && id.isNotEmpty) {
        messenger.setMockMethodCallHandler(
          MethodChannel('com.ryanheise.just_audio.methods.$id'),
          (_) async => <String, dynamic>{},
        );
        messenger.setMockMethodCallHandler(
          MethodChannel('com.ryanheise.just_audio.events.$id'),
          (_) async => null,
        );
        messenger.setMockMethodCallHandler(
          MethodChannel('com.ryanheise.just_audio.data.$id'),
          (_) async => null,
        );
      }
      return null;
    }
    return <String, dynamic>{};
  });

  for (final channelName in const [
    'dexterous.com/flutter/local_notifications',
    'com.ryanheise.audio_session',
    'flutter_tts',
    'vibration',
    'dev.fluttercommunity.plus/wakelock_plus',
    'home_widget',
    'home_widget/updates',
    'com.fitstreak.app/icon_skins',
    'com.fitstreak.app/rustore_billing',
    'plugins.flutter.io/path_provider',
  ]) {
    messenger.setMockMethodCallHandler(
      MethodChannel(channelName),
      (call) async {
        if (channelName == 'plugins.flutter.io/path_provider') {
          return Directory.systemTemp.path;
        }
        return null;
      },
    );
  }

  final pigeonSuccess =
      const StandardMessageCodec().encodeMessage(<Object?>[null]);
  for (final pigeonChannel in const [
    'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
    'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.isEnabled',
  ]) {
    messenger.setMockMessageHandler(
      pigeonChannel,
      (_) async => pigeonSuccess,
    );
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Directory hiveDir;
  late _InMemorySecureKeyStore keyStore;
  late StorageService storage;

  setUpAll(() async {
    _registerNoOpPluginMocks();
    hiveDir = await Directory.systemTemp.createTemp('fitstreak_integration_');
    Hive.init(hiveDir.path);
  });

  setUp(() async {
    keyStore = _InMemorySecureKeyStore();
    storage = StorageService(keyStore: keyStore, retryDelay: Duration.zero);
    StorageService.setInstanceForTesting(storage);
    await storage.initialize();
    await (await storage.openPrefs()).clear();
    await (await storage.openSecure()).clear();
  });

  tearDown(() async {
    StorageService.resetInstanceForTesting();
    await Hive.close();
  });

  tearDownAll(() async {
    await Hive.close();
    if (await hiveDir.exists()) {
      await hiveDir.delete(recursive: true);
    }
  });

  testWidgets(
    'v2.0 end-to-end journey: onboarding (no blocking disclaimer) -> guest profile '
    'with BILLING_ENABLED=false -> workout -> chest -> Hybrid League -> encrypted restart',
    (tester) async {
      final catalog = _testCatalog();
      final authGateway = _FakeAuthGateway(_guestUser);
      await tester.pumpWidget(
        _buildTestApp(
          catalog: catalog,
          storage: storage,
          keyStore: keyStore,
          authGateway: authGateway,
        ),
      );

      // 1. No blocking DisclaimerScreen checkbox — lands straight on OnboardingScreen.
      await _pumpUntilFound(tester, find.byType(OnboardingScreen));
      expect(find.text('ШАГ 1 ИЗ 4'), findsOneWidget);
      expect(find.byType(Checkbox), findsNothing);
      expect(find.text('Принять и продолжить'), findsNothing);

      // 2. Onboarding completion (4 steps, Daily streak mode, clickable legal links on step 4).
      await tester.tap(find.text('Продолжить'));
      await _pumpUntilFound(tester, find.text('ШАГ 2 ИЗ 4'));
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('Продолжить'));
      await _pumpUntilFound(tester, find.text('ШАГ 3 ИЗ 4'));
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('Ежедневный стрик'));
      await tester.pump();
      await tester.tap(find.text('Продолжить'));
      await _pumpUntilFound(tester, find.text('ШАГ 4 ИЗ 4'));
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.text('Продолжая, вы принимаете условия (12+):'),
        findsOneWidget,
      );
      final privacyBtn = find.widgetWithText(
        TextButton,
        'Политика конфиденциальности',
      );
      final termsBtn = find.widgetWithText(
        TextButton,
        'Условия использования',
      );
      expect(privacyBtn, findsOneWidget);
      expect(termsBtn, findsOneWidget);
      expect(tester.widget<TextButton>(privacyBtn).onPressed, isNotNull);
      expect(tester.widget<TextButton>(termsBtn).onPressed, isNotNull);

      await tester.tap(find.text('Начать мой план'));
      await _pumpUntilFound(tester, find.byType(MainShell));

      final prefsBox = await storage.openPrefs();
      expect(prefsBox.get('onboarding_completed'), isTrue);

      final shellContainer = ProviderScope.containerOf(
        tester.element(find.byType(MainShell)),
      );
      await tester.runAsync(
        () => shellContainer.read(streakProvider.notifier).ready,
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        shellContainer.read(streakProvider).goalConfig.streakMode,
        StreakMode.daily,
      );

      // 3. Navigate across all 5 tabs; verify Guest Hybrid League & dormant billing.
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 0);
      expect(find.text('Базовая привычка'), findsAtLeastNWidgets(1));

      await tester.tap(find.text('Таймер'));
      await tester.pump();
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 1);
      expect(find.text('Свободная тренировка · секундомер'), findsOneWidget);

      await tester.tap(find.text('Цели'));
      await tester.pump();
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 2);
      expect(find.text('КВЕСТЫ ДНЯ'), findsOneWidget);

      await tester.tap(find.text('Лига'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 3);
      expect(find.text('Участников: 30/30'), findsOneWidget);
      expect(find.text('Войти через Google'), findsNothing);

      await tester.tap(find.text('Профиль'));
      await tester.pump();
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 4);
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.text('FitStreak Pro'), findsNothing);
      expect(find.byType(PaywallScreen), findsNothing);

      await tester.tap(find.text('Путь'));
      await tester.pump();
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 0);

      // 4. Workout completion on Path tab -> Victory screen -> open any earned chests.
      var playerClockNow = DateTime.now();
      await withClock(Clock(() => playerClockNow), () async {
        await tester.tap(find.text('Начать урок'));
        await _pumpUntilFound(
          tester,
          find.byType(WorkoutPlayerScreen),
          onPump: (d) => playerClockNow = playerClockNow.add(d),
        );

        await _pumpUntilFound(
          tester,
          find.byType(VictoryScreenBody),
          timeout: const Duration(seconds: 25),
          onPump: (d) => playerClockNow = playerClockNow.add(d),
        );
      });

      await tester.pump(const Duration(milliseconds: 500));
      while (find.byKey(const ValueKey('chest_stage')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const ValueKey('chest_stage')));
        await _pumpUntilFound(
          tester,
          find.text('Продолжить'),
          timeout: const Duration(seconds: 5),
        );
        await tester.ensureVisible(find.text('Продолжить'));
        await tester.pump();
        await tester.tap(find.text('Продолжить'));
        await tester.pump(const Duration(milliseconds: 500));
      }

      expect(find.byType(VictoryScreenBody), findsOneWidget);
      final doneFinder = find.text('Готово');
      await tester.ensureVisible(doneFinder);
      await tester.pump();
      await tester.tap(doneFinder);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(PaywallScreen), findsNothing);
      await _pumpUntilFound(tester, find.byType(MainShell));
      await tester.pump(const Duration(milliseconds: 200));

      final postWorkout = shellContainer.read(streakProvider);
      expect(postWorkout.streakCount, 1);
      expect(postWorkout.totalWorkoutsCompleted, 1);
      expect(postWorkout.xp, greaterThanOrEqualTo(10));
      expect(postWorkout.sessions, hasLength(1));
      expect(postWorkout.completedLessonIds, contains('d1'));

      // Visit Hybrid League after earning workout XP.
      await tester.tap(find.text('Лига'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Участников: 30/30'), findsOneWidget);
      expect(find.text('Войти через Google'), findsNothing);

      // 5. Verify persisted state lives encrypted in fitstreak_secure (no plaintext leak).
      final secureBox = await storage.openSecure();
      final rawPersisted = secureBox.get(StreakRepository.stateKey);
      expect(rawPersisted, isA<Map>());
      final persistedState = StreakState.fromJson(
        Map<String, dynamic>.from(rawPersisted as Map),
      );
      expect(persistedState.streakCount, 1);
      expect(persistedState.totalWorkoutsCompleted, 1);
      expect(persistedState.xp, postWorkout.xp);
      expect(persistedState.sessions, hasLength(1));
      expect(persistedState.completedLessonIds, contains('d1'));
      expect(persistedState.goalConfig.streakMode, StreakMode.daily);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await Hive.close();

      final secureFile = File('${hiveDir.path}/fitstreak_secure.hive');
      expect(secureFile.existsSync(), isTrue);
      final rawBytesAsText = String.fromCharCodes(secureFile.readAsBytesSync());
      expect(rawBytesAsText.contains('starter_habit'), isFalse);
      expect(rawBytesAsText.contains('completedLessonIds'), isFalse);

      // 6. Simulate app restart with the same keyStore -> decrypts & lands on MainShell.
      final reopenedStorage = StorageService(
        keyStore: keyStore,
        retryDelay: Duration.zero,
      );
      StorageService.setInstanceForTesting(reopenedStorage);
      await reopenedStorage.initialize();

      await tester.pumpWidget(
        _buildTestApp(
          catalog: catalog,
          storage: reopenedStorage,
          keyStore: keyStore,
          authGateway: authGateway,
        ),
      );
      await _pumpUntilFound(tester, find.byType(MainShell));

      final restartedContainer = ProviderScope.containerOf(
        tester.element(find.byType(MainShell)),
      );
      await tester.runAsync(
        () => restartedContainer.read(streakProvider.notifier).ready,
      );
      await tester.pump(const Duration(milliseconds: 100));

      final restartedState = restartedContainer.read(streakProvider);
      expect(restartedState.streakCount, 1);
      expect(restartedState.totalWorkoutsCompleted, 1);
      expect(restartedState.xp, postWorkout.xp);
      expect(restartedState.completedLessonIds, contains('d1'));
      expect(tester.takeException(), isNull);
    },
  );
}
