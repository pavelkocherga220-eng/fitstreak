import 'package:fitstreak/services/icon_skin_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(IconSkinService.channelName);

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('IconSkin domain rules', () {
    test('fromId resolves all 8 skins and falls back to classic', () {
      expect(IconSkin.values.length, 8);
      expect(IconSkin.fromId('classic'), IconSkin.classic);
      expect(IconSkin.fromId('dark_athlete'), IconSkin.darkAthlete);
      expect(IconSkin.fromId('fire_streak'), IconSkin.fireStreak);
      expect(IconSkin.fromId('gold_champion'), IconSkin.goldChampion);
      expect(IconSkin.fromId('emerald_pulse'), IconSkin.emeraldPulse);
      expect(IconSkin.fromId('arctic_ice'), IconSkin.arcticIce);
      expect(IconSkin.fromId('neon_indigo'), IconSkin.neonIndigo);
      expect(IconSkin.fromId('streak_society'), IconSkin.streakSociety);
      expect(IconSkin.fromId('unknown'), IconSkin.classic);
      expect(IconSkin.fromId(null), IconSkin.classic);
      expect(IconSkin.fromCosmeticId('skin_emerald_pulse'), IconSkin.emeraldPulse);
      expect(IconSkin.fromCosmeticId('skin_arctic_ice'), IconSkin.arcticIce);
      expect(IconSkin.fromCosmeticId('skin_neon_indigo'), IconSkin.neonIndigo);
      expect(
        IconSkin.fromCosmeticId('skin_streak_society'),
        IconSkin.streakSociety,
      );
      expect(IconSkin.fromCosmeticId('unknown'), isNull);
    });

    test('streakSociety skin is reward-only and stays unlocked forever once earned', () {
      expect(IconSkin.streakSociety.requiresStreakSociety, isTrue);
      expect(IconSkin.streakSociety.requiresPurchase, isFalse);
      expect(
        IconSkin.streakSociety.isUnlocked(
          streakCount: 100,
          hasProAccess: true,
          streakSocietyUnlocked: false,
        ),
        isFalse,
      );
      expect(
        IconSkin.streakSociety.isUnlocked(
          streakCount: 0,
          hasProAccess: false,
          streakSocietyUnlocked: true,
        ),
        isTrue,
      );
      expect(
        IconSkin.streakSociety.isUnlocked(
          streakCount: 0,
          hasProAccess: false,
          ownedIconSkinIds: const ['streak_society'],
        ),
        isTrue,
      );
    });

    test('purchasable Wave 2 skins unlock only when owned', () {
      for (final skin in [
        IconSkin.emeraldPulse,
        IconSkin.arcticIce,
        IconSkin.neonIndigo,
      ]) {
        expect(skin.requiresPurchase, isTrue);
        expect(
          skin.isUnlocked(streakCount: 100, hasProAccess: true),
          isFalse,
        );
        expect(
          skin.isUnlocked(
            streakCount: 0,
            hasProAccess: false,
            ownedIconSkinIds: [skin.id],
          ),
          isTrue,
        );
        expect(
          skin.isUnlocked(
            streakCount: 0,
            hasProAccess: false,
            ownedCosmetics: [skin.cosmeticId!],
          ),
          isTrue,
        );
      }
    });

    test('unlock rules gate fireStreak at 7 days and goldChampion on hasProAccess',
        () {
      expect(
        IconSkin.classic.isUnlocked(streakCount: 0, hasProAccess: false),
        isTrue,
      );
      expect(
        IconSkin.darkAthlete.isUnlocked(streakCount: 0, hasProAccess: false),
        isTrue,
      );
      expect(
        IconSkin.fireStreak.isUnlocked(streakCount: 6, hasProAccess: false),
        isFalse,
      );
      expect(
        IconSkin.fireStreak.isUnlocked(streakCount: 7, hasProAccess: false),
        isTrue,
      );
      expect(
        IconSkin.goldChampion.isUnlocked(streakCount: 0, hasProAccess: false),
        isFalse,
      );
      expect(
        IconSkin.goldChampion.isUnlocked(streakCount: 0, hasProAccess: true),
        isTrue,
      );
    });
  });

  group('IconSkinService MethodChannel contract', () {
    test('getActiveSkin returns skin from native channel and falls back on MissingPluginException',
        () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'getActiveSkin');
        return 'fire_streak';
      });

      final service = IconSkinService(channel: channel);
      expect(await service.getActiveSkin(), IconSkin.fireStreak);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        throw MissingPluginException('not registered');
      });
      expect(await service.getActiveSkin(), IconSkin.classic);
    });

    test('ensureInvariant calls native channel and falls back to classic safely',
        () async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return 'dark_athlete';
      });

      final service = IconSkinService(channel: channel);
      expect(await service.ensureInvariant(), IconSkin.darkAthlete);
      expect(calls.single.method, 'ensureInvariant');

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        throw MissingPluginException('not registered');
      });
      expect(await service.ensureInvariant(), IconSkin.classic);
    });

    test('setActiveSkin sends skinId and rethrows PlatformException', () async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return 'gold_champion';
      });

      final service = IconSkinService(channel: channel);
      final updated = await service.setActiveSkin(IconSkin.goldChampion);
      expect(updated, IconSkin.goldChampion);
      expect(calls.single.method, 'setActiveSkin');
      expect(calls.single.arguments, {'skinId': 'gold_champion'});

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'switch_failed', message: 'Launcher busy');
      });
      await expectLater(
        service.setActiveSkin(IconSkin.darkAthlete),
        throwsA(isA<PlatformException>()),
      );
    });
  });
}
