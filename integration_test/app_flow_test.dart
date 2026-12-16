import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:integration_test/integration_test.dart';

import 'package:fitstreak/l10n/app_strings.dart';
import 'package:fitstreak/main.dart';
import 'package:fitstreak/models/course.dart';
import 'package:fitstreak/models/goal_config.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/course_provider.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/providers/theme_provider.dart';
import 'package:fitstreak/screens/main_shell.dart';
import 'package:fitstreak/screens/paywall_screen.dart';
import 'package:fitstreak/screens/profile_screen.dart';
import 'package:fitstreak/screens/workout_player_screen.dart';
import 'package:fitstreak/services/storage_service.dart';
import 'package:fitstreak/widgets/victory_story_card.dart';

/// Uses real Hive persistence in [StreakNotifier] while disabling cloud sync
/// timers so integration tests run deterministically without Firebase.
class _LocalStreakNotifier extends StreakNotifier {
  @override
  Future<void> saveAll({bool cloud = true}) => super.saveAll(cloud: false);
}

class _TestThemeModeNotifier extends ThemeModeNotifier {
  @override
  Future<void> setThemeMode(ThemeMode mode) async {
    if (state == mode) return;
    state = mode;
  }
}

class _FixedLocaleNotifier extends LocaleNotifier {
  @override
  Locale? build() => const Locale('ru');
}

CourseCatalog _testCatalog() => CourseCatalog.fromJson({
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
      {'exercise_id': 'plank', 'work_seconds': 11, 'rest_seconds': 0},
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
            {'exercise_id': 'plank', 'work_seconds': 11, 'rest_seconds': 0},
          ],
        },
      ],
    },
  ],
});

Widget _buildTestApp(CourseCatalog catalog) {
  return ProviderScope(
    overrides: [
      streakProvider.overrideWith(_LocalStreakNotifier.new),
      themeModeProvider.overrideWith((_) => _TestThemeModeNotifier()),
      localeProvider.overrideWith(_FixedLocaleNotifier.new),
      courseCatalogProvider.overrideWith((ref) async => catalog),
    ],
    child: const FitStreakApp(),
  );
}

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 15),
  Duration step = const Duration(milliseconds: 200),
  void Function(Duration)? onPump,
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    onPump?.call(step);
    await tester.pump(step);
    if (finder.evaluate().isNotEmpty) return;
  }
  throw TestFailure('Timed out waiting for $finder');
}

void _registerNoOpPluginMocks() {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  const justAudioMain = MethodChannel('com.ryanheise.just_audio.methods');
  messenger.setMockMethodCallHandler(justAudioMain, (call) async {
    if (call.method == 'init' && call.arguments is Map) {
      final id = (call.arguments as Map)['id']?.toString();
      if (id != null && id.isNotEmpty) {
        messenger.setMockMethodCallHandler(
          MethodChannel('com.ryanheise.just_audio.methods.$id'),
          (_) async => <String, dynamic>{},
        );
        messenger.setMockMethodCallHandler(
          MethodChannel('com.ryanheise.just_audio.events.$id'),
          (_) async => null,
        );
        messenger.setMockMethodCallHandler(
          MethodChannel('com.ryanheise.just_audio.data.$id'),
          (_) async => null,
        );
      }
      return null;
    }
    return <String, dynamic>{};
  });

  for (final channelName in const [
    'dexterous.com/flutter/local_notifications',
    'com.ryanheise.audio_session',
    'flutter_tts',
    'vibration',
    'dev.fluttercommunity.plus/wakelock_plus',
    'home_widget',
    'home_widget/updates',
  ]) {
    messenger.setMockMethodCallHandler(
      MethodChannel(channelName),
      (_) async => null,
    );
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Directory hiveDir;

  setUpAll(() async {
    _registerNoOpPluginMocks();
    hiveDir = await Directory.systemTemp.createTemp('fitstreak_integration_');
    Hive.init(hiveDir.path);
    await StorageService.open();
  });

  setUp(() async {
    await Hive.box<dynamic>(StorageService.boxName).clear();
  });

  tearDownAll(() async {
    await Hive.close();
    if (await hiveDir.exists()) {
      await hiveDir.delete(recursive: true);
    }
  });

  testWidgets(
    'end-to-end journey: disclaimer -> onboarding -> tabs -> workout -> Hive persistence',
    (tester) async {
      final catalog = _testCatalog();
      await tester.pumpWidget(_buildTestApp(catalog));

      // 1. Disclaimer acceptance
      await _pumpUntilFound(tester, find.text('Принять и продолжить'));
      final acceptButton = find.widgetWithText(
        ElevatedButton,
        'Принять и продолжить',
      );
      expect(tester.widget<ElevatedButton>(acceptButton).onPressed, isNull);

      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      expect(tester.widget<ElevatedButton>(acceptButton).onPressed, isNotNull);

      await tester.tap(acceptButton);
      await _pumpUntilFound(tester, find.text('ШАГ 1 ИЗ 4'));

      final box = Hive.box<dynamic>(StorageService.boxName);
      expect(box.get('disclaimer_accepted'), isTrue);

      // 2. Onboarding completion (4 steps, selecting Daily streak mode)
      await tester.tap(find.text('Продолжить'));
      await _pumpUntilFound(tester, find.text('ШАГ 2 ИЗ 4'));
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('Продолжить'));
      await _pumpUntilFound(tester, find.text('ШАГ 3 ИЗ 4'));
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('Ежедневный стрик'));
      await tester.pump();
      await tester.tap(find.text('Продолжить'));
      await _pumpUntilFound(tester, find.text('ШАГ 4 ИЗ 4'));
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('Начать мой план'));
      await _pumpUntilFound(tester, find.byType(MainShell));
      expect(box.get('onboarding_completed'), isTrue);

      // Wait for StreakNotifier initial load + onboarding save to settle.
      final shellContainer = ProviderScope.containerOf(
        tester.element(find.byType(MainShell)),
      );
      await tester.runAsync(() => shellContainer.read(streakProvider.notifier).ready);
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        shellContainer.read(streakProvider).goalConfig.streakMode,
        StreakMode.daily,
      );

      // 3. MainShell tabs navigation across all 5 tabs
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 0);
      expect(find.text('Базовая привычка'), findsAtLeastNWidgets(1));

      await tester.tap(find.text('Таймер'));
      await tester.pump();
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 1);
      expect(find.text('Свободная тренировка · секундомер'), findsOneWidget);

      await tester.tap(find.text('Цели'));
      await tester.pump();
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 2);
      expect(find.text('КВЕСТЫ ДНЯ'), findsOneWidget);

      await tester.tap(find.text('Лига'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 3);
      expect(find.text('Войти через Google'), findsAtLeastNWidgets(1));

      await tester.tap(find.text('Профиль'));
      await tester.pump();
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 4);
      expect(find.byType(ProfileScreen), findsOneWidget);

      await tester.tap(find.text('Путь'));
      await tester.pump();
      expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 0);

      // 4. Workout completion on Path tab -> Victory screen -> Hive persistence
      var playerClockNow = DateTime.now();
      await withClock(Clock(() => playerClockNow), () async {
        await tester.tap(find.text('Начать урок'));
        await _pumpUntilFound(
          tester,
          find.byType(WorkoutPlayerScreen),
          onPump: (d) => playerClockNow = playerClockNow.add(d),
        );

        // Wait naturally for 5s prepare + 11s work step to finish (no step skips).
        await _pumpUntilFound(
          tester,
          find.byType(VictoryScreenBody),
          timeout: const Duration(seconds: 25),
          onPump: (d) => playerClockNow = playerClockNow.add(d),
        );
      });

      // Allow _openPendingChests() to open any quest reward chests sequentially.
      await tester.pump(const Duration(milliseconds: 500));
      while (find.byKey(const ValueKey('chest_stage')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const ValueKey('chest_stage')));
        await _pumpUntilFound(
          tester,
          find.text('Продолжить'),
          timeout: const Duration(seconds: 5),
        );
        await tester.ensureVisible(find.text('Продолжить'));
        await tester.pump();
        await tester.tap(find.text('Продолжить'));
        await tester.pump(const Duration(milliseconds: 500));
      }

      expect(find.byType(VictoryScreenBody), findsOneWidget);
      final doneFinder = find.text('Готово');
      await tester.ensureVisible(doneFinder);
      await tester.pump();
      await tester.tap(doneFinder);
      await tester.pump(const Duration(milliseconds: 300));
      final paywallClose = find.descendant(
        of: find.byType(PaywallScreen),
        matching: find.byIcon(Icons.close_rounded),
      );
      if (paywallClose.evaluate().isNotEmpty) {
        await tester.tap(paywallClose);
      }
      await _pumpUntilFound(tester, find.byType(MainShell));
      await tester.pump(const Duration(milliseconds: 200));

      final postWorkout = shellContainer.read(streakProvider);
      expect(postWorkout.streakCount, 1);
      expect(postWorkout.totalWorkoutsCompleted, 1);
      expect(postWorkout.xp, greaterThanOrEqualTo(10));
      expect(postWorkout.sessions, hasLength(1));
      expect(postWorkout.completedLessonIds, contains('d1'));

      // Verify persisted JSON directly in Hive box.
      final rawPersisted = box.get('fitstreak_data');
      expect(rawPersisted, isA<Map>());
      final persistedState = StreakState.fromJson(
        Map<String, dynamic>.from(rawPersisted as Map),
      );
      expect(persistedState.streakCount, 1);
      expect(persistedState.totalWorkoutsCompleted, 1);
      expect(persistedState.xp, postWorkout.xp);
      expect(persistedState.sessions, hasLength(1));
      expect(persistedState.completedLessonIds, contains('d1'));
      expect(persistedState.goalConfig.streakMode, StreakMode.daily);

      // Simulate app restart against the same Hive box: should land straight on MainShell.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.pumpWidget(_buildTestApp(catalog));
      await _pumpUntilFound(tester, find.byType(MainShell));

      final restartedContainer = ProviderScope.containerOf(
        tester.element(find.byType(MainShell)),
      );
      await tester.runAsync(
        () => restartedContainer.read(streakProvider.notifier).ready,
      );
      await tester.pump(const Duration(milliseconds: 100));

      final restartedState = restartedContainer.read(streakProvider);
      expect(restartedState.streakCount, 1);
      expect(restartedState.totalWorkoutsCompleted, 1);
      expect(restartedState.completedLessonIds, contains('d1'));
      expect(tester.takeException(), isNull);
    },
  );
}
