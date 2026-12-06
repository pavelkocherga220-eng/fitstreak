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
}
