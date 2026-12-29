import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/store_config.dart';
import '../screens/paywall_screen.dart';
import '../theme/app_theme.dart';
import 'subscription_service.dart';

/// Контекстная точка входа на экран FitStreak Pro (11 триггеров).
enum PaywallTrigger {
  general('general'),
  postFirstWorkout('post_first_workout'),
  lockedCourseDay('locked_course_day'),
  postProDay1('post_pro_day1'),
  customCircuitLimit('custom_circuit_limit'),
  profileBanner('profile_banner'),
  homeBanner('home_banner'),
  smartCoach('smart_coach'),
  advancedAnalytics('advanced_analytics'),
  proPersonalization('pro_personalization'),
  streakRepairOffer('streak_repair_offer');

  final String analyticsName;
  const PaywallTrigger(this.analyticsName);
}

/// Единый маршрутизатор пейволла FitStreak Pro для всех 11 точек входа.
/// При Спящем биллинге (`BILLING_ENABLED=false`) ничего не открывает и возвращает `false`.
class PaywallNavigator {
  PaywallNavigator._();

  static Future<bool> open(
    BuildContext context,
    WidgetRef ref, {
    required PaywallTrigger trigger,
    String? courseTitle,
    Color primaryColor = AppColors.primary,
  }) async {
    if (!context.mounted) return false;
    final storeConfig = ref.read(storeConfigProvider);
    if (!storeConfig.billingEnabled) return false;
    if (ref.read(subscriptionProvider).isPro) return false;

    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PaywallScreen(
          primaryColor: primaryColor,
          trigger: trigger,
          courseTitle: courseTitle,
        ),
      ),
    );
    return result == true;
  }
}
