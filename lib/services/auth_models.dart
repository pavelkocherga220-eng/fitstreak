import 'package:flutter/foundation.dart' show immutable;

/// Lightweight immutable representation of the signed-in user.
/// Keeps UI, providers, and tests decoupled from `firebase_auth.User`.
@immutable
class AuthUserInfo {
  final String uid;
  final String? email;
  final String? displayName;
  final String? photoUrl;
  final bool isAnonymous;
  final List<String> providerIds;

  const AuthUserInfo({
    required this.uid,
    this.email,
    this.displayName,
    this.photoUrl,
    required this.isAnonymous,
    this.providerIds = const [],
  });

  bool get isGuest => isAnonymous;

  bool get isGoogleUser => providerIds.contains('google.com');

  bool get hasPasswordProvider => providerIds.contains('password');

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! AuthUserInfo) return false;
    if (other.uid != uid ||
        other.email != email ||
        other.displayName != displayName ||
        other.photoUrl != photoUrl ||
        other.isAnonymous != isAnonymous ||
        other.providerIds.length != providerIds.length) {
      return false;
    }
    for (var i = 0; i < providerIds.length; i++) {
      if (other.providerIds[i] != providerIds[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
        uid,
        email,
        displayName,
        photoUrl,
        isAnonymous,
        Object.hashAll(providerIds),
      );
}

enum AuthActionStatus {
  success,
  cancelled,
  accountConflict,
  invalidCredentials,
  weakPassword,
  invalidEmail,
  offline,
  unsupported,
  failed,
}

@immutable
class AuthActionResult {
  final AuthActionStatus status;
  final AuthUserInfo? user;
  final String? errorCode;
  final String? message;

  const AuthActionResult({
    required this.status,
    this.user,
    this.errorCode,
    this.message,
  });

  bool get isSuccess => status == AuthActionStatus.success;
}

enum DeleteAccountResult {
  success,
  cancelled,
  requiresRecentLogin,
  invalidCredentials,
  offline,
  failed,
}

enum ReauthOutcome {
  success,
  cancelled,
  invalidCredentials,
  failed,
}

/// Dormant slot for Custom Token providers (e.g. VK ID on Firebase Blaze).
abstract interface class CustomTokenAuthSlot {
  String get providerName;
  bool get isAvailable;
  Future<AuthActionResult> signInOrLink({bool linkCurrent = true});
}

/// Spark-mode stub for VK ID Custom Token auth until Blaze backend is live.
class VkIdAuthSlotStub implements CustomTokenAuthSlot {
  const VkIdAuthSlotStub();

  @override
  String get providerName => 'VK ID';

  @override
  bool get isAvailable => false;

  @override
  Future<AuthActionResult> signInOrLink({bool linkCurrent = true}) async =>
      const AuthActionResult(
        status: AuthActionStatus.unsupported,
        errorCode: 'vk_id_not_configured',
        message: 'VK ID requires Firebase Blaze custom token endpoint.',
      );
}

/// Thin injectable boundary over Firebase Auth, Google Sign-In, and Firestore batch deletion.
abstract interface class AuthGateway {
  AuthUserInfo? get currentUser;

  Stream<AuthUserInfo?> get userChanges;

  Future<AuthUserInfo?> signInAnonymously();

  Future<AuthActionResult> linkWithEmailPassword({
    required String email,
    required String password,
  });

  Future<AuthActionResult> signInWithEmailPassword({
    required String email,
    required String password,
  });

  Future<AuthActionResult> signInWithGoogle();

  Future<AuthActionResult> sendPasswordResetEmail(String email);

  Future<AuthActionResult> signInWithCustomToken(String customToken);

  Future<ReauthOutcome> reauthenticateWithGoogle();

  Future<ReauthOutcome> reauthenticateWithEmailPassword({
    required String email,
    required String password,
  });

  Future<void> deleteCloudDataBatch(String uid);

  Future<DeleteAccountResult> deleteCurrentUser();

  Future<void> disconnectGoogleSafely();

  Future<void> signOut();
}
