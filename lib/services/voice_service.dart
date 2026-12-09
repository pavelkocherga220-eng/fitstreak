import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'storage_service.dart';

/// Голосовые подсказки во время интервальной тренировки.
/// Автоматически переключает язык движка TTS между ru-RU и en-US.
class VoiceService {
  VoiceService._();
  static final VoiceService instance = VoiceService._();

  static const _key = 'voice_enabled';

  final FlutterTts _tts = FlutterTts();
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
      final box = await StorageService.open();
      _enabled = (box.get(_key) as bool?) ?? true;
    } catch (e) {
      debugPrint('voice load error: $e');
    }
    _loaded = true;
  }

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    if (!value) await stop();
    try {
      final box = await StorageService.open();
      await box.put(_key, value);
    } catch (e) {
      debugPrint('voice save error: $e');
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
      } catch (e) {
        debugPrint('tts setLanguage error: $e');
      }
    }
  }

  Future<void> _init() async {
    if (_initTried) return;
    _initTried = true;
    try {
      await _tts.setLanguage(_ttsLocale);
      _appliedTtsLocale = _ttsLocale;
      await _tts.setSpeechRate(0.5);
      await _tts.setVolume(1.0);
      _ready = true;
    } catch (e) {
      debugPrint('tts init error: $e');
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
      await _tts.speak(text);
    } catch (e) {
      debugPrint('tts speak error: $e');
    }
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}