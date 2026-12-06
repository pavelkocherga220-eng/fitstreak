import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;

/// Типизированные параметры, управляемые удалённо через Firebase Remote Config.
class RemoteConfigValues {
  final int freezePrice;
  final int xpBoostPrice;
  final int streakRepairCost;
  final bool rewardedAdsEnabled;
  final String paywallHeadline;

  const RemoteConfigValues({
    this.freezePrice = 100,
    this.xpBoostPrice = 150,
    this.streakRepairCost = 200,
    this.rewardedAdsEnabled = true,
    this.paywallHeadline = 'FitStreak Pro',
  });

  static const Map<String, Object> defaultsMap = {
    'freeze_price': 100,
    'xp_boost_price': 150,
    'streak_repair_cost': 200,
    'rewarded_ads_enabled': true,
    'paywall_headline': 'FitStreak Pro',
  };
}

/// Инициализация и чтение Firebase Remote Config с безопасными дефолтами.
class RemoteConfigService {
  static RemoteConfigValues _current = const RemoteConfigValues();
  static RemoteConfigValues get current => _current;

  static Future<void> init() async {
    if (kIsWeb || Firebase.apps.isEmpty) return;
    try {
      final rc = FirebaseRemoteConfig.instance;
      await rc.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 10),
          minimumFetchInterval: const Duration(hours: 6),
        ),
      );
      await rc.setDefaults(RemoteConfigValues.defaultsMap);
      await rc.fetchAndActivate();

      _current = RemoteConfigValues(
        freezePrice: rc.getInt('freeze_price').clamp(10, 5000),
        xpBoostPrice: rc.getInt('xp_boost_price').clamp(10, 5000),
        streakRepairCost: rc.getInt('streak_repair_cost').clamp(10, 5000),
        rewardedAdsEnabled: rc.getBool('rewarded_ads_enabled'),
        paywallHeadline: rc.getString('paywall_headline').trim().isEmpty
            ? 'FitStreak Pro'
            : rc.getString('paywall_headline').trim(),
      );
    } catch (e) {
      debugPrint('RemoteConfig init error: $e');
    }
  }
}
