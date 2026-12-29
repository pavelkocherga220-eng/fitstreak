import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_tts/flutter_tts.dart';

import 'error_reporter.dart';
import 'storage_service.dart';

/// Голосовые подсказки во время тренировки.
/// Автоматически переключает язык (ru-RU / en-US) и приглушает стороннюю музыку
/// (Spotify / Яндекс.Музыка) через временный Audio Focus (gainTransientMayDuck),
/// не ставя её на паузу.
class VoiceService {
  VoiceService._();
  static final VoiceService instance = VoiceService._();

  static const _key = 'voice_enabled';

  final FlutterTts _tts = FlutterTts();
  AudioSession? _audioSession;
  Timer? _focusReleaseTimer;

  bool _ready = false;
  bool _initTried = false;
  bool _enabled = true;
  bool _loaded = false;
  String _languageCode = 'ru';
  String _appliedTtsLocale = '';

  bool get enabled => _enabled;
  String get languageCode => _languageCode;

  String get _ttsLocale => _languageCode == 'en' ? 'en-US' : 'ru-RU';

  Future<void> load() async {
    if (_loaded) return;
    try {
      final box = await StorageService.openPrefsBox();
      _enabled = (box.get(_key) as bool?) ?? true;
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'VoiceService.load');
    }
    _loaded = true;
  }

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    if (!value) await stop();
    try {
      final box = await StorageService.openPrefsBox();
      await box.put(_key, value);
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'VoiceService.setEnabled');
    }
  }

  /// Обновляет язык голосового тренера ('ru' или 'en').
  Future<void> setLanguageCode(String? code) async {
    final normalized = code == 'en' ? 'en' : 'ru';
    if (_languageCode == normalized) return;
    _languageCode = normalized;
    if (_ready) {
      try {
        await _tts.setLanguage(_ttsLocale);
        _appliedTtsLocale = _ttsLocale;
      } catch (e, stack) {
        ErrorReporter.record(e, stack, reason: 'VoiceService.setLanguageCode');
      }
    }
  }

  Future<void> _configureAudioDucking() async {
    if (kIsWeb || _audioSession != null) return;
    try {
      final session = await AudioSession.instance;
      await session.configure(
        const AudioSessionConfiguration(
          avAudioSessionCategory: AVAudioSessionCategory.playback,
          avAudioSessionCategoryOptions:
              AVAudioSessionCategoryOptions.duckOthers,
          avAudioSessionMode: AVAudioSessionMode.spokenAudio,
          androidAudioAttributes: AndroidAudioAttributes(
            contentType: AndroidAudioContentType.speech,
            usage: AndroidAudioUsage.assistanceNavigationGuidance,
          ),
          androidAudioFocusGainType:
              AndroidAudioFocusGainType.gainTransientMayDuck,
          androidWillPauseWhenDucked: false,
        ),
      );
      _audioSession = session;
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'VoiceService._configureAudioDucking',
      );
    }
  }

  Future<void> _releaseAudioFocus() async {
    _focusReleaseTimer?.cancel();
    _focusReleaseTimer = null;
    if (kIsWeb || _audioSession == null) return;
    try {
      await _audioSession!.setActive(false);
    } catch (_) {}
  }

  Future<void> _init() async {
    if (_initTried) return;
    _initTried = true;
    try {
      await _configureAudioDucking();
      _tts.setCompletionHandler(() => unawaited(_releaseAudioFocus()));
      _tts.setCancelHandler(() => unawaited(_releaseAudioFocus()));
      _tts.setErrorHandler((_) => unawaited(_releaseAudioFocus()));
      await _tts.setLanguage(_ttsLocale);
      _appliedTtsLocale = _ttsLocale;
      await _tts.setSpeechRate(0.5);
      await _tts.setVolume(1.0);
      _ready = true;
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'VoiceService._init');
    }
  }

  Future<void> speak(String text, {String? languageCode}) async {
    if (!_enabled || text.trim().isEmpty) return;
    try {
      if (languageCode != null) {
        _languageCode = languageCode == 'en' ? 'en' : 'ru';
      }
      await _init();
      if (!_ready) return;
      if (_appliedTtsLocale != _ttsLocale) {
        await _tts.setLanguage(_ttsLocale);
        _appliedTtsLocale = _ttsLocale;
      }
      if (!kIsWeb && _audioSession != null) {
        try {
          await _audioSession!.setActive(true);
        } catch (_) {}
      }
      // Страховочный таймер на случай, если движок TTS не прислал completionHandler
      _focusReleaseTimer?.cancel();
      _focusReleaseTimer = Timer(
        const Duration(seconds: 4),
        () => unawaited(_releaseAudioFocus()),
      );
      await _tts.speak(text);
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'VoiceService.speak');
      await _releaseAudioFocus();
    }
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
    await _releaseAudioFocus();
  }
}