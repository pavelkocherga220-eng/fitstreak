import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

enum DeleteAccountResult {
  success,
  cancelled,
  requiresRecentLogin,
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
    } catch (e) {
      debugPrint('Ошибка входа: $e');
      return null;
    }
  }

  Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();
    } catch (e) {
      debugPrint('Google signOut error: $e');
    }
    await _auth.signOut();
  }

  /// Удаляет облачные данные пользователя в Firestore и сам аккаунт Firebase Auth.
  /// При необходимости повторной авторизации запрашивает повторный вход через Google.
  Future<DeleteAccountResult> deleteAccount() async {
    final user = _auth.currentUser;
    if (user == null) return DeleteAccountResult.failed;

    final uid = user.uid;

    try {
      await _deleteCloudData(uid);
      await user.delete();
      await _safeGoogleDisconnect();
      return DeleteAccountResult.success;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'requires-recent-login') {
        final reauthed = await _reauthenticateWithGoogle(user);
        if (!reauthed) return DeleteAccountResult.cancelled;
        try {
          await _deleteCloudData(uid);
          await user.delete();
          await _safeGoogleDisconnect();
          return DeleteAccountResult.success;
        } catch (retryError) {
          debugPrint('Ошибка удаления аккаунта после повторного входа: $retryError');
          return DeleteAccountResult.failed;
        }
      }
      debugPrint('FirebaseAuth delete error (${e.code}): ${e.message}');
      return DeleteAccountResult.failed;
    } catch (e) {
      debugPrint('Ошибка удаления аккаунта: $e');
      return DeleteAccountResult.failed;
    }
  }

  Future<void> _deleteCloudData(String uid) async {
    final db = FirebaseFirestore.instance;
    try {
      await db.collection('users').doc(uid).delete();
    } catch (e) {
      debugPrint('delete users/$uid error: $e');
    }
    try {
      await db.collection('leaderboard').doc(uid).delete();
    } catch (e) {
      debugPrint('delete leaderboard/$uid error: $e');
    }
  }

  Future<bool> _reauthenticateWithGoogle(User user) async {
    try {
      final googleUser = await _googleSignIn.signIn();
      if (googleUser == null) return false;
      final googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      await user.reauthenticateWithCredential(credential);
      return true;
    } catch (e) {
      debugPrint('Re-auth error: $e');
      return false;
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
