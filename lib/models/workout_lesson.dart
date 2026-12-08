/// Один шаг (упражнение) внутри урока.
class LessonStep {
  final String exerciseId;
  final int workSeconds;
  final int restSeconds;

  const LessonStep({
    required this.exerciseId,
    required this.workSeconds,
    this.restSeconds = 10,
  });

  Map<String, dynamic> toJson() => {
        'exercise_id': exerciseId,
        'work_seconds': workSeconds,
        'rest_seconds': restSeconds,
      };

  factory LessonStep.fromJson(Map<String, dynamic> json) => LessonStep(
        exerciseId: (json['exercise_id'] as String?) ?? 'unknown',
        workSeconds:
            ((json['work_seconds'] as num?)?.toInt() ?? 30).clamp(5, 600),
        restSeconds:
            ((json['rest_seconds'] as num?)?.toInt() ?? 10).clamp(0, 300),
      );
}

/// Структурированный урок (узел на карте пути).
class WorkoutLesson {
  final String id;
  final String title;
  final String subtitle;
  final String workoutType;
  final int xpReward;
  final int laps;
  final List<LessonStep> steps;

  const WorkoutLesson({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.workoutType,
    required this.xpReward,
    required this.steps,
    this.laps = 1,
  });

  /// Общая длительность урока в секундах (без отдыха после последнего шага).
  int get estimatedSeconds {
    if (steps.isEmpty || laps <= 0) return 0;
    var total = 0;
    for (var lap = 0; lap < laps; lap++) {
      for (var i = 0; i < steps.length; i++) {
        total += steps[i].workSeconds;
        final isLast = lap == laps - 1 && i == steps.length - 1;
        if (!isLast) {
          total += steps[i].restSeconds;
        }
      }
    }
    return total;
  }

  int get estimatedMinutes => (estimatedSeconds / 60).ceil().clamp(1, 180);

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'subtitle': subtitle,
        'workout_type': workoutType,
        'xp_reward': xpReward,
        'laps': laps,
        'steps': steps.map((s) => s.toJson()).toList(),
      };

  factory WorkoutLesson.fromJson(Map<String, dynamic> json) => WorkoutLesson(
        id: (json['id'] as String?) ?? 'unknown',
        title: (json['title'] as String?) ?? '',
        subtitle: (json['subtitle'] as String?) ?? '',
        workoutType: (json['workout_type'] as String?) ?? 'Силовая',
        xpReward: ((json['xp_reward'] as num?)?.toInt() ?? 50).clamp(10, 1000),
        laps: ((json['laps'] as num?)?.toInt() ?? 1).clamp(1, 10),
        steps: ((json['steps'] as List?) ?? const [])
            .whereType()
            .map((e) => LessonStep.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
}