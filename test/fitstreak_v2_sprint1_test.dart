import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitstreak/l10n/app_strings.dart';
import 'package:fitstreak/models/course.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/course_provider.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/screens/lesson_preview_screen.dart';
import 'package:fitstreak/screens/path_screen.dart';
import 'package:fitstreak/theme/app_theme.dart';
import 'package:fitstreak/widgets/muscle_map_widget.dart';

class _Sprint1Notifier extends StreakNotifier {
  final StreakState _initial;
  _Sprint1Notifier(this._initial);

  @override
  StreakState build() => _initial;
}

CourseCatalog _buildSprint1Catalog() => CourseCatalog.fromJson({
      'exercises': [
        {
          'id': 'plank',
          'name': 'Планка на локтях',
          'muscle_group': 'Кор и пресс',
          'tips': ['Держите корпус ровно'],
          'regression_id': 'knee_plank',
          'icon': 'plank',
        },
        {
          'id': 'knee_plank',
          'name': 'Планка с колен',
          'muscle_group': 'Кор и пресс',
          'tips': ['Опора на колени, корпус прямой'],
          'icon': 'plank',
        },
        {
          'id': 'cat_cow',
          'name': 'Кошка-корова',
          'muscle_group': 'Спина и позвоночник',
          'tips': ['Плавно прогибайте и округляйте спину'],
          'icon': 'stretch',
        },
      ],
      'emergency_lesson': {
        'id': 'emergency_2min',
        'title': 'Аварийная 2-минутка',
        'subtitle': 'Быстрый старт',
        'workout_type': 'Растяжка',
        'xp_reward': 30,
        'laps': 1,
        'steps': [
          {'exercise_id': 'cat_cow', 'work_seconds': 30, 'rest_seconds': 0},
        ],
      },
      'courses': [
        {
          'id': 'starter_habit',
          'title': 'С нуля к привычке',
          'description': 'Мягкий старт',
          'level': 'zero',
          'goal_tag': 'habit',
          'is_pro': false,
          'lessons': [
            {
              'id': 'd1',
              'title': 'День 1: Кор и осанка',
              'subtitle': 'База',
              'workout_type': 'Силовая',
              'xp_reward': 60,
              'laps': 1,
              'steps': [
                {'exercise_id': 'cat_cow', 'work_seconds': 30, 'rest_seconds': 10},
                {'exercise_id': 'plank', 'work_seconds': 30, 'rest_seconds': 0},
              ],
            },
          ],
        },
      ],
    });

Widget _wrapApp(
  Widget home, {
  StreakState state = const StreakState(userName: 'Атлет', streakCount: 5, crystals: 80),
  CourseCatalog? catalog,
}) {
  return ProviderScope(
    overrides: [
      streakProvider.overrideWith(() => _Sprint1Notifier(state)),
      if (catalog != null)
        courseCatalogProvider.overrideWith((ref) async => catalog),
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
      home: home,
    ),
  );
}

void main() {
  group('Анатомический анализатор (Primary/Secondary + Фокус нагрузки)', () {
    test('определяет основные/вспомогательные мышцы и считает проценты в сумме 100%', () {
      final catalog = _buildSprint1Catalog();
      final lesson = catalog.courses.first.lessons.first;
      final plank = catalog.exerciseById('plank')!;

      final profile = MuscleMapAnalyzer.profileForExercise(plank);
      expect(profile.primary.contains(MuscleRegion.core), isTrue);
      expect(profile.secondary.contains(MuscleRegion.shoulders), isTrue);

      final focus = MuscleMapAnalyzer.focusBreakdownForLesson(lesson, catalog);
      expect(focus, isNotEmpty);
      expect(focus.fold<int>(0, (s, item) => s + item.percent), 100);

      final regions = MuscleMapAnalyzer.regionsForLesson(lesson, catalog);
      expect(
        MuscleMapAnalyzer.summaryLabel(regions, const AppStrings('ru')),
        'Кор · Спина',
      );
      expect(
        MuscleMapAnalyzer.summaryLabel(regions, const AppStrings('en')),
        'Core · Back',
      );
    });
  });

  group('Обновлённый дизайн: PathScreen (Вариант А) + LessonPreviewScreen (Фокус + SVG)', () {
    testWidgets('PathScreen показывает «Сегодня», открытую неделю, редакционную карточку и «Быстрый старт»', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final catalog = _buildSprint1Catalog();
      await tester.pumpWidget(
        _wrapApp(
          const PathScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
          ),
          catalog: catalog,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Сегодня'), findsOneWidget);
      expect(find.text('УРОК НА СЕГОДНЯ'), findsOneWidget);
      expect(find.text('С нуля к привычке'), findsAtLeastNWidgets(1));
      expect(find.text('Быстрая 2-минутка · Спасти стрик'), findsOneWidget);
      expect(find.text('Карта тренировок'), findsOneWidget);

      // Переходим в экран «Программа урока» по тапу на чип «2 упражнения»
      await tester.tap(find.text('2 упражнения'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Программа урока'), findsOneWidget);
      expect(find.text('ФОКУС НАГРУЗКИ'), findsOneWidget);
      expect(find.text('Карта мышц'), findsOneWidget);
      expect(find.text('Планка на локтях'), findsOneWidget);
      expect(find.text('Упростить'), findsOneWidget);

      // Раскрываем анатомическую SVG-карту всего урока
      await tester.tap(find.text('Карта мышц'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(AnatomicalMuscleMap), findsOneWidget);
      expect(find.byType(SvgPicture), findsNWidgets(2));

      // Прокручиваем к кнопке «Упростить» (карта мышц раскрыта выше) и упрощаем планку
      await tester.ensureVisible(find.text('Упростить'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Упростить'));
      await tester.pump();
      expect(find.text('Планка с колен'), findsOneWidget);
      expect(find.text('Упрощено ↺'), findsOneWidget);
    });

    testWidgets('тап на упражнение в Программе урока открывает анатомический SVG (Спереди + Сзади) и технику', (tester) async {
      final catalog = _buildSprint1Catalog();
      final lesson = catalog.courses.first.lessons.first;

      await tester.pumpWidget(
        _wrapApp(
          LessonPreviewScreen(
            lesson: lesson,
            courseTitle: 'С нуля к привычке',
            catalog: catalog,
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Кошка-корова'));
      await tester.pumpAndSettle();

      expect(find.text('Спереди'), findsOneWidget);
      expect(find.text('Сзади'), findsOneWidget);
      expect(find.byType(AnatomicalMuscleMap), findsWidgets);
      expect(find.text('ТЕХНИКА ВЫПОЛНЕНИЯ'), findsOneWidget);
      expect(find.text('Плавно прогибайте и округляйте спину'), findsOneWidget);
    });
  });
}