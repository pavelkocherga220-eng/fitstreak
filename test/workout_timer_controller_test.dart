import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitstreak/logic/workout_timer_controller.dart';

void main() {
  group('WorkoutTimerController', () {
    test('initializes with zeroed timing and step counters', () {
      final controller = WorkoutTimerController(totalWorkSteps: 6);

      expect(controller.totalWorkSteps, 6);
      expect(controller.isRunning, isFalse);
      expect(controller.isPaused, isFalse);
      expect(controller.accumulatedWorkMs, 0);
      expect(controller.elapsedSeconds, 0);
      expect(controller.completedWorkSteps, 0);
      expect(controller.skippedWorkSteps, 0);
      expect(controller.skippedAnyStep, isFalse);
    });

    test('tracks active time and excludes paused duration using withClock', () {
      final controller = WorkoutTimerController(totalWorkSteps: 4);
      final t0 = DateTime.utc(2026, 12, 16, 9, 0, 0);

      withClock(Clock.fixed(t0), () {
        controller.start();
        expect(controller.isRunning, isTrue);
        expect(controller.isPaused, isFalse);
        expect(controller.elapsedSeconds, 0);
      });

      // +7 seconds active
      withClock(Clock.fixed(t0.add(const Duration(seconds: 7))), () {
        expect(controller.elapsedSeconds, 7);
        controller.pause();
        expect(controller.isRunning, isTrue);
        expect(controller.isPaused, isTrue);
        expect(controller.accumulatedWorkMs, 7000);
        expect(controller.elapsedSeconds, 7);
      });

      // +30 seconds while paused must NOT count
      withClock(Clock.fixed(t0.add(const Duration(seconds: 37))), () {
        expect(controller.accumulatedWorkMs, 7000);
        expect(controller.elapsedSeconds, 7);
        controller.resume();
        expect(controller.isRunning, isTrue);
        expect(controller.isPaused, isFalse);
      });

      // +5.5 seconds active after resume -> total 12500 ms -> 12 seconds
      withClock(
        Clock.fixed(t0.add(const Duration(seconds: 42, milliseconds: 500))),
        () {
          expect(controller.elapsedSeconds, 12);
          final finalSeconds = controller.finish();
          expect(finalSeconds, 12);
          expect(controller.accumulatedWorkMs, 12500);
          expect(controller.isRunning, isFalse);
          expect(controller.isPaused, isFalse);
        },
      );

      // Time passing after finish() does not increase elapsedSeconds
      withClock(Clock.fixed(t0.add(const Duration(minutes: 5))), () {
        expect(controller.elapsedSeconds, 12);
      });
    });

    test('ignores invalid state transitions and notifies listeners properly', () {
      final controller = WorkoutTimerController(totalWorkSteps: 2);
      var notifications = 0;
      controller.addListener(() => notifications++);

      // pause/resume/finish before start are no-ops
      controller.pause();
      controller.resume();
      expect(controller.finish(), 0);
      expect(notifications, 0);

      final t0 = DateTime.utc(2026, 12, 16, 10, 0, 0);
      withClock(Clock.fixed(t0), () {
        controller.start();
        expect(notifications, 1);

        // duplicate start is a no-op
        controller.start();
        expect(notifications, 1);
      });

      withClock(Clock.fixed(t0.add(const Duration(seconds: 4))), () {
        controller.pause();
        expect(notifications, 2);

        // duplicate pause is a no-op
        controller.pause();
        expect(notifications, 2);
      });

      withClock(Clock.fixed(t0.add(const Duration(seconds: 10))), () {
        controller.resume();
        expect(notifications, 3);

        // duplicate resume is a no-op
        controller.resume();
        expect(notifications, 3);
      });

      withClock(Clock.fixed(t0.add(const Duration(seconds: 12))), () {
        expect(controller.finish(), 6);
        expect(notifications, 4);

        // duplicate finish is a no-op
        expect(controller.finish(), 6);
        expect(notifications, 4);
      });
    });

    test('finish while paused keeps accumulatedWorkMs without adding pause duration', () {
      final controller = WorkoutTimerController(totalWorkSteps: 2);
      final t0 = DateTime.utc(2026, 12, 16, 11, 0, 0);

      withClock(Clock.fixed(t0), controller.start);
      withClock(Clock.fixed(t0.add(const Duration(seconds: 15))), controller.pause);
      withClock(Clock.fixed(t0.add(const Duration(seconds: 45))), () {
        expect(controller.finish(), 15);
        expect(controller.accumulatedWorkMs, 15000);
        expect(controller.isRunning, isFalse);
        expect(controller.isPaused, isFalse);
      });
    });

    test('tracks completed and skipped work steps', () {
      final controller = WorkoutTimerController(totalWorkSteps: 4);

      controller.markWorkStepCompleted();
      controller.markWorkStepCompleted();
      expect(controller.completedWorkSteps, 2);
      expect(controller.skippedWorkSteps, 0);
      expect(controller.skippedAnyStep, isFalse);

      controller.markWorkStepSkipped();
      expect(controller.skippedWorkSteps, 1);
      expect(controller.skippedAnyStep, isTrue);
    });

    group('isValidCompletion (Stage 1 anti-cheat)', () {
      test('returns false when completedAll is false', () {
        final controller = WorkoutTimerController(totalWorkSteps: 4);
        final t0 = DateTime.utc(2026, 12, 16, 12, 0, 0);

        withClock(Clock.fixed(t0), controller.start);
        withClock(Clock.fixed(t0.add(const Duration(seconds: 60))), controller.finish);

        expect(controller.isValidCompletion(completedAll: false), isFalse);
      });

      test('allows short completion when no step was skipped', () {
        final controller = WorkoutTimerController(totalWorkSteps: 4);
        final t0 = DateTime.utc(2026, 12, 16, 12, 0, 0);

        withClock(Clock.fixed(t0), controller.start);
        for (var i = 0; i < 4; i++) {
          controller.markWorkStepCompleted();
        }
        withClock(Clock.fixed(t0.add(const Duration(seconds: 3))), controller.finish);

        expect(controller.isValidCompletion(completedAll: true), isTrue);
      });

      test('rejects completion with skipped step if elapsedSeconds < minSecondsIfSkipped', () {
        final controller = WorkoutTimerController(totalWorkSteps: 4);
        final t0 = DateTime.utc(2026, 12, 16, 12, 0, 0);

        withClock(Clock.fixed(t0), controller.start);
        controller.markWorkStepSkipped();
        withClock(Clock.fixed(t0.add(const Duration(seconds: 9))), () {
          expect(controller.isValidCompletion(completedAll: true), isFalse);
        });

        withClock(Clock.fixed(t0.add(const Duration(seconds: 10))), () {
          expect(controller.isValidCompletion(completedAll: true), isTrue);
          expect(
            controller.isValidCompletion(
              completedAll: true,
              minSecondsIfSkipped: 15,
            ),
            isFalse,
          );
        });
      });

      test('allows up to 50% skipped steps and rejects strict majority', () {
        final t0 = DateTime.utc(2026, 12, 16, 12, 0, 0);

        // Even step count: 2/4 allowed, 3/4 rejected
        final evenController = WorkoutTimerController(totalWorkSteps: 4);
        withClock(Clock.fixed(t0), evenController.start);
        evenController.markWorkStepSkipped();
        evenController.markWorkStepSkipped();
        withClock(Clock.fixed(t0.add(const Duration(seconds: 20))), () {
          expect(evenController.isValidCompletion(completedAll: true), isTrue);
          evenController.markWorkStepSkipped();
          expect(evenController.isValidCompletion(completedAll: true), isFalse);
        });

        // Odd step count: 2/5 allowed, 3/5 rejected
        final oddController = WorkoutTimerController(totalWorkSteps: 5);
        withClock(Clock.fixed(t0), oddController.start);
        oddController.markWorkStepSkipped();
        oddController.markWorkStepSkipped();
        withClock(Clock.fixed(t0.add(const Duration(seconds: 20))), () {
          expect(oddController.isValidCompletion(completedAll: true), isTrue);
          oddController.markWorkStepSkipped();
          expect(oddController.isValidCompletion(completedAll: true), isFalse);
        });
      });
    });
  });
}
