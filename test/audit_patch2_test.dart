import 'package:flutter_test/flutter_test.dart';
import 'package:fitstreak/l10n/app_strings.dart';
import 'package:fitstreak/models/daily_quest.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/providers/streak_provider.dart';

void main() {
  group('Патч 2: клиентский cloud payload и соответствие firestore.rules', () {
    test('update-payload не содержит ни одного поля экономики и обрезает user_name до 30 символов', () {
      const state = StreakState(
        xp: 5000,
        weeklyXp: 900,
        crystals: 1200,
        streakCount: 25,
        maxStreak: 40,
        streakFreezes: 5,
        hasXpBoost: true,
        leagueDivision: 'diamond',
        userName: 'ОченьДлинноеИмяПользователяКотороеДлиннееТридцатиСимволов',
        plannedWorkouts: {1: 'Силовая'},
      );

      final payload = StreakNotifier.buildClientCloudPayload(
        state,
        isCreate: false,
      );

      for (final forbidden in StreakNotifier.serverEconomyFields) {
        expect(
          payload.containsKey(forbidden),
          isFalse,
          reason: 'Поле $forbidden не должно уходить с клиента при update',
        );
      }

      expect((payload['user_name'] as String).length, lessThanOrEqualTo(30));
      expect(payload['planned_workouts'], {'1': 'Силовая'});
      expect(payload.containsKey('goal_config'), isTrue);
      expect(payload.containsKey('sessions'), isTrue);
    });

    test('create-payload задаёт строго нулевую экономику и бронзовую лигу', () {
      const tampered = StreakState(
        xp: 99999,
        weeklyXp: 88888,
        crystals: 77777,
        streakCount: 365,
        maxStreak: 365,
        streakFreezes: 50,
        hasXpBoost: true,
        leagueDivision: 'diamond',
        userName: '   ',
      );

      final payload = StreakNotifier.buildClientCloudPayload(
        tampered,
        isCreate: true,
      );

      expect(payload['xp'], 0);
      expect(payload['weekly_xp'], 0);
      expect(payload['crystals'], 0);
      expect(payload['streak_count'], 0);
      expect(payload['max_streak'], 0);
      expect(payload['streak_freezes'], 1);
      expect(payload['has_xp_boost'], isFalse);
      expect(payload['league_division'], 'bronze');
      expect(payload['user_name'], 'Атлет');
    });

    test('shouldPreferCloud отдаёт приоритет серверному updated_at и сохраняет свежий оффлайн', () {
      final serverTime = DateTime.utc(2026, 12, 8, 12, 0);
      final olderLocal = DateTime.utc(2026, 12, 8, 10, 0);
      final newerOffline = DateTime.utc(2026, 12, 8, 15, 0);

      // Локальный XP завышен (подмена Hive), но тренировка старее серверного updated_at → побеждает облако
      final preferCloudOnTamper = StreakNotifier.shouldPreferCloud(
        local: StreakState(xp: 999999, lastCompletionDate: olderLocal),
        cloud: StreakState(xp: 250, lastCompletionDate: olderLocal),
        cloudUpdatedAt: serverTime,
      );
      expect(preferCloudOnTamper, isTrue);

      // Пользователь реально потренировался оффлайн позже серверного updated_at → сохраняем локальный прогресс
      final keepOfflineWorkout = StreakNotifier.shouldPreferCloud(
        local: StreakState(xp: 350, lastCompletionDate: newerOffline),
        cloud: StreakState(xp: 250, lastCompletionDate: olderLocal),
        cloudUpdatedAt: serverTime,
      );
      expect(keepOfflineWorkout, isFalse);
    });
  });

  group('Патч 2: локализация DailyQuest', () {
    test('переводит системные и типовые квесты на английский и оставляет русский для RU', () {
      const ru = AppStrings('ru');
      const en = AppStrings('en');

      final lessonQuest = DailyQuest(
        id: 'lesson',
        title: 'Пройди 1 урок на карте пути',
        xpReward: 40,
      );
      expect(lessonQuest.localizedTitle(ru), 'Пройди 1 урок на карте пути');
      expect(lessonQuest.localizedTitle(en), 'Complete 1 lesson on the Path');

      final typeQuest = DailyQuest(
        id: 'type_Силовая',
        title: 'Сделай тренировку «Силовая»',
        xpReward: 30,
      );
      expect(typeQuest.localizedTitle(en), 'Complete a "Strength" workout');

      final nightQuest = DailyQuest(
        id: 'night',
        title: 'Вечерняя тренировка после 20:00',
        xpReward: 35,
      );
      expect(
        nightQuest.localizedTitle(en),
        'Complete an evening workout (after 20:00)',
      );
    });
  });
}