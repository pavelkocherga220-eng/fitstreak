import 'package:flutter_test/flutter_test.dart';
import 'package:fitstreak/services/analytics_service.dart';
import 'package:fitstreak/services/remote_config_service.dart';

void main() {
  group('RemoteConfigService', () {
    test('возвращает корректные значения по умолчанию до инициализации Firebase', () {
      final rc = RemoteConfigService.current;
      expect(rc.freezePrice, 100);
      expect(rc.xpBoostPrice, 150);
      expect(rc.streakRepairCost, 200);
      expect(rc.rewardedAdsEnabled, isTrue);
      expect(rc.paywallHeadline, 'FitStreak Pro');
    });
  });

  group('AnalyticsService', () {
    test('безопасно пропускает события, когда Firebase не инициализирован', () async {
      await AnalyticsService.logOnboardingStarted();
      await AnalyticsService.logOnboardingCompleted(
        goal: 'habit',
        level: 'zero',
        dailyMinutes: 5,
      );
      await AnalyticsService.logLessonStarted(lessonId: 'starter_d1');
      await AnalyticsService.logLessonCompleted(
        lessonId: 'starter_d1',
        seconds: 180,
        skippedAny: false,
      );
      await AnalyticsService.logStreakLost(lostStreak: 5);
      await AnalyticsService.logPaywallViewed();
      await AnalyticsService.logSubscriptionStarted(planId: 'fitstreak_pro_yearly');
    });
  });
}
