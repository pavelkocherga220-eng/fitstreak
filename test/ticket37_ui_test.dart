import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/models/course.dart';
import 'package:fitstreak/models/daily_quest.dart';
import 'package:fitstreak/models/exercise.dart';
import 'package:fitstreak/models/goal_config.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/workout_lesson.dart';
import 'package:fitstreak/providers/course_provider.dart';
import 'package:fitstreak/screens/goals_screen.dart';
import 'package:fitstreak/screens/path_screen.dart';
import 'package:fitstreak/screens/shop_screen.dart';
import 'package:fitstreak/services/storage_service.dart';
import 'package:fitstreak/services/streak_repository.dart';
import 'package:fitstreak/theme/app_theme.dart';

import 'helpers/in_memory_secure_key_store.dart';

class _SlowBuyRepo implements StreakRepository {
  Map<String, dynamic>? raw;
  dynamic backup;
  int writes = 0;

  @override
  Future<void> clearAll({bool clearOwner = true}) async {
    raw = null;
  }

  @override
  Future<dynamic> readBackupState() async => backup;

  @override
  Future<String?> readLastOwner() async => null;

  @override
  Future<String?> readProFreezesMonth() async => null;

  @override
  Future<dynamic> readRawState() async => raw;

  @override
  Future<void> writeBackupState(dynamic data) async {
    backup = data;
  }

  @override
  Future<void> writeLastOwner(String uid) async {}

  @override
  Future<void> writePrevOwnerBackup([dynamic data]) async {}

  @override
  Future<void> writeProFreezesMonth(String monthKey) async {}

  @override
  Future<void> writeStateWithBackup(Map<String, dynamic> data) async {
    writes++;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    raw = Map<String, dynamic>.from(data);
  }
}

Widget _wrap({
  required StreakRepository repo,
  required Widget child,
  CourseCatalog? catalog,
  StoreConfig storeConfig = const StoreConfig(
    channel: 'rustore',
    billingEnabled: false,
  ),
}) {
  return ProviderScope(
    overrides: [
      streakRepositoryProvider.overrideWithValue(repo),
      storeConfigProvider.overrideWithValue(storeConfig),
      if (catalog != null)
        courseCatalogProvider.overrideWith((ref) async => catalog),
    ],
    child: MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('ru'), Locale('en')],
      locale: const Locale('ru'),
      home: child,
    ),
  );
}

void main() {
  late Directory hiveDir;

  setUp(() async {
    hiveDir = await Directory.systemTemp.createTemp('fitstreak_t37_ui_');
    Hive.init(hiveDir.path);
    StorageService.setInstanceForTesting(
      StorageService(
        keyStore: InMemorySecureKeyStore(),
        retryDelay: Duration.zero,
      ),
    );
    await StorageService.open();
  });

  tearDown(() async {
    StorageService.resetInstanceForTesting();
    await Hive.close();
    if (hiveDir.existsSync()) {
      await hiveDir.delete(recursive: true);
    }
  });

  testWidgets('GoalsScreen unifies daily quests, Weekly Challenge, and weekly workout schedule in daily mode', (tester) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repo = _SlowBuyRepo()
      ..raw = StreakState(
        streakCount: 4,
        goalConfig: const GoalConfig(
          streakMode: StreakMode.daily,
          weeklyWorkoutsTarget: 4,
        ),
        dailyQuests: [
          DailyQuest(id: 'lesson_1', title: 'Пройди 1 урок на карте пути', xpReward: 60),
        ],
        plannedWorkouts: const {0: 'Силовая', 2: 'Кардио'},
      ).toJson();

    await tester.pumpWidget(_wrap(repo: repo, child: const GoalsScreen(showBackButton: false)));
    await tester.pumpAndSettle();

    expect(find.text('КВЕСТЫ ДНЯ'), findsOneWidget);
    expect(find.text('Недельный челлендж'), findsOneWidget);
    expect(find.text('+150 XP · 25'), findsOneWidget);
    expect(find.text('Расписание тренировок'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ShopScreen shows freeze cap (x1 / 2), 30-min XP boost, and blocks double-tap spend', (tester) async {
    final repo = _SlowBuyRepo()
      ..raw = const StreakState(crystals: 1000, streakFreezes: 1).toJson();

    await tester.pumpWidget(
      _wrap(
        repo: repo,
        child: const ShopScreen(
          primaryColor: AppColors.primary,
          secondaryColor: AppColors.success,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('×1 / 2'), findsOneWidget);
    expect(find.textContaining('30 минут'), findsOneWidget);

    final freezePriceBtn = find.text('250');
    expect(freezePriceBtn, findsOneWidget);

    // Double-tap rapidly on buy freeze
    await tester.tap(freezePriceBtn);
    await tester.tap(freezePriceBtn);
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pump(const Duration(milliseconds: 300));

    // Only one purchase should have succeeded (1000 - 250 = 750, freezes = 2)
    expect(find.text('750'), findsOneWidget);
    expect(find.text('×2 / 2'), findsOneWidget);
  });

  testWidgets('PathScreen repair banner uses RemoteConfig streakRepairCost (500)', (tester) async {
    const ex = Exercise(
      id: 'ex1',
      name: 'Test',
      muscleGroup: 'Core',
      tips: ['Tip'],
    );
    const lesson = WorkoutLesson(
      id: 'l1',
      title: 'Day 1',
      subtitle: 'Sub',
      workoutType: 'Силовая',
      xpReward: 50,
      steps: [LessonStep(exerciseId: 'ex1', workSeconds: 30, restSeconds: 10)],
    );
    const catalog = CourseCatalog(
      exercises: {'ex1': ex},
      emergencyLesson: lesson,
      courses: [
        Course(
          id: 'starter_habit',
          title: 'Starter',
          description: 'Sub',
          level: 'Beginner',
          goalTag: 'habit',
          isPro: false,
          lessons: [lesson],
        ),
      ],
    );
    final repo = _SlowBuyRepo()
      ..raw = StreakState(
        streakCount: 0,
        lostStreakCount: 9,
        streakLostAt: DateTime.now().subtract(const Duration(hours: 2)),
        crystals: 200,
      ).toJson();

    await tester.pumpWidget(
      _wrap(
        repo: repo,
        catalog: catalog,
        child: const PathScreen(
          primaryColor: AppColors.primary,
          secondaryColor: AppColors.success,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.textContaining('Восстановить за 500'), findsOneWidget);
  });
}
