import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/services/app_check_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('activateAppCheckIfSupported', () {
    test('не активирует App Check в rustore', () async {
      var calls = 0;
      await activateAppCheckIfSupported(
        storeConfig: const StoreConfig(channel: 'rustore'),
        activate: () async {
          calls++;
        },
        onError: (e, st) => fail('Unexpected error: $e'),
      );
      expect(calls, 0);
    });

    test('не активирует App Check в appGallery', () async {
      var calls = 0;
      await activateAppCheckIfSupported(
        storeConfig: const StoreConfig(channel: 'appGallery'),
        activate: () async {
          calls++;
        },
        onError: (e, st) => fail('Unexpected error: $e'),
      );
      expect(calls, 0);
    });

    test('активирует App Check в googlePlay', () async {
      var calls = 0;
      await activateAppCheckIfSupported(
        storeConfig: const StoreConfig(channel: 'google_play'),
        activate: () async {
          calls++;
        },
        onError: (e, st) => fail('Unexpected error: $e'),
      );
      expect(calls, 1);
    });

    test('изолирует ошибку активации App Check и передаёт её в onError', () async {
      Object? capturedError;
      StackTrace? capturedStack;

      await activateAppCheckIfSupported(
        storeConfig: const StoreConfig(channel: 'google_play'),
        activate: () async {
          throw StateError('Play Integrity unavailable');
        },
        onError: (e, st) {
          capturedError = e;
          capturedStack = st;
        },
      );

      expect(capturedError, isA<StateError>());
      expect(capturedStack, isNotNull);
    });
  });
}
