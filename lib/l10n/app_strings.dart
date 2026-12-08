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
      final box = await StorageService.open();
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
      final box = await StorageService.open();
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
  String get tabLeague => isEn ? 'League' : 'Лига';
  String get tabProfile => isEn ? 'Profile' : 'Профиль';

  String get languageTitle => isEn ? 'Language' : 'Язык приложения';
  String get languageSystem => isEn ? 'System default' : 'Системный';
  String get languageRu => 'Русский';
  String get languageEn => 'English';

  String get shopTitle => isEn ? 'Shop' : 'Магазин';
  String get proActive =>
      isEn ? 'FitStreak Pro active' : 'FitStreak Pro активен';
  String get proOffer =>
      isEn ? 'FitStreak Pro (7 days free)' : 'FitStreak Pro (7 дней бесплатно)';
  String get privacyPolicy =>
      isEn ? 'Privacy Policy' : 'Политика конфиденциальности';
  String get termsOfUse => isEn ? 'Terms of Use' : 'Условия использования';
}
