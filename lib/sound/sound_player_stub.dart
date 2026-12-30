import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

const Map<String, String> _soundAssets = {
  'finish': 'assets/audio/finish.mp3',
  'achievement': 'assets/audio/achievement.mp3',
  'countdown': 'assets/audio/countdown.mp3',
  'beep': 'assets/audio/beep.mp3',
};

// Отдельные плееры для каждого звука, чтобы эффекты не прерывали друг друга.
final Map<String, AudioPlayer> _players = {};
final Set<String> _loaded = {};
final Map<String, Future<void>> _loading = {};

Future<AudioPlayer?> _getReadyPlayer(String type) async {
  final asset = _soundAssets[type];
  if (asset == null) return null;

  final player = _players.putIfAbsent(
    type,
    () => AudioPlayer(
      handleAudioSessionActivation: false,
      handleInterruptions: false,
    ),
  );
  if (!_loaded.contains(type)) {
    final loadFuture = _loading.putIfAbsent(type, () async {
      try {
        await player.setAsset(asset);
        _loaded.add(type);
      } finally {
        _loading.remove(type);
      }
    });
    await loadFuture;
  }
  return player;
}

/// Предзагружает ассеты один раз при старте, чтобы убрать задержку воспроизведения.
Future<void> preloadSounds() async {
  for (final type in _soundAssets.keys) {
    try {
      await _getReadyPlayer(type);
    } catch (e) {
      debugPrint('preloadSounds ($type): $e');
    }
  }
}

void playSound(String type) async {
  try {
    final player = await _getReadyPlayer(type);
    if (player == null) return;
    await player.seek(Duration.zero);
    await player.play();
  } catch (e) {
    _loaded.remove(type);
    debugPrint('Ошибка just_audio ($type): $e');
  }
}
