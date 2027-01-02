import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/cosmetic_item.dart';
import '../services/error_reporter.dart';
import '../services/storage_service.dart';
import '../services/subscription_service.dart';
import 'streak_provider.dart';

/// Провайдер темы приложения: Тёмная (по умолчанию) или Светлая.
final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>((
  ref,
) {
  return ThemeModeNotifier();
});

/// Эффективный ID акцентной темы (с учётом владения предметом и Pro-доступа).
/// Безопасно откатывается к `coral` при отсутствии прав.
final effectiveAccentThemeIdProvider = Provider<String>((ref) {
  final state = ref.watch(streakProvider);
  final hasPro = ref.watch(hasProAccessProvider);
  return resolveEffectiveAccentThemeId(state, hasProAccess: hasPro);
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
