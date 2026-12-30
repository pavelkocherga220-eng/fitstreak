import 'package:cloud_firestore/cloud_firestore.dart' show FieldValue;
import 'package:fitstreak/logic/league_engine.dart';
import 'package:fitstreak/models/cosmetic_item.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/auth_provider.dart';
import 'package:fitstreak/providers/streak_cloud_sync.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/league_screen.dart';
import 'package:fitstreak/services/auth_service.dart';
import 'package:fitstreak/services/league_data_source.dart';
import 'package:fitstreak/services/ugc_moderation_service.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:fitstreak/widgets/cosmetic_backgrounds.dart';
import 'package:fitstreak/widgets/user_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LeagueMember & LeagueDataSource cosmetic fields', () {
    test('leagueMemberFromDocData parses optional equipped_frame_id and equipped_badge_id', () {
      final member = leagueMemberFromDocData('u1', {
        'user_name': 'Анна',
        'weekly_xp': 420,
        'avatar_index': 2,
        'equipped_frame_id': 'frame_ember',
        'equipped_badge_id': 'badge_iron_will',
      });

      expect(member.uid, 'u1');
      expect(member.equippedFrameId, 'frame_ember');
      expect(member.equippedBadgeId, 'badge_iron_will');
      expect(member.isBot, isFalse);

      final emptyFields = leagueMemberFromDocData('u2', {
        'user_name': 'Борис',
        'weekly_xp': 100,
        'equipped_frame_id': '   ',
        'equipped_badge_id': 42,
      });
      expect(emptyFields.equippedFrameId, isNull);
      expect(emptyFields.equippedBadgeId, isNull);

      final absentFields = leagueMemberFromDocData('u3', {
        'user_name': 'Виктор',
        'weekly_xp': 50,
      });
      expect(absentFields.equippedFrameId, isNull);
      expect(absentFields.equippedBadgeId, isNull);
    });

    test('StreakCloudSync.buildLeaderboardPayload syncs equipped cosmetics and deletes when unequipped', () {
      const equippedState = StreakState(
        userName: 'Атлет',
        xp: 1200,
        weeklyXp: 350,
        avatarIndex: 3,
        leagueDivision: 'gold',
        seasonWeek: '2026-12-07',
        equippedFrameId: 'frame_aurora',
        equippedBadgeId: 'badge_legend',
      );

      final withCosmetics = StreakCloudSync.buildLeaderboardPayload(
        equippedState,
        includeServerTimestamp: false,
      );
      expect(withCosmetics['equipped_frame_id'], 'frame_aurora');
      expect(withCosmetics['equipped_badge_id'], 'badge_legend');
      expect(withCosmetics['division'], 'gold');

      final unequipped = StreakCloudSync.buildLeaderboardPayload(
        equippedState.copyWith(
          clearEquippedFrameId: true,
          clearEquippedBadgeId: true,
        ),
        includeServerTimestamp: false,
      );
      expect(unequipped['equipped_frame_id'], isA<FieldValue>());
      expect(unequipped['equipped_badge_id'], isA<FieldValue>());
    });
  });

  group('LeagueEngine deterministic bot cosmetics', () {
    final midWeek = DateTime.utc(2026, 12, 10, 12, 0);

    test('bronze and silver bots never receive shop frames or badges', () {
      for (final division in ['bronze', 'silver']) {
        final bots = generateDivisionBots(
          division: division,
          seasonWeek: '2026-12-07',
          count: 29,
          nowUtc: midWeek,
        );
        expect(bots, hasLength(29));
        expect(
          bots.every((b) => b.equippedFrameId == null && b.equippedBadgeId == null),
          isTrue,
          reason: '$division bots must have no shop cosmetics',
        );
      }
    });

    test('gold, sapphire, and diamond bots deterministically receive valid shop frames and badges', () {
      final validFrameIds = kCosmeticItems
          .where((item) => item.slot == CosmeticSlot.frame && item.wave == 1)
          .map((item) => item.id)
          .toSet();
      final validBadgeIds = kCosmeticItems
          .where((item) => item.slot == CosmeticSlot.badge && item.wave == 1)
          .map((item) => item.id)
          .toSet();

      for (final division in ['gold', 'sapphire', 'diamond']) {
        final run1 = generateDivisionBots(
          division: division,
          seasonWeek: '2026-12-07',
          count: 29,
          nowUtc: midWeek,
        );
        final run2 = generateDivisionBots(
          division: division,
          seasonWeek: '2026-12-07',
          count: 29,
          nowUtc: midWeek,
        );

        expect(
          run1.map((b) => b.equippedFrameId).toList(),
          run2.map((b) => b.equippedFrameId).toList(),
        );
        expect(
          run1.map((b) => b.equippedBadgeId).toList(),
          run2.map((b) => b.equippedBadgeId).toList(),
        );

        final framed = run1.where((b) => b.equippedFrameId != null).toList();
        final badged = run1.where((b) => b.equippedBadgeId != null).toList();

        expect(framed, isNotEmpty, reason: '$division should have framed bots');
        expect(badged, isNotEmpty, reason: '$division should have badged bots');
        expect(
          framed.length,
          lessThan(run1.length),
          reason: '$division cosmetics should look realistic, not 100% uniform',
        );

        for (final bot in framed) {
          expect(validFrameIds, contains(bot.equippedFrameId));
        }
        for (final bot in badged) {
          expect(validBadgeIds, contains(bot.equippedBadgeId));
        }
      }

      // Different season week produces a different cosmetic distribution.
      final goldW1 = generateDivisionBots(
        division: 'gold',
        seasonWeek: '2026-12-07',
        count: 29,
        nowUtc: midWeek,
      );
      final goldW2 = generateDivisionBots(
        division: 'gold',
        seasonWeek: '2026-12-14',
        count: 29,
        nowUtc: DateTime.utc(2026, 12, 17, 12, 0),
      );
      expect(
        goldW1.map((b) => b.equippedFrameId).toList(),
        isNot(equals(goldW2.map((b) => b.equippedFrameId).toList())),
      );
    });
  });

  group('LeagueScreen & LeagueOlympicPodium cosmetic rendering', () {
    const signedInUser = AuthUserInfo(
      uid: 'me_uid',
      email: 'hero@fitstreak.app',
      isAnonymous: false,
    );

    Widget buildLeagueTestApp({
      required StreakState state,
      required List<LeagueMember> realMembers,
      Locale locale = const Locale('ru'),
      ThemeData? theme,
      double textScale = 1.0,
    }) {
      return ProviderScope(
        key: UniqueKey(),
        overrides: [
          streakProvider.overrideWith(() => _TestStreakNotifier(state)),
          authUserStreamProvider.overrideWith(
            (ref) => Stream<AuthUserInfo?>.value(signedInUser),
          ),
          leagueDataSourceProvider.overrideWithValue(
            _StubLeagueDataSource(realMembers),
          ),
          ugcModerationProvider.overrideWith(
            (ref) => _InMemoryUgcModerationNotifier(),
          ),
        ],
        child: MaterialApp(
          locale: locale,
          supportedLocales: const [Locale('ru'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: theme ?? AppTheme.dark(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
            ),
            child: child!,
          ),
          home: const LeagueScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
          ),
        ),
      );
    }

    testWidgets('renders local user live equipped frame and badge on podium and table row', (tester) async {
      // Opponent in LeagueDataSource also has cosmetics; local user in stream has stale/empty cosmetics
      final realMembers = [
        const LeagueMember(
          uid: 'rival_1',
          userName: 'Ольга Соперник',
          weeklyXp: 2400,
          equippedFrameId: 'frame_cobalt',
          equippedBadgeId: 'badge_momentum',
        ),
        const LeagueMember(
          uid: 'me_uid',
          userName: 'Герой',
          weeklyXp: 2200,
        ),
      ];

      await tester.pumpWidget(
        buildLeagueTestApp(
          state: const StreakState(
            leagueDivision: 'silver',
            seasonWeek: '2026-12-07',
            weeklyXp: 2200,
            userName: 'Герой',
            equippedFrameId: 'frame_ember',
            equippedBadgeId: 'badge_iron_will',
          ),
          realMembers: realMembers,
        ),
      );
      await tester.pumpAndSettle();

      // Podium shows local user's live equipped frame & localized shortLabel badge
      final podiumFinder = find.byKey(const Key('league_podium'));
      expect(podiumFinder, findsOneWidget);
      expect(
        find.descendant(of: podiumFinder, matching: find.text('Стальная воля')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: podiumFinder, matching: find.text('В ритме')),
        findsOneWidget,
      );

      final myPodiumAvatar = tester.widget<UserAvatar>(
        find.descendant(
          of: podiumFinder,
          matching: find.byWidgetPredicate(
            (w) => w is UserAvatar && w.uid == 'me_uid',
          ),
        ),
      );
      expect(myPodiumAvatar.frameId, 'frame_ember');

      final rivalPodiumAvatar = tester.widget<UserAvatar>(
        find.descendant(
          of: podiumFinder,
          matching: find.byWidgetPredicate(
            (w) => w is UserAvatar && w.uid == 'rival_1',
          ),
        ),
      );
      expect(rivalPodiumAvatar.frameId, 'frame_cobalt');

      // Toggle podium off -> table row shows both frame & badge
      await tester.tap(find.byKey(const Key('league_podium_toggle')));
      await tester.pumpAndSettle();

      expect(find.text('Стальная воля'), findsOneWidget);
      expect(find.text('В ритме'), findsOneWidget);
      final myRowAvatar = tester.widget<UserAvatar>(
        find.byWidgetPredicate((w) => w is UserAvatar && w.uid == 'me_uid'),
      );
      expect(myRowAvatar.frameId, 'frame_ember');
    });

    testWidgets('degrades gracefully when frame or badge ID is null, unknown, or wrong slot', (tester) async {
      final realMembers = [
        const LeagueMember(
          uid: 'unknown_user',
          userName: 'Неизвестный Скин',
          weeklyXp: 2500,
          equippedFrameId: 'frame_unknown_v99',
          equippedBadgeId: 'badge_unknown_v99',
        ),
        const LeagueMember(
          uid: 'swapped_slot_user',
          userName: 'Перепутанный Слот',
          weeklyXp: 2300,
          equippedFrameId: 'badge_iron_will',
          equippedBadgeId: 'frame_ember',
        ),
      ];

      await tester.pumpWidget(
        buildLeagueTestApp(
          state: const StreakState(
            leagueDivision: 'bronze',
            seasonWeek: '2026-12-07',
            weeklyXp: 2100,
            userName: 'Новичок',
          ),
          realMembers: realMembers,
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('frame_unknown_v99'), findsNothing);
      expect(find.text('badge_unknown_v99'), findsNothing);
      expect(find.byType(CosmeticTitleBadgePill), findsNothing);
    });

    testWidgets('shows bot cosmetics in gold/sapphire/diamond and hides them in bronze/silver', (tester) async {
      for (final div in ['bronze', 'silver']) {
        await tester.pumpWidget(
          buildLeagueTestApp(
            state: StreakState(
              leagueDivision: div,
              seasonWeek: '2026-12-07',
              weeklyXp: 50,
              userName: 'Участник',
            ),
            realMembers: const [],
          ),
        );
        await tester.pumpAndSettle();

        final framed = tester.widgetList<UserAvatar>(find.byType(UserAvatar))
            .where((a) => cosmeticById(a.frameId)?.slot == CosmeticSlot.frame);
        expect(framed, isEmpty, reason: '$div must have no bot frames');
        expect(
          find.byType(CosmeticTitleBadgePill),
          findsNothing,
          reason: '$div must have no bot badges',
        );
      }

      for (final div in ['gold', 'sapphire', 'diamond']) {
        await tester.pumpWidget(
          buildLeagueTestApp(
            state: StreakState(
              leagueDivision: div,
              seasonWeek: '2026-12-07',
              weeklyXp: 50,
              userName: 'Атлет',
            ),
            realMembers: const [],
          ),
        );
        await tester.pumpAndSettle();

        final framed = tester.widgetList<UserAvatar>(find.byType(UserAvatar))
            .where((a) => cosmeticById(a.frameId)?.slot == CosmeticSlot.frame);
        expect(framed, isNotEmpty, reason: '$div should render bot frames');
        expect(
          find.byType(CosmeticTitleBadgePill),
          findsWidgets,
          reason: '$div should render bot badges',
        );
      }
    });

    testWidgets('renders local user frame and badge in table row when ranked below podium', (tester) async {
      final realMembers = [
        for (var i = 0; i < 4; i++)
          LeagueMember(
            uid: 'top_$i',
            userName: 'Лидер $i',
            weeklyXp: 3000 - i * 100,
          ),
      ];

      await tester.pumpWidget(
        buildLeagueTestApp(
          state: const StreakState(
            leagueDivision: 'silver',
            seasonWeek: '2026-12-07',
            weeklyXp: 2500,
            userName: 'Герой',
            equippedFrameId: 'frame_aurora',
            equippedBadgeId: 'badge_first_spark',
          ),
          realMembers: realMembers,
        ),
      );
      await tester.pumpAndSettle();

      // Podium is shown for top 3; local user is #5 in the list row below podium.
      final podiumFinder = find.byKey(const Key('league_podium'));
      expect(podiumFinder, findsOneWidget);
      expect(
        find.descendant(of: podiumFinder, matching: find.text('Первая искра')),
        findsNothing,
      );

      final listScrollable = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('Первая искра'),
        150,
        scrollable: listScrollable,
      );
      await tester.pumpAndSettle();

      expect(find.text('Первая искра'), findsOneWidget);

      final myRowAvatar = tester.widget<UserAvatar>(
        find.byWidgetPredicate((w) => w is UserAvatar && w.uid == 'me_uid'),
      );
      expect(myRowAvatar.frameId, 'frame_aurora');
    });

    for (final cfg in [
      (isDark: true, locale: const Locale('ru'), expectedBadge: 'Легенда зала'),
      (isDark: false, locale: const Locale('ru'), expectedBadge: 'Легенда зала'),
      (isDark: true, locale: const Locale('en'), expectedBadge: 'Gym Legend'),
      (isDark: false, locale: const Locale('en'), expectedBadge: 'Gym Legend'),
    ]) {
      testWidgets(
        'smoke (${cfg.isDark ? 'dark' : 'light'}, ${cfg.locale.languageCode}) at 360x800 1.3x textScale has no overflow',
        (tester) async {
          tester.view.physicalSize = const Size(360, 800);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            buildLeagueTestApp(
              state: const StreakState(
                leagueDivision: 'diamond',
                seasonWeek: '2026-12-07',
                weeklyXp: 3500,
                userName: 'Очень Длинное Имя Атлета',
                equippedFrameId: 'frame_solar_flare',
                equippedBadgeId: 'badge_legend',
              ),
              realMembers: const [
                LeagueMember(
                  uid: 'rival_top',
                  userName: 'Мария Чемпионка Лиги',
                  weeklyXp: 3400,
                  equippedFrameId: 'frame_aurora',
                  equippedBadgeId: 'badge_iron_will',
                ),
              ],
              locale: cfg.locale,
              theme: cfg.isDark ? AppTheme.dark() : AppTheme.light(),
              textScale: 1.3,
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.text(cfg.expectedBadge), findsWidgets);

          // Also verify flat list mode at 360x800 1.3x
          await tester.tap(find.byKey(const Key('league_podium_toggle')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text(cfg.expectedBadge), findsWidgets);
        },
      );
    }
  });
}

class _TestStreakNotifier extends StreakNotifier {
  final StreakState _initial;

  _TestStreakNotifier(this._initial);

  @override
  StreakState build() => _initial;

  @override
  Future<void> saveAll({bool cloud = true}) async {}

  @override
  Future<LeagueSeasonSummary?> settlePendingLeagueSeason({
    List<LeagueMember> finishedSeasonMembers = const [],
    String? userUid,
    bool useCloudFunctions = false,
  }) async =>
      null;
}

class _StubLeagueDataSource implements LeagueDataSource {
  final List<LeagueMember> members;

  _StubLeagueDataSource(this.members);

  @override
  Stream<List<LeagueMember>> watchDivision({
    required String division,
    required String seasonWeek,
  }) =>
      Stream<List<LeagueMember>>.value(members);

  @override
  Future<List<LeagueMember>> fetchDivision({
    required String division,
    required String seasonWeek,
  }) async =>
      members;
}

class _InMemoryUgcModerationNotifier extends UgcModerationNotifier {
  _InMemoryUgcModerationNotifier() : super(persistToPrefs: false);
}
