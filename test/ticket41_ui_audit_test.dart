import 'dart:io';

import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/models/achievement.dart';
import 'package:fitstreak/models/app_theme.dart';
import 'package:fitstreak/models/custom_interval.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/workout_session.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/home_screen.dart';
import 'package:fitstreak/screens/main_shell.dart';
import 'package:fitstreak/screens/workout_summary_screen.dart';
import 'package:fitstreak/services/pro_cache_service.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:fitstreak/widgets/active_workout_panel.dart';
import 'package:fitstreak/widgets/victory_story_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

class _TestStreakNotifier extends StreakNotifier {
  final StreakState _initial;
  int effortRecordCalls = 0;
  int finishWorkoutCalls = 0;
  int updateNoteCalls = 0;
  final List<String> eventLog = [];
  WorkoutSession? lastSavedSession;
  String? lastUpdatedNote;
  String? lastUpdatedNoteSessionId;
  Future<void>? effortDelay;

  _TestStreakNotifier(this._initial);

  @override
  StreakState build() => _initial;

  @override
  Future<void> get ready async {}

  @override
  Future<void> saveAll({bool cloud = true}) async {}

  @override
  Future<void> recordWorkoutEffort(WorkoutEffort effort) async {
    effortRecordCalls++;
    eventLog.add('recordWorkoutEffort:${effort.name}');
    if (effortDelay != null) await effortDelay;
    final updated = EffortTracker.recordInList(state.recentEfforts, effort);
    state = state.copyWith(recentEfforts: updated);
  }

  @override
  Future<
      ({
        bool leveledUp,
        List<Achievement> newAchievements,
        bool boostApplied,
      })> finishWorkout(
    int seconds,
    String note, {
    required String type,
    bool isLesson = false,
    bool skippedAnyStep = false,
    String? title,
    String? lessonId,
    String? courseId,
    int laps = 1,
    List<String> exerciseIds = const [],
  }) async {
    finishWorkoutCalls++;
    eventLog.add('finishWorkout');
    final session = WorkoutSession(
      id: 'sess_$finishWorkoutCalls',
      date: DateTime(2026, 12, 29, 12, 0),
      type: type,
      durationSeconds: seconds,
      title: title,
      lessonId: lessonId,
      courseId: courseId,
      xpEarned: 30,
      laps: laps,
      exerciseIds: exerciseIds,
      note: note.trim().isEmpty ? null : note.trim(),
    );
    lastSavedSession = session;
    state = state.copyWith(
      sessions: [...state.sessions, session],
      streakCount: state.streakCount + 1,
      xp: state.xp + session.xpEarned,
      totalWorkoutsCompleted: state.totalWorkoutsCompleted + 1,
      totalSecondsSpent: state.totalSecondsSpent + seconds,
      lastCompletionDate: session.date,
    );
    return (
      leveledUp: false,
      newAchievements: const <Achievement>[],
      boostApplied: false,
    );
  }

  @override
  void setCustomCircuit(List<CustomInterval> circuit, int laps) {
    state = state.copyWith(
      customCircuit: List.unmodifiable(circuit),
      customLaps: laps.clamp(1, 20),
    );
  }

  @override
  Future<void> updateSessionNote(String sessionId, String note) async {
    updateNoteCalls++;
    eventLog.add('updateSessionNote:$sessionId');
    lastUpdatedNoteSessionId = sessionId;
    lastUpdatedNote = note.trim();
    final idx = state.sessions.indexWhere((s) => s.id == sessionId);
    if (idx == -1) return;
    final copy = [...state.sessions];
    final prev = copy[idx];
    copy[idx] = WorkoutSession(
      id: prev.id,
      date: prev.date,
      type: prev.type,
      durationSeconds: prev.durationSeconds,
      title: prev.title,
      lessonId: prev.lessonId,
      courseId: prev.courseId,
      xpEarned: prev.xpEarned,
      laps: prev.laps,
      exerciseIds: prev.exerciseIds,
      note: note.trim(),
    );
    state = state.copyWith(sessions: copy);
  }
}

Widget _wrapApp({
  required Widget child,
  required List<Override> overrides,
  Locale locale = const Locale('ru'),
}) {
  return ProviderScope(
    overrides: overrides,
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
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('fitstreak_t41_');
    Hive.init(tempDir.path);
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Ticket #41 Slice 1: VictoryScreenBody & WorkoutSummaryScreen', () {
    testWidgets(
      'X has tooltip Закрыть, double-tap X/Done/Back records effort & saves note once and pops true',
      (tester) async {
        final notifier = _TestStreakNotifier(const StreakState(streakCount: 3));
        var onDoneCalls = 0;
        var saveNoteCalls = 0;
        bool? poppedResult;

        await tester.pumpWidget(
          _wrapApp(
            overrides: [
              streakProvider.overrideWith(() => notifier),
              storeConfigProvider.overrideWithValue(
                const StoreConfig(channel: 'rustore', billingEnabled: false),
              ),
              preloadedProStatusProvider.overrideWithValue(false),
            ],
            child: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    poppedResult = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => VictoryScreenBody(
                          streakCount: 4,
                          isWeeklyStreak: false,
                          title: 'Силовая',
                          subtitle: 'Свободная тренировка',
                          durationValue: '5 мин',
                          xpValue: '+60 XP',
                          thirdValue: 'Свободная',
                          thirdLabel: 'Формат',
                          showNoteField: true,
                          onSaveNote: (note) async {
                            saveNoteCalls++;
                            notifier.lastUpdatedNote = note;
                          },
                          onDone: (note, effort) {
                            onDoneCalls++;
                            Navigator.pop(context, true);
                          },
                        ),
                      ),
                    );
                  },
                  child: const Text('OPEN'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('OPEN'));
        await tester.pumpAndSettle();

        // Tooltip on close X button
        final closeBtn = find.byTooltip('Закрыть');
        expect(closeBtn, findsOneWidget);

        // Add a note
        await tester.tap(find.text('Заметка'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Отличная тренировка');
        await tester.tap(find.text('Сохранить'));
        await tester.pumpAndSettle();

        // Tap X twice AND Done AND simulate Back quickly
        await tester.tap(closeBtn);
        await tester.tap(closeBtn, warnIfMissed: false);
        await tester.tap(find.text('Готово'), warnIfMissed: false);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        expect(notifier.effortRecordCalls, 1);
        expect(saveNoteCalls, 1);
        expect(notifier.lastUpdatedNote, 'Отличная тренировка');
        expect(onDoneCalls, 1);
        expect(poppedResult, isTrue);
      },
    );

    testWidgets(
      'System Back on WorkoutSummaryScreen is intercepted by PopScope, saves effort & note and returns true',
      (tester) async {
        final notifier = _TestStreakNotifier(
          StreakState(
            streakCount: 2,
            sessions: [
              WorkoutSession(
                id: 'saved_1',
                date: DateTime(2026, 12, 29, 12, 0),
                type: 'Силовая',
                durationSeconds: 180,
                xpEarned: 40,
              ),
            ],
          ),
        );
        bool? poppedResult;

        await tester.pumpWidget(
          _wrapApp(
            overrides: [
              streakProvider.overrideWith(() => notifier),
              storeConfigProvider.overrideWithValue(
                const StoreConfig(channel: 'rustore', billingEnabled: false),
              ),
              preloadedProStatusProvider.overrideWithValue(false),
            ],
            child: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    poppedResult = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const WorkoutSummaryScreen(
                          workoutType: 'Силовая',
                          durationSeconds: 180,
                          sessionId: 'saved_1',
                          earnedXp: 40,
                          streakCount: 2,
                        ),
                      ),
                    );
                  },
                  child: const Text('OPEN'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('OPEN'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Заметка'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Назад тест');
        await tester.tap(find.text('Сохранить'));
        await tester.pumpAndSettle();

        // Trigger system Back twice
        await tester.binding.handlePopRoute();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        expect(notifier.effortRecordCalls, 1);
        expect(notifier.updateNoteCalls, 1);
        expect(notifier.lastUpdatedNoteSessionId, 'saved_1');
        expect(notifier.lastUpdatedNote, 'Назад тест');
        expect(poppedResult, isTrue);
      },
    );

      final testTheme = AppThemeData(
        name: 'Default',
        primary: AppColors.primary,
        secondary: AppColors.success,
        background: AppColors.darkBg,
      );

      testWidgets(
        'StreakHomeScreen saves free workout BEFORE pushing WorkoutSummaryScreen with title, laps and exerciseIds',
        (tester) async {
          final notifier = _TestStreakNotifier(
            const StreakState(
              selectedWorkoutType: 'Силовая',
              customCircuit: [
                CustomInterval(name: 'Приседания', workSeconds: 30, restSeconds: 10),
                CustomInterval(name: 'Планка', workSeconds: 30, restSeconds: 10),
              ],
              customLaps: 4,
            ),
          );

          await tester.pumpWidget(
            _wrapApp(
              overrides: [
                streakProvider.overrideWith(() => notifier),
                storeConfigProvider.overrideWithValue(
                  const StoreConfig(channel: 'rustore', billingEnabled: false),
                ),
                preloadedProStatusProvider.overrideWithValue(false),
              ],
              child: StreakHomeScreen(
                currentTheme: testTheme,
                themes: [testTheme],
                selectedThemeIndex: 0,
                onThemeChanged: (_) {},
              ),
            ),
          );
        await tester.pumpAndSettle();

        // Start classic workout
        await tester.tap(find.text('Начать тренировку'));
        await tester.pump();
        // Wait past 5s prepare countdown + 12s workout
        for (var i = 0; i < 18; i++) {
          await tester.pump(const Duration(seconds: 1));
        }

        // Tap finish
        await tester.tap(find.text('Завершить'));
        await tester.pumpAndSettle();

        // finishWorkout MUST already have been called before summary screen closes!
        expect(notifier.finishWorkoutCalls, 1);
        expect(notifier.lastSavedSession, isNotNull);
        expect(notifier.lastSavedSession!.title, isNotEmpty);
        expect(notifier.lastSavedSession!.laps, 1);
        expect(find.byType(WorkoutSummaryScreen), findsOneWidget);

        // Close summary screen via X with note
        await tester.tap(find.text('Заметка'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Сразу сохранилось');
        await tester.tap(find.text('Сохранить'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Закрыть'));
        await tester.pumpAndSettle();

        expect(notifier.finishWorkoutCalls, 1);
        expect(notifier.updateNoteCalls, 1);
        expect(notifier.lastUpdatedNote, 'Сразу сохранилось');
      },
    );
  });

  group('Ticket #41 Slice 2: Circuit Slider 1..20 & clamp', () {
    testWidgets(
      'customLaps 15..20 works without Slider crash and out-of-range 25 clamps to 20',
      (tester) async {
        tester.view.physicalSize = const Size(430, 932);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final testTheme = const AppThemeData(
          name: 'Coral',
          primary: AppColors.primary,
          secondary: AppColors.success,
          background: Color(0xFF0F1115),
        );

        for (final laps in [15, 20, 25]) {
          final notifier = _TestStreakNotifier(
            StreakState(
              customCircuit: const [
                CustomInterval(name: 'Присед', workSeconds: 30, restSeconds: 10),
              ],
              customLaps: laps,
            ),
          );

          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey('laps_$laps'),
              overrides: [
                streakProvider.overrideWith(() => notifier),
                storeConfigProvider.overrideWithValue(
                  const StoreConfig(channel: 'rustore', billingEnabled: false),
                ),
                preloadedProStatusProvider.overrideWithValue(false),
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
                home: StreakHomeScreen(
                  currentTheme: testTheme,
                  themes: [testTheme],
                  selectedThemeIndex: 0,
                  onThemeChanged: (_) {},
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.text('Интервалы'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Настроить интервалы'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Свои раунды'));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          final expected = laps.clamp(1, 20);
          expect(find.text('Кругов: $expected'), findsOneWidget);

          final slider = tester.widget<Slider>(find.byType(Slider).first);
          expect(slider.min, 1);
          expect(slider.max, 20);
          expect(slider.value, expected.toDouble());

          // Close bottom sheet before next iteration
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        }
      },
    );
  });

  group('Ticket #41 Slice 4: ActiveWorkoutPanel Back guard & tab auto-pause', () {
    testWidgets(
      'System Back opens exit confirmation dialog; Continue keeps active, Exit cancels without finishing',
      (tester) async {
        var finished = false;
        var cancelled = false;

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
            home: Scaffold(
              body: ActiveWorkoutPanel(
                workoutType: 'Силовая',
                workoutMode: 'Классический',
                phases: const [],
                primaryColor: AppColors.primary,
                onFinish: (_) => finished = true,
                onCancel: () => cancelled = true,
              ),
            ),
          ),
        );
        await tester.pump();

        // System Back -> dialog appears
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Выйти из тренировки?'), findsOneWidget);

        // Tap Continue -> stays active
        await tester.tap(find.text('Продолжить'));
        await tester.pumpAndSettle();
        expect(find.text('Выйти из тренировки?'), findsNothing);
        expect(cancelled, isFalse);
        expect(finished, isFalse);

        // System Back -> tap Exit -> cancels without finishing
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Выйти'));
        await tester.pumpAndSettle();
        expect(cancelled, isTrue);
        expect(finished, isFalse);
      },
    );

    testWidgets(
      'Switching tab away from Timer pauses active workout and shows SnackBar',
      (tester) async {
        tester.view.physicalSize = const Size(430, 932);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final notifier = _TestStreakNotifier(const StreakState());
        const testTheme = AppThemeData(
          name: 'Coral',
          primary: AppColors.primary,
          secondary: AppColors.success,
          background: Color(0xFF0F1115),
        );

        await tester.pumpWidget(
          _wrapApp(
            overrides: [
              streakProvider.overrideWith(() => notifier),
              storeConfigProvider.overrideWithValue(
                const StoreConfig(channel: 'rustore', billingEnabled: false),
              ),
              preloadedProStatusProvider.overrideWithValue(false),
            ],
            child: MainShell(
              currentTheme: testTheme,
              themes: const [testTheme],
              selectedThemeIndex: 0,
              onThemeChanged: (_) {},
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        // Switch to Timer tab and start workout
        await tester.tap(find.text('Таймер'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('Начать тренировку'));
        await tester.pump();
        expect(find.text('ПАУЗА'), findsNothing);

        // Switch to Goals tab -> workout auto-pauses with SnackBar
        await tester.tap(find.text('Цели'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Тренировка поставлена на паузу'), findsOneWidget);

        // Switch back to Timer tab -> confirm it is paused
        await tester.tap(find.text('Таймер'));
        await tester.pump();
        expect(find.text('ПАУЗА'), findsOneWidget);
      },
    );
  });
}
