/// Одно упражнение круга: своё название и своё время работы/отдыха.
class CustomInterval {
  static const int minWork = 5;
  static const int maxWork = 600;
  static const int minRest = 0;
  static const int maxRest = 300;
  static const int maxNameLength = 30;

  final String name;
  final int workSeconds;
  final int restSeconds;

  const CustomInterval({
    required this.name,
    required this.workSeconds,
    required this.restSeconds,
  });

  CustomInterval copyWith({String? name, int? workSeconds, int? restSeconds}) =>
      CustomInterval(
        name: name ?? this.name,
        workSeconds: workSeconds ?? this.workSeconds,
        restSeconds: restSeconds ?? this.restSeconds,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'work': workSeconds,
        'rest': restSeconds,
      };

  factory CustomInterval.fromJson(Map<String, dynamic> json) {
    final name = (json['name'] as String?) ?? '';
    final work = (json['work'] as num?)?.toInt() ?? 30;
    final rest = (json['rest'] as num?)?.toInt() ?? 15;
    return CustomInterval(
      name: name.length > maxNameLength ? name.substring(0, maxNameLength) : name,
      workSeconds: work.clamp(minWork, maxWork),
      restSeconds: rest.clamp(minRest, maxRest),
    );
  }

  static const List<CustomInterval> defaults = [
    CustomInterval(name: 'Упражнение 1', workSeconds: 30, restSeconds: 15),
    CustomInterval(name: 'Упражнение 2', workSeconds: 45, restSeconds: 10),
  ];
}

/// Именованный пресет пользовательского круга (Free: 1 пресет / 3 упр., Pro: 10 / 20).
class CustomCircuitPreset {
  static const int maxFreePresets = 1;
  static const int maxProPresets = 10;
  static const int maxFreeExercises = 3;
  static const int maxProExercises = 20;
  static const int maxNameLength = 30;
  static const String defaultId = 'default';

  final String id;
  final String name;
  final List<CustomInterval> exercises;
  final int laps;

  const CustomCircuitPreset({
    required this.id,
    required this.name,
    required this.exercises,
    this.laps = 1,
  });

  CustomCircuitPreset copyWith({
    String? id,
    String? name,
    List<CustomInterval>? exercises,
    int? laps,
  }) =>
      CustomCircuitPreset(
        id: id ?? this.id,
        name: name ?? this.name,
        exercises: exercises ?? this.exercises,
        laps: laps ?? this.laps,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'exercises': exercises.map((e) => e.toJson()).toList(),
        'laps': laps,
      };

  factory CustomCircuitPreset.fromJson(Map<String, dynamic> json) {
    final rawId = (json['id'] as String?)?.trim() ?? '';
    final rawName = (json['name'] as String?)?.trim() ?? '';
    final rawExercises = (json['exercises'] as List?) ?? const [];
    final parsedExercises = <CustomInterval>[];
    for (final item in rawExercises) {
      if (item is Map) {
        try {
          parsedExercises.add(
            CustomInterval.fromJson(Map<String, dynamic>.from(item)),
          );
        } catch (_) {}
      }
    }
    return CustomCircuitPreset(
      id: rawId.isEmpty ? defaultId : rawId,
      name: rawName.length > maxNameLength
          ? rawName.substring(0, maxNameLength)
          : (rawName.isEmpty ? 'Мой круг' : rawName),
      exercises:
          parsedExercises.isEmpty ? CustomInterval.defaults : parsedExercises,
      laps: ((json['laps'] as num?)?.toInt() ?? 1).clamp(1, 20),
    );
  }
}

/// Одна фаза интервальной тренировки (работа или отдых).
class IntervalPhase {
  final String label; // название упражнения (может быть пустым)
  final int seconds;
  final bool isRest;
  final int round; // номер раунда, с 1

  const IntervalPhase({
    required this.label,
    required this.seconds,
    required this.isRest,
    required this.round,
  });

  /// Строит план: работа, отдых, работа, ... Отдых после самой последней
  /// работы не добавляется; фазы отдыха нулевой длины пропускаются.
  static List<IntervalPhase> build(List<CustomInterval> exercises, int laps) {
    final phases = <IntervalPhase>[];
    var round = 0;
    for (var lap = 0; lap < laps; lap++) {
      for (var i = 0; i < exercises.length; i++) {
        round++;
        final e = exercises[i];
        phases.add(IntervalPhase(
            label: e.name, seconds: e.workSeconds, isRest: false, round: round));
        final isLast = lap == laps - 1 && i == exercises.length - 1;
        if (!isLast && e.restSeconds > 0) {
          phases.add(IntervalPhase(
              label: e.name, seconds: e.restSeconds, isRest: true, round: round));
        }
      }
    }
    return phases;
  }
}
