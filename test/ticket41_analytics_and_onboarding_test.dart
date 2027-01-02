import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/workout_session.dart';
import 'package:fitstreak/providers/course_provider.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/analytics_screen.dart';
import 'package:fitstreak/screens/onboarding_screen.dart';
import 'package:fitstreak/screens/paywall_screen.dart';
import 'package:fitstreak/services/pro_cache_service.dart';
import 'package:fitstreak/services/subscription_service.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _StaticStreakNotifier extends StreakNotifier {
  final StreakState _initial;
  _StaticStreakNotifier(this._initial);

  @override
  StreakState build() => _initial;

  @override
  Future<void> get ready async {}

  @override
  Future<void> saveAll({bool cloud = true}) async {}
}

class _StaticSubNotifier extends SubscriptionNotifier {
  final SubscriptionState _initial;
  _StaticSubNotifier(this._initial);

  @override
  SubscriptionState build() => _initial;
}

Widget _wrap({
  required Widget child,
  required StreakState state,
  bool billingEnabled = false,
  bool isPro = false,
  Locale locale = const Locale('ru'),
}) {
  return ProviderScope(
    overrides: [
      streakProvider.overrideWith(() => _StaticStreakNotifier(state)),
      storeConfigProvider.overrideWithValue(
        StoreConfig(channel: 'rustore', billingEnabled: billingEnabled),
      ),
      preloadedProStatusProvider.overrideWithValue(isPro),
      subscriptionProvider.overrideWith(
        () => _StaticSubNotifier(SubscriptionState(isPro: isPro)),
      ),
      courseCatalogProvider.overrideWith((_) => throw UnimplementedError('unused')),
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
      home: child,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Ticket #41 Slice 3: AnalyticsScreen dynamic filters & advancedAnalytics gate', () {
    testWidgets(
      'Dynamic chips include customWorkoutTypes and history types normalized via WorkoutType.tryFromKey',
      (tester) async {
        final now = DateTime.now();
        final state = StreakState(
          customWorkoutTypes: const {'Кроссфит'},
          sessions: [
            WorkoutSession(
              id: 's1',
              date: now,
              type: 'strength',
              title: 'Англ силовая',
              durationSeconds: 300,
            ),
            WorkoutSession(
              id: 's2',
              date: now.subtract(const Duration(minutes: 5)),
              type: 'Силовая',
              title: 'Рус силовая',
              durationSeconds: 300,
            ),
            WorkoutSession(
              id: 's3',
              date: now.subtract(const Duration(minutes: 10)),
              type: 'Бокс',
              title: 'Спарринг',
              durationSeconds: 600,
            ),
          ],
        );

        await tester.pumpWidget(_wrap(child: const AnalyticsScreen(), state: state));
        await tester.pumpAndSettle();

        // Scroll to filter chips section
        final scrollable = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(find.text('История тренировок'), 300, scrollable: scrollable);
        await tester.pumpAndSettle();

        // Both custom type from state AND unique historical type must appear as filter chips
        expect(find.text('Кроссфит'), findsOneWidget);
        expect(find.text('Бокс'), findsWidgets);

        // 'strength' and 'Силовая' must be normalized to a single 'Силовая' chip
        final strengthChip = find.descendant(
          of: find.byType(SingleChildScrollView),
          matching: find.text('Силовая'),
        );
        expect(strengthChip, findsOneWidget);

        // Tap normalized 'Силовая' chip — both 'Англ силовая' and 'Рус силовая' stay visible, 'Спарринг' hidden
        await tester.tap(strengthChip);
        await tester.pumpAndSettle();
        expect(find.text('Англ силовая'), findsOneWidget);
        expect(find.text('Рус силовая'), findsOneWidget);
        expect(find.text('Спарринг'), findsNothing);

        // Tap historical custom chip 'Бокс' — only 'Спарринг' visible
        final boxingChip = find.descendant(
          of: find.byType(SingleChildScrollView),
          matching: find.text('Бокс'),
        );
        await tester.tap(boxingChip);
        await tester.pumpAndSettle();
        expect(find.text('Спарринг'), findsOneWidget);
        expect(find.text('Англ силовая'), findsNothing);
      },
    );

    testWidgets(
      'Workload Balance is open when BILLING_ENABLED=false and gated with PaywallTrigger.advancedAnalytics when billing is active & free',
      (tester) async {
        final state = StreakState(
          sessions: [
            WorkoutSession(
              id: 's1',
              date: DateTime.now(),
              type: 'Силовая',
              durationSeconds: 300,
            ),
          ],
        );

        // 1. Dormant billing -> full workload balance visible
        await tester.pumpWidget(
          _wrap(
            child: const AnalyticsScreen(),
            state: state,
            billingEnabled: false,
            isPro: false,
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(find.text('Ноги и ягодицы'), 250, scrollable: find.byType(Scrollable).first);
        expect(find.text('Ноги и ягодицы'), findsOneWidget);

        // 2. Active billing + Free -> locked card opens PaywallTrigger.advancedAnalytics
        await tester.pumpWidget(
          _wrap(
            child: const AnalyticsScreen(),
            state: state,
            billingEnabled: true,
            isPro: false,
          ),
        );
        await tester.pumpAndSettle();
        final lockCta = find.text('Открыть в FitStreak Pro');
        await tester.scrollUntilVisible(lockCta, 250, scrollable: find.byType(Scrollable).first);
        expect(lockCta, findsOneWidget);
        expect(find.text('Ноги и ягодицы'), findsNothing);

        await tester.tap(lockCta);
        await tester.pumpAndSettle();
        expect(find.byType(PaywallScreen), findsOneWidget);
        final paywall = tester.widget<PaywallScreen>(find.byType(PaywallScreen));
        expect(paywall.trigger, PaywallTrigger.advancedAnalytics);
      },
    );
  });

  group('Ticket #41 Slice 5: OnboardingScreen PopScope & _submitting guard', () {
    testWidgets(
      'System Back on steps 2-4 goes to previous step; finish double-tap invokes onCompleted once',
      (tester) async {
        var completedCalls = 0;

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
                required profile,
                required reminderTime,
                required startIntroWorkout,
              }) {
                completedCalls++;
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('ШАГ 1 ИЗ 4'), findsOneWidget);

        // Advance to step 4
        for (var step = 2; step <= 4; step++) {
          await tester.tap(find.text('Продолжить'));
          await tester.pumpAndSettle();
          expect(find.text('ШАГ $step ИЗ 4'), findsOneWidget);
        }

        // System Back from step 4 -> 3 -> 2 -> 1
        for (var step = 3; step >= 1; step--) {
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.text('ШАГ $step ИЗ 4'), findsOneWidget);
        }

        // Advance back to step 4 and double-tap finish buttons
        for (var i = 0; i < 3; i++) {
          await tester.tap(find.text('Продолжить'));
          await tester.pumpAndSettle();
        }
        expect(find.text('ШАГ 4 ИЗ 4'), findsOneWidget);

        await tester.tap(find.text('Начать мой план'));
        await tester.tap(find.text('Начать мой план'), warnIfMissed: false);
        await tester.tap(
          find.text('Начать сразу с 2-минутной разминки'),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();

        expect(completedCalls, 1);
      },
    );
  });
}
