class WorkoutSession {
  final DateTime date;
  final String type;
  final int durationSeconds;

  const WorkoutSession({
    required this.date,
    required this.type,
    required this.durationSeconds,
  });

  Map<String, dynamic> toJson() => {
        'date': date.toUtc().toIso8601String(), // UTC — корректно между таймзонами
        'type': type,
        'durationSeconds': durationSeconds,
      };

  /// Бросает FormatException на битых данных — вызывающий код парсит
  /// списки поэлементно и пропускает некорректные записи.
  factory WorkoutSession.fromJson(Map<String, dynamic> j) {
    final date = DateTime.tryParse(j['date'] as String? ?? '');
    if (date == null) {
      throw FormatException('WorkoutSession: некорректная дата', j);
    }
    return WorkoutSession(
      date: date.toLocal(),
      type: j['type'] as String? ?? '',
      durationSeconds: (j['durationSeconds'] as num?)?.toInt() ?? 0,
    );
  }
}
