import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fitstreak/logic/streak_logic.dart';
import 'package:fitstreak/widgets/exercise_visual.dart';

void main() {
  group('Умные напоминания (nextReminderDate)', () {
    test('если время ещё не наступило и skipToday=false — ставит на сегодня', () {
      final now = DateTime(2026, 12, 6, 10, 0);
      final target = nextReminderDate(now, 19, 30);
      expect(target, DateTime(2026, 12, 6, 19, 30));
    });

    test('если время уже прошло — переносит на завтра', () {
      final now = DateTime(2026, 12, 6, 20, 0);
      final target = nextReminderDate(now, 19, 30);
      expect(target, DateTime(2026, 12, 7, 19, 30));
    });

    test('если тренировка сегодня сделана (skipToday=true) — переносит на завтра', () {
      final now = DateTime(2026, 12, 6, 10, 0);
      final target = nextReminderDate(now, 19, 30, skipToday: true);
      expect(target, DateTime(2026, 12, 7, 19, 30));
    });

    test('корректно переходит через конец месяца и года', () {
      final now = DateTime(2026, 12, 31, 15, 0);
      final target = nextReminderDate(now, 19, 0, skipToday: true);
      expect(target, DateTime(2027, 1, 1, 19, 0));
    });
  });

  group('ExerciseVisual', () {
    testWidgets('отображает иконку упражнения в статичном и активном режиме',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ExerciseVisual(
              exerciseId: 'squat',
              accentColor: Colors.orange,
              isAnimating: false,
            ),
          ),
        ),
      );
      expect(find.byIcon(Icons.accessibility_new), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ExerciseVisual(
              exerciseId: 'cardio',
              accentColor: Colors.orange,
              isAnimating: true,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byIcon(Icons.directions_run), findsOneWidget);
    });
  });
}
