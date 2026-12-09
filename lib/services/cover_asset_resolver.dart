import 'package:flutter/services.dart';

/// Проверяет наличие студийных обложек (assets/covers/) и фонов победы (assets/victory/)
/// через AssetManifest. Если файла нет — экраны рисуют встроенный тёмный градиент.
class CoverAssetResolver {
  static Set<String>? _cachedAssets;
  static Future<Set<String>>? _pending;

  static Future<Set<String>> _loadManifest() async {
    if (_cachedAssets != null) return _cachedAssets!;
    if (_pending != null) return _pending!;

    _pending = () async {
      try {
        final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
        final all = manifest
            .listAssets()
            .where(
              (k) =>
                  k.startsWith('assets/covers/') ||
                  k.startsWith('assets/victory/'),
            )
            .toSet();
        _cachedAssets = all;
        return all;
      } catch (_) {
        _cachedAssets = const {};
        return const <String>{};
      } finally {
        _pending = null;
      }
    }();
    return _pending!;
  }

  static Future<String?> courseCover(String courseId) async {
    final assets = await _loadManifest();
    for (final ext in const ['webp', 'png', 'jpg', 'jpeg']) {
      final path = 'assets/covers/$courseId.$ext';
      if (assets.contains(path)) return path;
    }
    return null;
  }

  static Future<String?> victoryBackground(String workoutType) async {
    final assets = await _loadManifest();
    final t = workoutType.toLowerCase();
    final candidates = <String>[];
    if (t.contains('кардио') || t.contains('cardio') || t.contains('hiit')) {
      candidates.add('victory_cardio');
    } else if (t.contains('йог') ||
        t.contains('yoga') ||
        t.contains('растяж') ||
        t.contains('stretch') ||
        t.contains('спин') ||
        t.contains('утрен')) {
      candidates.add('victory_mobility');
    } else if (t.contains('сил') || t.contains('strength')) {
      candidates.add('victory_strength');
    }
    candidates.add('victory_general');

    for (final name in candidates) {
      for (final ext in const ['webp', 'png', 'jpg', 'jpeg']) {
        final path = 'assets/victory/$name.$ext';
        if (assets.contains(path)) return path;
      }
    }
    return null;
  }
}