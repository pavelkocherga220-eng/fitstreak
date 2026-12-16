import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../config/store_config.dart';
import '../l10n/app_strings.dart';
import '../providers/streak_provider.dart';
import 'error_reporter.dart';
import 'storage_service.dart';

enum ProPlan {
  yearly('fitstreak_pro_yearly'),
  monthly('fitstreak_pro_monthly'),
  lifetime('fitstreak_pro_lifetime');

  static const int yearlyDiscountPercent = 53;

  final String id;
  const ProPlan(this.id);

  String localizedTitle(AppStrings s) {
    switch (this) {
      case ProPlan.yearly:
        return s.t('Годовой план', 'Annual Plan');
      case ProPlan.monthly:
        return s.t('Месячный план', 'Monthly Plan');
      case ProPlan.lifetime:
        return s.t('Навсегда', 'Lifetime');
    }
  }

  String localizedBadge(AppStrings s) {
    switch (this) {
      case ProPlan.yearly:
        return s.t(
          '~141 ₽/мес · 7 дней бесплатно · −$yearlyDiscountPercent%',
          '~\$2.92/mo · 7 days free · Save $yearlyDiscountPercent%',
        );
      case ProPlan.monthly:
        return s.t(
          'Гибкая оплата каждый месяц',
          'Flexible monthly billing',
        );
      case ProPlan.lifetime:
        return s.t(
          'Один платёж · доступ навсегда',
          'One-time payment · forever access',
        );
    }
  }

  String? pillTag(AppStrings s) {
    switch (this) {
      case ProPlan.yearly:
        return s.t('ВЫГОДНО', 'BEST VALUE');
      case ProPlan.lifetime:
        return s.t('РАЗОВО', 'ONE-TIME');
      case ProPlan.monthly:
        return null;
    }
  }
}

class SubscriptionState {
  final bool isPro;
  final bool isLoading;
  final bool isConfigured;
  final String? yearlyPrice;
  final String? monthlyPrice;
  final String? lifetimePrice;
  final String? errorMessage;

  const SubscriptionState({
    this.isPro = false,
    this.isLoading = false,
    this.isConfigured = false,
    this.yearlyPrice,
    this.monthlyPrice,
    this.lifetimePrice,
    this.errorMessage,
  });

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

  SubscriptionState copyWith({
    bool? isPro,
    bool? isLoading,
    bool? isConfigured,
    String? yearlyPrice,
    String? monthlyPrice,
    String? lifetimePrice,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SubscriptionState(
      isPro: isPro ?? this.isPro,
      isLoading: isLoading ?? this.isLoading,
      isConfigured: isConfigured ?? this.isConfigured,
      yearlyPrice: yearlyPrice ?? this.yearlyPrice,
      monthlyPrice: monthlyPrice ?? this.monthlyPrice,
      lifetimePrice: lifetimePrice ?? this.lifetimePrice,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final subscriptionProvider =
    NotifierProvider<SubscriptionNotifier, SubscriptionState>(
      SubscriptionNotifier.new,
    );

class SubscriptionNotifier extends Notifier<SubscriptionState> {
  static const String entitlementId = 'pro';
  static const String cachedProKey = 'subscription_is_pro';
  static const String _androidApiKey = String.fromEnvironment('REVENUECAT_ANDROID_KEY');

  bool _listenerRegistered = false;

  @override
  SubscriptionState build() => SubscriptionState(isPro: _readCachedProSync());

  /// Selects the exact RevenueCat package matching [plan] without falling back
  /// to an unrelated plan.
  @visibleForTesting
  static Package? selectPackageForPlan(ProPlan plan, Offering current) {
    switch (plan) {
      case ProPlan.yearly:
        return current.annual;
      case ProPlan.monthly:
        return current.monthly;
      case ProPlan.lifetime:
        return current.lifetime;
    }
  }

  /// Returns `true` when [error] represents user-initiated purchase cancellation.
  @visibleForTesting
  static bool isPurchaseCancelled(Object error) {
    if (error is! PlatformException) return false;
    try {
      final codeIndex = int.tryParse(error.code);
      if (codeIndex == null || codeIndex < 0) return false;
      return PurchasesErrorHelper.getErrorCode(error) ==
          PurchasesErrorCode.purchaseCancelledError;
    } catch (_) {
      return false;
    }
  }

  bool _readCachedProSync() {
    try {
      if (Hive.isBoxOpen(StorageService.boxName)) {
        final box = Hive.box<dynamic>(StorageService.boxName);
        return (box.get(cachedProKey) as bool?) ?? false;
      }
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'SubscriptionNotifier._readCachedProSync',
      );
    }
    return false;
  }

  @visibleForTesting
  Future<void> loadCachedProStatus() async {
    try {
      final box = await StorageService.open();
      final cached = (box.get(cachedProKey) as bool?) ?? false;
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

  Future<void> _writeCachedPro(bool isPro) async {
    try {
      final box = await StorageService.open();
      await box.put(cachedProKey, isPro);
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'SubscriptionNotifier._writeCachedPro',
      );
    }
  }

  void _syncProPerks(bool isPro) {
    if (!isPro) return;
    unawaited(
      ref.read(streakProvider.notifier).grantMonthlyProFreezesIfNeeded(),
    );
  }

  bool _applyCustomerInfo(CustomerInfo info, {bool stopLoading = false}) {
    final active = info.entitlements.active.containsKey(entitlementId);
    state = state.copyWith(
      isPro: active,
      isLoading: stopLoading ? false : state.isLoading,
    );
    unawaited(_writeCachedPro(active));
    _syncProPerks(active);
    return active;
  }

  void _onCustomerInfoUpdate(CustomerInfo info) {
    _applyCustomerInfo(info);
  }

  Future<void> init() async {
    if (!state.isConfigured) {
      await loadCachedProStatus();
    }
    if (kIsWeb || !StoreConfig.isGooglePlay || _androidApiKey.isEmpty) return;
    try {
      if (!state.isConfigured) {
        await Purchases.configure(PurchasesConfiguration(_androidApiKey));
        state = state.copyWith(isConfigured: true);
      }
      if (!_listenerRegistered) {
        Purchases.addCustomerInfoUpdateListener(_onCustomerInfoUpdate);
        _listenerRegistered = true;
      }
      await Future.wait([refreshStatus(), _loadOfferings()]);
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'SubscriptionNotifier.init');
    }
  }

  /// Syncs the authenticated Firebase user with RevenueCat (`logIn` when
  /// non-empty, `logOut` when `null`). Safely no-ops if SDK is unconfigured.
  Future<void> syncUser(String? firebaseUid) async {
    if (kIsWeb || !state.isConfigured) return;
    try {
      if (firebaseUid != null && firebaseUid.isNotEmpty) {
        final result = await Purchases.logIn(firebaseUid);
        _applyCustomerInfo(result.customerInfo);
      } else if (firebaseUid == null) {
        final info = await Purchases.logOut();
        _applyCustomerInfo(info);
      }
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'SubscriptionNotifier.syncUser');
    }
  }

  Future<void> _loadOfferings() async {
    if (!state.isConfigured || kIsWeb) return;
    try {
      final offerings = await Purchases.getOfferings();
      final current = offerings.current;
      if (current == null) return;
      state = state.copyWith(
        yearlyPrice: current.annual?.storeProduct.priceString,
        monthlyPrice: current.monthly?.storeProduct.priceString,
        lifetimePrice: current.lifetime?.storeProduct.priceString,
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
    if (!state.isConfigured || kIsWeb) return;
    try {
      final info = await Purchases.getCustomerInfo();
      _applyCustomerInfo(info);
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'SubscriptionNotifier.refreshStatus',
      );
    }
  }

  Future<bool> purchase(ProPlan plan, {bool isEn = false}) async {
    if (kIsWeb || !state.isConfigured) {
      final String msg;
      if (StoreConfig.isRuStore) {
        msg = isEn
            ? 'RuStore payments will become available once billing is activated in RuStore Console.'
            : 'Оплата через RuStore станет доступна после активации биллинга в консоли RuStore.';
      } else if (StoreConfig.isGooglePlay) {
        msg = isEn
            ? 'Purchases are available in the Google Play release build.'
            : 'Оплата доступна в релизной сборке из Google Play.';
      } else {
        msg = isEn
            ? 'FitStreak Pro subscriptions are coming soon to this version.'
            : 'Подписка FitStreak Pro скоро станет доступна в этой версии.';
      }
      state = state.copyWith(errorMessage: msg);
      return false;
    }

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final offerings = await Purchases.getOfferings();
      final current = offerings.current;
      if (current == null) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: isEn
              ? 'Plans are temporarily unavailable. Please try again later.'
              : 'Тарифы временно недоступны. Попробуйте позже.',
        );
        return false;
      }

      final targetPackage = selectPackageForPlan(plan, current);

      if (targetPackage == null) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: isEn
              ? 'Selected subscription plan is not available in Google Play.'
              : 'Выбранный тариф не найден в Google Play.',
        );
        return false;
      }

      final info = await Purchases.purchasePackage(targetPackage);
      return _applyCustomerInfo(info, stopLoading: true);
    } on PlatformException catch (e, stack) {
      if (isPurchaseCancelled(e)) {
        state = state.copyWith(isLoading: false, clearError: true);
        return false;
      }
      ErrorReporter.record(
        e,
        stack,
        reason: 'SubscriptionNotifier.purchase(${e.code})',
      );
      state = state.copyWith(
        isLoading: false,
        errorMessage: isEn
            ? 'Could not complete purchase. Please try again.'
            : 'Не удалось завершить покупку. Попробуйте ещё раз.',
      );
      return false;
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'SubscriptionNotifier.purchase');
      state = state.copyWith(
        isLoading: false,
        errorMessage: isEn
            ? 'Could not complete purchase. Please try again.'
            : 'Не удалось завершить покупку. Попробуйте ещё раз.',
      );
      return false;
    }
  }

  Future<bool> restorePurchases({bool isEn = false}) async {
    if (kIsWeb || !state.isConfigured) {
      state = state.copyWith(
        errorMessage: isEn
            ? 'Restore purchases is available in the ${StoreConfig.storeName} build.'
            : 'Восстановление покупок доступно в сборке ${StoreConfig.storeName}.',
      );
      return false;
    }

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final info = await Purchases.restorePurchases();
      return _applyCustomerInfo(info, stopLoading: true);
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'SubscriptionNotifier.restorePurchases',
      );
      state = state.copyWith(
        isLoading: false,
        errorMessage: isEn
            ? 'Could not restore purchases.'
            : 'Не удалось восстановить покупки.',
      );
      return false;
    }
  }
}