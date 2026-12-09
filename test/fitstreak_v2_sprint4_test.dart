import 'package:flutter_test/flutter_test.dart';

import 'package:fitstreak/services/voice_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Спринт 4: VoiceService + OS Audio Ducking', () {
    test('безопасно переключает языки ru/en и не падает при speak/stop без TTS-плагина', () async {
      final voice = VoiceService.instance;

      await voice.setLanguageCode('en');
      expect(voice.languageCode, 'en');

      await voice.setLanguageCode('ru');
      expect(voice.languageCode, 'ru');

      await voice.setLanguageCode('de');
      expect(voice.languageCode, 'ru');

      await voice.speak('Test cue', languageCode: 'en');
      expect(voice.languageCode, 'en');

      await voice.stop();
    });
  });
}