import 'package:fitstreak/services/pro_cache_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/in_memory_secure_key_store.dart';

void main() {
  late InMemorySecureKeyStore keyStore;
  late DateTime now;
  late ProCacheService cache;

  setUp(() {
    keyStore = InMemorySecureKeyStore();
    now = DateTime.utc(2026, 12, 29, 12, 0, 0);
    cache = ProCacheService(
      keyStore: keyStore,
      nowProvider: () => now,
    );
  });

  test('stores and reads back valid Pro cache bound to uid and storeChannel', () async {
    await cache.write(
      isPro: true,
      uid: 'uid_abc',
      storeChannel: 'rustore',
    );

    final entry = await cache.read(
      expectedUid: 'uid_abc',
      expectedStoreChannel: 'rustore',
    );
    expect(entry, isNotNull);
    expect(entry!.isPro, isTrue);
    expect(entry.uid, 'uid_abc');
    expect(entry.storeChannel, 'rustore');
  });

  test('returns null when uid or storeChannel mismatches (account switch isolation)', () async {
    await cache.write(
      isPro: true,
      uid: 'uid_1',
      storeChannel: 'rustore',
    );

    expect(
      await cache.read(expectedUid: 'uid_2', expectedStoreChannel: 'rustore'),
      isNull,
    );
    expect(
      await cache.read(expectedUid: null, expectedStoreChannel: 'rustore'),
      isNull,
    );
    expect(
      await cache.read(expectedUid: 'uid_1', expectedStoreChannel: 'google_play'),
      isNull,
    );
  });

  test('expires after 7-day offline TTL', () async {
    await cache.write(
      isPro: true,
      uid: 'uid_ttl',
      storeChannel: 'rustore',
    );

    // 6d 23h 59m -> still valid
    now = now.add(const Duration(days: 7) - const Duration(minutes: 1));
    expect(
      await cache.read(expectedUid: 'uid_ttl', expectedStoreChannel: 'rustore'),
      isNotNull,
    );

    // 7d + 1s -> expired
    now = now.add(const Duration(minutes: 1, seconds: 1));
    expect(
      await cache.read(expectedUid: 'uid_ttl', expectedStoreChannel: 'rustore'),
      isNull,
    );
  });

  test('rejects cache when device clock rolled back more than 1 hour', () async {
    await cache.write(
      isPro: true,
      uid: 'uid_clock',
      storeChannel: 'google_play',
    );

    // Roll back 59 minutes -> tolerated (NTP jitter / DST).
    now = now.subtract(const Duration(minutes: 59));
    expect(
      await cache.read(expectedUid: 'uid_clock', expectedStoreChannel: 'google_play'),
      isNotNull,
    );

    // Roll back 61 minutes -> rejected!
    now = now.subtract(const Duration(minutes: 2));
    expect(
      await cache.read(expectedUid: 'uid_clock', expectedStoreChannel: 'google_play'),
      isNull,
    );
  });

  test('preload exposes cached isPro synchronously and clear wipes it', () async {
    await cache.write(
      isPro: true,
      uid: 'uid_pre',
      storeChannel: 'rustore',
    );

    final preloaded = await cache.preload(
      uid: 'uid_pre',
      storeChannel: 'rustore',
    );
    expect(preloaded, isTrue);
    expect(cache.preloadedIsPro, isTrue);

    await cache.clear();
    expect(
      await cache.read(expectedUid: 'uid_pre', expectedStoreChannel: 'rustore'),
      isNull,
    );
    expect(
      await cache.preload(uid: 'uid_pre', storeChannel: 'rustore'),
      isFalse,
    );
    expect(cache.preloadedIsPro, isFalse);
  });

  test('corrupt JSON payload safely returns null', () async {
    keyStore.values[ProCacheService.cacheKey] = '{not valid json';
    expect(
      await cache.read(expectedUid: 'uid_x', expectedStoreChannel: 'rustore'),
      isNull,
    );
  });
}
