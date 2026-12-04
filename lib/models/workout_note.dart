class WorkoutNote {
  static const int maxNotes = 500; // лимит: notes росли бесконечно и замедляли saveAll

  final String type;
  final String text;
  final DateTime date;

  const WorkoutNote({
    required this.type,
    required this.text,
    required this.date,
  });

  Map<String, dynamic> toJson() => {
        'type': type,
        'text': text,
        'date': date.toUtc().toIso8601String(), // UTC — корректно между таймзонами
      };

  /// Бросает FormatException на битых данных — вызывающий код парсит
  /// списки поэлементно и пропускает некорректные записи.
  factory WorkoutNote.fromJson(Map<String, dynamic> j) {
    final date = DateTime.tryParse(j['date'] as String? ?? '');
    if (date == null) {
      throw FormatException('WorkoutNote: некорректная дата', j);
    }
    return WorkoutNote(
      type: j['type'] as String? ?? '',
      text: j['text'] as String? ?? '',
      date: date.toLocal(),
    );
  }
}
