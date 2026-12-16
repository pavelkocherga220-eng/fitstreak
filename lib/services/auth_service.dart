import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'error_reporter.dart';

enum DeleteAccountResult {
  success,
  cancelled,
  requiresRecentLogin,
  failed,
}

enum _ReauthOutcome {
  success,
  cancelled,
  failed,
}

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn();

  // Поток, который сообщает приложению, вошёл пользователь или нет
  Stream<User?> get userStream => _auth.authStateChanges();

  Future<UserCredential?> signInWithGoogle() async {
    try {
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) return null; // Пользователь отменил вход

      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      return await _auth.signInWithCredential(credential);
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'AuthService.signInWithGoogle');
      return null;
    }
  }

  Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'AuthService.signOut');
    }
    await _auth.signOut();
  }

  /// Удаляет облачные данные пользователя в Firestore и сам аккаунт Firebase Auth.
  /// При необходимости повторной авторизации сначала подтверждает вход через Google,
  /// чтобы отмена или сбой повторной авторизации не удалили данные пользователя.
  Future<DeleteAccountResult> deleteAccount() async {
    final user = _auth.currentUser;
    if (user == null) return DeleteAccountResult.failed;

    final uid = user.uid;
    final isGoogleUser = user.providerData
        .any((p) => p.providerId == GoogleAuthProvider.PROVIDER_ID);

    if (isGoogleUser) {
      final reauth = await _reauthenticateWithGoogle(user);
      if (reauth == _ReauthOutcome.cancelled) {
        return DeleteAccountResult.cancelled;
      }
      if (reauth == _ReauthOutcome.failed) {
        return DeleteAccountResult.failed;
      }
    } else {
      final lastSignIn = user.metadata.lastSignInTime;
      if (lastSignIn != null &&
          DateTime.now().difference(lastSignIn) > const Duration(minutes: 5)) {
        ErrorReporter.log(
          'deleteAccount aborted: requires recent login (>5m)',
        );
        return DeleteAccountResult.requiresRecentLogin;
      }
    }

    try {
      await _deleteCloudData(uid);
      await user.delete();
      await _safeGoogleDisconnect();
      return DeleteAccountResult.success;
    } on FirebaseAuthException catch (e, stack) {
      if (e.code == 'requires-recent-login') {
        ErrorReporter.record(
          e,
          stack,
          reason: 'AuthService.deleteAccount(requires-recent-login)',
        );
        return DeleteAccountResult.requiresRecentLogin;
      }
      ErrorReporter.record(
        e,
        stack,
        reason: 'AuthService.deleteAccount(${e.code})',
      );
      return DeleteAccountResult.failed;
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'AuthService.deleteAccount');
      return DeleteAccountResult.failed;
    }
  }

  Future<void> _deleteCloudData(String uid) async {
    final db = FirebaseFirestore.instance;
    await db.collection('users').doc(uid).delete();
    await db.collection('leaderboard').doc(uid).delete();
  }

  Future<_ReauthOutcome> _reauthenticateWithGoogle(User user) async {
    try {
      final googleUser = await _googleSignIn.signIn();
      if (googleUser == null) return _ReauthOutcome.cancelled;
      final googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      await user.reauthenticateWithCredential(credential);
      return _ReauthOutcome.success;
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'AuthService._reauthenticateWithGoogle',
      );
      return _ReauthOutcome.failed;
    }
  }

  Future<void> _safeGoogleDisconnect() async {
    try {
      await _googleSignIn.disconnect();
    } catch (_) {
      try {
        await _googleSignIn.signOut();
      } catch (_) {}
    }
  }
}
