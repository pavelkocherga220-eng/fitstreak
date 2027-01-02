import 'package:clock/clock.dart';
import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/l10n/app_strings.dart';
import 'package:fitstreak/models/cosmetic_item.dart';
import 'package:fitstreak/models/custom_interval.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/shop_screen.dart';
import 'package:fitstreak/services/paywall_navigator.dart';
import 'package:fitstreak/services/streak_repository.dart';
import 'package:fitstreak/services/subscription_service.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:fitstreak/widgets/user_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeRepo extends StreakRepository {
  Map<String, dynamic>? stored;
  int writes = 0;

  _FakeRepo([this.stored]) : super(openBox: () => throw UnsupportedError('fake'));

  @override
  Future<dynamic> readRawState() async => stored;

  @override
  Future<dynamic> readBackupState() async => null;

  @override
  Future<void> writeStateWithBackup(Map<String, dynamic> stateJson) async {
    writes++;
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

class _FixedSubscriptionNotifier extends SubscriptionNotifier {
  final bool pro;
  _FixedSubscriptionNotifier(this.pro);

  @override
  SubscriptionState build() => SubscriptionState(isPro: pro);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Pro monthly free streak repair', () {
    test('paying Pro gets 1 free repair/month, then pays crystals until next month', () async {
      final jan = DateTime(2026, 1, 15, 12);
      final feb = DateTime(2026, 2, 2, 12);

      await withClock(Clock.fixed(jan), () async {
        final repo = _FakeRepo(
          StreakState(
            crystals: 100,
            lostStreakCount: 12,
            streakLostAt: jan.subtract(const Duration(hours: 6)),
          ).toJson(),
        );
        final container = ProviderContainer(
          overrides: [
            streakRepositoryProvider.overrideWithValue(repo),
            storeConfigProvider.overrideWithValue(
              const StoreConfig(channel: 'google_play', billingEnabled: true),
            ),
            subscriptionProvider.overrideWith(() => _FixedSubscriptionNotifier(true)),
          ],
        );
        addTearDown(container.dispose);

        final notifier = container.read(streakProvider.notifier);
        await notifier.ready;

        expect(notifier.hasFreeProRepairAvailable(now: jan), isTrue);
        expect(await notifier.repairStreak(now: jan), isTrue);

        final afterFirst = container.read(streakProvider);
        expect(afterFirst.streakCount, 12);
        expect(afterFirst.crystals, 100); // Free!
        expect(afterFirst.lastFreeRepairMonth, '2026-01');
        expect(notifier.hasFreeProRepairAvailable(now: jan), isFalse);

        // Simulate second streak loss in the SAME month -> crystals required (100 < 500 -> false).
        container.read(streakProvider.notifier).state = afterFirst.copyWith(
          lostStreakCount: 8,
          streakLostAt: jan.subtract(const Duration(hours: 2)),
        );
        expect(await notifier.repairStreak(now: jan), isFalse);

        // Next month (Feb): free repair available again!
        container.read(streakProvider.notifier).state =
            container.read(streakProvider).copyWith(
                  lostStreakCount: 8,
                  streakLostAt: feb.subtract(const Duration(hours: 4)),
                );
        expect(notifier.hasFreeProRepairAvailable(now: feb), isTrue);
        expect(await notifier.repairStreak(now: feb), isTrue);
        expect(container.read(streakProvider).lastFreeRepairMonth, '2026-02');
        expect(container.read(streakProvider).crystals, 100);
      });
    });

    test('dormant billing (BILLING_ENABLED=false) does NOT grant free monthly repair', () async {
      final now = DateTime(2026, 1, 15, 12);
      final repo = _FakeRepo(
        StreakState(
          crystals: 600,
          lostStreakCount: 7,
          streakLostAt: now.subtract(const Duration(hours: 3)),
        ).toJson(),
      );
      final container = ProviderContainer(
        overrides: [
          streakRepositoryProvider.overrideWithValue(repo),
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'rustore', billingEnabled: false),
          ),
          subscriptionProvider.overrideWith(() => _FixedSubscriptionNotifier(true)),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      expect(notifier.hasFreeProRepairAvailable(now: now), isFalse);
      expect(await notifier.repairStreak(now: now), isTrue);
      expect(container.read(streakProvider).crystals, 100); // Deducted 500!
      expect(container.read(streakProvider).lastFreeRepairMonth, isNull);
    });
  });

  group('Circuit multi-presets (1 Free / 10 Pro)', () {
    test('v1.0 JSON without circuit_presets synthesizes single default preset', () {
      final st = StreakState.fromJson({
        'custom_circuit': [
          {'name': 'Plank', 'work': 40, 'rest': 15},
        ],
        'custom_laps': 3,
      });
      expect(st.effectiveCircuitPresets, hasLength(1));
      expect(st.effectiveCircuitPresets.first.exercises.first.name, 'Plank');
      expect(st.effectiveCircuitPresets.first.laps, 3);
    });

    test('Free caps creation at 1 preset while preserving graceful degradation for >1', () async {
      final existingPresets = [
        const CustomCircuitPreset(
          id: 'p1',
          name: 'Morning',
          exercises: [CustomInterval(name: 'Squats', workSeconds: 30, restSeconds: 10)],
          laps: 2,
        ),
        const CustomCircuitPreset(
          id: 'p2',
          name: 'Evening',
          exercises: [CustomInterval(name: 'Plank', workSeconds: 45, restSeconds: 15)],
          laps: 3,
        ),
      ];
      final repo = _FakeRepo(
        StreakState(
          circuitPresets: existingPresets,
          activeCircuitPresetId: 'p1',
          customCircuit: existingPresets.first.exercises,
          customLaps: 2,
        ).toJson(),
      );
      final container = ProviderContainer(
        overrides: [
          streakRepositoryProvider.overrideWithValue(repo),
          storeConfigProvider.overrideWithValue(
            const StoreConfig(channel: 'google_play', billingEnabled: true),
          ),
          subscriptionProvider.overrideWith(() => _FixedSubscriptionNotifier(false)),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      // Cannot create beyond Free cap of 1.
      expect(notifier.createCircuitPreset(name: 'Extra'), isFalse);
      // Existing >1 presets stay selectable and deletable!
      expect(notifier.selectCircuitPreset('p2'), isTrue);
      expect(container.read(streakProvider).customCircuit.first.name, 'Plank');
      expect(container.read(streakProvider).customLaps, 3);
      expect(notifier.deleteCircuitPreset('p2'), isTrue);
      expect(container.read(streakProvider).circuitPresets, hasLength(1));
      // Cannot delete the last preset.
      expect(notifier.deleteCircuitPreset('p1'), isFalse);
    });

    test('Pro/dormant can create up to 10 presets and syncs active preset with setCustomCircuit', () async {
      final repo = _FakeRepo(const StreakState().toJson());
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

      // Effective default counts as preset #1 -> can create 9 more (total 10).
      for (var i = 2; i <= CustomCircuitPreset.maxProPresets; i++) {
        expect(notifier.createCircuitPreset(name: 'Preset $i'), isTrue);
      }
      expect(container.read(streakProvider).circuitPresets, hasLength(10));
      // 11th rejected.
      expect(notifier.createCircuitPreset(name: 'Preset 11'), isFalse);

      // setCustomCircuit updates both customCircuit and active preset.
      const updatedExercises = [
        CustomInterval(name: 'Burpees', workSeconds: 30, restSeconds: 20),
      ];
      notifier.setCustomCircuit(updatedExercises, 5);
      final st = container.read(streakProvider);
      expect(st.customCircuit.first.name, 'Burpees');
      expect(st.customLaps, 5);
      final active = st.circuitPresets.firstWhere((p) => p.id == st.activeCircuitPresetId);
      expect(active.exercises.first.name, 'Burpees');
      expect(active.laps, 5);
    });
  });

  group('Permanent crystal cosmetics (600-1800)', () {
    test('catalog has exact spec prices', () {
      expect(kCosmeticItems.map((i) => i.id), containsAll([
        'frame_ember',
        'frame_aurora',
        'badge_iron_will',
      ]));
      expect(cosmeticById('frame_ember')!.price, 600);
      expect(cosmeticById('frame_aurora')!.price, 1200);
      expect(cosmeticById('badge_iron_will')!.price, 1800);
    });

    test('buyItem purchases, persists, equips, prevents duplicate charge, and toggles equip', () async {
      final repo = _FakeRepo(const StreakState(crystals: 4000).toJson());
      final container = ProviderContainer(
        overrides: [
          streakRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      expect(await notifier.buyItem('frame_ember'), isTrue);
      expect(container.read(streakProvider).crystals, 3400);
      expect(container.read(streakProvider).ownedCosmetics, contains('frame_ember'));
      expect(container.read(streakProvider).equippedFrameId, 'frame_ember');

      // Duplicate buy rejected without deducting.
      expect(await notifier.buyItem('frame_ember'), isFalse);
      expect(container.read(streakProvider).crystals, 3400);

      expect(await notifier.buyItem('frame_aurora'), isTrue);
      expect(container.read(streakProvider).crystals, 2200);
      expect(container.read(streakProvider).equippedFrameId, 'frame_aurora');

      // Switch back to ember, then unequip.
      notifier.equipCosmetic('frame_ember');
      expect(container.read(streakProvider).equippedFrameId, 'frame_ember');
      notifier.equipCosmetic('frame_ember');
      expect(container.read(streakProvider).equippedFrameId, isNull);

      expect(await notifier.buyItem('badge_iron_will'), isTrue);
      expect(container.read(streakProvider).crystals, 400);
      expect(container.read(streakProvider).equippedBadgeId, 'badge_iron_will');

      // Serialization round-trip.
      final decoded = StreakState.fromJson(container.read(streakProvider).toJson());
      expect(decoded.ownedCosmetics, containsAll(['frame_ember', 'frame_aurora', 'badge_iron_will']));
      expect(decoded.equippedBadgeId, 'badge_iron_will');
    });
  });

  group('UI integration for cosmetics, Pro free repair, and PaywallNavigator', () {
    testWidgets('ShopScreen shows Pro free repair label and permanent cosmetics', (tester) async {
      final now = clock.now();
      final repo = _FakeRepo(
        StreakState(
          crystals: 1000,
          lostStreakCount: 10,
          streakLostAt: now.subtract(const Duration(hours: 2)),
        ).toJson(),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            streakRepositoryProvider.overrideWithValue(repo),
            localeProvider.overrideWith(() => _RuLocaleNotifier()),
            storeConfigProvider.overrideWithValue(
              const StoreConfig(channel: 'google_play', billingEnabled: true),
            ),
            subscriptionProvider.overrideWith(() => _FixedSubscriptionNotifier(true)),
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
            home: const ShopScreen(
              primaryColor: AppColors.primary,
              secondaryColor: AppColors.success,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Verify state loaded AND Pro free repair is displayed!
      final shopContext = tester.element(find.byType(ShopScreen));
      final container = ProviderScope.containerOf(shopContext);
      await container.read(streakProvider.notifier).ready;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(container.read(streakProvider).lostStreakCount, 10);
      expect(container.read(streakProvider.notifier).canRepairStreak, isTrue);
      expect(container.read(streakProvider.notifier).hasFreeProRepairAvailable(), isTrue);
      expect(find.text('Бесплатно (Pro)'), findsOneWidget);

      // Switch to Cosmetics tab where permanent frames & badges live (Ticket #47).
      await tester.tap(find.byKey(const Key('shop_tab_cosmetics')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final cosmeticsScrollable = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('Рамка «Пламя»'),
        200,
        scrollable: cosmeticsScrollable,
      );
      expect(find.text('Рамка «Пламя»'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Рамка «Северное сияние»'),
        200,
        scrollable: cosmeticsScrollable,
      );
      expect(find.text('Рамка «Северное сияние»'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Титул «Стальная воля»'),
        200,
        scrollable: cosmeticsScrollable,
      );
      expect(find.text('Титул «Стальная воля»'), findsOneWidget);
    });

    testWidgets('UserAvatar renders cosmetic frame rings cleanly', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: const Scaffold(
              body: Row(
                children: [
                  UserAvatar(uid: 'u1', displayName: 'Alex', frameId: 'frame_ember'),
                  UserAvatar(uid: 'u2', displayName: 'Maria', frameId: 'frame_aurora'),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(UserAvatar), findsNWidgets(2));
    });

    testWidgets('PaywallNavigator.open returns false when hasProAccessProvider is true', (tester) async {
      bool? openedResult;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storeConfigProvider.overrideWithValue(
              const StoreConfig(channel: 'google_play', billingEnabled: true),
            ),
            hasProAccessProvider.overrideWithValue(true),
          ],
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) => ElevatedButton(
                onPressed: () async {
                  openedResult = await PaywallNavigator.open(
                    context,
                    ref,
                    trigger: PaywallTrigger.customCircuitLimit,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(openedResult, isFalse);
    });
  });
}

class _RuLocaleNotifier extends LocaleNotifier {
  @override
  Locale? build() => const Locale('ru');
}
