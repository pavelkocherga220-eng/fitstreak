import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fitstreak/models/course.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/course_provider.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/path_screen.dart';
import 'package:fitstreak/screens/workout_player_screen.dart';

class _FakeStreakNotifier extends StreakNotifier {
  @override
  StreakState build() => const StreakState();
}

void main() {
  late CourseCatalog catalog;

  setUpAll(() {
    final raw = File('assets/data/courses_ru.json').readAsStringSync();
    catalog = CourseCatalog.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  });

  group('PathScreen', () {
    testWidgets('отображает активный курс, аварийную 2-минутку и узлы уроков',
        (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            streakProvider.overrideWith(_FakeStreakNotifier.new),
            courseCatalogProvider.overrideWith((ref) async => catalog),
          ],
          child: const MaterialApp(
            locale: Locale('ru'),
            supportedLocales: [Locale('ru'), Locale('en')],
            localizationsDelegates: [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: PathScreen(
              primaryColor: Colors.orange,
              secondaryColor: Colors.deepOrange,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('С нуля к привычке'), findsAtLeastNWidgets(1));
      expect(find.text('УРОК НА СЕГОДНЯ'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('День 1: Включаем тело'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Карта тренировок'), findsOneWidget);
      expect(find.text('День 1: Включаем тело'), findsOneWidget);
    });
  });

  group('WorkoutPlayerScreen', () {
    testWidgets('упрощает сложное упражнение на лету и поддерживает паузу',
        (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final lesson = catalog.lessonById('starter_d5')!; // начинается с squats

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            streakProvider.overrideWith(_FakeStreakNotifier.new),
          ],
          child: MaterialApp(
            locale: const Locale('ru'),
            supportedLocales: const [Locale('ru'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: WorkoutPlayerScreen(
              lesson: lesson,
              catalog: catalog,
              primaryColor: Colors.orange,
              secondaryColor: Colors.deepOrange,
              prepareSeconds: 0,
            ),
          ),
        ),
      );

      await tester.pump();

      // Изначально показаны «Приседания» и кнопка упрощения до «Полуприседания»
      expect(find.text('Приседания'), findsOneWidget);
      final simplifyBtn = find.text('Упростить');
      expect(simplifyBtn, findsOneWidget);

      await tester.ensureVisible(simplifyBtn);
      await tester.tap(simplifyBtn);
      await tester.pump();

      expect(find.text('Полуприседания'), findsOneWidget);

      // Проверка паузы
      await tester.tap(find.text('Пауза'));
      await tester.pump();
      expect(find.text('Продолжить'), findsOneWidget);
      expect(find.text('ПАУЗА'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 600));
    });
  });
}