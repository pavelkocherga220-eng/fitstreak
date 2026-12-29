import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'auth_models.dart';
import 'error_reporter.dart';

/// Production [AuthGateway] backed by Firebase Auth, Google Sign-In, and Firestore `WriteBatch`.
/// Lazily accesses Firebase instances so constructing it before `Firebase.initializeApp()` is safe.
class FirebaseAuthGateway implements AuthGateway {
  final GoogleSignIn _googleSignIn;

  FirebaseAuthGateway({GoogleSignIn? googleSignIn})
      : _googleSignIn = googleSignIn ?? GoogleSignIn();

  bool get _hasFirebase => Firebase.apps.isNotEmpty;

  FirebaseAuth get _auth => FirebaseAuth.instance;
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  static AuthUserInfo _toUserInfo(User user) => AuthUserInfo(
        uid: user.uid,
        email: user.email,
        displayName: user.displayName,
        photoUrl: user.photoURL,
        isAnonymous: user.isAnonymous,
        providerIds: user.providerData
            .map((p) => p.providerId)
            .where((id) => id.isNotEmpty)
            .toList(growable: false),
      );

  static AuthActionStatus _mapAuthErrorCode(String code) {
    switch (code) {
      case 'credential-already-in-use':
      case 'email-already-in-use':
      case 'account-exists-with-different-credential':
        return AuthActionStatus.accountConflict;
      case 'wrong-password':
      case 'invalid-credential':
      case 'user-not-found':
        return AuthActionStatus.invalidCredentials;
      case 'weak-password':
        return AuthActionStatus.weakPassword;
      case 'invalid-email':
        return AuthActionStatus.invalidEmail;
      case 'network-request-failed':
        return AuthActionStatus.offline;
      default:
        return AuthActionStatus.failed;
    }
  }

  @override
  AuthUserInfo? get currentUser {
    if (!_hasFirebase) return null;
    final user = _auth.currentUser;
    return user == null ? null : _toUserInfo(user);
  }

  @override
  Stream<AuthUserInfo?> get userChanges {
    if (!_hasFirebase) {
      return Stream<AuthUserInfo?>.value(null).asBroadcastStream();
    }
    return _auth.userChanges().map(
          (user) => user == null ? null : _toUserInfo(user),
        );
  }

  @override
  Future<AuthUserInfo?> signInAnonymously() async {
    if (!_hasFirebase) return null;
    final cred = await _auth.signInAnonymously();
    final user = cred.user;
    return user == null ? null : _toUserInfo(user);
  }

  @override
  Future<AuthActionResult> linkWithEmailPassword({
    required String email,
    required String password,
  }) async {
    if (!_hasFirebase) {
      return const AuthActionResult(status: AuthActionStatus.failed);
    }
    final user = _auth.currentUser;
    if (user == null) {
      return const AuthActionResult(status: AuthActionStatus.failed);
    }
    try {
      final credential = EmailAuthProvider.credential(
        email: email.trim(),
        password: password,
      );
      final res = await user.linkWithCredential(credential);
      final linked = res.user ?? _auth.currentUser;
      return AuthActionResult(
        status: AuthActionStatus.success,
        user: linked == null ? null : _toUserInfo(linked),
      );
    } on FirebaseAuthException catch (e, stack) {
      if (e.code != 'credential-already-in-use' &&
          e.code != 'email-already-in-use') {
        ErrorReporter.record(
          e,
          stack,
          reason: 'FirebaseAuthGateway.linkWithEmailPassword(${e.code})',
        );
      }
      return AuthActionResult(
        status: _mapAuthErrorCode(e.code),
        errorCode: e.code,
        message: e.message,
      );
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'FirebaseAuthGateway.linkWithEmailPassword',
      );
      return const AuthActionResult(status: AuthActionStatus.failed);
    }
  }

  @override
  Future<AuthActionResult> signInWithEmailPassword({
    required String email,
    required String password,
  }) async {
    if (!_hasFirebase) {
      return const AuthActionResult(status: AuthActionStatus.failed);
    }
    try {
      final res = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = res.user;
      return AuthActionResult(
        status: AuthActionStatus.success,
        user: user == null ? null : _toUserInfo(user),
      );
    } on FirebaseAuthException catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'FirebaseAuthGateway.signInWithEmailPassword(${e.code})',
      );
      return AuthActionResult(
        status: _mapAuthErrorCode(e.code),
        errorCode: e.code,
        message: e.message,
      );
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'FirebaseAuthGateway.signInWithEmailPassword',
      );
      return const AuthActionResult(status: AuthActionStatus.failed);
    }
  }

  @override
  Future<AuthActionResult> signInWithGoogle() async {
    if (!_hasFirebase) {
      return const AuthActionResult(status: AuthActionStatus.failed);
    }
    try {
      final googleUser = await _googleSignIn.signIn();
      if (googleUser == null) {
        return const AuthActionResult(status: AuthActionStatus.cancelled);
      }
      final googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      final res = await _auth.signInWithCredential(credential);
      final user = res.user;
      return AuthActionResult(
        status: AuthActionStatus.success,
        user: user == null ? null : _toUserInfo(user),
      );
    } on FirebaseAuthException catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'FirebaseAuthGateway.signInWithGoogle(${e.code})',
      );
      return AuthActionResult(
        status: _mapAuthErrorCode(e.code),
        errorCode: e.code,
        message: e.message,
      );
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'FirebaseAuthGateway.signInWithGoogle',
      );
      return const AuthActionResult(status: AuthActionStatus.failed);
    }
  }

  @override
  Future<AuthActionResult> sendPasswordResetEmail(String email) async {
    if (!_hasFirebase) {
      return const AuthActionResult(status: AuthActionStatus.failed);
    }
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
      return const AuthActionResult(status: AuthActionStatus.success);
    } on FirebaseAuthException catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'FirebaseAuthGateway.sendPasswordResetEmail(${e.code})',
      );
      return AuthActionResult(
        status: _mapAuthErrorCode(e.code),
        errorCode: e.code,
        message: e.message,
      );
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'FirebaseAuthGateway.sendPasswordResetEmail',
      );
      return const AuthActionResult(status: AuthActionStatus.failed);
    }
  }

  @override
  Future<AuthActionResult> signInWithCustomToken(String customToken) async {
    if (!_hasFirebase) {
      return const AuthActionResult(status: AuthActionStatus.failed);
    }
    try {
      final res = await _auth.signInWithCustomToken(customToken);
      final user = res.user;
      return AuthActionResult(
        status: AuthActionStatus.success,
        user: user == null ? null : _toUserInfo(user),
      );
    } on FirebaseAuthException catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'FirebaseAuthGateway.signInWithCustomToken(${e.code})',
      );
      return AuthActionResult(
        status: _mapAuthErrorCode(e.code),
        errorCode: e.code,
        message: e.message,
      );
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'FirebaseAuthGateway.signInWithCustomToken',
      );
      return const AuthActionResult(status: AuthActionStatus.failed);
    }
  }

  @override
  Future<ReauthOutcome> reauthenticateWithGoogle() async {
    if (!_hasFirebase) return ReauthOutcome.failed;
    final user = _auth.currentUser;
    if (user == null) return ReauthOutcome.failed;
    try {
      final googleUser = await _googleSignIn.signIn();
      if (googleUser == null) return ReauthOutcome.cancelled;
      final googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      await user.reauthenticateWithCredential(credential);
      return ReauthOutcome.success;
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'FirebaseAuthGateway.reauthenticateWithGoogle',
      );
      return ReauthOutcome.failed;
    }
  }

  @override
  Future<ReauthOutcome> reauthenticateWithEmailPassword({
    required String email,
    required String password,
  }) async {
    if (!_hasFirebase) return ReauthOutcome.failed;
    final user = _auth.currentUser;
    if (user == null) return ReauthOutcome.failed;
    try {
      final credential = EmailAuthProvider.credential(
        email: email.trim(),
        password: password,
      );
      await user.reauthenticateWithCredential(credential);
      return ReauthOutcome.success;
    } on FirebaseAuthException catch (e, stack) {
      if (e.code == 'wrong-password' ||
          e.code == 'invalid-credential' ||
          e.code == 'user-mismatch') {
        return ReauthOutcome.invalidCredentials;
      }
      ErrorReporter.record(
        e,
        stack,
        reason:
            'FirebaseAuthGateway.reauthenticateWithEmailPassword(${e.code})',
      );
      return ReauthOutcome.failed;
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'FirebaseAuthGateway.reauthenticateWithEmailPassword',
      );
      return ReauthOutcome.failed;
    }
  }

  @override
  Future<void> deleteCloudDataBatch(String uid) async {
    if (!_hasFirebase) return;
    final batch = _db.batch();
    batch.delete(_db.collection('users').doc(uid));
    batch.delete(_db.collection('leaderboard').doc(uid));
    await batch.commit();
  }

  @override
  Future<DeleteAccountResult> deleteCurrentUser() async {
    if (!_hasFirebase) return DeleteAccountResult.failed;
    final user = _auth.currentUser;
    if (user == null) return DeleteAccountResult.failed;
    try {
      await user.delete();
      return DeleteAccountResult.success;
    } on FirebaseAuthException catch (e, stack) {
      if (e.code == 'requires-recent-login') {
        ErrorReporter.record(
          e,
          stack,
          reason: 'FirebaseAuthGateway.deleteCurrentUser(requires-recent-login)',
        );
        return DeleteAccountResult.requiresRecentLogin;
      }
      ErrorReporter.record(
        e,
        stack,
        reason: 'FirebaseAuthGateway.deleteCurrentUser(${e.code})',
      );
      return DeleteAccountResult.failed;
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'FirebaseAuthGateway.deleteCurrentUser',
      );
      return DeleteAccountResult.failed;
    }
  }

  @override
  Future<void> disconnectGoogleSafely() async {
    try {
      await _googleSignIn.disconnect();
    } catch (_) {
      try {
        await _googleSignIn.signOut();
      } catch (e, stack) {
        ErrorReporter.record(
          e,
          stack,
          reason: 'FirebaseAuthGateway.disconnectGoogleSafely.signOut',
        );
      }
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'FirebaseAuthGateway.signOut');
    }
    if (_hasFirebase) {
      await _auth.signOut();
    }
  }
}
