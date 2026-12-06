import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

/// Планы подписки FitStreak Pro.
enum ProPlan {
  yearly(
    id: 'fitstreak_pro_yearly',
    title: 'Годовой план',
    priceFallback: '2 490 ₽ / год',
    badge: 'Выгода 50% · 7 дней бесплатно',
  ),
  monthly(
    id: 'fitstreak_pro_monthly',
    title: 'Месячный план',
    priceFallback: '399 ₽ / мес',
    badge: 'Отмена в любой момент',
  );

  final String id;
  final String title;
  final String priceFallback;
  final String badge;

  const ProPlan({
    required this.id,
    required this.title,
    required this.priceFallback,
    required this.badge,
  });
}

/// Состояние подписки FitStreak Pro.
class SubscriptionState {
  final bool isPro;
  final bool isLoading;
  final bool isConfigured;
  final String? errorMessage;

  const SubscriptionState({
    this.isPro = false,
    this.isLoading = false,
    this.isConfigured = false,
    this.errorMessage,
  });

  SubscriptionState copyWith({
    bool? isPro,
    bool? isLoading,
    bool? isConfigured,
    String? errorMessage,
  }) =>
      SubscriptionState(
        isPro: isPro ?? this.isPro,
        isLoading: isLoading ?? this.isLoading,
        isConfigured: isConfigured ?? this.isConfigured,
        errorMessage: errorMessage,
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
    } catch (e) {
      debugPrint('RevenueCat init error: $e');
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
  Future<bool> purchase(ProPlan plan) async {
    if (kIsWeb || !state.isConfigured) {
      state = state.copyWith(
        errorMessage:
            'Оплата доступна в релизной сборке из Google Play (не задан ключ RevenueCat).',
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
          errorMessage: 'Тарифы временно недоступны. Попробуйте позже.',
        );
        return false;
      }

      Package? targetPackage = plan == ProPlan.yearly
          ? current.annual
          : current.monthly;
      targetPackage ??= current.availablePackages.isNotEmpty
          ? current.availablePackages.first
          : null;

      if (targetPackage == null) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: 'Не найден пакет подписки в Google Play.',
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
        errorMessage: 'Покупка отменена или не завершена.',
      );
      return false;
    }
  }

  /// Восстановление ранее оформленных покупок.
  Future<bool> restorePurchases() async {
    if (kIsWeb || !state.isConfigured) {
      state = state.copyWith(
        errorMessage: 'Восстановление покупок доступно в сборке Google Play.',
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
        errorMessage: 'Не удалось восстановить покупки.',
      );
      return false;
    }
  }
}
