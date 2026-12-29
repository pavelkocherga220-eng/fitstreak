import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/logic/notification_plan.dart';
import 'package:fitstreak/models/app_theme.dart';
import 'package:fitstreak/models/course.dart';
import 'package:fitstreak/models/custom_interval.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/course_provider.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/providers/theme_provider.dart';
import 'package:fitstreak/screens/course_detail_screen.dart';
import 'package:fitstreak/screens/disclaimer_screen.dart';
import 'package:fitstreak/screens/home_screen.dart';
import 'package:fitstreak/screens/lesson_preview_screen.dart';
import 'package:fitstreak/screens/path_screen.dart';
import 'package:fitstreak/screens/paywall_screen.dart';
import 'package:fitstreak/screens/profile_screen.dart';
import 'package:fitstreak/services/storage_service.dart';

import 'helpers/in_memory_secure_key_store.dart';
import 'package:fitstreak/services/subscription_service.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:fitstreak/widgets/widget_ui.dart';

class _TestStreakNotifier extends StreakNotifier {
  final StreakState _initial;
  _TestStreakNotifier(this._initial);

  @override
  StreakState build() => _initial;

  @override
  Future<void> saveAll({bool cloud = true}) async {}
}

class _TestSubscriptionNotifier extends SubscriptionNotifier {
  final SubscriptionState _initial;
  _TestSubscriptionNotifier(this._initial);

  @override
  SubscriptionState build() => _initial;

  @override
  Future<void> init() async {}
}

class _TestThemeModeNotifier extends ThemeModeNotifier {
  @override
  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
  }
}

Widget _wrapApp(
  Widget home, {
  Key? scopeKey,
  StreakState state = const StreakState(),
  SubscriptionState subState = const SubscriptionState(isPro: false),
  CourseCatalog? catalog,
  Locale locale = const Locale('ru'),
  double textScale = 1.0,
}) {
  return ProviderScope(
    key: scopeKey,
    overrides: [
      storeConfigProvider.overrideWithValue(
        const StoreConfig(channel: 'google_play', billingEnabled: true),
      ),
      streakProvider.overrideWith(() => _TestStreakNotifier(state)),
      subscriptionProvider.overrideWith(
        () => _TestSubscriptionNotifier(subState),
      ),
      themeModeProvider.overrideWith((_) => _TestThemeModeNotifier()),
      if (catalog != null)
        courseCatalogProvider.overrideWith((ref) async => catalog),
    ],
    child: MaterialApp(
      locale: locale,
      supportedLocales: const [Locale('ru'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.dark(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    ),
  );
}

void main() {
  late Directory hiveDir;
  late CourseCatalog fullCatalog;

  setUpAll(() async {
    hiveDir = await Directory.systemTemp.createTemp('fitstreak_flagship_');
    Hive.init(hiveDir.path);
    StorageService.setInstanceForTesting(
      StorageService(keyStore: InMemorySecureKeyStore(), retryDelay: Duration.zero),
    );
    await StorageService.open();
    final raw = File('assets/data/courses_ru.json').readAsStringSync();
    fullCatalog = CourseCatalog.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  });

  setUp(() async {
    await Hive.box<dynamic>(StorageService.secureBoxName).clear();
  });

  tearDownAll(() async {
    StorageService.resetInstanceForTesting();
    await Hive.close();
    if (hiveDir.existsSync()) {
      hiveDir.deleteSync(recursive: true);
    }
  });

  group('1. NotificationPlan (Duolingo-style evening streak rescue)', () {
    test('schedules daily reminders plus ONE fixed-ID 700 rescue at 21:00', () {
      final now = DateTime(2026, 12, 16, 14, 0);
      final plan = buildNotificationPlan(
        now: now,
        dailyTimes: const [TimeOfDay(hour: 19, minute: 30)],
        skipToday: false,
        isEn: false,
        streakCount: 5,
        enableEveningRescue: true,
      );

      final rescues = plan.where((n) => n.isRescue).toList();
      expect(rescues.length, 1);
      expect(rescues.single.id, kStreakRescueNotificationId);
      expect(rescues.single.id, 700);
      expect(rescues.single.repeatsDaily, isFalse);
      expect(rescues.single.scheduledAt, DateTime(2026, 12, 16, 21, 0));
      expect(rescues.single.title, contains('5'));

      final daily = plan.where((n) => !n.isRescue).toList();
      expect(daily.length, 1);
      expect(daily.single.id, 0);
      expect(daily.single.repeatsDaily, isTrue);
      expect(daily.single.scheduledAt, DateTime(2026, 12, 16, 19, 30));
    });

    test('switches rescue to 22:30 when opened after 21:00 without workout', () {
      final now = DateTime(2026, 12, 16, 21, 15);
      final plan = buildNotificationPlan(
        now: now,
        dailyTimes: const [TimeOfDay(hour: 19, minute: 0)],
        skipToday: false,
        isEn: true,
        streakCount: 0,
        enableEveningRescue: true,
      );

      final rescue = plan.singleWhere((n) => n.isRescue);
      expect(rescue.scheduledAt, DateTime(2026, 12, 16, 22, 30));
      expect(rescue.title, contains('Start your streak'));
    });

    test('shifts rescue to tomorrow 21:00 when skipToday=true or after 22:30', () {
      final skippedPlan = buildNotificationPlan(
        now: DateTime(2026, 12, 16, 18, 0),
        dailyTimes: const [],
        skipToday: true,
        isEn: false,
        streakCount: 3,
        enableEveningRescue: true,
      );
      expect(
        skippedPlan.singleWhere((n) => n.isRescue).scheduledAt,
        DateTime(2026, 12, 17, 21, 0),
      );

      final latePlan = buildNotificationPlan(
        now: DateTime(2026, 12, 16, 22, 35),
        dailyTimes: const [],
        skipToday: false,
        isEn: false,
        streakCount: 3,
        enableEveningRescue: true,
      );
      expect(
        latePlan.singleWhere((n) => n.isRescue).scheduledAt,
        DateTime(2026, 12, 17, 21, 0),
      );
    });

    test('omits rescue item when enableEveningRescue is false', () {
      final plan = buildNotificationPlan(
        now: DateTime(2026, 12, 16, 12, 0),
        dailyTimes: const [TimeOfDay(hour: 9, minute: 0)],
        skipToday: false,
        isEn: false,
        streakCount: 2,
        enableEveningRescue: false,
      );
      expect(plan.where((n) => n.isRescue), isEmpty);
      expect(plan.length, 1);
    });
  });

  group('2. StreakState & CourseProgressHelper', () {
    test('StreakState preserves streakRescueNotificationsEnabled with legacy fallback true', () {
      const defaults = StreakState();
      expect(defaults.streakRescueNotificationsEnabled, isTrue);

      final jsonFalse = defaults
          .copyWith(streakRescueNotificationsEnabled: false)
          .toJson();
      expect(jsonFalse['streak_rescue_notifications'], isFalse);
      final restoredFalse = StreakState.fromJson(jsonFalse);
      expect(restoredFalse.streakRescueNotificationsEnabled, isFalse);

      final legacy = Map<String, dynamic>.from(jsonFalse)
        ..remove('streak_rescue_notifications');
      expect(
        StreakState.fromJson(legacy).streakRescueNotificationsEnabled,
        isTrue,
      );
    });

    test('All 10 courses are categorized and Pro courses unlock Day 1 free', () {
      expect(fullCatalog.courses.length, 10);
      final proCourse = fullCatalog.courses.firstWhere((c) => c.isPro);

      expect(
        CourseProgressHelper.requiresProForLesson(
          course: proCourse,
          index: 0,
          isPro: false,
        ),
        isFalse,
      );
      expect(
        CourseProgressHelper.canStartLesson(
          course: proCourse,
          index: 0,
          completedLessonIds: const {},
          isPro: false,
        ),
        isTrue,
      );
      expect(
        CourseProgressHelper.requiresProForLesson(
          course: proCourse,
          index: 1,
          isPro: false,
        ),
        isTrue,
      );
      expect(
        CourseProgressHelper.requiresProForLesson(
          course: proCourse,
          index: 1,
          isPro: true,
        ),
        isFalse,
      );

      for (final course in fullCatalog.courses) {
        expect(CourseProgressHelper.courseCategory(course), isNotEmpty);
      }
    });
  });

  group('3. UI & Accessibility Regression Checks', () {
    testWidgets('Timer dial never wraps 02:25 or overflows at 1.3x font scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const themes = [
        AppThemeData(
          name: 'Dark',
          primary: AppColors.primary,
          secondary: AppColors.success,
          background: AppColors.darkBg,
        ),
      ];

      await tester.pumpWidget(
        _wrapApp(
          StreakHomeScreen(
            currentTheme: themes.first,
            themes: themes,
            selectedThemeIndex: 0,
            onThemeChanged: (_) {},
          ),
          state: const StreakState(
            customCircuit: [
              CustomInterval(name: 'Упр 1', workSeconds: 30, restSeconds: 15),
              CustomInterval(name: 'Упр 2', workSeconds: 45, restSeconds: 15),
              CustomInterval(name: 'Упр 3', workSeconds: 40, restSeconds: 0),
            ],
            customLaps: 1,
          ),
          textScale: 1.3,
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('ГОТОВ'), findsOneWidget);
      expect(find.text('Свободная тренировка · секундомер'), findsOneWidget);
      expect(find.textContaining('СВОБОДНАЯ ТРЕНИ'), findsNothing);

      // Switch to Intervals -> verifies 05:45 & opens Custom Circuit (default 02:25)
      await tester.tap(find.text('Интервалы'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('05:45'), findsOneWidget);
      expect(find.text('8 раундов · 30с / 15с'), findsOneWidget);

      await tester.tap(find.text('Настроить интервалы'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Свои раунды'));
      await tester.pump();
      Navigator.of(tester.element(find.text('Свои раунды'))).pop();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('02:25'), findsOneWidget);
      expect(find.text('3 упражнения · 1 круг'), findsOneWidget);

      final timeTextWidget = tester.widget<Text>(find.text('02:25'));
      expect(timeTextWidget.maxLines, 1);
      expect(timeTextWidget.softWrap, isFalse);
    });

    testWidgets('ProfileScreen shows Базовый when !isPro (never PRO+) and rescue settings', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrapApp(
          ProfileScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
            onExport: () {},
            onImport: () {},
            onTheme: () {},
          ),
          scopeKey: const ValueKey('free_profile'),
          subState: const SubscriptionState(
            isPro: false,
            isConfigured: true,
            yearlyPrice: '1 690 ₽ / год',
            yearlyAmount: 1690,
            monthlyPrice: '299 ₽ / мес',
            monthlyAmount: 299,
            lifetimePrice: '3 490 ₽',
            lifetimeAmount: 3490,
            currencyCode: 'RUB',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Базовый'), findsOneWidget);
      expect(find.text('PRO+'), findsNothing);

      await tester.scrollUntilVisible(
        find.text('Вечернее спасение стрика'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Вечернее спасение стрика'), findsOneWidget);
      expect(find.text('Проверить уведомление'), findsOneWidget);

      // Verify paid state displays PRO
      await tester.pumpWidget(
        _wrapApp(
          ProfileScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
            onExport: () {},
            onImport: () {},
            onTheme: () {},
          ),
          scopeKey: const ValueKey('pro_profile'),
          subState: const SubscriptionState(isPro: true),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('PRO'), findsOneWidget);
    });

    testWidgets('DisclaimerScreen hugs bullets cleanly inside scrollable wrapper', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrapApp(
          DisclaimerScreen(
            primaryColor: AppColors.primary,
            onAccepted: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(SingleChildScrollView), findsOneWidget);
      expect(find.text('Принять и продолжить'), findsOneWidget);
    });

    testWidgets('FitStreakWidgetUI renders cleanly without overflow', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrapApp(
          Scaffold(
            body: FittedBox(
              fit: BoxFit.contain,
              child: FitStreakWidgetUI(
                state: StreakState(
                  streakCount: 4,
                  lastCompletionDate: null,
                ),
                primaryColor: AppColors.primary,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('стрик'), findsAtLeastNWidgets(1));
    });
  });

  group('4. Course Showcase -> CourseDetail -> Locked LessonPreview -> Paywall Funnel', () {
    testWidgets('filters courses, inspects Pro Day 2 exercise list, and reaches Paywall gym anchor', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrapApp(
          const PathScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
          ),
          catalog: fullCatalog,
          subState: const SubscriptionState(
            isPro: false,
            isConfigured: true,
            yearlyPrice: '1 690 ₽ / год',
            yearlyAmount: 1690,
            monthlyPrice: '299 ₽ / мес',
            monthlyAmount: 299,
            lifetimePrice: '3 490 ₽',
            lifetimeAmount: 3490,
            currencyCode: 'RUB',
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Все'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Программы тренировок'), findsOneWidget);
      expect(find.text('Все'), findsOneWidget);

      final chipScroll = find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.right,
      );
      await tester.scrollUntilVisible(
        find.text('Верх и пресс'),
        120,
        scrollable: chipScroll,
      );
      await tester.drag(chipScroll, const Offset(-100, 0));
      await tester.pumpAndSettle();
      expect(find.text('Верх и пресс'), findsOneWidget);

      // Filter to Upper & Core -> opens a Pro course ("upper_body")
      await tester.tap(find.text('Верх и пресс'));
      await tester.pumpAndSettle();

      final upperCourse = fullCatalog.courses.firstWhere(
        (c) => c.id == 'upper_body',
      );
      await tester.scrollUntilVisible(
        find.text(upperCourse.title),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text(upperCourse.title));
      await tester.pumpAndSettle();

      expect(find.byType(CourseDetailScreen), findsOneWidget);
      expect(find.text('День 1 бесплатно'), findsOneWidget);
      expect(find.text('Обзор'), findsAtLeastNWidgets(1));

      // Open Day 2 of Pro course -> allowed to browse full exercise list!
      final day2 = upperCourse.lessons[1];
      await tester.scrollUntilVisible(
        find.text(day2.title),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text(day2.title));
      await tester.pumpAndSettle();

      expect(find.byType(LessonPreviewScreen), findsOneWidget);
      expect(find.text('Открыть с Pro · 7 дн. бесплатно'), findsOneWidget);

      // Tap unlock CTA -> opens PaywallScreen with gym comparison value anchor
      await tester.tap(find.text('Открыть с Pro · 7 дн. бесплатно'));
      await tester.pumpAndSettle();

      expect(find.byType(PaywallScreen), findsOneWidget);
      expect(find.textContaining('141 ₽/мес по годовому плану'), findsOneWidget);
    });
  });
}
