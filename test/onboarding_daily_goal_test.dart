import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitstreak/logic/goal_logic.dart';
import 'package:fitstreak/models/goal_config.dart';
import 'package:fitstreak/models/user_profile.dart';
import 'package:fitstreak/screens/onboarding_screen.dart';
import 'package:fitstreak/theme/app_theme.dart';

void main() {
  group('Онбординг: строгое разделение Daily vs Weekly', () {
    testWidgets('при выборе Daily скрывает тренировки/нед и даёт выбрать цель дней подряд', (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      UserProfile? savedProfile;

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
          home: OnboardingScreen(
            primaryColor: AppColors.primary,
            onCompleted: ({
              required UserProfile profile,
              required TimeOfDay reminderTime,
              required bool startIntroWorkout,
            }) {
              savedProfile = profile;
            },
          ),
        ),
      );

      // Шаг 1 -> Шаг 2 -> Шаг 3
      await tester.tap(find.text('Продолжить'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Продолжить'));
      await tester.pumpAndSettle();

      // По умолчанию выбран понедельный план — виден вопрос про тренировки в неделю
      expect(find.text('Сколько тренировок в неделю?'), findsOneWidget);
      expect(find.text('Ваша первая цель дней подряд'), findsNothing);

      // Переключаемся на «Ежедневный стрик»
      await tester.tap(find.text('Ежедневный стрик'));
      await tester.pumpAndSettle();

      // Упоминания тренировок в неделю исчезли, появились цели дней подряд
      expect(find.text('Сколько тренировок в неделю?'), findsNothing);
      expect(find.text('Ваша первая цель дней подряд'), findsOneWidget);
      expect(find.text('7 дн.'), findsOneWidget);
      expect(find.text('14 дн.'), findsOneWidget);
      expect(find.text('30 дн.'), findsOneWidget);
      expect(find.text('60 дн.'), findsOneWidget);

      // Выбираем цель 30 дней подряд и завершаем онбординг
      await tester.tap(find.text('30 дн.'));
      await tester.pump();
      await tester.tap(find.text('Продолжить'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Начать мой план'));
      await tester.pump();

      expect(savedProfile, isNotNull);
      expect(savedProfile!.streakMode, 'daily');
      expect(savedProfile!.dailyStreakTarget, 30);
    });

    test('activeDailyMilestone показывает выбранную цель и не теряет промежуточные награды', () {
      const cfg = GoalConfig(
        streakMode: StreakMode.daily,
        dailyStreakTarget: 30,
      );

      // На старте (до 3 дней) показываем выбранную пользователем цель 30 дней
      expect(activeDailyMilestone(2, cfg).milestone.days, 30);

      // Когда пользователь дошёл до 3 дней, сначала даём забрать награду за 3 дня
      expect(activeDailyMilestone(3, cfg).milestone.days, 3);
      expect(activeDailyMilestone(3, cfg).canClaim, isTrue);

      // После получения 3 и 7 дней снова ведём к выбранной цели 30 дней
      final after3 = cfg.copyWith(claimedDailyMilestones: {3});
      expect(activeDailyMilestone(7, after3).milestone.days, 7);
      expect(activeDailyMilestone(7, after3).canClaim, isTrue);

      final after7 = cfg.copyWith(claimedDailyMilestones: {3, 7});
      expect(activeDailyMilestone(9, after7).milestone.days, 30);
    });
  });
}