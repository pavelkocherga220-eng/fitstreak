import 'exercise.dart';
import 'workout_lesson.dart';

/// Программа тренировок, состоящая из последовательных уроков.
class Course {
  final String id;
  final String title;
  final String description;
  final String level;
  final String goalTag;
  final bool isPro;
  final List<WorkoutLesson> lessons;

  const Course({
    required this.id,
    required this.title,
    required this.description,
    required this.level,
    required this.goalTag,
    required this.lessons,
    this.isPro = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'level': level,
        'goal_tag': goalTag,
        'is_pro': isPro,
        'lessons': lessons.map((l) => l.toJson()).toList(),
      };

  factory Course.fromJson(Map<String, dynamic> json) => Course(
        id: (json['id'] as String?) ?? 'unknown',
        title: (json['title'] as String?) ?? '',
        description: (json['description'] as String?) ?? '',
        level: (json['level'] as String?) ?? 'beginner',
        goalTag: (json['goal_tag'] as String?) ?? 'habit',
        isPro: json['is_pro'] as bool? ?? false,
        lessons: ((json['lessons'] as List?) ?? const [])
            .map((e) => WorkoutLesson.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

/// Полный каталог упражнений, курсов и аварийной 2-минутной тренировки.
class CourseCatalog {
  final Map<String, Exercise> exercises;
  final List<Course> courses;
  final WorkoutLesson emergencyLesson;

  const CourseCatalog({
    required this.exercises,
    required this.courses,
    required this.emergencyLesson,
  });

  Exercise? exerciseById(String id) => exercises[id];

  /// Возвращает облегчённый вариант упражнения, если он задан.
  Exercise? regressionFor(String exerciseId) {
    final ex = exercises[exerciseId];
    if (ex?.regressionId == null) return null;
    return exercises[ex!.regressionId!];
  }

  Course? courseById(String id) {
    for (final c in courses) {
      if (c.id == id) return c;
    }
    return courses.isNotEmpty ? courses.first : null;
  }

  WorkoutLesson? lessonById(String id) {
    if (emergencyLesson.id == id) return emergencyLesson;
    for (final c in courses) {
      for (final l in c.lessons) {
        if (l.id == id) return l;
      }
    }
    return null;
  }

  factory CourseCatalog.fromJson(Map<String, dynamic> json) {
    final exercisesList = ((json['exercises'] as List?) ?? const [])
        .map((e) => Exercise.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final exercisesMap = {for (final e in exercisesList) e.id: e};

    final coursesList = ((json['courses'] as List?) ?? const [])
        .map((e) => Course.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();

    final emergency = WorkoutLesson.fromJson(
      Map<String, dynamic>.from(json['emergency_lesson'] as Map),
    );

    return CourseCatalog(
      exercises: Map.unmodifiable(exercisesMap),
      courses: List.unmodifiable(coursesList),
      emergencyLesson: emergency,
    );
  }
}
