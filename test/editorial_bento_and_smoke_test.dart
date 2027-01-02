import 'dart:io';

import 'package:fitstreak/config/legal_config.dart';
import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/logic/league_engine.dart';
import 'package:fitstreak/models/course.dart';
import 'package:fitstreak/models/daily_quest.dart';
import 'package:fitstreak/models/league_division.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/workout_lesson.dart';
import 'package:fitstreak/models/workout_session.dart';
import 'package:fitstreak/providers/course_provider.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/analytics_screen.dart';
import 'package:fitstreak/screens/course_detail_screen.dart';
import 'package:fitstreak/screens/disclaimer_screen.dart';
import 'package:fitstreak/screens/goals_screen.dart';
import 'package:fitstreak/screens/league_screen.dart';
import 'package:fitstreak/screens/onboarding_screen.dart';
import 'package:fitstreak/screens/path_screen.dart';
import 'package:fitstreak/screens/paywall_screen.dart';
import 'package:fitstreak/screens/profile_screen.dart';
import 'package:fitstreak/screens/workout_player_screen.dart';
import 'package:fitstreak/services/cover_asset_resolver.dart';
import 'package:fitstreak/services/league_data_source.dart';
import 'package:fitstreak/services/storage_service.dart';
import 'package:fitstreak/services/subscription_service.dart';
import 'package:fitstreak/services/ugc_moderation_service.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:fitstreak/widgets/chest_opening_dialog.dart';
import 'package:fitstreak/widgets/victory_story_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'helpers/in_memory_secure_key_store.dart';

class _FakeStreakNotifier extends StreakNotifier {
  final StreakState _initial;
  _FakeStreakNotifier(this._initial);

  @override
  StreakState build() => _initial;

  @override
  Future<void> get ready async {}

  @override
  Future<void> saveAll({bool cloud = true}) async {}
}

class _FakeLeagueDataSource implements LeagueDataSource {
  final List<LeagueMember> members;
  _FakeLeagueDataSource(this.members);

  @override
  Stream<List<LeagueMember>> watchDivision({
    required String division,
    required String seasonWeek,
  }) => Stream<List<LeagueMember>>.value(members);

  @override
  Future<List<LeagueMember>> fetchDivision({
    required String division,
    required String seasonWeek,
  }) async => members;
}

class _InMemoryModerationNotifier extends UgcModerationNotifier {
  _InMemoryModerationNotifier() : super(persistToPrefs: false);
}

Widget _wrap(
  Widget child, {
  ThemeMode mode = ThemeMode.dark,
  StreakState state = const StreakState(),
  bool billingEnabled = false,
  CourseCatalog? catalog,
  double textScale = 1.0,
  LeagueDataSource? leagueDataSource,
}) {
  return ProviderScope(
    overrides: [
      streakProvider.overrideWith(() => _FakeStreakNotifier(state)),
      hasProAccessProvider.overrideWithValue(false),
      storeConfigProvider.overrideWithValue(
        StoreConfig(
          channel: 'rustore',
          billingEnabled: billingEnabled,
          enableCloudFunctions: false,
          appGalleryAppId: '',
        ),
      ),
      if (catalog != null)
        courseCatalogProvider.overrideWith((_) async => catalog),
      if (leagueDataSource != null)
        leagueDataSourceProvider.overrideWithValue(leagueDataSource),
      ugcModerationProvider.overrideWith((_) => _InMemoryModerationNotifier()),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: mode,
      locale: const Locale('ru'),
      supportedLocales: const [Locale('ru'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (ctx, w) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: w!,
      ),
      home: child,
    ),
  );
}

CourseCatalog _sampleCatalog() => CourseCatalog.fromJson({
  'exercises': [
    {
      'id': 'plank',
      'name': 'Планка',
      'muscle_group': 'Кор',
      'tips': ['Держите корпус ровно'],
      'icon': 'plank',
    },
  ],
  'emergency_lesson': {
    'id': 'emergency_2min',
    'title': 'Быстрая 2-минутка',
    'subtitle': 'Короткая разминка',
    'workout_type': 'Растяжка',
    'xp_reward': 30,
    'laps': 1,
    'steps': [
      {'exercise_id': 'plank', 'work_seconds': 30, 'rest_seconds': 10},
    ],
  },
  'courses': [
    {
      'id': 'pro_strength',
      'title': 'Сила кора',
      'description': 'Курс на выносливость',
      'level': 'intermediate',
      'goal_tag': 'strength',
      'is_pro': true,
      'lessons': [
        {
          'id': 'p1',
          'title': 'День 1',
          'subtitle': 'Старт',
          'workout_type': 'Силовая',
          'xp_reward': 50,
          'laps': 1,
          'steps': [
            {'exercise_id': 'plank', 'work_seconds': 30, 'rest_seconds': 15},
          ],
        },
        {
          'id': 'p2',
          'title': 'День 2',
          'subtitle': 'Прогрессия',
          'workout_type': 'Силовая',
          'xp_reward': 60,
          'laps': 1,
          'steps': [
            {'exercise_id': 'plank', 'work_seconds': 40, 'rest_seconds': 15},
          ],
        },
      ],
    },
  ],
});

void main() {
  late Directory hiveDir;

  setUpAll(() async {
    hiveDir = await Directory.systemTemp.createTemp('fitstreak_t42_');
    Hive.init(hiveDir.path);
    StorageService.setInstanceForTesting(
      StorageService(
        keyStore: InMemorySecureKeyStore(),
        retryDelay: Duration.zero,
      ),
    );
    await StorageService.open();
  });

  tearDownAll(() async {
    StorageService.resetInstanceForTesting();
    await Hive.close();
    if (hiveDir.existsSync()) {
      await hiveDir.delete(recursive: true);
    }
  });

  group('Slice 1: Zero system emojis in lib/', () {
    test('lib/ contains no system emojis in non-comment code', () {
      final emojiRe = RegExp(
        r'[\u2600-\u27BF\uFE0F\u200D\u23E9-\u23FA\u2B50\u2B55\u25AA-\u25FE'
        r'\u203C\u2049\u2139]|\uD83C[\uDC00-\uDFFF]|\uD83D[\uDC00-\uDFFF]'
        r'|\uD83E[\uDC00-\uDFFF]',
      );
      final hits = <String>[];
      final libDir = Directory('lib');
      final files = libDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

      for (final file in files) {
        final lines = file.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final trimmed = lines[i].trimLeft();
          if (trimmed.startsWith('//') ||
              trimmed.startsWith('///') ||
              trimmed.startsWith('*')) {
            continue;
          }
          if (emojiRe.hasMatch(lines[i])) {
            hits.add('${file.path}:${i + 1}: $trimmed');
          }
        }
      }

      expect(hits, isEmpty, reason: 'Found system emojis:\n${hits.join('\n')}');
    });
  });

  group('Slice 2: VictoryStoryCard milestone SVG badges & Light Mode Pro gold', () {
    setUp(() {
      CoverAssetResolver.setCachedAssetsForTest({
        'assets/victory/milestone_14.webp',
        'assets/victory/milestone_30.webp',
        'assets/victory/milestone_60.webp',
        'assets/victory/milestone_100.webp',
        'assets/mascot/bear_victory.webp',
      });
    });

    tearDown(() => CoverAssetResolver.setCachedAssetsForTest(null));

    for (final milestone in [3, 7, 14, 30, 60, 100]) {
      testWidgets('renders milestone_$milestone.svg inside RepaintBoundary', (
        tester,
      ) async {
        await tester.pumpWidget(
          _wrap(
            VictoryScreenBody(
              streakCount: milestone,
              isWeeklyStreak: false,
              title: 'Утренняя зарядка',
              subtitle: 'День 1',
              durationValue: '10 мин',
              xpValue: '+50 XP',
              thirdValue: '5',
              thirdLabel: 'Упр.',
              onDone: (_, _) {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        final boundary = find.ancestor(
          of: find.byType(VictoryStoryCard),
          matching: find.byType(RepaintBoundary),
        );
        expect(boundary, findsWidgets);

        final svgFinder = find.descendant(
          of: find.byType(VictoryStoryCard),
          matching: find.byType(SvgPicture),
        );
        expect(
          svgFinder,
          findsOneWidget,
          reason: 'Expected SVG badge for milestone $milestone inside VictoryStoryCard',
        );
      });
    }

    testWidgets('uses #B45309 Pro gold accent on VictoryScreenBody upsell card in Light Mode', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          VictoryScreenBody(
            streakCount: 14,
            isWeeklyStreak: true,
            title: 'Сила кора',
            subtitle: 'День 1',
            durationValue: '12 мин',
            xpValue: '+60 XP',
            thirdValue: '6',
            thirdLabel: 'Упр.',
            proUpsellCourseTitle: 'Сила кора',
            proUpsellRemainingDays: 13,
            onOpenProUpsell: () {},
            onDone: (_, _) {},
          ),
          mode: ThemeMode.light,
        ),
      );
      await tester.pumpAndSettle();

      final proIcon = tester.widget<Icon>(
        find.byIcon(Icons.workspace_premium_rounded),
      );
      expect(proIcon.color, const Color(0xFFB45309));
    });
  });

  group('Slice 3: Light Mode contrast fixes', () {
    testWidgets('ChestOpeningDialog claimed card avoids dark #121620 surface in Light Mode', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () => showChestOpeningDialog(
                  ctx,
                  rarity: ChestRarity.common,
                  gems: 15,
                  xpReward: 50,
                ),
                child: const Text('Open'),
              ),
            ),
          ),
          mode: ThemeMode.light,
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey('chest_stage')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byKey(const ValueKey('claimed_stage')), findsOneWidget);
      final containers = tester.widgetList<Container>(
        find.descendant(
          of: find.byKey(const ValueKey('claimed_stage')),
          matching: find.byType(Container),
        ),
      );
      final hasDarkHardcodedBg = containers.any((container) {
        final dec = container.decoration;
        if (dec is BoxDecoration && dec.gradient is LinearGradient) {
          final grad = dec.gradient! as LinearGradient;
          return grad.colors.any(
            (col) => col.toARGB32() == const Color(0xFF121620).withValues(alpha: 0.98).toARGB32(),
          );
        }
        return false;
      });
      expect(hasDarkHardcodedBg, isFalse);

      final subtitle = tester.widget<Text>(find.text('Очки опыта'));
      expect(subtitle.style?.color, AppThemeColors.light.textSecondary);
    });

    testWidgets('AnalyticsScreen selected day border is non-white in Light Mode', (
      tester,
    ) async {
      final now = DateTime.now();
      final targetDay = now.day == 15 ? 14 : 15;
      final state = StreakState(
        sessions: [
          WorkoutSession(
            id: 's1',
            date: now,
            type: 'Силовая',
            durationSeconds: 300,
          ),
        ],
      );
      await tester.pumpWidget(
        _wrap(
          const AnalyticsScreen(),
          mode: ThemeMode.light,
          state: state,
        ),
      );
      await tester.pumpAndSettle();

      final dayText = find.text('$targetDay').first;
      await tester.ensureVisible(dayText);
      await tester.pumpAndSettle();
      await tester.tap(dayText);
      await tester.pumpAndSettle();

      final container = tester.widget<Container>(
        find.ancestor(of: dayText, matching: find.byType(Container)).first,
      );
      final dec = container.decoration as BoxDecoration?;
      final border = dec?.border as Border?;
      expect(border, isNotNull);
      expect(border!.top.color, isNot(Colors.white));
      expect(border.top.color, AppThemeColors.light.textPrimary);
    });

    testWidgets('CourseDetailScreen PRO badge uses #B45309 in Light Mode without cover', (
      tester,
    ) async {
      CoverAssetResolver.setCachedAssetsForTest(const {});
      addTearDown(() => CoverAssetResolver.setCachedAssetsForTest(null));
      final catalog = _sampleCatalog();
      await tester.pumpWidget(
        _wrap(
          CourseDetailScreen(
            course: catalog.courses.first,
            catalog: catalog,
          ),
          mode: ThemeMode.light,
          billingEnabled: true,
          catalog: catalog,
        ),
      );
      await tester.pumpAndSettle();

      final proTexts = tester.widgetList<Text>(find.text('PRO')).toList();
      expect(proTexts, isNotEmpty);
      for (final proText in proTexts) {
        expect(proText.style?.color, const Color(0xFFB45309));
      }
    });

    testWidgets('ProfileScreen league pill uses displayColor for Gold in Light Mode', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          ProfileScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
            onExport: () {},
            onImport: () {},
          ),
          mode: ThemeMode.light,
          state: const StreakState(leagueDivision: 'gold'),
        ),
      );
      await tester.pumpAndSettle();

      final goldText = tester.widget<Text>(find.text('Золотая лига'));
      expect(
        goldText.style?.color,
        LeagueDivision.gold.displayColor(isDark: false),
      );
      final shieldIcon = tester.widget<Icon>(find.byIcon(Icons.shield_rounded));
      expect(
        shieldIcon.color,
        LeagueDivision.gold.displayColor(isDark: false),
      );
    });
  });

  group('Slice 4: launchUrl errors, LegalConfig.repdbUrl, and sheet SnackBar', () {
    const urlChannel = MethodChannel('plugins.flutter.io/url_launcher');

    setUp(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(urlChannel, (call) async => false);
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(urlChannel, null);
    });

    test('LegalConfig exposes repdbUrl', () {
      expect(LegalConfig.repdbUrl, Uri.parse('https://repdb.co'));
    });

    testWidgets('DisclaimerScreen shows SnackBar when launchUrl returns false', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          DisclaimerScreen(
            primaryColor: AppColors.primary,
            onAccepted: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Политика конфиденциальности'));
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Не удалось открыть ссылку'), findsOneWidget);
    });

    testWidgets('PaywallScreen shows SnackBar when launchUrl returns false', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const PaywallScreen(
            primaryColor: AppColors.primary,
            trigger: PaywallTrigger.profileBanner,
          ),
          billingEnabled: true,
        ),
      );
      await tester.pumpAndSettle();

      final privacyLink = find.text('Политика конфиденциальности');
      await tester.ensureVisible(privacyLink);
      await tester.pumpAndSettle();
      await tester.tap(privacyLink);
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Не удалось открыть ссылку'), findsOneWidget);
    });

    testWidgets('PathScreen locked lesson SnackBar renders inside modal sheet overlay', (
      tester,
    ) async {
      final catalog = CourseCatalog.fromJson({
        'exercises': [
          {
            'id': 'plank',
            'name': 'Планка',
            'muscle_group': 'Кор',
            'tips': ['Держите корпус ровно'],
            'icon': 'plank',
          },
        ],
        'emergency_lesson': {
          'id': 'emergency_2min',
          'title': 'Быстрая 2-минутка',
          'subtitle': 'Короткая разминка',
          'workout_type': 'Растяжка',
          'xp_reward': 30,
          'laps': 1,
          'steps': [
            {'exercise_id': 'plank', 'work_seconds': 30, 'rest_seconds': 10},
          ],
        },
        'courses': [
          {
            'id': 'free_starter',
            'title': 'Базовый старт',
            'description': 'Простой курс',
            'level': 'zero',
            'goal_tag': 'habit',
            'is_pro': false,
            'lessons': [
              {
                'id': 'f1',
                'title': 'Урок 1',
                'subtitle': 'Старт',
                'workout_type': 'Растяжка',
                'xp_reward': 30,
                'laps': 1,
                'steps': [
                  {'exercise_id': 'plank', 'work_seconds': 30, 'rest_seconds': 10},
                ],
              },
              {
                'id': 'f2',
                'title': 'Урок 2',
                'subtitle': 'Второй',
                'workout_type': 'Растяжка',
                'xp_reward': 40,
                'laps': 1,
                'steps': [
                  {'exercise_id': 'plank', 'work_seconds': 30, 'rest_seconds': 10},
                ],
              },
            ],
          },
        ],
      });

      await tester.pumpWidget(
        _wrap(
          const PathScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
          ),
          state: const StreakState(activeCourseId: 'free_starter'),
          catalog: catalog,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Open course program bottom sheet via "Карта тренировок" header link
      final mapHeader = find.text('Карта тренировок');
      await tester.ensureVisible(mapHeader);
      await tester.tap(mapHeader);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      final lesson2 = find.text('Урок 2');
      await tester.ensureVisible(lesson2);
      await tester.tap(lesson2);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // SnackBar must live inside the DraggableScrollableSheet's scoped ScaffoldMessenger
      final sheetSnackBar = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(SnackBar),
      );
      expect(sheetSnackBar, findsOneWidget);
    });
  });

  group('Slice 5: Touch targets (>=48dp), Semantics, and 20-segment bar', () {
    testWidgets('WorkoutPlayerScreen renders 20 segments and >=48dp top circle buttons', (
      tester,
    ) async {
      final lesson = WorkoutLesson(
        id: 'twenty_step',
        title: '20 раундов',
        subtitle: 'Выносливость',
        workoutType: 'Кардио',
        xpReward: 100,
        laps: 1,
        steps: List.generate(
          20,
          (_) => const LessonStep(
            exerciseId: 'plank',
            workSeconds: 20,
            restSeconds: 10,
          ),
        ),
      );
      final catalog = _sampleCatalog();

      await tester.pumpWidget(
        _wrap(
          WorkoutPlayerScreen(
            lesson: lesson,
            catalog: catalog,
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Verify 20 AnimatedContainer segments inside _SegmentedRoundBar
      final bar = find.byKey(const Key('segmented_round_bar'));
      expect(bar, findsOneWidget);
      final segContainers = find.descendant(
        of: bar,
        matching: find.byType(AnimatedContainer),
      );
      expect(segContainers, findsNWidgets(20));

      // Verify top close button InkWell has >=48x48dp hit target
      final closeInkWell = find
          .ancestor(
            of: find.byIcon(Icons.close_rounded),
            matching: find.byType(InkWell),
          )
          .first;
      final closeSize = tester.getSize(closeInkWell);
      expect(closeSize.width, greaterThanOrEqualTo(48));
      expect(closeSize.height, greaterThanOrEqualTo(48));

      // Cleanly dispose active timer screen
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('ProfileScreen reminder chip delete button has >=48x48dp touch target', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          ProfileScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
            onExport: () {},
            onImport: () {},
          ),
          state: const StreakState(
            reminderTimes: [TimeOfDay(hour: 9, minute: 30)],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final closeIcon = find.byIcon(Icons.close_rounded);
      await tester.scrollUntilVisible(
        closeIcon,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      final deleteInkWell = find
          .ancestor(of: closeIcon, matching: find.byType(InkWell))
          .first;
      final size = tester.getSize(deleteInkWell);
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    });

    testWidgets('GoalsScreen schedule day buttons have >=48dp height and Semantics', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(const GoalsScreen(showBackButton: false)),
      );
      await tester.pumpAndSettle();

      final monday = find.text('Пн');
      await tester.scrollUntilVisible(
        monday,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(monday);
      await tester.pumpAndSettle();

      final mondayInkWell = find
          .ancestor(of: monday, matching: find.byType(InkWell))
          .first;
      expect(tester.getSize(mondayInkWell).height, greaterThanOrEqualTo(48));

      final semanticsFinder = find.ancestor(
        of: monday,
        matching: find.byType(Semantics),
      );
      final hasButtonSemantics = tester
          .widgetList<Semantics>(semanticsFinder)
          .any((s) => s.properties.button == true);
      expect(hasButtonSemantics, isTrue);
    });
  });

  group('Slice 7: Parametric smoke tests (Dark + Light, 360x800, textScale 1.3x)', () {
    setUp(() {
      CoverAssetResolver.setCachedAssetsForTest({
        'assets/victory/milestone_30.webp',
        'assets/mascot/bear_victory.webp',
        'assets/mascot/bear_welcome.webp',
        'assets/mascot/bear_ready.webp',
        'assets/mascot/bear_icon.webp',
      });
    });

    tearDown(() => CoverAssetResolver.setCachedAssetsForTest(null));

    final sampleMembers = List.generate(
      12,
      (i) => LeagueMember(
        uid: i == 3 ? 'me_uid' : 'bot_$i',
        userName: i == 0 ? 'Очень длинное имя победителя' : 'Участник ${i + 1}',
        weeklyXp: 1200 - i * 80,
        avatarIndex: i % 6,
        isBot: i != 3,
        isMe: i == 3,
      ),
    );

    final smokeState = StreakState(
      activeCourseId: 'pro_strength',
      streakCount: 30,
      crystals: 450,
      weeklyXp: 960,
      leagueDivision: 'gold',
      reminderTimes: const [TimeOfDay(hour: 9, minute: 30)],
      sessions: [
        WorkoutSession(
          id: 's1',
          date: DateTime(2026, 12, 29, 10, 0),
          type: 'Силовая',
          durationSeconds: 600,
          title: 'Сила кора',
          laps: 3,
        ),
      ],
    );

    Future<void> setCompactViewport(WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    }

    for (final mode in [ThemeMode.dark, ThemeMode.light]) {
      final modeLabel = mode == ThemeMode.dark ? 'dark' : 'light';

      testWidgets('PathScreen [$modeLabel, 360x800, 1.3x] has zero overflow', (
        tester,
      ) async {
        await setCompactViewport(tester);
        await tester.pumpWidget(
          _wrap(
            const PathScreen(
              primaryColor: AppColors.primary,
              secondaryColor: AppColors.success,
            ),
            mode: mode,
            state: smokeState,
            catalog: _sampleCatalog(),
            textScale: 1.3,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        final err = tester.takeException();
        expect(
          err,
          isNull,
          reason: err is FlutterError ? err.toStringDeep() : err?.toString(),
        );
      });

      testWidgets('ChestOpeningDialog [$modeLabel, 360x800, 1.3x] has zero overflow', (
        tester,
      ) async {
        await setCompactViewport(tester);
        await tester.pumpWidget(
          _wrap(
            Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => showChestOpeningDialog(
                    ctx,
                    rarity: ChestRarity.epic,
                    gems: 25,
                    xpReward: 75,
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
            mode: mode,
            textScale: 1.3,
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const ValueKey('chest_stage')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1900));
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull);
      });

      testWidgets('AnalyticsScreen [$modeLabel, 360x800, 1.3x] has zero overflow', (
        tester,
      ) async {
        await setCompactViewport(tester);
        await tester.pumpWidget(
          _wrap(
            const AnalyticsScreen(),
            mode: mode,
            state: smokeState,
            textScale: 1.3,
          ),
        );
        await tester.pumpAndSettle();
        final err = tester.takeException();
        expect(
          err,
          isNull,
          reason: err is FlutterError ? err.toStringDeep() : err?.toString(),
        );
      });

      testWidgets('LeagueScreen [$modeLabel, 360x800, 1.3x] has zero overflow', (
        tester,
      ) async {
        await setCompactViewport(tester);
        await tester.pumpWidget(
          _wrap(
            const LeagueScreen(
              primaryColor: AppColors.primary,
              secondaryColor: AppColors.success,
            ),
            mode: mode,
            state: smokeState,
            leagueDataSource: _FakeLeagueDataSource(sampleMembers),
            textScale: 1.3,
          ),
        );
        await tester.pumpAndSettle();
        final err = tester.takeException();
        expect(
          err,
          isNull,
          reason: err is FlutterError ? err.toStringDeep() : err?.toString(),
        );
      });

      testWidgets('ProfileScreen [$modeLabel, 360x800, 1.3x] has zero overflow', (
        tester,
      ) async {
        await setCompactViewport(tester);
        await tester.pumpWidget(
          _wrap(
            ProfileScreen(
              primaryColor: AppColors.primary,
              secondaryColor: AppColors.success,
              onExport: () {},
              onImport: () {},
            ),
            mode: mode,
            state: smokeState,
            textScale: 1.3,
          ),
        );
        await tester.pumpAndSettle();
        final err = tester.takeException();
        expect(
          err,
          isNull,
          reason: err is FlutterError ? err.toStringDeep() : err?.toString(),
        );
      });

      testWidgets('VictoryStoryCard [$modeLabel, 360x800, 1.3x] has zero overflow', (
        tester,
      ) async {
        await setCompactViewport(tester);
        await tester.pumpWidget(
          _wrap(
            VictoryScreenBody(
              streakCount: 30,
              isWeeklyStreak: false,
              title: 'Полная тренировка тела и кора',
              subtitle: 'День 30 · Сила кора',
              durationValue: '18 мин',
              xpValue: '+120 XP',
              thirdValue: '3',
              thirdLabel: 'Круга',
              proUpsellCourseTitle: 'Сила кора',
              proUpsellRemainingDays: 13,
              onOpenProUpsell: () {},
              onDone: (_, _) {},
            ),
            mode: mode,
            state: smokeState,
            textScale: 1.3,
          ),
        );
        await tester.pumpAndSettle();
        final err = tester.takeException();
        expect(
          err,
          isNull,
          reason: err is FlutterError ? err.toStringDeep() : err?.toString(),
        );
      });

      testWidgets('PaywallScreen [$modeLabel, 360x800, 1.3x] has zero overflow', (
        tester,
      ) async {
        await setCompactViewport(tester);
        await tester.pumpWidget(
          _wrap(
            const PaywallScreen(
              primaryColor: AppColors.primary,
              trigger: PaywallTrigger.profileBanner,
            ),
            mode: mode,
            billingEnabled: true,
            textScale: 1.3,
          ),
        );
        await tester.pumpAndSettle();
        final err = tester.takeException();
        expect(
          err,
          isNull,
          reason: err is FlutterError ? err.toStringDeep() : err?.toString(),
        );
      });

      testWidgets('OnboardingScreen [$modeLabel, 360x800, 1.3x] has zero overflow', (
        tester,
      ) async {
        await setCompactViewport(tester);
        await tester.pumpWidget(
          _wrap(
            OnboardingScreen(
              primaryColor: AppColors.primary,
              onCompleted: ({
                required profile,
                required reminderTime,
                required startIntroWorkout,
              }) {},
            ),
            mode: mode,
            textScale: 1.3,
          ),
        );
        await tester.pumpAndSettle();
        final err = tester.takeException();
        expect(
          err,
          isNull,
          reason: err is FlutterError ? err.toStringDeep() : err?.toString(),
        );
      });
    }
  });
}
