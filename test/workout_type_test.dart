import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitstreak/l10n/app_localizations.dart';
import 'package:fitstreak/models/workout_type.dart';

void main() {
  group('WorkoutType', () {
    test('exposes stable id, legacyRuKey, and localizedName', () {
      expect(WorkoutType.strength.id, 'strength');
      expect(WorkoutType.strength.legacyRuKey, 'Силовая');
      expect(WorkoutType.strength.localizedName(false), 'Силовая');
      expect(WorkoutType.strength.localizedName(true), 'Strength');

      expect(WorkoutType.cardio.id, 'cardio');
      expect(WorkoutType.cardio.legacyRuKey, 'Кардио');
      expect(WorkoutType.cardio.localizedName(false), 'Кардио');
      expect(WorkoutType.cardio.localizedName(true), 'Cardio');

      expect(WorkoutType.yoga.id, 'yoga');
      expect(WorkoutType.yoga.legacyRuKey, 'Йога');
      expect(WorkoutType.yoga.localizedName(false), 'Йога');
      expect(WorkoutType.yoga.localizedName(true), 'Yoga');

      expect(WorkoutType.stretch.id, 'stretch');
      expect(WorkoutType.stretch.legacyRuKey, 'Растяжка');
      expect(WorkoutType.stretch.localizedName(false), 'Растяжка');
      expect(WorkoutType.stretch.localizedName(true), 'Stretch');
    });

    test('tryFromKey parses English IDs and legacy Russian keys case-insensitively', () {
      expect(WorkoutType.tryFromKey('strength'), WorkoutType.strength);
      expect(WorkoutType.tryFromKey('STRENGTH'), WorkoutType.strength);
      expect(WorkoutType.tryFromKey('  Cardio '), WorkoutType.cardio);
      expect(WorkoutType.tryFromKey('yoga'), WorkoutType.yoga);
      expect(WorkoutType.tryFromKey('Stretch'), WorkoutType.stretch);

      expect(WorkoutType.tryFromKey('Силовая'), WorkoutType.strength);
      expect(WorkoutType.tryFromKey('силовая'), WorkoutType.strength);
      expect(WorkoutType.tryFromKey('КАРДИО'), WorkoutType.cardio);
      expect(WorkoutType.tryFromKey('йога'), WorkoutType.yoga);
      expect(WorkoutType.tryFromKey(' Растяжка '), WorkoutType.stretch);

      expect(WorkoutType.tryFromKey(null), isNull);
      expect(WorkoutType.tryFromKey(''), isNull);
      expect(WorkoutType.tryFromKey('   '), isNull);
      expect(WorkoutType.tryFromKey('unknown'), isNull);
    });

    test('fromKey defaults to WorkoutType.strength on unknown or null input', () {
      expect(WorkoutType.fromKey('cardio'), WorkoutType.cardio);
      expect(WorkoutType.fromKey('йога'), WorkoutType.yoga);
      expect(WorkoutType.fromKey(null), WorkoutType.strength);
      expect(WorkoutType.fromKey(''), WorkoutType.strength);
      expect(WorkoutType.fromKey('pilates'), WorkoutType.strength);
    });
  });

  group('AppLocalizations (gen-l10n)', () {
    Future<AppLocalizations> resolveL10n(
      WidgetTester tester,
      Locale locale,
    ) async {
      late AppLocalizations captured;
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Builder(
            builder: (context) {
              captured = AppLocalizations.of(context)!;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      return captured;
    }

    testWidgets('resolves Russian ARB strings and plurals', (tester) async {
      final l10n = await resolveL10n(tester, const Locale('ru'));

      expect(l10n.appTitle, 'FitStreak');
      expect(l10n.navPath, 'Путь');
      expect(l10n.navHome, 'Главная');
      expect(l10n.navGoals, 'Цели');
      expect(l10n.navLeague, 'Лига');
      expect(l10n.navProfile, 'Профиль');
      expect(l10n.workoutStrength, 'Силовая');
      expect(l10n.workoutCardio, 'Кардио');
      expect(l10n.workoutYoga, 'Йога');
      expect(l10n.workoutStretch, 'Растяжка');
      expect(l10n.actionContinue, 'Продолжить');
      expect(l10n.actionCancel, 'Отмена');
      expect(l10n.actionSkip, 'Пропустить');
      expect(l10n.actionRetry, 'Повторить');
      expect(l10n.daysCount(1), '1 день');
      expect(l10n.daysCount(2), '2 дня');
      expect(l10n.daysCount(5), '5 дней');
    });

    testWidgets('resolves English ARB strings and plurals', (tester) async {
      final l10n = await resolveL10n(tester, const Locale('en'));

      expect(l10n.appTitle, 'FitStreak');
      expect(l10n.navPath, 'Path');
      expect(l10n.navHome, 'Home');
      expect(l10n.navGoals, 'Goals');
      expect(l10n.navLeague, 'League');
      expect(l10n.navProfile, 'Profile');
      expect(l10n.workoutStrength, 'Strength');
      expect(l10n.workoutCardio, 'Cardio');
      expect(l10n.workoutYoga, 'Yoga');
      expect(l10n.workoutStretch, 'Stretch');
      expect(l10n.actionContinue, 'Continue');
      expect(l10n.actionCancel, 'Cancel');
      expect(l10n.actionSkip, 'Skip');
      expect(l10n.actionRetry, 'Retry');
      expect(l10n.daysCount(1), '1 day');
      expect(l10n.daysCount(5), '5 days');
    });
  });
}
