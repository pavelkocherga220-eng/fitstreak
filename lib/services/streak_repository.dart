import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'storage_service.dart';

final streakRepositoryProvider = Provider<StreakRepository>(
  (ref) => StreakRepository(),
);

/// Encapsulates Hive persistence operations for [StreakNotifier].
class StreakRepository {
  static const String stateKey = 'fitstreak_data';
  static const String backupKey = 'fitstreak_data_backup';
  static const String prevOwnerKey = 'fitstreak_data_prev_owner';
  static const String ownerKey = 'owner_uid';
  static const String proFreezesMonthKey = 'pro_freezes_granted_month';

  final Future<Box<dynamic>> Function() _openBox;

  StreakRepository({Future<Box<dynamic>> Function()? openBox})
      : _openBox = openBox ?? StorageService.openSecureBox;

  Future<dynamic> readRawState() async {
    final box = await _openBox();
    return box.get(stateKey);
  }

  Future<dynamic> readBackupState() async {
    final box = await _openBox();
    return box.get(backupKey);
  }

  /// Stores raw unparsed state in [backupKey] without overwriting [stateKey].
  Future<void> writeBackupState(dynamic raw) async {
    final box = await _openBox();
    await box.put(backupKey, raw);
  }

  /// Backs up any existing [stateKey] payload to [backupKey], then writes [stateJson].
  Future<void> writeStateWithBackup(Map<String, dynamic> stateJson) async {
    final box = await _openBox();
    final existing = box.get(stateKey);
    if (existing != null) {
      await box.put(backupKey, existing);
    }
    await box.put(stateKey, stateJson);
  }

  Future<String?> readLastOwner() async {
    final box = await _openBox();
    return box.get(ownerKey) as String?;
  }

  Future<void> writeLastOwner(String uid) async {
    final box = await _openBox();
    await box.put(ownerKey, uid);
  }

  /// Copies the current [stateKey] payload (or [raw] if supplied) into [prevOwnerKey].
  Future<void> writePrevOwnerBackup([dynamic raw]) async {
    final box = await _openBox();
    final data = raw ?? box.get(stateKey);
    await box.put(prevOwnerKey, data);
  }

  Future<String?> readProFreezesMonth() async {
    final box = await _openBox();
    return box.get(proFreezesMonthKey) as String?;
  }

  Future<void> writeProFreezesMonth(String monthKey) async {
    final box = await _openBox();
    await box.put(proFreezesMonthKey, monthKey);
  }

  Future<void> clearAll({bool clearOwner = true}) async {
    final box = await _openBox();
    await box.delete(stateKey);
    await box.delete(backupKey);
    await box.delete(prevOwnerKey);
    await box.delete(proFreezesMonthKey);
    if (clearOwner) {
      await box.delete(ownerKey);
    }
  }
}
