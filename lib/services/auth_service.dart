import 'dart:async';
import 'dart:io' show InternetAddress;

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;

import '../config/store_config.dart';
import 'account_cleanup_service.dart';
import 'auth_models.dart';
import 'error_reporter.dart';
import 'firebase_auth_gateway.dart';

export 'auth_models.dart';

class AuthService {
  static final RegExp _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static const int minPasswordLength = 6;

  final AuthGateway _gateway;
  final StoreConfig _storeConfig;
  final CustomTokenAuthSlot _vkIdSlot;
  final AccountCleanupService? _cleanupService;
  final Future<bool> Function() _isOnline;
  final Future<void> Function()? _onSavePrevOwnerBackup;
  final Future<void> Function()? _onClearProCache;
  final Future<void> Function()? _onLoadFromCloud;
  final Future<void> Function()? _onFlushCloud;
  final void Function()? _onNavigateToOnboarding;

  AuthService({
    AuthGateway? gateway,
    StoreConfig? storeConfig,
    CustomTokenAuthSlot? vkIdSlot,
    this._cleanupService,
    Future<bool> Function()? isOnline,
    this._onSavePrevOwnerBackup,
    this._onClearProCache,
    this._onLoadFromCloud,
    this._onFlushCloud,
    this._onNavigateToOnboarding,
  })  : _gateway = gateway ?? FirebaseAuthGateway(),
        _storeConfig = storeConfig ?? StoreConfig.fromEnvironment(),
        _vkIdSlot = vkIdSlot ?? const VkIdAuthSlotStub(),
        _isOnline = isOnline ?? _defaultOnlineCheck;

  static const List<String> _onlineProbeHosts = [
    'firestore.googleapis.com',
    'identitytoolkit.googleapis.com',
    'www.gstatic.com',
  ];

  @visibleForTesting
  static Future<bool> checkOnline({
    Future<List<InternetAddress>> Function(String host)? lookup,
    Duration timeout = const Duration(seconds: 5),
    List<String> hosts = _onlineProbeHosts,
  }) async {
    if (hosts.isEmpty) return false;
    final resolve = lookup ?? InternetAddress.lookup;
    final completer = Completer<bool>();
    var remaining = hosts.length;

    for (final host in hosts) {
      unawaited(() async {
        try {
          final result = await resolve(host);
          final reachable =
              result.isNotEmpty && result.first.rawAddress.isNotEmpty;
          if (reachable && !completer.isCompleted) {
            completer.complete(true);
            return;
          }
        } catch (_) {
          // Individual host lookup failed (e.g. split DNS / VPN block); wait for others.
        } finally {
          remaining--;
          if (remaining == 0 && !completer.isCompleted) {
            completer.complete(false);
          }
        }
      }());
    }

    return completer.future.timeout(timeout, onTimeout: () => false);
  }

  static Future<bool> _defaultOnlineCheck() async {
    if (kIsWeb) return true;
    return checkOnline();
  }

  AuthUserInfo? get currentUser => _gateway.currentUser;

  /// Stream of current user info across auth state & profile updates.
  Stream<AuthUserInfo?> get userStream => _gateway.userChanges;

  CustomTokenAuthSlot get vkIdSlot => _vkIdSlot;

  StoreConfig get storeConfig => _storeConfig;

  static bool isValidEmail(String email) => _emailRegex.hasMatch(email.trim());

  /// Ensures a Guest Profile (`signInAnonymously`) exists without blocking offline launch.
  Future<AuthUserInfo?> ensureGuestProfile() async {
    final existing = _gateway.currentUser;
    if (existing != null) return existing;
    try {
      return await _gateway.signInAnonymously();
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'AuthService.ensureGuestProfile');
      return null;
    }
  }

  /// Links Email/Password to the current profile (all Store Flavors) preserving `uid`.
  /// Returns [AuthActionStatus.accountConflict] if the email belongs to another account.
  Future<AuthActionResult> linkWithEmailPassword({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = email.trim();
    if (!isValidEmail(normalizedEmail)) {
      return const AuthActionResult(status: AuthActionStatus.invalidEmail);
    }
    if (password.length < minPasswordLength) {
      return const AuthActionResult(status: AuthActionStatus.weakPassword);
    }
    final user = _gateway.currentUser ?? await ensureGuestProfile();
    if (user == null) {
      return const AuthActionResult(status: AuthActionStatus.failed);
    }
    return _gateway.linkWithEmailPassword(
      email: normalizedEmail,
      password: password,
    );
  }

  /// Signs in to an existing Email/Password account.
  /// When switching from an existing profile (e.g. Guest Profile), saves
  /// `fitstreak_data_prev_owner` backup BEFORE changing auth owner.
  Future<AuthActionResult> switchToExistingEmailAccount({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = email.trim();
    if (!isValidEmail(normalizedEmail)) {
      return const AuthActionResult(status: AuthActionStatus.invalidEmail);
    }
    if (password.isEmpty) {
      return const AuthActionResult(status: AuthActionStatus.invalidCredentials);
    }
    final previousUid = _gateway.currentUser?.uid;
    if (previousUid != null) {
      await _onSavePrevOwnerBackup?.call();
    }
    final result = await _gateway.signInWithEmailPassword(
      email: normalizedEmail,
      password: password,
    );
    if (result.isSuccess) {
      await _onClearProCache?.call();
      await _onLoadFromCloud?.call();
    }
    return result;
  }

  /// Sends a password reset email (used in sign-in & delete-account re-auth dialogs).
  Future<AuthActionResult> sendPasswordResetEmail(String email) async {
    final normalizedEmail = email.trim();
    if (!isValidEmail(normalizedEmail)) {
      return const AuthActionResult(status: AuthActionStatus.invalidEmail);
    }
    return _gateway.sendPasswordResetEmail(normalizedEmail);
  }

  /// Custom Token sign-in slot reserved for future VK ID backend integration (Blaze).
  Future<AuthActionResult> signInWithCustomToken(String customToken) async {
    if (customToken.trim().isEmpty) {
      return const AuthActionResult(status: AuthActionStatus.invalidCredentials);
    }
    return _gateway.signInWithCustomToken(customToken);
  }

  /// Signs in with Google strictly in `googlePlay`.
  Future<AuthActionResult> signInWithGoogle({bool backupPrevious = false}) async {
    if (!_storeConfig.isGooglePlay) {
      return const AuthActionResult(
        status: AuthActionStatus.unsupported,
        errorCode: 'google_signin_disabled_for_store',
      );
    }
    final previousUid = _gateway.currentUser?.uid;
    if (backupPrevious && previousUid != null) {
      await _onSavePrevOwnerBackup?.call();
    }
    final result = await _gateway.signInWithGoogle();
    if (result.isSuccess && previousUid != null && result.user?.uid != previousUid) {
      await _onClearProCache?.call();
    }
    return result;
  }

  Future<void> signOut() async {
    await _onFlushCloud?.call();
    await _gateway.signOut();
    await _cleanupService?.cleanupLocal(resetOnboarding: false);
  }

  /// Deletes cloud docs atomically via `WriteBatch` and removes Firebase Auth account.
  /// Blocked when offline; requires fresh re-authentication for Google/Email users.
  /// For Spark anonymous guests hitting `requires-recent-login`, falls back to `signOut()`
  /// after cloud batch deletion. Preserves `fitstreak_prefs` except `onboarding_completed = false`.
  Future<DeleteAccountResult> deleteAccount({String? password}) async {
    final user = _gateway.currentUser;
    if (user == null) return DeleteAccountResult.failed;

    final online = await _isOnline();
    if (!online) {
      return DeleteAccountResult.offline;
    }

    final uid = user.uid;
    if (user.isGoogleUser) {
      final reauth = await _gateway.reauthenticateWithGoogle();
      if (reauth == ReauthOutcome.cancelled) {
        return DeleteAccountResult.cancelled;
      }
      if (reauth != ReauthOutcome.success) {
        return DeleteAccountResult.failed;
      }
    } else if (user.hasPasswordProvider) {
      final email = user.email;
      if (email == null ||
          email.isEmpty ||
          password == null ||
          password.isEmpty) {
        return DeleteAccountResult.requiresRecentLogin;
      }
      final reauth = await _gateway.reauthenticateWithEmailPassword(
        email: email,
        password: password,
      );
      if (reauth == ReauthOutcome.invalidCredentials) {
        return DeleteAccountResult.invalidCredentials;
      }
      if (reauth != ReauthOutcome.success) {
        return DeleteAccountResult.failed;
      }
    }

    try {
      await _gateway.deleteCloudDataBatch(uid);
      final deleteRes = await _gateway.deleteCurrentUser();
      if (deleteRes == DeleteAccountResult.requiresRecentLogin &&
          user.isAnonymous) {
        await _gateway.signOut();
      } else if (deleteRes != DeleteAccountResult.success) {
        return deleteRes;
      }
      if (user.isGoogleUser) {
        await _gateway.disconnectGoogleSafely();
      }
      await _cleanupService?.cleanupLocal(resetOnboarding: true);
      _onNavigateToOnboarding?.call();
      return DeleteAccountResult.success;
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'AuthService.deleteAccount');
      return DeleteAccountResult.failed;
    }
  }
}
