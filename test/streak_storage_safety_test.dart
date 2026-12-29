import 'dart:async';
import 'dart:io';

import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/models/daily_quest.dart';
import 'package:fitstreak/models/goal_config.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/services/pro_cache_service.dart';
import 'package:fitstreak/services/storage_service.dart';
import 'package:fitstreak/services/streak_repository.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:fitstreak/widgets/storage_failure_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mocktail/mocktail.dart';

import 'helpers/in_memory_secure_key_store.dart';

class _MockRepo extends Mock implements StreakRepository {}

class _MockStorageService extends Mock implements StorageService {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late InMemorySecureKeyStore keyStore;
  late StorageService storage;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('fitstreak_safety_');
    Hive.init(tempDir.path);
    keyStore = InMemorySecureKeyStore();
    storage = StorageService(keyStore: keyStore, retryDelay: Duration.zero);
    StorageService.setInstanceForTesting(storage);
  });

  tearDown(() async {
    StorageService.resetInstanceForTesting();
    await Hive.close();
    if (tempDir.existsSync()) {
      for (var i = 0; i < 5; i++) {
        try {
          tempDir.deleteSync(recursive: true);
          break;
        } on PathAccessException {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      }
    }
  });

  group('Cloud auto-recovery on storage failure', () {
    test('restores state from cloud backup when readRawState throws StorageKeyException', () async {
      final repo = _MockRepo();
      when(() => repo.readRawState())
          .thenThrow(const StorageKeyException('Keystore unavailable'));

      final cloudBackup = StreakState(
        xp: 1200,
        streakCount: 15,
        crystals: 200,
        userName: 'CloudHero',
      );

      final container = ProviderContainer(
        overrides: [
          streakRepositoryProvider.overrideWithValue(repo),
          cloudStateFetcherProvider.overrideWithValue(() async => cloudBackup),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      // User sees their cloud progress instead of wiped defaults.
      expect(container.read(streakProvider).xp, 1200);
      expect(container.read(streakProvider).userName, 'CloudHero');
      // Still stays in read-only loadFailed mode so local encrypted file isn't overwritten.
      expect(container.read(loadFailedProvider), isTrue);
      verifyNever(() => repo.writeStateWithBackup(any()));
    });

    test('enters loadFailed without writing when both Keystore and cloud recovery fail', () async {
      final repo = _MockRepo();
      when(() => repo.readRawState())
          .thenThrow(const StorageKeyException('Keystore unavailable'));

      final container = ProviderContainer(
        overrides: [
          streakRepositoryProvider.overrideWithValue(repo),
          cloudStateFetcherProvider.overrideWithValue(() async => null),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      expect(container.read(loadFailedProvider), isTrue);
      verifyNever(() => repo.writeStateWithBackup(any()));
    });

    test('retryLoadAndRecover recovers cleanly once Keystore becomes available', () async {
      final repo = _MockRepo();
      var attempts = 0;
      final now = DateTime.now();
      final saved = StreakState(
        xp: 650,
        userName: 'RecoveredUser',
        questDate: '${now.year}-${now.month}-${now.day}',
        lastGapProcessedDate: DateTime.utc(now.year, now.month, now.day),
        dailyQuests: [
          DailyQuest(id: 'q1', title: 'Q1', xpReward: 50),
          DailyQuest(id: 'q2', title: 'Q2', xpReward: 50),
          DailyQuest(id: 'q3', title: 'Q3', xpReward: 50),
        ],
      );
      when(() => repo.readRawState()).thenAnswer((_) async {
        attempts++;
        if (attempts == 1) {
          throw const StorageKeyException('Temporary Keystore error');
        }
        return saved.toJson();
      });

      final container = ProviderContainer(
        overrides: [
          streakRepositoryProvider.overrideWithValue(repo),
          cloudStateFetcherProvider.overrideWithValue(() async => null),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;
      expect(container.read(loadFailedProvider), isTrue);

      final recovered = await notifier.retryLoadAndRecover();
      expect(recovered, isTrue);
      expect(container.read(loadFailedProvider), isFalse);
      expect(container.read(streakProvider).xp, 650);
    });
  });

  group('StreakNotifier re-entrancy guards & loadFailed refusals', () {
    test('finishWorkout rejects concurrent double-submission', () async {
      final repo = _MockRepo();
      final writeCompleter = Completer<void>();
      final now = DateTime.now();
      final seeded = StreakState(
        questDate: '${now.year}-${now.month}-${now.day}',
        lastGapProcessedDate: DateTime.utc(now.year, now.month, now.day),
        dailyQuests: [
          DailyQuest(id: 'q1', title: 'Q1', xpReward: 50),
          DailyQuest(id: 'q2', title: 'Q2', xpReward: 50),
          DailyQuest(id: 'q3', title: 'Q3', xpReward: 50),
        ],
      );
      when(() => repo.readRawState()).thenAnswer((_) async => seeded.toJson());
      when(() => repo.writeStateWithBackup(any()))
          .thenAnswer((_) => writeCompleter.future);

      final container = ProviderContainer(
        overrides: [
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'google_play', billingEnabled: true),
          ),
          preloadedProStatusProvider.overrideWithValue(true),
          streakRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      final f1 = notifier.finishWorkout(120, 'first', type: 'Силовая');
      final f2 = notifier.finishWorkout(120, 'duplicate', type: 'Силовая');
      writeCompleter.complete();
      await Future.wait([f1, f2]);

      expect(container.read(streakProvider).sessions.length, 1);
      expect(container.read(streakProvider).totalWorkoutsCompleted, 1);
    });

    test('grantMonthlyProFreezesIfNeeded rejects concurrent double grant', () async {
      final repo = _MockRepo();
      final readMonthCompleter = Completer<String?>();
      final now = DateTime(2026, 12, 15);
      final seeded = StreakState(
        streakFreezes: 1,
        questDate: '${now.year}-${now.month}-${now.day}',
        lastGapProcessedDate: DateTime.utc(now.year, now.month, now.day),
        dailyQuests: [
          DailyQuest(id: 'q1', title: 'Q1', xpReward: 50),
          DailyQuest(id: 'q2', title: 'Q2', xpReward: 50),
          DailyQuest(id: 'q3', title: 'Q3', xpReward: 50),
        ],
      );
      when(() => repo.readRawState()).thenAnswer((_) async => seeded.toJson());
      when(() => repo.readProFreezesMonth())
          .thenAnswer((_) => readMonthCompleter.future);
      when(() => repo.writeProFreezesMonth(any())).thenAnswer((_) async {});
      when(() => repo.writeStateWithBackup(any())).thenAnswer((_) async {});

      final container = ProviderContainer(
        overrides: [
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'google_play', billingEnabled: true),
          ),
          preloadedProStatusProvider.overrideWithValue(true),
          streakRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      final g1 = notifier.grantMonthlyProFreezesIfNeeded(now: now);
      final g2 = notifier.grantMonthlyProFreezesIfNeeded(now: now);
      readMonthCompleter.complete(null);
      final results = await Future.wait([g1, g2]);

      expect(results.where((ok) => ok).length, 1);
      expect(container.read(streakProvider).streakFreezes, 3);
    });

    test('mutators refuse and emit storage warning event when loadFailed is true', () async {
      final repo = _MockRepo();
      when(() => repo.readRawState())
          .thenThrow(const StorageKeyException('Broken storage'));

      final container = ProviderContainer(
        overrides: [
          streakRepositoryProvider.overrideWithValue(repo),
          cloudStateFetcherProvider.overrideWithValue(() async => null),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;
      expect(container.read(loadFailedProvider), isTrue);

      final before = container.read(storageActionRefusedProvider);
      await notifier.finishWorkout(120, 'nope', type: 'Силовая');
      expect(await notifier.buyItem('freeze'), isFalse);
      expect(await notifier.repairStreak(), isFalse);
      expect(await notifier.claimAdReward(), isFalse);
      expect((await notifier.claimWeeklyGoalReward()).xp, 0);
      expect((await notifier.claimMonthlyGoalReward()).xp, 0);
      expect((await notifier.claimDailyMilestoneReward(3)).xp, 0);
      await notifier.updateGoalConfig(const GoalConfig(weeklyWorkoutsTarget: 5));

      expect(container.read(storageActionRefusedProvider), greaterThan(before));
      verifyNever(() => repo.writeStateWithBackup(any()));
    });
  });

  group('StorageFailureBanner widget', () {
    testWidgets('renders 3 actions and handles Restore/Copy/Reset callbacks', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _MockRepo();
      final mockStorage = _MockStorageService();
      when(() => repo.readRawState())
          .thenThrow(const StorageKeyException('Keystore failure'));
      when(() => repo.readBackupState()).thenAnswer((_) async => {'xp': 42});
      when(() => repo.clearAll(clearOwner: any(named: 'clearOwner')))
          .thenAnswer((_) async {});
      when(() => repo.writeStateWithBackup(any())).thenAnswer((_) async {});
      when(() => mockStorage.resetSecureBox()).thenAnswer((_) async {});

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            streakRepositoryProvider.overrideWithValue(repo),
            storageServiceProvider.overrideWithValue(mockStorage),
            cloudStateFetcherProvider.overrideWithValue(() async => null),
          ],
          child: MaterialApp(
            locale: const Locale('ru'),
            supportedLocales: const [Locale('ru'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: AppTheme.light(),
            home: const Scaffold(
              body: SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: StorageFailureBanner(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Восстановить'), findsOneWidget);
      expect(find.text('Скопировать бэкап'), findsOneWidget);
      expect(find.text('Сбросить локальные данные'), findsOneWidget);
      // Must NOT tell user to restore via broken importJson advice.
      expect(find.textContaining('импорт'), findsNothing);

      await tester.tap(find.text('Восстановить'));
      await tester.pumpAndSettle();
      expect(find.text('Не удалось восстановить данные'), findsOneWidget);

      String? copiedText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map?)?['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );

      await tester.tap(find.text('Скопировать бэкап'));
      await tester.pumpAndSettle();
      expect(copiedText, contains('"xp": 42'));
      expect(find.text('Бэкап скопирован'), findsOneWidget);

      await tester.tap(find.text('Сбросить локальные данные'));
      await tester.pumpAndSettle();
      expect(find.text('Сбросить'), findsOneWidget);
      await tester.tap(find.text('Сбросить'));
      await tester.pumpAndSettle();
      verify(() => mockStorage.resetSecureBox()).called(1);
      verify(() => repo.clearAll(clearOwner: true)).called(1);
    });
  });
}
