import 'dart:io';

import 'package:clock/clock.dart';
import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/logic/goal_logic.dart' as goal_logic;
import 'package:fitstreak/logic/monthly_challenge_logic.dart';
import 'package:fitstreak/logic/streak_society_logic.dart';
import 'package:fitstreak/models/course.dart';
import 'package:fitstreak/models/daily_quest.dart';
import 'package:fitstreak/models/exercise.dart';
import 'package:fitstreak/models/goal_config.dart';
import 'package:fitstreak/models/monthly_challenge.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/workout_lesson.dart';
import 'package:fitstreak/providers/course_provider.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/goals_screen.dart';
import 'package:fitstreak/screens/path_screen.dart';
import 'package:fitstreak/screens/profile_screen.dart';
import 'package:fitstreak/screens/shop_screen.dart';
import 'package:fitstreak/services/cover_asset_resolver.dart';
import 'package:fitstreak/services/icon_skin_service.dart';
import 'package:fitstreak/services/storage_service.dart';
import 'package:fitstreak/services/streak_repository.dart';
import 'package:fitstreak/services/subscription_service.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:fitstreak/widgets/crystal_shop_pill.dart';
import 'package:fitstreak/widgets/icon_skin_picker_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'helpers/in_memory_secure_key_store.dart';

CourseCatalog _minimalCatalog() {
  const ex = Exercise(
    id: 'ex1',
    name: 'Squat',
    muscleGroup: 'Legs',
    tips: ['Back straight'],
  );
  const lesson = WorkoutLesson(
    id: 'l1',
    title: 'Day 1',
    subtitle: 'Intro',
    workoutType: 'Силовая',
    xpReward: 50,
    steps: [LessonStep(exerciseId: 'ex1', workSeconds: 30, restSeconds: 10)],
  );
  return const CourseCatalog(
    exercises: {'ex1': ex},
    emergencyLesson: lesson,
    courses: [
      Course(
        id: 'starter_habit',
        title: 'Starter',
        description: 'Habit',
        level: 'Beginner',
        goalTag: 'habit',
        isPro: false,
        lessons: [lesson],
      ),
    ],
  );
}

class _InMemoryRepo implements StreakRepository {
  Map<String, dynamic>? raw;
  dynamic backup;
  final Duration delay;

  _InMemoryRepo({this.raw, this.delay = Duration.zero});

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
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    raw = Map<String, dynamic>.from(data);
  }
}

class _StubStreakNotifier extends StreakNotifier {
  final StreakState _initial;
  _StubStreakNotifier(this._initial);

  @override
  StreakState build() => _initial;

  @override
  Future<void> get ready => Future.value();

  @override
  Future<void> saveAll({bool cloud = true}) async {}
}

Widget _wrapUi({
  Key? scopeKey,
  StreakRepository? repo,
  StreakState? stubState,
  required Widget child,
  Locale locale = const Locale('ru'),
  Brightness brightness = Brightness.dark,
  double textScale = 1.0,
  StoreConfig storeConfig = const StoreConfig(
    channel: 'rustore',
    billingEnabled: false,
  ),
  bool hasPro = false,
}) {
  return ProviderScope(
    key: scopeKey,
    overrides: [
      if (repo != null) streakRepositoryProvider.overrideWithValue(repo),
      if (stubState != null)
        streakProvider.overrideWith(() => _StubStreakNotifier(stubState)),
      storeConfigProvider.overrideWithValue(storeConfig),
      hasProAccessProvider.overrideWithValue(hasPro),
      courseCatalogProvider.overrideWith((ref) async => _minimalCatalog()),
    ],
    child: MaterialApp(
      locale: locale,
      supportedLocales: const [Locale('ru'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: brightness == Brightness.dark ? AppTheme.dark() : AppTheme.light(),
      builder: (context, widget) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: widget!,
      ),
      home: child,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const iconChannel = MethodChannel(IconSkinService.channelName);
  late Directory hiveDir;

  setUp(() async {
    hiveDir = await Directory.systemTemp.createTemp('fitstreak_t56_');
    Hive.init(hiveDir.path);
    StorageService.setInstanceForTesting(
      StorageService(
        keyStore: InMemorySecureKeyStore(),
        retryDelay: Duration.zero,
      ),
    );
    await StorageService.open();
    CoverAssetResolver.setCachedAssetsForTest(const {
      'assets/mascot/bear_ready.webp',
      'assets/mascot/bear_victory.webp',
      'assets/mascot/bear_icon.webp',
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(iconChannel, (call) async {
      if (call.method == 'getActiveSkin') return 'classic';
      if (call.method == 'setActiveSkin') return call.arguments?['skinId'];
      return 'classic';
    });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(iconChannel, null);
    CoverAssetResolver.setCachedAssetsForTest(null);
    StorageService.resetInstanceForTesting();
    await Hive.close();
    if (hiveDir.existsSync()) {
      try {
        await hiveDir.delete(recursive: true);
      } on FileSystemException {
        // Ignore transient Windows file handle from fire-and-forget ReviewService prefs open.
      }
    }
  });

  group('StreakState backward compatibility (Ticket #56)', () {
    test('legacy v2.0 JSON defaults monthly challenge and streak society safely', () {
      final legacy = StreakState.fromJson(const {
        'streak_count': 12,
        'crystals': 300,
      });
      expect(legacy.monthlyQuestProgress, isNull);
      expect(legacy.unlockedMonthlyBadges, isEmpty);
      expect(legacy.streakSocietyUnlocked, isFalse);

      final modern = StreakState(
        streakCount: 31,
        crystals: 400,
        monthlyQuestProgress: const MonthlyChallengeProgress(
          monthKey: '2026-12',
          completedQuests: 14,
          isClaimed: false,
        ),
        unlockedMonthlyBadges: const ['2026-10', '2026-11'],
        streakSocietyUnlocked: true,
      );
      final roundTripped = StreakState.fromJson(modern.toJson());
      expect(roundTripped.monthlyQuestProgress?.monthKey, '2026-12');
      expect(roundTripped.monthlyQuestProgress?.completedQuests, 14);
      expect(roundTripped.monthlyQuestProgress?.isClaimed, isFalse);
      expect(roundTripped.unlockedMonthlyBadges, ['2026-10', '2026-11']);
      expect(roundTripped.streakSocietyUnlocked, isTrue);
      expect(roundTripped.ownedCosmetics, contains(kStreakSocietyFrameId));
      expect(
        roundTripped.ownedCosmetics,
        contains(kStreakSocietyCosmeticIconId),
      );
      expect(roundTripped.ownedIconSkinIds, contains(kStreakSocietyIconSkinId));
    });
  });

  group('Monthly Challenge domain & StreakNotifier flow (withClock)', () {
    test('tracks completed daily quests, resets on month rollover, claims 100 crystals + permanent SVG badge once with re-entrancy guard', () async {
      final dec15 = DateTime(2026, 12, 15, 10, 0);
      await withClock(Clock.fixed(dec15), () async {
        final initial = StreakState(
          crystals: 50,
          questDate: '2026-12-15',
          dailyQuests: [
            DailyQuest(
              id: 'min_15',
              title: '15 min',
              xpReward: 50,
              chestRarity: ChestRarity.common,
            ),
            DailyQuest(
              id: 'early',
              title: 'Morning',
              xpReward: 50,
              chestRarity: ChestRarity.common,
            ),
            DailyQuest(
              id: 'type_Силовая',
              title: 'Strength',
              xpReward: 50,
              chestRarity: ChestRarity.common,
            ),
          ],
          monthlyQuestProgress: const MonthlyChallengeProgress(
            monthKey: '2026-12',
            completedQuests: 18,
            isClaimed: false,
          ),
        );
        final repo = _InMemoryRepo(
          raw: initial.toJson(),
          delay: const Duration(milliseconds: 30),
        );
        final container = ProviderContainer(
          overrides: [
            streakRepositoryProvider.overrideWithValue(repo),
            storeConfigProvider.overrideWithValue(
              const StoreConfig(channel: 'rustore', billingEnabled: false),
            ),
          ],
        );
        addTearDown(container.dispose);

        final notifier = container.read(streakProvider.notifier);
        await notifier.ready;

        // Finish a 15-min morning strength workout -> completes daily quests -> crosses 20!
        await notifier.finishWorkout(900, '', type: 'Силовая');
        final afterWorkout = container.read(streakProvider);
        expect(afterWorkout.monthlyQuestProgress?.monthKey, '2026-12');
        expect(
          afterWorkout.monthlyQuestProgress!.completedQuests,
          greaterThanOrEqualTo(kMonthlyChallengeTargetQuests),
        );
        expect(hasClaimableMonthlyChallenge(afterWorkout, dec15), isTrue);
        expect(goal_logic.hasPendingGoalsBadge(afterWorkout, dec15), isTrue);
        expect(container.read(extraUnclaimedChestProvider), isTrue);

        // Concurrent double-claim must grant 100 crystals ONLY ONCE.
        final results = await Future.wait([
          notifier.claimMonthlyChallengeReward(),
          notifier.claimMonthlyChallengeReward(),
        ]);
        final totalCrystals = results.fold<int>(0, (sum, r) => sum + r.crystals);
        expect(totalCrystals, kMonthlyChallengeRewardCrystals);

        final afterClaim = container.read(streakProvider);
        expect(afterClaim.crystals, 150);
        expect(afterClaim.monthlyQuestProgress?.isClaimed, isTrue);
        expect(afterClaim.unlockedMonthlyBadges, contains('2026-12'));
        expect(
          monthlyBadgeAssetPath('2026-12'),
          'assets/badges/monthly_12.svg',
        );
        expect(hasClaimableMonthlyChallenge(afterClaim, dec15), isFalse);

        // Second sequential claim in same month is rejected.
        final secondClaim = await notifier.claimMonthlyChallengeReward();
        expect(secondClaim.crystals, 0);
        expect(secondClaim.badgeMonthKey, isNull);
        expect(container.read(streakProvider).crystals, 150);
      });

      // Next calendar month (2027-01): progress resets to 0, while 2026-12 badge remains forever!
      final jan02 = DateTime(2027, 1, 2, 10, 0);
      await withClock(Clock.fixed(jan02), () async {
        final rolled = resolveMonthlyChallenge(
          const MonthlyChallengeProgress(
            monthKey: '2026-12',
            completedQuests: 21,
            isClaimed: true,
          ),
          jan02,
        );
        expect(rolled.monthKey, '2027-01');
        expect(rolled.completedQuests, 0);
        expect(rolled.isClaimed, isFalse);
        expect(rolled.canClaim, isFalse);
      });
    });
  });

  group('Streak Society thresholds, persistence & loss/recovery (withClock)', () {
    test('activates at 30 days in daily mode, unlocks permanent frame & icon skin, extinguishes flame on loss while keeping cosmetics forever', () async {
      final day30 = DateTime(2026, 12, 15, 11, 0);
      final repo = _InMemoryRepo(
        raw: StreakState(
          streakCount: 29,
          maxStreak: 29,
          crystals: 5000,
          lastCompletionDate: DateTime(2026, 12, 14, 11, 0),
          goalConfig: const GoalConfig(streakMode: StreakMode.daily),
        ).toJson(),
      );

      await withClock(Clock.fixed(day30), () async {
        final container = ProviderContainer(
          overrides: [
            streakRepositoryProvider.overrideWithValue(repo),
            storeConfigProvider.overrideWithValue(
              const StoreConfig(channel: 'rustore', billingEnabled: false),
            ),
          ],
        );
        addTearDown(container.dispose);

        final notifier = container.read(streakProvider.notifier);
        await notifier.ready;
        final before = container.read(streakProvider);
        expect(isStreakSocietyActive(before, now: day30), isFalse);
        expect(before.streakSocietyUnlocked, isFalse);
        expect(await notifier.buyItem(kStreakSocietyFrameId), isFalse);
        expect(await notifier.buyItem(kStreakSocietyCosmeticIconId), isFalse);
        expect(container.read(streakProvider).crystals, 5000);

        await notifier.finishWorkout(300, '', type: 'Силовая');
        final at30 = container.read(streakProvider);
        expect(at30.streakCount, 30);
        expect(isStreakSocietyActive(at30, now: day30), isTrue);
        expect(at30.streakSocietyUnlocked, isTrue);
        expect(at30.ownedCosmetics, contains(kStreakSocietyFrameId));
        expect(at30.ownedCosmetics, contains(kStreakSocietyCosmeticIconId));
        expect(at30.ownedIconSkinIds, contains(kStreakSocietyIconSkinId));

        notifier.equipCosmetic(kStreakSocietyFrameId);
        expect(
          container.read(streakProvider).equippedFrameId,
          kStreakSocietyFrameId,
        );
      });

      // Jump 5 days ahead without freezes or repair -> streak lost!
      final day35 = DateTime(2026, 12, 20, 11, 0);
      await withClock(Clock.fixed(day35), () async {
        final container = ProviderContainer(
          overrides: [
            streakRepositoryProvider.overrideWithValue(repo),
            storeConfigProvider.overrideWithValue(
              const StoreConfig(channel: 'rustore', billingEnabled: false),
            ),
          ],
        );
        addTearDown(container.dispose);

        final notifier = container.read(streakProvider.notifier);
        await notifier.ready;
        final lost = container.read(streakProvider);
        expect(lost.streakCount, 0);
        expect(isStreakSocietyActive(lost, now: day35), isFalse);
        expect(lost.streakSocietyUnlocked, isTrue);
        expect(lost.ownedCosmetics, contains(kStreakSocietyFrameId));
        expect(lost.ownedCosmetics, contains(kStreakSocietyCosmeticIconId));
        expect(lost.ownedIconSkinIds, contains(kStreakSocietyIconSkinId));
      });
    });

    test('activates at 4 weeks in weekly mode and stays inactive at 3 weeks', () {
      const weeklyConfig = GoalConfig(streakMode: StreakMode.weekly);
      const state3 = StreakState(streakCount: 3, goalConfig: weeklyConfig);
      const state4 = StreakState(streakCount: 4, goalConfig: weeklyConfig);

      expect(isStreakSocietyActive(state3), isFalse);
      expect(isStreakSocietyActive(state4), isTrue);

      final synced = syncStreakSocietyRewards(state4);
      expect(synced.streakSocietyUnlocked, isTrue);
      expect(synced.ownedCosmetics, contains(kStreakSocietyFrameId));
      expect(synced.ownedCosmetics, contains(kStreakSocietyCosmeticIconId));
      expect(synced.ownedIconSkinIds, contains(kStreakSocietyIconSkinId));
    });
  });

  group('UI integration: Monthly Challenge, Badge Shelf, Gold Flame & appGallery gating', () {
    testWidgets('GoalsScreen claims Monthly Challenge (+100 cr + badge) and ProfileScreen displays badge on shelf', (tester) async {
      final dec20 = DateTime(2026, 12, 20, 12, 0);
      await withClock(Clock.fixed(dec20), () async {
        final repo = _InMemoryRepo(
          raw: StreakState(
            crystals: 20,
            monthlyQuestProgress: const MonthlyChallengeProgress(
              monthKey: '2026-12',
              completedQuests: 20,
              isClaimed: false,
            ),
          ).toJson(),
        );

        await tester.pumpWidget(
          _wrapUi(
            repo: repo,
            child: const GoalsScreen(showBackButton: false),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pump(const Duration(milliseconds: 200));

        await tester.scrollUntilVisible(
          find.byKey(const Key('monthly_challenge_claim_btn')),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byKey(const Key('monthly_challenge_card')), findsOneWidget);
        expect(find.text('20 / 20'), findsOneWidget);

        await tester.tap(find.byKey(const Key('monthly_challenge_claim_btn')));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));

        // Verify persisted state updated with +100 crystals & 2026-12 badge!
        final saved = StreakState.fromJson(repo.raw!);
        expect(saved.crystals, 120);
        expect(saved.unlockedMonthlyBadges, contains('2026-12'));

        // Render ProfileScreen with saved state -> badge appears on collectible shelf!
        await tester.pumpWidget(
          _wrapUi(
            scopeKey: const ValueKey('profile_after_claim'),
            stubState: saved,
            child: ProfileScreen(
              primaryColor: AppColors.primary,
              secondaryColor: AppColors.success,
              onExport: () {},
              onImport: () {},
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        await tester.scrollUntilVisible(
          find.byKey(const Key('monthly_badges_shelf')),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          find.byKey(const Key('monthly_badge_tile_2026-12')),
          findsOneWidget,
        );
      });
    });

    testWidgets('PathScreen renders gold flame for active Streak Society (daily 30d & weekly 4w) and extinguishes on streak loss', (tester) async {
      final now = DateTime(2026, 12, 20, 12, 0);
      await withClock(Clock.fixed(now), () async {
        // Daily 30d -> gold flame active
        await tester.pumpWidget(
          _wrapUi(
            scopeKey: const ValueKey('path_daily_30'),
            stubState: const StreakState(
              streakCount: 30,
              streakSocietyUnlocked: true,
            ),
            child: const PathScreen(
              primaryColor: AppColors.primary,
              secondaryColor: AppColors.success,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const Key('streak_society_gold_flame')), findsOneWidget);

        // Weekly 4w -> gold flame active
        await tester.pumpWidget(
          _wrapUi(
            scopeKey: const ValueKey('path_weekly_4'),
            stubState: const StreakState(
              streakCount: 4,
              streakSocietyUnlocked: true,
              goalConfig: GoalConfig(streakMode: StreakMode.weekly),
            ),
            child: const PathScreen(
              primaryColor: AppColors.primary,
              secondaryColor: AppColors.success,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const Key('streak_society_gold_flame')), findsOneWidget);

        // Lost streak (0d, but streakSocietyUnlocked still true) -> flame extinguished!
        await tester.pumpWidget(
          _wrapUi(
            scopeKey: const ValueKey('path_lost_0'),
            stubState: const StreakState(
              streakCount: 0,
              streakSocietyUnlocked: true,
            ),
            child: const PathScreen(
              primaryColor: AppColors.primary,
              secondaryColor: AppColors.success,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const Key('streak_society_gold_flame')), findsNothing);
        expect(find.byKey(const Key('header_streak_pill')), findsOneWidget);
      });
    });

    testWidgets('Wardrobe keeps Streak Society frame & icon skin forever after streak loss in rustore, and hides icon skin completely in appGallery', (tester) async {
      final lostButUnlocked = StreakState.fromJson(const {
        'streak_count': 0,
        'streak_society_unlocked': true,
      });

      // 1. rustore: BOTH frame_streak_society and skin_streak_society appear in Wardrobe
      await tester.pumpWidget(
        _wrapUi(
          scopeKey: const ValueKey('wardrobe_rustore'),
          stubState: lostButUnlocked,
          storeConfig: const StoreConfig(
            channel: 'rustore',
            billingEnabled: false,
          ),
          child: const ShopScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
            initialTabIndex: 2,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      await tester.scrollUntilVisible(
        find.byKey(const Key('cosmetic_card_skin_streak_society')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.byKey(const Key('cosmetic_card_skin_streak_society')),
        findsOneWidget,
      );

      await tester.scrollUntilVisible(
        find.byKey(const Key('cosmetic_card_frame_streak_society')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.byKey(const Key('cosmetic_card_frame_streak_society')),
        findsOneWidget,
      );

      // 2. appGallery: skin_streak_society is COMPLETELY HIDDEN in Shop, Wardrobe, and IconSkinPickerSheet,
      // while frame_streak_society STILL works!
      await tester.pumpWidget(
        _wrapUi(
          scopeKey: const ValueKey('wardrobe_appgallery'),
          stubState: lostButUnlocked,
          storeConfig: const StoreConfig(
            channel: 'appgallery',
            billingEnabled: false,
          ),
          child: const ShopScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
            initialTabIndex: 2,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.byKey(const Key('cosmetic_card_skin_streak_society')),
        findsNothing,
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('cosmetic_card_frame_streak_society')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.byKey(const Key('cosmetic_card_frame_streak_society')),
        findsOneWidget,
      );

      // IconSkinPickerSheet in appGallery hides streak_society completely!
      await tester.pumpWidget(
        _wrapUi(
          scopeKey: const ValueKey('picker_appgallery'),
          stubState: lostButUnlocked,
          storeConfig: const StoreConfig(
            channel: 'appgallery',
            billingEnabled: false,
          ),
          child: const Scaffold(body: IconSkinPickerSheet()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Клуб стрика'), findsNothing);
      expect(find.text('Streak Society'), findsNothing);

      // IconSkinPickerSheet in rustore shows streak_society unlocked even when streakCount == 0!
      await tester.pumpWidget(
        _wrapUi(
          scopeKey: const ValueKey('picker_rustore'),
          stubState: lostButUnlocked,
          storeConfig: const StoreConfig(
            channel: 'rustore',
            billingEnabled: false,
          ),
          child: const Scaffold(body: IconSkinPickerSheet()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Клуб стрика'), findsOneWidget);
    });

    testWidgets('Dark + Light, RU + EN at 360x800 with 1.3x textScale render without overflow', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime(2026, 12, 22, 12, 0);
      final richState = StreakState.fromJson(const {
        'streak_count': 32,
        'max_streak': 40,
        'crystals': 640,
        'streak_society_unlocked': true,
        'unlocked_monthly_badges': ['2026-10', '2026-11', '2026-12'],
        'monthly_quest_progress': {
          'month_key': '2026-12',
          'completed_quests': 20,
          'is_claimed': false,
        },
      });

      await withClock(Clock.fixed(now), () async {
        for (final brightness in [Brightness.dark, Brightness.light]) {
          for (final locale in const [Locale('ru'), Locale('en')]) {
            // 1. GoalsScreen (MonthlyChallengeCard)
            await tester.pumpWidget(
              _wrapUi(
                scopeKey: ValueKey('goals_${brightness.name}_${locale.languageCode}'),
                stubState: richState,
                brightness: brightness,
                locale: locale,
                textScale: 1.3,
                child: const GoalsScreen(showBackButton: false),
              ),
            );
            await tester.pump(const Duration(milliseconds: 300));
            expect(tester.takeException(), isNull);

            // 2. ProfileScreen (MonthlyBadgesShelf + Streak Society tile)
            await tester.pumpWidget(
              _wrapUi(
                scopeKey: ValueKey('profile_${brightness.name}_${locale.languageCode}'),
                stubState: richState,
                brightness: brightness,
                locale: locale,
                textScale: 1.3,
                child: ProfileScreen(
                  primaryColor: AppColors.primary,
                  secondaryColor: AppColors.success,
                  onExport: () {},
                  onImport: () {},
                ),
              ),
            );
            await tester.pump(const Duration(milliseconds: 300));
            expect(tester.takeException(), isNull);

            // 3. PathScreen (Streak Society gold flame header)
            await tester.pumpWidget(
              _wrapUi(
                scopeKey: ValueKey('path_${brightness.name}_${locale.languageCode}'),
                stubState: richState,
                brightness: brightness,
                locale: locale,
                textScale: 1.3,
                child: const PathScreen(
                  primaryColor: AppColors.primary,
                  secondaryColor: AppColors.success,
                ),
              ),
            );
            await tester.pump(const Duration(milliseconds: 300));
            expect(tester.takeException(), isNull);
          }
        }
      });
    });
  });
}
