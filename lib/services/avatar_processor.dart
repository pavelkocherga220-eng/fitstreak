import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_image_compress/flutter_image_compress.dart';

import 'error_reporter.dart';

const int kAvatarTargetSize = 128;
const int kAvatarMaxBytes = 20 * 1024;
const int kAvatarMaxBase64Length = 27 * 1024;
const List<int> kAvatarQualitySteps = [75, 65, 55, 45];

const String kAvatarMimeWebp = 'image/webp';
const String kAvatarMimeJpeg = 'image/jpeg';
const String kAvatarMimePng = 'image/png';

class AvatarCompressionException implements Exception {
  final String message;

  const AvatarCompressionException(this.message);

  @override
  String toString() => 'AvatarCompressionException: $message';
}

@immutable
class CompressedAvatar {
  final Uint8List bytes;
  final String mime;
  final String base64;
  final DateTime updatedAt;

  const CompressedAvatar({
    required this.bytes,
    required this.mime,
    required this.base64,
    required this.updatedAt,
  });
}

typedef AvatarEncoder = Future<Uint8List?> Function(
  Uint8List input, {
  required int size,
  required int quality,
  required bool webp,
});

/// Default native encoder backed by `flutter_image_compress` (no `UCropActivity`).
/// Explicitly sets `keepExif: false` so native compression strips EXIF/GPS metadata.
Future<Uint8List?> defaultAvatarEncoder(
  Uint8List input, {
  required int size,
  required int quality,
  required bool webp,
}) async {
  try {
    return await FlutterImageCompress.compressWithList(
      input,
      minWidth: size,
      minHeight: size,
      quality: quality,
      format: webp ? CompressFormat.webp : CompressFormat.jpeg,
      keepExif: false,
      autoCorrectionAngle: true,
    );
  } catch (e, stack) {
    ErrorReporter.record(
      e,
      stack,
      reason: 'avatar_processor.defaultAvatarEncoder(${webp ? 'webp' : 'jpeg'}:$quality)',
    );
    return null;
  }
}

/// Validates image format using magic bytes only (JPEG / PNG / WebP).
String? detectAvatarMime(Uint8List bytes) {
  if (bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF) {
    return kAvatarMimeJpeg;
  }
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47 &&
      bytes[4] == 0x0D &&
      bytes[5] == 0x0A &&
      bytes[6] == 0x1A &&
      bytes[7] == 0x0A) {
    return kAvatarMimePng;
  }
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 && // R
      bytes[1] == 0x49 && // I
      bytes[2] == 0x46 && // F
      bytes[3] == 0x46 && // F
      bytes[8] == 0x57 && // W
      bytes[9] == 0x45 && // E
      bytes[10] == 0x42 && // B
      bytes[11] == 0x50) {
    return kAvatarMimeWebp;
  }
  return null;
}

/// Strictly validates untrusted avatar base64 data (length, base64 syntax, raw byte cap,
/// JPEG/PNG/WebP magic bytes, and optional expected mime).
Uint8List? validateAvatarBase64(String? b64, {String? expectedMime}) {
  if (b64 == null) return null;
  final trimmed = b64.trim();
  if (trimmed.isEmpty || trimmed.length > kAvatarMaxBase64Length) {
    return null;
  }
  Uint8List bytes;
  try {
    bytes = base64Decode(trimmed);
  } on FormatException {
    return null;
  }
  if (bytes.isEmpty || bytes.length > kAvatarMaxBytes) {
    return null;
  }
  final detected = detectAvatarMime(bytes);
  if (detected == null) return null;
  if (expectedMime != null && expectedMime.isNotEmpty) {
    final normalized = expectedMime.trim().toLowerCase();
    if (normalized != detected) return null;
  }
  return bytes;
}

/// Strips EXIF / GPS / XMP / ICC / text metadata chunks from JPEG, WebP, and PNG bytes.
Uint8List stripExifAndMetadata(Uint8List bytes) {
  final mime = detectAvatarMime(bytes);
  switch (mime) {
    case kAvatarMimeJpeg:
      return _stripJpegMetadata(bytes);
    case kAvatarMimeWebp:
      return _stripWebpMetadata(bytes);
    case kAvatarMimePng:
      return _stripPngMetadata(bytes);
    default:
      return bytes;
  }
}

Uint8List _stripJpegMetadata(Uint8List bytes) {
  if (bytes.length < 4) return bytes;
  final out = BytesBuilder(copy: false);
  out.add(const [0xFF, 0xD8]); // SOI
  var i = 2;

  while (i < bytes.length) {
    if (bytes[i] != 0xFF) {
      // Malformed marker stream; copy remaining safely.
      out.add(Uint8List.sublistView(bytes, i));
      break;
    }
    // Skip padding 0xFF bytes.
    while (i < bytes.length && bytes[i] == 0xFF) {
      i++;
    }
    if (i >= bytes.length) break;
    final marker = bytes[i++];

    // Standalone markers without length field (EOI, RST0-RST7, TEM).
    if (marker == 0xD9) {
      out.add(const [0xFF, 0xD9]);
      break;
    }
    if (marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) {
      out.add([0xFF, marker]);
      continue;
    }
    // Start of Scan: copy marker and rest of entropy-coded stream verbatim.
    if (marker == 0xDA) {
      out.add([0xFF, marker]);
      out.add(Uint8List.sublistView(bytes, i));
      break;
    }
    if (i + 1 >= bytes.length) break;
    final segLen = (bytes[i] << 8) | bytes[i + 1];
    if (segLen < 2 || i + segLen > bytes.length) {
      out.add([0xFF, marker]);
      out.add(Uint8List.sublistView(bytes, i));
      break;
    }
    // Drop APP1 (EXIF/XMP), APP2 (ICC), APP13 (IPTC), COM (comments).
    final dropSegment = marker == 0xE1 ||
        marker == 0xE2 ||
        marker == 0xED ||
        marker == 0xFE;
    if (!dropSegment) {
      out.add([0xFF, marker]);
      out.add(Uint8List.sublistView(bytes, i, i + segLen));
    }
    i += segLen;
  }

  return out.toBytes();
}

Uint8List _stripWebpMetadata(Uint8List bytes) {
  if (bytes.length < 12) return bytes;
  final chunks = BytesBuilder(copy: false);
  var i = 12;

  while (i + 8 <= bytes.length) {
    final fourCc = String.fromCharCodes(bytes.sublist(i, i + 4));
    final chunkSize = bytes[i + 4] |
        (bytes[i + 5] << 8) |
        (bytes[i + 6] << 16) |
        (bytes[i + 7] << 24);
    final paddedSize = chunkSize.isOdd ? chunkSize + 1 : chunkSize;
    final chunkEnd = i + 8 + paddedSize;
    if (chunkSize < 0 || chunkEnd > bytes.length) {
      chunks.add(Uint8List.sublistView(bytes, i));
      break;
    }

    if (fourCc == 'EXIF' || fourCc == 'XMP ' || fourCc == 'ICCP') {
      i = chunkEnd;
      continue;
    }

    if (fourCc == 'VP8X' && chunkSize >= 1) {
      final copy = Uint8List.fromList(Uint8List.sublistView(bytes, i, chunkEnd));
      // Clear ICC (bit 5), EXIF (bit 3), and XMP (bit 2) flags.
      copy[8] = copy[8] & ~0x2C;
      chunks.add(copy);
    } else {
      chunks.add(Uint8List.sublistView(bytes, i, chunkEnd));
    }
    i = chunkEnd;
  }

  final body = chunks.toBytes();
  final riffSize = 4 + body.length;
  final out = BytesBuilder(copy: false);
  out.add(const [0x52, 0x49, 0x46, 0x46]); // RIFF
  out.add([
    riffSize & 0xFF,
    (riffSize >> 8) & 0xFF,
    (riffSize >> 16) & 0xFF,
    (riffSize >> 24) & 0xFF,
  ]);
  out.add(const [0x57, 0x45, 0x42, 0x50]); // WEBP
  out.add(body);
  return out.toBytes();
}

Uint8List _stripPngMetadata(Uint8List bytes) {
  if (bytes.length < 8) return bytes;
  final out = BytesBuilder(copy: false);
  out.add(Uint8List.sublistView(bytes, 0, 8));
  var i = 8;

  while (i + 12 <= bytes.length) {
    final len = (bytes[i] << 24) |
        (bytes[i + 1] << 16) |
        (bytes[i + 2] << 8) |
        bytes[i + 3];
    final type = String.fromCharCodes(bytes.sublist(i + 4, i + 8));
    final chunkEnd = i + 12 + len;
    if (len < 0 || chunkEnd > bytes.length) {
      out.add(Uint8List.sublistView(bytes, i));
      break;
    }
    const dropTypes = {'eXIf', 'tEXt', 'iTXt', 'zTXt', 'tIME'};
    if (!dropTypes.contains(type)) {
      out.add(Uint8List.sublistView(bytes, i, chunkEnd));
    }
    i = chunkEnd;
  }

  return out.toBytes();
}

/// Compresses an already 1:1 cropped image into `128×128 WebP` (quality 75 → 45),
/// falling back to JPEG (quality 75 → 45), strictly enforcing `≤20 KB` raw bytes
/// and `≤27 KB` base64 length, and stripping all EXIF/GPS metadata.
Future<CompressedAvatar> compressAvatarBytes(
  Uint8List rawBytes, {
  AvatarEncoder? encoder,
  DateTime? nowUtc,
}) async {
  final encode = encoder ?? defaultAvatarEncoder;
  final updatedAt = (nowUtc ?? DateTime.now().toUtc()).toUtc();

  for (final isWebp in const [true, false]) {
    for (final quality in kAvatarQualitySteps) {
      final encoded = await encode(
        rawBytes,
        size: kAvatarTargetSize,
        quality: quality,
        webp: isWebp,
      );
      if (encoded == null || encoded.isEmpty) continue;
      final cleaned = stripExifAndMetadata(encoded);
      final mime = detectAvatarMime(cleaned);
      if (mime == null || cleaned.length > kAvatarMaxBytes) continue;
      final b64 = base64Encode(cleaned);
      if (b64.length > kAvatarMaxBase64Length) continue;
      return CompressedAvatar(
        bytes: cleaned,
        mime: mime,
        base64: b64,
        updatedAt: updatedAt,
      );
    }
  }

  throw const AvatarCompressionException(
    'Unable to compress avatar within 20 KB / 27 KB base64 limit',
  );
}

/// Bounded in-memory LRU cache of validated avatar bytes keyed by `uid + avatar_updated_at`.
class AvatarLruCache {
  final int maxEntries;
  final LinkedHashMap<String, Uint8List> _entries =
      LinkedHashMap<String, Uint8List>();

  AvatarLruCache({this.maxEntries = 64}) : assert(maxEntries > 0);

  static String cacheKey(String uid, DateTime? updatedAt) =>
      '$uid|${updatedAt?.toUtc().millisecondsSinceEpoch ?? 0}';

  int get length => _entries.length;

  Uint8List? get(String uid, DateTime? updatedAt) {
    final key = cacheKey(uid, updatedAt);
    final existing = _entries.remove(key);
    if (existing == null) return null;
    // Re-insert to mark as most-recently-used.
    _entries[key] = existing;
    return existing;
  }

  void put(String uid, DateTime? updatedAt, Uint8List bytes) {
    final key = cacheKey(uid, updatedAt);
    _entries.remove(key);
    _entries[key] = bytes;
    while (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
  }

  Uint8List? getOrDecode({
    required String uid,
    required DateTime? updatedAt,
    required String? base64,
    String? expectedMime,
  }) {
    if (base64 == null || base64.isEmpty) return null;
    final cached = get(uid, updatedAt);
    if (cached != null) return cached;
    final decoded = validateAvatarBase64(base64, expectedMime: expectedMime);
    if (decoded == null) return null;
    put(uid, updatedAt, decoded);
    return decoded;
  }

  void invalidateUid(String uid) {
    final prefix = '$uid|';
    _entries.removeWhere((k, _) => k.startsWith(prefix));
  }

  void clear() {
    _entries.clear();
  }
}
