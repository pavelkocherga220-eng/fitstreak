import 'dart:io';

import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/l10n/app_strings.dart';
import 'package:fitstreak/logic/mascot_phrases.dart';
import 'package:fitstreak/models/course.dart';
import 'package:fitstreak/models/exercise.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/workout_lesson.dart';
import 'package:fitstreak/screens/shop_screen.dart';
import 'package:fitstreak/screens/workout_player_screen.dart';
import 'package:fitstreak/services/cover_asset_resolver.dart';
import 'package:fitstreak/services/storage_service.dart';
import 'package:fitstreak/services/streak_repository.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:fitstreak/widgets/mascot_companion.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'helpers/in_memory_secure_key_store.dart';

final _emojiRegex = RegExp(
  r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{26FF}\u{2700}-\u{27BF}]',
  unicode: true,
);

void main() {
  late Directory hiveDir;

  setUp(() async {
    hiveDir = await Directory.systemTemp.createTemp('fitstreak_t50_');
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
    CoverAssetResolver.setCachedAssetsForTest(null);
    StorageService.resetInstanceForTesting();
    await Hive.close();
    if (hiveDir.existsSync()) {
      await hiveDir.delete(recursive: true);
    }
  });

  group('Mascot phrases & workout encouragement logic', () {
    test('all RU/EN phrase pools are non-empty, varied, and contain zero emojis', () {
      for (final lang in ['ru', 'en']) {
        final s = AppStrings.forCode(lang);
        for (final ctx in MascotPhraseContext.values) {
          final pool = mascotPhrasesFor(ctx, s);
          expect(pool.length, greaterThanOrEqualTo(3), reason: '$lang $ctx');
          for (final line in pool) {
            expect(line.trim(), isNotEmpty);
            expect(_emojiRegex.hasMatch(line), isFalse, reason: 'Emoji in "$line"');
          }
        }
      }
    });

    test('workoutEncouragementForStep triggers at 50% and last exercise without double-firing', () {
      // 4 exercises: step 3 is halfway (2 done = 50%), step 4 is last
      expect(
        workoutEncouragementForStep(stepNumber: 1, totalWorkSteps: 4),
        isNull,
      );
      expect(
        workoutEncouragementForStep(stepNumber: 2, totalWorkSteps: 4),
        isNull,
      );
      expect(
        workoutEncouragementForStep(stepNumber: 3, totalWorkSteps: 4),
        WorkoutEncouragementMilestone.halfway,
      );
      expect(
        workoutEncouragementForStep(stepNumber: 4, totalWorkSteps: 4),
        WorkoutEncouragementMilestone.finalExercise,
      );

      // 6 exercises: step 4 is halfway (3 done = 50%), step 6 is last
      expect(
        workoutEncouragementForStep(stepNumber: 3, totalWorkSteps: 6),
        isNull,
      );
      expect(
        workoutEncouragementForStep(stepNumber: 4, totalWorkSteps: 6),
        WorkoutEncouragementMilestone.halfway,
      );
      expect(
        workoutEncouragementForStep(stepNumber: 6, totalWorkSteps: 6),
        WorkoutEncouragementMilestone.finalExercise,
      );

      // 2 exercises: step 2 is last (no double-fire with halfway)
      expect(
        workoutEncouragementForStep(stepNumber: 1, totalWorkSteps: 2),
        isNull,
      );
      expect(
        workoutEncouragementForStep(stepNumber: 2, totalWorkSteps: 2),
        WorkoutEncouragementMilestone.finalExercise,
      );

      // 1 exercise: no mid/final overlay needed
      expect(
        workoutEncouragementForStep(stepNumber: 1, totalWorkSteps: 1),
        isNull,
      );
    });
  });

  group('MascotCompanion live idle animation & tap reaction', () {
    testWidgets('idle breathing/bobbing runs when enabled and stops when disableAnimations=true', (tester) async {
      CoverAssetResolver.setCachedAssetsForTest({
        'assets/mascot/bear_ready.webp',
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: const MediaQuery(
            data: MediaQueryData(disableAnimations: false),
            child: Scaffold(
              body: Center(
                child: MascotCompanion(
                  pose: 'bear_ready',
                  size: 120,
                  fallback: Icon(Icons.pets),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      final idleFinder = find.byKey(const Key('mascot_idle_transform'));
      expect(idleFinder, findsOneWidget);
      final t1 = tester.widget<Transform>(idleFinder).transform;

      await tester.pump(const Duration(milliseconds: 900));
      final t2 = tester.widget<Transform>(idleFinder).transform;
      expect(t2, isNot(equals(t1)), reason: 'idle animation should subtly move/scale');

      // Rebuild with disableAnimations: true -> transforms stop moving
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: const MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: Center(
                child: MascotCompanion(
                  pose: 'bear_ready',
                  size: 120,
                  fallback: Icon(Icons.pets),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final d1 = tester.widget<Transform>(idleFinder).transform;
      await tester.pump(const Duration(milliseconds: 900));
      final d2 = tester.widget<Transform>(idleFinder).transform;
      expect(d2, equals(d1), reason: 'idle animation must pause when disableAnimations is true');
      expect(d2, equals(Matrix4.identity()));
    });

    testWidgets('tap triggers haptic feedback, spring bounce, and auto-dismissing RU/EN speech bubble', (tester) async {
      CoverAssetResolver.setCachedAssetsForTest({
        'assets/mascot/bear_urgent.webp',
      });
      final haptics = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          haptics.add(call.arguments?.toString() ?? 'vibrate');
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ru'),
          supportedLocales: const [Locale('ru'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: AppTheme.light(),
          home: const MediaQuery(
            data: MediaQueryData(size: Size(360, 800), textScaler: TextScaler.linear(1.3)),
            child: Scaffold(
              body: Center(
                child: MascotCompanion(
                  pose: 'bear_urgent',
                  size: 110,
                  interactive: true,
                  bubbleDuration: Duration(milliseconds: 1200),
                  fallback: Icon(Icons.pets),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byKey(const Key('mascot_speech_bubble')), findsNothing);

      await tester.tap(find.byType(MascotCompanion));
      await tester.pump(const Duration(milliseconds: 120));

      expect(haptics, isNotEmpty, reason: 'tap should trigger haptic feedback');
      expect(find.byKey(const Key('mascot_speech_bubble')), findsOneWidget);
      final bubbleText = tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const Key('mascot_speech_bubble')),
              matching: find.byType(Text),
            ),
          )
          .data!;
      expect(
        mascotPhrasesFor(MascotPhraseContext.urgent, AppStrings.forCode('ru')),
        contains(bubbleText),
      );

      // Tap again -> rotates to a different phrase
      await tester.tap(find.byType(MascotCompanion));
      await tester.pump(const Duration(milliseconds: 100));
      final bubbleText2 = tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const Key('mascot_speech_bubble')),
              matching: find.byType(Text),
            ),
          )
          .data!;
      expect(bubbleText2, isNot(equals(bubbleText)));

      // Auto-dismisses after bubbleDuration
      await tester.pump(const Duration(milliseconds: 1300));
      expect(find.byKey(const Key('mascot_speech_bubble')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('ShopScreen live shopkeeper banner (Dark/Light, RU/EN, 360x800 @ 1.3x)', () {
    for (final cfg in [
      (dark: true, lang: 'ru'),
      (dark: false, lang: 'en'),
    ]) {
      testWidgets('shopkeeper greets on all tabs and rotates lines on tap (${cfg.dark ? "dark" : "light"}, ${cfg.lang})', (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        CoverAssetResolver.setCachedAssetsForTest({
          'assets/mascot/bear_ready.webp',
        });

        final s = AppStrings.forCode(cfg.lang);
        final repo = _InMemoryRepo()
          ..raw = const StreakState(crystals: 600).toJson();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              streakRepositoryProvider.overrideWithValue(repo),
              storeConfigProvider.overrideWithValue(
                const StoreConfig(channel: 'rustore', billingEnabled: false),
              ),
            ],
            child: MaterialApp(
              theme: cfg.dark ? AppTheme.dark() : AppTheme.light(),
              locale: Locale(cfg.lang),
              supportedLocales: const [Locale('ru'), Locale('en')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(360, 800),
                  textScaler: TextScaler.linear(1.3),
                ),
                child: ShopScreen(
                  primaryColor: AppColors.primary,
                  secondaryColor: AppColors.success,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        // Visible on Bonuses tab with bonuses pool line
        expect(find.byKey(const Key('shopkeeper_banner')), findsOneWidget);
        final bonusLine = tester
            .widget<Text>(find.byKey(const Key('shopkeeper_speech_text')))
            .data!;
        expect(mascotPhrasesFor(MascotPhraseContext.shopBonuses, s), contains(bonusLine));

        // Tapping shopkeeper mascot rotates line
        await tester.tap(find.byKey(const Key('shopkeeper_mascot')));
        await tester.pump(const Duration(milliseconds: 250));
        final bonusLine2 = tester
            .widget<Text>(find.byKey(const Key('shopkeeper_speech_text')))
            .data!;
        expect(bonusLine2, isNot(equals(bonusLine)));
        expect(mascotPhrasesFor(MascotPhraseContext.shopBonuses, s), contains(bonusLine2));

        // Switch to Cosmetics tab -> cosmetics pool line
        await tester.tap(find.byKey(const Key('shop_tab_cosmetics')));
        await tester.pump(const Duration(milliseconds: 300));
        final cosmeticsLine = tester
            .widget<Text>(find.byKey(const Key('shopkeeper_speech_text')))
            .data!;
        expect(mascotPhrasesFor(MascotPhraseContext.shopCosmetics, s), contains(cosmeticsLine));

        // Switch to Wardrobe tab -> wardrobe pool line
        await tester.tap(find.byKey(const Key('shop_tab_wardrobe')));
        await tester.pump(const Duration(milliseconds: 300));
        final wardrobeLine = tester
            .widget<Text>(find.byKey(const Key('shopkeeper_speech_text')))
            .data!;
        expect(mascotPhrasesFor(MascotPhraseContext.shopWardrobe, s), contains(wardrobeLine));

        expect(tester.takeException(), isNull);
      });
    }
  });

  group('WorkoutPlayerScreen encouragement overlay (non-blocking, 360x800 @ 1.3x)', () {
    for (final cfg in [
      (dark: true, lang: 'ru'),
      (dark: false, lang: 'en'),
    ]) {
      testWidgets('shows halfway and final exercise overlays without blocking controls (${cfg.dark ? "dark" : "light"}, ${cfg.lang})', (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        CoverAssetResolver.setCachedAssetsForTest({
          'assets/mascot/bear_ready.webp',
          'assets/mascot/bear_victory.webp',
        });

        final s = AppStrings.forCode(cfg.lang);
        final repo = _InMemoryRepo()..raw = const StreakState().toJson();
        final lesson = WorkoutLesson(
          id: 'test_lesson',
          title: 'Quick 4',
          subtitle: '4 steps',
          workoutType: 'strength',
          xpReward: 40,
          laps: 1,
          steps: const [
            LessonStep(exerciseId: 'sq', workSeconds: 10, restSeconds: 0),
            LessonStep(exerciseId: 'sq', workSeconds: 10, restSeconds: 0),
            LessonStep(exerciseId: 'sq', workSeconds: 10, restSeconds: 0),
            LessonStep(exerciseId: 'sq', workSeconds: 10, restSeconds: 0),
          ],
        );
        final catalog = CourseCatalog(
          exercises: const {
            'sq': Exercise(
              id: 'sq',
              name: 'Squats',
              muscleGroup: 'legs',
              tips: ['Back straight'],
            ),
          },
          courses: const [],
          emergencyLesson: lesson,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              streakRepositoryProvider.overrideWithValue(repo),
            ],
            child: MaterialApp(
              theme: cfg.dark ? AppTheme.dark() : AppTheme.light(),
              locale: Locale(cfg.lang),
              supportedLocales: const [Locale('ru'), Locale('en')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(360, 800),
                  textScaler: TextScaler.linear(1.3),
                ),
                child: WorkoutPlayerScreen(
                  lesson: lesson,
                  catalog: catalog,
                  primaryColor: AppColors.primary,
                  secondaryColor: AppColors.success,
                  prepareSeconds: 0,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        final nextLabel = s.t('Далее', 'Next');
        final pauseLabel = s.t('Пауза', 'Pause');
        final resumeLabel = s.t('Продолжить', 'Resume');

        // Step 1 -> no overlay
        expect(find.byKey(const Key('workout_encouragement_overlay')), findsNothing);

        // Advance to Step 2 -> no overlay
        await tester.tap(find.text(nextLabel));
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byKey(const Key('workout_encouragement_overlay')), findsNothing);

        // Advance to Step 3 (50% milestone!) -> halfway overlay visible
        await tester.tap(find.text(nextLabel));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const Key('workout_encouragement_overlay')), findsOneWidget);
        final halfwayText = tester
            .widget<Text>(find.byKey(const Key('workout_encouragement_text')))
            .data!;
        expect(
          mascotPhrasesFor(MascotPhraseContext.workoutHalfway, s),
          contains(halfwayText),
        );

        // Non-blocking: Pause still responds immediately while overlay is visible!
        await tester.tap(find.text(pauseLabel));
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text(resumeLabel), findsOneWidget);
        await tester.tap(find.text(resumeLabel));
        await tester.pump(const Duration(milliseconds: 100));

        // Advance to Step 4 (last exercise!) -> final overlay visible
        await tester.tap(find.text(nextLabel));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const Key('workout_encouragement_overlay')), findsOneWidget);
        final finalText = tester
            .widget<Text>(find.byKey(const Key('workout_encouragement_text')))
            .data!;
        expect(
          mascotPhrasesFor(MascotPhraseContext.workoutFinal, s),
          contains(finalText),
        );

        // Overlay auto-dismisses after timeout
        await tester.pump(const Duration(milliseconds: 3400));
        expect(find.byKey(const Key('workout_encouragement_overlay')), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  });
}

class _InMemoryRepo implements StreakRepository {
  Map<String, dynamic>? raw;
  dynamic backup;

  @override
  Future<void> clearAll({bool clearOwner = true}) async => raw = null;

  @override
  Future<dynamic> readBackupState() async => backup;

  @override
  Future<String?> readLastOwner() async => null;

  @override
  Future<String?> readProFreezesMonth() async => null;

  @override
  Future<dynamic> readRawState() async => raw;

  @override
  Future<void> writeBackupState(dynamic data) async => backup = data;

  @override
  Future<void> writeLastOwner(String uid) async {}

  @override
  Future<void> writePrevOwnerBackup([dynamic data]) async {}

  @override
  Future<void> writeProFreezesMonth(String monthKey) async {}

  @override
  Future<void> writeStateWithBackup(Map<String, dynamic> data) async {
    raw = Map<String, dynamic>.from(data);
  }
}
