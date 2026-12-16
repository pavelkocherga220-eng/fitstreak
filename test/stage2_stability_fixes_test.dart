import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/services/backend_service.dart';
import 'package:fitstreak/services/remote_config_service.dart';

void main() {
  group('StreakState resilience & schema_version', () {
    test('toJson includes schema_version: 1', () {
      final json = const StreakState().toJson();
      expect(json['schema_version'], 1);
    });

    test('fromJson skips malformed list and map entries instead of crashing', () {
      final corrupt = <String, dynamic>{
        'streak_count': 4,
        'avatar_index': 99,
        'reminder_times': [
          {'hour': 'bad', 'minute': 30},
          {'hour': 25, 'minute': 0},
          'not_a_map',
          {'hour': 8, 'minute': 15},
        ],
        'sessions': [
          {'date': 'not-a-date', 'type': 'Силовая', 'durationSeconds': 100},
          'bad_session',
          {
            'id': 'valid_1',
            'date': '2026-12-10T09:00:00.000',
            'type': 'Кардио',
            'durationSeconds': 300,
          },
        ],
        'notes': [
          {'type': 123, 'text': null, 'date': 'bad'},
          {
            'type': 'Йога',
            'text': 'Хорошая растяжка',
            'date': '2026-12-10T10:00:00.000',
          },
        ],
        'daily_quests': [
          'invalid_quest',
          {
            'id': 'any_workout',
            'title': 'Любая тренировка',
            'xpReward': 40,
            'isCompleted': true,
          },
        ],
        'custom_circuit': [
          'invalid_interval',
          {'name': 'Планка', 'work': 45, 'rest': 15},
        ],
        'planned_workouts': {
          'not_an_int': 'Кардио',
          '1': 'Силовая',
          '3': null,
        },
        'workout_type_counts': {
          'Силовая': 5,
          'Битый': 'not_a_num',
        },
      };

      final state = StreakState.fromJson(corrupt);

      expect(state.streakCount, 4);
      expect(state.avatarIndex, 20);
      expect(state.reminderTimes, const [TimeOfDay(hour: 8, minute: 15)]);
      expect(state.sessions.length, 1);
      expect(state.sessions.first.id, 'valid_1');
      expect(state.notes.length, 1);
      expect(state.notes.first.text, 'Хорошая растяжка');
      expect(state.dailyQuests.length, 1);
      expect(state.dailyQuests.first.id, 'any_workout');
      expect(state.customCircuit.length, 1);
      expect(state.customCircuit.first.name, 'Планка');
      expect(state.plannedWorkouts, {1: 'Силовая'});
      expect(state.workoutTypeCounts, {'Силовая': 5});
    });

    test('fromJson clamps negative avatarIndex and falls back on all-bad reminders', () {
      final state = StreakState.fromJson({
        'avatar_index': -5,
        'reminder_times': [
          {'hour': null, 'minute': null},
        ],
      });

      expect(state.avatarIndex, 0);
      expect(state.reminderTimes, const [TimeOfDay(hour: 19, minute: 30)]);
    });
  });

  group('PendingSyncOp idempotency & uid', () {
    test('serializes and restores opId and uid', () {
      final op = PendingSyncOp(
        opId: 'op_123',
        uid: 'user_abc',
        functionName: 'claimQuestChest',
        payload: {'questId': 'q1', 'rarity': 'rare', 'xpReward': 50},
        createdAt: DateTime.utc(2026, 12, 16, 8, 0),
      );

      final json = op.toJson();
      expect(json['op_id'], 'op_123');
      expect(json['uid'], 'user_abc');

      final restored = PendingSyncOp.fromJson(json);
      expect(restored.opId, 'op_123');
      expect(restored.uid, 'user_abc');
      expect(restored.functionName, 'claimQuestChest');
      expect(restored.payload['questId'], 'q1');
    });

    test('parses legacy JSON without op_id and uid safely', () {
      final legacy = <String, dynamic>{
        'fn': 'completeWorkout',
        'payload': {'seconds': 240, 'type': 'Кардио'},
        'created_at': '2026-12-01T10:00:00.000Z',
      };

      final restored = PendingSyncOp.fromJson(legacy);
      expect(restored.opId, isNotEmpty);
      expect(restored.uid, isNull);
      expect(restored.functionName, 'completeWorkout');
      expect(restored.payload['seconds'], 240);
    });

    test('generates distinct default opIds when omitted', () {
      final ts = DateTime.utc(2026, 12, 16, 8, 0);
      final a = PendingSyncOp(
        functionName: 'completeWorkout',
        payload: const {'seconds': 60},
        createdAt: ts,
      );
      final b = PendingSyncOp(
        functionName: 'completeWorkout',
        payload: const {'seconds': 60},
        createdAt: ts,
      );

      expect(a.opId, isNotEmpty);
      expect(b.opId, isNotEmpty);
      expect(a.opId, isNot(equals(b.opId)));
    });
  });

  group('RemoteConfigService non-blocking defaults', () {
    test('init returns promptly and preserves safe defaults', () async {
      await RemoteConfigService.init();
      final rc = RemoteConfigService.current;
      expect(rc.freezePrice, 100);
      expect(rc.xpBoostPrice, 150);
      expect(rc.streakRepairCost, 200);
      expect(rc.rewardedAdsEnabled, isTrue);
      expect(rc.paywallHeadline, 'FitStreak Pro');
    });
  });
}
