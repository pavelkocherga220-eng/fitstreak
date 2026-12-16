import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:fitstreak/models/achievement.dart';
import 'package:fitstreak/models/course.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/workout_lesson.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/workout_player_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FinishCall {
  final int seconds;
  final bool isLesson;
  final bool skippedAnyStep;

  const _FinishCall({
    required this.seconds,
    required this.isLesson,
    required this.skippedAnyStep,
  });
}

class _RecordingStreakNotifier extends StreakNotifier {
  final List<_FinishCall> finishCalls = [];
  final List<String> markedLessons = [];
  Completer<void>? finishGate;

  @override
  StreakState build() => const StreakState();

  @override
  Future<({bool leveledUp, List<Achievement> newAchievements, bool boostApplied})>
      finishWorkout(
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
    finishCalls.add(
      _FinishCall(
        seconds: seconds,
        isLesson: isLesson,
        skippedAnyStep: skippedAnyStep,
      ),
    );
    if (finishGate != null) {
      await finishGate!.future;
    }
    return (
      leveledUp: false,
      newAchievements: const <Achievement>[],
      boostApplied: false,
    );
  }

  @override
  void markLessonCompleted(String lessonId) {
    markedLessons.add(lessonId);
  }
}

void main() {
  late CourseCatalog catalog;

  setUpAll(() {
    final raw = File('assets/data/courses_ru.json').readAsStringSync();
    catalog = CourseCatalog.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  });

  Widget buildPlayer({
    required WorkoutLesson lesson,
    required _RecordingStreakNotifier Function() createNotifier,
  }) {
    return ProviderScope(
      overrides: [
        streakProvider.overrideWith(createNotifier),
      ],
      child: MaterialApp(
        locale: const Locale('ru'),
        supportedLocales: const [Locale('ru'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: WorkoutPlayerScreen(
          lesson: lesson,
          catalog: catalog,
          primaryColor: Colors.orange,
          secondaryColor: Colors.deepOrange,
          prepareSeconds: 0,
        ),
      ),
    );
  }

  group('WorkoutPlayerScreen Stage 1A fixes', () {
    testWidgets(
        'skip-spamming under 10s does not credit workout XP, streak, or lesson completion',
        (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final exId = catalog.exercises.keys.first;
      final lesson = WorkoutLesson(
        id: 'test_skip_exploit',
        title: 'Skip Exploit Test',
        subtitle: '',
        workoutType: 'Силовая',
        xpReward: 60,
        steps: [
          LessonStep(exerciseId: exId, workSeconds: 90, restSeconds: 15),
          LessonStep(exerciseId: exId, workSeconds: 90, restSeconds: 15),
          LessonStep(exerciseId: exId, workSeconds: 90, restSeconds: 0),
        ],
      );
      expect(lesson.estimatedSeconds, 300);

      final recorder = _RecordingStreakNotifier();
      final fakeNow = DateTime(2026, 12, 16, 12, 0);

      await withClock(Clock.fixed(fakeNow), () async {
        await tester.pumpWidget(
          buildPlayer(
            lesson: lesson,
            createNotifier: () => recorder,
          ),
        );
        await tester.pump();

        // Queue has 5 phases: work1, rest1, work2, rest2, work3.
        for (var i = 0; i < 5; i++) {
          final nextBtn = find.text('Далее');
          await tester.ensureVisible(nextBtn);
          await tester.tap(nextBtn);
          await tester.pump();
        }

        await tester.pump(const Duration(milliseconds: 600));
      });

      expect(recorder.finishCalls, isEmpty);
      expect(recorder.markedLessons, isEmpty);
    });

    testWidgets(
        'rapid double finish does not double-call finishWorkout while async finish is in flight',
        (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final exId = catalog.exercises.keys.first;
      final lesson = WorkoutLesson(
        id: 'test_double_finish',
        title: 'Double Finish Test',
        subtitle: '',
        workoutType: 'Силовая',
        xpReward: 20,
        steps: [
          LessonStep(exerciseId: exId, workSeconds: 30, restSeconds: 0),
        ],
      );

      final gate = Completer<void>();
      final recorder = _RecordingStreakNotifier()..finishGate = gate;
      var currentTime = DateTime(2026, 12, 16, 12, 0);

      await withClock(Clock(() => currentTime), () async {
        await tester.pumpWidget(
          buildPlayer(
            lesson: lesson,
            createNotifier: () => recorder,
          ),
        );
        await tester.pump();

        // Advance >= 10s so the anti-cheat gate accepts the completion.
        currentTime = currentTime.add(const Duration(seconds: 15));

        final nextBtn = find.text('Далее');
        await tester.ensureVisible(nextBtn);

        // Tap twice rapidly before the in-flight finishWorkout future completes.
        await tester.tap(nextBtn);
        await tester.pump();
        await tester.tap(nextBtn);
        await tester.pump();

        expect(recorder.finishCalls, hasLength(1));

        gate.complete();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));

        expect(recorder.finishCalls, hasLength(1));
      });
    });
  });
}
