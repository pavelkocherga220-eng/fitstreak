import 'package:fitstreak/screens/auth_dialogs.dart';
import 'package:fitstreak/services/auth_models.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child, {ThemeMode mode = ThemeMode.dark}) {
  return MaterialApp(
    locale: const Locale('ru'),
    supportedLocales: const [Locale('ru'), Locale('en')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    themeMode: mode,
    home: Scaffold(body: child),
  );
}

void main() {
  group('Slice 4: Auth dialogs', () {
    testWidgets('AccountConflictDialog warns no auto-merge and returns choice', (
      tester,
    ) async {
      bool? outcome;
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () async {
                outcome = await showAccountConflictDialog(
                  ctx,
                  targetAccountLabel: 'user@example.com',
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Аккаунт уже существует'), findsOneWidget);
      expect(find.textContaining('user@example.com'), findsOneWidget);
      expect(find.textContaining('резервн'), findsOneWidget);

      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(outcome, isFalse);

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Переключиться'));
      await tester.pumpAndSettle();
      expect(outcome, isTrue);
    });

    testWidgets('DeleteAccountDialog requires password + checkbox and triggers forgot password', (
      tester,
    ) async {
      DeleteDialogResult? result;
      String? resetEmail;
      const emailUser = AuthUserInfo(
        uid: 'u1',
        email: 'athlete@fit.app',
        isAnonymous: false,
        providerIds: ['password'],
      );

      await tester.pumpWidget(
        _host(
          Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () async {
                result = await showDeleteAccountDialog(
                  ctx,
                  user: emailUser,
                  onForgotPassword: (email) async {
                    resetEmail = email;
                    return const AuthActionResult(
                      status: AuthActionStatus.success,
                    );
                  },
                );
              },
              child: const Text('Delete'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Забыли пароль?'), findsOneWidget);
      await tester.tap(find.text('Забыли пароль?'));
      await tester.pumpAndSettle();
      expect(resetEmail, 'athlete@fit.app');

      // Delete button disabled until both checkbox and password are filled.
      final btnFinder = find.widgetWithText(ElevatedButton, 'Удалить навсегда');
      expect(tester.widget<ElevatedButton>(btnFinder).onPressed, isNull);

      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      expect(tester.widget<ElevatedButton>(btnFinder).onPressed, isNull);

      await tester.enterText(find.byType(TextField), 'myPass123');
      await tester.pump();
      expect(tester.widget<ElevatedButton>(btnFinder).onPressed, isNotNull);

      await tester.tap(btnFinder);
      await tester.pumpAndSettle();

      expect(result?.confirmed, isTrue);
      expect(result?.password, 'myPass123');
    });

    testWidgets('DeleteAccountDialog works without password field for guest users', (
      tester,
    ) async {
      DeleteDialogResult? result;
      const guestUser = AuthUserInfo(uid: 'g1', isAnonymous: true);

      await tester.pumpWidget(
        _host(
          Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () async {
                result = await showDeleteAccountDialog(ctx, user: guestUser);
              },
              child: const Text('Delete'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);
      expect(find.text('Забыли пароль?'), findsNothing);

      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Удалить навсегда'));
      await tester.pumpAndSettle();

      expect(result?.confirmed, isTrue);
      expect(result?.password, isNull);
    });

    testWidgets('LinkEmailDialog triggers conflict callback when email already exists', (
      tester,
    ) async {
      var conflictSwitched = false;
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () => showLinkEmailDialog(
                ctx,
                onLink: (email, password) async => const AuthActionResult(
                  status: AuthActionStatus.accountConflict,
                ),
                onConfirmSwitch: (email, password) async {
                  conflictSwitched = true;
                  return const AuthActionResult(
                    status: AuthActionStatus.success,
                  );
                },
              ),
              child: const Text('Link'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Link'));
      await tester.pumpAndSettle();

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'taken@fit.app');
      await tester.enterText(fields.at(1), 'secret123');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Привязать'));
      await tester.pumpAndSettle();

      // Conflict dialog must appear instead of auto-merging!
      expect(find.text('Аккаунт уже существует'), findsOneWidget);
      await tester.tap(find.text('Переключиться'));
      await tester.pumpAndSettle();

      expect(conflictSwitched, isTrue);
    });
  });
}
