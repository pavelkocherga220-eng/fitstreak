import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitstreak/l10n/app_strings.dart';
import 'package:fitstreak/models/daily_quest.dart';
import 'package:fitstreak/models/goal_config.dart';
import 'package:fitstreak/models/league_division.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/goals_screen.dart';
import 'package:fitstreak/screens/league_screen.dart';
import 'package:fitstreak/theme/app_theme.dart';

class _PolishTestNotifier extends StreakNotifier {
  final StreakState _initial;
  _PolishTestNotifier(this._initial);

  @override
  StreakState build() => _initial;
}

Widget _wrapRu(StreakState state, Widget child) {
  return ProviderScope(
    overrides: [
      streakProvider.overrideWith(() => _PolishTestNotifier(state)),
    ],
    child: MaterialApp(
      locale: const Locale('ru'),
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
  group('Патч 1: Визуальные фиксы по скриншотам', () {
    test('LeagueDivision использует короткие существительные в RU и EN', () {
      const ru = AppStrings('ru');
      const en = AppStrings('en');
      expect(LeagueDivision.bronze.localizedShortTitle(ru), 'Бронза');
      expect(LeagueDivision.silver.localizedShortTitle(ru), 'Серебро');
      expect(LeagueDivision.sapphire.localizedShortTitle(ru), 'Сапфир');
      expect(LeagueDivision.diamond.localizedShortTitle(en), 'Diamond');
    });

    testWidgets('LeagueScreen показывает гостю приглашение войти через Google и короткие названия лиг', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrapRu(
          const StreakState(streakCount: 1, weeklyXp: 20),
          const LeagueScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ВЫ'), findsOneWidget);
      expect(find.text('Бронза'), findsOneWidget);
      expect(find.text('Серебро'), findsOneWidget);
      expect(find.text('Участвуйте в еженедельной лиге'), findsOneWidget);
      expect(find.text('Войти через Google'), findsOneWidget);
      expect(find.textContaining('Проверьте подключение к интернету'), findsNothing);
    });

    testWidgets('GoalsScreen показывает кристалл, Случайный сундук и открытые кружки без замков', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final state = StreakState(
        streakCount: 1,
        goalConfig: const GoalConfig(streakMode: StreakMode.daily),
        dailyQuests: [
          DailyQuest(
            id: 'type_Кардио',
            title: 'Попробуй тип "Кардио"',
            xpReward: 50,
          ),
        ],
      );

      await tester.pumpWidget(_wrapRu(state, const GoalsScreen(showBackButton: false)));
      await tester.pumpAndSettle();

      // Кристалл присутствует, кавычки типографические, нет «Бронзового сундука» и замков
      expect(find.byIcon(Icons.diamond_rounded), findsOneWidget);
      expect(find.text('Попробуй тип «Кардио»'), findsOneWidget);
      expect(find.textContaining('Случайный сундук'), findsOneWidget);
      expect(find.textContaining('Бронзовый сундук'), findsNothing);
      expect(find.byIcon(Icons.lock_outline_rounded), findsNothing);
      expect(find.byIcon(Icons.radio_button_unchecked_rounded), findsOneWidget);
    });
  });
}