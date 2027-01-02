import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mocktail/mocktail.dart';

import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/models/daily_quest.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/services/pro_cache_service.dart';
import 'package:fitstreak/services/storage_service.dart';
import 'package:fitstreak/services/streak_repository.dart';

import 'helpers/in_memory_secure_key_store.dart';

class MockStreakRepository extends Mock implements StreakRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('StreakRepository (Hive)', () {
    late Directory tempDir;
    late StreakRepository repo;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('fitstreak_repo_test_');
      Hive.init(tempDir.path);
      StorageService.setInstanceForTesting(
        StorageService(keyStore: InMemorySecureKeyStore(), retryDelay: Duration.zero),
      );
      repo = StreakRepository();
    });

    tearDown(() async {
      StorageService.resetInstanceForTesting();
      await Hive.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('returns nulls initially when box is empty', () async {
      expect(await repo.readRawState(), isNull);
      expect(await repo.readBackupState(), isNull);
      expect(await repo.readLastOwner(), isNull);
      expect(await repo.readProFreezesMonth(), isNull);
    });

    test('writeStateWithBackup saves state and rotates previous state to backup', () async {
      final first = {'xp': 100, 'user_name': 'First'};
      final second = {'xp': 250, 'user_name': 'Second'};

      await repo.writeStateWithBackup(first);
      expect(await repo.readRawState(), first);
      expect(await repo.readBackupState(), isNull);

      await repo.writeStateWithBackup(second);
      expect(await repo.readRawState(), second);
      expect(await repo.readBackupState(), first);
    });

    test('writeBackupState writes backup without overwriting raw state', () async {
      final box = await StorageService.open();
      await box.put(StreakRepository.stateKey, 'corrupt-raw');

      await repo.writeBackupState('corrupt-raw');

      expect(await repo.readRawState(), 'corrupt-raw');
      expect(await repo.readBackupState(), 'corrupt-raw');
    });

    test('read/write owner, prevOwnerBackup, and proFreezesMonth', () async {
      await repo.writeLastOwner('uid_1');
      expect(await repo.readLastOwner(), 'uid_1');

      await repo.writeStateWithBackup({'xp': 42});
      await repo.writePrevOwnerBackup();

      final box = await StorageService.open();
      expect(box.get(StreakRepository.prevOwnerKey), {'xp': 42});

      await repo.writeProFreezesMonth('2026-12');
      expect(await repo.readProFreezesMonth(), '2026-12');
    });

    test('clearAll deletes data keys and respects clearOwner flag', () async {
      await repo.writeStateWithBackup({'xp': 10});
      await repo.writeStateWithBackup({'xp': 20});
      await repo.writePrevOwnerBackup();
      await repo.writeLastOwner('uid_keep');

      await repo.clearAll(clearOwner: false);
      expect(await repo.readRawState(), isNull);
      expect(await repo.readBackupState(), isNull);
      final box = await StorageService.open();
      expect(box.get(StreakRepository.prevOwnerKey), isNull);
      expect(await repo.readLastOwner(), 'uid_keep');

      await repo.clearAll(clearOwner: true);
      expect(await repo.readLastOwner(), isNull);
    });
  });

  group('StreakRepository with ProviderScope overrides & mocktail', () {
    testWidgets('StreakNotifier reads and writes through mocked StreakRepository', (tester) async {
      final mockRepo = MockStreakRepository();
      final now = DateTime.now();
      final seeded = StreakState(
        xp: 512,
        streakCount: 4,
        streakFreezes: 1,
        userName: 'MockedAthlete',
        questDate: '${now.year}-${now.month}-${now.day}',
        lastGapProcessedDate: DateTime.utc(now.year, now.month, now.day),
        dailyQuests: [
          DailyQuest(id: 'q1', title: 'Q1', xpReward: 50),
          DailyQuest(id: 'q2', title: 'Q2', xpReward: 50),
          DailyQuest(id: 'q3', title: 'Q3', xpReward: 50),
        ],
      );

      when(() => mockRepo.readRawState()).thenAnswer((_) async => seeded.toJson());
      when(() => mockRepo.writeStateWithBackup(any())).thenAnswer((_) async {});
      when(() => mockRepo.readProFreezesMonth()).thenAnswer((_) async => null);
      when(() => mockRepo.writeProFreezesMonth(any())).thenAnswer((_) async {});

      late WidgetRef capturedRef;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storeConfigProvider.overrideWithValue(
              const StoreConfig(channel: 'google_play', billingEnabled: true),
            ),
            preloadedProStatusProvider.overrideWithValue(true),
            streakRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) {
                capturedRef = ref;
                final state = ref.watch(streakProvider);
                return Text('${state.userName}:${state.xp}');
              },
            ),
          ),
        ),
      );

      final notifier = capturedRef.read(streakProvider.notifier);
      await notifier.ready;
      await tester.pump();

      expect(find.text('MockedAthlete:512'), findsOneWidget);
      verify(() => mockRepo.readRawState()).called(1);

      final granted = await notifier.grantMonthlyProFreezesIfNeeded(
        now: DateTime(2026, 12, 16),
      );
      expect(granted, isTrue);
      expect(capturedRef.read(streakProvider).streakFreezes, 3);

      verify(() => mockRepo.readProFreezesMonth()).called(1);
      verify(() => mockRepo.writeProFreezesMonth('2026-12')).called(1);
      verify(() => mockRepo.writeStateWithBackup(any())).called(greaterThanOrEqualTo(1));
    });
  });
}
