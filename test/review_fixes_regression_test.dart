import 'dart:io';

import 'package:clock/clock.dart';
import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/l10n/app_strings.dart';
import 'package:fitstreak/logic/achievement_tier_logic.dart';
import 'package:fitstreak/logic/mascot_phrases.dart';
import 'package:fitstreak/logic/notification_phrases.dart';
import 'package:fitstreak/logic/notification_plan.dart';
import 'package:fitstreak/logic/streak_society_logic.dart';
import 'package:fitstreak/logic/widget_mascot_phrase.dart';
import 'package:fitstreak/models/cosmetic_item.dart';
import 'package:fitstreak/models/course.dart';
import 'package:fitstreak/models/exercise.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/streak_wager.dart';
import 'package:fitstreak/models/workout_lesson.dart';
import 'package:fitstreak/providers/course_provider.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/goals_screen.dart';
import 'package:fitstreak/screens/league_screen.dart';
import 'package:fitstreak/screens/path_screen.dart';
import 'package:fitstreak/screens/profile_screen.dart';
import 'package:fitstreak/screens/shop_screen.dart';
import 'package:fitstreak/services/cover_asset_resolver.dart';
import 'package:fitstreak/services/notification_service.dart';
import 'package:fitstreak/services/storage_service.dart';
import 'package:fitstreak/services/streak_repository.dart';
import 'package:fitstreak/services/subscription_service.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:fitstreak/widgets/cosmetic_backgrounds.dart';
import 'package:fitstreak/widgets/mascot_companion.dart';
import 'package:fitstreak/widgets/victory_story_card.dart';
import 'package:fitstreak/widgets/wager_and_timed_chests_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'helpers/hive_test_cleanup.dart';
import 'helpers/in_memory_secure_key_store.dart';

class _InMemoryRepo implements StreakRepository {
  Map<String, dynamic>? raw;
  dynamic backup;
  dynamic prevOwnerBackup;
  String? owner;
  String? proMonth;
  int writeCount = 0;

  @override
  Future<dynamic> readRawState() async =>
      raw == null ? null : Map<String, dynamic>.from(raw!);

  @override
  Future<dynamic> readBackupState() async => backup;

  @override
  Future<void> writeStateWithBackup(Map<String, dynamic> stateJson) async {
    writeCount++;
    if (raw != null) {
      backup = Map<String, dynamic>.from(raw!);
    }
    raw = Map<String, dynamic>.from(stateJson);
  }

  @override
  Future<void> writeBackupState(dynamic data) async => backup = data;

  @override
  Future<void> clearAll({bool clearOwner = true}) async {
    raw = null;
    backup = null;
    prevOwnerBackup = null;
    if (clearOwner) owner = null;
  }

  @override
  Future<String?> readLastOwner() async => owner;

  @override
  Future<void> writeLastOwner(String uid) async => owner = uid;

  @override
  Future<void> writePrevOwnerBackup([dynamic data]) async =>
      prevOwnerBackup = data ?? raw;

  @override
  Future<String?> readProFreezesMonth() async => proMonth;

  @override
  Future<void> writeProFreezesMonth(String monthKey) async =>
      proMonth = monthKey;
}

CourseCatalog _minimalCatalog() {
  const ex = Exercise(
    id: 'ex1',
    name: 'Squat',
    muscleGroup: 'Legs',
    tips: ['Back straight'],
  );
  const lesson = WorkoutLesson(
    id: 'starter_d1',
    title: 'Day 1',
    subtitle: 'Quick start',
    workoutType: 'Силовая',
    xpReward: 50,
    steps: [LessonStep(exerciseId: 'ex1', workSeconds: 30, restSeconds: 10)],
  );
  const course = Course(
    id: 'starter_habit',
    title: 'Starter Habit',
    description: 'Build momentum',
    level: 'Beginner',
    goalTag: 'habit',
    isPro: false,
    lessons: [lesson],
  );
  return const CourseCatalog(
    exercises: {'ex1': ex},
    emergencyLesson: lesson,
    courses: [course],
  );
}

Widget _wrapApp({
  required _InMemoryRepo repo,
  required Widget child,
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.dark,
  String accentThemeId = kDefaultAccentThemeId,
  bool hasPro = false,
  StoreConfig storeConfig = const StoreConfig(
    channel: 'rustore',
    billingEnabled: true,
  ),
  double textScale = 1.0,
  Key? scopeKey,
}) {
  final theme = brightness == Brightness.dark
      ? AppTheme.dark(accentThemeId: accentThemeId)
      : AppTheme.light(accentThemeId: accentThemeId);
  return ProviderScope(
    key: scopeKey,
    overrides: [
      streakRepositoryProvider.overrideWithValue(repo),
      courseCatalogProvider.overrideWith((_) async => _minimalCatalog()),
      hasProAccessProvider.overrideWithValue(hasPro),
      storeConfigProvider.overrideWithValue(storeConfig),
    ],
    child: MaterialApp(
      locale: locale,
      supportedLocales: const [Locale('ru'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: theme,
      builder: (context, w) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: w!,
      ),
      home: child,
    ),
  );
}

void main() {
  late Directory hiveDir;

  setUp(() async {
    hiveDir = await Directory.systemTemp.createTemp('fitstreak_review_fixes_');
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
    await safeDeleteTempDir(hiveDir);
  });

  group('HV-1: GLOSSARY.md forbidden freeze synonyms', () {
    // Matches Russian word "щит" (any declension, without matching "защит*"),
    // "страховк*", or English "shield".
    final forbiddenFreezeTerms = RegExp(
      r'(?:(?<![а-яё])щит[а-яё]*|страховк[а-яё]*|\bshield\b)',
      caseSensitive: false,
      unicode: true,
    );

    test('freeze notification phrases contain zero forbidden GLOSSARY terms', () {
      for (final isEn in [false, true]) {
        for (final tone in NotificationTone.values) {
          for (var day = 1; day <= 12; day++) {
            final copy = pickNotificationCopy(
              scenario: NotificationScenario.freezeTriggered,
              tone: tone,
              isEn: isEn,
              day: DateTime(2026, 12, day),
              streakCount: 10,
            );
            final combined = '${copy.title} ${copy.body} ${copy.bigText}';
            expect(
              forbiddenFreezeTerms.hasMatch(combined),
              isFalse,
              reason:
                  'Forbidden freeze term in notification ($tone, en=$isEn, day=$day): "$combined"',
            );
          }
        }
      }
    });

    test('mascot freeze & shop-bonuses phrases contain zero forbidden GLOSSARY terms', () {
      for (final lang in ['ru', 'en']) {
        final s = AppStrings.forCode(lang);
        for (final ctx in [
          MascotPhraseContext.freeze,
          MascotPhraseContext.shopBonuses,
        ]) {
          for (final phrase in mascotPhrasesFor(ctx, s)) {
            expect(
              forbiddenFreezeTerms.hasMatch(phrase),
              isFalse,
              reason: 'Forbidden freeze term in mascot ($ctx, $lang): "$phrase"',
            );
          }
        }
      }
    });

    test('widget freeze phrases contain zero forbidden GLOSSARY terms', () {
      for (final localeCode in ['ru', 'en']) {
        for (var day = 1; day <= 8; day++) {
          final sel = selectWidgetMascotPhrase(
            WidgetMascotStatePose.freeze,
            localeCode: localeCode,
            now: DateTime(2026, 12, day),
          );
          expect(
            forbiddenFreezeTerms.hasMatch(sel.text),
            isFalse,
            reason:
                'Forbidden freeze term in widget phrase ($localeCode, day=$day): "${sel.text}"',
          );
        }
      }
    });
  });

  group('Spec Must Fix #1: Live MascotCompanion on PathScreen', () {
    testWidgets('tapping hero MascotCompanion on PathScreen shows floating speech bubble', (tester) async {
      CoverAssetResolver.setCachedAssetsForTest({'assets/mascot/bear_icon.webp'});
      final repo = _InMemoryRepo()
        ..raw = const StreakState(streakCount: 5, crystals: 100).toJson();

      await tester.pumpWidget(
        _wrapApp(
          repo: repo,
          child: const PathScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      final mascotFinder = find.byType(MascotCompanion);
      expect(mascotFinder, findsWidgets);
      final heroMascot = tester.widget<MascotCompanion>(mascotFinder.first);
      expect(heroMascot.animate, isTrue);
      expect(heroMascot.interactive, isTrue);
      expect(heroMascot.showFloatingBubble, isTrue);

      await tester.tap(mascotFinder.first);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const Key('mascot_speech_bubble')), findsOneWidget);

      // Advance past bubble duration so no pending Timer remains on teardown.
      await tester.pump(const Duration(seconds: 3));
      expect(find.byKey(const Key('mascot_speech_bubble')), findsNothing);
    });
  });

  group('Spec Must Fix #2 + Minor #2: VictoryStoryCard precedence & Accent Theme', () {
    testWidgets('equipped victoryBgId takes precedence over milestone backgroundAssetPath and uses Accent Theme primary', (tester) async {
      final emeraldPalette = resolveAccentPalette(
        'emerald',
        brightness: Brightness.dark,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(accentThemeId: 'emerald'),
          home: const Scaffold(
            body: Center(
              child: SizedBox(
                width: 340,
                height: 520,
                child: VictoryStoryCard(
                  streakCount: 30,
                  isWeeklyStreak: false,
                  title: 'Full Body',
                  subtitle: 'Workout complete',
                  durationValue: '5 min',
                  xpValue: '+120 XP',
                  thirdValue: '30',
                  thirdLabel: 'Streak',
                  backgroundAssetPath: 'assets/victory/milestone_30.webp',
                  victoryBgId: 'victory_bg_sunset_gradient',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      // Purchased VictoryBackgroundLayer takes precedence over milestone asset.
      expect(find.byType(VictoryBackgroundLayer), findsOneWidget);
      final bgLayer = tester.widget<VictoryBackgroundLayer>(
        find.byType(VictoryBackgroundLayer),
      );
      expect(bgLayer.bgId, 'victory_bg_sunset_gradient');

      // Accent Theme primary (emerald) is applied to the flame icon instead of hardcoded Coral.
      final fireIcon = tester.widget<Icon>(
        find.byIcon(Icons.local_fire_department_rounded),
      );
      expect(fireIcon.color, emeraldPalette.primary);
      expect(fireIcon.color, isNot(AppColors.primary));
    });
  });

  group('HV-4, HV-5, HV-6: Notification plan rest-day silence, timed chest isolation, Pro accent fallback', () {
    test('HV-5: open Early Bird timed chest does NOT trigger 18:00 quest chest reminder', () {
      final now = DateTime(2026, 12, 16, 8, 30);
      final state = StreakState(
        streakCount: 4,
        streakFreezes: 1,
        dailyQuests: const [],
        earlyBirdChest: TimedChest(
          kind: TimedChestKind.earlyBird,
          unlockedAt: DateTime(2026, 12, 15, 20, 0),
          availableFrom: DateTime(2026, 12, 16, 6, 0),
          availableUntil: DateTime(2026, 12, 16, 12, 0),
        ),
      );

      final resolved = resolveStateNotificationSchedule(
        state,
        now: now,
        isEn: true,
      );

      expect(resolved.hasUnclaimedChest, isFalse);
      expect(
        resolved.plan.any((n) => n.id == kChestReminderNotificationId),
        isFalse,
      );
      expect(
        resolved.plan.any((n) => n.id == kEarlyBirdChestNotificationId),
        isTrue,
      );
    });

    test('HV-4: tomorrow 20:00 rescue push respects rest-day silence after workout or after 22:00', () {
      // Monday = 0 (training), Tuesday = 1 (rest day not in {0, 3}).
      const planned = {0: 'Strength', 3: 'Cardio'};

      // Case A: finished workout on Monday (skipToday = true), has freeze -> Tuesday is a rest day.
      final afterWorkoutPlan = buildNotificationPlan(
        now: DateTime(2026, 12, 14, 18, 0), // Monday
        dailyTimes: const [],
        skipToday: true,
        isEn: true,
        streakCount: 5,
        enableEveningRescue: true,
        streakFreezes: 1,
        isWeeklyStreak: false,
        plannedWorkouts: planned,
      );
      expect(
        afterWorkoutPlan.where((n) => n.id == kStreakRescueNotificationId),
        isEmpty,
      );

      // Case B: after 22:00 on Monday (skipToday = false), has freeze -> Tuesday is a rest day.
      final lateNightPlan = buildNotificationPlan(
        now: DateTime(2026, 12, 14, 22, 30), // Monday 22:30
        dailyTimes: const [],
        skipToday: false,
        isEn: true,
        streakCount: 5,
        enableEveningRescue: true,
        streakFreezes: 1,
        isWeeklyStreak: false,
        plannedWorkouts: planned,
      );
      expect(
        lateNightPlan.where((n) => n.id == kStreakRescueNotificationId),
        isEmpty,
      );

      // Case C: Wednesday (rest day) with skipToday = true -> Thursday (idx 3) IS a training day.
      final beforeTrainingDayPlan = buildNotificationPlan(
        now: DateTime(2026, 12, 16, 18, 0), // Wednesday
        dailyTimes: const [],
        skipToday: true,
        isEn: true,
        streakCount: 5,
        enableEveningRescue: true,
        streakFreezes: 1,
        isWeeklyStreak: false,
        plannedWorkouts: planned,
      );
      expect(
        beforeTrainingDayPlan.any(
          (n) =>
              n.id == kStreakRescueNotificationId &&
              n.scheduledAt.day == 17 &&
              n.scheduledAt.hour == 20,
        ),
        isTrue,
      );
    });

    test('HV-6: notification accent falls back from gold_champion to coral without Pro access', () {
      final now = DateTime(2026, 12, 16, 10, 0);
      const state = StreakState(
        equippedAccentThemeId: 'gold_champion',
        ownedCosmetics: ['gold_champion'],
      );

      final withoutPro = resolveStateNotificationSchedule(
        state,
        now: now,
        isEn: true,
        hasProAccess: false,
      );
      expect(withoutPro.effectiveAccentThemeId, kDefaultAccentThemeId);
      expect(
        withoutPro.accentColor,
        resolveAccentPalette(kDefaultAccentThemeId, brightness: Brightness.dark)
            .primary,
      );

      final withPro = resolveStateNotificationSchedule(
        state,
        now: now,
        isEn: true,
        hasProAccess: true,
      );
      expect(withPro.effectiveAccentThemeId, 'gold_champion');
      expect(
        withPro.accentColor,
        resolveAccentPalette('gold_champion', brightness: Brightness.dark)
            .primary,
      );
    });
  });

  group('HV-3: Persist Streak Society permanent unlock on Wave 2 upgrade', () {
    test('Wave 1 30-day user upgrading persists Streak Society unlock and retains cosmetics after later streak loss', () async {
      final upgradeDay = DateTime(2026, 12, 15, 10, 0);
      // Pre-migrated Wave 1 achievements so ONLY Streak Society changes on load!
      final wave1Base = migrateAchievementState(
        StreakState(
          streakCount: 30,
          totalWorkoutsCompleted: 30,
          lastCompletionDate: upgradeDay,
          streakSocietyUnlocked: false,
          ownedCosmetics: const [],
          ownedIconSkinIds: const [],
        ),
      );
      final repo = _InMemoryRepo()..raw = wave1Base.toJson();

      // 1. User opens Wave 2 on day 30, then closes without performing any extra write.
      await withClock(Clock.fixed(upgradeDay), () async {
        final container = ProviderContainer(
          overrides: [streakRepositoryProvider.overrideWithValue(repo)],
        );
        addTearDown(container.dispose);

        await container.read(streakProvider.notifier).ready;
        final upgraded = container.read(streakProvider);
        expect(upgraded.streakSocietyUnlocked, isTrue);
        expect(upgraded.ownedCosmetics, contains(kStreakSocietyFrameId));
        expect(upgraded.ownedIconSkinIds, contains(kStreakSocietyIconSkinId));
        // Must have persisted directly into repo on load!
        expect(repo.raw?['streak_society_unlocked'], isTrue);
        expect(
          (repo.raw?['owned_cosmetics'] as List?)?.contains(kStreakSocietyFrameId),
          isTrue,
        );
        expect(
          (repo.raw?['owned_icon_skin_ids'] as List?)
              ?.contains(kStreakSocietyIconSkinId),
          isTrue,
        );
        // Also verify reloadState() persists when repo is overwritten with an un-upgraded 30-day Wave 1 state.
        repo.raw = wave1Base.toJson();
        await container.read(streakProvider.notifier).reloadState();
        expect(repo.raw?['streak_society_unlocked'], isTrue);
        expect(
          (repo.raw?['owned_cosmetics'] as List?)?.contains(kStreakSocietyFrameId),
          isTrue,
        );
      });
      //    but permanent Streak Society frame & icon skin remain owned!
      final fiveDaysLater = DateTime(2026, 12, 20, 10, 0);
      await withClock(Clock.fixed(fiveDaysLater), () async {
        final container = ProviderContainer(
          overrides: [streakRepositoryProvider.overrideWithValue(repo)],
        );
        addTearDown(container.dispose);

        await container.read(streakProvider.notifier).ready;
        final afterLoss = container.read(streakProvider);
        expect(afterLoss.streakCount, 0);
        expect(afterLoss.streakSocietyUnlocked, isTrue);
        expect(afterLoss.ownedCosmetics, contains(kStreakSocietyFrameId));
        expect(afterLoss.ownedIconSkinIds, contains(kStreakSocietyIconSkinId));
      });
    });
  });

  group('HV-7, Spec Minor #3 & LeagueScreen gold flame', () {
    testWidgets('ShopScreen Wardrobe marks Coral active when gold_champion loses Pro access and meets >=48dp segmented tab height', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _InMemoryRepo()
        ..raw = const StreakState(
          equippedAccentThemeId: 'gold_champion',
          ownedCosmetics: ['gold_champion'],
        ).toJson();

      await tester.pumpWidget(
        _wrapApp(
          repo: repo,
          hasPro: false,
          locale: const Locale('en'),
          child: const ShopScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
            initialTabIndex: 2, // Wardrobe
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // Segmented tab touch target >= 48dp and has Semantics button+selected.
      final wardrobeTabFinder = find.byKey(const Key('shop_tab_wardrobe'));
      expect(tester.getSize(wardrobeTabFinder).height, greaterThanOrEqualTo(48));
      final semanticsWidget = find.ancestor(
        of: wardrobeTabFinder,
        matching: find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.properties.button == true &&
              w.properties.selected == true,
        ),
      );
      expect(semanticsWidget, findsOneWidget);

      // Coral default accent theme is shown as Active (Equipped), not Equip.
      final coralCard = find.byKey(const Key('cosmetic_card_coral'));
      await tester.scrollUntilVisible(
        coralCard,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(coralCard, findsOneWidget);
      expect(
        find.descendant(of: coralCard, matching: find.text('Active')),
        findsOneWidget,
      );
    });

    testWidgets('CrystalShopPill meets >=48x48dp touch target without overflow at 360x800 @ 1.3x across all 4 tabs', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _InMemoryRepo()
        ..raw = const StreakState(
          streakCount: 30,
          weeklyXp: 1450,
          crystals: 5,
        ).toJson();

      for (final screen in <Widget>[
        const PathScreen(
          primaryColor: AppColors.primary,
          secondaryColor: AppColors.success,
        ),
        const GoalsScreen(showBackButton: false),
        const LeagueScreen(
          primaryColor: AppColors.primary,
          secondaryColor: AppColors.success,
        ),
        ProfileScreen(
          primaryColor: AppColors.primary,
          secondaryColor: AppColors.success,
          onExport: () {},
          onImport: () {},
        ),
      ]) {
        await tester.pumpWidget(
          _wrapApp(
            scopeKey: ValueKey(screen.runtimeType),
            repo: repo,
            textScale: 1.3,
            child: screen,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        final pillFinder = find.byKey(const Key('crystal_shop_pill'));
        expect(pillFinder, findsOneWidget);
        final size = tester.getSize(pillFinder);
        expect(
          size.width,
          greaterThanOrEqualTo(48),
          reason: 'CrystalShopPill width < 48 on ${screen.runtimeType}',
        );
        expect(
          size.height,
          greaterThanOrEqualTo(48),
          reason: 'CrystalShopPill height < 48 on ${screen.runtimeType}',
        );
        final err = tester.takeException();
        expect(err, isNull, reason: 'Overflow in ${screen.runtimeType}: $err');
      }
    });

    testWidgets('LeagueScreen AppBar shows Streak Society gold flame when active', (tester) async {
      final now = DateTime(2026, 12, 16, 12, 0);
      final repo = _InMemoryRepo()
        ..raw = StreakState(
          streakCount: 30,
          lastCompletionDate: now,
          weeklyXp: 500,
        ).toJson();

      await withClock(Clock.fixed(now), () async {
        await tester.pumpWidget(
          _wrapApp(
            repo: repo,
            brightness: Brightness.dark,
            child: const LeagueScreen(
              primaryColor: AppColors.primary,
              secondaryColor: AppColors.success,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        final goldPill = find.byKey(
          const Key('league_streak_society_gold_flame'),
        );
        expect(goldPill, findsOneWidget);
        final flameIcon = tester.widget<Icon>(
          find.descendant(
            of: goldPill,
            matching: find.byIcon(Icons.local_fire_department_rounded),
          ),
        );
        expect(flameIcon.color, const Color(0xFFF5B731));
      });
    });
  });

  group('HV-2: GLOSSARY.md EN timed-chest and league terminology', () {
    test('EN timed-chest notification phrases contain no "early bird" or "night owl"', () {
      const timedChestScenarios = [
        NotificationScenario.timedChestEarlyBird,
        NotificationScenario.timedChestNightOwl,
      ];

      for (final scenario in timedChestScenarios) {
        for (final tone in NotificationTone.values) {
          final bank = notificationPhraseBank(
            scenario: scenario,
            tone: tone,
            isEn: true,
          );
          for (final copy in bank) {
            final combined =
                '${copy.title} ${copy.body} ${copy.bigText}'.toLowerCase();
            expect(
              combined.contains('early bird'),
              isFalse,
              reason:
                  '$scenario/$tone should not contain "early bird": $combined',
            );
            expect(
              combined.contains('night owl'),
              isFalse,
              reason:
                  '$scenario/$tone should not contain "night owl": $combined',
            );
          }
        }
      }
    });

    test('EN league notification phrases contain no "leaderboard"', () {
      const leagueScenarios = [
        NotificationScenario.leagueFinale,
        NotificationScenario.leaguePromotion,
      ];

      for (final scenario in leagueScenarios) {
        for (final tone in NotificationTone.values) {
          final bank = notificationPhraseBank(
            scenario: scenario,
            tone: tone,
            isEn: true,
            xpToPromotion: 50,
          );
          for (final copy in bank) {
            final combined =
                '${copy.title} ${copy.body} ${copy.bigText}'.toLowerCase();
            expect(
              combined.contains('leaderboard'),
              isFalse,
              reason:
                  '$scenario/$tone should not contain "leaderboard": $combined',
            );
          }
        }
      }
    });

    test('EN league promotion notification phrases contain no "shield"', () {
      for (final tone in NotificationTone.values) {
        final bank = notificationPhraseBank(
          scenario: NotificationScenario.leaguePromotion,
          tone: tone,
          isEn: true,
          xpToPromotion: 50,
        );
        for (final copy in bank) {
          final combined =
              '${copy.title} ${copy.body} ${copy.bigText}'.toLowerCase();
          expect(
            combined.contains('shield'),
            isFalse,
            reason:
                'leaguePromotion/$tone should not contain "shield": $combined',
          );
        }
      }
    });

    testWidgets(
      'TimedChestsCard renders Morning & Evening Chests copy in EN without Early Bird / Night Owl',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [Locale('ru'), Locale('en')],
            locale: const Locale('en'),
            home: Scaffold(
              body: SingleChildScrollView(
                child: TimedChestsCard(
                  state: const StreakState(),
                  now: DateTime(2026, 4, 1, 10, 0),
                  onClaimChest: (_) {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Morning & Evening Chests'), findsOneWidget);
        expect(find.text('Morning Chest (06:00–12:00)'), findsOneWidget);
        expect(find.text('Evening Chest (18:00–23:59)'), findsOneWidget);
        expect(find.textContaining('Early Bird'), findsNothing);
        expect(find.textContaining('Night Owl'), findsNothing);
      },
    );
  });
}
