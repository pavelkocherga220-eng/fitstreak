import 'dart:async' show unawaited;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'error_reporter.dart';

/// Типизированные параметры, управляемые удалённо через Firebase Remote Config.
class RemoteConfigValues {
  final int freezePrice;
  final int xpBoostPrice;
  final int streakRepairCost;
  final bool rewardedAdsEnabled;
  final String paywallHeadline;
  final String paywallSubtitle;
  final int paywallTrialDays;
  final bool paywallShowLifetime;
  final bool paywallShowTrialTimeline;
  final bool winBackEnabled;

  const RemoteConfigValues({
    this.freezePrice = 100,
    this.xpBoostPrice = 150,
    this.streakRepairCost = 200,
    this.rewardedAdsEnabled = true,
    this.paywallHeadline = 'FitStreak Pro',
    this.paywallSubtitle = '',
    this.paywallTrialDays = 7,
    this.paywallShowLifetime = true,
    this.paywallShowTrialTimeline = true,
    this.winBackEnabled = true,
  });

  static const Map<String, Object> defaultsMap = {
    'freeze_price': 100,
    'xp_boost_price': 150,
    'streak_repair_cost': 200,
    'rewarded_ads_enabled': true,
    'paywall_headline': 'FitStreak Pro',
    'paywall_subtitle': '',
    'paywall_trial_days': 7,
    'paywall_show_lifetime': true,
    'paywall_show_trial_timeline': true,
    'win_back_enabled': true,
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
      await rc.activate();
      _applyConfig(rc);

      // Fetch updated config in the background so startup is never blocked
      // by poor or offline connectivity.
      unawaited(
        rc.fetchAndActivate().then((activated) {
          if (activated) _applyConfig(rc);
        }).catchError((Object e, StackTrace stack) {
          ErrorReporter.record(
            e,
            stack,
            reason: 'RemoteConfigService.backgroundFetch',
          );
        }),
      );
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'RemoteConfigService.init');
    }
  }

  static void _applyConfig(FirebaseRemoteConfig rc) {
    final headline = rc.getString('paywall_headline').trim();
    final subtitle = rc.getString('paywall_subtitle').trim();
    _current = RemoteConfigValues(
      freezePrice: rc.getInt('freeze_price').clamp(10, 5000),
      xpBoostPrice: rc.getInt('xp_boost_price').clamp(10, 5000),
      streakRepairCost: rc.getInt('streak_repair_cost').clamp(10, 5000),
      rewardedAdsEnabled: rc.getBool('rewarded_ads_enabled'),
      paywallHeadline: headline.isEmpty ? 'FitStreak Pro' : headline,
      paywallSubtitle: subtitle,
      paywallTrialDays: rc.getInt('paywall_trial_days').clamp(0, 30),
      paywallShowLifetime: rc.getBool('paywall_show_lifetime'),
      paywallShowTrialTimeline: rc.getBool('paywall_show_trial_timeline'),
      winBackEnabled: rc.getBool('win_back_enabled'),
    );
  }
}
