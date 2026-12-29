import 'dart:async';

import 'package:flutter/foundation.dart'
    show kDebugMode, kIsWeb, kReleaseMode, visibleForTesting;
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../config/store_config.dart';
import 'error_reporter.dart';

/// Мост к Google UMP SDK и MobileAds, позволяющий тестировать GDPR-флоу без нативного канала.
@visibleForTesting
abstract class AdConsentDelegate {
  Future<void> requestConsentInfoUpdate(ConsentRequestParameters params);
  Future<FormError?> loadAndShowConsentFormIfRequired();
  Future<bool> canRequestAds();
  Future<PrivacyOptionsRequirementStatus> getPrivacyOptionsRequirementStatus();
  Future<FormError?> showPrivacyOptionsForm();
  Future<void> initializeMobileAds();
}

class _PlatformAdConsentDelegate implements AdConsentDelegate {
  const _PlatformAdConsentDelegate();

  @override
  Future<void> requestConsentInfoUpdate(ConsentRequestParameters params) {
    final completer = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      params,
      () {
        if (!completer.isCompleted) completer.complete();
      },
      (FormError error) {
        if (!completer.isCompleted) completer.completeError(error);
      },
    );
    return completer.future;
  }

  @override
  Future<FormError?> loadAndShowConsentFormIfRequired() {
    final completer = Completer<FormError?>();
    ConsentForm.loadAndShowConsentFormIfRequired((FormError? formError) {
      if (!completer.isCompleted) completer.complete(formError);
    });
    return completer.future;
  }

  @override
  Future<bool> canRequestAds() => ConsentInformation.instance.canRequestAds();

  @override
  Future<PrivacyOptionsRequirementStatus> getPrivacyOptionsRequirementStatus() =>
      ConsentInformation.instance.getPrivacyOptionsRequirementStatus();

  @override
  Future<FormError?> showPrivacyOptionsForm() {
    final completer = Completer<FormError?>();
    ConsentForm.showPrivacyOptionsForm((FormError? formError) {
      if (!completer.isCompleted) completer.complete(formError);
    });
    return completer.future;
  }

  @override
  Future<void> initializeMobileAds() => MobileAds.instance.initialize();
}

/// Обёртка над AdMob Rewarded Ads (только добровольный просмотр за кристаллы)
/// с обязательным сбором согласия через Google UMP SDK (GDPR) перед инициализацией.
class AdService {
  static const String _prodRewardedId =
      String.fromEnvironment('ADMOB_REWARDED_ANDROID_ID');

  // Официальный тестовый ID Google AdMob для Android Rewarded Video
  static const String _testRewardedId = 'ca-app-pub-3940256099942544/5224354917';

  static const Duration loadTimeout = Duration(seconds: 15);
  static const Duration consentTimeout = Duration(seconds: 10);

  static bool _initialized = false;
  static bool _consentFlowCompleted = false;
  static bool _canRequestAds = false;
  static bool _privacyOptionsRequired = false;
  static AdConsentDelegate _delegate = const _PlatformAdConsentDelegate();
  static bool? _adsSupportedOverride;

  static bool get _isAdsSupported =>
      _adsSupportedOverride ?? StoreConfig.fromEnvironment().adsSupported;

  static bool get isPrivacyOptionsRequired => _privacyOptionsRequired;

  @visibleForTesting
  static void configureForTest({
    AdConsentDelegate? delegate,
    bool? adsSupportedOverride,
  }) {
    _delegate = delegate ?? const _PlatformAdConsentDelegate();
    _adsSupportedOverride = adsSupportedOverride;
  }

  @visibleForTesting
  static void resetForTest() {
    _initialized = false;
    _consentFlowCompleted = false;
    _canRequestAds = false;
    _privacyOptionsRequired = false;
    _delegate = const _PlatformAdConsentDelegate();
    _adsSupportedOverride = null;
  }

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
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'AdService.loadWithTimeout');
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

  /// Запрашивает обновление статуса согласия (Google UMP) и при необходимости
  /// показывает форму согласия. Возвращает `true`, если разрешено запрашивать рекламу.
  static Future<bool> gatherConsent({
    Duration timeout = consentTimeout,
  }) async {
    if (kIsWeb || !_isAdsSupported) return false;

    try {
      await _delegate
          .requestConsentInfoUpdate(ConsentRequestParameters())
          .timeout(timeout);
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'AdService.umpUpdate');
    }

    try {
      final formError =
          await _delegate.loadAndShowConsentFormIfRequired().timeout(timeout);
      if (formError != null) {
        ErrorReporter.record(
          formError,
          StackTrace.current,
          reason: 'AdService.umpForm(${formError.errorCode})',
        );
      }
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'AdService.umpForm');
    }

    var canRequest = false;
    try {
      canRequest = await _delegate.canRequestAds().timeout(timeout);
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'AdService.canRequestAds');
    }

    var privacyStatus = PrivacyOptionsRequirementStatus.unknown;
    try {
      privacyStatus = await _delegate
          .getPrivacyOptionsRequirementStatus()
          .timeout(timeout);
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'AdService.privacyStatus');
    }

    _canRequestAds = canRequest;
    _privacyOptionsRequired =
        privacyStatus == PrivacyOptionsRequirementStatus.required;
    _consentFlowCompleted = true;
    return canRequest;
  }

  /// Инициализирует Google Mobile Ads строго после успешного прохождения UMP GDPR.
  static Future<bool> init() async {
    if (kIsWeb || !_isAdsSupported) return false;
    if (_initialized) return true;

    final canRequest =
        _consentFlowCompleted ? _canRequestAds : await gatherConsent();
    if (!canRequest) return false;

    try {
      await _delegate.initializeMobileAds();
      _initialized = true;
      return true;
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'AdService.init');
      return false;
    }
  }

  /// Показывает форму управления настройками конфиденциальности (GDPR) из профиля.
  static Future<bool> showPrivacyOptionsForm({
    Duration timeout = consentTimeout,
  }) async {
    if (kIsWeb || !_isAdsSupported) return false;
    try {
      final formError =
          await _delegate.showPrivacyOptionsForm().timeout(timeout);
      if (formError != null) {
        ErrorReporter.record(
          formError,
          StackTrace.current,
          reason: 'AdService.showPrivacyOptionsForm(${formError.errorCode})',
        );
      }
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'AdService.showPrivacyOptionsForm',
      );
    }

    try {
      _canRequestAds = await _delegate.canRequestAds().timeout(timeout);
      final privacyStatus = await _delegate
          .getPrivacyOptionsRequirementStatus()
          .timeout(timeout);
      _privacyOptionsRequired =
          privacyStatus == PrivacyOptionsRequirementStatus.required;
      _consentFlowCompleted = true;
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'AdService.refreshPrivacyStatus',
      );
    }

    if (_canRequestAds && !_initialized) {
      await init();
    }
    return _canRequestAds;
  }

  /// Загружает и показывает Rewarded-видео. Возвращает true, если награда заработана.
  static Future<bool> showRewardedAd() async {
    if (kIsWeb || !_isAdsSupported) return false;

    final adUnitId = resolveAdUnitId(
      isReleaseMode: kReleaseMode,
      isDebugMode: kDebugMode,
    );
    if (adUnitId == null) {
      ErrorReporter.log(
        'AdMob ADMOB_REWARDED_ANDROID_ID is missing in release build; skipping ad.',
      );
      return false;
    }

    final ready = await init();
    if (!ready) return false;

    final ad = await loadWithTimeout<RewardedAd>(
      startLoad: (onLoaded, onFailed) => RewardedAd.load(
        adUnitId: adUnitId,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: onLoaded,
          onAdFailedToLoad: (err) {
            ErrorReporter.record(
              err,
              StackTrace.current,
              reason: 'AdService.onAdFailedToLoad(${err.code})',
            );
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
        ErrorReporter.record(
          err,
          StackTrace.current,
          reason: 'AdService.onAdFailedToShow(${err.code})',
        );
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
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'AdService.show');
      ad.dispose();
      if (!showCompleter.isCompleted) showCompleter.complete(false);
    }

    return showCompleter.future;
  }
}
