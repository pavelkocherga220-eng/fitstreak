import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Abstraction over platform secure key-value storage (Android Keystore / iOS Keychain).
/// Keeps storage encryption and Pro cache deterministically testable without real Keystore.
abstract class SecureKeyStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Production implementation backed by `flutter_secure_storage` v10+.
/// Uses RSA OAEP + AES-GCM ciphers by default with `resetOnError: false`
/// so OEM Keystore hiccups never silently wipe the encryption key or Pro cache.
class FlutterSecureKeyStore implements SecureKeyStore {
  final FlutterSecureStorage _storage;

  const FlutterSecureKeyStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(
                resetOnError: false,
                storageNamespace: 'fitstreak_secure_keys',
              ),
            );

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

final secureKeyStoreProvider = Provider<SecureKeyStore>(
  (ref) => const FlutterSecureKeyStore(),
);
