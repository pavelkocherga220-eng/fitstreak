import 'dart:async';
import 'dart:io' show HttpClient;
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show immutable, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:image_picker/image_picker.dart';

import 'avatar_processor.dart';
import 'backend_service.dart';
import 'error_reporter.dart';
import 'storage_service.dart';

const String kUserAvatarStorageKey = 'user_avatar_record';
const int kMaxDownloadAvatarBytes = 5 * 1024 * 1024;

/// Immutable metadata & inline bytes of the current user's profile photo.
/// Stored separately from `StreakState` (`fitstreak_data`), so it never bloats
/// progress backups (`fitstreak_data_backup`) or JSON exports.
///
/// When [base64] is `null` and [updatedAt] is non-null, the record represents a
/// delete **tombstone**: resetting to a preset sends `FieldValue.delete()` for
/// `avatar_b64` / `avatar_mime` while advancing `avatar_updated_at`.
@immutable
class AvatarRecord {
  final String? base64;
  final String? mime;
  final DateTime updatedAt;

  const AvatarRecord({
    this.base64,
    this.mime,
    required this.updatedAt,
  });

  factory AvatarRecord.tombstone(DateTime updatedAtUtc) => AvatarRecord(
        base64: null,
        mime: null,
        updatedAt: updatedAtUtc.toUtc(),
      );

  bool get isTombstone => base64 == null || base64!.isEmpty;
  bool get hasPhoto => !isTombstone;

  Map<String, dynamic> toJson() => {
        if (base64 != null) 'avatar_b64': base64,
        if (mime != null) 'avatar_mime': mime,
        'avatar_updated_at': updatedAt.toUtc().toIso8601String(),
      };

  static DateTime? parseTimestamp(dynamic raw) {
    if (raw is Timestamp) return raw.toDate().toUtc();
    if (raw is DateTime) return raw.toUtc();
    if (raw is String) return DateTime.tryParse(raw)?.toUtc();
    if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw, isUtc: true);
    return null;
  }

  static AvatarRecord? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final updatedAt = parseTimestamp(map['avatar_updated_at']);
    if (updatedAt == null) return null;
    final b64 = map['avatar_b64'] as String?;
    final mime = map['avatar_mime'] as String?;
    if (b64 != null && b64.isNotEmpty) {
      if (validateAvatarBase64(b64, expectedMime: mime) == null) {
        return null;
      }
      return AvatarRecord(base64: b64, mime: mime, updatedAt: updatedAt);
    }
    return AvatarRecord.tombstone(updatedAt);
  }
}

/// Builds a Firestore field patch for inline avatar storage.
/// For a tombstone record, emits `FieldValue.delete()` for `avatar_b64` and `avatar_mime`
/// while preserving the newer `avatar_updated_at` timestamp.
Map<String, dynamic> buildAvatarFirestorePatch(
  AvatarRecord record, {
  bool isCreate = false,
}) {
  final ts = Timestamp.fromDate(record.updatedAt.toUtc());
  if (record.isTombstone) {
    return {
      if (!isCreate) 'avatar_b64': FieldValue.delete(),
      if (!isCreate) 'avatar_mime': FieldValue.delete(),
      'avatar_updated_at': ts,
    };
  }
  return {
    'avatar_b64': record.base64,
    'avatar_mime': record.mime,
    'avatar_updated_at': ts,
  };
}

abstract class AvatarCloudSync {
  Future<void> pushAvatar({
    required String uid,
    required AvatarRecord record,
  });

  Future<AvatarRecord?> fetchAvatar(String uid);
}

class FirestoreAvatarCloudSync implements AvatarCloudSync {
  const FirestoreAvatarCloudSync();

  @override
  Future<void> pushAvatar({
    required String uid,
    required AvatarRecord record,
  }) async {
    if (Firebase.apps.isEmpty || uid.isEmpty) return;
    final db = FirebaseFirestore.instance;
    final userRef = db.collection('users').doc(uid);

    try {
      await userRef.set(
        buildAvatarFirestorePatch(record, isCreate: false),
        SetOptions(merge: true),
      );
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'FirestoreAvatarCloudSync.pushUserAvatar',
      );
    }

    if (!BackendService.useCloudFunctions) {
      try {
        await db.collection('leaderboard').doc(uid).set(
          buildAvatarFirestorePatch(record, isCreate: false),
          SetOptions(merge: true),
        );
      } catch (e, stack) {
        ErrorReporter.record(
          e,
          stack,
          reason: 'FirestoreAvatarCloudSync.pushLeaderboardAvatar',
        );
      }
    }
  }

  @override
  Future<AvatarRecord?> fetchAvatar(String uid) async {
    if (Firebase.apps.isEmpty || uid.isEmpty) return null;
    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      if (!doc.exists || doc.data() == null) return null;
      return AvatarRecord.fromJson(doc.data());
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'FirestoreAvatarCloudSync.fetchAvatar',
      );
      return null;
    }
  }
}

/// Thin injectable wrapper over `image_picker` (Android Photo Picker + camera intent,
/// zero `READ_MEDIA_IMAGES` / `CAMERA` manifest permissions).
abstract class ImagePickerGateway {
  Future<Uint8List?> pickImageBytes({required ImageSource source});
}

class PluginImagePickerGateway implements ImagePickerGateway {
  final ImagePicker _picker;

  PluginImagePickerGateway({ImagePicker? picker})
      : _picker = picker ?? ImagePicker();

  @override
  Future<Uint8List?> pickImageBytes({required ImageSource source}) async {
    final file = await _picker.pickImage(
      source: source,
      maxWidth: 1024,
      maxHeight: 1024,
      requestFullMetadata: false,
    );
    if (file == null) return null;
    return file.readAsBytes();
  }
}

typedef PhotoUrlDownloader = Future<Uint8List?> Function(String url);

/// Default safe downloader for manual Google `photoURL` import in `googlePlay`.
/// Strictly rejects non-HTTPS URLs and enforces timeout + 5 MB max body size.
Future<Uint8List?> defaultPhotoUrlDownloader(String url) async {
  if (kIsWeb) return null;
  final uri = Uri.tryParse(url);
  if (uri == null || uri.scheme != 'https') return null;

  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final request = await client.getUrl(uri).timeout(const Duration(seconds: 8));
    final response = await request.close().timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) return null;
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response) {
      builder.add(chunk);
      if (builder.length > kMaxDownloadAvatarBytes) {
        return null;
      }
    }
    final bytes = builder.takeBytes();
    return detectAvatarMime(bytes) == null ? null : bytes;
  } catch (e, stack) {
    ErrorReporter.record(
      e,
      stack,
      reason: 'avatar_service.defaultPhotoUrlDownloader',
    );
    return null;
  } finally {
    client.close(force: true);
  }
}

class AvatarNotifier extends StateNotifier<AvatarRecord?> {
  final Future<Box<dynamic>> Function() _openSecureBox;
  final AvatarCloudSync _cloudSync;
  final AvatarLruCache _cache;
  final AvatarEncoder _encoder;
  final DateTime Function() _nowUtc;
  final Completer<void> _ready = Completer<void>();

  Future<void> get ready => _ready.future;

  AvatarNotifier({
    Future<Box<dynamic>> Function()? openSecureBox,
    AvatarCloudSync? cloudSync,
    AvatarLruCache? cache,
    AvatarEncoder? encoder,
    DateTime Function()? nowUtc,
  })  : _openSecureBox = openSecureBox ?? StorageService.openSecureBox,
        _cloudSync = cloudSync ?? const FirestoreAvatarCloudSync(),
        _cache = cache ?? AvatarLruCache(),
        _encoder = encoder ?? defaultAvatarEncoder,
        _nowUtc = nowUtc ?? (() => DateTime.now().toUtc()),
        super(null) {
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final box = await _openSecureBox();
      final record = AvatarRecord.fromJson(box.get(kUserAvatarStorageKey));
      if (mounted && state == null && record != null) {
        state = record;
      }
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'AvatarNotifier._load');
    } finally {
      if (!_ready.isCompleted) _ready.complete();
    }
  }

  Future<void> _persist(AvatarRecord? record) async {
    final box = await _openSecureBox();
    if (record == null) {
      await box.delete(kUserAvatarStorageKey);
    } else {
      await box.put(kUserAvatarStorageKey, record.toJson());
    }
  }

  /// Compresses already-cropped square image bytes to `128×128 WebP` (fallback JPEG),
  /// saves separately in `fitstreak_secure`, invalidates LRU cache, and pushes inline to cloud.
  Future<AvatarRecord?> setAvatar(Uint8List croppedBytes, {String? uid}) async {
    await ready;
    final compressed = await compressAvatarBytes(
      croppedBytes,
      encoder: _encoder,
      nowUtc: _nowUtc(),
    );
    final record = AvatarRecord(
      base64: compressed.base64,
      mime: compressed.mime,
      updatedAt: compressed.updatedAt,
    );
    await _persist(record);
    if (uid != null && uid.isNotEmpty) {
      _cache.invalidateUid(uid);
      _cache.put(uid, record.updatedAt, compressed.bytes);
    }
    if (mounted) state = record;
    if (uid != null && uid.isNotEmpty) {
      await _cloudSync.pushAvatar(uid: uid, record: record);
    }
    return record;
  }

  /// Clears the custom photo and writes a timestamp tombstone so stale devices
  /// cannot resurrect the deleted photo during sync.
  Future<void> resetToPreset({String? uid}) async {
    await ready;
    final current = state;
    final now = _nowUtc().toUtc();
    final nextTimestamp = (current != null && !now.isAfter(current.updatedAt))
        ? current.updatedAt.add(const Duration(milliseconds: 1))
        : now;
    final tombstone = AvatarRecord.tombstone(nextTimestamp);

    await _persist(tombstone);
    if (uid != null && uid.isNotEmpty) {
      _cache.invalidateUid(uid);
    }
    if (mounted) state = tombstone;
    if (uid != null && uid.isNotEmpty) {
      await _cloudSync.pushAvatar(uid: uid, record: tombstone);
    }
  }

  /// Last-write-wins reconciliation between local avatar/tombstone and Firestore document fields.
  Future<void> reconcileWithCloud({
    required String uid,
    String? cloudB64,
    String? cloudMime,
    DateTime? cloudUpdatedAt,
  }) async {
    await ready;
    final local = state;
    final remoteUpdated = cloudUpdatedAt?.toUtc();

    AvatarRecord? remote;
    if (remoteUpdated != null) {
      if (cloudB64 != null && cloudB64.isNotEmpty) {
        if (validateAvatarBase64(cloudB64, expectedMime: cloudMime) != null) {
          remote = AvatarRecord(
            base64: cloudB64,
            mime: cloudMime,
            updatedAt: remoteUpdated,
          );
        }
      } else {
        remote = AvatarRecord.tombstone(remoteUpdated);
      }
    }

    if (remote == null && local == null) return;

    if (remote != null &&
        (local == null || remote.updatedAt.isAfter(local.updatedAt))) {
      await _persist(remote);
      if (uid.isNotEmpty) _cache.invalidateUid(uid);
      if (mounted) state = remote;
      return;
    }

    if (local != null &&
        (remote == null || local.updatedAt.isAfter(remote.updatedAt))) {
      if (uid.isNotEmpty) {
        await _cloudSync.pushAvatar(uid: uid, record: local);
      }
    }
  }

  /// Wipes local avatar storage and LRU cache (called by `AccountCleanupService.onClearAvatar`).
  Future<void> clearLocal() async {
    await ready;
    await _persist(null);
    _cache.clear();
    if (mounted) state = null;
  }
}

final avatarLruCacheProvider = Provider<AvatarLruCache>(
  (ref) => AvatarLruCache(),
);

final avatarCloudSyncProvider = Provider<AvatarCloudSync>(
  (ref) => const FirestoreAvatarCloudSync(),
);

final avatarEncoderProvider = Provider<AvatarEncoder>(
  (ref) => defaultAvatarEncoder,
);

final imagePickerGatewayProvider = Provider<ImagePickerGateway>(
  (ref) => PluginImagePickerGateway(),
);

final photoUrlDownloaderProvider = Provider<PhotoUrlDownloader>(
  (ref) => defaultPhotoUrlDownloader,
);

final userAvatarProvider =
    StateNotifierProvider<AvatarNotifier, AvatarRecord?>((ref) {
  final storage = ref.read(storageServiceProvider);
  return AvatarNotifier(
    openSecureBox: storage.openSecure,
    cloudSync: ref.read(avatarCloudSyncProvider),
    cache: ref.read(avatarLruCacheProvider),
    encoder: ref.read(avatarEncoderProvider),
  );
});
