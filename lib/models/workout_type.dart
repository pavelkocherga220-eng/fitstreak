/// Типы тренировок FitStreak со стабильным строковым ID и обратной
/// совместимостью с устаревшими русскоязычными ключами.
enum WorkoutType {
  strength('strength', 'Силовая', 'Strength'),
  cardio('cardio', 'Кардио', 'Cardio'),
  yoga('yoga', 'Йога', 'Yoga'),
  stretch('stretch', 'Растяжка', 'Stretch');

  /// Стабильный идентификатор типа тренировки (например, `'strength'`).
  final String id;

  /// Устаревший русскоязычный ключ, сохранённый для совместимости данных.
  final String legacyRuKey;

  final String _enName;

  const WorkoutType(this.id, this.legacyRuKey, this._enName);

  /// Локализованное отображаемое название типа тренировки.
  String localizedName(bool isEn) => isEn ? _enName : legacyRuKey;

  /// Разбирает [raw] по стабильному ID или русскому ключу (без учёта регистра).
  /// Возвращает [WorkoutType.strength], если значение не распознано.
  static WorkoutType fromKey(String? raw) =>
      tryFromKey(raw) ?? WorkoutType.strength;

  /// Разбирает [raw] по стабильному ID или русскому ключу (без учёта регистра).
  /// Возвращает `null`, если [raw] пустой или не соответствует ни одному типу.
  static WorkoutType? tryFromKey(String? raw) {
    if (raw == null) return null;
    final normalized = raw.trim().toLowerCase();
    if (normalized.isEmpty) return null;

    for (final type in WorkoutType.values) {
      if (type.id == normalized ||
          type.legacyRuKey.toLowerCase() == normalized) {
        return type;
      }
    }
    return null;
  }
}
