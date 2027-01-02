import 'package:hive_flutter/hive_flutter.dart';

import '../services/storage_service.dart';

enum WorkoutEffort {
  easy('easy'),
  justRight('just_right'),
  hard('hard');

  final String id;
  const WorkoutEffort(this.id);

  static WorkoutEffort fromId(String? id) {
    for (final e in WorkoutEffort.values) {
      if (e.id == id) return e;
    }
    return WorkoutEffort.justRight;
  }
}

/// Умный коуч: хранение последних 10 оценок сложности и правила адаптации нагрузки.
///
/// Основной источник истины — `StreakState.recentEfforts` (сериализуется в
/// `fitstreak_secure`). Статические методы `loadRecent`/`record` сохранены для
/// миграции со старого ключа `recent_workout_efforts` и обратной совместимости.
class EffortTracker {
  static const String storageKey = 'recent_workout_efforts';
  static const int maxHistory = 10;

  /// Добавляет [effort] в список и обрезает до последних [maxHistory] оценок.
  static List<WorkoutEffort> recordInList(
    List<WorkoutEffort> current,
    WorkoutEffort effort,
  ) {
    final updated = [...current, effort];
    if (updated.length > maxHistory) {
      return updated.sublist(updated.length - maxHistory);
    }
    return updated;
  }

  /// Базовый откат «Облегчить сегодня» (2× hard подряд) — доступен всем.
  static bool shouldSuggestEasierPace(List<WorkoutEffort> recent) {
    if (recent.length < 2) return false;
    return recent[recent.length - 1] == WorkoutEffort.hard &&
        recent[recent.length - 2] == WorkoutEffort.hard;
  }

  /// Повышение темпа (3× easy подряд) — расширенный режим Умного коуча.
  static bool shouldSuggestHarderPace(List<WorkoutEffort> recent) {
    if (recent.length < 3) return false;
    final len = recent.length;
    return recent[len - 1] == WorkoutEffort.easy &&
        recent[len - 2] == WorkoutEffort.easy &&
        recent[len - 3] == WorkoutEffort.easy;
  }

  /// Чтение устаревшего ключа Hive для миграции в `StreakState.recentEfforts`.
  static Future<List<WorkoutEffort>> loadRecent() async {
    if (!Hive.isBoxOpen(StorageService.secureBoxName)) {
      return const [];
    }
    try {
      final box = Hive.box<dynamic>(StorageService.secureBoxName);
      final raw = (box.get(storageKey) as List?) ?? const [];
      final parsed =
          raw.map((e) => WorkoutEffort.fromId(e.toString())).toList();
      if (parsed.length > maxHistory) {
        return parsed.sublist(parsed.length - maxHistory);
      }
      return parsed;
    } catch (_) {
      return const [];
    }
  }

  /// Очищает устаревший ключ Hive после переноса в `StreakState.recentEfforts`.
  static Future<void> clearLegacyStorage() async {
    if (!Hive.isBoxOpen(StorageService.secureBoxName)) return;
    try {
      final box = Hive.box<dynamic>(StorageService.secureBoxName);
      await box.delete(storageKey);
    } catch (_) {}
  }

  static Future<List<WorkoutEffort>> record(WorkoutEffort effort) async {
    final current = await loadRecent();
    final trimmed = recordInList(current, effort);
    if (Hive.isBoxOpen(StorageService.secureBoxName)) {
      try {
        final box = Hive.box<dynamic>(StorageService.secureBoxName);
        await box.put(storageKey, trimmed.map((e) => e.id).toList());
      } catch (_) {}
    }
    return trimmed;
  }
}
