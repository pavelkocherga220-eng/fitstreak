import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import 'error_reporter.dart';
import 'storage_service.dart';

enum WorkoutMusicMode {
  tabata(
    'assets/audio/music/tabata.mp3',
    candidates: [
      'assets/audio/music/tabata',
      'assets/audio/music/hiit',
      'assets/audio/music_tabata',
    ],
  ),
  strength(
    'assets/audio/music/strength.mp3',
    candidates: [
      'assets/audio/music/strength',
      'assets/audio/music/power',
      'assets/audio/music_strength',
    ],
  ),
  classic(
    'assets/audio/music/cardio.mp3',
    candidates: [
      'assets/audio/music/cardio',
      'assets/audio/music/classic',
      'assets/audio/music_classic',
    ],
  ),
  yoga(
    'assets/audio/music/stretch.mp3',
    candidates: [
      'assets/audio/music/stretch',
      'assets/audio/music/yoga',
      'assets/audio/music_yoga',
    ],
  ),
  morning(
    'assets/audio/music/morning.mp3',
    candidates: [
      'assets/audio/music/morning',
      'assets/audio/music/warmup',
      'assets/audio/music_morning',
      'assets/audio/music/cardio',
      'assets/audio/music_classic',
    ],
  );

  final String assetPath;
  final List<String> candidates;

  const WorkoutMusicMode(this.assetPath, {required this.candidates});

  String label({required bool isRu}) {
    return switch (this) {
      WorkoutMusicMode.tabata => isRu ? 'Табата / HIIT' : 'Tabata / HIIT',
      WorkoutMusicMode.strength => isRu ? 'Силовая' : 'Strength',
      WorkoutMusicMode.classic => isRu ? 'Кардио / Классика' : 'Cardio / Classic',
      WorkoutMusicMode.yoga => isRu ? 'Растяжка' : 'Stretch & Mobility',
      WorkoutMusicMode.morning => isRu ? 'Утренняя зарядка' : 'Morning Energy',
    };
  }

  /// Подбирает музыкальный режим по режиму таймера, типу тренировки и названию урока.
  static WorkoutMusicMode fromWorkout({
    String? workoutMode,
    String? workoutType,
    String? lessonTitle,
    String? courseId,
  }) {
    final mode = (workoutMode ?? '').toLowerCase();
    final type = (workoutType ?? '').toLowerCase();
    final title = (lessonTitle ?? '').toLowerCase();
    final course = (courseId ?? '').toLowerCase();
    final all = '$mode $type $title $course';

    if (mode.contains('табат') ||
        mode.contains('tabata') ||
        all.contains('hiit') ||
        all.contains('интервал')) {
      return WorkoutMusicMode.tabata;
    }
    if (all.contains('утрен') ||
        all.contains('morning') ||
        all.contains('зарядк') ||
        all.contains('размин')) {
      return WorkoutMusicMode.morning;
    }
    if (type.contains('йог') ||
        type.contains('yoga') ||
        type.contains('растяж') ||
        type.contains('stretch') ||
        type.contains('mobility') ||
        all.contains('спин') ||
        all.contains('заминк')) {
      return WorkoutMusicMode.yoga;
    }
    if (type.contains('сил') ||
        type.contains('strength') ||
        type.contains('отжим') ||
        type.contains('пресс') ||
        all.contains('ног') ||
        all.contains('ягодиц')) {
      return WorkoutMusicMode.strength;
    }
    if (type.contains('кардио') || type.contains('cardio')) {
      return WorkoutMusicMode.classic;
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
    Future.microtask(_load);
  }

  Future<void> _load() async {
    if (WidgetsBinding.instance.runtimeType.toString().contains('Test')) {
      return;
    }
    try {
      final box = await StorageService.openPrefsBox();
      final saved = box.get(_storageKey) as bool?;
      if (saved != null) {
        state = saved;
        WorkoutMusicService.instance.setEnabled(saved);
      }
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'MusicEnabledNotifier._load');
    }
  }

  Future<void> setEnabled(bool enabled) async {
    if (state == enabled) return;
    state = enabled;
    await WorkoutMusicService.instance.setEnabled(enabled);
    try {
      final box = await StorageService.openPrefsBox();
      await box.put(_storageKey, enabled);
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'MusicEnabledNotifier.setEnabled',
      );
    }
  }

  Future<void> toggle() => setEnabled(!state);
}

/// Сервис фоновой музыки для тренировок с поддержкой 5 режимов и Audio Ducking.
class WorkoutMusicService {
  WorkoutMusicService._();
  static final WorkoutMusicService instance = WorkoutMusicService._();

  static const _supportedExts = ['.mp3', '.m4a', '.ogg', '.wav'];

  AudioPlayer? _player;
  Set<String>? _cachedAssets;
  bool _enabled = true;
  bool _isSessionActive = false;
  bool _isRestPhase = false;
  bool _isDucked = false;
  bool _isLoaded = false;
  WorkoutMusicMode _currentMode = WorkoutMusicMode.classic;
  Timer? _duckTimer;

  static const double _workVolume = 0.58;
  static const double _restVolume = 0.30;
  static const double _duckVolume = 0.16;

  bool get isEnabled => _enabled;
  bool get isSessionActive => _isSessionActive;
  WorkoutMusicMode get currentMode => _currentMode;

  AudioPlayer _ensurePlayer() {
    return _player ??= AudioPlayer(handleAudioSessionActivation: false);
  }

  Future<Set<String>> _loadManifestAssets() async {
    if (_cachedAssets != null && _cachedAssets!.isNotEmpty) {
      return _cachedAssets!;
    }
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final set = manifest.listAssets().toSet();
      if (set.isNotEmpty) _cachedAssets = set;
      return set;
    } catch (_) {
      return const <String>{};
    }
  }

  Future<String?> _resolveAssetForMode(WorkoutMusicMode mode) async {
    final assets = await _loadManifestAssets();
    if (assets.isEmpty) return mode.assetPath;

    // 1. Точное совпадение кандидатов для выбранного режима
    for (final base in mode.candidates) {
      for (final ext in _supportedExts) {
        final candidate = '$base$ext';
        if (assets.contains(candidate)) return candidate;
      }
    }

    // 2. Любой доступный трек в assets/audio/music/ как безопасный резерв
    final anyMusic = assets
        .where(
          (a) =>
              a.startsWith('assets/audio/music/') &&
              _supportedExts.any((ext) => a.toLowerCase().endsWith(ext)),
        )
        .toList()
      ..sort();
    if (anyMusic.isNotEmpty) return anyMusic.first;

    return null;
  }

  Future<void> setEnabled(bool enabled) async {
    _enabled = enabled;
    if (!enabled) {
      await pause();
    } else if (_isSessionActive) {
      if (_isLoaded) {
        await resume();
      } else {
        await start(_currentMode);
      }
    }
  }

  Future<void> switchMode(WorkoutMusicMode mode) async {
    _currentMode = mode;
    if (_enabled && _isSessionActive) {
      await start(mode);
    }
  }

  Future<void> start(WorkoutMusicMode mode) async {
    _currentMode = mode;
    _isSessionActive = true;
    _isRestPhase = false;
    _isDucked = false;
    _duckTimer?.cancel();
    if (!_enabled) return;

    try {
      final resolvedPath = await _resolveAssetForMode(mode);
      if (resolvedPath == null) {
        _isLoaded = false;
        ErrorReporter.log(
          'WorkoutMusicService: no music tracks found in assets/audio/music/',
        );
        return;
      }
      final player = _ensurePlayer();
      await player.stop();
      await player.setAsset(resolvedPath);
      await player.setLoopMode(LoopMode.one);
      _isLoaded = true;
      await _applyVolume();
      unawaited(player.play());
    } catch (e, stack) {
      _isLoaded = false;
      ErrorReporter.record(
        e,
        stack,
        reason: 'WorkoutMusicService.start(${mode.assetPath})',
      );
    }
  }

  Future<void> setRestPhase(bool isRest) async {
    if (_isRestPhase == isRest) return;
    _isRestPhase = isRest;
    await _applyVolume();
  }

  /// Временно приглушает музыку на время голосовой подсказки или сигнала.
  Future<void> duck({
    Duration duration = const Duration(milliseconds: 1900),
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
    _isSessionActive = false;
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