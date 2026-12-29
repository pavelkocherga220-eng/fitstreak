import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/streak_cloud_sync.dart';
import 'package:fitstreak/services/avatar_processor.dart';
import 'package:fitstreak/services/avatar_service.dart';
import 'package:fitstreak/services/storage_service.dart';
import 'package:fitstreak/services/streak_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

Uint8List _fakeWebp([int payloadLen = 32]) {
  final bodyLen = 12 + payloadLen;
  final riffSize = 4 + bodyLen;
  final out = BytesBuilder();
  out.add(ascii.encode('RIFF'));
  out.add([
    riffSize & 0xFF,
    (riffSize >> 8) & 0xFF,
    (riffSize >> 16) & 0xFF,
    (riffSize >> 24) & 0xFF,
  ]);
  out.add(ascii.encode('WEBP'));
  out.add(ascii.encode('VP8 '));
  out.add([
    payloadLen & 0xFF,
    (payloadLen >> 8) & 0xFF,
    (payloadLen >> 16) & 0xFF,
    (payloadLen >> 24) & 0xFF,
  ]);
  out.add(List<int>.filled(payloadLen, 0x2A));
  return out.toBytes();
}

class _FakeAvatarCloudSync implements AvatarCloudSync {
  final List<({String uid, AvatarRecord record})> pushes = [];
  AvatarRecord? remoteRecord;

  @override
  Future<void> pushAvatar({
    required String uid,
    required AvatarRecord record,
  }) async {
    pushes.add((uid: uid, record: record));
    remoteRecord = record;
  }

  @override
  Future<AvatarRecord?> fetchAvatar(String uid) async => remoteRecord;
}

void main() {
  late Directory tempDir;
  late Box<dynamic> secureBox;
  late _FakeAvatarCloudSync cloud;
  late AvatarLruCache cache;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('fitstreak_avatar_test_');
    Hive.init(tempDir.path);
    secureBox = await Hive.openBox<dynamic>(StorageService.secureBoxName);
    cloud = _FakeAvatarCloudSync();
    cache = AvatarLruCache(maxEntries: 8);
  });

  tearDown(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  AvatarNotifier createNotifier({DateTime Function()? clockFn}) {
    final nowFn = clockFn ?? () => DateTime.utc(2026, 12, 29, 12, 0);
    return AvatarNotifier(
      openSecureBox: () async => secureBox,
      cloudSync: cloud,
      cache: cache,
      encoder: (input, {required size, required quality, required webp}) async =>
          _fakeWebp(64),
      nowUtc: nowFn,
    );
  }

  test('setAvatar stores bytes separately from fitstreak_data and backup/export JSON', () async {
    final repo = StreakRepository(openBox: () async => secureBox);
    const state = StreakState(userName: 'Атлет', xp: 420);
    await repo.writeStateWithBackup(state.toJson());
    await repo.writeStateWithBackup(state.copyWith(xp: 500).toJson());

    final notifier = createNotifier();
    await notifier.ready;
    final record = await notifier.setAvatar(_fakeWebp(128), uid: 'u1');

    expect(record, isNotNull);
    expect(record!.isTombstone, isFalse);
    expect(record.mime, kAvatarMimeWebp);
    expect(record.base64, isNotNull);

    // Separate key in fitstreak_secure.
    expect(secureBox.get(kUserAvatarStorageKey), isNotNull);

    // Main progress JSON, backup JSON, and cloud payload MUST NOT contain avatar_b64/avatar_mime.
    final mainJson = jsonEncode(secureBox.get(StreakRepository.stateKey));
    final backupJson = jsonEncode(secureBox.get(StreakRepository.backupKey));
    final cloudPayload = StreakCloudSync.buildClientCloudPayload(
      state,
      isCreate: true,
      includeEconomy: true,
    );
    expect(mainJson, isNot(contains('avatar_b64')));
    expect(backupJson, isNot(contains('avatar_b64')));
    expect(cloudPayload.containsKey('avatar_b64'), isFalse);
    expect(cloudPayload.containsKey('avatar_mime'), isFalse);

    // Inline cloud push happened with full record.
    expect(cloud.pushes, hasLength(1));
    expect(cloud.pushes.first.uid, 'u1');
    expect(cloud.pushes.first.record.base64, record.base64);
    expect(cloud.pushes.first.record.mime, kAvatarMimeWebp);
    expect(cloud.pushes.first.record.updatedAt, DateTime.utc(2026, 12, 29, 12, 0));
  });

  test('resetToPreset stores tombstone, invalidates LRU cache, and sends FieldValue.delete patch', () async {
    var now = DateTime.utc(2026, 12, 29, 12, 0);
    final notifier = createNotifier(clockFn: () => now);
    await notifier.ready;

    final saved = await notifier.setAvatar(_fakeWebp(64), uid: 'u1');
    cache.getOrDecode(
      uid: 'u1',
      updatedAt: saved!.updatedAt,
      base64: saved.base64,
    );
    expect(cache.length, 1);

    // Reset 5 minutes later -> tombstone with newer timestamp.
    now = DateTime.utc(2026, 12, 29, 12, 5);
    await notifier.resetToPreset(uid: 'u1');

    expect(notifier.state, isNotNull);
    expect(notifier.state!.isTombstone, isTrue);
    expect(notifier.state!.base64, isNull);
    expect(notifier.state!.mime, isNull);
    expect(notifier.state!.updatedAt, now);
    expect(cache.length, 0);

    // Last push is tombstone.
    final lastPush = cloud.pushes.last;
    expect(lastPush.record.isTombstone, isTrue);

    // Firestore patch must delete avatar_b64 & avatar_mime and update avatar_updated_at.
    final deletePatch = buildAvatarFirestorePatch(lastPush.record);
    expect(deletePatch['avatar_b64'], equals(FieldValue.delete()));
    expect(deletePatch['avatar_mime'], equals(FieldValue.delete()));
    expect(deletePatch['avatar_updated_at'], isA<Timestamp>());
    expect(
      (deletePatch['avatar_updated_at'] as Timestamp).toDate().toUtc(),
      now,
    );

    final uploadPatch = buildAvatarFirestorePatch(saved);
    expect(uploadPatch['avatar_b64'], saved.base64);
    expect(uploadPatch['avatar_mime'], kAvatarMimeWebp);
    expect(uploadPatch['avatar_updated_at'], isA<Timestamp>());
  });

  test('reconcileWithCloud applies newer tombstone and never resurrects deleted avatar from stale device', () async {
    final tOld = DateTime.utc(2026, 12, 29, 10, 0);
    final tTombstone = DateTime.utc(2026, 12, 29, 11, 0);
    final tNew = DateTime.utc(2026, 12, 29, 12, 0);

    var now = tOld;
    final notifier = createNotifier(clockFn: () => now);
    await notifier.ready;

    final oldPhoto = await notifier.setAvatar(_fakeWebp(40), uid: 'u1');
    cloud.pushes.clear();

    // 1. Newer cloud tombstone clears local photo on this stale device.
    await notifier.reconcileWithCloud(
      uid: 'u1',
      cloudB64: null,
      cloudMime: null,
      cloudUpdatedAt: tTombstone,
    );
    expect(notifier.state!.isTombstone, isTrue);
    expect(notifier.state!.updatedAt, tTombstone);
    expect(cloud.pushes, isEmpty);

    // 2. Stale cloud photo from before the tombstone must NOT resurrect the photo!
    // Instead, local newer tombstone is pushed back to cloud.
    await notifier.reconcileWithCloud(
      uid: 'u1',
      cloudB64: oldPhoto!.base64,
      cloudMime: oldPhoto.mime,
      cloudUpdatedAt: tOld,
    );
    expect(notifier.state!.isTombstone, isTrue);
    expect(notifier.state!.updatedAt, tTombstone);
    expect(cloud.pushes, hasLength(1));
    expect(cloud.pushes.first.record.isTombstone, isTrue);

    // 3. A newer valid cloud photo replaces the tombstone.
    final freshB64 = base64Encode(_fakeWebp(48));
    await notifier.reconcileWithCloud(
      uid: 'u1',
      cloudB64: freshB64,
      cloudMime: kAvatarMimeWebp,
      cloudUpdatedAt: tNew,
    );
    expect(notifier.state!.isTombstone, isFalse);
    expect(notifier.state!.base64, freshB64);
    expect(notifier.state!.updatedAt, tNew);
  });

  test('clearLocal removes avatar record from fitstreak_secure and clears LRU cache', () async {
    final notifier = createNotifier();
    await notifier.ready;
    final saved = await notifier.setAvatar(_fakeWebp(32), uid: 'u1');
    cache.put('u1', saved!.updatedAt, _fakeWebp(32));

    await notifier.clearLocal();

    expect(notifier.state, isNull);
    expect(secureBox.get(kUserAvatarStorageKey), isNull);
    expect(cache.length, 0);
  });
}
