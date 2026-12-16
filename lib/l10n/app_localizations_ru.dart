// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get appTitle => 'FitStreak';

  @override
  String get navPath => 'Путь';

  @override
  String get navHome => 'Главная';

  @override
  String get navGoals => 'Цели';

  @override
  String get navLeague => 'Лига';

  @override
  String get navProfile => 'Профиль';

  @override
  String get workoutStrength => 'Силовая';

  @override
  String get workoutCardio => 'Кардио';

  @override
  String get workoutYoga => 'Йога';

  @override
  String get workoutStretch => 'Растяжка';

  @override
  String get actionContinue => 'Продолжить';

  @override
  String get actionCancel => 'Отмена';

  @override
  String get actionSkip => 'Пропустить';

  @override
  String get actionRetry => 'Повторить';

  @override
  String daysCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count дней',
      many: '$count дней',
      few: '$count дня',
      one: '$count день',
    );
    return '$_temp0';
  }
}
