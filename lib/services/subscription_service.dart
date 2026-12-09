import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../l10n/app_strings.dart';

/// Планы подписки FitStreak Pro.
enum ProPlan {
  yearly(
    id: 'fitstreak_pro_yearly',
    title: 'Годовой план',
    titleEn: 'Annual Plan',
    priceFallback: '2 490 ₽ / год',
    priceFallbackEn: '\$24.99 / yr',
    badge: 'Выгода 50% · 7 дней бесплатно',
    badgeEn: 'Save 50% · 7 days free',
  ),
  monthly(
    id: 'fitstreak_pro_monthly',
    title: 'Месячный план',
    titleEn: 'Monthly Plan',
    priceFallback: '399 ₽ / мес',
    priceFallbackEn: '\$4.99 / mo',
    badge: 'Отмена в любой момент',
    badgeEn: 'Cancel anytime',
  );

  final String id;
  final String title;
  final String titleEn;
  final String priceFallback;
  final String priceFallbackEn;
  final String badge;
  final String badgeEn;

  const ProPlan({
    required this.id,
    required this.title,
    required this.titleEn,
    required this.priceFallback,
    required this.priceFallbackEn,
    required this.badge,
    required this.badgeEn,
  });

  String localizedTitle(AppStrings s) => s.isEn ? titleEn : title;
  String localizedBadge(AppStrings s) => s.isEn ? badgeEn : badge;
  String localizedPriceFallback(AppStrings s) =>
      s.isEn ? priceFallbackEn : priceFallback;
}

/// Состояние подписки FitStreak Pro.
class SubscriptionState {
  final bool isPro;
  final bool isLoading;
  final bool isConfigured;
  final String? errorMessage;
  final String? yearlyPrice;
  final String? monthlyPrice;

  const SubscriptionState({
    this.isPro = false,
    this.isLoading = false,
    this.isConfigured = false,
    this.errorMessage,
    this.yearlyPrice,
    this.monthlyPrice,
  });

  String priceFor(ProPlan plan, AppStrings s) {
    final storePrice = plan == ProPlan.yearly ? yearlyPrice : monthlyPrice;
    if (storePrice != null && storePrice.trim().isNotEmpty) {
      return storePrice;
    }
    return plan.localizedPriceFallback(s);
  }

  SubscriptionState copyWith({
    bool? isPro,
    bool? isLoading,
    bool? isConfigured,
    String? errorMessage,
    String? yearlyPrice,
    String? monthlyPrice,
  }) =>
      SubscriptionState(
        isPro: isPro ?? this.isPro,
        isLoading: isLoading ?? this.isLoading,
        isConfigured: isConfigured ?? this.isConfigured,
        errorMessage: errorMessage,
        yearlyPrice: yearlyPrice ?? this.yearlyPrice,
        monthlyPrice: monthlyPrice ?? this.monthlyPrice,
      );
}

final subscriptionProvider =
    NotifierProvider<SubscriptionNotifier, SubscriptionState>(
  SubscriptionNotifier.new,
);

/// Обёртка над RevenueCat (Google Play Billing).
/// Ключ передаётся при сборке через:
/// flutter build appbundle --dart-define=REVENUECAT_ANDROID_KEY=goog_xxx
class SubscriptionNotifier extends Notifier<SubscriptionState> {
  static const String entitlementId = 'pro';
  static const String _androidApiKey =
      String.fromEnvironment('REVENUECAT_ANDROID_KEY');

  @override
  SubscriptionState build() => const SubscriptionState();

  /// Инициализация SDK RevenueCat (вызывается при старте приложения).
  Future<void> init({String? userId}) async {
    if (kIsWeb || _androidApiKey.isEmpty) {
      return;
    }
    try {
      final config = PurchasesConfiguration(_androidApiKey)
        ..appUserID = userId;
      await Purchases.configure(config);
      state = state.copyWith(isConfigured: true);
      await refreshStatus();
      await loadStorePrices();
    } catch (e) {
      debugPrint('RevenueCat init error: $e');
    }
  }

  Future<void> loadStorePrices() async {
    if (!state.isConfigured || kIsWeb) return;
    try {
      final offerings = await Purchases.getOfferings();
      final current = offerings.current;
      if (current == null) return;
      state = state.copyWith(
        yearlyPrice: current.annual?.storeProduct.priceString,
        monthlyPrice: current.monthly?.storeProduct.priceString,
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
    } catch (e) {
      debugPrint('RevenueCat refresh error: $e');
    }
  }

  /// Покупка выбранного плана подписки через Google Play Billing.
  Future<bool> purchase(ProPlan plan, {bool isEn = false}) async {
    if (kIsWeb || !state.isConfigured) {
      state = state.copyWith(
        errorMessage: isEn
            ? 'Purchases are available in the Google Play release build.'
            : 'Оплата доступна в релизной сборке из Google Play.',
      );
      return false;
    }

    state = state.copyWith(isLoading: true, errorMessage: null);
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

      Package? targetPackage =
          plan == ProPlan.yearly ? current.annual : current.monthly;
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

  /// Восстановление ранее оформленных покупок.
  Future<bool> restorePurchases({bool isEn = false}) async {
    if (kIsWeb || !state.isConfigured) {
      state = state.copyWith(
        errorMessage: isEn
            ? 'Restore purchases is available in the Google Play build.'
            : 'Восстановление покупок доступно в сборке Google Play.',
      );
      return false;
    }

    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final info = await Purchases.restorePurchases();
      final active = info.entitlements.active.containsKey(entitlementId);
      state = state.copyWith(isPro: active, isLoading: false);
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