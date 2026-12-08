class WorkoutSession {
  final String id;
  final DateTime date;
  final String type;
  final int durationSeconds;
  final String? title;
  final String? lessonId;
  final String? courseId;
  final int xpEarned;
  final int laps;
  final List<String> exerciseIds;
  final String? note;

  WorkoutSession({
    String? id,
    required this.date,
    required this.type,
    required this.durationSeconds,
    this.title,
    this.lessonId,
    this.courseId,
    int? xpEarned,
    this.laps = 1,
    this.exerciseIds = const [],
    this.note,
  })  : id = (id != null && id.isNotEmpty)
            ? id
            : '${date.microsecondsSinceEpoch}_$durationSeconds',
        xpEarned = xpEarned ?? (10 + (durationSeconds ~/ 60) * 10);

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date.toIso8601String(),
        'type': type,
        'durationSeconds': durationSeconds,
        if (title != null && title!.isNotEmpty) 'title': title,
        if (lessonId != null && lessonId!.isNotEmpty) 'lessonId': lessonId,
        if (courseId != null && courseId!.isNotEmpty) 'courseId': courseId,
        'xpEarned': xpEarned,
        'laps': laps,
        if (exerciseIds.isNotEmpty) 'exerciseIds': exerciseIds,
        if (note != null && note!.isNotEmpty) 'note': note,
      };

  factory WorkoutSession.fromJson(Map<String, dynamic> j) {
    final parsedDate = DateTime.parse(j['date'] as String);
    final duration = (j['durationSeconds'] as num?)?.toInt() ?? 0;
    return WorkoutSession(
      id: j['id'] as String?,
      date: parsedDate,
      type: (j['type'] as String?) ?? 'Силовая',
      durationSeconds: duration,
      title: j['title'] as String?,
      lessonId: j['lessonId'] as String?,
      courseId: j['courseId'] as String?,
      xpEarned: (j['xpEarned'] as num?)?.toInt(),
      laps: ((j['laps'] as num?)?.toInt() ?? 1).clamp(1, 20),
      exerciseIds: ((j['exerciseIds'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      note: j['note'] as String?,
    );
  }
}