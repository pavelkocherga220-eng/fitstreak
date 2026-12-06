import 'package:flutter_test/flutter_test.dart';
import 'package:fitstreak/models/custom_interval.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/streak_provider.dart';
import 'package:fitstreak/services/backend_service.dart';

void main() {
  group('Античит: безопасный импорт (mergeSafeImport)', () {
    test('не позволяет накрутить XP, кристаллы, стрик и заморозки через JSON', () {
      const current = StreakState(
        xp: 120,
        weeklyXp: 120,
        crystals: 40,
        streakCount: 3,
        maxStreak: 5,
        streakFreezes: 1,
        hasXpBoost: false,
      );

      final hacked = const StreakState(
        xp: 999999,
        weeklyXp: 999999,
        crystals: 500000,
        streakCount: 365,
        maxStreak: 365,
        streakFreezes: 99,
        hasXpBoost: true,
        customLaps: 4,
        customCircuit: [
          CustomInterval(name: 'Бёрпи', workSeconds: 40, restSeconds: 20),
        ],
        userName: 'Новый ник',
      );

      final merged = StreakNotifier.mergeSafeImport(current, hacked);

      // Экономика осталась нетронутой
      expect(merged.xp, 120);
      expect(merged.weeklyXp, 120);
      expect(merged.crystals, 40);
      expect(merged.streakCount, 3);
      expect(merged.maxStreak, 5);
      expect(merged.streakFreezes, 1);
      expect(merged.hasXpBoost, isFalse);

      // Пользовательские настройки перенеслись
      expect(merged.customLaps, 4);
      expect(merged.customCircuit.first.name, 'Бёрпи');
      expect(merged.userName, 'Новый ник');
    });
  });

  group('PendingSyncOp', () {
    test('переживает toJson/fromJson', () {
      final op = PendingSyncOp(
        functionName: 'completeWorkout',
        payload: {'seconds': 300, 'type': 'Силовая'},
        createdAt: DateTime.utc(2026, 12, 6, 12, 0),
      );
      final restored = PendingSyncOp.fromJson(op.toJson());
      expect(restored.functionName, 'completeWorkout');
      expect(restored.payload['seconds'], 300);
      expect(restored.payload['type'], 'Силовая');
      expect(restored.createdAt, DateTime.utc(2026, 12, 6, 12, 0));
    });
  });
}
