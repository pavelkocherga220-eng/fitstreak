import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/models/cosmetic_item.dart';
import 'package:fitstreak/models/course.dart';
import 'package:fitstreak/models/daily_quest.dart';
import 'package:fitstreak/models/exercise.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/workout_lesson.dart';
import 'package:fitstreak/providers/course_provider.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/providers/theme_provider.dart';
import 'package:fitstreak/screens/goals_screen.dart';
import 'package:fitstreak/screens/league_screen.dart';
import 'package:fitstreak/screens/path_screen.dart';
import 'package:fitstreak/screens/profile_screen.dart';
import 'package:fitstreak/screens/shop_screen.dart';
import 'package:fitstreak/services/storage_service.dart';
import 'package:fitstreak/services/streak_repository.dart';
import 'package:fitstreak/services/subscription_service.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:fitstreak/widgets/crystal_shop_pill.dart';
import 'package:fitstreak/widgets/victory_story_card.dart';

import 'helpers/hive_test_cleanup.dart';
import 'helpers/in_memory_secure_key_store.dart';

class _InMemorySlowRepo implements StreakRepository {
  Map<String, dynamic>? raw;
  dynamic backup;
  int writes = 0;
  final Duration delay;

  _InMemorySlowRepo({this.delay = Duration.zero});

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
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    raw = Map<String, dynamic>.from(data);
  }
}

CourseCatalog _minimalCatalog() {
  const ex = Exercise(id: 'ex1', name: 'Squat', muscleGroup: 'Legs', tips: ['Back straight']);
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

Widget _wrapUi({
  Key? scopeKey,
  required StreakRepository repo,
  required Widget child,
  Locale locale = const Locale('ru'),
  Brightness brightness = Brightness.dark,
  double textScale = 1.0,
  String accentThemeId = kDefaultAccentThemeId,
  StoreConfig storeConfig = const StoreConfig(
    channel: 'rustore',
    billingEnabled: false,
  ),
  bool hasPro = false,
  bool extraChest = false,
}) {
  return ProviderScope(
    key: scopeKey,
    overrides: [
      streakRepositoryProvider.overrideWithValue(repo),
      storeConfigProvider.overrideWithValue(storeConfig),
      hasProAccessProvider.overrideWithValue(hasPro),
      extraUnclaimedChestProvider.overrideWithValue(extraChest),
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
      theme: brightness == Brightness.dark
          ? AppTheme.dark(accentThemeId: accentThemeId)
          : AppTheme.light(accentThemeId: accentThemeId),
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
  late Directory hiveDir;

  setUp(() async {
    hiveDir = await Directory.systemTemp.createTemp('fitstreak_t47_');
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
    await safeDeleteTempDir(hiveDir);
  });

  group('Catalog & backward compatibility', () {
    test('preserves v2.0 cosmetic IDs and prices and covers Wave 1 slots and tiers', () {
      expect(cosmeticById('frame_ember')?.price, 600);
      expect(cosmeticById('frame_aurora')?.price, 1200);
      expect(cosmeticById('badge_iron_will')?.price, 1800);

      final wave1 = visibleShopCosmetics(includeWave2: false);
      expect(wave1.any((i) => i.slot == CosmeticSlot.frame), isTrue);
      expect(wave1.any((i) => i.slot == CosmeticSlot.badge), isTrue);
      expect(wave1.any((i) => i.slot == CosmeticSlot.accentTheme), isTrue);
      expect(wave1.any((i) => i.slot == CosmeticSlot.profileBackground), isTrue);
      expect(wave1.any((i) => i.slot == CosmeticSlot.victoryBackground), isTrue);
      expect(wave1.any((i) => i.slot == CosmeticSlot.iconSkin), isFalse);
      expect(wave1.any((i) => i.slot == CosmeticSlot.mascotLook), isFalse);

      expect(cosmeticById('badge_first_spark')?.price, inInclusiveRange(150, 350));
      expect(cosmeticById('profile_bg_graphite')?.price, inInclusiveRange(150, 350));
      for (final id in ['emerald', 'neon_indigo', 'ultraviolet', 'arctic_ice']) {
        final item = cosmeticById(id);
        expect(item, isNotNull, reason: 'Missing accent theme $id');
        expect(item!.slot, CosmeticSlot.accentTheme);
        expect(item.price, inInclusiveRange(450, 900));
      }
      final victoryItems = wave1.where((i) => i.slot == CosmeticSlot.victoryBackground);
      expect(victoryItems, isNotEmpty);
      for (final item in victoryItems) {
        expect(item.price, inInclusiveRange(500, 1000));
      }
      expect(cosmeticById('frame_solar_flare')?.price, inInclusiveRange(1500, 2500));
      expect(cosmeticById('badge_legend')?.price, inInclusiveRange(1500, 2500));

      expect(cosmeticById('coral')?.isFreeDefault, isTrue);
      expect(cosmeticById('gold_champion')?.isProExclusive, isTrue);
    });

    test('v1/v2 JSON loads with safe backward-compatible defaults and preserves purchases', () {
      final legacyJson = <String, dynamic>{
        'crystals': 1400,
        'owned_cosmetics': ['frame_ember', 'badge_iron_will'],
        'equipped_frame_id': 'frame_ember',
        'equipped_badge_id': 'badge_iron_will',
      };
      final state = StreakState.fromJson(legacyJson);
      expect(state.crystals, 1400);
      expect(state.ownedCosmetics, ['frame_ember', 'badge_iron_will']);
      expect(state.equippedFrameId, 'frame_ember');
      expect(state.equippedBadgeId, 'badge_iron_will');
      expect(state.equippedAccentThemeId, isNull);
      expect(state.equippedProfileBgId, isNull);
      expect(state.equippedVictoryBgId, isNull);

      final roundTrip = StreakState.fromJson(
        state
            .copyWith(
              equippedAccentThemeId: 'emerald',
              equippedProfileBgId: 'profile_bg_ocean',
              equippedVictoryBgId: 'victory_bg_neon_grid',
            )
            .toJson(),
      );
      expect(roundTrip.equippedAccentThemeId, 'emerald');
      expect(roundTrip.equippedProfileBgId, 'profile_bg_ocean');
      expect(roundTrip.equippedVictoryBgId, 'victory_bg_neon_grid');
    });
  });

  group('Purchase, equip, re-entrancy & Pro gating', () {
    test('buys and equips all Wave 1 slots and blocks double-spend', () async {
      final repo = _InMemorySlowRepo(delay: const Duration(milliseconds: 30))
        ..raw = const StreakState(crystals: 10000).toJson();
      final container = ProviderContainer(
        overrides: [
          streakRepositoryProvider.overrideWithValue(repo),
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'rustore', billingEnabled: true),
          ),
          hasProAccessProvider.overrideWithValue(false),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      final results = await Future.wait([
        notifier.buyItem('emerald'),
        notifier.buyItem('emerald'),
      ]);
      expect(results.where((ok) => ok).length, 1);
      final emeraldPrice = cosmeticById('emerald')!.price;
      expect(container.read(streakProvider).crystals, 10000 - emeraldPrice);
      expect(container.read(streakProvider).equippedAccentThemeId, 'emerald');
      expect(container.read(effectiveAccentThemeIdProvider), 'emerald');

      expect(await notifier.buyItem('profile_bg_graphite'), isTrue);
      expect(container.read(streakProvider).equippedProfileBgId, 'profile_bg_graphite');

      expect(await notifier.buyItem('victory_bg_neon_grid'), isTrue);
      expect(container.read(streakProvider).equippedVictoryBgId, 'victory_bg_neon_grid');

      expect(await notifier.buyItem('badge_first_spark'), isTrue);
      expect(container.read(streakProvider).equippedBadgeId, 'badge_first_spark');

      expect(await notifier.buyItem('frame_cobalt'), isTrue);
      expect(container.read(streakProvider).equippedFrameId, 'frame_cobalt');

      expect(await notifier.buyItem('coral'), isFalse);
      expect(await notifier.buyItem('gold_champion'), isFalse);

      notifier.equipCosmetic('gold_champion');
      expect(container.read(streakProvider).equippedAccentThemeId, 'emerald');

      notifier.equipCosmetic('coral');
      expect(container.read(effectiveAccentThemeIdProvider), 'coral');
      expect(container.read(streakProvider).equippedAccentThemeId, isNull);
    });

    test('Pro access unlocks gold_champion accent theme in both billing and dormant modes', () async {
      for (final billingEnabled in [true, false]) {
        final repo = _InMemorySlowRepo()
          ..raw = const StreakState(crystals: 0).toJson();
        final container = ProviderContainer(
          overrides: [
            streakRepositoryProvider.overrideWithValue(repo),
            storeConfigProvider.overrideWithValue(
              StoreConfig(channel: 'rustore', billingEnabled: billingEnabled),
            ),
            hasProAccessProvider.overrideWithValue(true),
          ],
        );
        addTearDown(container.dispose);

        final notifier = container.read(streakProvider.notifier);
        await notifier.ready;

        notifier.equipCosmetic('gold_champion');
        expect(container.read(streakProvider).equippedAccentThemeId, 'gold_champion');
        expect(container.read(effectiveAccentThemeIdProvider), 'gold_champion');
      }
    });
  });

  group('Accent theme overrides primary without mutating semantic colors', () {
    test('AppTheme.dark and AppTheme.light preserve success, warning, danger', () {
      for (final id in ['coral', 'emerald', 'neon_indigo', 'ultraviolet', 'arctic_ice', 'gold_champion']) {
        final dark = AppTheme.dark(accentThemeId: id);
        final light = AppTheme.light(accentThemeId: id);

        final darkColors = dark.extension<AppThemeColors>()!;
        final lightColors = light.extension<AppThemeColors>()!;

        expect(darkColors.success, AppColors.success, reason: 'dark success changed for $id');
        expect(darkColors.warning, AppColors.warning, reason: 'dark warning changed for $id');
        expect(darkColors.danger, AppColors.danger, reason: 'dark danger changed for $id');

        expect(lightColors.success, AppColors.success, reason: 'light success changed for $id');
        expect(lightColors.warning, AppColors.warning, reason: 'light warning changed for $id');
        expect(lightColors.danger, AppColors.danger, reason: 'light danger changed for $id');

        if (id != 'coral') {
          expect(darkColors.primary, isNot(AppColors.primary), reason: 'dark primary unchanged for $id');
          expect(lightColors.primary, isNot(AppColors.primary), reason: 'light primary unchanged for $id');
        }
      }
    });
  });

  group('CrystalShopPill & ShopScreen UI integration', () {
    testWidgets('indicator dot shows when affordable item or chest is ready, and opens ShopScreen in 1 tap', (tester) async {
      // Case 1: cannot afford cheapest item (150), no chest -> no dot
      final poorRepo = _InMemorySlowRepo()
        ..raw = const StreakState(crystals: 50).toJson();
      await tester.pumpWidget(
        _wrapUi(
          scopeKey: const ValueKey('poor'),
          repo: poorRepo,
          child: const Scaffold(body: Center(child: CrystalShopPill())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('crystal_shop_indicator_dot')), findsNothing);

      // Case 2: can afford starter badge (150) -> dot visible
      final richRepo = _InMemorySlowRepo()
        ..raw = const StreakState(crystals: 200).toJson();
      await tester.pumpWidget(
        _wrapUi(
          scopeKey: const ValueKey('rich'),
          repo: richRepo,
          child: const Scaffold(body: Center(child: CrystalShopPill())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('crystal_shop_indicator_dot')), findsOneWidget);

      // 1-tap opens ShopScreen (live idle mascot loops, so pump past transition)
      await tester.tap(find.byKey(const Key('crystal_shop_pill')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.byType(ShopScreen), findsOneWidget);

      // Case 3: unclaimed quest chest -> dot visible even at 0 crystals
      final now = DateTime.now();
      final todayKey = '${now.year}-${now.month}-${now.day}';
      final chestRepo = _InMemorySlowRepo()
        ..raw = StreakState(
          crystals: 0,
          questDate: todayKey,
          dailyQuests: [
            DailyQuest(
              id: 'lesson_1',
              title: 'Lesson',
              xpReward: 60,
              isCompleted: true,
              isRewardClaimed: false,
              chestRarity: ChestRarity.common,
            ),
            DailyQuest(id: 'min_15', title: '15 min', xpReward: 50),
            DailyQuest(id: 'early', title: 'Early', xpReward: 50),
          ],
        ).toJson();
      await tester.pumpWidget(
        _wrapUi(
          scopeKey: const ValueKey('chest'),
          repo: chestRepo,
          child: const Scaffold(body: Center(child: CrystalShopPill())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('crystal_shop_indicator_dot')), findsOneWidget);

      // Case 4: pluggable extraUnclaimedChestProvider -> dot visible even at 0 crystals
      final zeroRepo = _InMemorySlowRepo()
        ..raw = const StreakState(crystals: 0).toJson();
      await tester.pumpWidget(
        _wrapUi(
          scopeKey: const ValueKey('extra'),
          repo: zeroRepo,
          extraChest: true,
          child: const Scaffold(body: Center(child: CrystalShopPill())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('crystal_shop_indicator_dot')), findsOneWidget);
    });

    testWidgets('ShopScreen tabs switch between Bonuses, Cosmetics, and Wardrobe with live preview', (tester) async {
      final repo = _InMemorySlowRepo()
        ..raw = const StreakState(
          crystals: 2000,
          ownedCosmetics: ['frame_ember'],
          equippedFrameId: 'frame_ember',
        ).toJson();

      await tester.pumpWidget(
        _wrapUi(
          repo: repo,
          hasPro: true,
          child: const ShopScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // Default tab is Bonuses
      expect(find.text('Заморозка стрика'), findsOneWidget);

      // Switch to Cosmetics tab
      await tester.tap(find.byKey(const Key('shop_tab_cosmetics')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Живой предпросмотр'), findsOneWidget);

      // Tap a cosmetic card to update live preview
      await tester.scrollUntilVisible(
        find.byKey(const Key('cosmetic_card_badge_first_spark')),
        250,
        scrollable: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      );
      await tester.tap(find.text('Титул «Первая искра»'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byKey(const Key('cosmetic_live_preview_badge_first_spark')), findsOneWidget);

      // Switch to Wardrobe tab — owned frame, free coral, and Pro gold_champion are available
      await tester.tap(find.byKey(const Key('shop_tab_wardrobe')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byKey(const Key('cosmetic_card_coral')), findsOneWidget);
      expect(find.byKey(const Key('cosmetic_card_gold_champion')), findsOneWidget);
      expect(find.byKey(const Key('cosmetic_card_frame_ember')), findsOneWidget);
    });

    testWidgets('ProfileScreen applies equipped profile bg and localized badge shortLabel', (tester) async {
      final repo = _InMemorySlowRepo()
        ..raw = const StreakState(
          ownedCosmetics: ['badge_first_spark', 'profile_bg_ocean'],
          equippedBadgeId: 'badge_first_spark',
          equippedProfileBgId: 'profile_bg_ocean',
        ).toJson();

      await tester.pumpWidget(
        _wrapUi(
          repo: repo,
          locale: const Locale('en'),
          child: ProfileScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
            onExport: () {},
            onImport: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('profile_bg_layer_profile_bg_ocean')), findsOneWidget);
      expect(find.text('First Spark'), findsOneWidget);
      expect(find.text('Iron Will'), findsNothing);
    });

    testWidgets('VictoryStoryCard applies equipped victory background layer', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          locale: const Locale('ru'),
          supportedLocales: const [Locale('ru'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const Scaffold(
            body: SingleChildScrollView(
              child: VictoryStoryCard(
                streakCount: 7,
                isWeeklyStreak: false,
                title: 'Morning Flow',
                subtitle: '12 min',
                durationValue: '12:00',
                xpValue: '+60',
                thirdValue: '3',
                thirdLabel: 'Exercises',
                victoryBgId: 'victory_bg_neon_grid',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('victory_bg_layer_victory_bg_neon_grid')), findsOneWidget);
    });
  });

  group('Compact 360x800 @ textScale 1.3x smoke (Dark/Light, RU/EN)', () {
    for (final brightness in [Brightness.dark, Brightness.light]) {
      for (final locale in [const Locale('ru'), const Locale('en')]) {
        testWidgets(
          'ShopScreen (all 3 tabs) has no overflow (${brightness.name}, ${locale.languageCode})',
          (tester) async {
            tester.view.physicalSize = const Size(360, 800);
            tester.view.devicePixelRatio = 1.0;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);

            final repo = _InMemorySlowRepo()
              ..raw = const StreakState(
                crystals: 1200,
                ownedCosmetics: ['frame_ember', 'badge_first_spark', 'emerald'],
                equippedFrameId: 'frame_ember',
                equippedBadgeId: 'badge_first_spark',
                equippedAccentThemeId: 'emerald',
              ).toJson();

            await tester.pumpWidget(
              _wrapUi(
                repo: repo,
                locale: locale,
                brightness: brightness,
                textScale: 1.3,
                accentThemeId: 'emerald',
                hasPro: true,
                child: const ShopScreen(
                  primaryColor: AppColors.success,
                  secondaryColor: AppColors.success,
                ),
              ),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 350));
            expect(tester.takeException(), isNull);

            await tester.tap(find.byKey(const Key('shop_tab_cosmetics')));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 350));
            expect(tester.takeException(), isNull);

            await tester.tap(find.byKey(const Key('shop_tab_wardrobe')));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 350));
            expect(tester.takeException(), isNull);
          },
        );
      }
    }

    testWidgets('PathScreen, GoalsScreen, LeagueScreen, ProfileScreen fit CrystalShopPill at 360x800 1.3x', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _InMemorySlowRepo()
        ..raw = const StreakState(streakCount: 12, weeklyXp: 1450, crystals: 9999).toJson();

      for (final screen in <Widget>[
        const PathScreen(primaryColor: AppColors.primary, secondaryColor: AppColors.success),
        const GoalsScreen(showBackButton: false),
        const LeagueScreen(primaryColor: AppColors.primary, secondaryColor: AppColors.success),
        ProfileScreen(
          primaryColor: AppColors.primary,
          secondaryColor: AppColors.success,
          onExport: () {},
          onImport: () {},
        ),
      ]) {
        await tester.pumpWidget(
          _wrapUi(
            scopeKey: ValueKey(screen.runtimeType),
            repo: repo,
            textScale: 1.3,
            child: screen,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byKey(const Key('crystal_shop_pill')), findsOneWidget);
        final err = tester.takeException();
        expect(
          err,
          isNull,
          reason: 'Overflow in ${screen.runtimeType}: $err',
        );
      }
    });
  });

  group('applyCosmeticEquip helper', () {
    test('equips and toggles non-accent slots, resets free default accent theme', () {
      const base = StreakState();
      final frame = cosmeticById('frame_ember')!;
      final badge = cosmeticById('badge_first_spark')!;
      final profBg = cosmeticById('profile_bg_graphite')!;
      final vicBg = cosmeticById('victory_bg_neon_grid')!;
      final look = cosmeticById('mascot_fire_warrior')!;
      final emerald = cosmeticById('emerald')!;
      final coral = cosmeticById(kDefaultAccentThemeId)!;

      // Equip with toggle: false (purchase path) never clears.
      var st = applyCosmeticEquip(base, frame, toggle: false);
      expect(st.equippedFrameId, frame.id);
      st = applyCosmeticEquip(st, frame, toggle: false);
      expect(st.equippedFrameId, frame.id);
      // Toggle: true un-equips when already equipped.
      st = applyCosmeticEquip(st, frame, toggle: true);
      expect(st.equippedFrameId, isNull);

      st = applyCosmeticEquip(st, badge, toggle: true);
      expect(st.equippedBadgeId, badge.id);
      st = applyCosmeticEquip(st, badge, toggle: true);
      expect(st.equippedBadgeId, isNull);

      st = applyCosmeticEquip(st, profBg, toggle: true);
      expect(st.equippedProfileBgId, profBg.id);
      st = applyCosmeticEquip(st, profBg, toggle: true);
      expect(st.equippedProfileBgId, isNull);

      st = applyCosmeticEquip(st, vicBg, toggle: true);
      expect(st.equippedVictoryBgId, vicBg.id);
      st = applyCosmeticEquip(st, vicBg, toggle: true);
      expect(st.equippedVictoryBgId, isNull);

      st = applyCosmeticEquip(st, look, toggle: true);
      expect(st.equippedMascotLookId, look.id);
      st = applyCosmeticEquip(st, look, toggle: true);
      expect(st.equippedMascotLookId, isNull);

      st = applyCosmeticEquip(st, emerald, toggle: true);
      expect(st.equippedAccentThemeId, emerald.id);
      st = applyCosmeticEquip(st, emerald, toggle: true);
      expect(st.equippedAccentThemeId, emerald.id);
      st = applyCosmeticEquip(st, coral, toggle: true);
      expect(st.equippedAccentThemeId, isNull);
    });
  });
}
