import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/l10n/app_strings.dart';
import 'package:fitstreak/logic/league_engine.dart';
import 'package:fitstreak/main.dart';
import 'package:fitstreak/models/course.dart';
import 'package:fitstreak/models/daily_quest.dart';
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

import 'helpers/in_memory_secure_key_store.dart';

const _guestUser = AuthUserInfo(
  uid: 'guest_v2_uid',
  isAnonymous: true,
);

const _rustoreDormantConfig = StoreConfig(
  channel: 'rustore',
  billingEnabled: false,
  enableCloudFunctions: false,
);

/// Deterministic [StreakRepository] that encrypts payloads with real
/// [HiveAesCipher] using the 256-bit key in [SecureKeyStore], avoiding
/// `RandomAccessFile` / `fakeAsync` deadlocks inside widget tests.
class _EncryptedMemoryStreakRepository extends StreakRepository {
  final InMemorySecureKeyStore keyStore;
  final Map<String, Uint8List> _cipherStore = {};
  final Map<String, String> _meta = {};

  _EncryptedMemoryStreakRepository(this.keyStore)
      : super(openBox: () => throw UnsupportedError('Uses AES memory store'));

  Future<HiveAesCipher> _cipher() async {
    final existing = await keyStore.read(StorageService.encryptionKeyName);
    if (existing != null && existing.isNotEmpty) {
      return HiveAesCipher(base64Decode(existing));
    }
    final key = Hive.generateSecureKey();
    await keyStore.write(StorageService.encryptionKeyName, base64Encode(key));
    return HiveAesCipher(key);
  }

  Uint8List _encrypt(HiveAesCipher cipher, dynamic value) {
    final plain = utf8.encode(jsonEncode(value));
    final out = Uint8List(plain.length + 64);
    final written = cipher.encrypt(plain, 0, plain.length, out, 0);
    return Uint8List.sublistView(out, 0, written);
  }

  dynamic _decrypt(HiveAesCipher cipher, Uint8List bytes) {
    final out = Uint8List(bytes.length);
    final written = cipher.decrypt(bytes, 0, bytes.length, out, 0);
    return jsonDecode(utf8.decode(Uint8List.sublistView(out, 0, written)));
  }

  Uint8List? rawBytesFor(String key) => _cipherStore[key];

  @override
  Future<dynamic> readRawState() async {
    final raw = _cipherStore[StreakRepository.stateKey];
    if (raw == null) return null;
    return _decrypt(await _cipher(), raw);
  }

  @override
  Future<dynamic> readBackupState() async {
    final raw = _cipherStore[StreakRepository.backupKey];
    if (raw == null) return null;
    return _decrypt(await _cipher(), raw);
  }

  @override
  Future<void> writeBackupState(dynamic raw) async {
    _cipherStore[StreakRepository.backupKey] = _encrypt(await _cipher(), raw);
  }

  @override
  Future<void> writeStateWithBackup(Map<String, dynamic> stateJson) async {
    final cipher = await _cipher();
    final existing = _cipherStore[StreakRepository.stateKey];
    if (existing != null) {
      _cipherStore[StreakRepository.backupKey] = existing;
    }
    _cipherStore[StreakRepository.stateKey] = _encrypt(cipher, stateJson);
  }

  @override
  Future<String?> readLastOwner() async => _meta[StreakRepository.ownerKey];

  @override
  Future<void> writeLastOwner(String uid) async {
    _meta[StreakRepository.ownerKey] = uid;
  }

  @override
  Future<void> writePrevOwnerBackup([dynamic raw]) async {
    if (raw != null) {
      _cipherStore[StreakRepository.prevOwnerKey] =
          _encrypt(await _cipher(), raw);
    } else if (_cipherStore.containsKey(StreakRepository.stateKey)) {
      _cipherStore[StreakRepository.prevOwnerKey] =
          _cipherStore[StreakRepository.stateKey]!;
    }
  }

  @override
  Future<String?> readProFreezesMonth() async =>
      _meta[StreakRepository.proFreezesMonthKey];

  @override
  Future<void> writeProFreezesMonth(String monthKey) async {
    _meta[StreakRepository.proFreezesMonthKey] = monthKey;
  }

  @override
  Future<void> clearAll({bool clearOwner = true}) async {
    _cipherStore.clear();
    _meta.remove(StreakRepository.proFreezesMonthKey);
    if (clearOwner) _meta.remove(StreakRepository.ownerKey);
  }
}

class _MemoryBox extends Fake implements Box<dynamic> {
  final Map<dynamic, dynamic> _data = {};

  @override
  final String name;

  _MemoryBox(this.name);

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
  Future<int> clear() async {
    final count = _data.length;
    _data.clear();
    return count;
  }

  @override
  Iterable<dynamic> get keys => _data.keys;

  @override
  Iterable<dynamic> get values => _data.values;

  @override
  bool containsKey(dynamic key) => _data.containsKey(key);

  @override
  bool get isOpen => true;
}

class _MemoryStorageService extends StorageService {
  final _MemoryBox prefsBox = _MemoryBox(StorageService.prefsBoxName);
  final _MemoryBox secureBox = _MemoryBox(StorageService.secureBoxName);

  _MemoryStorageService({required super.keyStore})
      : super(retryDelay: Duration.zero, useEncryption: false);

  @override
  Future<Box<dynamic>> openPrefs() async => prefsBox;

  @override
  Future<Box<dynamic>> openSecure() async => secureBox;

  @override
  Future<void> initialize({
    Future<void> Function(String? ownerUid, bool isPro)? onMigrateLegacyPro,
  }) async {}
}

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

Widget _buildApp({
  required CourseCatalog catalog,
  required StorageService storage,
  required InMemorySecureKeyStore keyStore,
  required StreakRepository repository,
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
      streakRepositoryProvider.overrideWithValue(repository),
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

Future<void> _pumpUntil(
  WidgetTester tester,
  Finder finder, {
  int maxPumps = 80,
  Duration step = const Duration(milliseconds: 250),
  void Function(Duration)? onPump,
  bool flushRealAsync = false,
}) async {
  for (var i = 0; i < maxPumps; i++) {
    if (finder.evaluate().isNotEmpty) return;
    if (flushRealAsync) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    onPump?.call(step);
    await tester.pump(step);
  }
  throw TestFailure('Timed out waiting for $finder');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemorySecureKeyStore keyStore;
  late _MemoryStorageService memoryStorage;

  setUpAll(() {
    _registerNoOpPluginMocks();
  });

  setUp(() {
    keyStore = InMemorySecureKeyStore();
    memoryStorage = _MemoryStorageService(keyStore: keyStore);
    StorageService.setInstanceForTesting(memoryStorage);
  });

  tearDownAll(() {
    StorageService.resetInstanceForTesting();
  });

  testWidgets(
    'v2.0 E2E smoke: no disclaimer checkbox -> onboarding legal links -> '
    'dormant billing -> Hybrid League 30-seat guest room -> workout -> '
    'AES-encrypted persistence across restart',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final repo = _EncryptedMemoryStreakRepository(keyStore);
      final catalog = _testCatalog();
      final authGateway = _FakeAuthGateway(_guestUser);
      await tester.pumpWidget(
        _buildApp(
          catalog: catalog,
          storage: memoryStorage,
          keyStore: keyStore,
          repository: repo,
          authGateway: authGateway,
        ),
      );

      // 1. No blocking DisclaimerScreen checkbox — straight into OnboardingScreen.
      await _pumpUntil(tester, find.byType(OnboardingScreen));
      expect(find.text('ШАГ 1 ИЗ 4'), findsOneWidget);
      expect(find.byType(Checkbox), findsNothing);
      expect(find.text('Принять и продолжить'), findsNothing);

      // 2. Complete 4-step onboarding & verify clickable legal links on step 4.
      await tester.tap(find.text('Продолжить'));
      await _pumpUntil(tester, find.text('ШАГ 2 ИЗ 4'));
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('Продолжить'));
      await _pumpUntil(tester, find.text('ШАГ 3 ИЗ 4'));
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('Ежедневный стрик'));
      await tester.pump();
      await tester.tap(find.text('Продолжить'));
      await _pumpUntil(tester, find.text('ШАГ 4 ИЗ 4'));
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
      await _pumpUntil(tester, find.byType(MainShell), flushRealAsync: true);

      final prefs = await memoryStorage.openPrefs();
      expect(prefs.get('onboarding_completed'), isTrue);

      final shellContainer = ProviderScope.containerOf(
        tester.element(find.byType(MainShell)),
      );
      await shellContainer.read(streakProvider.notifier).ready;
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        shellContainer.read(streakProvider).goalConfig.streakMode,
        StreakMode.daily,
      );

      // 3. Navigate tabs: verify Hybrid League (30-seat room, no Google sign-in)
      // and Profile (BILLING_ENABLED=false -> no Pro / Paywall UI).
      await tester.tap(find.text('Таймер'));
      await tester.pump();
      expect(find.text('Свободная тренировка · секундомер'), findsOneWidget);

      await tester.tap(find.text('Цели'));
      await tester.pump();
      expect(find.text('КВЕСТЫ ДНЯ'), findsOneWidget);

      await tester.tap(find.text('Лига'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Участников: 30/30'), findsOneWidget);
      expect(find.text('Войти через Google'), findsNothing);

      await tester.tap(find.text('Профиль'));
      await tester.pump();
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.text('FitStreak Pro'), findsNothing);
      expect(find.byType(PaywallScreen), findsNothing);

      await tester.tap(find.text('Путь'));
      await tester.pump();
      expect(find.text('Базовая привычка'), findsAtLeastNWidgets(1));

      // 4. Workout completion -> victory -> open any chest -> no PaywallScreen.
      var playerNow = DateTime.now();
      await withClock(Clock(() => playerNow), () async {
        await tester.tap(find.text('Начать урок'));
        await _pumpUntil(
          tester,
          find.byType(WorkoutPlayerScreen),
          onPump: (d) => playerNow = playerNow.add(d),
        );
        await _pumpUntil(
          tester,
          find.byType(VictoryScreenBody),
          maxPumps: 120,
          onPump: (d) => playerNow = playerNow.add(d),
        );
      });

      await tester.pump(const Duration(milliseconds: 500));
      while (find.byKey(const ValueKey('chest_stage')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const ValueKey('chest_stage')));
        await _pumpUntil(tester, find.text('Продолжить'), maxPumps: 40);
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
      await _pumpUntil(tester, find.byType(MainShell));
      expect(find.byType(PaywallScreen), findsNothing);

      final postWorkout = shellContainer.read(streakProvider);
      expect(postWorkout.streakCount, 1);
      expect(postWorkout.totalWorkoutsCompleted, 1);
      expect(postWorkout.completedLessonIds, contains('d1'));
      expect(postWorkout.sessions, hasLength(1));

      // Verify persisted payload is AES-encrypted (no plaintext leak).
      final rawEncrypted = repo.rawBytesFor(StreakRepository.stateKey);
      expect(rawEncrypted, isNotNull);
      final rawAsText = String.fromCharCodes(rawEncrypted!);
      expect(rawAsText.contains('starter_habit'), isFalse);
      expect(rawAsText.contains('completedLessonIds'), isFalse);

      // 5. Simulate cold restart against the same encrypted repository & prefs.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      await tester.pumpWidget(
        _buildApp(
          catalog: catalog,
          storage: memoryStorage,
          keyStore: keyStore,
          repository: repo,
          authGateway: authGateway,
        ),
      );
      await _pumpUntil(tester, find.byType(MainShell));

      final restartedContainer = ProviderScope.containerOf(
        tester.element(find.byType(MainShell)),
      );
      await restartedContainer.read(streakProvider.notifier).ready;
      await tester.pump(const Duration(milliseconds: 100));

      final restartedState = restartedContainer.read(streakProvider);
      expect(restartedState.streakCount, 1);
      expect(restartedState.totalWorkoutsCompleted, 1);
      expect(restartedState.xp, postWorkout.xp);
      expect(restartedState.completedLessonIds, contains('d1'));
      expect(tester.takeException(), isNull);
    },
  );

  group('pre-onboarded deterministic chest flow', () {
    late _EncryptedMemoryStreakRepository seededRepo;
    late DateTime seededNow;

    setUp(() async {
      seededRepo = _EncryptedMemoryStreakRepository(keyStore);
      seededNow = DateTime.now();
      final questDateStr =
          '${seededNow.year}-${seededNow.month}-${seededNow.day}';
      final seededState = StreakState(
        streakCount: 0,
        goalConfig: const GoalConfig(streakMode: StreakMode.daily),
        questDate: questDateStr,
        dailyQuests: [
          DailyQuest(
            id: 'lesson_1',
            title: 'Пройди 1 урок на карте пути',
            xpReward: 60,
          ),
          DailyQuest(
            id: 'min_15',
            title: 'Тренируйся 15 минут',
            xpReward: 50,
          ),
          DailyQuest(
            id: 'min_30',
            title: 'Тренируйся 30 минут',
            xpReward: 100,
          ),
        ],
      );
      final prefs = await memoryStorage.openPrefs();
      await prefs.put('onboarding_completed', true);
      await seededRepo.writeStateWithBackup(seededState.toJson());
    });

    testWidgets(
      'v2.0 E2E smoke: workout deterministically completes quest chest and persists crystals',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(412, 915));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final catalog = _testCatalog();
        final authGateway = _FakeAuthGateway(_guestUser);
        await tester.pumpWidget(
          _buildApp(
            catalog: catalog,
            storage: memoryStorage,
            keyStore: keyStore,
            repository: seededRepo,
            authGateway: authGateway,
          ),
        );
        await _pumpUntil(tester, find.byType(MainShell), flushRealAsync: true);

        final container = ProviderScope.containerOf(
          tester.element(find.byType(MainShell)),
        );
        await container.read(streakProvider.notifier).ready;
        await tester.pump(const Duration(milliseconds: 100));

        var playerNow = seededNow;
        await withClock(Clock(() => playerNow), () async {
          await tester.tap(find.text('Начать урок'));
          await _pumpUntil(
            tester,
            find.byType(WorkoutPlayerScreen),
            onPump: (d) => playerNow = playerNow.add(d),
          );
          await _pumpUntil(
            tester,
            find.byKey(const ValueKey('chest_stage')),
            maxPumps: 120,
            onPump: (d) => playerNow = playerNow.add(d),
          );
        });

        // Open the reward chest deterministically.
        await tester.tap(find.byKey(const ValueKey('chest_stage')));
        await _pumpUntil(tester, find.text('Продолжить'), maxPumps: 40);
        await tester.ensureVisible(find.text('Продолжить'));
        await tester.pump();
        await tester.tap(find.text('Продолжить'));
        await _pumpUntil(tester, find.byType(VictoryScreenBody));

        final doneFinder = find.text('Готово');
        await tester.ensureVisible(doneFinder);
        await tester.pump();
        await tester.tap(doneFinder);
        await _pumpUntil(tester, find.byType(MainShell));

        final after = container.read(streakProvider);
        expect(after.crystals, greaterThan(0));
        expect(after.dailyQuests.first.isRewardClaimed, isTrue);
        expect(find.byType(PaywallScreen), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  });

  test(
    'v2.0 encrypted fitstreak_secure persists to disk without plaintext leak across close/reopen',
    () async {
      final dir = await Directory.systemTemp.createTemp('fitstreak_v2_disk_');
      try {
        Hive.init(dir.path);
        final diskKeyStore = InMemorySecureKeyStore();
        final diskStorage = StorageService(
          keyStore: diskKeyStore,
          retryDelay: Duration.zero,
        );
        StorageService.setInstanceForTesting(diskStorage);
        await diskStorage.initialize();
        final secure = await diskStorage.openSecure();
        await secure.put(StreakRepository.stateKey, {
          'streakCount': 3,
          'completedLessonIds': ['d1', 'd2'],
          'activeCourseId': 'starter_habit',
        });
        await Hive.close();

        final secureFile = File('${dir.path}/fitstreak_secure.hive');
        expect(secureFile.existsSync(), isTrue);
        final rawBytesAsText = String.fromCharCodes(secureFile.readAsBytesSync());
        expect(rawBytesAsText.contains('starter_habit'), isFalse);
        expect(rawBytesAsText.contains('completedLessonIds'), isFalse);

        final reopened = StorageService(
          keyStore: diskKeyStore,
          retryDelay: Duration.zero,
        );
        StorageService.setInstanceForTesting(reopened);
        await reopened.initialize();
        final reopenedBox = await reopened.openSecure();
        final restored = Map<String, dynamic>.from(
          reopenedBox.get(StreakRepository.stateKey) as Map,
        );
        expect(restored['streakCount'], 3);
        expect(restored['activeCourseId'], 'starter_habit');
        await Hive.close();
      } finally {
        StorageService.resetInstanceForTesting();
        if (dir.existsSync()) {
          for (var i = 0; i < 5; i++) {
            try {
              dir.deleteSync(recursive: true);
              break;
            } on PathAccessException {
              await Future<void>.delayed(const Duration(milliseconds: 50));
            }
          }
        }
      }
    },
  );
}
