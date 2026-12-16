import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitstreak/logic/notification_plan.dart';
import 'package:fitstreak/screens/onboarding_screen.dart';
import 'package:fitstreak/screens/paywall_screen.dart';
import 'package:fitstreak/services/deep_link_service.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:fitstreak/widgets/victory_story_card.dart';

Widget _wrapApp({
  required Widget home,
  Locale locale = const Locale('ru'),
  ThemeData? theme,
}) {
  return ProviderScope(
    child: MaterialApp(
      locale: locale,
      supportedLocales: const [Locale('ru'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: theme ?? AppTheme.dark(),
      home: home,
    ),
  );
}

void main() {
  setUp(() {
    DeepLinkService.resetForTest();
  });

  group('Stage 2 NotificationPlan & Trial Reminder', () {
    test('включает ровно 2 мягких Win-back пуша при enableWinBack: true и заполняет payload', () {
      final now = DateTime(2026, 12, 16, 14, 0);
      final plan = buildNotificationPlan(
        now: now,
        dailyTimes: const [TimeOfDay(hour: 9, minute: 30)],
        skipToday: false,
        isEn: false,
        streakCount: 4,
        enableEveningRescue: true,
        enableWinBack: true,
      );

      final daily = plan.where((n) => n.id == 0).single;
      expect(daily.payload, kPayloadDailyLesson);

      final rescue = plan.where((n) => n.id == kStreakRescueNotificationId).single;
      expect(rescue.payload, kPayloadRescue2Min);

      final day3 = plan.where((n) => n.id == kWinBackDay3NotificationId).toList();
      final day7 = plan.where((n) => n.id == kWinBackDay7NotificationId).toList();
      expect(day3.length, 1);
      expect(day7.length, 1);
      expect(day3.single.scheduledAt, DateTime(2026, 12, 19, 19, 0));
      expect(day7.single.scheduledAt, DateTime(2026, 12, 23, 19, 0));
      expect(day3.single.payload, kPayloadWinBack);
      expect(day7.single.payload, kPayloadWinBack);
      expect(day3.single.repeatsDaily, isFalse);
      expect(day7.single.repeatsDaily, isFalse);
    });

    test('buildTrialReminderNotification планирует напоминание на День 5 триала (id = 710)', () {
      final now = DateTime(2026, 12, 16, 10, 0);
      final ruReminder = buildTrialReminderNotification(
        now: now,
        isEn: false,
        trialDays: 7,
      );
      expect(ruReminder.id, kTrialReminderNotificationId);
      expect(ruReminder.id, 710);
      expect(ruReminder.scheduledAt, DateTime(2026, 12, 21, 11, 0));
      expect(ruReminder.payload, kPayloadTrialReminder);
      expect(ruReminder.title, contains('пробном периоде'));
      expect(ruReminder.body, contains('Через 2 дня'));

      final enReminder = buildTrialReminderNotification(
        now: now,
        isEn: true,
        trialDays: 7,
      );
      expect(enReminder.title, contains('trial'));
      expect(enReminder.body, contains('in 2 days'));
      expect(enReminder.body.contains('₽'), isFalse);
    });
  });

  group('Stage 2 DeepLinkService', () {
    test('буферизует payload холодного старта до consumePending и транслирует в stream', () async {
      DeepLinkService.emit(kPayloadRescue2Min);
      expect(DeepLinkService.consumePending(), kPayloadRescue2Min);
      expect(DeepLinkService.consumePending(), isNull);

      final received = <String>[];
      final sub = DeepLinkService.stream.listen(received.add);
      addTearDown(sub.cancel);

      DeepLinkService.emit(kPayloadWinBack);
      await Future<void>.delayed(Duration.zero);
      expect(received, [kPayloadWinBack]);
    });
  });

  group('Stage 2 PaywallScreen contextual triggers & Trial Timeline', () {
    testWidgets('показывает 7-дневный таймлайн только для годового плана и скрывает при смене тарифа', (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrapApp(
          home: const PaywallScreen(
            primaryColor: AppColors.primary,
            trigger: PaywallTrigger.lockedCourseDay,
            courseTitle: 'Здоровая спина',
          ),
        ),
      );

      expect(find.text('Открой курс «Здоровая спина»'), findsOneWidget);
      expect(find.text('Сегодня'), findsOneWidget);
      expect(find.text('0 ₽'), findsOneWidget);
      expect(find.text('День 5'), findsOneWidget);
      expect(find.text('Напомним'), findsOneWidget);
      expect(find.text('День 7'), findsOneWidget);

      await tester.tap(find.text('Месячный план'));
      await tester.pump();
      expect(find.text('Напомним'), findsNothing);

      await tester.tap(find.text('Навсегда'));
      await tester.pump();
      expect(find.text('Напомним'), findsNothing);
      expect(find.text('Открыть навсегда'), findsOneWidget);
    });

    testWidgets('EN PaywallScreen с пост-урок триггером не содержит символ ₽', (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrapApp(
          locale: const Locale('en'),
          theme: AppTheme.light(),
          home: const PaywallScreen(
            primaryColor: AppColors.primary,
            trigger: PaywallTrigger.postProDay1,
            courseTitle: 'Calisthenics Pro',
          ),
        ),
      );

      expect(find.text('Day 1 of “Calisthenics Pro” complete!'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('\$0'), findsOneWidget);
      expect(find.text('Day 5'), findsOneWidget);
      expect(find.text('Reminder'), findsOneWidget);
      expect(find.textContaining('₽'), findsNothing);
    });
  });

  group('Stage 2 Onboarding План готов & VictoryScreenBody Pro upsell', () {
    testWidgets('Step 4 онбординга отображает карточку «Твой персональный план готов» и День 1 бесплатно', (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrapApp(
          home: OnboardingScreen(
            primaryColor: AppColors.primary,
            onCompleted: ({
              required profile,
              required reminderTime,
              required startIntroWorkout,
            }) {},
          ),
        ),
      );

      for (var i = 0; i < 3; i++) {
        await tester.tap(find.text('Продолжить'));
        await tester.pumpAndSettle();
      }

      expect(find.text('Твой персональный план готов'), findsOneWidget);
      expect(find.text('День 1 бесплатно'), findsOneWidget);
      expect(find.textContaining('С нуля до привычки'), findsOneWidget);
    });

    testWidgets('VictoryScreenBody показывает карточку Pro-апселла Дня 1 и веху стрика', (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var upsellTapped = false;

      await tester.pumpWidget(
        _wrapApp(
          home: VictoryScreenBody(
            streakCount: 7,
            isWeeklyStreak: false,
            title: 'День 1',
            subtitle: 'Калистеника Pro · Выполнено',
            durationValue: '10 мин',
            xpValue: '+50 XP',
            thirdValue: '5 упр.',
            thirdLabel: 'Выполнено',
            proUpsellCourseTitle: 'Калистеника Pro',
            proUpsellRemainingDays: 13,
            onOpenProUpsell: () => upsellTapped = true,
            onDone: (_, _) {},
          ),
        ),
      );

      expect(find.text('День 1 в «Калистеника Pro» пройден!'), findsOneWidget);
      expect(
        find.text('Открой остальные 13 дн. курса · 7 дней бесплатно'),
        findsOneWidget,
      );
      expect(
        find.text('Веха: 7 дн. подряд — сохрани в сторис!'),
        findsOneWidget,
      );

      await tester.tap(find.text('День 1 в «Калистеника Pro» пройден!'));
      await tester.pump();
      expect(upsellTapped, isTrue);
    });
  });
}
