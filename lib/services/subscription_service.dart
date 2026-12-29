import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../config/store_config.dart';
import '../l10n/app_strings.dart';
import '../providers/streak_provider.dart';
import 'analytics_service.dart';
import 'billing_adapter.dart';
import 'error_reporter.dart';
import 'pro_cache_service.dart';

export 'billing_adapter.dart'
    show
        BillingAdapter,
        BillingOfferings,
        BillingPurchaseResult,
        ProPlan,
        RevenueCatBillingAdapter,
        RuStoreBillingAdapter,
        billingAdapterProvider;

class SubscriptionState {
  final bool isPro;
  final bool isLoading;
  final bool isConfigured;
  final String? yearlyPrice;
  final double? yearlyAmount;
  final String? monthlyPrice;
  final double? monthlyAmount;
  final String? lifetimePrice;
  final double? lifetimeAmount;
  final String? currencyCode;
  final String? errorMessage;

  const SubscriptionState({
    this.isPro = false,
    this.isLoading = false,
    this.isConfigured = false,
    this.yearlyPrice,
    this.yearlyAmount,
    this.monthlyPrice,
    this.monthlyAmount,
    this.lifetimePrice,
    this.lifetimeAmount,
    this.currencyCode,
    this.errorMessage,
  });

  /// Реальная цена из стора для [plan], либо `null`, если оферта ещё не загружена.
  String? realPriceFor(ProPlan plan) {
    final raw = switch (plan) {
      ProPlan.yearly => yearlyPrice,
      ProPlan.monthly => monthlyPrice,
      ProPlan.lifetime => lifetimePrice,
    };
    if (raw == null || raw.trim().isEmpty) return null;
    return raw;
  }

  /// Есть ли реальная оферта стора для [plan].
  bool hasOfferingsFor(ProPlan plan) => realPriceFor(plan) != null;

  /// Есть ли хотя бы одна реальная оферта стора.
  bool get hasAnyOfferings => ProPlan.values.any(hasOfferingsFor);

  String priceFor(ProPlan plan, AppStrings s) {
    switch (plan) {
      case ProPlan.yearly:
        return yearlyPrice ?? s.t('1 690 ₽ / год', '\$34.99 / yr');
      case ProPlan.monthly:
        return monthlyPrice ?? s.t('299 ₽ / мес', '\$7.99 / mo');
      case ProPlan.lifetime:
        return lifetimePrice ?? s.t('3 490 ₽', '\$69.99');
    }
  }

  /// Вычисленный процент выгоды годового тарифа относительно 12 помесячных платежей.
  int get computedYearlyDiscountPercent {
    final yearly = yearlyAmount;
    final monthly = monthlyAmount;
    if (yearly == null || monthly == null || yearly <= 0 || monthly <= 0) {
      return ProPlan.yearlyDiscountPercent;
    }
    final pct = ((1 - (yearly / 12) / monthly) * 100).round();
    if (pct <= 0) return ProPlan.yearlyDiscountPercent;
    return pct.clamp(1, 95);
  }

  /// Эквивалент стоимости в месяц при годовой подписке.
  String? formattedMonthlyEquivalent(AppStrings s) {
    final yearly = yearlyAmount;
    if (yearly == null || yearly <= 0) return null;
    final perMonth = yearly / 12;
    final symbol = _currencySymbol(currencyCode, s);
    final code = currencyCode?.toUpperCase();
    if (code == 'RUB' || (code == null && !s.isEn)) {
      return s.t('~${perMonth.round()} $symbol/мес', '~${perMonth.round()} $symbol/mo');
    }
    final formatted = perMonth.toStringAsFixed(2);
    return s.t('~$symbol$formatted/мес', '~$symbol$formatted/mo');
  }

  static String _currencySymbol(String? code, AppStrings s) {
    switch (code?.toUpperCase()) {
      case 'RUB':
        return '₽';
      case 'USD':
        return '\$';
      case 'EUR':
        return '€';
      case 'GBP':
        return '£';
      default:
        return s.isEn ? '\$' : '₽';
    }
  }

  SubscriptionState copyWith({
    bool? isPro,
    bool? isLoading,
    bool? isConfigured,
    String? yearlyPrice,
    double? yearlyAmount,
    String? monthlyPrice,
    double? monthlyAmount,
    String? lifetimePrice,
    double? lifetimeAmount,
    String? currencyCode,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SubscriptionState(
      isPro: isPro ?? this.isPro,
      isLoading: isLoading ?? this.isLoading,
      isConfigured: isConfigured ?? this.isConfigured,
      yearlyPrice: yearlyPrice ?? this.yearlyPrice,
      yearlyAmount: yearlyAmount ?? this.yearlyAmount,
      monthlyPrice: monthlyPrice ?? this.monthlyPrice,
      monthlyAmount: monthlyAmount ?? this.monthlyAmount,
      lifetimePrice: lifetimePrice ?? this.lifetimePrice,
      lifetimeAmount: lifetimeAmount ?? this.lifetimeAmount,
      currencyCode: currencyCode ?? this.currencyCode,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final subscriptionProvider =
    NotifierProvider<SubscriptionNotifier, SubscriptionState>(
      SubscriptionNotifier.new,
    );

/// Единый флаг доступа к функциям FitStreak Pro для UI-гейтов.
/// При Спящем биллинге (`BILLING_ENABLED=false`) открывает доступ бесплатно,
/// оставляя реальный статус оплаты `subscription.isPro` равным `false`.
final hasProAccessProvider = Provider<bool>((ref) {
  final storeConfig = ref.watch(storeConfigProvider);
  if (!storeConfig.billingEnabled) return true;
  return ref.watch(subscriptionProvider.select((s) => s.isPro));
});

class SubscriptionNotifier extends Notifier<SubscriptionState> {
  static const String entitlementId = RevenueCatBillingAdapter.entitlementId;
  static const String cachedProKey = 'subscription_is_pro';

  String? _lastSyncedUid;
  bool _hasSyncedOnce = false;
  bool _hasSyncedAdapter = false;
  String? _lastSyncedAdapterUid;
  bool _storeProActive = false;

  ProCacheService get _proCache => ref.read(proCacheServiceProvider);

  BillingAdapter? get _adapter => ref.read(billingAdapterProvider);
  StoreConfig get _storeConfig => ref.read(storeConfigProvider);

  @override
  SubscriptionState build() {
    _lastSyncedUid = null;
    _hasSyncedOnce = false;
    _hasSyncedAdapter = false;
    _lastSyncedAdapterUid = null;
    _storeProActive = false;
    final preloaded = ref.read(preloadedProStatusProvider);
    return SubscriptionState(isPro: preloaded);
  }

  /// Selects the exact RevenueCat package matching [plan] without falling back
  /// to an unrelated plan.
  @visibleForTesting
  static Package? selectPackageForPlan(ProPlan plan, Offering current) =>
      RevenueCatBillingAdapter.selectPackageForPlan(plan, current);

  /// Returns `true` when [error] represents user-initiated purchase cancellation.
  @visibleForTesting
  static bool isPurchaseCancelled(Object error) =>
      RevenueCatBillingAdapter.isPurchaseCancelled(error);

  @visibleForTesting
  Future<void> loadCachedProStatus({String? uid}) async {
    try {
      final effectiveUid = uid ?? _currentUidSafe();
      final entry = await _proCache.read(
        expectedUid: effectiveUid.isEmpty ? null : effectiveUid,
        expectedStoreChannel: _storeConfig.channel,
      );
      final cached = entry?.isPro ?? false;
      if (cached != state.isPro) {
        state = state.copyWith(isPro: cached);
      }
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'SubscriptionNotifier.loadCachedProStatus',
      );
    }
  }

  /// Clears cached Pro status from secure storage (used on sign-out / deleteAccount / account switch).
  Future<void> clearProCache() async {
    _storeProActive = false;
    await _proCache.clear();
    if (state.isPro) {
      state = state.copyWith(isPro: false);
    }
  }

  Future<void> _writeCachedPro(bool isPro, {String? uid}) async {
    try {
      final effectiveUid = uid ?? _lastSyncedUid ?? _currentUidSafe();
      await _proCache.write(
        isPro: isPro,
        uid: effectiveUid.isEmpty ? null : effectiveUid,
        storeChannel: _storeConfig.channel,
      );
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'SubscriptionNotifier._writeCachedPro',
      );
    }
  }

  void _syncProPerks(bool isPro) {
    if (!_storeConfig.billingEnabled || !isPro) return;
    unawaited(
      ref.read(streakProvider.notifier).grantMonthlyProFreezesIfNeeded(),
    );
  }

  Future<void> _applyProStatus(
    bool active, {
    bool stopLoading = false,
    bool fromStore = true,
  }) async {
    if (fromStore) {
      _storeProActive = active;
    }
    final changed = active != state.isPro;
    state = state.copyWith(
      isPro: active,
      isLoading: stopLoading ? false : state.isLoading,
    );
    if (changed) {
      await _writeCachedPro(active);
      unawaited(
        AnalyticsService.setUserProperties(
          isPro: active,
          storeChannel: _storeConfig.channel,
        ),
      );
    }
    _syncProPerks(active);
  }

  /// Согласовывает серверный `users/{uid}.is_pro` с локальным статусом,
  /// не сбрасывая активное право из нативного стора.
  @visibleForTesting
  void reconcileCloudPro(bool? cloudIsPro) {
    if (cloudIsPro == true && !state.isPro) {
      unawaited(_applyProStatus(true, fromStore: false));
    } else if (cloudIsPro == false &&
        !_storeProActive &&
        state.isPro &&
        state.isConfigured) {
      unawaited(_applyProStatus(false, fromStore: false));
    }
  }

  Future<void> init() async {
    if (!_storeConfig.billingEnabled) return;
    if (!state.isConfigured) {
      await loadCachedProStatus();
    }
    final adapter = _adapter;
    if (kIsWeb || adapter == null) return;
    try {
      final configured = await adapter.init(
        onProStatusChanged: (isPro) => unawaited(_applyProStatus(isPro)),
      );
      if (!configured) return;
      state = state.copyWith(isConfigured: true);
      final currentUid =
          _lastSyncedUid ??
          ((!kIsWeb && Firebase.apps.isNotEmpty)
              ? FirebaseAuth.instance.currentUser?.uid
              : null);
      if (currentUid != null &&
          (!_hasSyncedAdapter || _lastSyncedAdapterUid != currentUid)) {
        await syncUser(currentUid);
      }
      await Future.wait([refreshStatus(), _loadOfferings()]);
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'SubscriptionNotifier.init');
    }
  }

  /// Синхронизирует авторизованного Firebase-пользователя с биллингом и Firestore.
  /// Повторные вызовы с тем же [firebaseUid] безопасно дедуплицируются.
  Future<void> syncUser(String? firebaseUid) async {
    final prevUid = _lastSyncedUid;
    final switchedAccount =
        prevUid != null && prevUid.isNotEmpty && prevUid != firebaseUid;
    if (firebaseUid == null || firebaseUid.isEmpty || switchedAccount) {
      await clearProCache();
    }

    final hasFirebase = !kIsWeb && Firebase.apps.isNotEmpty;
    if (!state.isConfigured && !hasFirebase) {
      _lastSyncedUid = firebaseUid;
      return;
    }
    final adapterSynced =
        !state.isConfigured ||
        (_hasSyncedAdapter && _lastSyncedAdapterUid == firebaseUid);
    if (_hasSyncedOnce && _lastSyncedUid == firebaseUid && adapterSynced) {
      return;
    }
    _hasSyncedOnce = true;
    _lastSyncedUid = firebaseUid;

    if (kIsWeb) return;
    final adapter = _adapter;
    try {
      if (adapter != null &&
          state.isConfigured &&
          (!_hasSyncedAdapter || _lastSyncedAdapterUid != firebaseUid)) {
        await adapter.syncUser(firebaseUid);
        _hasSyncedAdapter = true;
        _lastSyncedAdapterUid = firebaseUid;
        final active = await adapter.refreshProStatus();
        if (active != null) {
          await _applyProStatus(active);
        }
      }
      if (firebaseUid != null && firebaseUid.isNotEmpty && hasFirebase) {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(firebaseUid)
            .get();
        if (doc.exists && doc.data() != null) {
          reconcileCloudPro(doc.data()!['is_pro'] as bool?);
        }
      } else if (firebaseUid == null && !_storeProActive && state.isPro) {
        await _applyProStatus(false, fromStore: false);
      }
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'SubscriptionNotifier.syncUser');
    }
  }

  Future<void> _loadOfferings() async {
    final adapter = _adapter;
    if (!state.isConfigured || kIsWeb || adapter == null) return;
    try {
      final offerings = await adapter.fetchOfferings();
      state = state.copyWith(
        yearlyPrice: offerings.yearlyPrice,
        yearlyAmount: offerings.yearlyAmount,
        monthlyPrice: offerings.monthlyPrice,
        monthlyAmount: offerings.monthlyAmount,
        lifetimePrice: offerings.lifetimePrice,
        lifetimeAmount: offerings.lifetimeAmount,
        currencyCode: offerings.currencyCode,
      );
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'SubscriptionNotifier._loadOfferings',
      );
    }
  }

  Future<void> refreshStatus() async {
    final adapter = _adapter;
    if (!state.isConfigured || kIsWeb || adapter == null) return;
    try {
      final active = await adapter.refreshProStatus();
      if (active != null) {
        await _applyProStatus(active);
      }
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'SubscriptionNotifier.refreshStatus',
      );
    }
  }

  String _currentUidSafe() {
    if (kIsWeb || Firebase.apps.isEmpty) return '';
    return FirebaseAuth.instance.currentUser?.uid ?? '';
  }

  String _unconfiguredMessage(AppStrings s) {
    if (_storeConfig.isRuStore) {
      return s.t(
        'Оплата через RuStore станет доступна после активации биллинга в консоли RuStore.',
        'RuStore payments will become available once billing is activated in RuStore Console.',
      );
    }
    if (_storeConfig.isGooglePlay) {
      return s.t(
        'Оплата доступна в релизной сборке из Google Play.',
        'Purchases are available in the Google Play release build.',
      );
    }
    return s.t(
      'Подписка FitStreak Pro скоро станет доступна в этой версии.',
      'FitStreak Pro subscriptions are coming soon to this version.',
    );
  }

  String _purchaseErrorMessage(String? errorCode, AppStrings s) {
    if (errorCode == 'plan_not_found') {
      return s.t(
        'Выбранный тариф не найден в ${_storeConfig.storeName}.',
        'Selected subscription plan is not available in ${_storeConfig.storeName}.',
      );
    }
    if (errorCode == 'no_offerings') {
      return s.t(
        'Тарифы временно недоступны. Попробуйте позже.',
        'Plans are temporarily unavailable. Please try again later.',
      );
    }
    return s.t(
      'Не удалось завершить покупку. Попробуйте ещё раз.',
      'Could not complete purchase. Please try again.',
    );
  }

  Future<bool> purchase(ProPlan plan, {bool isEn = false}) async {
    if (!_storeConfig.billingEnabled) return false;
    final s = AppStrings.forCode(isEn ? 'en' : 'ru');
    final adapter = _adapter;
    if (kIsWeb || !state.isConfigured || adapter == null) {
      state = state.copyWith(errorMessage: _unconfiguredMessage(s));
      return false;
    }
    if (!state.hasOfferingsFor(plan)) {
      state = state.copyWith(
        errorMessage: _purchaseErrorMessage('no_offerings', s),
      );
      return false;
    }

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final uid = _currentUidSafe();
      final result = await adapter.purchase(
        plan,
        firebaseUid: uid.isEmpty ? null : uid,
      );
      if (result.cancelled) {
        state = state.copyWith(isLoading: false, clearError: true);
        return false;
      }
      if (result.errorCode != null) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: _purchaseErrorMessage(result.errorCode, s),
        );
        return false;
      }
      await _applyProStatus(result.isPro, stopLoading: true);
      return result.isPro;
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'SubscriptionNotifier.purchase');
      state = state.copyWith(
        isLoading: false,
        errorMessage: _purchaseErrorMessage('purchase_failed', s),
      );
      return false;
    }
  }

  Future<bool> restorePurchases({bool isEn = false}) async {
    if (!_storeConfig.billingEnabled) return false;
    final s = AppStrings.forCode(isEn ? 'en' : 'ru');
    final adapter = _adapter;
    if (kIsWeb || !state.isConfigured || adapter == null) {
      state = state.copyWith(
        errorMessage: s.t(
          'Восстановление покупок доступно в сборке ${_storeConfig.storeName}.',
          'Restore purchases is available in the ${_storeConfig.storeName} build.',
        ),
      );
      return false;
    }

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final uid = _currentUidSafe();
      final result = await adapter.restore(
        firebaseUid: uid.isEmpty ? null : uid,
      );
      if (result.errorCode != null) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: s.t(
            'Не удалось восстановить покупки.',
            'Could not restore purchases.',
          ),
        );
        return false;
      }
      await _applyProStatus(result.isPro, stopLoading: true);
      return result.isPro;
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'SubscriptionNotifier.restorePurchases',
      );
      state = state.copyWith(
        isLoading: false,
        errorMessage: s.t(
          'Не удалось восстановить покупки.',
          'Could not restore purchases.',
        ),
      );
      return false;
    }
  }
}
