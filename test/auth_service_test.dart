import 'dart:async';
import 'dart:io' show InternetAddress, SocketException;

import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeAuthGateway implements AuthGateway {
  AuthUserInfo? user;
  final StreamController<AuthUserInfo?> _controller =
      StreamController<AuthUserInfo?>.broadcast();

  int signInAnonymouslyCalls = 0;
  int signInWithGoogleCalls = 0;
  int linkEmailCalls = 0;
  int signInEmailCalls = 0;
  int signInCustomTokenCalls = 0;
  int passwordResetCalls = 0;
  int reauthGoogleCalls = 0;
  int reauthEmailCalls = 0;
  int deleteBatchCalls = 0;
  int deleteUserCalls = 0;
  int signOutCalls = 0;
  int disconnectGoogleCalls = 0;

  String? lastLinkedEmail;
  String? lastDeletedBatchUid;
  String? lastResetEmail;
  String? lastCustomToken;
  final List<String> events = [];

  bool failAnonymous = false;
  AuthActionResult? nextLinkResult;
  AuthActionResult? nextSignInEmailResult;
  AuthActionResult? nextGoogleResult;
  AuthActionResult? nextResetResult;
  AuthActionResult? nextCustomTokenResult;
  ReauthOutcome nextReauthGoogle = ReauthOutcome.success;
  ReauthOutcome nextReauthEmail = ReauthOutcome.success;
  DeleteAccountResult nextDeleteUser = DeleteAccountResult.success;

  @override
  AuthUserInfo? get currentUser => user;

  @override
  Stream<AuthUserInfo?> get userChanges => _controller.stream;

  void emitUser(AuthUserInfo? next) {
    user = next;
    _controller.add(next);
  }

  @override
  Future<AuthUserInfo?> signInAnonymously() async {
    signInAnonymouslyCalls++;
    events.add('signInAnonymously');
    if (failAnonymous) throw StateError('network down');
    final guest = const AuthUserInfo(
      uid: 'guest-uid-1',
      isAnonymous: true,
      providerIds: [],
    );
    emitUser(guest);
    return guest;
  }

  @override
  Future<AuthActionResult> linkWithEmailPassword({
    required String email,
    required String password,
  }) async {
    linkEmailCalls++;
    lastLinkedEmail = email;
    events.add('linkEmail:$email');
    if (nextLinkResult != null) return nextLinkResult!;
    final current = user;
    if (current == null) {
      return const AuthActionResult(status: AuthActionStatus.failed);
    }
    final linked = AuthUserInfo(
      uid: current.uid, // MUST preserve uid on linkWithCredential
      email: email,
      displayName: current.displayName,
      photoUrl: current.photoUrl,
      isAnonymous: false,
      providerIds: const ['password'],
    );
    emitUser(linked);
    return AuthActionResult(status: AuthActionStatus.success, user: linked);
  }

  @override
  Future<AuthActionResult> signInWithEmailPassword({
    required String email,
    required String password,
  }) async {
    signInEmailCalls++;
    events.add('signInEmail:$email');
    if (nextSignInEmailResult != null) return nextSignInEmailResult!;
    final existing = AuthUserInfo(
      uid: 'existing-email-uid',
      email: email,
      displayName: 'Existing User',
      isAnonymous: false,
      providerIds: const ['password'],
    );
    emitUser(existing);
    return AuthActionResult(status: AuthActionStatus.success, user: existing);
  }

  @override
  Future<AuthActionResult> signInWithGoogle() async {
    signInWithGoogleCalls++;
    events.add('signInWithGoogle');
    if (nextGoogleResult != null) return nextGoogleResult!;
    const googleUser = AuthUserInfo(
      uid: 'google-uid-1',
      email: 'g@example.com',
      displayName: 'Google User',
      isAnonymous: false,
      providerIds: ['google.com'],
    );
    emitUser(googleUser);
    return const AuthActionResult(
      status: AuthActionStatus.success,
      user: googleUser,
    );
  }

  @override
  Future<AuthActionResult> sendPasswordResetEmail(String email) async {
    passwordResetCalls++;
    lastResetEmail = email;
    events.add('resetPassword:$email');
    return nextResetResult ??
        const AuthActionResult(status: AuthActionStatus.success);
  }

  @override
  Future<AuthActionResult> signInWithCustomToken(String customToken) async {
    signInCustomTokenCalls++;
    lastCustomToken = customToken;
    events.add('signInCustomToken');
    if (nextCustomTokenResult != null) return nextCustomTokenResult!;
    const tokenUser = AuthUserInfo(
      uid: 'vk-uid-1',
      displayName: 'VK Athlete',
      isAnonymous: false,
      providerIds: ['custom'],
    );
    emitUser(tokenUser);
    return const AuthActionResult(
      status: AuthActionStatus.success,
      user: tokenUser,
    );
  }

  @override
  Future<ReauthOutcome> reauthenticateWithGoogle() async {
    reauthGoogleCalls++;
    events.add('reauthGoogle');
    return nextReauthGoogle;
  }

  @override
  Future<ReauthOutcome> reauthenticateWithEmailPassword({
    required String email,
    required String password,
  }) async {
    reauthEmailCalls++;
    events.add('reauthEmail');
    return nextReauthEmail;
  }

  @override
  Future<void> deleteCloudDataBatch(String uid) async {
    deleteBatchCalls++;
    lastDeletedBatchUid = uid;
    events.add('deleteCloudDataBatch:$uid');
  }

  @override
  Future<DeleteAccountResult> deleteCurrentUser() async {
    deleteUserCalls++;
    events.add('deleteCurrentUser');
    if (nextDeleteUser == DeleteAccountResult.success) {
      emitUser(null);
    }
    return nextDeleteUser;
  }

  @override
  Future<void> disconnectGoogleSafely() async {
    disconnectGoogleCalls++;
    events.add('disconnectGoogle');
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    events.add('signOut');
    emitUser(null);
  }

  void dispose() {
    _controller.close();
  }
}

void main() {
  group('Slice 1: Guest profile creation', () {
    test('creates anonymous guest profile when no user is signed in', () async {
      final gateway = FakeAuthGateway();
      final service = AuthService(
        gateway: gateway,
        storeConfig: const StoreConfig(channel: 'rustore'),
      );

      final user = await service.ensureGuestProfile();

      expect(user, isNotNull);
      expect(user!.uid, 'guest-uid-1');
      expect(user.isAnonymous, isTrue);
      expect(user.isGuest, isTrue);
      expect(gateway.signInAnonymouslyCalls, 1);
      gateway.dispose();
    });

    test('returns existing user without creating a new guest session', () async {
      final gateway = FakeAuthGateway()
        ..user = const AuthUserInfo(
          uid: 'existing-1',
          email: 'a@b.com',
          isAnonymous: false,
          providerIds: ['password'],
        );
      final service = AuthService(
        gateway: gateway,
        storeConfig: const StoreConfig(channel: 'appgallery'),
      );

      final user = await service.ensureGuestProfile();

      expect(user?.uid, 'existing-1');
      expect(user?.isAnonymous, isFalse);
      expect(gateway.signInAnonymouslyCalls, 0);
      gateway.dispose();
    });

    test('returns null cleanly if anonymous sign-in fails offline', () async {
      final gateway = FakeAuthGateway()..failAnonymous = true;
      final service = AuthService(
        gateway: gateway,
        storeConfig: const StoreConfig(channel: 'rustore'),
      );

      final user = await service.ensureGuestProfile();

      expect(user, isNull);
      gateway.dispose();
    });
  });

  group('Slice 2: Email linking, conflict, Google gate & VK ID slot', () {
    test('links Email/Password across all flavors preserving guest uid', () async {
      for (final channel in ['rustore', 'appgallery', 'google_play']) {
        final gateway = FakeAuthGateway()
          ..user = const AuthUserInfo(
            uid: 'guest-uid-keep',
            isAnonymous: true,
          );
        final service = AuthService(
          gateway: gateway,
          storeConfig: StoreConfig(channel: channel),
        );

        final result = await service.linkWithEmailPassword(
          email: '  athlete@example.com ',
          password: 'Password123',
        );

        expect(result.isSuccess, isTrue, reason: 'channel=$channel');
        expect(result.user?.uid, 'guest-uid-keep', reason: 'channel=$channel');
        expect(result.user?.isAnonymous, isFalse, reason: 'channel=$channel');
        expect(
          result.user?.email,
          'athlete@example.com',
          reason: 'channel=$channel',
        );
        expect(gateway.linkEmailCalls, 1);
        gateway.dispose();
      }
    });

    test('rejects weak password or invalid email before calling gateway', () async {
      final gateway = FakeAuthGateway()
        ..user = const AuthUserInfo(uid: 'guest-1', isAnonymous: true);
      final service = AuthService(
        gateway: gateway,
        storeConfig: const StoreConfig(channel: 'rustore'),
      );

      final badEmail = await service.linkWithEmailPassword(
        email: 'not-an-email',
        password: 'Password123',
      );
      final shortPass = await service.linkWithEmailPassword(
        email: 'ok@example.com',
        password: '123',
      );

      expect(badEmail.status, AuthActionStatus.invalidEmail);
      expect(shortPass.status, AuthActionStatus.weakPassword);
      expect(gateway.linkEmailCalls, 0);
      gateway.dispose();
    });

    test('returns accountConflict when email is already registered (no auto-merge)', () async {
      final gateway = FakeAuthGateway()
        ..user = const AuthUserInfo(uid: 'guest-1', isAnonymous: true)
        ..nextLinkResult = const AuthActionResult(
          status: AuthActionStatus.accountConflict,
          errorCode: 'credential-already-in-use',
        );
      final service = AuthService(
        gateway: gateway,
        storeConfig: const StoreConfig(channel: 'rustore'),
      );

      final result = await service.linkWithEmailPassword(
        email: 'taken@example.com',
        password: 'Password123',
      );

      expect(result.status, AuthActionStatus.accountConflict);
      expect(gateway.currentUser?.uid, 'guest-1');
      gateway.dispose();
    });

    test('switchToExistingEmailAccount backs up previous owner before switching', () async {
      final gateway = FakeAuthGateway()
        ..user = const AuthUserInfo(uid: 'guest-1', isAnonymous: true);
      final events = <String>[];
      final service = AuthService(
        gateway: gateway,
        storeConfig: const StoreConfig(channel: 'rustore'),
        onSavePrevOwnerBackup: () async => events.add('backup'),
        onClearProCache: () async => events.add('clearProCache'),
        onLoadFromCloud: () async => events.add('loadFromCloud'),
      );

      final res = await service.switchToExistingEmailAccount(
        email: 'existing@example.com',
        password: 'Password123',
      );

      expect(res.isSuccess, isTrue);
      expect(res.user?.uid, 'existing-email-uid');
      expect(events, ['backup', 'clearProCache', 'loadFromCloud']);
      gateway.dispose();
    });

    test('blocks Google Sign-In in rustore and appgallery, allows in googlePlay', () async {
      for (final channel in ['rustore', 'appgallery']) {
        final gateway = FakeAuthGateway();
        final service = AuthService(
          gateway: gateway,
          storeConfig: StoreConfig(channel: channel),
        );

        final res = await service.signInWithGoogle();
        expect(res.status, AuthActionStatus.unsupported, reason: channel);
        expect(gateway.signInWithGoogleCalls, 0, reason: channel);
        gateway.dispose();
      }

      final playGateway = FakeAuthGateway();
      final playService = AuthService(
        gateway: playGateway,
        storeConfig: const StoreConfig(channel: 'google_play'),
      );
      final playRes = await playService.signInWithGoogle();
      expect(playRes.isSuccess, isTrue);
      expect(playGateway.signInWithGoogleCalls, 1);
      playGateway.dispose();
    });

    test('VK ID slot is dormant stub and custom token slot delegates to gateway', () async {
      final gateway = FakeAuthGateway();
      final service = AuthService(
        gateway: gateway,
        storeConfig: const StoreConfig(channel: 'rustore'),
      );

      expect(service.vkIdSlot.isAvailable, isFalse);
      expect(service.vkIdSlot.providerName, 'VK ID');
      final vkRes = await service.vkIdSlot.signInOrLink();
      expect(vkRes.status, AuthActionStatus.unsupported);

      final tokenRes = await service.signInWithCustomToken('jwt-from-blaze');
      expect(tokenRes.isSuccess, isTrue);
      expect(gateway.lastCustomToken, 'jwt-from-blaze');
      gateway.dispose();
    });

    test('sendPasswordResetEmail trims email and calls gateway', () async {
      final gateway = FakeAuthGateway();
      final service = AuthService(
        gateway: gateway,
        storeConfig: const StoreConfig(channel: 'rustore'),
      );

      final res = await service.sendPasswordResetEmail('  user@fit.app  ');
      expect(res.isSuccess, isTrue);
      expect(gateway.lastResetEmail, 'user@fit.app');

      final invalid = await service.sendPasswordResetEmail('bad');
      expect(invalid.status, AuthActionStatus.invalidEmail);
      gateway.dispose();
    });
  });

  group('Slice 3: VPN-resilient online probe', () {
    test('returns true when first host fails and another host resolves', () async {
      final result = await AuthService.checkOnline(
        hosts: const ['blocked.example', 'reachable.example'],
        timeout: const Duration(seconds: 2),
        lookup: (host) async {
          if (host == 'blocked.example') {
            throw const SocketException('DNS blocked');
          }
          return [InternetAddress.loopbackIPv4];
        },
      );

      expect(result, isTrue);
    });

    test('returns false when all hosts throw or return empty results', () async {
      final result = await AuthService.checkOnline(
        hosts: const ['a.example', 'b.example'],
        timeout: const Duration(seconds: 2),
        lookup: (host) async {
          if (host == 'a.example') {
            throw const SocketException('failed');
          }
          return const <InternetAddress>[];
        },
      );

      expect(result, isFalse);
    });

    test('returns false on timeout when lookups hang', () async {
      final result = await AuthService.checkOnline(
        hosts: const ['slow-a.example', 'slow-b.example'],
        timeout: const Duration(milliseconds: 50),
        lookup: (_) => Completer<List<InternetAddress>>().future,
      );

      expect(result, isFalse);
    });
  });
}
