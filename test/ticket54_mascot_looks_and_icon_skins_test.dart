import 'dart:io';

import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/logic/mascot_asset_resolver.dart';
import 'package:fitstreak/models/cosmetic_item.dart';
import 'package:fitstreak/models/course.dart';
import 'package:fitstreak/models/exercise.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/workout_lesson.dart';
import 'package:fitstreak/providers/course_provider.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/shop_screen.dart';
import 'package:fitstreak/services/cover_asset_resolver.dart';
import 'package:fitstreak/services/icon_skin_service.dart';
import 'package:fitstreak/services/storage_service.dart';
import 'package:fitstreak/services/streak_repository.dart';
import 'package:fitstreak/services/subscription_service.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:fitstreak/widgets/crystal_shop_pill.dart';
import 'package:fitstreak/widgets/icon_skin_picker_sheet.dart';
import 'package:fitstreak/widgets/mascot_companion.dart';
import 'package:fitstreak/widgets/victory_story_card.dart';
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

Set<String> _allWave2MascotAssets() {
  const basePoses = [
    'bear_welcome',
    'bear_ready',
    'bear_victory',
    'bear_urgent',
    'bear_freeze',
    'bear_sad',
    'bear_icon',
  ];
  const showcasePoses = ['bear_ready', 'bear_victory', 'bear_icon'];
  return {
    for (final p in basePoses) 'assets/mascot/$p.webp',
    for (final folder in MascotAssetResolver.knownLookFolders)
      for (final p in showcasePoses) 'assets/mascot/looks/$folder/$p.webp',
  };
}

Widget _wrapUi({
  Key? scopeKey,
  required StreakRepository repo,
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
      streakRepositoryProvider.overrideWithValue(repo),
      storeConfigProvider.overrideWithValue(storeConfig),
      hasProAccessProvider.overrideWithValue(hasPro),
      extraUnclaimedChestProvider.overrideWithValue(false),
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

class _InMemoryRepo implements StreakRepository {
  Map<String, dynamic>? raw;
  dynamic backup;
  final Duration delay;

  _InMemoryRepo({this.delay = Duration.zero});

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

void main() {
  late Directory hiveDir;

  setUp(() async {
    hiveDir = await Directory.systemTemp.createTemp('fitstreak_t54_');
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

  group('MascotAssetResolver & CoverAssetResolver showcase fallback', () {
    test('resolves ready, victory, icon for all 3 looks and falls back safely for rare poses & unknown looks', () async {
      const looks = {
        'mascot_fire_warrior': 'fire_warrior',
        'mascot_arctic_athlete': 'arctic_athlete',
        'mascot_neon_sprinter': 'neon_sprinter',
      };
      const showcasePoses = ['bear_ready', 'bear_victory', 'bear_icon'];
      const rarePoses = ['bear_sad', 'bear_urgent', 'bear_freeze', 'bear_welcome'];

      final cachedAssets = <String>{
        for (final p in [...showcasePoses, ...rarePoses]) 'assets/mascot/$p.webp',
        for (final folder in looks.values)
          for (final p in showcasePoses) 'assets/mascot/looks/$folder/$p.webp',
      };
      CoverAssetResolver.setCachedAssetsForTest(cachedAssets);

      for (final entry in looks.entries) {
        final lookId = entry.key;
        final folder = entry.value;
        for (final pose in showcasePoses) {
          expect(
            MascotAssetResolver.resolvePoseAssetPath(pose, lookId: lookId),
            'assets/mascot/looks/$folder/$pose.webp',
          );
          expect(
            MascotAssetResolver.resolvePoseAssetPath(pose, lookId: folder),
            'assets/mascot/looks/$folder/$pose.webp',
          );
          expect(
            await CoverAssetResolver.mascotPose(pose, lookId: lookId),
            'assets/mascot/looks/$folder/$pose.webp',
          );
        }
        for (final pose in rarePoses) {
          expect(
            MascotAssetResolver.resolvePoseAssetPath(pose, lookId: lookId),
            'assets/mascot/$pose.webp',
            reason: '$pose must fall back to base mascot even when $lookId is equipped',
          );
          expect(
            await CoverAssetResolver.mascotPose(pose, lookId: lookId),
            'assets/mascot/$pose.webp',
          );
        }
      }

      // Unknown or null look ID always falls back to base mascot.
      expect(
        MascotAssetResolver.resolvePoseAssetPath('bear_ready', lookId: null),
        'assets/mascot/bear_ready.webp',
      );
      expect(
        MascotAssetResolver.resolvePoseAssetPath('bear_victory', lookId: 'mascot_unknown_99'),
        'assets/mascot/bear_victory.webp',
      );
      expect(
        await CoverAssetResolver.mascotPose('bear_ready', lookId: 'mascot_unknown_99'),
        'assets/mascot/bear_ready.webp',
      );

      // Missing look asset in manifest falls back gracefully to base mascot.
      CoverAssetResolver.setCachedAssetsForTest({'assets/mascot/bear_ready.webp'});
      expect(
        await CoverAssetResolver.mascotPose('bear_ready', lookId: 'mascot_fire_warrior'),
        'assets/mascot/bear_ready.webp',
      );
    });
  });

  group('Wave 2 catalog, pricing & appGallery filtering', () {
    test('defines 3 mascot looks (1000-2000 cr) and 3 purchasable icon skins (800-1200 cr)', () {
      const lookIds = [
        'mascot_fire_warrior',
        'mascot_arctic_athlete',
        'mascot_neon_sprinter',
      ];
      for (final id in lookIds) {
        final item = cosmeticById(id);
        expect(item, isNotNull, reason: 'Missing mascot look $id');
        expect(item!.slot, CosmeticSlot.mascotLook);
        expect(item.wave, 2);
        expect(item.price, inInclusiveRange(1000, 2000));
      }

      const skinIds = [
        'skin_emerald_pulse',
        'skin_arctic_ice',
        'skin_neon_indigo',
      ];
      for (final id in skinIds) {
        final item = cosmeticById(id);
        expect(item, isNotNull, reason: 'Missing icon skin $id');
        expect(item!.slot, CosmeticSlot.iconSkin);
        expect(item.wave, 2);
        expect(item.price, inInclusiveRange(800, 1200));
      }

      final rustoreShop = visibleShopCosmetics(includeIconSkins: true);
      expect(rustoreShop.where((i) => i.slot == CosmeticSlot.mascotLook).length, 3);
      expect(rustoreShop.where((i) => i.slot == CosmeticSlot.iconSkin).length, 3);

      final appGalleryShop = visibleShopCosmetics(includeIconSkins: false);
      expect(appGalleryShop.where((i) => i.slot == CosmeticSlot.mascotLook).length, 3);
      expect(appGalleryShop.where((i) => i.slot == CosmeticSlot.iconSkin), isEmpty);
    });

    test('canAffordAnyUnownedCosmetic hides iconSkin affordability in appGallery', () {
      final nonIconIds = purchasableCosmetics(includeIconSkins: false)
          .map((i) => i.id)
          .toList();
      final stateOwningAllNonIcons = StreakState(
        crystals: 1200,
        ownedCosmetics: nonIconIds,
      );

      expect(
        canAffordAnyUnownedCosmetic(
          stateOwningAllNonIcons,
          includeIconSkins: true,
        ),
        isTrue,
      );
      expect(
        canAffordAnyUnownedCosmetic(
          stateOwningAllNonIcons,
          includeIconSkins: false,
        ),
        isFalse,
      );
    });
  });

  group('StreakState & StreakNotifier Wave 2 purchase and equip', () {
    test('StreakState round-trips equippedMascotLookId and syncs ownedIconSkinIds with ownedCosmetics', () {
      final legacy = StreakState.fromJson(const {'crystals': 500});
      expect(legacy.equippedMascotLookId, isNull);
      expect(legacy.ownedIconSkinIds, isEmpty);

      final upgraded = StreakState.fromJson(const {
        'crystals': 500,
        'owned_cosmetics': ['skin_emerald_pulse', 'mascot_fire_warrior'],
        'equipped_mascot_look_id': 'mascot_fire_warrior',
      });
      expect(upgraded.equippedMascotLookId, 'mascot_fire_warrior');
      expect(upgraded.ownedIconSkinIds, contains('emerald_pulse'));

      final fromIconSkinsOnly = StreakState.fromJson(const {
        'owned_icon_skin_ids': ['arctic_ice'],
      });
      expect(fromIconSkinsOnly.ownedIconSkinIds, contains('arctic_ice'));
      expect(fromIconSkinsOnly.ownedCosmetics, contains('skin_arctic_ice'));

      final json = upgraded.toJson();
      expect(json['equipped_mascot_look_id'], 'mascot_fire_warrior');
      expect(json['owned_icon_skin_ids'], contains('emerald_pulse'));
    });

    test('purchases & toggles mascotLook with double-spend protection', () async {
      final repo = _InMemoryRepo(delay: const Duration(milliseconds: 25))
        ..raw = const StreakState(crystals: 5000).toJson();
      final container = ProviderContainer(
        overrides: [
          streakRepositoryProvider.overrideWithValue(repo),
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'rustore', billingEnabled: false),
          ),
          hasProAccessProvider.overrideWithValue(false),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      final price = cosmeticById('mascot_fire_warrior')!.price;
      final results = await Future.wait([
        notifier.buyItem('mascot_fire_warrior'),
        notifier.buyItem('mascot_fire_warrior'),
      ]);
      expect(results.where((ok) => ok).length, 1);
      expect(container.read(streakProvider).crystals, 5000 - price);
      expect(
        container.read(streakProvider).equippedMascotLookId,
        'mascot_fire_warrior',
      );
      expect(
        container.read(streakProvider).ownedCosmetics,
        contains('mascot_fire_warrior'),
      );

      // Toggle off back to base mascot
      notifier.equipCosmetic('mascot_fire_warrior');
      expect(container.read(streakProvider).equippedMascotLookId, isNull);

      // Re-equip owned look
      notifier.equipCosmetic('mascot_fire_warrior');
      expect(
        container.read(streakProvider).equippedMascotLookId,
        'mascot_fire_warrior',
      );

      // Unowned look cannot be equipped
      notifier.equipCosmetic('mascot_neon_sprinter');
      expect(
        container.read(streakProvider).equippedMascotLookId,
        'mascot_fire_warrior',
      );
    });

    test('purchases iconSkin in rustore and rejects iconSkin purchase in appGallery', () async {
      // rustore: allowed
      final rustoreRepo = _InMemoryRepo(delay: const Duration(milliseconds: 25))
        ..raw = const StreakState(crystals: 3000).toJson();
      final rustoreContainer = ProviderContainer(
        overrides: [
          streakRepositoryProvider.overrideWithValue(rustoreRepo),
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'rustore', billingEnabled: false),
          ),
          hasProAccessProvider.overrideWithValue(false),
        ],
      );
      addTearDown(rustoreContainer.dispose);

      final rustoreNotifier = rustoreContainer.read(streakProvider.notifier);
      await rustoreNotifier.ready;

      final skinPrice = cosmeticById('skin_emerald_pulse')!.price;
      final results = await Future.wait([
        rustoreNotifier.buyItem('skin_emerald_pulse'),
        rustoreNotifier.buyItem('skin_emerald_pulse'),
      ]);
      expect(results.where((ok) => ok).length, 1);
      final st = rustoreContainer.read(streakProvider);
      expect(st.crystals, 3000 - skinPrice);
      expect(st.ownedCosmetics, contains('skin_emerald_pulse'));
      expect(st.ownedIconSkinIds, contains('emerald_pulse'));

      expect(
        IconSkin.emeraldPulse.isUnlocked(
          streakCount: 0,
          hasProAccess: false,
          ownedIconSkinIds: st.ownedIconSkinIds,
        ),
        isTrue,
      );
      expect(
        IconSkin.arcticIce.isUnlocked(
          streakCount: 99,
          hasProAccess: true,
          ownedIconSkinIds: st.ownedIconSkinIds,
        ),
        isFalse,
      );

      // appGallery: rejected completely
      final agRepo = _InMemoryRepo()
        ..raw = const StreakState(crystals: 3000).toJson();
      final agContainer = ProviderContainer(
        overrides: [
          streakRepositoryProvider.overrideWithValue(agRepo),
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'appgallery', billingEnabled: false),
          ),
          hasProAccessProvider.overrideWithValue(false),
        ],
      );
      addTearDown(agContainer.dispose);

      final agNotifier = agContainer.read(streakProvider.notifier);
      await agNotifier.ready;

      expect(await agNotifier.buyItem('skin_emerald_pulse'), isFalse);
      expect(agContainer.read(streakProvider).crystals, 3000);
      expect(agContainer.read(streakProvider).ownedIconSkinIds, isEmpty);
      expect(agContainer.read(streakProvider).ownedCosmetics, isEmpty);
    });
  });

  group('UI integration: MascotCompanion, VictoryStoryCard, ShopScreen, Wardrobe & IconSkinPickerSheet', () {
    const channel = MethodChannel(IconSkinService.channelName);

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    testWidgets('MascotCompanion and VictoryStoryCard render equipped look for showcase poses and base for rare poses', (tester) async {
      CoverAssetResolver.setCachedAssetsForTest(_allWave2MascotAssets());
      final repo = _InMemoryRepo()
        ..raw = const StreakState(
          ownedCosmetics: ['mascot_arctic_athlete'],
          equippedMascotLookId: 'mascot_arctic_athlete',
        ).toJson();

      await tester.pumpWidget(
        _wrapUi(
          repo: repo,
          child: const Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  MascotCompanion(
                    key: Key('ready_mascot'),
                    pose: 'bear_ready',
                    size: 64,
                    animate: false,
                    enableIdle: false,
                    fallback: SizedBox.shrink(),
                  ),
                  MascotCompanion(
                    key: Key('urgent_mascot'),
                    pose: 'bear_urgent',
                    size: 64,
                    animate: false,
                    enableIdle: false,
                    fallback: SizedBox.shrink(),
                  ),
                  VictoryStoryCard(
                    streakCount: 12,
                    isWeeklyStreak: false,
                    title: 'Strength',
                    subtitle: '15 min',
                    durationValue: '15:00',
                    xpValue: '+80',
                    thirdValue: '4',
                    thirdLabel: 'Exercises',
                    mascotLookId: 'mascot_neon_sprinter',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final readyImg = tester.widget<Image>(
        find.descendant(
          of: find.byKey(const Key('ready_mascot')),
          matching: find.byType(Image),
        ),
      );
      expect(
        (readyImg.image as AssetImage).assetName,
        'assets/mascot/looks/arctic_athlete/bear_ready.webp',
      );

      final urgentImg = tester.widget<Image>(
        find.descendant(
          of: find.byKey(const Key('urgent_mascot')),
          matching: find.byType(Image),
        ),
      );
      expect(
        (urgentImg.image as AssetImage).assetName,
        'assets/mascot/bear_urgent.webp',
      );

      final victoryImg = tester.widget<Image>(
        find.descendant(
          of: find.byType(VictoryStoryCard),
          matching: find.byType(Image),
        ),
      );
      expect(
        (victoryImg.image as AssetImage).assetName,
        'assets/mascot/looks/neon_sprinter/bear_victory.webp',
      );
    });

    testWidgets('ShopScreen buys & equips mascotLook, updates shopkeeper banner, and buys & applies iconSkin via confirmation dialog in Wardrobe', (tester) async {
      CoverAssetResolver.setCachedAssetsForTest(_allWave2MascotAssets());
      final setCalls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getActiveSkin') return 'classic';
        if (call.method == 'setActiveSkin') {
          setCalls.add(call);
          return call.arguments['skinId'];
        }
        return null;
      });

      final repo = _InMemoryRepo()
        ..raw = const StreakState(crystals: 4000).toJson();

      await tester.pumpWidget(
        _wrapUi(
          repo: repo,
          child: const ShopScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
            initialTabIndex: 1,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Filter to Mascot Looks and buy fire_warrior
      await tester.scrollUntilVisible(
        find.byKey(const Key('shop_filter_mascotLook')),
        200,
        scrollable: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.right,
        ),
      );
      await tester.tap(find.byKey(const Key('shop_filter_mascotLook')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(
        find.byKey(const Key('cosmetic_live_preview_mascot_fire_warrior')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('preview_mascot_look_mascot_fire_warrior')),
        findsOneWidget,
      );

      final firePrice = cosmeticById('mascot_fire_warrior')!.price;
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('cosmetic_card_mascot_fire_warrior')),
          matching: find.text('$firePrice'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Shopkeeper mascot now renders the equipped fire_warrior look!
      final shopkeeperImg = tester.widget<Image>(
        find.descendant(
          of: find.byKey(const Key('shopkeeper_mascot')),
          matching: find.byType(Image),
        ),
      );
      expect(
        (shopkeeperImg.image as AssetImage).assetName,
        'assets/mascot/looks/fire_warrior/bear_ready.webp',
      );

      // Filter to Icon Skins and buy skin_emerald_pulse
      await tester.scrollUntilVisible(
        find.byKey(const Key('shop_filter_iconSkin')),
        200,
        scrollable: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.right,
        ),
      );
      await tester.tap(find.byKey(const Key('shop_filter_iconSkin')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(
        find.byKey(const Key('cosmetic_live_preview_skin_emerald_pulse')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('preview_icon_skin_skin_emerald_pulse')),
        findsOneWidget,
      );

      final skinPrice = cosmeticById('skin_emerald_pulse')!.price;
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('cosmetic_card_skin_emerald_pulse')),
          matching: find.text('$skinPrice'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Purchasing an icon skin must NOT silently switch launcher alias.
      expect(setCalls, isEmpty);

      // Switch to Wardrobe tab and apply owned skin_emerald_pulse via confirmation dialog.
      await tester.tap(find.byKey(const Key('shop_tab_wardrobe')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.scrollUntilVisible(
        find.byKey(const Key('cosmetic_card_skin_emerald_pulse')),
        200,
        scrollable: find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      );
      await tester.pump();

      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('cosmetic_card_skin_emerald_pulse')),
          matching: find.text('Применить'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // Safe confirmation dialog appears; Cancel must not switch.
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Обновление иконки'), findsOneWidget);
      await tester.tap(find.text('Отмена'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(setCalls, isEmpty);

      // Confirm applies the icon skin!
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('cosmetic_card_skin_emerald_pulse')),
          matching: find.text('Применить'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Применить'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(setCalls.length, 1);
      expect(setCalls.single.arguments, {'skinId': 'emerald_pulse'});
    });

    testWidgets('IconSkinPickerSheet gates unowned purchasable skins and applies owned ones via confirmation dialog', (tester) async {
      final setCalls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getActiveSkin') return 'classic';
        if (call.method == 'setActiveSkin') {
          setCalls.add(call);
          return call.arguments['skinId'];
        }
        return null;
      });

      final repo = _InMemoryRepo()
        ..raw = const StreakState(
          ownedCosmetics: ['skin_emerald_pulse'],
          ownedIconSkinIds: ['emerald_pulse'],
        ).toJson();

      await tester.pumpWidget(
        _wrapUi(
          repo: repo,
          child: const Scaffold(body: IconSkinPickerSheet()),
        ),
      );
      await tester.pumpAndSettle();

      // Unowned arctic_ice shows crystal price and does NOT open confirmation dialog.
      await tester.scrollUntilVisible(
        find.text('Арктический лёд'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Арктический лёд'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(setCalls, isEmpty);

      // Owned emerald_pulse opens confirmation dialog and invokes setActiveSkin.
      await tester.ensureVisible(find.text('Изумрудный пульс'));
      await tester.tap(find.text('Изумрудный пульс'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.text('Применить'));
      await tester.pumpAndSettle();

      expect(setCalls.length, 1);
      expect(setCalls.single.arguments, {'skinId': 'emerald_pulse'});
    });

    testWidgets('appGallery completely hides iconSkin in Shop, Wardrobe, and CrystalShopPill indicator', (tester) async {
      CoverAssetResolver.setCachedAssetsForTest(_allWave2MascotAssets());
      final nonIconIds = purchasableCosmetics(includeIconSkins: false)
          .map((i) => i.id)
          .toList();

      // 1. CrystalShopPill dot: hidden in appGallery, visible in rustore
      final pillRepo = _InMemoryRepo()
        ..raw = StreakState(
          crystals: 1200,
          ownedCosmetics: nonIconIds,
        ).toJson();

      await tester.pumpWidget(
        _wrapUi(
          scopeKey: const ValueKey('pill_ag'),
          repo: pillRepo,
          storeConfig: const StoreConfig(
            channel: 'appgallery',
            billingEnabled: false,
          ),
          child: const Scaffold(body: Center(child: CrystalShopPill())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('crystal_shop_indicator_dot')), findsNothing);

      await tester.pumpWidget(
        _wrapUi(
          scopeKey: const ValueKey('pill_rs'),
          repo: pillRepo,
          storeConfig: const StoreConfig(
            channel: 'rustore',
            billingEnabled: false,
          ),
          child: const Scaffold(body: Center(child: CrystalShopPill())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('crystal_shop_indicator_dot')), findsOneWidget);

      // 2. ShopScreen Cosmetics & Wardrobe in appGallery: zero iconSkin filter or cards
      final shopRepo = _InMemoryRepo()
        ..raw = const StreakState(
          crystals: 3000,
          ownedCosmetics: ['mascot_fire_warrior', 'skin_emerald_pulse'],
          ownedIconSkinIds: ['emerald_pulse'],
        ).toJson();

      await tester.pumpWidget(
        _wrapUi(
          scopeKey: const ValueKey('shop_ag'),
          repo: shopRepo,
          storeConfig: const StoreConfig(
            channel: 'appgallery',
            billingEnabled: false,
          ),
          child: const ShopScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
            initialTabIndex: 1,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byKey(const Key('shop_filter_iconSkin')), findsNothing);
      expect(find.byKey(const Key('shop_filter_mascotLook')), findsOneWidget);
      expect(find.byKey(const Key('cosmetic_card_skin_emerald_pulse')), findsNothing);
      expect(find.byKey(const Key('cosmetic_card_skin_arctic_ice')), findsNothing);
      expect(find.byKey(const Key('cosmetic_card_skin_neon_indigo')), findsNothing);

      // Switch to Wardrobe tab — owned skin_emerald_pulse must still be hidden in appGallery!
      await tester.tap(find.byKey(const Key('shop_tab_wardrobe')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byKey(const Key('cosmetic_card_mascot_fire_warrior')), findsOneWidget);
      expect(find.byKey(const Key('cosmetic_card_skin_emerald_pulse')), findsNothing);
    });

    for (final brightness in [Brightness.dark, Brightness.light]) {
      for (final locale in [const Locale('ru'), const Locale('en')]) {
        testWidgets(
          'Wave 2 ShopScreen (mascotLook, iconSkin, Wardrobe) fits 360x800 @ 1.3x (${brightness.name}, ${locale.languageCode})',
          (tester) async {
            CoverAssetResolver.setCachedAssetsForTest(_allWave2MascotAssets());
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
                .setMockMethodCallHandler(channel, (call) async {
              if (call.method == 'getActiveSkin') return 'classic';
              return null;
            });

            tester.view.physicalSize = const Size(360, 800);
            tester.view.devicePixelRatio = 1.0;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);

            final repo = _InMemoryRepo()
              ..raw = const StreakState(
                crystals: 3000,
                ownedCosmetics: ['mascot_fire_warrior', 'skin_emerald_pulse'],
                ownedIconSkinIds: ['emerald_pulse'],
                equippedMascotLookId: 'mascot_fire_warrior',
              ).toJson();

            await tester.pumpWidget(
              _wrapUi(
                repo: repo,
                locale: locale,
                brightness: brightness,
                textScale: 1.3,
                child: const ShopScreen(
                  primaryColor: AppColors.primary,
                  secondaryColor: AppColors.success,
                  initialTabIndex: 1,
                ),
              ),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            expect(tester.takeException(), isNull);

            // Filter Mascot Looks
            await tester.scrollUntilVisible(
              find.byKey(const Key('shop_filter_mascotLook')),
              200,
              scrollable: find.byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.right,
              ),
            );
            await tester.tap(find.byKey(const Key('shop_filter_mascotLook')));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 250));
            expect(tester.takeException(), isNull);

            // Filter Icon Skins
            await tester.scrollUntilVisible(
              find.byKey(const Key('shop_filter_iconSkin')),
              200,
              scrollable: find.byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.right,
              ),
            );
            await tester.tap(find.byKey(const Key('shop_filter_iconSkin')));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 250));
            expect(tester.takeException(), isNull);

            // Wardrobe tab
            await tester.tap(find.byKey(const Key('shop_tab_wardrobe')));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });
}
