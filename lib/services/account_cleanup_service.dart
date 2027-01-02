import 'package:hive_flutter/hive_flutter.dart';

import 'error_reporter.dart';
import 'storage_service.dart';

/// Unified local cleanup executed on sign-out and `deleteAccount`.
/// Always clears sensitive progress, pending sync ops, cached workout efforts,
/// encrypted Pro cache, optional avatar/billing/widget state — while preserving
/// `fitstreak_prefs` (theme, locale, disclaimer, audio preferences).
/// On `deleteAccount`, `onboarding_completed` is reset to `false`.
class AccountCleanupService {
  static const String onboardingCompletedKey = 'onboarding_completed';
  static const String pendingSyncOpsKey = 'pending_sync_ops';
  static const String recentEffortsKey = 'recent_workout_efforts';

  final Future<Box<dynamic>> Function() _openSecureBox;
  final Future<Box<dynamic>> Function() _openPrefsBox;
  final Future<void> Function()? _clearProCache;
  final Future<void> Function()? _onBillingLogout;
  final Future<void> Function()? _onClearAvatar;
  final Future<void> Function()? _onResetWidget;
  final Future<void> Function({required bool clearOwner})? _onResetLocalState;

  AccountCleanupService({
    Future<Box<dynamic>> Function()? openSecureBox,
    Future<Box<dynamic>> Function()? openPrefsBox,
    this._clearProCache,
    this._onBillingLogout,
    this._onClearAvatar,
    this._onResetWidget,
    this._onResetLocalState,
  })  : _openSecureBox = openSecureBox ?? StorageService.openSecureBox,
        _openPrefsBox = openPrefsBox ?? StorageService.openPrefsBox;

  Future<void> _safeStep(String name, Future<void> Function()? action) async {
    if (action == null) return;
    try {
      await action();
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'AccountCleanupService.$name');
    }
  }

  Future<void> cleanupLocal({
    required bool resetOnboarding,
    bool clearOwner = true,
  }) async {
    await _safeStep('clearSecureAuxiliaryKeys', () async {
      final secure = await _openSecureBox();
      await secure.delete(pendingSyncOpsKey);
      await secure.delete(recentEffortsKey);
    });

    await _safeStep('clearProCache', _clearProCache);
    await _safeStep('onBillingLogout', _onBillingLogout);
    await _safeStep('onClearAvatar', _onClearAvatar);
    await _safeStep('onResetWidget', _onResetWidget);
    await _safeStep(
      'onResetLocalState',
      _onResetLocalState == null
          ? null
          : () => _onResetLocalState(clearOwner: clearOwner),
    );

    if (resetOnboarding) {
      await _safeStep('resetOnboardingFlag', () async {
        final prefs = await _openPrefsBox();
        await prefs.put(onboardingCompletedKey, false);
      });
    }
  }
}
