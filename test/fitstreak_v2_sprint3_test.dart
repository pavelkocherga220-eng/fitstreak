import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:fitstreak/models/goal_config.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/workout_summary_screen.dart';
import 'package:fitstreak/services/storage_service.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:fitstreak/widgets/muscle_map_widget.dart';
import 'package:fitstreak/widgets/victory_story_card.dart';

import 'helpers/in_memory_secure_key_store.dart';

class _Sprint3Notifier extends StreakNotifier {
  final StreakState _initial;
  _Sprint3Notifier(this._initial);

  @override
  StreakState build() => _initial;
}

void main() {
  group('Спринт 3: EffortTracker и адаптивная подсказка', () {
    test('сохраняет историю оценок и советует облегчить темп после 2 «Тяжело» подряд', () async {
      final dir = await Directory.systemTemp.createTemp('fitstreak_effort_');
      Hive.init(dir.path);
      StorageService.setInstanceForTesting(
        StorageService(keyStore: InMemorySecureKeyStore(), retryDelay: Duration.zero),
      );
      await StorageService.open();
      addTearDown(() async {
        StorageService.resetInstanceForTesting();
        await Hive.close();
        await dir.delete(recursive: true);
      });

      final r1 = await EffortTracker.record(WorkoutEffort.justRight);
      expect(EffortTracker.shouldSuggestEasierPace(r1), isFalse);

      final r2 = await EffortTracker.record(WorkoutEffort.hard);
      expect(EffortTracker.shouldSuggestEasierPace(r2), isFalse);

      final r3 = await EffortTracker.record(WorkoutEffort.hard);
      expect(EffortTracker.shouldSuggestEasierPace(r3), isTrue);
    });

    test('MuscleMapAnalyzer.regionsForWorkoutType подбирает зоны для свободной тренировки', () {
      expect(
        MuscleMapAnalyzer.regionsForWorkoutType('Кардио').contains(MuscleRegion.cardio),
        isTrue,
      );
      expect(
        MuscleMapAnalyzer.regionsForWorkoutType('Йога').contains(MuscleRegion.back),
        isTrue,
      );
      expect(
        MuscleMapAnalyzer.regionsForWorkoutType('Силовая').contains(MuscleRegion.core),
        isTrue,
      );
    });
  });

  group('Спринт 3: Карточка победы для сторис (RU + EN)', () {
    testWidgets('WorkoutSummaryScreen отображает постер, карту мышц, чек-ин ощущений и шаринг без overflow на 360dp', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final seeded = StreakState(
        streakCount: 12,
        lastCompletionDate: DateTime.now(),
        goalConfig: const GoalConfig(streakMode: StreakMode.daily),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            streakProvider.overrideWith(() => _Sprint3Notifier(seeded)),
          ],
          child: MaterialApp(
            locale: const Locale('ru'),
            supportedLocales: const [Locale('ru'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: AppTheme.dark(),
            home: const WorkoutSummaryScreen(
              workoutType: 'Силовая',
              durationSeconds: 300,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('12'), findsOneWidget);
      expect(find.text('ДНЕЙ ПОДРЯД'), findsOneWidget);
      expect(find.text('Силовая'), findsOneWidget);
      expect(find.text('СЕРИЯ ПРОДОЛЖАЕТСЯ'), findsOneWidget);
      expect(find.text('Как ощущения?'), findsOneWidget);
      expect(find.text('Легко'), findsOneWidget);
      expect(find.text('В самый раз'), findsOneWidget);
      expect(find.text('Тяжело'), findsOneWidget);
      expect(find.text('Поделиться в сторис'), findsOneWidget);
      expect(find.text('Готово'), findsOneWidget);

      // Переключаем оценку нагрузки на «Легко»
      await tester.tap(find.text('Легко'));
      await tester.pump();
      expect(find.byType(VictoryStoryCard), findsOneWidget);
    });
  });
}