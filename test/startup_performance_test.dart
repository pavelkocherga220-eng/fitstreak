import 'dart:io';

import 'package:fitstreak/l10n/app_strings.dart';
import 'package:fitstreak/main.dart';
import 'package:fitstreak/models/app_theme.dart';
import 'package:fitstreak/models/course.dart';
import 'package:fitstreak/models/goal_config.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/course_provider.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/providers/theme_provider.dart';
import 'package:fitstreak/screens/goals_screen.dart';
import 'package:fitstreak/screens/home_screen.dart';
import 'package:fitstreak/screens/league_screen.dart';
import 'package:fitstreak/screens/main_shell.dart';
import 'package:fitstreak/screens/onboarding_screen.dart';
import 'package:fitstreak/screens/path_screen.dart';
import 'package:fitstreak/screens/profile_screen.dart';
import 'package:fitstreak/services/storage_service.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'helpers/in_memory_secure_key_store.dart';

class _FixedRuLocaleNotifier extends LocaleNotifier {
  @override
  Locale? build() => const Locale('ru');
}

class _TestThemeModeNotifier extends ThemeModeNotifier {
  @override
  Future<void> setThemeMode(ThemeMode mode) async {
    if (state == mode) return;
    state = mode;
  }
}

class _TestStreakNotifier extends StreakNotifier {
  final StreakState _initial;
  _TestStreakNotifier(this._initial);

  @override
  StreakState build() => _initial;

  @override
  Future<void> saveAll({bool cloud = true}) async {}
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

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('fitstreak_startup_perf_');
    Hive.init(tempDir.path);
    StorageService.setInstanceForTesting(
      StorageService(
        keyStore: InMemorySecureKeyStore(),
        retryDelay: Duration.zero,
      ),
    );
    await StorageService.openPrefsBox();
    await StorageService.open();
  });

  tearDown(() async {
    StorageService.resetInstanceForTesting();
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('FitStreakApp initialOnboardingCompleted', () {
    testWidgets(
      'renders OnboardingScreen on the first frame when false without spinner',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              streakProvider.overrideWith(
                () => _TestStreakNotifier(const StreakState()),
              ),
              themeModeProvider.overrideWith((_) => _TestThemeModeNotifier()),
              localeProvider.overrideWith(_FixedRuLocaleNotifier.new),
              courseCatalogProvider.overrideWith((ref) async => _mockCatalog()),
            ],
            child: const FitStreakApp(initialOnboardingCompleted: false),
          ),
        );

        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.byType(OnboardingScreen), findsOneWidget);
        expect(find.byType(MainShell), findsNothing);
      },
    );

    testWidgets(
      'renders MainShell on the first frame when true without spinner',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              streakProvider.overrideWith(
                () => _TestStreakNotifier(const StreakState()),
              ),
              themeModeProvider.overrideWith((_) => _TestThemeModeNotifier()),
              localeProvider.overrideWith(_FixedRuLocaleNotifier.new),
              courseCatalogProvider.overrideWith((ref) async => _mockCatalog()),
            ],
            child: const FitStreakApp(initialOnboardingCompleted: true),
          ),
        );

        expect(find.byType(MainShell), findsOneWidget);
        expect(find.byType(PathScreen), findsOneWidget);
        expect(find.byType(OnboardingScreen), findsNothing);
        // MaterialApp.home is MainShell directly (not FitStreakApp's loading Scaffold).
        final materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
        expect(materialApp.home, isA<MainShell>());
      },
    );
  });

  group('MainShell lazy tab mounting', () {
    testWidgets(
      'mounts only PathScreen initially and keeps visited tabs alive',
      (tester) async {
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
          ProviderScope(
            overrides: [
              streakProvider.overrideWith(() => _TestStreakNotifier(state)),
              themeModeProvider.overrideWith((_) => _TestThemeModeNotifier()),
              courseCatalogProvider.overrideWith((ref) async => _mockCatalog()),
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
              home: MainShell(
                currentTheme: themes.first,
                themes: themes,
                selectedThemeIndex: 0,
                onThemeChanged: (_) {},
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.byType(PathScreen), findsOneWidget);
        expect(find.byType(StreakHomeScreen, skipOffstage: false), findsNothing);
        expect(find.byType(GoalsScreen, skipOffstage: false), findsNothing);
        expect(find.byType(LeagueScreen, skipOffstage: false), findsNothing);
        expect(find.byType(ProfileScreen, skipOffstage: false), findsNothing);

        await tester.tap(find.text('Таймер'));
        await tester.pump();
        expect(find.byType(PathScreen, skipOffstage: false), findsOneWidget);
        expect(find.byType(StreakHomeScreen), findsOneWidget);
        expect(find.byType(GoalsScreen, skipOffstage: false), findsNothing);
        expect(find.byType(LeagueScreen, skipOffstage: false), findsNothing);
        expect(find.byType(ProfileScreen, skipOffstage: false), findsNothing);

        await tester.tap(find.text('Цели'));
        await tester.pump();
        expect(find.byType(GoalsScreen), findsOneWidget);
        expect(find.byType(LeagueScreen, skipOffstage: false), findsNothing);
        expect(find.byType(ProfileScreen, skipOffstage: false), findsNothing);

        await tester.tap(find.text('Лига'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(LeagueScreen), findsOneWidget);
        expect(find.byType(ProfileScreen, skipOffstage: false), findsNothing);

        await tester.tap(find.text('Профиль'));
        await tester.pump();
        expect(find.byType(ProfileScreen), findsOneWidget);

        // Previously mounted tabs remain alive inside IndexedStack.
        expect(find.byType(PathScreen, skipOffstage: false), findsOneWidget);
        expect(
          find.byType(StreakHomeScreen, skipOffstage: false),
          findsOneWidget,
        );
        expect(find.byType(GoalsScreen, skipOffstage: false), findsOneWidget);
        expect(find.byType(LeagueScreen, skipOffstage: false), findsOneWidget);
      },
    );
  });
}
