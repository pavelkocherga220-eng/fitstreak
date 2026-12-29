import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:fitstreak/models/app_theme.dart';
import 'package:fitstreak/models/course.dart';
import 'package:fitstreak/models/daily_quest.dart';
import 'package:fitstreak/models/goal_config.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/workout_session.dart';
import 'package:fitstreak/providers/course_provider.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/providers/theme_provider.dart';
import 'package:fitstreak/screens/goals_screen.dart';
import 'package:fitstreak/screens/main_shell.dart';
import 'package:fitstreak/screens/profile_screen.dart';
import 'package:fitstreak/services/storage_service.dart';

import 'helpers/in_memory_secure_key_store.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:fitstreak/widgets/chest_opening_dialog.dart';
import 'package:fitstreak/widgets/workout_heatmap.dart';

class _TestStreakNotifier extends StreakNotifier {
  final StreakState _initial;
  _TestStreakNotifier(this._initial);

  @override
  StreakState build() => _initial;

  @override
  Future<void> saveAll({bool cloud = true}) async {}
}

class _TestThemeModeNotifier extends ThemeModeNotifier {
  @override
  Future<void> setThemeMode(ThemeMode mode) async {
    if (state == mode) return;
    state = mode;
  }
}

CourseCatalog _mockCatalog() => CourseCatalog.fromJson({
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
    'title': 'Аварийная 2-минутка',
    'subtitle': 'Быстрый старт',
    'workout_type': 'Растяжка',
    'xp_reward': 30,
    'laps': 1,
    'steps': [
      {'exercise_id': 'plank', 'work_seconds': 30, 'rest_seconds': 10},
    ],
  },
  'courses': [
    {
      'id': 'starter_habit',
      'title': 'Базовая привычка',
      'description': 'Мягкий старт',
      'level': 'zero',
      'goal_tag': 'habit',
      'is_pro': false,
      'lessons': [
        {
          'id': 'd1',
          'title': 'День 1: Разминка',
          'subtitle': 'Вводный',
          'workout_type': 'Растяжка',
          'xp_reward': 50,
          'laps': 1,
          'steps': [
            {'exercise_id': 'plank', 'work_seconds': 30, 'rest_seconds': 10},
          ],
        },
      ],
    },
  ],
});

Widget _wrap(
  StreakState state,
  Widget child, {
  Locale locale = const Locale('ru'),
  CourseCatalog? catalog,
}) {
  return ProviderScope(
    overrides: [
      streakProvider.overrideWith(() => _TestStreakNotifier(state)),
      themeModeProvider.overrideWith((_) => _TestThemeModeNotifier()),
      if (catalog != null)
        courseCatalogProvider.overrideWith((ref) async => catalog),
    ],
    child: MaterialApp(
      locale: locale,
      supportedLocales: const [Locale('ru'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.dark(),
      home: child,
    ),
  );
}

void main() {
  late Directory hiveDir;

  setUpAll(() async {
    hiveDir = await Directory.systemTemp.createTemp('fitstreak_stage3_ui_');
    Hive.init(hiveDir.path);
    StorageService.setInstanceForTesting(
      StorageService(keyStore: InMemorySecureKeyStore(), retryDelay: Duration.zero),
    );
    await StorageService.open();
  });

  setUp(() async {
    await Hive.box<dynamic>(StorageService.secureBoxName).clear();
  });

  tearDownAll(() async {
    StorageService.resetInstanceForTesting();
    await Hive.close();
    if (await hiveDir.exists()) {
      await hiveDir.delete(recursive: true);
    }
  });

  group('1. ChestOpeningDialog', () {
    testWidgets('renders chest prompt, opens on tap, and displays rewards', (
      tester,
    ) async {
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
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showChestOpeningDialog(
                    context,
                    rarity: ChestRarity.rare,
                    gems: 25,
                    xpReward: 75,
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      // Bounded pumps: _pulseCtrl repeats infinitely in ready phase.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('СЕРЕБРЯНЫЙ СУНДУК'), findsOneWidget);
      expect(find.text('Сундук разблокирован'), findsOneWidget);
      expect(find.text('Нажмите, чтобы открыть'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('chest_stage')));
      await tester.pump();
      expect(find.text('Открываем...'), findsOneWidget);

      // Advance past rare chest duration (1200ms) + haptics timer (350ms) + AnimatedSwitcher (280ms).
      await tester.pump(const Duration(milliseconds: 1300));
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('НАГРАДЫ ПОЛУЧЕНЫ'), findsOneWidget);
      expect(find.text('Сундук открыт!'), findsOneWidget);
      expect(find.text('+75 XP'), findsOneWidget);
      expect(find.text('+25'), findsOneWidget);

      await tester.tap(find.text('Продолжить'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Сундук открыт!'), findsNothing);
    });
  });

  group('2. WorkoutHeatmap', () {
    const primary = AppColors.primary;
    const bg = AppColors.darkSurfaceElevated;

    testWidgets('renders 16-week grid cleanly with empty sessions', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: WorkoutHeatmap(
              sessions: [],
              primaryColor: primary,
              backgroundColor: bg,
            ),
          ),
        ),
      );

      expect(find.byType(SingleChildScrollView), findsOneWidget);
      expect(find.byType(Column), findsNWidgets(16));

      final decoratedBoxes = tester
          .widgetList<Container>(find.byType(Container))
          .where((c) => c.decoration is BoxDecoration)
          .toList();
      expect(decoratedBoxes, isNotEmpty);
      for (final container in decoratedBoxes) {
        final box = container.decoration! as BoxDecoration;
        expect(box.color, bg);
      }
    });

    testWidgets('colors single and multiple daily sessions distinctly', (
      tester,
    ) async {
      final now = DateTime.now();
      // Pick dates 7 and 14 days ago so they are always inside the 16-week grid
      // regardless of the current day of the week.
      final oneWeekAgo = now.subtract(const Duration(days: 7));
      final twoWeeksAgo = now.subtract(const Duration(days: 14));
      final sessions = [
        WorkoutSession(date: oneWeekAgo, type: 'Силовая', durationSeconds: 600),
        WorkoutSession(date: oneWeekAgo, type: 'Кардио', durationSeconds: 300),
        WorkoutSession(date: twoWeeksAgo, type: 'Йога', durationSeconds: 450),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorkoutHeatmap(
              sessions: sessions,
              primaryColor: primary,
              backgroundColor: bg,
            ),
          ),
        ),
      );

      final colors = tester
          .widgetList<Container>(find.byType(Container))
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .map((d) => d.color)
          .toList();

      expect(colors, contains(primary));
      expect(colors, contains(primary.withValues(alpha: 0.5)));
      expect(colors, contains(bg));
    });
  });

  group('3. GoalsScreen (consolidated daily quests hub)', () {
    final quests = [
      DailyQuest(
        id: 'lesson_1',
        title: 'Пройди 1 урок на карте пути',
        xpReward: 50,
        isCompleted: false,
        chestRarity: ChestRarity.common,
      ),
      DailyQuest(
        id: 'min_10',
        title: 'Тренируйся 10 минут сегодня',
        xpReward: 60,
        isCompleted: true,
        isRewardClaimed: false,
        chestRarity: ChestRarity.rare,
      ),
      DailyQuest(
        id: 'any_workout',
        title: 'Выполни любую тренировку',
        xpReward: 40,
        isCompleted: true,
        isRewardClaimed: true,
        chestRarity: ChestRarity.common,
      ),
    ];

    testWidgets('renders in-progress and completed quests in RU without overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(420, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrap(StreakState(dailyQuests: quests), const GoalsScreen()),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('КВЕСТЫ ДНЯ'), findsOneWidget);
      expect(find.text('Пройди 1 урок на карте пути'), findsOneWidget);
      expect(find.text('Открыть'), findsOneWidget);
      expect(find.text('Недельный челлендж'), findsOneWidget);
    });

    testWidgets('renders in-progress and completed quests in EN without overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(420, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrap(
          StreakState(dailyQuests: quests),
          const GoalsScreen(),
          locale: const Locale('en'),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('DAILY QUESTS'), findsOneWidget);
      expect(find.text('Complete 1 lesson on the Path'), findsOneWidget);
      expect(find.text('Open'), findsOneWidget);
      expect(find.text('Weekly Challenge'), findsOneWidget);
    });

    testWidgets('renders empty state cleanly', (tester) async {
      await tester.pumpWidget(
        _wrap(const StreakState(), const GoalsScreen()),
      );
      await tester.pump();

      expect(find.text('Новые квесты появятся завтра.'), findsOneWidget);
    });
  });

  group('4. ProfileScreen', () {
    testWidgets('renders stats, avatar/name, and settings without Firebase', (
      tester,
    ) async {
      final state = StreakState(
        userName: 'Иван Петров',
        avatarIndex: 0,
        streakCount: 6,
        maxStreak: 12,
        xp: 180,
        crystals: 45,
        totalWorkoutsCompleted: 14,
        totalSecondsSpent: 3720,
        goalConfig: const GoalConfig(streakMode: StreakMode.daily),
        reminderTimes: const [TimeOfDay(hour: 9, minute: 30)],
      );

      await tester.pumpWidget(
        _wrap(
          state,
          ProfileScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
            onExport: () {},
            onImport: () {},
            onTheme: () {},
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('ИП'), findsOneWidget);
      expect(find.text('Иван Петров'), findsOneWidget);
      expect(find.text('6 дн.'), findsOneWidget);
      expect(find.text('Рекорд: 12 дн.'), findsOneWidget);
      expect(find.text('14'), findsOneWidget);
      expect(find.text('01:02'), findsOneWidget);
      expect(find.text('Магазин (45 кристаллов)'), findsOneWidget);

      // Scroll down to verify settings and unauthenticated account rows.
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pump();

      expect(find.text('Тема'), findsOneWidget);
      expect(find.text('Фоновая музыка'), findsOneWidget);
      expect(find.text('09:30'), findsOneWidget);

      // Toggle theme switch and verify provider updates cleanly.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ProfileScreen)),
      );
      expect(container.read(themeModeProvider), ThemeMode.dark);
      await tester.tap(find.byType(Switch).first);
      await tester.pump();
      expect(container.read(themeModeProvider), ThemeMode.light);

      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pump();
      expect(find.text('Войти через Google'), findsOneWidget);
      expect(find.text('Сбросить локальные данные'), findsOneWidget);
    });
  });

  group('5. MainShell', () {
    testWidgets('renders bottom nav bar and switches cleanly across all 5 tabs', (
      tester,
    ) async {
      final catalog = _mockCatalog();
      const state = StreakState(
        userName: 'Атлет',
        activeCourseId: 'starter_habit',
        streakCount: 7,
        goalConfig: GoalConfig(streakMode: StreakMode.daily),
      );
      const themes = [
        AppThemeData(
          name: 'Default',
          primary: AppColors.primary,
          secondary: AppColors.success,
          background: AppColors.darkBg,
        ),
      ];

      await tester.pumpWidget(
        _wrap(
          state,
          MainShell(
            currentTheme: themes.first,
            themes: themes,
            selectedThemeIndex: 0,
            onThemeChanged: (_) {},
          ),
          catalog: catalog,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull);
      expect(find.text('Путь'), findsOneWidget);
      expect(find.text('Таймер'), findsOneWidget);
      expect(find.text('Цели'), findsOneWidget);
      expect(find.text('Лига'), findsOneWidget);
      expect(find.text('Профиль'), findsOneWidget);

      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 0);
      expect(find.text('Базовая привычка'), findsAtLeastNWidgets(1));

      // Switch to Timer (index 1)
      await tester.tap(find.text('Таймер'));
      await tester.pump();
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 1);
      expect(find.text('Свободная тренировка · секундомер'), findsOneWidget);

      // Switch to Goals (index 2)
      await tester.tap(find.text('Цели'));
      await tester.pump();
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 2);
      expect(find.text('КВЕСТЫ ДНЯ'), findsOneWidget);

      // Switch to League (index 3)
      await tester.tap(find.text('Лига'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 3);
      expect(find.text('Войти через Google'), findsAtLeastNWidgets(1));

      // Switch to Profile (index 4)
      await tester.tap(find.text('Профиль'));
      await tester.pump();
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 4);
      expect(find.text('Атлет'), findsOneWidget);
    });
  });
}
