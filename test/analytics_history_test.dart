import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:fitstreak/models/course.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/workout_session.dart';
import 'package:fitstreak/providers/course_provider.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/analytics_screen.dart';
import 'package:fitstreak/services/storage_service.dart';
import 'package:fitstreak/theme/app_theme.dart';

import 'helpers/in_memory_secure_key_store.dart';

class _TestStreakNotifier extends StreakNotifier {
  final StreakState _initial;
  _TestStreakNotifier(this._initial);

  @override
  StreakState build() => _initial;

  @override
  Future<void> saveAll({bool cloud = true}) async {}
}

CourseCatalog _buildMockCatalog() {
  return CourseCatalog.fromJson({
    'exercises': [
      {
        'id': 'squats',
        'name': 'Приседания',
        'muscle_group': 'Ноги и ягодицы',
        'tips': ['Спина прямая'],
        'icon': 'squat',
      },
      {
        'id': 'plank',
        'name': 'Планка',
        'muscle_group': 'Кор и пресс',
        'tips': ['Не прогибайте поясницу'],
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
        {'exercise_id': 'squats', 'work_seconds': 30, 'rest_seconds': 10},
      ],
    },
    'courses': [
      {
        'id': 'legs_glutes',
        'title': 'Ноги и ягодицы',
        'description': 'Тестовый курс',
        'level': 'basic',
        'goal_tag': 'legs',
        'is_pro': false,
        'lessons': [
          {
            'id': 'legs_d1',
            'title': 'День 1: Приседания',
            'subtitle': 'База',
            'workout_type': 'Силовая',
            'xp_reward': 70,
            'laps': 2,
            'steps': [
              {'exercise_id': 'squats', 'work_seconds': 35, 'rest_seconds': 15},
              {'exercise_id': 'plank', 'work_seconds': 30, 'rest_seconds': 10},
            ],
          },
        ],
      },
    ],
  });
}

Widget _wrapTestApp(
  CourseCatalog catalog,
  StreakState initialState,
  Widget home,
) {
  return ProviderScope(
    overrides: [
      courseCatalogProvider.overrideWith((ref) async => catalog),
      streakProvider.overrideWith(() => _TestStreakNotifier(initialState)),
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
      home: home,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WorkoutSession serialization', () {
    test('loads legacy JSON without new fields safely', () {
      final legacy = {
        'date': '2026-10-12T08:30:00.000',
        'type': 'Силовая',
        'durationSeconds': 300,
      };
      final session = WorkoutSession.fromJson(legacy);
      expect(session.id, isNotEmpty);
      expect(session.type, 'Силовая');
      expect(session.durationSeconds, 300);
      expect(session.xpEarned, 60);
      expect(session.laps, 1);
      expect(session.exerciseIds, isEmpty);
    });

    test('preserves full metadata through toJson/fromJson', () {
      final original = WorkoutSession(
        id: 'sess_42',
        date: DateTime(2026, 12, 7, 19, 15),
        type: 'Силовая',
        durationSeconds: 720,
        title: 'День 1: Приседания',
        lessonId: 'legs_d1',
        courseId: 'legs_glutes',
        xpEarned: 130,
        laps: 3,
        exerciseIds: const ['squats', 'plank'],
        note: 'Отличное самочувствие',
      );

      final restored = WorkoutSession.fromJson(original.toJson());
      expect(restored.id, 'sess_42');
      expect(restored.title, 'День 1: Приседания');
      expect(restored.lessonId, 'legs_d1');
      expect(restored.courseId, 'legs_glutes');
      expect(restored.xpEarned, 130);
      expect(restored.laps, 3);
      expect(restored.exerciseIds, ['squats', 'plank']);
      expect(restored.note, 'Отличное самочувствие');
    });
  });

  group('StreakNotifier.deleteSession', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('fitstreak_test_');
      Hive.init(tempDir.path);
    });

    tearDown(() async {
      await Hive.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('recalculates stats, XP, and today streak on deletion', () async {
      final now = DateTime.now();
      final yesterday = now.subtract(const Duration(days: 1));

      final s1 = WorkoutSession(
        id: 'old_1',
        date: yesterday,
        type: 'Кардио',
        durationSeconds: 300,
        xpEarned: 60,
      );
      final s2 = WorkoutSession(
        id: 'today_err',
        date: now,
        type: 'Силовая',
        durationSeconds: 600,
        xpEarned: 110,
      );

      final seeded = StreakState(
        streakCount: 2,
        maxStreak: 2,
        lastCompletionDate: now,
        todayWorkoutsCount: 1,
        totalWorkoutsCompleted: 2,
        totalSecondsSpent: 900,
        xp: 170,
        weeklyXp: 170,
        weekStartDate: DateTime(now.year, now.month, now.day)
            .subtract(Duration(days: now.weekday - 1)),
        sessions: [s1, s2],
        workoutTypeCounts: const {'Кардио': 1, 'Силовая': 1},
      );

      StorageService.setInstanceForTesting(
        StorageService(keyStore: InMemorySecureKeyStore(), retryDelay: Duration.zero),
      );
      addTearDown(StorageService.resetInstanceForTesting);
      final box = await StorageService.open();
      await box.put('fitstreak_data', seeded.toJson());

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(streakProvider.notifier);
      await notifier.ready;

      await notifier.deleteSession(s2);

      final after = container.read(streakProvider);
      expect(after.sessions.length, 1);
      expect(after.sessions.first.id, 'old_1');
      expect(after.totalWorkoutsCompleted, 1);
      expect(after.totalSecondsSpent, 300);
      expect(after.xp, 60);
      expect(after.todayWorkoutsCount, 0);
      expect(after.streakCount, 1);
      expect(after.workoutTypeCounts['Силовая'], 0);
      expect(after.lastCompletionDate?.day, yesterday.day);
    });
  });

  group('AnalyticsScreen widget tests', () {
    testWidgets('renders cleanly with empty history', (tester) async {
      final catalog = _buildMockCatalog();

      await tester.pumpWidget(
        _wrapTestApp(catalog, const StreakState(), const AnalyticsScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Аналитика'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Баланс нагрузки'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Баланс нагрузки'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('История тренировок'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('История тренировок'), findsOneWidget);
    });

    testWidgets('renders sessions, filters by type, and opens detail sheet',
        (tester) async {
      final now = DateTime.now();
      final catalog = _buildMockCatalog();
      final seeded = StreakState(
        streakCount: 3,
        maxStreak: 5,
        lastCompletionDate: now,
        totalWorkoutsCompleted: 1,
        totalSecondsSpent: 480,
        xp: 90,
        weeklyXp: 90,
        sessions: [
          WorkoutSession(
            id: 's_demo',
            date: now,
            type: 'Силовая',
            durationSeconds: 480,
            title: 'День 1: Приседания',
            lessonId: 'legs_d1',
            courseId: 'legs_glutes',
            xpEarned: 90,
            laps: 2,
            exerciseIds: const ['squats', 'plank'],
          ),
        ],
      );

      await tester.pumpWidget(
        _wrapTestApp(catalog, seeded, const AnalyticsScreen()),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Неделя'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('День 1: Приседания'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('День 1: Приседания'));
      await tester.pumpAndSettle();

      expect(find.text('Повторить тренировку'), findsOneWidget);
      expect(find.text('Приседания'), findsOneWidget);
      expect(find.text('Планка'), findsOneWidget);
    });
  });
}