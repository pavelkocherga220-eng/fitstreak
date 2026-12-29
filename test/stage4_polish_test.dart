import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitstreak/models/daily_quest.dart';
import 'package:fitstreak/services/error_reporter.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:fitstreak/widgets/chest_opening_dialog.dart';

void main() {
  group('ErrorReporter', () {
    test('record is safe when Firebase is uninitialized', () {
      expect(
        () => ErrorReporter.record(
          StateError('test error'),
          StackTrace.current,
          reason: 'unit_test',
        ),
        returnsNormally,
      );
      expect(
        () => ErrorReporter.record('string error', null),
        returnsNormally,
      );
    });
  });

  group('ChestOpeningDialog Semantics', () {
    testWidgets('exposes accessible button semantics on chest tap target', (
      tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('en'),
            supportedLocales: const [Locale('ru'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: AppTheme.dark(),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showChestOpeningDialog(
                      context,
                      rarity: ChestRarity.epic,
                      gems: 40,
                      xpReward: 100,
                    ),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        final chestFinder = find.byKey(const ValueKey('chest_stage'));
        expect(chestFinder, findsOneWidget);
        expect(
          tester.getSemantics(chestFinder),
          matchesSemantics(
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
            label:
                'GOLD CHEST. Chest unlocked. Tap to open\nGOLD CHEST\nChest Unlocked\nTap to Open\nUnlock your reward',
          ),
        );
      } finally {
        semanticsHandle.dispose();
      }
    });
  });
}
