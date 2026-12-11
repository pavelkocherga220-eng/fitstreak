import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../config/store_config.dart';
import '../l10n/app_strings.dart';
import '../providers/streak_provider.dart';

enum ProPlan {
  yearly('fitstreak_pro_yearly'),
  monthly('fitstreak_pro_monthly'),
  lifetime('fitstreak_pro_lifetime');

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
          '~141 ₽/мес · 7 дней бесплатно · −53%',
          '~\$2.92/mo · 7 days free · Save 63%',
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
  static const String _androidApiKey = String.fromEnvironment('REVENUECAT_ANDROID_KEY');

  @override
  SubscriptionState build() => const SubscriptionState();

  void _syncProPerks(bool isPro) {
    if (!isPro) return;
    unawaited(
      ref.read(streakProvider.notifier).grantMonthlyProFreezesIfNeeded(),
    );
  }

  Future<void> init() async {
    if (kIsWeb || StoreConfig.isRuStore || _androidApiKey.isEmpty) return;
    try {
      await Purchases.configure(PurchasesConfiguration(_androidApiKey));
      state = state.copyWith(isConfigured: true);
      await Future.wait([refreshStatus(), _loadOfferings()]);
    } catch (e) {
      debugPrint('RevenueCat init error: $e');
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
    } catch (e) {
      debugPrint('RevenueCat offerings error: $e');
    }
  }

  Future<void> refreshStatus() async {
    if (!state.isConfigured || kIsWeb) return;
    try {
      final info = await Purchases.getCustomerInfo();
      final active = info.entitlements.active.containsKey(entitlementId);
      state = state.copyWith(isPro: active);
      _syncProPerks(active);
    } catch (e) {
      debugPrint('RevenueCat refresh error: $e');
    }
  }

  Future<bool> purchase(ProPlan plan, {bool isEn = false}) async {
    if (kIsWeb || !state.isConfigured) {
      state = state.copyWith(
        errorMessage: StoreConfig.isRuStore
            ? (isEn
                  ? 'RuStore payments will become available once billing is activated in RuStore Console.'
                  : 'Оплата через RuStore станет доступна после активации биллинга в консоли RuStore.')
            : (isEn
                  ? 'Purchases are available in the ${StoreConfig.storeName} release build.'
                  : 'Оплата доступна в релизной сборке из ${StoreConfig.storeName}.'),
      );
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

      Package? targetPackage;
      switch (plan) {
        case ProPlan.yearly:
          targetPackage = current.annual;
        case ProPlan.monthly:
          targetPackage = current.monthly;
        case ProPlan.lifetime:
          targetPackage = current.lifetime;
      }
      targetPackage ??= current.availablePackages.isNotEmpty
          ? current.availablePackages.first
          : null;

      if (targetPackage == null) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: isEn
              ? 'Subscription package not found in Google Play.'
              : 'Не найден пакет подписки в Google Play.',
        );
        return false;
      }

      final info = await Purchases.purchasePackage(targetPackage);
      final active = info.entitlements.active.containsKey(entitlementId);
      state = state.copyWith(isPro: active, isLoading: false);
      _syncProPerks(active);
      return active;
    } catch (e) {
      debugPrint('RevenueCat purchase error: $e');
      state = state.copyWith(
        isLoading: false,
        errorMessage: isEn
            ? 'Purchase was cancelled or did not complete.'
            : 'Покупка отменена или не завершена.',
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
      final active = info.entitlements.active.containsKey(entitlementId);
      state = state.copyWith(isPro: active, isLoading: false);
      _syncProPerks(active);
      return active;
    } catch (e) {
      debugPrint('RevenueCat restore error: $e');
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