import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/streak_provider.dart';
import '../screens/paywall_screen.dart';
import '../theme/app_theme.dart';
import 'error_reporter.dart';
import 'storage_service.dart';
import 'subscription_service.dart';

const String _kIntroPaywallShownV1Key = 'intro_paywall_shown_v1';
const String _kIntroPaywallShownLegacyKey = 'intro_paywall_shown';

/// Показывает контекстный пейволл после первой завершённой тренировки,
/// если пользователь ещё не оформил Pro и не видел этот триггер ранее.
Future<void> maybeShowPostFirstWorkoutPaywall(
  BuildContext context,
  WidgetRef ref,
) async {
  if (!context.mounted) return;
  if (ref.read(subscriptionProvider).isPro) return;
  if (ref.read(streakProvider).totalWorkoutsCompleted < 1) return;

  try {
    final box = await StorageService.openPrefsBox();
    final alreadyShown =
        (box.get(_kIntroPaywallShownV1Key, defaultValue: false) as bool?) ==
            true ||
        (box.get(_kIntroPaywallShownLegacyKey, defaultValue: false)
                as bool?) ==
            true;
    if (alreadyShown) return;

    await box.put(_kIntroPaywallShownV1Key, true);
    await box.put(_kIntroPaywallShownLegacyKey, true);
  } catch (e, stack) {
    ErrorReporter.record(
      e,
      stack,
      reason: 'PaywallHelper.maybeShowPostFirstWorkoutPaywall',
    );
    return;
  }

  if (!context.mounted) return;
  await Navigator.push<bool>(
    context,
    MaterialPageRoute(
      builder: (_) => const PaywallScreen(
        primaryColor: AppColors.primary,
        trigger: PaywallTrigger.postFirstWorkout,
      ),
    ),
  );
}
