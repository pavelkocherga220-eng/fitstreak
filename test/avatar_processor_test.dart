import 'dart:convert';
import 'dart:typed_data';

import 'package:fitstreak/services/avatar_processor.dart';
import 'package:flutter_test/flutter_test.dart';

/// Builds a minimal valid JPEG byte stream optionally containing an APP1 EXIF segment
/// (e.g. GPS/camera metadata payload) and a COM comment segment.
Uint8List _buildSyntheticJpeg({
  Uint8List? exifPayload,
  String? comment,
  int entropyLength = 16,
}) {
  final out = BytesBuilder();
  // SOI
  out.add(const [0xFF, 0xD8]);
  // APP0 (JFIF) - should be preserved
  final app0Payload = Uint8List.fromList([
    0x4A, 0x46, 0x49, 0x46, 0x00, 0x01, 0x01, 0x00,
    0x00, 0x01, 0x00, 0x01, 0x00, 0x00,
  ]);
  final app0Len = app0Payload.length + 2;
  out.add([0xFF, 0xE0, (app0Len >> 8) & 0xFF, app0Len & 0xFF]);
  out.add(app0Payload);

  // Optional APP1 (EXIF) - MUST be stripped
  if (exifPayload != null) {
    final len = exifPayload.length + 2;
    out.add([0xFF, 0xE1, (len >> 8) & 0xFF, len & 0xFF]);
    out.add(exifPayload);
  }

  // Optional COM comment - MUST be stripped
  if (comment != null) {
    final cBytes = utf8.encode(comment);
    final len = cBytes.length + 2;
    out.add([0xFF, 0xFE, (len >> 8) & 0xFF, len & 0xFF]);
    out.add(cBytes);
  }

  // SOS + entropy + EOI
  out.add(const [0xFF, 0xDA, 0x00, 0x08, 0x01, 0x01, 0x00, 0x00, 0x3F, 0x00]);
  out.add(List<int>.filled(entropyLength, 0x42));
  out.add(const [0xFF, 0xD9]);
  return out.toBytes();
}

/// Builds a minimal WebP container with optional EXIF / XMP / ICCP chunks.
Uint8List _buildSyntheticWebp({
  bool includeExif = false,
  bool includeXmp = false,
  int vp8PayloadLength = 16,
}) {
  final chunks = BytesBuilder();

  void addChunk(String fourCc, Uint8List payload) {
    chunks.add(ascii.encode(fourCc));
    final len = payload.length;
    chunks.add([
      len & 0xFF,
      (len >> 8) & 0xFF,
      (len >> 16) & 0xFF,
      (len >> 24) & 0xFF,
    ]);
    chunks.add(payload);
    if (len.isOdd) chunks.addByte(0x00);
  }

  if (includeExif || includeXmp) {
    // VP8X chunk with EXIF (bit 3) and/or XMP (bit 2) flags set.
    final flags = (includeExif ? 0x08 : 0) | (includeXmp ? 0x04 : 0);
    addChunk(
      'VP8X',
      Uint8List.fromList([flags, 0, 0, 0, 127, 0, 0, 127, 0, 0]),
    );
  }

  addChunk('VP8 ', Uint8List.fromList(List<int>.filled(vp8PayloadLength, 0x11)));

  if (includeExif) {
    addChunk('EXIF', Uint8List.fromList(utf8.encode('GPS_LAT=55.7558')));
  }
  if (includeXmp) {
    addChunk('XMP ', Uint8List.fromList(utf8.encode('<x:xmpmeta>secret</x:xmpmeta>')));
  }

  final body = chunks.toBytes();
  final riffSize = 4 + body.length;
  final out = BytesBuilder();
  out.add(ascii.encode('RIFF'));
  out.add([
    riffSize & 0xFF,
    (riffSize >> 8) & 0xFF,
    (riffSize >> 16) & 0xFF,
    (riffSize >> 24) & 0xFF,
  ]);
  out.add(ascii.encode('WEBP'));
  out.add(body);
  return out.toBytes();
}

/// Builds a minimal PNG byte stream with optional eXIf and tEXt chunks.
Uint8List _buildSyntheticPng({bool includeExif = false, bool includeText = false}) {
  final out = BytesBuilder();
  out.add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);

  void addChunk(String type, Uint8List data) {
    final len = data.length;
    out.add([
      (len >> 24) & 0xFF,
      (len >> 16) & 0xFF,
      (len >> 8) & 0xFF,
      len & 0xFF,
    ]);
    out.add(ascii.encode(type));
    out.add(data);
    out.add(const [0x00, 0x00, 0x00, 0x00]); // dummy CRC
  }

  addChunk('IHDR', Uint8List(13));
  if (includeExif) {
    addChunk('eXIf', Uint8List.fromList(utf8.encode('GPS_LON=37.6173')));
  }
  if (includeText) {
    addChunk('tEXt', Uint8List.fromList(utf8.encode('Author\x00Secret')));
  }
  addChunk('IDAT', Uint8List.fromList(const [1, 2, 3, 4]));
  addChunk('IEND', Uint8List(0));
  return out.toBytes();
}

void main() {
  group('detectAvatarMime & validateAvatarBase64', () {
    test('detects JPEG, PNG, and WebP magic bytes and rejects unknown payloads', () {
      expect(detectAvatarMime(_buildSyntheticJpeg()), kAvatarMimeJpeg);
      expect(detectAvatarMime(_buildSyntheticPng()), kAvatarMimePng);
      expect(detectAvatarMime(_buildSyntheticWebp()), kAvatarMimeWebp);
      expect(detectAvatarMime(Uint8List.fromList(utf8.encode('<html>bad</html>'))), isNull);
      expect(detectAvatarMime(Uint8List.fromList(const [0x00, 0x01])), isNull);
    });

    test('validateAvatarBase64 accepts valid WebP/JPEG/PNG within limit', () {
      final webp = _buildSyntheticWebp(vp8PayloadLength: 100);
      final b64 = base64Encode(webp);
      final decoded = validateAvatarBase64(b64, expectedMime: kAvatarMimeWebp);
      expect(decoded, isNotNull);
      expect(decoded, equals(webp));
    });

    test('validateAvatarBase64 rejects oversized base64, invalid base64, mismatched mime, and non-image magic bytes', () {
      // Oversized base64 (> 27 KB)
      final hugeWebp = _buildSyntheticWebp(vp8PayloadLength: kAvatarMaxBytes + 2048);
      expect(validateAvatarBase64(base64Encode(hugeWebp)), isNull);

      // Slightly over raw 20 KB byte limit even if somehow checked
      final rawOverLimit = _buildSyntheticWebp(vp8PayloadLength: kAvatarMaxBytes + 1);
      expect(validateAvatarBase64(base64Encode(rawOverLimit)), isNull);

      // Bad base64 string
      expect(validateAvatarBase64('!!!not-base64!!!'), isNull);

      // Non-image payload encoded as valid base64
      expect(validateAvatarBase64(base64Encode(utf8.encode('not an image'))), isNull);

      // Empty / null
      expect(validateAvatarBase64(null), isNull);
      expect(validateAvatarBase64(''), isNull);

      // Mismatched expectedMime
      final jpegB64 = base64Encode(_buildSyntheticJpeg());
      expect(validateAvatarBase64(jpegB64, expectedMime: kAvatarMimeWebp), isNull);
      expect(validateAvatarBase64(jpegB64, expectedMime: kAvatarMimeJpeg), isNotNull);
    });
  });

  group('stripExifAndMetadata', () {
    test('strips APP1 EXIF/GPS and COM segments from JPEG while preserving APP0 and image data', () {
      final exif = Uint8List.fromList(utf8.encode('Exif\x00\x00GPS_LAT=55.7558_LON=37.6173'));
      final jpeg = _buildSyntheticJpeg(exifPayload: exif, comment: 'SECRET_COMMENT');
      expect(utf8.decode(jpeg, allowMalformed: true), contains('GPS_LAT'));
      expect(utf8.decode(jpeg, allowMalformed: true), contains('SECRET_COMMENT'));

      final cleaned = stripExifAndMetadata(jpeg);
      final cleanedStr = utf8.decode(cleaned, allowMalformed: true);
      expect(detectAvatarMime(cleaned), kAvatarMimeJpeg);
      expect(cleanedStr, isNot(contains('GPS_LAT')));
      expect(cleanedStr, isNot(contains('SECRET_COMMENT')));
      expect(cleanedStr, contains('JFIF'));
    });

    test('strips EXIF and XMP chunks from WebP and clears VP8X metadata flags', () {
      final webp = _buildSyntheticWebp(includeExif: true, includeXmp: true);
      expect(utf8.decode(webp, allowMalformed: true), contains('GPS_LAT'));
      expect(utf8.decode(webp, allowMalformed: true), contains('xmpmeta'));

      final cleaned = stripExifAndMetadata(webp);
      final cleanedStr = utf8.decode(cleaned, allowMalformed: true);
      expect(detectAvatarMime(cleaned), kAvatarMimeWebp);
      expect(cleanedStr, isNot(contains('GPS_LAT')));
      expect(cleanedStr, isNot(contains('xmpmeta')));
      expect(cleanedStr, isNot(contains('EXIF')));
      expect(cleanedStr, isNot(contains('XMP ')));
    });

    test('strips eXIf and tEXt chunks from PNG', () {
      final png = _buildSyntheticPng(includeExif: true, includeText: true);
      expect(utf8.decode(png, allowMalformed: true), contains('GPS_LON'));
      expect(utf8.decode(png, allowMalformed: true), contains('Author'));

      final cleaned = stripExifAndMetadata(png);
      final cleanedStr = utf8.decode(cleaned, allowMalformed: true);
      expect(detectAvatarMime(cleaned), kAvatarMimePng);
      expect(cleanedStr, isNot(contains('GPS_LON')));
      expect(cleanedStr, isNot(contains('Author')));
    });
  });

  group('compressAvatarBytes', () {
    test('steps WebP quality from 75 down to 45 until <= 20 KB and strips metadata', () async {
      final attempts = <String>[];
      final result = await compressAvatarBytes(
        Uint8List.fromList([1, 2, 3]),
        nowUtc: DateTime.utc(2026, 12, 29, 10, 0),
        encoder: (input, {required size, required quality, required webp}) async {
          expect(size, kAvatarTargetSize);
          attempts.add('${webp ? 'webp' : 'jpeg'}:$quality');
          if (webp && quality > 55) {
            return _buildSyntheticWebp(vp8PayloadLength: kAvatarMaxBytes + 4096);
          }
          return _buildSyntheticWebp(includeExif: true, vp8PayloadLength: 1024);
        },
      );

      expect(attempts, ['webp:75', 'webp:65', 'webp:55']);
      expect(result.mime, kAvatarMimeWebp);
      expect(result.bytes.length, lessThanOrEqualTo(kAvatarMaxBytes));
      expect(result.base64.length, lessThanOrEqualTo(kAvatarMaxBase64Length));
      expect(utf8.decode(result.bytes, allowMalformed: true), isNot(contains('GPS_LAT')));
      expect(result.updatedAt, DateTime.utc(2026, 12, 29, 10, 0));
    });

    test('falls back to JPEG when all WebP attempts exceed limit or fail', () async {
      final attempts = <String>[];
      final result = await compressAvatarBytes(
        Uint8List.fromList([1, 2, 3]),
        encoder: (input, {required size, required quality, required webp}) async {
          attempts.add('${webp ? 'webp' : 'jpeg'}:$quality');
          if (webp) {
            return _buildSyntheticWebp(vp8PayloadLength: kAvatarMaxBytes + 5000);
          }
          if (quality == 75) {
            return _buildSyntheticJpeg(entropyLength: kAvatarMaxBytes + 2000);
          }
          return _buildSyntheticJpeg(
            exifPayload: Uint8List.fromList(utf8.encode('GPS=secret')),
            entropyLength: 2048,
          );
        },
      );

      expect(attempts, [
        'webp:75',
        'webp:65',
        'webp:55',
        'webp:45',
        'jpeg:75',
        'jpeg:65',
      ]);
      expect(result.mime, kAvatarMimeJpeg);
      expect(result.bytes.length, lessThanOrEqualTo(kAvatarMaxBytes));
      expect(utf8.decode(result.bytes, allowMalformed: true), isNot(contains('GPS=secret')));
    });

    test('throws AvatarCompressionException if neither WebP nor JPEG fits within limit', () async {
      await expectLater(
        () => compressAvatarBytes(
          Uint8List.fromList([1, 2, 3]),
          encoder: (input, {required size, required quality, required webp}) async =>
              _buildSyntheticWebp(vp8PayloadLength: kAvatarMaxBytes + 4000),
        ),
        throwsA(isA<AvatarCompressionException>()),
      );
    });
  });

  group('AvatarLruCache', () {
    test('caches by uid + avatar_updated_at, evicts LRU, and supports invalidation', () {
      final cache = AvatarLruCache(maxEntries: 2);
      final t1 = DateTime.utc(2026, 1, 1, 12, 0);
      final t2 = DateTime.utc(2026, 1, 2, 12, 0);
      final b1 = _buildSyntheticWebp(vp8PayloadLength: 16);
      final b2 = _buildSyntheticWebp(vp8PayloadLength: 32);
      final b3 = _buildSyntheticWebp(vp8PayloadLength: 48);

      final v1 = cache.getOrDecode(
        uid: 'u1',
        updatedAt: t1,
        base64: base64Encode(b1),
      );
      expect(v1, equals(b1));
      expect(cache.length, 1);

      // Same uid + updatedAt hits cache even if base64 string changed (deterministic key).
      final v1Cached = cache.getOrDecode(
        uid: 'u1',
        updatedAt: t1,
        base64: base64Encode(b2),
      );
      expect(v1Cached, equals(b1));

      // New updatedAt creates a new entry.
      final v2 = cache.getOrDecode(
        uid: 'u2',
        updatedAt: t1,
        base64: base64Encode(b2),
      );
      expect(v2, equals(b2));
      expect(cache.length, 2);

      // Touch u1 to make it MRU before inserting u3 (so u2 should be evicted).
      expect(cache.get('u1', t1), equals(b1));
      cache.getOrDecode(uid: 'u3', updatedAt: t2, base64: base64Encode(b3));
      expect(cache.length, 2);
      expect(cache.get('u2', t1), isNull);
      expect(cache.get('u1', t1), equals(b1));
      expect(cache.get('u3', t2), equals(b3));

      // Invalidate u1 removes it cleanly.
      cache.invalidateUid('u1');
      expect(cache.get('u1', t1), isNull);
      expect(cache.length, 1);
    });
  });
}
