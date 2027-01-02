import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:fitstreak/config/legal_config.dart';
import 'package:fitstreak/l10n/app_strings.dart';
import 'package:fitstreak/main.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/user_profile.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/disclaimer_screen.dart';
import 'package:fitstreak/screens/onboarding_screen.dart';
import 'package:fitstreak/services/storage_service.dart';

import 'helpers/hive_test_cleanup.dart';
import 'helpers/in_memory_secure_key_store.dart';

void main() {
  group('UserProfile', () {
    test('рекомендует правильный курс по цели', () {
      expect(const UserProfile(goal: 'habit').recommendedCourseId, 'starter_habit');
      expect(const UserProfile(goal: 'morning').recommendedCourseId, 'morning_charge');
      expect(const UserProfile(goal: 'back').recommendedCourseId, 'healthy_back');
      expect(const UserProfile(goal: 'cardio').recommendedCourseId, 'quiet_cardio');
      expect(const UserProfile(goal: 'unknown').recommendedCourseId, 'starter_habit');
    });

    test('переживает toJson/fromJson внутри StreakState с режимом стрика', () {
      const profile = UserProfile(
        goal: 'back',
        level: 'beginner',
        limitations: {'knees', 'back'},
        dailyMinutes: 10,
        streakMode: 'weekly',
        weeklyWorkoutsTarget: 5,
        onboardingCompleted: true,
      );
      final state = const StreakState().copyWith(userProfile: profile);
      final restored = StreakState.fromJson(state.toJson());
      expect(restored.userProfile.goal, 'back');
      expect(restored.userProfile.level, 'beginner');
      expect(restored.userProfile.limitations, {'knees', 'back'});
      expect(restored.userProfile.dailyMinutes, 10);
      expect(restored.userProfile.streakMode, 'weekly');
      expect(restored.userProfile.weeklyWorkoutsTarget, 5);
      expect(restored.userProfile.onboardingCompleted, isTrue);
    });

    test('старые сохранения без user_profile получают дефолтный профиль', () {
      final json = const StreakState().toJson()..remove('user_profile');
      final restored = StreakState.fromJson(json);
      expect(restored.userProfile.goal, 'habit');
      expect(restored.userProfile.streakMode, 'daily');
      expect(restored.userProfile.weeklyWorkoutsTarget, 4);
      expect(restored.userProfile.onboardingCompleted, isFalse);
    });
  });

  group('OnboardingScreen', () {
    testWidgets(
        'прохождение 4 шагов сохраняет профиль, режим стрика и запускает вводную тренировку',
        (tester) async {
      UserProfile? savedProfile;
      TimeOfDay? savedTime;
      bool? startedIntro;

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ru'),
          supportedLocales: const [Locale('ru'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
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

      // Шаг 1: выбираем цель «Утренняя зарядка»
      await tester.tap(find.text('Утренняя зарядка'));
      await tester.pump();
      await tester.tap(find.text('Продолжить'));
      await tester.pumpAndSettle();

      // Шаг 2: выбираем стартовый уровень
      await tester.tap(find.text('Возвращаюсь в форму'));
      await tester.pump();
      await tester.tap(find.text('Продолжить'));
      await tester.pumpAndSettle();

      // Шаг 3: выбираем понедельный план и 5 тренировок в неделю
      await tester.tap(find.text('Понедельный план'));
      await tester.pump();
      await tester.tap(find.text('5'));
      await tester.pump();
      await tester.tap(find.text('Продолжить'));
      await tester.pumpAndSettle();

      // Шаг 4: запускаем вводную 2-минутку
      await tester.tap(find.text('Начать сразу с 2-минутной разминки'));
      await tester.pump();

      expect(savedProfile, isNotNull);
      expect(savedProfile!.goal, 'morning');
      expect(savedProfile!.streakMode, 'weekly');
      expect(savedProfile!.weeklyWorkoutsTarget, 5);
      expect(savedProfile!.onboardingCompleted, isTrue);
      expect(savedProfile!.recommendedCourseId, 'morning_charge');
      expect(savedTime, isNotNull);
      expect(startedIntro, isTrue);
    });

    testWidgets(
      'на 4-м шаге отображаются кликабельные ссылки RU/EN на Политику и Условия',
      (tester) async {
        final opened = <Uri>[];
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('en'),
            supportedLocales: const [Locale('ru'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: OnboardingScreen(
              primaryColor: Colors.orange,
              onOpenUrl: (uri) async {
                opened.add(uri);
                return uri == LegalConfig.privacyPolicyEnUrl;
              },
              onCompleted: ({
                required profile,
                required reminderTime,
                required startIntroWorkout,
              }) {},
            ),
          ),
        );

        for (var i = 0; i < 3; i++) {
          await tester.tap(find.text('Continue'));
          await tester.pumpAndSettle();
        }

        final privacyFinder = find.text('Privacy Policy');
        final termsFinder = find.text('Terms of Use');
        expect(privacyFinder, findsOneWidget);
        expect(termsFinder, findsOneWidget);

        await tester.ensureVisible(privacyFinder);
        await tester.tap(privacyFinder);
        await tester.pumpAndSettle();
        expect(opened, [LegalConfig.privacyPolicyEnUrl]);

        await tester.ensureVisible(termsFinder);
        await tester.tap(termsFinder);
        await tester.pumpAndSettle();
        expect(opened, [
          LegalConfig.privacyPolicyEnUrl,
          LegalConfig.termsOfUseEnUrl,
        ]);
        expect(find.text('Could not open link'), findsOneWidget);
      },
    );
  });

  group('FitStreakApp first launch', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('fitstreak_first_launch_');
      Hive.init(tempDir.path);
      StorageService.setInstanceForTesting(
        StorageService(
          keyStore: InMemorySecureKeyStore(),
          retryDelay: Duration.zero,
        ),
      );
      await StorageService.openPrefsBox();
      await StorageService.open();
    });

    tearDown(() async {
      StorageService.resetInstanceForTesting();
      await Hive.close();
      await safeDeleteTempDir(tempDir);
    });

    testWidgets(
      'при первом запуске сразу открывает OnboardingScreen без блокирующего чекбокса',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              localeProvider.overrideWith(_FixedRuLocaleNotifier.new),
              streakProvider.overrideWith(() => _TestStreakNotifier()),
            ],
            child: const FitStreakApp(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.byType(OnboardingScreen), findsOneWidget);
        expect(find.byType(DisclaimerScreen), findsNothing);
        expect(find.byType(Checkbox), findsNothing);
      },
    );
  });
}

class _FixedRuLocaleNotifier extends LocaleNotifier {
  @override
  Locale? build() => const Locale('ru');
}

class _TestStreakNotifier extends StreakNotifier {
  @override
  StreakState build() => const StreakState();

  @override
  Future<void> saveAll({bool cloud = true}) async {}
}