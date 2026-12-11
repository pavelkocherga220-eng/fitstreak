import 'dart:async';
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../config/store_config.dart';

/// Обёртка над AdMob Rewarded Ads (только добровольный просмотр за кристаллы).
class AdService {
  static const String _prodRewardedId =
      String.fromEnvironment('ADMOB_REWARDED_ANDROID_ID');

  // Официальный тестовый ID Google AdMob для Android Rewarded Video
  static const String _testRewardedId = 'ca-app-pub-3940256099942544/5224354917';

  static String get _adUnitId =>
      (!kDebugMode && _prodRewardedId.isNotEmpty)
          ? _prodRewardedId
          : _testRewardedId;

  static bool _initialized = false;

  static Future<void> init() async {
    if (kIsWeb || !StoreConfig.adsSupported || _initialized) return;
    try {
      await MobileAds.instance.initialize();
      _initialized = true;
    } catch (e) {
      debugPrint('AdMob init error: $e');
    }
  }

  /// Загружает и показывает Rewarded-видео. Возвращает true, если награда заработана.
  static Future<bool> showRewardedAd() async {
    if (kIsWeb || !StoreConfig.adsSupported) return false;
    await init();

    final completer = Completer<bool>();
    var rewarded = false;

    try {
      await RewardedAd.load(
        adUnitId: _adUnitId,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            ad.fullScreenContentCallback = FullScreenContentCallback(
              onAdDismissedFullScreenContent: (ad) {
                ad.dispose();
                if (!completer.isCompleted) completer.complete(rewarded);
              },
              onAdFailedToShowFullScreenContent: (ad, err) {
                debugPrint('AdMob show error: $err');
                ad.dispose();
                if (!completer.isCompleted) completer.complete(false);
              },
            );
            ad.show(
              onUserEarnedReward: (_, _) {
                rewarded = true;
              },
            );
          },
          onAdFailedToLoad: (err) {
            debugPrint('AdMob load error: $err');
            if (!completer.isCompleted) completer.complete(false);
          },
        ),
      );
    } catch (e) {
      debugPrint('AdMob exception: $e');
      if (!completer.isCompleted) completer.complete(false);
    }

    return completer.future.timeout(
      const Duration(seconds: 20),
      onTimeout: () => false,
    );
  }
}
