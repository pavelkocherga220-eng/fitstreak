import 'package:fitstreak/l10n/app_strings.dart';
import 'package:fitstreak/logic/streak_logic.dart' as logic;
import 'package:fitstreak/models/goal_config.dart';
import 'package:fitstreak/services/billing_adapter.dart';
import 'package:fitstreak/services/deep_link_service.dart';
import 'package:fitstreak/services/workout_music_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Audit P0/P1 fixes', () {
    test('WorkoutMusicService does not autoplay when session is inactive', () async {
      final music = WorkoutMusicService.instance;
      await music.stop();
      expect(music.isSessionActive, isFalse);

      await music.setEnabled(true);
      expect(music.isSessionActive, isFalse);

      await music.switchMode(WorkoutMusicMode.strength);
      expect(music.isSessionActive, isFalse);
    });

    test('StreakLogic.processGap with streak == 0 exits without burning freezes or marking lost', () {
      final res = logic.processGap(
        lastCompletion: DateTime(2026, 12, 1),
        lastGapProcessed: null,
        now: DateTime(2026, 12, 10),
        streak: 0,
        freezes: 3,
      );
      expect(res.freezes, 3);
      expect(res.streak, 0);
      expect(res.streakLost, isFalse);
    });

    test('GoalConfig serializes monthly_workouts_target and restores cleanly', () {
      const cfg = GoalConfig(
        streakMode: StreakMode.weekly,
        weeklyWorkoutsTarget: 5,
      );
      final json = cfg.toJson();
      expect(json['monthly_workouts_target'], 20);
      final roundTrip = GoalConfig.fromJson(json);
      expect(roundTrip.monthlyWorkoutsTarget, 20);
      expect(roundTrip.weeklyWorkoutsTarget, 5);
    });

    test('DeepLinkService.emit clears pending payload when a listener receives it live', () async {
      DeepLinkService.resetForTest();
      final received = <String>[];
      final sub = DeepLinkService.stream.listen(received.add);
      addTearDown(() async {
        await sub.cancel();
        DeepLinkService.resetForTest();
      });

      DeepLinkService.emit(kPayloadHomeWidget);
      await Future<void>.delayed(Duration.zero);
      expect(received, [kPayloadHomeWidget]);
      expect(DeepLinkService.consumePending(), isNull);
    });

    test('ProPlan.localizedBadge reflects dynamic trialDays', () {
      const en = AppStrings('en');
      const ru = AppStrings('ru');

      expect(ProPlan.yearly.localizedBadge(en, trialDays: 3), contains('3 days free'));
      expect(ProPlan.yearly.localizedBadge(ru, trialDays: 14), contains('14 дней бесплатно'));
      expect(ProPlan.yearly.localizedBadge(en, trialDays: 0), isNot(contains('days free')));
    });
  });
}
