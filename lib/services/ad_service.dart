import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart'
    show debugPrint, kDebugMode, kIsWeb, kReleaseMode, visibleForTesting;
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../config/store_config.dart';

/// Обёртка над AdMob Rewarded Ads (только добровольный просмотр за кристаллы).
class AdService {
  static const String _prodRewardedId =
      String.fromEnvironment('ADMOB_REWARDED_ANDROID_ID');

  // Официальный тестовый ID Google AdMob для Android Rewarded Video
  static const String _testRewardedId = 'ca-app-pub-3940256099942544/5224354917';

  static const Duration loadTimeout = Duration(seconds: 15);

  /// Resolves the rewarded ad unit ID.
  /// Returns `null` in release mode when [prodId] is empty so release builds
  /// never silently fall back to Google's test ad unit ID.
  @visibleForTesting
  static String? resolveAdUnitId({
    required bool isReleaseMode,
    bool isDebugMode = false,
    String prodId = _prodRewardedId,
  }) {
    if (isReleaseMode) {
      return prodId.isEmpty ? null : prodId;
    }
    if (!isDebugMode && prodId.isNotEmpty) {
      return prodId;
    }
    return _testRewardedId;
  }

  /// Awaits an ad load callback up to [timeout], disposing late-loaded ads.
  @visibleForTesting
  static Future<T?> loadWithTimeout<T>({
    required Future<void> Function(
      void Function(T ad) onLoaded,
      void Function() onFailed,
    ) startLoad,
    required void Function(T ad) disposeAd,
    Duration timeout = loadTimeout,
  }) async {
    final completer = Completer<T?>();
    try {
      await startLoad(
        (ad) {
          if (!completer.isCompleted) {
            completer.complete(ad);
          } else {
            disposeAd(ad);
          }
        },
        () {
          if (!completer.isCompleted) completer.complete(null);
        },
      );
    } catch (e) {
      debugPrint('AdMob load exception: $e');
      if (!completer.isCompleted) completer.complete(null);
    }

    return completer.future.timeout(
      timeout,
      onTimeout: () {
        if (!completer.isCompleted) completer.complete(null);
        return null;
      },
    );
  }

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

    final adUnitId = resolveAdUnitId(
      isReleaseMode: kReleaseMode,
      isDebugMode: kDebugMode,
    );
    if (adUnitId == null) {
      const msg =
          'AdMob ADMOB_REWARDED_ANDROID_ID is missing in release build; skipping ad.';
      debugPrint(msg);
      try {
        if (Firebase.apps.isNotEmpty) {
          await FirebaseCrashlytics.instance.log(msg);
        }
      } catch (_) {}
      return false;
    }

    await init();

    final ad = await loadWithTimeout<RewardedAd>(
      startLoad: (onLoaded, onFailed) => RewardedAd.load(
        adUnitId: adUnitId,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: onLoaded,
          onAdFailedToLoad: (err) {
            debugPrint('AdMob load error: $err');
            onFailed();
          },
        ),
      ),
      disposeAd: (ad) => ad.dispose(),
    );
    if (ad == null) return false;

    final showCompleter = Completer<bool>();
    var rewarded = false;

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        if (!showCompleter.isCompleted) showCompleter.complete(rewarded);
      },
      onAdFailedToShowFullScreenContent: (ad, err) {
        debugPrint('AdMob show error: $err');
        ad.dispose();
        if (!showCompleter.isCompleted) showCompleter.complete(false);
      },
    );

    try {
      await ad.show(
        onUserEarnedReward: (_, _) {
          rewarded = true;
        },
      );
    } catch (e) {
      debugPrint('AdMob show exception: $e');
      ad.dispose();
      if (!showCompleter.isCompleted) showCompleter.complete(false);
    }

    return showCompleter.future;
  }
}
