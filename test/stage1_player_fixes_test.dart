import 'dart:async';
import 'dart:convert';
import 'dart:io';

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
        'skip-spamming uses actual elapsed seconds and does not grant estimatedSeconds XP or lesson completion',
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

      late _RecordingStreakNotifier recorder;

      await tester.pumpWidget(
        buildPlayer(
          lesson: lesson,
          createNotifier: () => recorder = _RecordingStreakNotifier(),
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

      // Drain any pending 500ms voice delay timers before assertions/teardown.
      await tester.pump(const Duration(milliseconds: 600));

      expect(recorder.finishCalls, hasLength(1));
      final call = recorder.finishCalls.single;
      expect(call.seconds, lessThan(10));
      expect(call.seconds, lessThan(lesson.estimatedSeconds));
      expect(call.isLesson, isFalse);
      expect(call.skippedAnyStep, isTrue);
      expect(recorder.markedLessons, isEmpty);

      // Base XP for < 60s is +10 XP (not +60 XP for 300s).
      expect(find.text('+10 XP'), findsOneWidget);
      expect(find.text('+60 XP'), findsNothing);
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
      late _RecordingStreakNotifier recorder;

      await tester.pumpWidget(
        buildPlayer(
          lesson: lesson,
          createNotifier: () =>
              recorder = _RecordingStreakNotifier()..finishGate = gate,
        ),
      );
      await tester.pump();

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
}
