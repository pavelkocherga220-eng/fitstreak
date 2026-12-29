import 'package:fitstreak/services/secure_key_store.dart';

/// Deterministic in-memory [SecureKeyStore] for unit/widget tests.
class InMemorySecureKeyStore implements SecureKeyStore {
  final Map<String, String> values = {};
  int readCalls = 0;
  int writeCalls = 0;
  int deleteCalls = 0;

  /// Optional fault injection: throws on the first [failReadCount] reads.
  int failReadCount = 0;
  Object? readError;

  /// If true, every read throws [readError].
  bool alwaysFailReads = false;

  /// If true, every write throws [writeError].
  bool alwaysFailWrites = false;
  Object? writeError;

  @override
  Future<String?> read(String key) async {
    readCalls++;
    if (alwaysFailReads || readCalls <= failReadCount) {
      throw readError ?? StateError('Simulated Keystore read failure');
    }
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    writeCalls++;
    if (alwaysFailWrites) {
      throw writeError ?? StateError('Simulated Keystore write failure');
    }
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    deleteCalls++;
    values.remove(key);
  }
}
