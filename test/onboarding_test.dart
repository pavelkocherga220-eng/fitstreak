import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/user_profile.dart';
import 'package:fitstreak/screens/onboarding_screen.dart';

void main() {
  group('UserProfile', () {
    test('рекомендует правильный курс по цели', () {
      expect(const UserProfile(goal: 'habit').recommendedCourseId, 'starter_habit');
      expect(const UserProfile(goal: 'morning').recommendedCourseId, 'morning_charge');
      expect(const UserProfile(goal: 'back').recommendedCourseId, 'healthy_back');
      expect(const UserProfile(goal: 'cardio').recommendedCourseId, 'quiet_cardio');
      expect(const UserProfile(goal: 'unknown').recommendedCourseId, 'starter_habit');
    });

    test('переживает toJson/fromJson внутри StreakState', () {
      final profile = const UserProfile(
        goal: 'back',
        level: 'beginner',
        limitations: {'knees', 'back'},
        dailyMinutes: 10,
        onboardingCompleted: true,
      );
      final state = const StreakState().copyWith(userProfile: profile);
      final restored = StreakState.fromJson(state.toJson());
      expect(restored.userProfile.goal, 'back');
      expect(restored.userProfile.level, 'beginner');
      expect(restored.userProfile.limitations, {'knees', 'back'});
      expect(restored.userProfile.dailyMinutes, 10);
      expect(restored.userProfile.onboardingCompleted, isTrue);
    });

    test('старые сохранения без user_profile получают дефолтный профиль', () {
      final json = const StreakState().toJson()..remove('user_profile');
      final restored = StreakState.fromJson(json);
      expect(restored.userProfile.goal, 'habit');
      expect(restored.userProfile.onboardingCompleted, isFalse);
    });
  });

  group('OnboardingScreen', () {
    testWidgets('прохождение 5 шагов сохраняет профиль и запускает вводную тренировку',
        (tester) async {
      UserProfile? savedProfile;
      TimeOfDay? savedTime;
      bool? startedIntro;

      await tester.pumpWidget(
        MaterialApp(
          home: OnboardingScreen(
            primaryColor: Colors.orange,
            onCompleted: ({
              required profile,
              required reminderTime,
              required startIntroWorkout,
            }) {
              savedProfile = profile;
              savedTime = reminderTime;
              startedIntro = startIntroWorkout;
            },
          ),
        ),
      );

      // Шаг 1: выбираем «Утренняя зарядка»
      await tester.tap(find.text('Утренняя зарядка'));
      await tester.pump();
      await tester.tap(find.text('Далее'));
      await tester.pumpAndSettle();

      // Шаг 2: уровень
      await tester.tap(find.text('Иногда занимаюсь'));
      await tester.pump();
      await tester.tap(find.text('Далее'));
      await tester.pumpAndSettle();

      // Шаг 3: ограничения
      await tester.tap(find.text('Беречь колени'));
      await tester.pump();
      await tester.tap(find.text('Далее'));
      await tester.pumpAndSettle();

      // Шаг 4: длительность
      await tester.tap(find.text('10 мин'));
      await tester.pump();
      await tester.tap(find.text('Далее'));
      await tester.pumpAndSettle();

      // Шаг 5: запускаем вводную 2-минутку
      await tester.tap(find.text('Пройти вводную 2-минутку сейчас'));
      await tester.pump();

      expect(savedProfile, isNotNull);
      expect(savedProfile!.goal, 'morning');
      expect(savedProfile!.level, 'beginner');
      expect(savedProfile!.limitations, {'knees'});
      expect(savedProfile!.dailyMinutes, 10);
      expect(savedProfile!.onboardingCompleted, isTrue);
      expect(savedProfile!.recommendedCourseId, 'morning_charge');
      expect(savedTime, const TimeOfDay(hour: 19, minute: 30));
      expect(startedIntro, isTrue);
    });
  });
}
