import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import 'error_reporter.dart';

/// Доступные ручные скины иконки приложения (activity-alias).
enum IconSkin {
  classic(
    id: 'classic',
    previewAsset: 'assets/icons/skins/classic.webp',
    streakDaysRequired: 0,
    requiresPro: false,
  ),
  darkAthlete(
    id: 'dark_athlete',
    previewAsset: 'assets/icons/skins/dark_athlete.webp',
    streakDaysRequired: 0,
    requiresPro: false,
  ),
  fireStreak(
    id: 'fire_streak',
    previewAsset: 'assets/icons/skins/fire_streak.webp',
    streakDaysRequired: 7,
    requiresPro: false,
  ),
  goldChampion(
    id: 'gold_champion',
    previewAsset: 'assets/icons/skins/gold_champion.webp',
    streakDaysRequired: 0,
    requiresPro: true,
  );

  final String id;
  final String previewAsset;
  final int streakDaysRequired;
  final bool requiresPro;

  const IconSkin({
    required this.id,
    required this.previewAsset,
    required this.streakDaysRequired,
    required this.requiresPro,
  });

  static IconSkin fromId(String? id) {
    for (final skin in values) {
      if (skin.id == id) return skin;
    }
    return IconSkin.classic;
  }

  String localizedTitle(AppStrings s) {
    switch (this) {
      case IconSkin.classic:
        return s.t('Классический', 'Classic');
      case IconSkin.darkAthlete:
        return s.t('Тёмный атлет', 'Dark Athlete');
      case IconSkin.fireStreak:
        return s.t('Огненный стрик', 'Fire Streak');
      case IconSkin.goldChampion:
        return s.t('Золотой чемпион', 'Gold Champion');
    }
  }

  bool isUnlocked({required int streakCount, required bool hasProAccess}) {
    if (requiresPro && !hasProAccess) return false;
    if (streakDaysRequired > 0 && streakCount < streakDaysRequired) {
      return false;
    }
    return true;
  }
}

/// Тонкий мост к нативному переключателю `<activity-alias>` через MethodChannel.
class IconSkinService {
  static const String channelName = 'com.fitstreak.app/icon_skins';

  final MethodChannel channel;

  const IconSkinService({
    this.channel = const MethodChannel(channelName),
  });

  Future<IconSkin> getActiveSkin() async {
    if (kIsWeb) return IconSkin.classic;
    try {
      final raw = await channel.invokeMethod<String>('getActiveSkin');
      return IconSkin.fromId(raw);
    } on MissingPluginException {
      return IconSkin.classic;
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'IconSkinService.getActiveSkin');
      return IconSkin.classic;
    }
  }

  Future<IconSkin> ensureInvariant() async {
    if (kIsWeb) return IconSkin.classic;
    try {
      final raw = await channel.invokeMethod<String>('ensureInvariant');
      return IconSkin.fromId(raw);
    } on MissingPluginException {
      return IconSkin.classic;
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'IconSkinService.ensureInvariant',
      );
      return IconSkin.classic;
    }
  }

  /// Переключает активный алиас. Пробрасывает [PlatformException], чтобы UI показал `SnackBar`.
  Future<IconSkin> setActiveSkin(IconSkin skin) async {
    if (kIsWeb) return IconSkin.classic;
    try {
      final raw = await channel.invokeMethod<String>(
        'setActiveSkin',
        {'skinId': skin.id},
      );
      return IconSkin.fromId(raw ?? skin.id);
    } on PlatformException catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'IconSkinService.setActiveSkin');
      rethrow;
    }
  }
}

final iconSkinServiceProvider = Provider<IconSkinService>(
  (ref) => const IconSkinService(),
);
