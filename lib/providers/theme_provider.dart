import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/error_reporter.dart';
import '../services/storage_service.dart';

/// Провайдер темы приложения: Тёмная (по умолчанию) или Светлая.
final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>((
  ref,
) {
  return ThemeModeNotifier();
});

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  static const String _storageKey = 'app_theme_mode';

  ThemeModeNotifier() : super(ThemeMode.dark) {
    _load();
  }

  Future<void> _load() async {
    try {
      final box = await StorageService.openPrefsBox();
      final saved = box.get(_storageKey) as String?;
      if (saved == 'light') {
        state = ThemeMode.light;
      } else if (saved == 'dark') {
        state = ThemeMode.dark;
      }
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'ThemeModeNotifier._load');
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (state == mode) return;
    state = mode;
    try {
      final box = await StorageService.openPrefsBox();
      await box.put(_storageKey, mode == ThemeMode.light ? 'light' : 'dark');
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'ThemeModeNotifier.setThemeMode');
    }
  }

  Future<void> toggle() async {
    await setThemeMode(
      state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark,
    );
  }
}
