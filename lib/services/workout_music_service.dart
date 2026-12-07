import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import 'storage_service.dart';

enum WorkoutMusicMode {
  tabata('assets/audio/music_tabata.mp3'),
  strength('assets/audio/music_strength.mp3'),
  classic('assets/audio/music_classic.mp3'),
  yoga('assets/audio/music_yoga.mp3');

  final String assetPath;
  const WorkoutMusicMode(this.assetPath);

  /// Подбирает музыкальный режим по режиму таймера и типу тренировки.
  static WorkoutMusicMode fromWorkout({
    String? workoutMode,
    String? workoutType,
  }) {
    final mode = (workoutMode ?? '').toLowerCase();
    final type = (workoutType ?? '').toLowerCase();

    if (mode.contains('табат') ||
        mode.contains('tabata') ||
        type.contains('кардио') ||
        type.contains('cardio')) {
      return WorkoutMusicMode.tabata;
    }
    if (type.contains('йог') ||
        type.contains('yoga') ||
        type.contains('растяж') ||
        type.contains('mobility') ||
        type.contains('спин')) {
      return WorkoutMusicMode.yoga;
    }
    if (type.contains('сил') ||
        type.contains('strength') ||
        type.contains('отжим') ||
        type.contains('пресс')) {
      return WorkoutMusicMode.strength;
    }
    return WorkoutMusicMode.classic;
  }
}

/// Провайдер настройки «Фоновая музыка» (сохраняется в Hive).
final musicEnabledProvider = StateNotifierProvider<MusicEnabledNotifier, bool>((
  ref,
) {
  return MusicEnabledNotifier();
});

class MusicEnabledNotifier extends StateNotifier<bool> {
  static const String _storageKey = 'workout_music_enabled';

  MusicEnabledNotifier() : super(true) {
    _load();
  }

  Future<void> _load() async {
    try {
      final box = await StorageService.open();
      final saved = box.get(_storageKey) as bool?;
      if (saved != null) {
        state = saved;
        WorkoutMusicService.instance.setEnabled(saved);
      }
    } catch (e) {
      debugPrint('MusicEnabledNotifier load error: $e');
    }
  }

  Future<void> setEnabled(bool enabled) async {
    if (state == enabled) return;
    state = enabled;
    await WorkoutMusicService.instance.setEnabled(enabled);
    try {
      final box = await StorageService.open();
      await box.put(_storageKey, enabled);
    } catch (e) {
      debugPrint('MusicEnabledNotifier save error: $e');
    }
  }

  Future<void> toggle() => setEnabled(!state);
}

/// Сервис фоновой музыки для тренировок с поддержкой 4 режимов и Audio Ducking.
class WorkoutMusicService {
  WorkoutMusicService._();
  static final WorkoutMusicService instance = WorkoutMusicService._();

  AudioPlayer? _player;
  bool _enabled = true;
  bool _isRestPhase = false;
  bool _isDucked = false;
  bool _isLoaded = false;
  Timer? _duckTimer;

  static const double _workVolume = 0.65;
  static const double _restVolume = 0.35;
  static const double _duckVolume = 0.20;

  bool get isEnabled => _enabled;

  AudioPlayer _ensurePlayer() {
    return _player ??= AudioPlayer();
  }

  Future<void> setEnabled(bool enabled) async {
    _enabled = enabled;
    if (!enabled) {
      await pause();
    } else if (_isLoaded) {
      await resume();
    }
  }

  Future<void> start(WorkoutMusicMode mode) async {
    _isRestPhase = false;
    _isDucked = false;
    _duckTimer?.cancel();
    if (!_enabled) return;

    try {
      final player = _ensurePlayer();
      await player.stop();
      await player.setAsset(mode.assetPath);
      await player.setLoopMode(LoopMode.one);
      _isLoaded = true;
      await _applyVolume();
      unawaited(player.play());
    } catch (e) {
      // Если аудиофайл ещё не добавлен в assets/audio/ — тихо пропускаем
      _isLoaded = false;
      debugPrint('WorkoutMusicService: asset ${mode.assetPath} not ready ($e)');
    }
  }

  Future<void> setRestPhase(bool isRest) async {
    if (_isRestPhase == isRest) return;
    _isRestPhase = isRest;
    await _applyVolume();
  }

  /// Временно приглушает музыку на время голосовой подсказки или сигнала.
  Future<void> duck({
    Duration duration = const Duration(milliseconds: 1800),
  }) async {
    if (!_enabled || !_isLoaded) return;
    _isDucked = true;
    await _applyVolume();
    _duckTimer?.cancel();
    _duckTimer = Timer(duration, () {
      _isDucked = false;
      unawaited(_applyVolume());
    });
  }

  Future<void> pause() async {
    if (!_isLoaded) return;
    try {
      await _player?.pause();
    } catch (_) {}
  }

  Future<void> resume() async {
    if (!_enabled || !_isLoaded) return;
    try {
      await _applyVolume();
      unawaited(_player?.play());
    } catch (_) {}
  }

  Future<void> stop() async {
    _duckTimer?.cancel();
    _isDucked = false;
    _isRestPhase = false;
    _isLoaded = false;
    try {
      await _player?.stop();
    } catch (_) {}
  }

  Future<void> _applyVolume() async {
    if (!_isLoaded || _player == null) return;
    final target = _isDucked
        ? _duckVolume
        : (_isRestPhase ? _restVolume : _workVolume);
    try {
      await _player!.setVolume(target);
    } catch (_) {}
  }
}
