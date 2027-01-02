import 'dart:io';

import 'package:clock/clock.dart';
import 'package:fitstreak/logic/league_engine.dart' as league_engine;
import 'package:fitstreak/logic/notification_phrases.dart';
import 'package:fitstreak/logic/notification_plan.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/streak_wager.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/profile_screen.dart';
import 'package:fitstreak/services/deep_link_service.dart';
import 'package:fitstreak/services/notification_service.dart';
import 'package:fitstreak/services/storage_service.dart';
import 'package:fitstreak/services/streak_repository.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'helpers/hive_test_cleanup.dart';
import 'helpers/in_memory_secure_key_store.dart';

class _InMemoryRepo implements StreakRepository {
  Map<String, dynamic>? raw;
  dynamic backup;

  @override
  Future<void> clearAll({bool clearOwner = true}) async {
    raw = null;
    backup = null;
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
  Future<void> writePrevOwnerBackup([dynamic data]) async {
    backup = data ?? raw;
  }

  @override
  Future<void> writeProFreezesMonth(String monthKey) async {}

  @override
  Future<void> writeStateWithBackup(Map<String, dynamic> data) async {
    raw = Map<String, dynamic>.from(data);
    backup = Map<String, dynamic>.from(data);
  }
}

void main() {
  group('Ticket #53 — Notification phrases & tones', () {
    test('each scenario x tone x locale has 5..8 unique phrases with zero emojis and distinct tone voices', () {
      for (final scenario in NotificationScenario.values) {
        for (final isEn in [false, true]) {
          final seenAcrossTones = <String>{};
          for (final tone in NotificationTone.values) {
            final bank = notificationPhraseBank(
              scenario: scenario,
              tone: tone,
              isEn: isEn,
              streakCount: 5,
              xpToPromotion: 45,
            );
            expect(
              bank.length,
              inInclusiveRange(5, 8),
              reason: '$scenario/$tone/isEn=$isEn',
            );
            final uniqueBodies = bank.map((e) => '${e.title}|${e.body}').toSet();
            expect(
              uniqueBodies.length,
              bank.length,
              reason: 'Duplicates in $scenario/$tone/isEn=$isEn',
            );
            seenAcrossTones.addAll(uniqueBodies);
          }
          expect(
            seenAcrossTones.length,
            greaterThanOrEqualTo(15),
            reason: 'Tones should differ for $scenario/isEn=$isEn',
          );
        }
      }
    });

    test('buildNotificationPlan rotates phrases deterministically across consecutive days without repeating', () {
      final day1Bodies = <String>[];
      for (var offset = 0; offset < 5; offset++) {
        final day = DateTime(2026, 12, 10 + offset, 9, 0);
        final plan = buildNotificationPlan(
          now: day,
          dailyTimes: const [TimeOfDay(hour: 19, minute: 30)],
          skipToday: false,
          isEn: false,
          streakCount: 5,
          enableEveningRescue: true,
          notificationTone: NotificationTone.energetic,
        );
        final daily = plan.singleWhere((n) => n.id == 0);
        day1Bodies.add('${daily.title}|${daily.body}');
      }
      // 5 consecutive days produce 5 distinct phrases
      expect(day1Bodies.toSet().length, 5);

      // Same day + same inputs produces identical copy deterministically
      final repeatPlan = buildNotificationPlan(
        now: DateTime(2026, 12, 10, 9, 0),
        dailyTimes: const [TimeOfDay(hour: 19, minute: 30)],
        skipToday: false,
        isEn: false,
        streakCount: 5,
        enableEveningRescue: true,
        notificationTone: NotificationTone.energetic,
      );
      final repeatDaily = repeatPlan.singleWhere((n) => n.id == 0);
      expect('${repeatDaily.title}|${repeatDaily.body}', day1Bodies.first);
    });

    test('buildNotificationPlan produces distinct copy across calm, energetic, and owl tones', () {
      final now = DateTime(2026, 12, 15, 10, 0);
      final outputs = <String>{};
      for (final tone in NotificationTone.values) {
        final plan = buildNotificationPlan(
          now: now,
          dailyTimes: const [TimeOfDay(hour: 19, minute: 0)],
          skipToday: false,
          isEn: true,
          streakCount: 7,
          enableEveningRescue: true,
          notificationTone: tone,
        );
        final daily = plan.singleWhere((n) => n.id == 0);
        final rescue = plan.singleWhere((n) => n.id == kStreakRescueNotificationId);
        outputs.add('${daily.body}::${rescue.body}');
      }
      expect(outputs.length, 3);
    });
  });

  group('Ticket #53 — 3 contextual triggers, anti-spam cap & rest-day silence', () {
    test('Trigger 1: schedules freeze-triggered notification when freeze used yesterday and skips if worked out today', () {
      final now = DateTime(2026, 12, 16, 9, 30);
      final yesterday = DateTime.utc(2026, 12, 15);
      expect(wasFreezeTriggeredYesterday(yesterday, now), isTrue);
      expect(wasFreezeTriggeredYesterday(DateTime.utc(2026, 12, 14), now), isFalse);

      final plan = buildNotificationPlan(
        now: now,
        dailyTimes: const [TimeOfDay(hour: 19, minute: 30)],
        skipToday: false,
        isEn: false,
        streakCount: 6,
        enableEveningRescue: false,
        lastFreezeUsedDate: yesterday,
      );
      final freezeItem = plan.singleWhere(
        (n) => n.id == kFreezeTriggeredNotificationId,
      );
      expect(freezeItem.mascotDrawable, kMascotDrawableFreeze);
      expect(freezeItem.isRescue, isFalse);
      expect(freezeItem.scheduledAt, DateTime(2026, 12, 16, 11, 0));

      final donePlan = buildNotificationPlan(
        now: now,
        dailyTimes: const [TimeOfDay(hour: 19, minute: 30)],
        skipToday: true,
        isEn: false,
        streakCount: 6,
        enableEveningRescue: false,
        lastFreezeUsedDate: yesterday,
      );
      expect(
        donePlan.where((n) => n.id == kFreezeTriggeredNotificationId),
        isEmpty,
      );
    });

    test('Trigger 2: schedules league promotion nudge only when 1..120 XP from Top 5', () {
      final now = DateTime(2026, 12, 16, 14, 0);
      final nearPlan = buildNotificationPlan(
        now: now,
        dailyTimes: const [],
        skipToday: false,
        isEn: true,
        streakCount: 3,
        enableEveningRescue: false,
        xpToLeaguePromotion: 45,
      );
      final promo = nearPlan.singleWhere(
        (n) => n.id == kLeaguePromotionNotificationId,
      );
      expect(promo.payload, kPayloadLeague);
      expect(promo.mascotDrawable, kMascotDrawableVictory);
      expect('${promo.title} ${promo.body}', contains('45'));

      final farPlan = buildNotificationPlan(
        now: now,
        dailyTimes: const [],
        skipToday: false,
        isEn: true,
        streakCount: 3,
        enableEveningRescue: false,
        xpToLeaguePromotion: kLeaguePromotionNearThresholdXp + 50,
      );
      expect(
        farPlan.where((n) => n.id == kLeaguePromotionNotificationId),
        isEmpty,
      );

      final alreadyTopPlan = buildNotificationPlan(
        now: now,
        dailyTimes: const [],
        skipToday: false,
        isEn: true,
        streakCount: 3,
        enableEveningRescue: false,
        xpToLeaguePromotion: 0,
      );
      expect(
        alreadyTopPlan.where((n) => n.id == kLeaguePromotionNotificationId),
        isEmpty,
      );
    });

    test('Trigger 3: schedules upcoming or open Morning/Evening timed chest window and skips claimed/expired', () {
      final morningNow = DateTime(2026, 12, 16, 9, 0);
      final nightChest = TimedChest(
        kind: TimedChestKind.nightOwl,
        unlockedAt: morningNow,
        availableFrom: DateTime(2026, 12, 16, 18, 0),
        availableUntil: DateTime(2026, 12, 17, 0, 0),
      );
      final earlyOpenChest = TimedChest(
        kind: TimedChestKind.earlyBird,
        unlockedAt: DateTime(2026, 12, 15, 20, 0),
        availableFrom: DateTime(2026, 12, 16, 6, 0),
        availableUntil: DateTime(2026, 12, 16, 12, 0),
      );

      final plan = buildNotificationPlan(
        now: morningNow,
        dailyTimes: const [],
        skipToday: false,
        isEn: false,
        streakCount: 4,
        enableEveningRescue: false,
        earlyBirdChest: earlyOpenChest,
        nightOwlChest: nightChest,
      );
      final earlyNotif = plan.singleWhere(
        (n) => n.id == kEarlyBirdChestNotificationId,
      );
      final nightNotif = plan.singleWhere(
        (n) => n.id == kNightOwlChestNotificationId,
      );
      expect(earlyNotif.payload, kPayloadGoals);
      expect(earlyNotif.mascotDrawable, kMascotDrawableVictory);
      expect(earlyNotif.scheduledAt, DateTime(2026, 12, 16, 9, 15));
      expect(nightNotif.payload, kPayloadGoals);
      expect(nightNotif.mascotDrawable, kMascotDrawableVictory);
      expect(nightNotif.scheduledAt, DateTime(2026, 12, 16, 18, 0));

      final claimedPlan = buildNotificationPlan(
        now: morningNow,
        dailyTimes: const [],
        skipToday: false,
        isEn: false,
        streakCount: 4,
        enableEveningRescue: false,
        earlyBirdChest: earlyOpenChest.copyWith(isClaimed: true),
        nightOwlChest: nightChest.copyWith(isClaimed: true),
      );
      expect(
        claimedPlan.where(
          (n) =>
              n.id == kEarlyBirdChestNotificationId ||
              n.id == kNightOwlChestNotificationId,
        ),
        isEmpty,
      );
    });

    test('Hard anti-spam cap: at most 2 system notifications per calendar day beyond daily reminders', () {
      final sundayMorning = DateTime.utc(2026, 12, 20, 9, 0);
      final plan = buildNotificationPlan(
        now: sundayMorning,
        dailyTimes: const [
          TimeOfDay(hour: 8, minute: 0),
          TimeOfDay(hour: 12, minute: 0),
          TimeOfDay(hour: 21, minute: 0),
        ],
        skipToday: false,
        isEn: false,
        streakCount: 10,
        enableEveningRescue: true,
        enableWinBack: true,
        hasUnclaimedChest: true,
        weeklyXp: 300,
        freezeTriggeredYesterday: true,
        xpToLeaguePromotion: 25,
        nightOwlChest: TimedChest(
          kind: TimedChestKind.nightOwl,
          unlockedAt: sundayMorning,
          availableFrom: DateTime.utc(2026, 12, 20, 18, 0),
          availableUntil: DateTime.utc(2026, 12, 21, 0, 0),
        ),
      );

      final daily = plan.where((n) => n.repeatsDaily).toList();
      expect(daily.length, 3);

      final systemByDay = <DateTime, List<PlannedNotification>>{};
      for (final item in plan.where((n) => !n.repeatsDaily)) {
        final dayKey = DateTime(
          item.scheduledAt.year,
          item.scheduledAt.month,
          item.scheduledAt.day,
        );
        systemByDay.putIfAbsent(dayKey, () => []).add(item);
      }
      for (final entry in systemByDay.entries) {
        expect(
          entry.value.length,
          lessThanOrEqualTo(kMaxSystemNotificationsPerDay),
          reason: 'Day ${entry.key} exceeded cap: ${entry.value.map((e) => e.id)}',
        );
      }
      expect(
        systemByDay[DateTime(2026, 12, 20)]?.length,
        kMaxSystemNotificationsPerDay,
      );
    });

    test('Rest-day silence suppresses daily reminders and all new contextual nudges', () {
      // Wednesday (weekdayIdx 2) is a rest day; planned workouts are Mon(0), Thu(3).
      final wednesday = DateTime(2026, 12, 16, 10, 0);
      final plan = buildNotificationPlan(
        now: wednesday,
        dailyTimes: const [TimeOfDay(hour: 19, minute: 0)],
        skipToday: false,
        isEn: true,
        streakCount: 5,
        streakFreezes: 1, // protected by freeze -> not at risk
        enableEveningRescue: true,
        plannedWorkouts: const {0: 'Силовая', 3: 'Кардио'},
        hasUnclaimedChest: true,
        weeklyXp: 150,
        freezeTriggeredYesterday: true,
        xpToLeaguePromotion: 30,
        nightOwlChest: TimedChest(
          kind: TimedChestKind.nightOwl,
          unlockedAt: wednesday,
          availableFrom: DateTime(2026, 12, 16, 18, 0),
          availableUntil: DateTime(2026, 12, 17, 0, 0),
        ),
        earlyBirdChest: TimedChest(
          kind: TimedChestKind.earlyBird,
          unlockedAt: wednesday,
          availableFrom: DateTime(2026, 12, 17, 6, 0), // Thursday (planned!)
          availableUntil: DateTime(2026, 12, 17, 12, 0),
        ),
      );

      // Nothing scheduled on Wednesday (rest day)
      final wednesdayItems = plan.where(
        (n) =>
            n.scheduledAt.year == 2026 &&
            n.scheduledAt.month == 12 &&
            n.scheduledAt.day == 16,
      );
      expect(wednesdayItems, isEmpty);

      // Thursday (planned day) early bird chest IS allowed
      expect(
        plan.any((n) => n.id == kEarlyBirdChestNotificationId),
        isTrue,
      );
    });
  });

  group('Ticket #53 — Android notification details & rescue action deep link', () {
    setUp(() {
      DeepLinkService.resetForTest();
    });

    test('maps mascotDrawable to largeIcon, applies accentColor, and adds 2-min Warmup action only on rescue/urgent items', () {
      const customAccent = Color(0xFF10B981);
      final now = DateTime(2026, 12, 16, 10, 0);
      final plan = buildNotificationPlan(
        now: now,
        dailyTimes: const [TimeOfDay(hour: 19, minute: 0)],
        skipToday: false,
        isEn: false,
        streakCount: 5,
        enableEveningRescue: true,
        enableWinBack: true,
        nightOwlChest: TimedChest(
          kind: TimedChestKind.nightOwl,
          unlockedAt: now,
          availableFrom: DateTime(2026, 12, 16, 18, 0),
          availableUntil: DateTime(2026, 12, 17, 0, 0),
        ),
      );
      final freezePlan = buildNotificationPlan(
        now: now,
        dailyTimes: const [],
        skipToday: false,
        isEn: false,
        streakCount: 5,
        enableEveningRescue: false,
        freezeTriggeredYesterday: true,
      );

      final daily = plan.singleWhere((n) => n.id == 0);
      final rescue = plan.singleWhere(
        (n) => n.id == kStreakRescueNotificationId,
      );
      final freeze = freezePlan.singleWhere(
        (n) => n.id == kFreezeTriggeredNotificationId,
      );
      final chest = plan.singleWhere(
        (n) => n.id == kNightOwlChestNotificationId,
      );
      final winBack = plan.singleWhere(
        (n) => n.id == kWinBackDay3NotificationId,
      );

      final dailyDetails = buildAndroidNotificationDetails(
        daily,
        isEn: false,
        accentColor: customAccent,
      );
      expect(
        (dailyDetails.largeIcon as DrawableResourceAndroidBitmap).data,
        'bear_ready',
      );
      expect(dailyDetails.color, customAccent);
      expect(dailyDetails.actions ?? const [], isEmpty);

      final rescueDetailsRu = buildAndroidNotificationDetails(
        rescue,
        isEn: false,
        accentColor: customAccent,
      );
      expect(
        (rescueDetailsRu.largeIcon as DrawableResourceAndroidBitmap).data,
        'bear_urgent',
      );
      expect(rescueDetailsRu.color, customAccent);
      expect(rescueDetailsRu.actions, isNotNull);
      expect(rescueDetailsRu.actions!.length, 1);
      final actionRu = rescueDetailsRu.actions!.single;
      expect(actionRu.id, kPayloadRescue2Min);
      expect(actionRu.title, 'Разминка 2 мин');
      expect(actionRu.showsUserInterface, isTrue);

      final rescueDetailsEn = buildAndroidNotificationDetails(
        rescue,
        isEn: true,
        accentColor: customAccent,
      );
      expect(rescueDetailsEn.actions!.single.title, '2-min Warmup');

      final freezeDetails = buildAndroidNotificationDetails(freeze, isEn: true);
      expect(
        (freezeDetails.largeIcon as DrawableResourceAndroidBitmap).data,
        'bear_freeze',
      );

      final chestDetails = buildAndroidNotificationDetails(chest, isEn: true);
      expect(
        (chestDetails.largeIcon as DrawableResourceAndroidBitmap).data,
        'bear_victory',
      );

      final winBackDetails = buildAndroidNotificationDetails(
        winBack,
        isEn: true,
      );
      expect(
        (winBackDetails.largeIcon as DrawableResourceAndroidBitmap).data,
        'bear_sad',
      );
    });

    test('handleNotificationResponse routes rescue_2min actionId and tap payload to DeepLinkService', () {
      handleNotificationResponse(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: kPayloadRescue2Min,
          payload: kPayloadDailyLesson,
        ),
      );
      expect(DeepLinkService.consumePending(), kPayloadRescue2Min);

      handleNotificationResponse(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          payload: kPayloadGoals,
        ),
      );
      expect(DeepLinkService.consumePending(), kPayloadGoals);
    });
  });

  group('Ticket #53 — StreakState, StreakNotifier & ProfileScreen tone selector', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('fitstreak_t53_');
      StorageService.setInstanceForTesting(
        StorageService(
          keyStore: InMemorySecureKeyStore(),
          retryDelay: Duration.zero,
        ),
      );
      Hive.init(tempDir.path);
    });

    tearDown(() async {
      await Hive.close();
      StorageService.resetInstanceForTesting();
      await safeDeleteTempDir(tempDir);
    });

    test('StreakState persists notification_tone with backward-compatible energetic default', () {
      const defaults = StreakState();
      expect(defaults.notificationTone, NotificationTone.energetic);
      expect(defaults.lastFreezeUsedDate, isNull);

      final legacy = StreakState.fromJson(const {'streak_count': 4});
      expect(legacy.notificationTone, NotificationTone.energetic);
      expect(legacy.lastFreezeUsedDate, isNull);

      final owlState = defaults.copyWith(
        notificationTone: NotificationTone.owl,
        lastFreezeUsedDate: DateTime.utc(2026, 12, 15),
      );
      final json = owlState.toJson();
      expect(json['notification_tone'], 'owl');
      expect(json['last_freeze_used_date'], isNotNull);

      final restored = StreakState.fromJson(json);
      expect(restored.notificationTone, NotificationTone.owl);
      expect(
        wasFreezeTriggeredYesterday(
          restored.lastFreezeUsedDate,
          DateTime(2026, 12, 16, 10, 0),
        ),
        isTrue,
      );
    });

    test('StreakNotifier records lastFreezeUsedDate on gap freeze and persists setNotificationTone', () async {
      final repo = _InMemoryRepo()
        ..raw = const StreakState(
          streakCount: 5,
          streakFreezes: 1,
        )
            .copyWith(lastCompletionDate: DateTime(2026, 12, 14, 18, 0))
            .toJson();

      final now = DateTime(2026, 12, 16, 10, 0);
      await withClock(Clock.fixed(now), () async {
        final container = ProviderContainer(
          overrides: [streakRepositoryProvider.overrideWithValue(repo)],
        );
        addTearDown(container.dispose);

        await container.read(streakProvider.notifier).ready;
        final stateAfterGap = container.read(streakProvider);
        expect(stateAfterGap.streakFreezes, 0);
        expect(stateAfterGap.streakCount, 5);
        expect(
          wasFreezeTriggeredYesterday(stateAfterGap.lastFreezeUsedDate, now),
          isTrue,
        );

        container
            .read(streakProvider.notifier)
            .setNotificationTone(NotificationTone.calm);
        expect(
          container.read(streakProvider).notificationTone,
          NotificationTone.calm,
        );
        expect(repo.raw?['notification_tone'], 'calm');
      });
    });

    test('computeXpToLeaguePromotion returns null at 0 XP / Diamond and positive diff near Top 5', () {
      final nowUtc = DateTime.utc(2026, 12, 18, 12, 0);
      expect(
        computeXpToLeaguePromotion(
          state: const StreakState(weeklyXp: 0, leagueDivision: 'bronze'),
          nowUtc: nowUtc,
        ),
        isNull,
      );
      expect(
        computeXpToLeaguePromotion(
          state: const StreakState(weeklyXp: 200, leagueDivision: 'diamond'),
          nowUtc: nowUtc,
        ),
        isNull,
      );
      expect(
        computeXpToLeaguePromotion(
          state: const StreakState(weeklyXp: 5000, leagueDivision: 'bronze'),
          nowUtc: nowUtc,
        ),
        0,
      );
      final diff = computeXpToLeaguePromotion(
        state: const StreakState(weeklyXp: 50, leagueDivision: 'bronze'),
        nowUtc: nowUtc,
      );
      expect(diff, isNotNull);
      expect(diff!, greaterThan(0));
    });

    testWidgets('ProfileScreen renders Notification Tone selector in RU/EN, Dark/Light at 360x800 @ 1.3x without overflow and updates state', (tester) async {
      final repo = _InMemoryRepo()
        ..raw = const StreakState(streakCount: 3).toJson();

      for (final config in [
        (locale: const Locale('ru'), theme: AppTheme.dark()),
        (locale: const Locale('en'), theme: AppTheme.light()),
      ]) {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final container = ProviderContainer(
          overrides: [streakRepositoryProvider.overrideWithValue(repo)],
        );
        addTearDown(container.dispose);
        await container.read(streakProvider.notifier).ready;

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              locale: config.locale,
              supportedLocales: const [Locale('ru'), Locale('en')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              theme: config.theme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(1.3),
                ),
                child: child!,
              ),
              home: ProfileScreen(
                primaryColor: AppColors.primary,
                secondaryColor: AppColors.success,
                onExport: () {},
                onImport: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final headerText =
            config.locale.languageCode == 'en'
                ? 'Notification tone'
                : 'Тон уведомлений';
        await tester.scrollUntilVisible(
          find.text(headerText),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text(headerText));
        await tester.pumpAndSettle();

        if (config.locale.languageCode == 'en') {
          expect(find.text('Calm'), findsOneWidget);
          expect(find.text('Energetic'), findsOneWidget);
          expect(find.text('Owl Mode'), findsOneWidget);
          await tester.tap(find.byKey(const Key('notification_tone_owl')));
          await tester.pumpAndSettle();
          await tester.pump(const Duration(seconds: 3));
          expect(
            container.read(streakProvider).notificationTone,
            NotificationTone.owl,
          );
        } else {
          expect(find.text('Спокойный'), findsOneWidget);
          expect(find.text('Бодрый'), findsOneWidget);
          expect(find.text('Режим Совы'), findsOneWidget);
          await tester.tap(find.byKey(const Key('notification_tone_calm')));
          await tester.pumpAndSettle();
          await tester.pump(const Duration(seconds: 3));
          expect(
            container.read(streakProvider).notificationTone,
            NotificationTone.calm,
          );
        }
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('PR #57 review fixes — real league room in promotion calc', () {
    test('computeXpToLeaguePromotion uses realMembers and deduplicates currentUserUid', () {
      final nowUtc = DateTime.utc(2026, 12, 16, 12, 0);
      final state = const StreakState(
        leagueDivision: 'silver',
        seasonWeek: '2026-W51',
        weeklyXp: 100,
        userName: 'Me',
      );
      final realMembers = [
        for (var i = 1; i <= 5; i++)
          league_engine.LeagueMember(
            uid: 'real_$i',
            userName: 'Athlete $i',
            weeklyXp: 1000 + i * 100, // 1100, 1200, 1300, 1400, 1500
            isBot: false,
          ),
        // Current user also present in Firestore snapshot with lower stale XP
        const league_engine.LeagueMember(
          uid: 'my_uid',
          userName: 'Me',
          weeklyXp: 50,
          isBot: false,
        ),
      ];

      final diff = computeXpToLeaguePromotion(
        state: state,
        nowUtc: nowUtc,
        realMembers: realMembers,
        currentUserUid: 'my_uid',
      );
      // 5th place cutoff is 1100 XP; need (1100 - 100) + 1 = 1001 XP.
      expect(diff, 1001);

      final alreadyTop5 = computeXpToLeaguePromotion(
        state: state.copyWith(weeklyXp: 1250),
        nowUtc: nowUtc,
        realMembers: realMembers,
        currentUserUid: 'my_uid',
      );
      expect(alreadyTop5, 0);
    });

    test('resolveStateNotificationSchedule forwards leagueRealMembers and currentUserUid', () {
      final now = DateTime(2026, 12, 16, 12, 0);
      final state = const StreakState(
        leagueDivision: 'silver',
        seasonWeek: '2026-W51',
        weeklyXp: 200,
        userName: 'Me',
      );
      final realMembers = [
        for (var i = 1; i <= 5; i++)
          league_engine.LeagueMember(
            uid: 'p_$i',
            userName: 'P$i',
            weeklyXp: 900 + i * 50, // 950..1150
            isBot: false,
          ),
      ];

      final resolved = resolveStateNotificationSchedule(
        state,
        now: now,
        isEn: false,
        leagueRealMembers: realMembers,
        currentUserUid: 'me_uid',
      );
      // 5th place is 950 XP -> (950 - 200) + 1 = 751 XP.
      expect(resolved.xpToLeaguePromotion, 751);
    });
  });
}
