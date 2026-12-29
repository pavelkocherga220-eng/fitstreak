import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart' show MethodChannel, PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../config/store_config.dart';
import '../l10n/app_strings.dart';
import 'backend_service.dart';
import 'error_reporter.dart';

enum ProPlan {
  yearly('fitstreak_pro_yearly'),
  monthly('fitstreak_pro_monthly'),
  lifetime('fitstreak_pro_lifetime');

  static const int yearlyDiscountPercent = 53;

  final String id;
  const ProPlan(this.id);

  static ProPlan? fromProductId(String? productId) {
    if (productId == null) return null;
    for (final plan in ProPlan.values) {
      if (plan.id == productId) return plan;
    }
    return null;
  }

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

  String localizedBadge(
    AppStrings s, {
    String? monthlyEquivalent,
    int? discountPercent,
    int trialDays = 7,
  }) {
    switch (this) {
      case ProPlan.yearly:
        final discount = discountPercent ?? yearlyDiscountPercent;
        if (monthlyEquivalent == null) {
          if (trialDays > 0) {
            return s.t(
              '$trialDays дней бесплатно · −$discount%',
              '$trialDays days free · Save $discount%',
            );
          }
          return s.t('−$discount%', 'Save $discount%');
        }
        if (trialDays > 0) {
          return s.t(
            '$monthlyEquivalent · $trialDays дней бесплатно · −$discount%',
            '$monthlyEquivalent · $trialDays days free · Save $discount%',
          );
        }
        return s.t(
          '$monthlyEquivalent · −$discount%',
          '$monthlyEquivalent · Save $discount%',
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

class BillingOfferings {
  final String? yearlyPrice;
  final double? yearlyAmount;
  final String? monthlyPrice;
  final double? monthlyAmount;
  final String? lifetimePrice;
  final double? lifetimeAmount;
  final String? currencyCode;

  const BillingOfferings({
    this.yearlyPrice,
    this.yearlyAmount,
    this.monthlyPrice,
    this.monthlyAmount,
    this.lifetimePrice,
    this.lifetimeAmount,
    this.currencyCode,
  });
}

class BillingPurchaseResult {
  final bool isPro;
  final bool cancelled;
  final String? errorCode;
  final String? purchaseToken;
  final String? productId;

  const BillingPurchaseResult({
    this.isPro = false,
    this.cancelled = false,
    this.errorCode,
    this.purchaseToken,
    this.productId,
  });
}

/// Абстракция биллинга для разных сторов (Google Play / RuStore / тесты).
abstract class BillingAdapter {
  Future<bool> init({required void Function(bool isPro) onProStatusChanged});

  Future<void> syncUser(String? firebaseUid);

  Future<BillingOfferings> fetchOfferings();

  Future<bool?> refreshProStatus();

  Future<BillingPurchaseResult> purchase(ProPlan plan, {String? firebaseUid});

  Future<BillingPurchaseResult> restore({String? firebaseUid});
}

final billingAdapterProvider = Provider<BillingAdapter?>((ref) {
  if (kIsWeb) return null;
  final storeConfig = ref.watch(storeConfigProvider);
  if (storeConfig.isGooglePlay) {
    return RevenueCatBillingAdapter();
  }
  if (storeConfig.isRuStore) {
    return RuStoreBillingAdapter();
  }
  return null;
});

class RevenueCatBillingAdapter implements BillingAdapter {
  static const String entitlementId = 'pro';
  static const String _androidApiKey =
      String.fromEnvironment('REVENUECAT_ANDROID_KEY');
  static const String _iosApiKey =
      String.fromEnvironment('REVENUECAT_IOS_KEY');

  bool _configured = false;
  bool _listenerRegistered = false;

  String get _activeKey =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
          ? _iosApiKey
          : _androidApiKey;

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

  bool _hasPro(CustomerInfo info) =>
      info.entitlements.active.containsKey(entitlementId);

  @override
  Future<bool> init({
    required void Function(bool isPro) onProStatusChanged,
  }) async {
    final key = _activeKey;
    if (kIsWeb || key.isEmpty) return false;
    try {
      if (!_configured) {
        await Purchases.configure(PurchasesConfiguration(key));
        _configured = true;
      }
      if (!_listenerRegistered) {
        Purchases.addCustomerInfoUpdateListener(
          (info) => onProStatusChanged(_hasPro(info)),
        );
        _listenerRegistered = true;
      }
      return true;
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'RevenueCatBillingAdapter.init',
      );
      return false;
    }
  }

  @override
  Future<void> syncUser(String? firebaseUid) async {
    if (!_configured || kIsWeb) return;
    try {
      if (firebaseUid != null && firebaseUid.isNotEmpty) {
        await Purchases.logIn(firebaseUid);
      } else if (firebaseUid == null) {
        final isAnon = await Purchases.isAnonymous;
        if (!isAnon) {
          await Purchases.logOut();
        }
      }
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'RevenueCatBillingAdapter.syncUser',
      );
    }
  }

  @override
  Future<BillingOfferings> fetchOfferings() async {
    if (!_configured || kIsWeb) return const BillingOfferings();
    try {
      final offerings = await Purchases.getOfferings();
      final current = offerings.current;
      if (current == null) return const BillingOfferings();
      final annual = current.annual?.storeProduct;
      final monthly = current.monthly?.storeProduct;
      final lifetime = current.lifetime?.storeProduct;
      return BillingOfferings(
        yearlyPrice: annual?.priceString,
        yearlyAmount: annual?.price,
        monthlyPrice: monthly?.priceString,
        monthlyAmount: monthly?.price,
        lifetimePrice: lifetime?.priceString,
        lifetimeAmount: lifetime?.price,
        currencyCode:
            annual?.currencyCode ?? monthly?.currencyCode ?? lifetime?.currencyCode,
      );
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'RevenueCatBillingAdapter.fetchOfferings',
      );
      return const BillingOfferings();
    }
  }

  @override
  Future<bool?> refreshProStatus() async {
    if (!_configured || kIsWeb) return null;
    try {
      final info = await Purchases.getCustomerInfo();
      return _hasPro(info);
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'RevenueCatBillingAdapter.refreshProStatus',
      );
      return null;
    }
  }

  @override
  Future<BillingPurchaseResult> purchase(
    ProPlan plan, {
    String? firebaseUid,
  }) async {
    if (!_configured || kIsWeb) {
      return const BillingPurchaseResult(errorCode: 'not_configured');
    }
    try {
      final offerings = await Purchases.getOfferings();
      final current = offerings.current;
      if (current == null) {
        return const BillingPurchaseResult(errorCode: 'no_offerings');
      }
      final targetPackage = selectPackageForPlan(plan, current);
      if (targetPackage == null) {
        return const BillingPurchaseResult(errorCode: 'plan_not_found');
      }
      final info = await Purchases.purchasePackage(targetPackage);
      return BillingPurchaseResult(
        isPro: _hasPro(info),
        productId: plan.id,
      );
    } on PlatformException catch (e, stack) {
      if (isPurchaseCancelled(e)) {
        return const BillingPurchaseResult(cancelled: true);
      }
      ErrorReporter.record(
        e,
        stack,
        reason: 'RevenueCatBillingAdapter.purchase(${e.code})',
      );
      return BillingPurchaseResult(errorCode: e.code);
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'RevenueCatBillingAdapter.purchase',
      );
      return const BillingPurchaseResult(errorCode: 'purchase_failed');
    }
  }

  @override
  Future<BillingPurchaseResult> restore({String? firebaseUid}) async {
    if (!_configured || kIsWeb) {
      return const BillingPurchaseResult(errorCode: 'not_configured');
    }
    try {
      final info = await Purchases.restorePurchases();
      return BillingPurchaseResult(isPro: _hasPro(info));
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'RevenueCatBillingAdapter.restore',
      );
      return const BillingPurchaseResult(errorCode: 'restore_failed');
    }
  }
}

class RuStoreBillingAdapter implements BillingAdapter {
  static const String channelName = 'com.fitstreak.app/rustore_billing';
  static const Set<String> _activeStatuses = {'ACTIVE', 'CONFIRMED', 'PAID'};

  final MethodChannel _channel;
  bool _available = false;

  RuStoreBillingAdapter({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  @override
  Future<bool> init({
    required void Function(bool isPro) onProStatusChanged,
  }) async {
    if (kIsWeb) return false;
    try {
      final res = await _channel.invokeMethod<bool>('isAvailable');
      _available = res ?? false;
      return _available;
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'RuStoreBillingAdapter.init');
      _available = false;
      return false;
    }
  }

  @override
  Future<void> syncUser(String? firebaseUid) async {
    // RuStore идентифицирует покупки через аккаунт RuStore и appUserId при оплате.
  }

  @override
  Future<BillingOfferings> fetchOfferings() async {
    if (!_available || kIsWeb) return const BillingOfferings();
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('getProducts', {
        'productIds': [
          ProPlan.yearly.id,
          ProPlan.monthly.id,
          ProPlan.lifetime.id,
        ],
      });
      if (raw == null || raw.isEmpty) return const BillingOfferings();

      String? yearlyPrice;
      double? yearlyAmount;
      String? monthlyPrice;
      double? monthlyAmount;
      String? lifetimePrice;
      double? lifetimeAmount;
      String? currencyCode;

      for (final item in raw) {
        if (item is! Map) continue;
        final id = item['productId'] as String?;
        final label = item['priceLabel'] as String?;
        final amountNum = item['amount'] as num?;
        final amount = amountNum?.toDouble();
        currencyCode ??= item['currency'] as String?;

        switch (ProPlan.fromProductId(id)) {
          case ProPlan.yearly:
            yearlyPrice = label;
            yearlyAmount = amount;
          case ProPlan.monthly:
            monthlyPrice = label;
            monthlyAmount = amount;
          case ProPlan.lifetime:
            lifetimePrice = label;
            lifetimeAmount = amount;
          case null:
            break;
        }
      }

      return BillingOfferings(
        yearlyPrice: yearlyPrice,
        yearlyAmount: yearlyAmount,
        monthlyPrice: monthlyPrice,
        monthlyAmount: monthlyAmount,
        lifetimePrice: lifetimePrice,
        lifetimeAmount: lifetimeAmount,
        currencyCode: currencyCode,
      );
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'RuStoreBillingAdapter.fetchOfferings',
      );
      return const BillingOfferings();
    }
  }

  @override
  Future<bool?> refreshProStatus() async {
    if (!_available || kIsWeb) return null;
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('getPurchases');
      if (raw == null) return false;

      var hasPro = false;
      for (final item in raw) {
        if (item is! Map) continue;
        final productId = item['productId'] as String?;
        final status = (item['status'] as String?)?.toUpperCase() ?? '';
        final purchaseId = item['purchaseId'] as String?;
        final token = item['subscriptionToken'] as String?;
        if (ProPlan.fromProductId(productId) != null &&
            _activeStatuses.contains(status)) {
          hasPro = true;
          if (status == 'PAID' && purchaseId != null && purchaseId.isNotEmpty) {
            unawaited(_confirmTwoStep(purchaseId));
          }
          if (BackendService.useCloudFunctions &&
              productId != null &&
              token != null &&
              token.isNotEmpty) {
            unawaited(
              BackendService.verifyRuStorePurchase(
                productId: productId,
                purchaseToken: token,
              ),
            );
          }
        }
      }
      return hasPro;
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'RuStoreBillingAdapter.refreshProStatus',
      );
      return null;
    }
  }

  Future<void> _confirmTwoStep(String purchaseId) async {
    try {
      await _channel.invokeMethod<void>('confirmPurchase', {
        'purchaseId': purchaseId,
      });
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'RuStoreBillingAdapter._confirmTwoStep',
      );
    }
  }

  @override
  Future<BillingPurchaseResult> purchase(
    ProPlan plan, {
    String? firebaseUid,
  }) async {
    if (!_available || kIsWeb) {
      return const BillingPurchaseResult(errorCode: 'not_configured');
    }
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'purchase',
        {
          'productId': plan.id,
          if (firebaseUid != null && firebaseUid.isNotEmpty)
            'appUserId': firebaseUid,
        },
      );
      if (raw == null) {
        return const BillingPurchaseResult(errorCode: 'purchase_failed');
      }
      final status = (raw['status'] as String?) ?? 'error';
      if (status == 'cancelled') {
        return const BillingPurchaseResult(cancelled: true);
      }
      if (status == 'success') {
        final token = raw['subscriptionToken'] as String?;
        final purchaseId = raw['purchaseId'] as String?;
        if (BackendService.useCloudFunctions &&
            token != null &&
            token.isNotEmpty) {
          unawaited(
            BackendService.verifyRuStorePurchase(
              productId: plan.id,
              purchaseToken: token,
            ),
          );
        }
        return BillingPurchaseResult(
          isPro: true,
          purchaseToken: token ?? purchaseId,
          productId: plan.id,
        );
      }
      return BillingPurchaseResult(
        errorCode: (raw['errorCode'] as String?) ?? 'purchase_failed',
      );
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'RuStoreBillingAdapter.purchase',
      );
      return const BillingPurchaseResult(errorCode: 'purchase_failed');
    }
  }

  @override
  Future<BillingPurchaseResult> restore({String? firebaseUid}) async {
    if (!_available || kIsWeb) {
      return const BillingPurchaseResult(errorCode: 'not_configured');
    }
    final active = await refreshProStatus();
    if (active == null) {
      return const BillingPurchaseResult(errorCode: 'restore_failed');
    }
    return BillingPurchaseResult(isPro: active);
  }
}
