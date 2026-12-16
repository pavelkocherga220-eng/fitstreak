import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dart:ui' show PlatformDispatcher;
import '../l10n/app_strings.dart';
import '../models/course.dart';
import '../models/workout_lesson.dart';

/// Загружает каталог курсов и упражнений под выбранный или системный язык (RU / EN).
final courseCatalogProvider = FutureProvider<CourseCatalog>((ref) async {
  final selectedLocale = ref.watch(localeProvider);
  final langCode =
      selectedLocale?.languageCode ?? PlatformDispatcher.instance.locale.languageCode;
  final assetPath = langCode == 'en'
      ? 'assets/data/courses_en.json'
      : 'assets/data/courses_ru.json';
  final raw = await rootBundle.loadString(assetPath);
  final map = jsonDecode(raw) as Map<String, dynamic>;
  return CourseCatalog.fromJson(map);
});

/// Чистые правила прогрессии по курсу (удобно покрывать unit-тестами).
class CourseProgressHelper {
  /// Первый урок открыт всегда; следующий открывается после завершения предыдущего.
  static bool isLessonUnlocked(
    Course course,
    int index,
    Set<String> completedLessonIds,
  ) {
    if (index < 0 || index >= course.lessons.length) return false;
    if (index == 0) return true;
    final currentId = course.lessons[index].id;
    final prevId = course.lessons[index - 1].id;
    return completedLessonIds.contains(currentId) ||
        completedLessonIds.contains(prevId);
  }

  /// Следующий непройденный урок курса (или null, если курс пройден полностью).
  static WorkoutLesson? nextLessonForCourse(
    Course course,
    Set<String> completedLessonIds,
  ) {
    for (final lesson in course.lessons) {
      if (!completedLessonIds.contains(lesson.id)) return lesson;
    }
    return null;
  }

  /// Доля завершённых уроков курса от 0.0 до 1.0.
  static double completionRatio(
    Course course,
    Set<String> completedLessonIds,
  ) {
    if (course.lessons.isEmpty) return 0.0;
    final done = course.lessons
        .where((l) => completedLessonIds.contains(l.id))
        .length;
    return done / course.lessons.length;
  }

  /// Требуется ли Pro-подписка для запуска конкретного урока курса.
  /// День 1 (index == 0) всегда открыт бесплатно, даже в Pro-курсах.
  static bool requiresProForLesson({
    required Course course,
    required int index,
    required bool isPro,
  }) {
    return course.isPro && !isPro && index > 0;
  }

  /// Можно ли сразу запустить урок (открыт по прогрессии и не закрыт Pro-подпиской).
  static bool canStartLesson({
    required Course course,
    required int index,
    required Set<String> completedLessonIds,
    required bool isPro,
  }) {
    return isLessonUnlocked(course, index, completedLessonIds) &&
        !requiresProForLesson(course: course, index: index, isPro: isPro);
  }

  /// Чистая категория фильтра для витрины курсов по `course.id` (с фолбэком на `goalTag`).
  static String courseCategory(Course course) {
    switch (course.id) {
      case 'starter_habit':
      case 'morning_charge':
        return 'starter';
      case 'personal_back_base':
      case 'healthy_back':
        return 'back';
      case 'legs_glutes':
        return 'legs';
      case 'upper_body':
      case 'core_abs':
        return 'upper_core';
      case 'quiet_cardio':
      case 'calisthenics_pro':
      case 'get_in_shape':
        return 'cardio_strength';
      default:
        switch (course.goalTag.toLowerCase()) {
          case 'habit':
          case 'morning':
            return 'starter';
          case 'back':
            return 'back';
          case 'legs':
            return 'legs';
          case 'upper':
          case 'core':
            return 'upper_core';
          case 'cardio':
          case 'fullbody':
          case 'strength':
            return 'cardio_strength';
          default:
            return 'starter';
        }
    }
  }

  /// Локализованный уровень сложности курса (RU / EN).
  static String localizedLevel(String level, AppStrings s) {
    switch (level.toLowerCase()) {
      case 'beginner':
      case 'zero':
        return s.t('Новичок', 'Beginner');
      case 'basic':
        return s.t('Базовый', 'Intermediate');
      case 'advanced':
        return s.t('Профи', 'Advanced');
      case 'all':
        return s.t('Для всех', 'All levels');
      default:
        return level.isEmpty ? s.t('Для всех', 'All levels') : level;
    }
  }
}
