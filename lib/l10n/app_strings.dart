import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/storage_service.dart';

/// Провайдер выбранной локали (null = автоопределение системного языка).
final localeProvider = NotifierProvider<LocaleNotifier, Locale?>(
  LocaleNotifier.new,
);

class LocaleNotifier extends Notifier<Locale?> {
  static const String _localeKey = 'app_locale';
  bool _userOverrode = false;
  bool _disposed = false;

  @override
  Locale? build() {
    _userOverrode = false;
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    _load();
    return null;
  }

  Future<void> _load() async {
    try {
      final box = await StorageService.openPrefsBox();
      if (_disposed || _userOverrode) return;
      final code = box.get(_localeKey) as String?;
      if (code == 'ru' || code == 'en') {
        state = Locale(code!);
      }
    } catch (_) {}
  }

  Future<void> setLocaleCode(String? code) async {
    _userOverrode = true;
    if (code == null || code.isEmpty) {
      state = null;
    } else if (code == 'ru' || code == 'en') {
      state = Locale(code);
    } else {
      return;
    }
    try {
      final box = await StorageService.openPrefsBox();
      if (state == null) {
        await box.delete(_localeKey);
      } else {
        await box.put(_localeKey, state!.languageCode);
      }
    } catch (_) {}
  }
}

/// Словарь локализации RU / EN без кодогенерации.
class AppStrings {
  final String languageCode;

  const AppStrings(this.languageCode);

  bool get isEn => languageCode == 'en';

  String t(String ru, String en) => isEn ? en : ru;

  String lessonsCount(int count) {
    if (isEn) return count == 1 ? '1 lesson' : '$count lessons';
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) return '$count урок';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 10 || mod100 >= 20)) {
      return '$count урока';
    }
    return '$count уроков';
  }

  static AppStrings of(BuildContext context) {
    final code = Localizations.maybeLocaleOf(context)?.languageCode ?? 'ru';
    return AppStrings(code == 'en' ? 'en' : 'ru');
  }

  static AppStrings forCode(String? code) =>
      AppStrings(code == 'en' ? 'en' : 'ru');

  String get tabPath => isEn ? 'Path' : 'Путь';
  String get tabTimer => isEn ? 'Timer' : 'Таймер';
  String get tabGoals => isEn ? 'Goals' : 'Цели';
  String get tabLeague => isEn ? 'League' : 'Лига';
  String get tabProfile => isEn ? 'Profile' : 'Профиль';

  String get languageTitle => isEn ? 'Language' : 'Язык приложения';
  String get languageSystem => isEn ? 'System default' : 'Системный';
  String get languageRu => 'Русский';
  String get languageEn => 'English';

  String get shopTitle => isEn ? 'Shop' : 'Магазин';
  String get proActive =>
      isEn ? 'FitStreak Pro active' : 'FitStreak Pro активен';
  String proOfferFor(int trialDays) {
    if (trialDays > 0) {
      return isEn ? '$trialDays-day free trial' : '$trialDays дней бесплатно';
    }
    return isEn ? 'Unlock all courses & perks' : 'Все курсы и преимущества';
  }

  String get proOffer => proOfferFor(7);
  String get privacyPolicy =>
      isEn ? 'Privacy Policy' : 'Политика конфиденциальности';
  String get termsOfUse => isEn ? 'Terms of Use' : 'Условия использования';

  /// Короткий формат серии: «3 дн.» / «3 d» или «3 нед.» / «3 wk».
  String streakShort(int count, {required bool isWeekly}) {
    if (isWeekly) {
      return isEn ? '$count wk' : '$count нед.';
    }
    return isEn ? '$count d' : '$count дн.';
  }

  /// Полный формат серии для карточек итогов: «3 дн.» / «3 Days» или «3 нед.» / «3 Weeks».
  String streakLong(int count, {required bool isWeekly}) {
    if (isWeekly) {
      if (isEn) return count == 1 ? '1 Week' : '$count Weeks';
      return '$count нед.';
    }
    if (isEn) return count == 1 ? '1 Day' : '$count Days';
    return '$count дн.';
  }

  String streakLostTitle(int count, {required bool isWeekly}) {
    if (isWeekly) {
      return t('Стрик $count нед. прерван', '$count-week streak lost');
    }
    return t('Стрик $count дн. прерван', '$count-day streak lost');
  }

  String repairStreakTitle(int count, {required bool isWeekly}) {
    if (isWeekly) {
      return t(
        'Восстановить стрик ($count нед.)',
        'Repair Streak (${count}w)',
      );
    }
    return t(
      'Восстановить стрик ($count дн.)',
      'Repair Streak (${count}d)',
    );
  }

  String streakFreezeDesc({required bool isWeekly}) {
    if (isWeekly) {
      return t(
        'Защищает стрик при пропуске 1 недели тренировок.',
        'Protects your streak for 1 missed week.',
      );
    }
    return t(
      'Защищает стрик при пропуске 1 дня тренировок.',
      'Protects your streak for 1 missed day.',
    );
  }

  String streakAchievementDesc(int count, {required bool isWeekly}) {
    if (isWeekly) {
      return t('Стрик в $count нед. подряд', '$count-week streak');
    }
    return t('Стрик в $count дней подряд', '$count-day streak');
  }

  String exercisesCount(int count) {
    if (isEn) return count == 1 ? '1 exercise' : '$count exercises';
    final mod10 = count % 10;
    final mod100 = count % 100;
    if (mod10 == 1 && mod100 != 11) return '$count упражнение';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 10 || mod100 >= 20)) {
      return '$count упражнения';
    }
    return '$count упражнений';
  }

  String workoutType(String raw) {
    if (!isEn) return raw;
    switch (raw) {
      case 'Силовая':
        return 'Strength';
      case 'Кардио':
        return 'Cardio';
      case 'Йога':
        return 'Yoga';
      case 'Растяжка':
        return 'Stretch';
      default:
        return raw;
    }
  }}
