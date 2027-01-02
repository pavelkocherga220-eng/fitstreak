import 'package:fitstreak/config/store_config.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/auth_provider.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/providers/theme_provider.dart';
import 'package:fitstreak/screens/profile_screen.dart';
import 'package:fitstreak/services/auth_service.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'auth_service_test.dart' show FakeAuthGateway;

class _FakeStreakNotifier extends StreakNotifier {
  final StreakState _initial;
  _FakeStreakNotifier(this._initial);

  @override
  StreakState build() => _initial;

  @override
  Future<void> saveAll({bool cloud = true}) async {}

  @override
  Future<bool> loadFromCloud() async => false;

  @override
  Future<void> flushCloud() async {}

  @override
  Future<void> resetLocalData({
    bool clearOwner = true,
    bool resetCorruptedBox = false,
  }) async {
    state = const StreakState();
  }
}

class _FakeThemeNotifier extends ThemeModeNotifier {
  @override
  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
  }
}

Widget _wrapProfile({
  required StreakState state,
  required StoreConfig storeConfig,
  required FakeAuthGateway gateway,
  VoidCallback? onNavigateToOnboarding,
  bool isOnline = true,
}) {
  final service = AuthService(
    gateway: gateway,
    storeConfig: storeConfig,
    isOnline: () async => isOnline,
    onNavigateToOnboarding: onNavigateToOnboarding,
  );
  return ProviderScope(
    overrides: [
      storeConfigProvider.overrideWithValue(storeConfig),
      authGatewayProvider.overrideWithValue(gateway),
      authServiceProvider.overrideWithValue(service),
      streakProvider.overrideWith(() => _FakeStreakNotifier(state)),
      themeModeProvider.overrideWith((_) => _FakeThemeNotifier()),
    ],
    child: MaterialApp(
      locale: const Locale('ru'),
      supportedLocales: const [Locale('ru'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.dark,
      home: ProfileScreen(
        primaryColor: AppColors.primary,
        secondaryColor: AppColors.success,
        onExport: () {},
        onImport: () {},
      ),
    ),
  );
}

void main() {
  group('Slice 5: ProfileScreen auth, flavor gating & race fixes', () {
    testWidgets('hides Google Sign-In in rustore and appgallery and shows guest Email linking', (
      tester,
    ) async {
      for (final channel in ['rustore', 'appgallery']) {
        final gateway = FakeAuthGateway()
          ..user = const AuthUserInfo(uid: 'guest-42', isAnonymous: true);

        await tester.pumpWidget(
          _wrapProfile(
            state: const StreakState(userName: 'Атлет'),
            storeConfig: StoreConfig(channel: channel),
            gateway: gateway,
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Удалить аккаунт и данные'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(find.text('Гостевой профиль'), findsOneWidget, reason: channel);
        expect(find.text('Привязать Email'), findsOneWidget, reason: channel);
        expect(
          find.text('Войти через Google'),
          findsNothing,
          reason: '$channel must not show Google Sign-In',
        );
        // Second StreamBuilder must immediately know user is signed in (no flicker!).
        expect(
          find.text('Удалить аккаунт и данные'),
          findsOneWidget,
          reason: channel,
        );
        gateway.dispose();
      }
    });

    testWidgets('shows Google Sign-In in googlePlay and requires conflict dialog before switching from guest', (
      tester,
    ) async {
      final gateway = FakeAuthGateway()
        ..user = const AuthUserInfo(uid: 'guest-99', isAnonymous: true);

      await tester.pumpWidget(
        _wrapProfile(
          state: const StreakState(userName: 'Гость', xp: 200),
          storeConfig: const StoreConfig(channel: 'google_play'),
          gateway: gateway,
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Войти через Google'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('Войти через Google'), findsOneWidget);

      await tester.ensureVisible(find.text('Войти через Google'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Войти через Google'));
      await tester.pumpAndSettle();

      // Conflict dialog MUST appear before Google Sign-In executes!
      expect(find.text('Аккаунт уже существует'), findsOneWidget);
      expect(gateway.signInWithGoogleCalls, 0);

      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(gateway.signInWithGoogleCalls, 0);
      gateway.dispose();
    });

    testWidgets('second account row shows delete label on very first frame without flicker', (
      tester,
    ) async {
      final gateway = FakeAuthGateway()
        ..user = const AuthUserInfo(
          uid: 'perm-1',
          email: 'perm@fit.app',
          displayName: 'Permanent',
          isAnonymous: false,
          providerIds: ['password'],
        );

      await tester.pumpWidget(
        _wrapProfile(
          state: const StreakState(userName: 'Permanent'),
          storeConfig: const StoreConfig(channel: 'rustore'),
          gateway: gateway,
        ),
      );
      // Scroll directly to the bottom without pumpAndSettle: verifies initialData works!
      for (var i = 0; i < 4; i++) {
        await tester.drag(find.byType(ListView), const Offset(0, -600));
        await tester.pump();
      }

      expect(find.text('Удалить аккаунт и данные'), findsOneWidget);
      expect(find.text('Сбросить локальные данные'), findsNothing);
      gateway.dispose();
    });

    testWidgets('reminder picker rejects duplicate time with SnackBar', (
      tester,
    ) async {
      final gateway = FakeAuthGateway();
      await tester.pumpWidget(
        _wrapProfile(
          state: const StreakState(
            userName: 'Атлет',
            reminderTimes: [TimeOfDay(hour: 9, minute: 0)],
          ),
          storeConfig: const StoreConfig(channel: 'rustore'),
          gateway: gateway,
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byIcon(Icons.add_rounded),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.byIcon(Icons.add_rounded));
      await tester.pumpAndSettle();

      // Tap add reminder button (initialTime is 09:00)
      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pumpAndSettle();

      // Confirm 09:00 in Material time picker dialog
      final okFinder = find.text('OK').evaluate().isNotEmpty
          ? find.text('OK')
          : find.text('ОК');
      await tester.tap(okFinder);
      await tester.pumpAndSettle();

      // Should still have only ONE 09:00 chip and show duplicate warning SnackBar
      expect(find.text('09:00'), findsOneWidget);
      expect(find.textContaining('уже добавлено'), findsOneWidget);
      gateway.dispose();
    });
  });
}
