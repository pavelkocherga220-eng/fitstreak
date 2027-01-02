import 'dart:io';

import 'package:clock/clock.dart';
import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/models/course.dart';
import 'package:fitstreak/models/course_chest.dart';
import 'package:fitstreak/models/custom_interval.dart';
import 'package:fitstreak/models/daily_quest.dart';
import 'package:fitstreak/models/exercise.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/streak_wager.dart';
import 'package:fitstreak/models/workout_lesson.dart';
import 'package:fitstreak/providers/course_provider.dart';
import 'package:fitstreak/providers/streak_cloud_sync.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/course_detail_screen.dart';
import 'package:fitstreak/screens/home_screen.dart';
import 'package:fitstreak/screens/path_screen.dart';
import 'package:fitstreak/screens/workout_player_screen.dart';
import 'package:fitstreak/services/storage_service.dart';
import 'package:fitstreak/services/streak_repository.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:fitstreak/widgets/crystal_shop_pill.dart';
import 'package:fitstreak/widgets/victory_ritual_overlay.dart';
import 'package:fitstreak/widgets/victory_story_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'helpers/hive_test_cleanup.dart';
import 'helpers/in_memory_secure_key_store.dart';

class _InMemoryRepo implements StreakRepository {
  Map<String, dynamic>? raw;
  dynamic backup;
  String? owner;
  String? proMonth;
  Duration writeDelay = Duration.zero;
  int writes = 0;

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
    if (writeDelay > Duration.zero) {
      await Future<void>.delayed(writeDelay);
    }
    writes++;
    backup = raw == null ? null : Map<String, dynamic>.from(raw!);
    raw = Map<String, dynamic>.from(data);
  }
}

class _ThrowingRepo extends _InMemoryRepo {
  @override
  Future<dynamic> readRawState() async {
    throw const StorageKeyException('corrupted keystore');
  }
}

Course _buildTenLessonCourse({String id = 'starter_habit', bool isPro = false}) {
  return Course(
    id: id,
    title: 'Test Course',
    description: 'Desc',
    level: 'Beginner',
    goalTag: 'habit',
    isPro: isPro,
    lessons: [
      for (var i = 1; i <= 10; i++)
        WorkoutLesson(
          id: '${id}_d$i',
          title: 'Day $i',
          subtitle: 'Sub $i',
          workoutType: 'Силовая',
          xpReward: 50,
          steps: const [
            LessonStep(exerciseId: 'ex1', workSeconds: 30, restSeconds: 10),
          ],
        ),
    ],
  );
}

void main() {
  group('Ticket #52 Slice 1: CourseChest catalog & StreakState persistence', () {
    test('generates deterministic chest every 5th lesson with 15/20/25 crystals', () {
      final course = _buildTenLessonCourse(id: 'starter_habit');
      final fifteenCourse = Course(
        id: 'big_course',
        title: 'Big',
        description: 'Desc',
        level: 'Beginner',
        goalTag: 'habit',
        lessons: [
          for (var i = 1; i <= 15; i++)
            WorkoutLesson(
              id: 'big_d$i',
              title: 'Day $i',
              subtitle: 'Sub',
              workoutType: 'Силовая',
              xpReward: 50,
              steps: const [
                LessonStep(exerciseId: 'ex1', workSeconds: 30, restSeconds: 10),
              ],
            ),
        ],
      );

      final chests10 = chestsForCourse(course);
      expect(chests10.length, 2);
      expect(chests10[0].id, 'course_starter_habit_chest_1');
      expect(chests10[0].lessonId, 'starter_habit_d5');
      expect(chests10[0].lessonNumber, 5);
      expect(chests10[0].milestoneIndex, 1);
      expect(chests10[0].rewardCrystals, 15);
      expect(chests10[0].rarity, ChestRarity.rare);

      expect(chests10[1].id, 'course_starter_habit_chest_2');
      expect(chests10[1].lessonId, 'starter_habit_d10');
      expect(chests10[1].lessonNumber, 10);
      expect(chests10[1].milestoneIndex, 2);
      expect(chests10[1].rewardCrystals, 20);
      expect(chests10[1].rarity, ChestRarity.epic);

      final chests15 = chestsForCourse(fifteenCourse);
      expect(chests15.length, 3);
      expect(chests15[2].id, 'course_big_course_chest_3');
      expect(chests15[2].milestoneIndex, 3);
      expect(chests15[2].rewardCrystals, 25);
      expect(chests15[2].rarity, ChestRarity.legendary);

      // Lookup by lesson index
      expect(chestAtLessonIndex(course, 3), isNull);
      expect(chestAtLessonIndex(course, 4)?.id, 'course_starter_habit_chest_1');
      expect(chestAtLessonIndex(course, 9)?.id, 'course_starter_habit_chest_2');
    });

    test('StreakState defaults claimedCourseChestIds to empty and round-trips JSON', () {
      final legacy = StreakState.fromJson(const {'xp': 120, 'crystals': 40});
      expect(legacy.claimedCourseChestIds, isEmpty);

      const state = StreakState(
        claimedCourseChestIds: {
          'course_starter_habit_chest_1',
          'course_starter_habit_chest_2',
        },
      );
      final json = state.toJson();
      expect(
        json['claimed_course_chest_ids'],
        unorderedEquals([
          'course_starter_habit_chest_1',
          'course_starter_habit_chest_2',
        ]),
      );

      final decoded = StreakState.fromJson(json);
      expect(
        decoded.claimedCourseChestIds,
        equals({
          'course_starter_habit_chest_1',
          'course_starter_habit_chest_2',
        }),
      );
    });
  });

  group('Ticket #52 Slice 2: StreakNotifier.claimCourseChest & cloud sync', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('fitstreak_t52_s2_');
      Hive.init(tempDir.path);
      StorageService.setInstanceForTesting(
        StorageService(
          keyStore: InMemorySecureKeyStore(),
          retryDelay: Duration.zero,
        ),
      );
    });

    tearDown(() async {
      await Hive.close();
      StorageService.resetInstanceForTesting();
      await safeDeleteTempDir(tempDir);
    });

    test('gates claim until 5th lesson completed, grants once, and guards concurrent calls', () async {
      final course = _buildTenLessonCourse(id: 'starter_habit');
      final chest1 = chestsForCourse(course)[0];
      final repo = _InMemoryRepo()
        ..raw = const StreakState(crystals: 100).toJson()
        ..writeDelay = const Duration(milliseconds: 30);

      final container = ProviderContainer(
        overrides: [
          streakRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      // Locked before 5th lesson is completed
      final lockedRes = await notifier.claimCourseChest(chest1);
      expect(lockedRes.claimed, isFalse);
      expect(lockedRes.crystals, 0);
      expect(container.read(streakProvider).crystals, 100);

      // Complete 5th lesson -> unlock chest
      notifier.markLessonCompleted(chest1.lessonId);
      final results = await Future.wait([
        notifier.claimCourseChest(chest1),
        notifier.claimCourseChest(chest1),
      ]);

      final claimedCount = results.where((r) => r.claimed).length;
      expect(claimedCount, 1);
      expect(container.read(streakProvider).crystals, 115);
      expect(
        container.read(streakProvider).claimedCourseChestIds,
        contains(chest1.id),
      );

      // Second sequential attempt is also rejected
      final repeat = await notifier.claimCourseChest(chest1);
      expect(repeat.claimed, isFalse);
      expect(container.read(streakProvider).crystals, 115);
    });

    test('refuses claimCourseChest when storage load failed', () async {
      final course = _buildTenLessonCourse(id: 'starter_habit');
      final chest1 = chestsForCourse(course)[0];
      final container = ProviderContainer(
        overrides: [
          streakRepositoryProvider.overrideWithValue(_ThrowingRepo()),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      expect(notifier.loadFailed, isTrue);
      final res = await notifier.claimCourseChest(chest1);
      expect(res.claimed, isFalse);
      expect(res.crystals, 0);
    });

    test('StreakCloudSync protects claimed_course_chest_ids in serverEconomyFields', () {
      expect(
        StreakCloudSync.serverEconomyFields,
        contains('claimed_course_chest_ids'),
      );
      final state = const StreakState(
        claimedCourseChestIds: {'course_starter_habit_chest_1'},
      );
      final clientPayload = StreakCloudSync.buildClientCloudPayload(
        state,
        isCreate: false,
        includeEconomy: false,
      );
      expect(clientPayload.containsKey('claimed_course_chest_ids'), isFalse);

      final sparkPayload = StreakCloudSync.buildClientCloudPayload(
        state,
        isCreate: false,
        includeEconomy: true,
      );
      expect(
        sparkPayload['claimed_course_chest_ids'],
        equals(['course_starter_habit_chest_1']),
      );
    });
  });

  group('Ticket #52 Slice 3: CrystalShopPill indicator dot for course chests', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('fitstreak_t52_s3_');
      Hive.init(tempDir.path);
      StorageService.setInstanceForTesting(
        StorageService(
          keyStore: InMemorySecureKeyStore(),
          retryDelay: Duration.zero,
        ),
      );
    });

    tearDown(() async {
      await Hive.close();
      StorageService.resetInstanceForTesting();
      await safeDeleteTempDir(tempDir);
    });

    testWidgets('lights up CrystalShopPill indicator dot when a course chest is claimable and clears after claim', (tester) async {
      final course = _buildTenLessonCourse(id: 'starter_habit');
      final chest1 = chestsForCourse(course)[0];
      final catalog = CourseCatalog(
        exercises: const {
          'ex1': Exercise(
            id: 'ex1',
            name: 'Squat',
            muscleGroup: 'Legs',
            tips: ['Tip'],
          ),
        },
        courses: [course],
        emergencyLesson: course.lessons.first,
      );
      final repo = _InMemoryRepo()
        ..raw = StreakState(
          crystals: 0,
          completedLessonIds: {chest1.lessonId},
        ).toJson();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            streakRepositoryProvider.overrideWithValue(repo),
            storeConfigProvider.overrideWithValue(
              const StoreConfig(channel: 'rustore', billingEnabled: false),
            ),
            courseCatalogProvider.overrideWith((ref) async => catalog),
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
            home: const Scaffold(
              body: Center(child: CrystalShopPill()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('crystal_shop_indicator_dot')), findsOneWidget);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(CrystalShopPill)),
      );
      await container.read(streakProvider.notifier).claimCourseChest(chest1);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('crystal_shop_indicator_dot')), findsNothing);
    });

    testWidgets(
      'keeps CrystalShopPill indicator dot lit for both timed chests (#48) and course chests (#52)',
      (tester) async {
        final now = DateTime(2026, 4, 1, 19, 0);
        final course = _buildTenLessonCourse(id: 'starter_habit');
        final chest1 = chestsForCourse(course)[0];
        final catalog = CourseCatalog(
          exercises: const {
            'ex1': Exercise(
              id: 'ex1',
              name: 'Squat',
              muscleGroup: 'Legs',
              tips: ['Tip'],
            ),
          },
          courses: [course],
          emergencyLesson: course.lessons.first,
        );
        final repo = _InMemoryRepo()
          ..raw = StreakState(
            crystals: 0,
            completedLessonIds: {chest1.lessonId},
            nightOwlChest: TimedChest(
              kind: TimedChestKind.nightOwl,
              unlockedAt: DateTime(2026, 4, 1, 8, 30),
              availableFrom: DateTime(2026, 4, 1, 18, 0),
              availableUntil: DateTime(2026, 4, 2, 0, 0),
            ),
          ).toJson();

        await withClock(Clock.fixed(now), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                streakRepositoryProvider.overrideWithValue(repo),
                storeConfigProvider.overrideWithValue(
                  const StoreConfig(channel: 'rustore', billingEnabled: false),
                ),
                courseCatalogProvider.overrideWith((ref) async => catalog),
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
                home: const Scaffold(
                  body: Center(child: CrystalShopPill()),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 200));

          expect(find.byKey(const Key('crystal_shop_indicator_dot')), findsOneWidget);

          final container = ProviderScope.containerOf(
            tester.element(find.byType(CrystalShopPill)),
          );
          // Claiming only the course chest keeps dot lit because timed chest is still open
          await container.read(streakProvider.notifier).claimCourseChest(chest1);
          await tester.pump(const Duration(milliseconds: 200));
          expect(find.byKey(const Key('crystal_shop_indicator_dot')), findsOneWidget);

          // Claiming the timed chest clears the dot completely
          await container
              .read(streakProvider.notifier)
              .claimTimedChest(TimedChestKind.nightOwl);
          await tester.pump(const Duration(milliseconds: 200));
          expect(find.byKey(const Key('crystal_shop_indicator_dot')), findsNothing);
        });
      },
    );
  });

  group('Ticket #52 Slice 5: CourseDetailScreen & PathScreen mini-map chests', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('fitstreak_t52_s5_');
      Hive.init(tempDir.path);
      StorageService.setInstanceForTesting(
        StorageService(
          keyStore: InMemorySecureKeyStore(),
          retryDelay: Duration.zero,
        ),
      );
    });

    tearDown(() async {
      await Hive.close();
      StorageService.resetInstanceForTesting();
      await safeDeleteTempDir(tempDir);
    });

    CourseCatalog catalogFor(Course course) => CourseCatalog(
          exercises: const {
            'ex1': Exercise(
              id: 'ex1',
              name: 'Squat',
              muscleGroup: 'Legs',
              tips: ['Back straight'],
            ),
          },
          courses: [course],
          emergencyLesson: course.lessons.first,
        );

    testWidgets(
      'CourseDetailScreen shows chests every 5th lesson, gates locked, and opens via ChestOpeningDialog once',
      (tester) async {
        final course = _buildTenLessonCourse(id: 'starter_habit');
        final catalog = catalogFor(course);
        final repo = _InMemoryRepo()
          ..raw = StreakState(
            crystals: 50,
            activeCourseId: 'starter_habit',
            completedLessonIds: {
              'starter_habit_d1',
              'starter_habit_d2',
              'starter_habit_d3',
              'starter_habit_d4',
              'starter_habit_d5',
            },
          ).toJson()
          ..writeDelay = const Duration(milliseconds: 25);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              streakRepositoryProvider.overrideWithValue(repo),
              storeConfigProvider.overrideWithValue(
                const StoreConfig(channel: 'rustore', billingEnabled: false),
              ),
              courseCatalogProvider.overrideWith((ref) async => catalog),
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
              home: CourseDetailScreen(course: course, catalog: catalog),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final chest1Card = find.byKey(
          const Key('course_chest_card_course_starter_habit_chest_1'),
        );
        await tester.scrollUntilVisible(chest1Card, 200);
        await tester.ensureVisible(chest1Card);
        await tester.pumpAndSettle();
        expect(chest1Card, findsOneWidget);

        // Tap unlocked chest 1 twice quickly (re-entrancy guard!)
        await tester.tap(chest1Card);
        await tester.tap(chest1Card, warnIfMissed: false);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        // ChestOpeningDialog appears
        final stage = find.byKey(const ValueKey('chest_stage'));
        expect(stage, findsOneWidget);
        await tester.tap(stage);
        await tester.pump();
        for (var i = 0; i < 20; i++) {
          if (find.text('Продолжить').evaluate().isNotEmpty) break;
          await tester.pump(const Duration(milliseconds: 150));
        }
        expect(find.text('+0 XP'), findsNothing);
        await tester.tap(find.text('Продолжить'));
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(CourseDetailScreen)),
        );
        expect(container.read(streakProvider).crystals, 65);
        expect(
          container.read(streakProvider).claimedCourseChestIds,
          contains('course_starter_habit_chest_1'),
        );

        // Locked chest 2 cannot be claimed
        final chest2Card = find.byKey(
          const Key('course_chest_card_course_starter_habit_chest_2'),
        );
        await tester.scrollUntilVisible(chest2Card, 200);
        await tester.ensureVisible(chest2Card);
        await tester.pumpAndSettle();
        expect(chest2Card, findsOneWidget);
        await tester.tap(chest2Card);
        await tester.pumpAndSettle();
        expect(container.read(streakProvider).crystals, 65);
        expect(find.byKey(const ValueKey('chest_stage')), findsNothing);
      },
    );

    testWidgets(
      'PathScreen mini-map renders chest node on 5th lesson and opens via ChestOpeningDialog when ready',
      (tester) async {
        final course = _buildTenLessonCourse(id: 'starter_habit');
        final catalog = catalogFor(course);
        final repo = _InMemoryRepo()
          ..raw = StreakState(
            crystals: 20,
            activeCourseId: 'starter_habit',
            completedLessonIds: {
              'starter_habit_d1',
              'starter_habit_d2',
              'starter_habit_d3',
              'starter_habit_d4',
              'starter_habit_d5',
            },
          ).toJson();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              streakRepositoryProvider.overrideWithValue(repo),
              storeConfigProvider.overrideWithValue(
                const StoreConfig(channel: 'rustore', billingEnabled: false),
              ),
              courseCatalogProvider.overrideWith((ref) async => catalog),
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
              home: PathScreen(
                primaryColor: AppColors.primary,
                secondaryColor: AppColors.success,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        final miniChest = find.byKey(
          const Key('path_map_chest_course_starter_habit_chest_1'),
        );
        await tester.ensureVisible(miniChest);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(miniChest, findsOneWidget);

        await tester.tap(miniChest);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        final stage = find.byKey(const ValueKey('chest_stage'));
        expect(stage, findsOneWidget);
        await tester.tap(stage);
        await tester.pump();
        for (var i = 0; i < 20; i++) {
          if (find.text('Продолжить').evaluate().isNotEmpty) break;
          await tester.pump(const Duration(milliseconds: 150));
        }
        await tester.tap(find.text('Продолжить'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        final container = ProviderScope.containerOf(
          tester.element(find.byType(PathScreen)),
        );
        expect(container.read(streakProvider).crystals, 35);
        expect(
          container.read(streakProvider).claimedCourseChestIds,
          contains('course_starter_habit_chest_1'),
        );
      },
    );
  });

  group('Ticket #52 Slice 6: VictoryRitualOverlay behavior', () {
    testWidgets(
      'animates streak N -> N+1, +XP roll-up, quest/chest summary, and auto-advances after 2.2s',
      (tester) async {
        var completed = false;
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('ru'),
            supportedLocales: const [Locale('ru'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: AppTheme.dark(),
            home: VictoryRitualOverlay(
              previousStreak: 4,
              streakCount: 5,
              isWeeklyStreak: false,
              earnedXp: 120,
              boostApplied: true,
              completedQuestsCount: 2,
              readyChestsCount: 1,
              unlockedCourseChestCrystals: 15,
              leveledUp: true,
              currentLevel: 3,
              onCompleted: () => completed = true,
            ),
          ),
        );

        // Initially shows previousStreak (4) and +0 XP before ignition/roll-up finishes
        expect(find.byKey(const Key('victory_ritual_overlay')), findsOneWidget);
        expect(find.byKey(const Key('victory_ritual_flame')), findsOneWidget);
        expect(find.text('4'), findsOneWidget);
        expect(find.text('+0 XP'), findsOneWidget);
        expect(find.textContaining('2'), findsWidgets);
        expect(find.textContaining('+15'), findsOneWidget);
        expect(completed, isFalse);

        // Mid-way past ignition (1200ms): shows N+1 (5) and partial XP
        await tester.pump(const Duration(milliseconds: 1200));
        expect(find.text('5'), findsOneWidget);
        expect(completed, isFalse);

        // Completes by 2200ms
        await tester.pump(const Duration(milliseconds: 1100));
        expect(completed, isTrue);
      },
    );

    testWidgets('single tap anywhere skips ritual immediately with zero delay', (tester) async {
      var completedCalls = 0;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          supportedLocales: const [Locale('ru'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: AppTheme.light(),
          home: VictoryRitualOverlay(
            previousStreak: 9,
            streakCount: 10,
            isWeeklyStreak: false,
            earnedXp: 80,
            onCompleted: () => completedCalls++,
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 100));
      expect(completedCalls, 0);

      await tester.tap(find.byKey(const Key('victory_ritual_overlay')));
      expect(completedCalls, 1);

      // Subsequent tap or remaining timer never fires twice
      await tester.tap(find.byKey(const Key('victory_ritual_overlay')));
      await tester.pump(const Duration(milliseconds: 2500));
      expect(completedCalls, 1);
    });

    testWidgets('respects MediaQuery.disableAnimationsOf(context) with short transition', (tester) async {
      var completedCalls = 0;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            locale: const Locale('ru'),
            supportedLocales: const [Locale('ru'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: AppTheme.dark(),
            home: VictoryRitualOverlay(
              previousStreak: 2,
              streakCount: 3,
              isWeeklyStreak: false,
              earnedXp: 60,
              onCompleted: () => completedCalls++,
            ),
          ),
        ),
      );

      expect(find.text('3'), findsOneWidget);
      expect(find.text('+60 XP'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 150));
      expect(completedCalls, 1);
    });
  });

  group('Ticket #52 Slice 7: Ritual -> VictoryStoryCard integration (lesson & free timer)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('fitstreak_t52_s7_');
      Hive.init(tempDir.path);
      StorageService.setInstanceForTesting(
        StorageService(
          keyStore: InMemorySecureKeyStore(),
          retryDelay: Duration.zero,
        ),
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      for (final name in const [
        'dexterous.com/flutter/local_notifications',
        'com.ryanheise.just_audio.methods',
        'com.ryanheise.audio_session',
        'flutter_tts',
        'vibration',
        'dev.fluttercommunity.plus/wakelock_plus',
        'home_widget',
        'home_widget/updates',
      ]) {
        messenger.setMockMethodCallHandler(MethodChannel(name), (call) async {
          if (call.method == 'pendingNotificationRequests') return <dynamic>[];
          if (name == 'com.ryanheise.just_audio.methods') {
            return <String, dynamic>{};
          }
          return null;
        });
      }
    });

    tearDown(() async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      for (final name in const [
        'dexterous.com/flutter/local_notifications',
        'com.ryanheise.just_audio.methods',
        'com.ryanheise.audio_session',
        'flutter_tts',
        'vibration',
        'dev.fluttercommunity.plus/wakelock_plus',
        'home_widget',
        'home_widget/updates',
      ]) {
        messenger.setMockMethodCallHandler(MethodChannel(name), null);
      }
      await Hive.close();
      StorageService.resetInstanceForTesting();
      await safeDeleteTempDir(tempDir);
    });

    testWidgets(
      'free timer saves session before ritual and single tap reveals VictoryStoryCard with frame & bg',
      (tester) async {
        final repo = _InMemoryRepo()
          ..raw = const StreakState(
            streakCount: 3,
            selectedWorkoutType: 'Силовая',
            customCircuit: [
              CustomInterval(name: 'Приседания', workSeconds: 30, restSeconds: 10),
            ],
            ownedCosmetics: ['frame_ember', 'victory_bg_neon_grid'],
            equippedFrameId: 'frame_ember',
            equippedVictoryBgId: 'victory_bg_neon_grid',
          ).toJson();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              streakRepositoryProvider.overrideWithValue(repo),
              storeConfigProvider.overrideWithValue(
                const StoreConfig(channel: 'rustore', billingEnabled: false),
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
              home: const StreakHomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(StreakHomeScreen)),
        );

        await tester.tap(find.text('Начать тренировку'));
        await tester.pump();
        for (var i = 0; i < 18; i++) {
          await tester.pump(const Duration(seconds: 1));
        }

        await tester.tap(find.text('Завершить'));
        await tester.pump();
        for (var i = 0; i < 10; i++) {
          if (find.byKey(const Key('victory_ritual_overlay')).evaluate().isNotEmpty) {
            break;
          }
          await tester.pump(const Duration(milliseconds: 100));
        }

        // Persisted BEFORE ritual/summary!
        expect(container.read(streakProvider).sessions.length, 1);
        expect(container.read(streakProvider).streakCount, 4);

        // VictoryRitualOverlay is active now
        expect(find.byKey(const Key('victory_ritual_overlay')), findsOneWidget);
        expect(find.byType(VictoryStoryCard), findsNothing);

        // Single tap immediately skips ritual and reveals VictoryStoryCard with frame & bg
        await tester.tap(find.byKey(const Key('victory_ritual_overlay')));
        await tester.pump();

        expect(find.byKey(const Key('victory_ritual_overlay')), findsNothing);
        expect(find.byType(VictoryStoryCard), findsOneWidget);
        expect(find.byKey(const Key('victory_frame_border_frame_ember')), findsOneWidget);
        expect(find.byKey(const Key('victory_bg_layer_victory_bg_neon_grid')), findsOneWidget);
      },
    );

    testWidgets(
      'course lesson saves session before ritual and auto-advances to VictoryStoryCard with frame & bg',
      (tester) async {
        const lesson = WorkoutLesson(
          id: 'starter_habit_d1',
          title: 'Day 1',
          subtitle: 'Sub 1',
          workoutType: 'Силовая',
          xpReward: 50,
          steps: [
            LessonStep(exerciseId: 'ex1', workSeconds: 11, restSeconds: 0),
          ],
        );
        final catalog = const CourseCatalog(
          exercises: {
            'ex1': Exercise(
              id: 'ex1',
              name: 'Squat',
              muscleGroup: 'Legs',
              tips: ['Tip'],
            ),
          },
          courses: [
            Course(
              id: 'starter_habit',
              title: 'Starter',
              description: 'Desc',
              level: 'Beginner',
              goalTag: 'habit',
              lessons: [lesson],
            ),
          ],
          emergencyLesson: lesson,
        );
        final repo = _InMemoryRepo()
          ..raw = const StreakState(
            streakCount: 6,
            ownedCosmetics: ['frame_aurora', 'victory_bg_gold_horizon'],
            equippedFrameId: 'frame_aurora',
            equippedVictoryBgId: 'victory_bg_gold_horizon',
          ).toJson();

        var playerNow = DateTime(2026, 12, 30, 10, 0);
        await withClock(Clock(() => playerNow), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                streakRepositoryProvider.overrideWithValue(repo),
                storeConfigProvider.overrideWithValue(
                  const StoreConfig(channel: 'rustore', billingEnabled: false),
                ),
                courseCatalogProvider.overrideWith((ref) async => catalog),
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
                home: WorkoutPlayerScreen(
                  lesson: lesson,
                  catalog: catalog,
                  primaryColor: AppColors.primary,
                  secondaryColor: AppColors.success,
                  prepareSeconds: 1,
                ),
              ),
            ),
          );
          await tester.pump();

          final container = ProviderScope.containerOf(
            tester.element(find.byType(WorkoutPlayerScreen)),
          );

          // Pump through 1s prepare + 11s work using clock
          for (var i = 0; i < 65; i++) {
            if (find.byKey(const Key('victory_ritual_overlay')).evaluate().isNotEmpty) {
              break;
            }
            playerNow = playerNow.add(const Duration(milliseconds: 250));
            await tester.pump(const Duration(milliseconds: 250));
          }

          // Session persisted before ritual finishes
          expect(container.read(streakProvider).sessions.length, 1);
          expect(
            container.read(streakProvider).completedLessonIds,
            contains('starter_habit_d1'),
          );

          expect(find.byKey(const Key('victory_ritual_overlay')), findsOneWidget);
          expect(find.byType(VictoryStoryCard), findsNothing);

          // Auto-advance after 2200ms
          await tester.pump(const Duration(milliseconds: 2300));
          await tester.pump();

          expect(find.byKey(const Key('victory_ritual_overlay')), findsNothing);
          expect(find.byType(VictoryStoryCard), findsOneWidget);
          expect(find.byKey(const Key('victory_frame_border_frame_aurora')), findsOneWidget);
          expect(find.byKey(const Key('victory_bg_layer_victory_bg_gold_horizon')), findsOneWidget);
        });
      },
    );
  });

  group('Ticket #52 Slice 8: Compact 360x800 @ textScale 1.3x (Dark/Light, RU/EN)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('fitstreak_t52_s8_');
      Hive.init(tempDir.path);
      StorageService.setInstanceForTesting(
        StorageService(
          keyStore: InMemorySecureKeyStore(),
          retryDelay: Duration.zero,
        ),
      );
    });

    tearDown(() async {
      await Hive.close();
      StorageService.resetInstanceForTesting();
      await safeDeleteTempDir(tempDir);
    });

    for (final brightness in [Brightness.dark, Brightness.light]) {
      for (final lang in ['ru', 'en']) {
        testWidgets(
          'renders CourseDetailScreen, PathScreen mini-map, VictoryRitualOverlay, and VictoryStoryCard cleanly ($brightness, $lang, 360x800 @ 1.3x)',
          (tester) async {
            tester.view.physicalSize = const Size(360, 800);
            tester.view.devicePixelRatio = 1.0;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);

            final course = _buildTenLessonCourse(id: 'starter_habit');
            final catalog = CourseCatalog(
              exercises: const {
                'ex1': Exercise(
                  id: 'ex1',
                  name: 'Squat',
                  muscleGroup: 'Legs',
                  tips: ['Tip'],
                ),
              },
              courses: [course],
              emergencyLesson: course.lessons.first,
            );
            final theme = brightness == Brightness.dark
                ? AppTheme.dark()
                : AppTheme.light();

            // 1. VictoryRitualOverlay
            await tester.pumpWidget(
              MediaQuery(
                data: const MediaQueryData(
                  size: Size(360, 800),
                  textScaler: TextScaler.linear(1.3),
                ),
                child: MaterialApp(
                  locale: Locale(lang),
                  supportedLocales: const [Locale('ru'), Locale('en')],
                  localizationsDelegates: const [
                    GlobalMaterialLocalizations.delegate,
                    GlobalWidgetsLocalizations.delegate,
                    GlobalCupertinoLocalizations.delegate,
                  ],
                  theme: theme,
                  home: VictoryRitualOverlay(
                    previousStreak: 4,
                    streakCount: 5,
                    isWeeklyStreak: false,
                    earnedXp: 150,
                    boostApplied: true,
                    completedQuestsCount: 2,
                    readyChestsCount: 1,
                    unlockedCourseChestCrystals: 20,
                    leveledUp: true,
                    currentLevel: 4,
                    onCompleted: () {},
                  ),
                ),
              ),
            );
            await tester.pump(const Duration(milliseconds: 1000));
            final ritualErr = tester.takeException();
            expect(ritualErr, isNull, reason: 'Ritual error: $ritualErr');

            // 2. CourseDetailScreen with chests
            final repo1 = _InMemoryRepo()
              ..raw = const StreakState(
                crystals: 100,
                completedLessonIds: {
                  'starter_habit_d1',
                  'starter_habit_d2',
                  'starter_habit_d3',
                  'starter_habit_d4',
                  'starter_habit_d5',
                },
              ).toJson();
            await tester.pumpWidget(
              ProviderScope(
                overrides: [
                  streakRepositoryProvider.overrideWithValue(repo1),
                  storeConfigProvider.overrideWithValue(
                    const StoreConfig(channel: 'rustore', billingEnabled: false),
                  ),
                  courseCatalogProvider.overrideWith((ref) async => catalog),
                ],
                child: MaterialApp(
                  locale: Locale(lang),
                  supportedLocales: const [Locale('ru'), Locale('en')],
                  localizationsDelegates: const [
                    GlobalMaterialLocalizations.delegate,
                    GlobalWidgetsLocalizations.delegate,
                    GlobalCupertinoLocalizations.delegate,
                  ],
                  theme: theme,
                  builder: (ctx, child) => MediaQuery(
                    data: MediaQuery.of(ctx).copyWith(
                      textScaler: const TextScaler.linear(1.3),
                    ),
                    child: child!,
                  ),
                  home: CourseDetailScreen(course: course, catalog: catalog),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);

            // 3. PathScreen mini-map with chest badge
            final repo2 = _InMemoryRepo()
              ..raw = const StreakState(
                crystals: 100,
                completedLessonIds: {
                  'starter_habit_d1',
                  'starter_habit_d2',
                  'starter_habit_d3',
                  'starter_habit_d4',
                  'starter_habit_d5',
                },
              ).toJson();
            await tester.pumpWidget(
              ProviderScope(
                overrides: [
                  streakRepositoryProvider.overrideWithValue(repo2),
                  storeConfigProvider.overrideWithValue(
                    const StoreConfig(channel: 'rustore', billingEnabled: false),
                  ),
                  courseCatalogProvider.overrideWith((ref) async => catalog),
                ],
                child: MaterialApp(
                  locale: Locale(lang),
                  supportedLocales: const [Locale('ru'), Locale('en')],
                  localizationsDelegates: const [
                    GlobalMaterialLocalizations.delegate,
                    GlobalWidgetsLocalizations.delegate,
                    GlobalCupertinoLocalizations.delegate,
                  ],
                  theme: theme,
                  builder: (ctx, child) => MediaQuery(
                    data: MediaQuery.of(ctx).copyWith(
                      textScaler: const TextScaler.linear(1.3),
                    ),
                    child: child!,
                  ),
                  home: PathScreen(
                    primaryColor: AppColors.primary,
                    secondaryColor: AppColors.success,
                  ),
                ),
              ),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 400));
            expect(
              find.byKey(const Key('path_map_chest_course_starter_habit_chest_1')),
              findsOneWidget,
            );
            expect(tester.takeException(), isNull);

            // 4. VictoryStoryCard with frame & bg
            await tester.pumpWidget(
              MaterialApp(
                locale: Locale(lang),
                supportedLocales: const [Locale('ru'), Locale('en')],
                localizationsDelegates: const [
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                theme: theme,
                builder: (ctx, child) => MediaQuery(
                  data: MediaQuery.of(ctx).copyWith(
                    textScaler: const TextScaler.linear(1.3),
                  ),
                  child: child!,
                ),
                home: const Scaffold(
                  body: SingleChildScrollView(
                    child: VictoryStoryCard(
                      streakCount: 7,
                      isWeeklyStreak: false,
                      title: 'Morning Strength',
                      subtitle: 'Starter · Completed',
                      durationValue: '12 min',
                      xpValue: '+120 XP',
                      thirdValue: '5 ex.',
                      thirdLabel: 'Completed',
                      victoryBgId: 'victory_bg_aurora_veil',
                      frameId: 'frame_ember',
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });
}
