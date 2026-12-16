import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitstreak/models/daily_quest.dart';
import 'package:fitstreak/models/workout_session.dart';
import 'package:fitstreak/services/error_reporter.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:fitstreak/widgets/chest_opening_dialog.dart';
import 'package:fitstreak/widgets/workout_heatmap.dart';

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

  group('WorkoutHeatmap Semantics', () {
    testWidgets('announces workout activity summary instead of 112 boxes', (
      tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        final now = DateTime.now();
        final oneWeekAgo = now.subtract(const Duration(days: 7));
        final twoWeeksAgo = now.subtract(const Duration(days: 14));
        final sessions = [
          WorkoutSession(date: oneWeekAgo, type: 'Strength', durationSeconds: 600),
          WorkoutSession(date: oneWeekAgo, type: 'Cardio', durationSeconds: 300),
          WorkoutSession(date: twoWeeksAgo, type: 'Yoga', durationSeconds: 450),
        ];

        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('en'),
            supportedLocales: const [Locale('ru'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Scaffold(
              body: WorkoutHeatmap(
                sessions: sessions,
                primaryColor: AppColors.primary,
                backgroundColor: AppColors.darkSurfaceElevated,
              ),
            ),
          ),
        );

        final node = tester.getSemantics(find.byType(WorkoutHeatmap));
        expect(
          node.label,
          '16-week workout heatmap: 3 workouts across 2 active days',
        );
        expect(node.hasFlag(SemanticsFlag.scopesRoute), isFalse);
        expect(
          find.bySemanticsLabel(
            '16-week workout heatmap: 3 workouts across 2 active days',
          ),
          findsOneWidget,
        );
      } finally {
        semanticsHandle.dispose();
      }
    });
  });
}
