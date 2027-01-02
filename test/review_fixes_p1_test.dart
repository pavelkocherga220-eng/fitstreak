import 'dart:async';
import 'dart:io';

import 'package:fitstreak/config/legal_config.dart';
import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/l10n/app_strings.dart';
import 'package:fitstreak/logic/league_engine.dart';
import 'package:fitstreak/models/custom_interval.dart';
import 'package:fitstreak/models/daily_quest.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/auth_provider.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/services/home_widget_sync_service.dart';
import 'package:fitstreak/services/storage_service.dart';
import 'package:fitstreak/services/streak_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import '../tools/validate_no_emoji.dart' as emoji_validator;
import 'helpers/in_memory_secure_key_store.dart';

class _NullThenValidKeyStore extends InMemorySecureKeyStore {
  final int nullReadsBeforeValid;

  _NullThenValidKeyStore({required this.nullReadsBeforeValid});

  @override
  Future<String?> read(String key) async {
    readCalls++;
    if (readCalls <= nullReadsBeforeValid) {
      return null;
    }
    return values[key];
  }
}

class _DelayedFakeStreakRepo extends StreakRepository {
  Map<String, dynamic>? stored;
  int writeCount = 0;
  final Completer<void> readGate;

  _DelayedFakeStreakRepo({this.stored, Completer<void>? readGate})
      : readGate = readGate ?? (Completer<void>()..complete()),
        super(openBox: () => throw UnsupportedError('Fake repo'));

  @override
  Future<dynamic> readRawState() async {
    await readGate.future;
    return stored;
  }

  @override
  Future<dynamic> readBackupState() async => null;

  @override
  Future<void> writeStateWithBackup(Map<String, dynamic> stateJson) async {
    writeCount++;
    stored = Map<String, dynamic>.from(stateJson);
  }

  @override
  Future<void> writeBackupState(dynamic raw) async {}

  @override
  Future<String?> readLastOwner() async => null;

  @override
  Future<void> writeLastOwner(String uid) async {}

  @override
  Future<void> writePrevOwnerBackup([dynamic raw]) async {}

  @override
  Future<String?> readProFreezesMonth() async => null;

  @override
  Future<void> writeProFreezesMonth(String monthKey) async {}

  @override
  Future<void> clearAll({bool clearOwner = true}) async {
    stored = null;
  }
}

class _RecordingWidgetSyncService extends HomeWidgetSyncService {
  final List<StreakState> syncedStates = [];
  final List<bool> forceFlags = [];

  @override
  Future<bool> sync(
    StreakState state, {
    required String localeCode,
    DateTime? now,
    String? accentThemeId,
    bool force = false,
  }) async {
    syncedStates.add(state);
    forceFlags.add(force);
    return true;
  }
}

class _FixedLocaleNotifier extends LocaleNotifier {
  final Locale? initial;
  _FixedLocaleNotifier(this.initial);

  @override
  Locale? build() => initial;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('mailto RFC 6068 %20 encoding', () {
    test('buildUgcReportUri encodes spaces as %20 and never as +', () {
      final uri = buildUgcReportUri(
        uid: 'u1',
        userName: 'Ivan Petrov',
        division: 'Bronze',
        seasonWeek: '2026-W50',
      );
      final raw = uri.toString();
      expect(raw.startsWith('mailto:'), isTrue);
      expect(raw.contains('%20'), isTrue);
      expect(raw.contains('+'), isFalse);
      expect(uri.queryParameters['subject'], contains('FitStreak UGC жалоба'));
      expect(uri.queryParameters['body'], contains('Ivan Petrov'));
    });

    test('LegalConfig.bugReportUri encodes spaces as %20 and never as +', () {
      final uri = LegalConfig.bugReportUri;
      final raw = uri.toString();
      expect(raw.startsWith('mailto:'), isTrue);
      expect(raw.contains('%20'), isTrue);
      expect(raw.contains('+'), isFalse);
      expect(uri.queryParameters['subject'], contains('FitStreak v'));
    });
  });

  group('validate_no_emoji scans Kotlin files too', () {
    test('detects emoji in .kt code lines and ignores comments', () async {
      final temp = await Directory.systemTemp.createTemp('fitstreak_emoji_kt_');
      try {
        final ktFile = File('${temp.path}/Sample.kt');
        ktFile.writeAsStringSync(
          '// Comment with ❄ ignored\n'
          'val label = "❄ 2"\n',
        );
        final hits = emoji_validator.findEmojiViolations(temp);
        expect(hits, hasLength(1));
        expect(hits.first, contains('Sample.kt:2'));
      } finally {
        temp.deleteSync(recursive: true);
      }
    });

    test('FitStreakWidgetRenderer.kt has zero emoji violations', () {
      final hits = emoji_validator.findEmojiViolations(
        Directory('android/app/src/main/kotlin'),
      );
      expect(hits, isEmpty);
    });
  });

  group('StorageService hygiene & null key read retries', () {
    test('prefsKeys contains review_soft_prompt_pending', () {
      expect(
        StorageService.prefsKeys.contains('review_soft_prompt_pending'),
        isTrue,
      );
    });

    test('retries 2x when Keystore returns null for existing encrypted box', () async {
      final tempDir = await Directory.systemTemp.createTemp('fitstreak_null_retry_');
      try {
        Hive.init(tempDir.path);
        final seedStore = InMemorySecureKeyStore();
        final seedStorage = StorageService(
          keyStore: seedStore,
          retryDelay: Duration.zero,
        );
        final seedBox = await seedStorage.openSecure();
        await seedBox.put('fitstreak_data', {'xp': 777});
        final savedKey = seedStore.values[StorageService.encryptionKeyName]!;
        await Hive.close();

        // Case 1: returns null twice, then succeeds on 3rd attempt.
        final flakyStore = _NullThenValidKeyStore(nullReadsBeforeValid: 2)
          ..values[StorageService.encryptionKeyName] = savedKey;
        final flakyStorage = StorageService(
          keyStore: flakyStore,
          retryDelay: Duration.zero,
        );
        final reopened = await flakyStorage.openSecure();
        expect(reopened.get('fitstreak_data'), {'xp': 777});
        expect(flakyStore.readCalls, 3);
        await Hive.close();

        // Case 2: always returns null while box exists -> retries 3 times then throws.
        final deadStore = _NullThenValidKeyStore(nullReadsBeforeValid: 99);
        final deadStorage = StorageService(
          keyStore: deadStore,
          retryDelay: Duration.zero,
        );
        await expectLater(
          deadStorage.openSecure(),
          throwsA(isA<StorageKeyException>()),
        );
        expect(deadStore.readCalls, 3);
      } finally {
        await Hive.close();
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });
  });

  group('accountCleanupServiceProvider wires onResetWidget', () {
    test('cleanupLocal invokes homeWidgetSyncService.sync with empty StreakState', () async {
      final tempDir = await Directory.systemTemp.createTemp('fitstreak_cleanup_wt_');
      try {
        Hive.init(tempDir.path);
        final storage = StorageService(
          keyStore: InMemorySecureKeyStore(),
          useEncryption: false,
          retryDelay: Duration.zero,
        );
        StorageService.setInstanceForTesting(storage);
        final widgetSync = _RecordingWidgetSyncService();
        final repo = _DelayedFakeStreakRepo();
        final container = ProviderContainer(
          overrides: [
            storageServiceProvider.overrideWithValue(storage),
            homeWidgetSyncServiceProvider.overrideWithValue(widgetSync),
            streakRepositoryProvider.overrideWithValue(repo),
            localeProvider.overrideWith(() => _FixedLocaleNotifier(const Locale('ru'))),
          ],
        );
        addTearDown(() {
          container.dispose();
          StorageService.resetInstanceForTesting();
        });

        await container.read(accountCleanupServiceProvider).cleanupLocal(
              resetOnboarding: false,
            );

        expect(widgetSync.syncedStates, hasLength(1));
        expect(widgetSync.syncedStates.first.streakCount, 0);
        expect(widgetSync.syncedStates.first.totalWorkoutsCompleted, 0);
        expect(widgetSync.forceFlags.first, isTrue);
      } finally {
        await Hive.close();
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });
  });

  group('StreakNotifier guards', () {
    test('claimAdReward returns false when adsSupported is false', () async {
      final repo = _DelayedFakeStreakRepo(stored: const StreakState().toJson());
      final container = ProviderContainer(
        overrides: [
          streakRepositoryProvider.overrideWithValue(repo),
          storeConfigProvider.overrideWithValue(
            const StoreConfig(
              channel: 'rustore',
              billingEnabled: false,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      expect(await notifier.claimAdReward(), isFalse);
      expect(container.read(streakProvider).crystals, 0);
    });

    test('sync mutators and quest/gap methods do not mutate state while loading', () async {
      final gate = Completer<void>();
      final repo = _DelayedFakeStreakRepo(
        stored: StreakState(
          userName: 'LoadedUser',
          avatarIndex: 2,
          streakCount: 5,
          streakFreezes: 1,
          crystals: 200,
          questDate: '2026-12-29',
          dailyQuests: [
            DailyQuest(id: 'lesson_1', title: 'Lesson 1', xpReward: 60),
          ],
        ).toJson(),
        readGate: gate,
      );
      final container = ProviderContainer(
        overrides: [
          streakRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(streakProvider.notifier);

      // Call all mutators BEFORE ready completes.
      notifier.setReminderTimes(const [TimeOfDay(hour: 8, minute: 0)]);
      notifier.setStreakRescueEnabled(false);
      notifier.setCustomCircuit(
        const [CustomInterval(name: 'Jump', workSeconds: 20, restSeconds: 10)],
        3,
      );
      notifier.selectWorkoutType('Кардио');
      notifier.planWorkout(0, 'Кардио');
      notifier.addCustomWorkoutType('Бокс');
      notifier.removeCustomWorkoutType('Бокс');
      notifier.updateUserName('Premature');
      notifier.updateAvatar(7);
      notifier.setActiveCourse('healthy_back');
      notifier.markLessonCompleted('l1');
      notifier.evaluateQuests(completedLesson: true);
      notifier.processGapIfNeeded();
      notifier.generateDailyQuests();

      final midState = container.read(streakProvider);
      expect(midState.userName, 'Атлет');
      expect(midState.avatarIndex, 0);
      expect(midState.selectedWorkoutType, 'Силовая');
      expect(midState.activeCourseId, 'starter_habit');
      expect(midState.completedLessonIds, isEmpty);
      expect(midState.plannedWorkouts, isEmpty);
      expect(midState.customWorkoutTypes, isEmpty);
      expect(midState.reminderTimes, const [TimeOfDay(hour: 19, minute: 30)]);
      expect(midState.streakRescueNotificationsEnabled, isTrue);
      expect(repo.writeCount, 0);

      gate.complete();
      await notifier.ready;

      final loaded = container.read(streakProvider);
      expect(loaded.userName, 'LoadedUser');
      expect(loaded.avatarIndex, 2);
      expect(loaded.crystals, 200);
    });
  });

  group('ci.yml & release.yml checks', () {
    test('ci.yml creates synthetic keystore and asserts RUSTORE_CONSOLE_APP_ID', () {
      final ci = File('.github/workflows/ci.yml').readAsStringSync();
      expect(ci, contains('keytool'));
      expect(ci, contains('RUSTORE_CONSOLE_APP_ID'));
      expect(ci, contains('if: always()'));
    });

    test('release.yml does not export unused REVENUECAT_ANDROID_KEY', () {
      final rel = File('.github/workflows/release.yml').readAsStringSync();
      expect(rel.contains('REVENUECAT_ANDROID_KEY'), isFalse);
    });
  });
}
