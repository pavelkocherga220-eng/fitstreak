import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:fitstreak/models/course.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/course_provider.dart';

void main() {
  late CourseCatalog catalog;

  setUpAll(() {
    final raw = File('assets/data/courses_ru.json').readAsStringSync();
    catalog = CourseCatalog.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  });

  group('Каталог курсов и упражнений (courses_ru.json)', () {
    test('содержит упражнения, стартовый курс и аварийную 2-минутку', () {
      expect(catalog.exercises.length, greaterThanOrEqualTo(15));
      expect(catalog.courses.length, greaterThanOrEqualTo(3));
      expect(catalog.courseById('starter_habit'), isNotNull);
      expect(catalog.emergencyLesson.steps, isNotEmpty);
      expect(catalog.emergencyLesson.estimatedSeconds, inInclusiveRange(90, 150));
    });

    test('все ссылки на упражнения и их упрощения валидны', () {
      // Проверка регрессий
      for (final ex in catalog.exercises.values) {
        expect(ex.tips, isNotEmpty, reason: 'У ${ex.id} должны быть подсказки');
        if (ex.regressionId != null) {
          expect(ex.regressionId, isNot(ex.id),
              reason: '${ex.id} не может ссылаться само на себя');
          expect(catalog.exercises.containsKey(ex.regressionId), isTrue,
              reason: 'Не найдена регрессия ${ex.regressionId} для ${ex.id}');
        }
      }

      // Проверка шагов в курсах и аварийной тренировке
      final allLessons = [
        catalog.emergencyLesson,
        for (final c in catalog.courses) ...c.lessons,
      ];
      final seenLessonIds = <String>{};
      for (final lesson in allLessons) {
        expect(seenLessonIds.add(lesson.id), isTrue,
            reason: 'Дублируется id урока: ${lesson.id}');
        expect(lesson.steps, isNotEmpty);
        expect(lesson.estimatedSeconds, greaterThan(0));
        for (final step in lesson.steps) {
          expect(catalog.exercises.containsKey(step.exerciseId), isTrue,
              reason:
                  'Урок ${lesson.id} ссылается на несуществующее упражнение ${step.exerciseId}');
        }
      }
    });
  });

  group('Прогрессия по курсу (CourseProgressHelper)', () {
    test('разблокировка узлов и расчёт прогресса', () {
      final starter = catalog.courseById('starter_habit')!;
      final firstId = starter.lessons[0].id;
      final secondId = starter.lessons[1].id;

      // До прохождения открыт только первый урок
      expect(CourseProgressHelper.isLessonUnlocked(starter, 0, const {}), isTrue);
      expect(CourseProgressHelper.isLessonUnlocked(starter, 1, const {}), isFalse);
      expect(CourseProgressHelper.nextLessonForCourse(starter, const {})?.id, firstId);
      expect(CourseProgressHelper.completionRatio(starter, const {}), 0.0);

      // После первого открывается второй
      final doneOne = {firstId};
      expect(CourseProgressHelper.isLessonUnlocked(starter, 1, doneOne), isTrue);
      expect(CourseProgressHelper.isLessonUnlocked(starter, 2, doneOne), isFalse);
      expect(CourseProgressHelper.nextLessonForCourse(starter, doneOne)?.id, secondId);

      // Полное прохождение курса
      final doneAll = starter.lessons.map((l) => l.id).toSet();
      expect(CourseProgressHelper.nextLessonForCourse(starter, doneAll), isNull);
      expect(CourseProgressHelper.completionRatio(starter, doneAll), 1.0);
    });
  });

  group('StreakState: сохранение прогресса курсов', () {
    test('старые данные без полей курсов получают значения по умолчанию', () {
      final json = const StreakState().toJson()
        ..remove('active_course_id')
        ..remove('completed_lesson_ids');
      final restored = StreakState.fromJson(json);
      expect(restored.activeCourseId, 'starter_habit');
      expect(restored.completedLessonIds, isEmpty);
    });

    test('activeCourseId и completedLessonIds переживают toJson/fromJson', () {
      final state = const StreakState().copyWith(
        activeCourseId: 'morning_charge',
        completedLessonIds: {'starter_d1', 'morning_d1'},
      );
      final restored = StreakState.fromJson(state.toJson());
      expect(restored.activeCourseId, 'morning_charge');
      expect(restored.completedLessonIds, {'starter_d1', 'morning_d1'});
    });
  });
}
