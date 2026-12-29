import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';

import '../l10n/app_strings.dart';
import '../logic/goal_logic.dart' as goal_logic;
import '../logic/streak_logic.dart' as streak_logic;
import '../models/streak_state.dart';
import 'error_reporter.dart';

/// SharedPreferences key storing the compact `widget_state_v2` JSON snapshot.
const String kWidgetStateV2Key = 'widget_state_v2';

/// Android `AppWidgetProvider` class names for both native XML widget sizes.
const String kCompactWidgetClassName = 'FitStreakWidget';
const String kWideWidgetClassName = 'FitStreakWideWidget';

const int kWidgetEveningUrgentHour = 19;
const int kWidgetMaxWeekCounts = 8;

/// Supported native Android Live Widget layouts.
enum HomeWidgetFormat {
  compact2x2(kCompactWidgetClassName),
  wide4x2(kWideWidgetClassName);

  final String androidName;
  const HomeWidgetFormat(this.androidName);
}

String _formatYmd(DateTime d) {
  final y = d.year.toString().padLeft(4, '0');
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '$y-$m-$day';
}

/// Builds the compact `widget_state_v2` JSON payload consumed read-only by Kotlin.
String buildWidgetStateV2Json(
  StreakState state, {
  required String localeCode,
  required DateTime now,
  int eveningHour = kWidgetEveningUrgentHour,
}) {
  final normalizedLocale = localeCode == 'en' ? 'en' : 'ru';
  final s = AppStrings.forCode(normalizedLocale);
  final weekly = goal_logic.computeWeeklyProgress(
    state.sessions,
    state.goalConfig,
    now,
  );
  final completedDays = weekly.completedDayIndices.toList()..sort();

  // Build week-start -> workout count map capped to the latest 8 weeks.
  final countsByWeek = <String, int>{};
  for (final session in state.sessions) {
    final key = goal_logic.weekKey(session.date);
    countsByWeek[key] = (countsByWeek[key] ?? 0) + 1;
  }
  final sortedKeys = countsByWeek.keys.toList()..sort();
  final cappedWeekCounts = <String, int>{};
  final startIdx = sortedKeys.length > kWidgetMaxWeekCounts
      ? sortedKeys.length - kWidgetMaxWeekCounts
      : 0;
  for (var i = startIdx; i < sortedKeys.length; i++) {
    final k = sortedKeys[i];
    cappedWeekCounts[k] = countsByWeek[k]!;
  }

  final payload = <String, dynamic>{
    'v': 2,
    'locale': normalizedLocale,
    'streakMode': state.goalConfig.streakMode.id,
    'streakCount': state.streakCount,
    'streakFreezes': state.streakFreezes,
    'totalWorkoutsCompleted': state.totalWorkoutsCompleted,
    'lastCompletionDate': state.lastCompletionDate == null
        ? null
        : _formatYmd(state.lastCompletionDate!),
    'lastGapProcessedDate': state.lastGapProcessedDate == null
        ? null
        : _formatYmd(state.lastGapProcessedDate!),
    'lostStreakCount': state.lostStreakCount,
    'streakLostAtMs': state.streakLostAt?.millisecondsSinceEpoch,
    'repairWindowHours': streak_logic.streakRepairWindow.inHours,
    'weeklyWorkoutsTarget': state.goalConfig.weeklyWorkoutsTarget,
    'weeklyWorkoutsDone': weekly.workoutsDone,
    'weekStartDate': _formatYmd(streak_logic.weekStart(now)),
    'weeklyCompletedDays': completedDays,
    'weekCounts': cappedWeekCounts,
    'weeklyXp': state.weeklyXp,
    'workoutLabel': s.workoutType(state.selectedWorkoutType),
    'eveningHour': eveningHour,
    'updatedAtMs': now.millisecondsSinceEpoch,
  };

  return jsonEncode(payload);
}

final homeWidgetSyncServiceProvider = Provider<HomeWidgetSyncService>(
  (ref) => HomeWidgetSyncService(),
);

/// Single synchronization gateway between Flutter state and native Live Widgets.
class HomeWidgetSyncService {
  String? _lastSyncedFingerprint;

  /// Writes `widget_state_v2` via `HomeWidget` and triggers updates on both
  /// `2x2` (`FitStreakWidget`) and `4x2` (`FitStreakWideWidget`) providers.
  /// Returns `true` when an update was dispatched, `false` when skipped or unavailable.
  Future<bool> sync(
    StreakState state, {
    required String localeCode,
    DateTime? now,
    bool force = false,
  }) async {
    if (kIsWeb) return false;
    final effectiveNow = now ?? DateTime.now();
    final json = buildWidgetStateV2Json(
      state,
      localeCode: localeCode,
      now: effectiveNow,
    );
    final fingerprint = _fingerprintWithoutTimestamp(json);
    if (!force && fingerprint == _lastSyncedFingerprint) {
      return false;
    }

    try {
      await HomeWidget.saveWidgetData<String>(kWidgetStateV2Key, json);
      await HomeWidget.updateWidget(
        name: kCompactWidgetClassName,
        androidName: kCompactWidgetClassName,
      );
      await HomeWidget.updateWidget(
        name: kWideWidgetClassName,
        androidName: kWideWidgetClassName,
      );
      _lastSyncedFingerprint = fingerprint;
      return true;
    } on MissingPluginException {
      return false;
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'HomeWidgetSyncService.sync',
      );
      return false;
    }
  }

  /// Checks whether the current launcher supports `requestPinAppWidget`.
  Future<bool> isPinSupported() async {
    if (kIsWeb) return false;
    try {
      return (await HomeWidget.isRequestPinWidgetSupported()) ?? false;
    } on MissingPluginException {
      return false;
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'HomeWidgetSyncService.isPinSupported',
      );
      return false;
    }
  }

  /// Requests pinning a native Live Widget (`2x2` or `4x2`) to the home screen.
  Future<bool> requestPinWidget(HomeWidgetFormat format) async {
    if (kIsWeb) return false;
    try {
      final supported = (await HomeWidget.isRequestPinWidgetSupported()) ?? false;
      if (!supported) return false;
      await HomeWidget.requestPinWidget(
        name: format.androidName,
        androidName: format.androidName,
      );
      return true;
    } on MissingPluginException {
      return false;
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'HomeWidgetSyncService.requestPinWidget',
      );
      return false;
    }
  }

  String _fingerprintWithoutTimestamp(String rawJson) {
    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
    decoded.remove('updatedAtMs');
    return jsonEncode(decoded);
  }
}
