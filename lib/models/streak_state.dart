import 'package:flutter/material.dart';
import '../logic/league_engine.dart' show LeagueSeasonSummary;
import '../logic/notification_phrases.dart';
import 'custom_interval.dart';
import 'daily_quest.dart';
import 'goal_config.dart';
import 'monthly_challenge.dart';
import 'streak_wager.dart';
import 'user_profile.dart';
import 'workout_effort.dart';
import 'workout_note.dart';
import 'workout_session.dart';

class StreakState {
  final int streakCount;
  final int maxStreak;
  final int streakFreezes;
  final DateTime? lastCompletionDate;
  final DateTime? lastGapProcessedDate;
  final int todayWorkoutsCount;
  final int totalWorkoutsCompleted;
  final int totalSecondsSpent;
  final int xp;
  final int crystals;
  final int weeklyXp;
  final DateTime? weekStartDate; // <-- НОВОЕ: дата начала текущей недели
  final bool hasXpBoost;
  final DateTime? xpBoostExpiresAt;
  final List<TimeOfDay> reminderTimes;
  final List<DailyQuest> dailyQuests;
  final String questDate;
  final String selectedWorkoutType;
  final List<CustomInterval> customCircuit;
  final int customLaps;
  final List<CustomCircuitPreset> circuitPresets;
  final String? activeCircuitPresetId;
  final List<WorkoutSession> sessions;
  final List<WorkoutNote> notes;
  final Map<int, String> plannedWorkouts;
  final Set<String> customWorkoutTypes;
  final Set<String> unlockedAchievements;
  final Set<String> regularUnlocked;
  final Map<String, int> workoutTypeCounts;
  final String userName;
  final int avatarIndex;
  final String activeCourseId;
  final Set<String> completedLessonIds;
  final UserProfile userProfile;
  final String leagueDivision;
  final String seasonWeek;
  final String processedSeasonWeek;
  final LeagueSeasonSummary? lastLeagueSummary;
  final String seenLeagueSummaryWeek;
  final String? pendingLeagueWeek;
  final int? pendingLeagueXp;
  final String? pendingLeagueDivision;
  final int lostStreakCount;
  final DateTime? streakLostAt;
  final String? lastFreeRepairMonth;
  final List<String> ownedCosmetics;
  final String? equippedFrameId;
  final String? equippedBadgeId;
  final String? equippedAccentThemeId;
  final String? equippedProfileBgId;
  final String? equippedVictoryBgId;
  final String? equippedMascotLookId;
  final List<String> ownedIconSkinIds;
  final String adRewardsDate;
  final int adRewardsCount;
  final GoalConfig goalConfig;
  final bool streakRescueNotificationsEnabled;
  final NotificationTone notificationTone;
  final DateTime? lastFreezeUsedDate;
  final List<WorkoutEffort> recentEfforts;
  final StreakWager? activeWager;
  final TimedChest? earlyBirdChest;
  final TimedChest? nightOwlChest;
  final Map<String, int> claimedAchievementTiers;
  final int totalQuestsCompleted;
  final int highestLeagueDivision;
  final int leaguePodiums;
  final int morningEveningWorkoutsCount;
  final Set<String> claimedCourseChestIds;
  final MonthlyChallengeProgress? monthlyQuestProgress;
  final List<String> unlockedMonthlyBadges;
  final bool streakSocietyUnlocked;

  const StreakState({
    this.streakCount = 0,
    this.maxStreak = 0,
    this.streakFreezes = 0,
    this.lastCompletionDate,
    this.lastGapProcessedDate,
    this.todayWorkoutsCount = 0,
    this.totalWorkoutsCompleted = 0,
    this.totalSecondsSpent = 0,
    this.xp = 0,
    this.crystals = 0,
    this.weeklyXp = 0,
    this.weekStartDate,
    this.hasXpBoost = false,
    this.xpBoostExpiresAt,
    this.reminderTimes = const [TimeOfDay(hour: 19, minute: 30)],
    this.dailyQuests = const [],
    this.questDate = '',
    this.selectedWorkoutType = 'Силовая',
    this.customCircuit = CustomInterval.defaults,
    this.customLaps = 1,
    this.circuitPresets = const [],
    this.activeCircuitPresetId,
    this.sessions = const [],
    this.notes = const [],
    this.plannedWorkouts = const {},
    this.customWorkoutTypes = const {},
    this.unlockedAchievements = const {},
    this.regularUnlocked = const {},
    this.workoutTypeCounts = const {},
    this.userName = 'Атлет',
    this.avatarIndex = 0,
    this.activeCourseId = 'starter_habit',
    this.completedLessonIds = const {},
    this.userProfile = const UserProfile(),
    this.leagueDivision = 'bronze',
    this.seasonWeek = '',
    this.processedSeasonWeek = '',
    this.lastLeagueSummary,
    this.seenLeagueSummaryWeek = '',
    this.pendingLeagueWeek,
    this.pendingLeagueXp,
    this.pendingLeagueDivision,
    this.lostStreakCount = 0,
    this.streakLostAt,
    this.lastFreeRepairMonth,
    this.ownedCosmetics = const [],
    this.equippedFrameId,
    this.equippedBadgeId,
    this.equippedAccentThemeId,
    this.equippedProfileBgId,
    this.equippedVictoryBgId,
    this.equippedMascotLookId,
    this.ownedIconSkinIds = const [],
    this.adRewardsDate = '',
    this.adRewardsCount = 0,
    this.goalConfig = const GoalConfig(),
    this.streakRescueNotificationsEnabled = true,
    this.notificationTone = NotificationTone.energetic,
    this.lastFreezeUsedDate,
    this.recentEfforts = const [],
    this.activeWager,
    this.earlyBirdChest,
    this.nightOwlChest,
    this.claimedAchievementTiers = const {},
    this.totalQuestsCompleted = 0,
    this.highestLeagueDivision = 0,
    this.leaguePodiums = 0,
    this.morningEveningWorkoutsCount = 0,
    this.claimedCourseChestIds = const {},
    this.monthlyQuestProgress,
    this.unlockedMonthlyBadges = const [],
    this.streakSocietyUnlocked = false,
  });

  bool get isWeeklyStreak => goalConfig.streakMode == StreakMode.weekly;

  /// Список пресетов кругов (для v1.0 сохранений синтезируется 1 пресет из `customCircuit`).
  List<CustomCircuitPreset> get effectiveCircuitPresets {
    if (circuitPresets.isNotEmpty) return circuitPresets;
    return [
      CustomCircuitPreset(
        id: CustomCircuitPreset.defaultId,
        name: 'Мой круг',
        exercises: customCircuit,
        laps: customLaps.clamp(1, 20),
      ),
    ];
  }

  CustomCircuitPreset get activeCircuitPreset {
    final presets = effectiveCircuitPresets;
    final activeId = activeCircuitPresetId;
    if (activeId != null) {
      for (final p in presets) {
        if (p.id == activeId) return p;
      }
    }
    return presets.first;
  }

  bool isXpBoostActive(DateTime now) {
    if (xpBoostExpiresAt != null) {
      return now.isBefore(xpBoostExpiresAt!);
    }
    return hasXpBoost;
  }

  bool get hasUnreadLeagueSummary {
    final summary = lastLeagueSummary;
    if (summary == null) return false;
    return seenLeagueSummaryWeek != summary.effectiveKey;
  }

  StreakState copyWith({
    int? streakCount,
    int? maxStreak,
    int? streakFreezes,
    DateTime? lastCompletionDate,
    bool clearLastCompletionDate = false,
    DateTime? lastGapProcessedDate,
    bool clearLastGapProcessedDate = false,
    int? todayWorkoutsCount,
    int? totalWorkoutsCompleted,
    int? totalSecondsSpent,
    int? xp,
    int? crystals,
    int? weeklyXp,
    DateTime? weekStartDate,
    bool? hasXpBoost,
    DateTime? xpBoostExpiresAt,
    bool clearXpBoostExpiresAt = false,
    List<TimeOfDay>? reminderTimes,
    List<DailyQuest>? dailyQuests,
    String? questDate,
    String? selectedWorkoutType,
    List<CustomInterval>? customCircuit,
    int? customLaps,
    List<CustomCircuitPreset>? circuitPresets,
    String? activeCircuitPresetId,
    List<WorkoutSession>? sessions,
    List<WorkoutNote>? notes,
    Map<int, String>? plannedWorkouts,
    Set<String>? customWorkoutTypes,
    Set<String>? unlockedAchievements,
    Set<String>? regularUnlocked,
    Map<String, int>? workoutTypeCounts,
    String? userName,
    int? avatarIndex,
    String? activeCourseId,
    Set<String>? completedLessonIds,
    UserProfile? userProfile,
    String? leagueDivision,
    String? seasonWeek,
    String? processedSeasonWeek,
    LeagueSeasonSummary? lastLeagueSummary,
    bool clearLastLeagueSummary = false,
    String? seenLeagueSummaryWeek,
    String? pendingLeagueWeek,
    int? pendingLeagueXp,
    String? pendingLeagueDivision,
    bool clearPendingLeague = false,
    int? lostStreakCount,
    DateTime? streakLostAt,
    bool clearStreakLostAt = false,
    String? lastFreeRepairMonth,
    bool clearLastFreeRepairMonth = false,
    List<String>? ownedCosmetics,
    String? equippedFrameId,
    bool clearEquippedFrameId = false,
    String? equippedBadgeId,
    bool clearEquippedBadgeId = false,
    String? equippedAccentThemeId,
    bool clearEquippedAccentThemeId = false,
    String? equippedProfileBgId,
    bool clearEquippedProfileBgId = false,
    String? equippedVictoryBgId,
    bool clearEquippedVictoryBgId = false,
    String? equippedMascotLookId,
    bool clearEquippedMascotLookId = false,
    List<String>? ownedIconSkinIds,
    String? adRewardsDate,
    int? adRewardsCount,
    GoalConfig? goalConfig,
    bool? streakRescueNotificationsEnabled,
    NotificationTone? notificationTone,
    DateTime? lastFreezeUsedDate,
    bool clearLastFreezeUsedDate = false,
    List<WorkoutEffort>? recentEfforts,
    StreakWager? activeWager,
    bool clearActiveWager = false,
    TimedChest? earlyBirdChest,
    bool clearEarlyBirdChest = false,
    TimedChest? nightOwlChest,
    bool clearNightOwlChest = false,
    Map<String, int>? claimedAchievementTiers,
    int? totalQuestsCompleted,
    int? highestLeagueDivision,
    int? leaguePodiums,
    int? morningEveningWorkoutsCount,
    Set<String>? claimedCourseChestIds,
    MonthlyChallengeProgress? monthlyQuestProgress,
    bool clearMonthlyQuestProgress = false,
    List<String>? unlockedMonthlyBadges,
    bool? streakSocietyUnlocked,
  }) {
    return StreakState(
      streakCount: streakCount ?? this.streakCount,
      maxStreak: maxStreak ?? this.maxStreak,
      streakFreezes: streakFreezes ?? this.streakFreezes,
      lastCompletionDate: clearLastCompletionDate ? null : (lastCompletionDate ?? this.lastCompletionDate),
      lastGapProcessedDate: clearLastGapProcessedDate ? null : (lastGapProcessedDate ?? this.lastGapProcessedDate),
      todayWorkoutsCount: todayWorkoutsCount ?? this.todayWorkoutsCount,
      totalWorkoutsCompleted: totalWorkoutsCompleted ?? this.totalWorkoutsCompleted,
      totalSecondsSpent: totalSecondsSpent ?? this.totalSecondsSpent,
      xp: xp ?? this.xp,
      crystals: crystals ?? this.crystals,
      weeklyXp: weeklyXp ?? this.weeklyXp,
      weekStartDate: weekStartDate ?? this.weekStartDate,
      hasXpBoost: hasXpBoost ?? this.hasXpBoost,
      xpBoostExpiresAt: clearXpBoostExpiresAt
          ? null
          : (xpBoostExpiresAt ?? this.xpBoostExpiresAt),
      reminderTimes: reminderTimes ?? this.reminderTimes,
      dailyQuests: dailyQuests ?? this.dailyQuests,
      questDate: questDate ?? this.questDate,
      selectedWorkoutType: selectedWorkoutType ?? this.selectedWorkoutType,
      customCircuit: customCircuit ?? this.customCircuit,
      customLaps: customLaps ?? this.customLaps,
      circuitPresets: circuitPresets ?? this.circuitPresets,
      activeCircuitPresetId:
          activeCircuitPresetId ?? this.activeCircuitPresetId,
      sessions: sessions ?? this.sessions,
      notes: notes ?? this.notes,
      plannedWorkouts: plannedWorkouts ?? this.plannedWorkouts,
      customWorkoutTypes: customWorkoutTypes ?? this.customWorkoutTypes,
      unlockedAchievements: unlockedAchievements ?? this.unlockedAchievements,
      regularUnlocked: regularUnlocked ?? this.regularUnlocked,
      workoutTypeCounts: workoutTypeCounts ?? this.workoutTypeCounts,
      userName: userName ?? this.userName,
      avatarIndex: avatarIndex ?? this.avatarIndex,
      activeCourseId: activeCourseId ?? this.activeCourseId,
      completedLessonIds: completedLessonIds ?? this.completedLessonIds,
      userProfile: userProfile ?? this.userProfile,
      leagueDivision: leagueDivision ?? this.leagueDivision,
      seasonWeek: seasonWeek ?? this.seasonWeek,
      processedSeasonWeek: processedSeasonWeek ?? this.processedSeasonWeek,
      lastLeagueSummary: clearLastLeagueSummary
          ? null
          : (lastLeagueSummary ?? this.lastLeagueSummary),
      seenLeagueSummaryWeek:
          seenLeagueSummaryWeek ?? this.seenLeagueSummaryWeek,
      pendingLeagueWeek: clearPendingLeague
          ? null
          : (pendingLeagueWeek ?? this.pendingLeagueWeek),
      pendingLeagueXp:
          clearPendingLeague ? null : (pendingLeagueXp ?? this.pendingLeagueXp),
      pendingLeagueDivision: clearPendingLeague
          ? null
          : (pendingLeagueDivision ?? this.pendingLeagueDivision),
      lostStreakCount: lostStreakCount ?? this.lostStreakCount,
      streakLostAt: clearStreakLostAt ? null : (streakLostAt ?? this.streakLostAt),
      lastFreeRepairMonth: clearLastFreeRepairMonth
          ? null
          : (lastFreeRepairMonth ?? this.lastFreeRepairMonth),
      ownedCosmetics: ownedCosmetics ?? this.ownedCosmetics,
      equippedFrameId: clearEquippedFrameId
          ? null
          : (equippedFrameId ?? this.equippedFrameId),
      equippedBadgeId: clearEquippedBadgeId
          ? null
          : (equippedBadgeId ?? this.equippedBadgeId),
      equippedAccentThemeId: clearEquippedAccentThemeId
          ? null
          : (equippedAccentThemeId ?? this.equippedAccentThemeId),
      equippedProfileBgId: clearEquippedProfileBgId
          ? null
          : (equippedProfileBgId ?? this.equippedProfileBgId),
      equippedVictoryBgId: clearEquippedVictoryBgId
          ? null
          : (equippedVictoryBgId ?? this.equippedVictoryBgId),
      equippedMascotLookId: clearEquippedMascotLookId
          ? null
          : (equippedMascotLookId ?? this.equippedMascotLookId),
      ownedIconSkinIds: ownedIconSkinIds ?? this.ownedIconSkinIds,
      adRewardsDate: adRewardsDate ?? this.adRewardsDate,
      adRewardsCount: adRewardsCount ?? this.adRewardsCount,
      goalConfig: goalConfig ?? this.goalConfig,
      streakRescueNotificationsEnabled:
          streakRescueNotificationsEnabled ?? this.streakRescueNotificationsEnabled,
      notificationTone: notificationTone ?? this.notificationTone,
      lastFreezeUsedDate: clearLastFreezeUsedDate
          ? null
          : (lastFreezeUsedDate ?? this.lastFreezeUsedDate),
      recentEfforts: recentEfforts ?? this.recentEfforts,
      activeWager:
          clearActiveWager ? null : (activeWager ?? this.activeWager),
      earlyBirdChest: clearEarlyBirdChest
          ? null
          : (earlyBirdChest ?? this.earlyBirdChest),
      nightOwlChest: clearNightOwlChest
          ? null
          : (nightOwlChest ?? this.nightOwlChest),
      claimedAchievementTiers:
          claimedAchievementTiers ?? this.claimedAchievementTiers,
      totalQuestsCompleted: totalQuestsCompleted ?? this.totalQuestsCompleted,
      highestLeagueDivision:
          highestLeagueDivision ?? this.highestLeagueDivision,
      leaguePodiums: leaguePodiums ?? this.leaguePodiums,
      morningEveningWorkoutsCount:
          morningEveningWorkoutsCount ?? this.morningEveningWorkoutsCount,
      claimedCourseChestIds:
          claimedCourseChestIds ?? this.claimedCourseChestIds,
      monthlyQuestProgress: clearMonthlyQuestProgress
          ? null
          : (monthlyQuestProgress ?? this.monthlyQuestProgress),
      unlockedMonthlyBadges:
          unlockedMonthlyBadges ?? this.unlockedMonthlyBadges,
      streakSocietyUnlocked:
          streakSocietyUnlocked ?? this.streakSocietyUnlocked,
    );
  }

  Map<String, dynamic> toJson() => {
        'schema_version': 1,
        'streak_count': streakCount,
        'max_streak': maxStreak,
        'streak_freezes': streakFreezes,
        'last_completion_date': lastCompletionDate?.toIso8601String(),
        'last_gap_processed_date': lastGapProcessedDate?.toIso8601String(),
        'today_workouts_count': todayWorkoutsCount,
        'total_workouts_completed': totalWorkoutsCompleted,
        'total_seconds_spent': totalSecondsSpent,
        'xp': xp,
        'crystals': crystals,
        'weekly_xp': weeklyXp,
        'week_start_date': weekStartDate?.toIso8601String(),
        'has_xp_boost': hasXpBoost,
        if (xpBoostExpiresAt != null)
          'xp_boost_expires_at': xpBoostExpiresAt!.toIso8601String(),
        'user_name': userName,
        'avatar_index': avatarIndex,
        'active_course_id': activeCourseId,
        'completed_lesson_ids': completedLessonIds.toList(),
        'user_profile': userProfile.toJson(),
        'league_division': leagueDivision,
        'season_week': seasonWeek,
        'processed_season_week': processedSeasonWeek,
        if (lastLeagueSummary != null)
          'last_league_summary': lastLeagueSummary!.toJson(),
        'seen_league_summary_week': seenLeagueSummaryWeek,
        if (pendingLeagueWeek != null) 'pending_league_week': pendingLeagueWeek,
        if (pendingLeagueXp != null) 'pending_league_xp': pendingLeagueXp,
        if (pendingLeagueDivision != null)
          'pending_league_division': pendingLeagueDivision,
        'lost_streak_count': lostStreakCount,
        'streak_lost_at': streakLostAt?.toIso8601String(),
        if (lastFreeRepairMonth != null)
          'last_free_repair_month': lastFreeRepairMonth,
        if (ownedCosmetics.isNotEmpty) 'owned_cosmetics': ownedCosmetics,
        if (equippedFrameId != null) 'equipped_frame_id': equippedFrameId,
        if (equippedBadgeId != null) 'equipped_badge_id': equippedBadgeId,
        if (equippedAccentThemeId != null)
          'equipped_accent_theme_id': equippedAccentThemeId,
        if (equippedProfileBgId != null)
          'equipped_profile_bg_id': equippedProfileBgId,
        if (equippedVictoryBgId != null)
          'equipped_victory_bg_id': equippedVictoryBgId,
        if (equippedMascotLookId != null)
          'equipped_mascot_look_id': equippedMascotLookId,
        if (ownedIconSkinIds.isNotEmpty)
          'owned_icon_skin_ids': ownedIconSkinIds,
        'ad_rewards_date': adRewardsDate,
        'ad_rewards_count': adRewardsCount,
        'goal_config': goalConfig.toJson(),
        'streak_rescue_notifications': streakRescueNotificationsEnabled,
        'notification_tone': notificationTone.id,
        if (lastFreezeUsedDate != null)
          'last_freeze_used_date': lastFreezeUsedDate!.toIso8601String(),
        'recent_efforts': recentEfforts.map((e) => e.id).toList(),
        if (activeWager != null) 'active_wager': activeWager!.toJson(),
        if (earlyBirdChest != null)
          'early_bird_chest': earlyBirdChest!.toJson(),
        if (nightOwlChest != null) 'night_owl_chest': nightOwlChest!.toJson(),
        'reminder_times': reminderTimes.map((t) => {'hour': t.hour, 'minute': t.minute}).toList(),
        'quest_date': questDate,
        'daily_quests': dailyQuests.map((q) => q.toJson()).toList(),
        'selected_workout_type': selectedWorkoutType,
        'custom_circuit': customCircuit.map((e) => e.toJson()).toList(),
        'custom_laps': customLaps,
        if (circuitPresets.isNotEmpty)
          'circuit_presets': circuitPresets.map((p) => p.toJson()).toList(),
        if (activeCircuitPresetId != null)
          'active_circuit_preset_id': activeCircuitPresetId,
        'sessions': sessions.map((s) => s.toJson()).toList(),
        'notes': notes.map((n) => n.toJson()).toList(),
        'planned_workouts': plannedWorkouts.map((k, v) => MapEntry(k.toString(), v)),
        'custom_workout_types': customWorkoutTypes.toList(),
        'unlocked_achievements': unlockedAchievements.toList(),
        'regular_achievements': regularUnlocked.toList(),
        'workout_type_counts': workoutTypeCounts,
        if (claimedAchievementTiers.isNotEmpty)
          'claimed_achievement_tiers': claimedAchievementTiers,
        if (totalQuestsCompleted > 0)
          'total_quests_completed': totalQuestsCompleted,
        if (highestLeagueDivision > 0)
          'highest_league_division': highestLeagueDivision,
        if (leaguePodiums > 0) 'league_podiums': leaguePodiums,
        if (morningEveningWorkoutsCount > 0)
          'morning_evening_workouts_count': morningEveningWorkoutsCount,
        if (claimedCourseChestIds.isNotEmpty)
          'claimed_course_chest_ids': claimedCourseChestIds.toList(),
        if (monthlyQuestProgress != null)
          'monthly_quest_progress': monthlyQuestProgress!.toJson(),
        if (unlockedMonthlyBadges.isNotEmpty)
          'unlocked_monthly_badges': unlockedMonthlyBadges,
        if (streakSocietyUnlocked) 'streak_society_unlocked': true,
      };

  static List<T> _parseItems<T>(
    dynamic raw,
    T Function(Map<String, dynamic>) parse,
  ) {
    if (raw is! List) return const [];
    final result = <T>[];
    for (final item in raw) {
      if (item is! Map) continue;
      try {
        result.add(parse(Map<String, dynamic>.from(item)));
      } catch (_) {
        // Skip malformed item instead of failing the entire state load.
      }
    }
    return result;
  }

  static int? _asInt(dynamic v) => v is num ? v.toInt() : null;

  static Set<String> _parseStringSet(dynamic raw) {
    if (raw is! List) return const {};
    return raw.where((e) => e != null).map((e) => e.toString()).toSet();
  }

  factory StreakState.fromJson(Map<String, dynamic> data) {
    // Логика миграции старых напоминаний
    final parsedReminders = <TimeOfDay>[];
    final rawReminders = data['reminder_times'];
    if (rawReminders is List) {
      for (final e in rawReminders) {
        if (e is! Map) continue;
        try {
          final h = _asInt(e['hour']);
          final m = _asInt(e['minute']);
          if (h != null && m != null && h >= 0 && h <= 23 && m >= 0 && m <= 59) {
            parsedReminders.add(TimeOfDay(hour: h, minute: m));
          }
        } catch (_) {}
      }
    }
    final List<TimeOfDay> reminderTimes;
    if (parsedReminders.isNotEmpty) {
      reminderTimes = parsedReminders;
    } else {
      final h = _asInt(data['reminder_hour']);
      final m = _asInt(data['reminder_minute']);
      reminderTimes = (h != null &&
              m != null &&
              h >= 0 &&
              h <= 23 &&
              m >= 0 &&
              m <= 59)
          ? [TimeOfDay(hour: h, minute: m)]
          : const [TimeOfDay(hour: 19, minute: 30)];
    }

    final parsedCircuit =
        _parseItems(data['custom_circuit'], CustomInterval.fromJson);
    final parsedPresets =
        _parseItems(data['circuit_presets'], CustomCircuitPreset.fromJson);

    final plannedWorkouts = <int, String>{};
    if (data['planned_workouts'] is Map) {
      for (final entry in (data['planned_workouts'] as Map).entries) {
        final k = int.tryParse(entry.key.toString());
        if (k != null && entry.value != null) {
          plannedWorkouts[k] = entry.value.toString();
        }
      }
    }

    final workoutTypeCounts = <String, int>{};
    if (data['workout_type_counts'] is Map) {
      for (final entry in (data['workout_type_counts'] as Map).entries) {
        final v = _asInt(entry.value);
        if (v != null && entry.key != null) {
          workoutTypeCounts[entry.key.toString()] = v;
        }
      }
    }

    UserProfile userProfile = const UserProfile();
    if (data['user_profile'] is Map) {
      try {
        userProfile = UserProfile.fromJson(
          Map<String, dynamic>.from(data['user_profile'] as Map),
        );
      } catch (_) {}
    }

    GoalConfig goalConfig = const GoalConfig();
    if (data['goal_config'] is Map) {
      try {
        goalConfig = GoalConfig.fromJson(
          Map<String, dynamic>.from(data['goal_config'] as Map),
        );
      } catch (_) {}
    }

    final parsedOwnedCosmetics = data['owned_cosmetics'] is List
        ? (data['owned_cosmetics'] as List)
            .where((e) => e != null)
            .map((e) => e.toString())
            .toList()
        : <String>[];
    final parsedOwnedIconSkins = data['owned_icon_skin_ids'] is List
        ? (data['owned_icon_skin_ids'] as List)
            .where((e) => e != null)
            .map((e) => e.toString())
            .toList()
        : <String>[];
    // Двусторонняя синхронизация `owned_cosmetics` ('skin_<id>') <-> `owned_icon_skin_ids` ('<id>').
    for (final cId in parsedOwnedCosmetics) {
      if (cId.startsWith('skin_')) {
        final skinId = cId.substring('skin_'.length);
        if (skinId.isNotEmpty && !parsedOwnedIconSkins.contains(skinId)) {
          parsedOwnedIconSkins.add(skinId);
        }
      }
    }
    for (final skinId in parsedOwnedIconSkins) {
      final cId = skinId.startsWith('skin_') ? skinId : 'skin_$skinId';
      if (!parsedOwnedCosmetics.contains(cId)) {
        parsedOwnedCosmetics.add(cId);
      }
    }

    final parsedStreakSocietyUnlocked =
        data['streak_society_unlocked'] is bool
            ? data['streak_society_unlocked'] as bool
            : false;
    if (parsedStreakSocietyUnlocked) {
      if (!parsedOwnedCosmetics.contains('frame_streak_society')) {
        parsedOwnedCosmetics.add('frame_streak_society');
      }
      if (!parsedOwnedCosmetics.contains('skin_streak_society')) {
        parsedOwnedCosmetics.add('skin_streak_society');
      }
      if (!parsedOwnedIconSkins.contains('streak_society')) {
        parsedOwnedIconSkins.add('streak_society');
      }
    }

    final parsedMonthlyBadges = data['unlocked_monthly_badges'] is List
        ? (data['unlocked_monthly_badges'] as List)
            .where((e) => e != null)
            .map((e) => e.toString())
            .where(isValidMonthKey)
            .toSet()
            .toList()
        : <String>[];
    parsedMonthlyBadges.sort();

    return StreakState(
      streakCount: (_asInt(data['streak_count']) ?? 0).clamp(0, 10000),
      maxStreak: (_asInt(data['max_streak']) ?? 0).clamp(0, 10000),
      streakFreezes: (_asInt(data['streak_freezes']) ?? 0).clamp(0, 99),
      lastCompletionDate: data['last_completion_date'] != null
          ? DateTime.tryParse(data['last_completion_date'].toString())
          : null,
      lastGapProcessedDate: data['last_gap_processed_date'] != null
          ? DateTime.tryParse(data['last_gap_processed_date'].toString())
          : null,
      todayWorkoutsCount: (_asInt(data['today_workouts_count']) ?? 0).clamp(0, 100),
      totalWorkoutsCompleted: (_asInt(data['total_workouts_completed']) ?? 0).clamp(0, 100000),
      totalSecondsSpent: (_asInt(data['total_seconds_spent']) ?? 0).clamp(0, 100000000),
      xp: (_asInt(data['xp']) ?? 0).clamp(0, 10000000),
      crystals: (_asInt(data['crystals']) ?? 0).clamp(0, 1000000),
      weeklyXp: (_asInt(data['weekly_xp']) ?? 0).clamp(0, 1000000),
      weekStartDate: data['week_start_date'] != null
          ? DateTime.tryParse(data['week_start_date'].toString())
          : null,
      hasXpBoost: data['has_xp_boost'] is bool ? data['has_xp_boost'] as bool : false,
      xpBoostExpiresAt: data['xp_boost_expires_at'] != null
          ? DateTime.tryParse(data['xp_boost_expires_at'].toString())
          : null,
      reminderTimes: reminderTimes,
      questDate: data['quest_date'] is String ? data['quest_date'] as String : '',
      dailyQuests: _parseItems(data['daily_quests'], DailyQuest.fromJson),
      selectedWorkoutType: data['selected_workout_type'] is String
          ? data['selected_workout_type'] as String
          : 'Силовая',
      customCircuit:
          parsedCircuit.isEmpty ? CustomInterval.defaults : parsedCircuit,
      customLaps: (_asInt(data['custom_laps']) ?? 1).clamp(1, 20),
      circuitPresets: parsedPresets,
      activeCircuitPresetId: data['active_circuit_preset_id'] is String
          ? data['active_circuit_preset_id'] as String
          : null,
      sessions: _parseItems(data['sessions'], WorkoutSession.fromJson),
      notes: _parseItems(data['notes'], WorkoutNote.fromJson),
      plannedWorkouts: plannedWorkouts,
      customWorkoutTypes: _parseStringSet(data['custom_workout_types']),
      unlockedAchievements: _parseStringSet(data['unlocked_achievements']),
      regularUnlocked: _parseStringSet(data['regular_achievements']),
      workoutTypeCounts: workoutTypeCounts,
      userName: data['user_name'] is String ? data['user_name'] as String : 'Атлет',
      avatarIndex: (_asInt(data['avatar_index']) ?? 0).clamp(0, 20),
      activeCourseId: data['active_course_id'] is String
          ? data['active_course_id'] as String
          : 'starter_habit',
      completedLessonIds: _parseStringSet(data['completed_lesson_ids']),
      userProfile: userProfile,
      leagueDivision: data['league_division'] is String
          ? data['league_division'] as String
          : 'bronze',
      seasonWeek:
          data['season_week'] is String ? data['season_week'] as String : '',
      processedSeasonWeek: data['processed_season_week'] is String
          ? data['processed_season_week'] as String
          : '',
      lastLeagueSummary:
          LeagueSeasonSummary.fromJson(data['last_league_summary']),
      seenLeagueSummaryWeek: data['seen_league_summary_week'] is String
          ? data['seen_league_summary_week'] as String
          : '',
      pendingLeagueWeek: data['pending_league_week'] is String
          ? data['pending_league_week'] as String
          : null,
      pendingLeagueXp: _asInt(data['pending_league_xp'])?.clamp(0, 1000000),
      pendingLeagueDivision: data['pending_league_division'] is String
          ? data['pending_league_division'] as String
          : null,
      lostStreakCount: (_asInt(data['lost_streak_count']) ?? 0).clamp(0, 10000),
      streakLostAt: data['streak_lost_at'] != null
          ? DateTime.tryParse(data['streak_lost_at'].toString())
          : null,
      lastFreeRepairMonth: data['last_free_repair_month'] is String
          ? data['last_free_repair_month'] as String
          : null,
      ownedCosmetics: parsedOwnedCosmetics,
      equippedFrameId: data['equipped_frame_id'] is String
          ? data['equipped_frame_id'] as String
          : null,
      equippedBadgeId: data['equipped_badge_id'] is String
          ? data['equipped_badge_id'] as String
          : null,
      equippedAccentThemeId: data['equipped_accent_theme_id'] is String
          ? data['equipped_accent_theme_id'] as String
          : null,
      equippedProfileBgId: data['equipped_profile_bg_id'] is String
          ? data['equipped_profile_bg_id'] as String
          : null,
      equippedVictoryBgId: data['equipped_victory_bg_id'] is String
          ? data['equipped_victory_bg_id'] as String
          : null,
      equippedMascotLookId: data['equipped_mascot_look_id'] is String
          ? data['equipped_mascot_look_id'] as String
          : null,
      ownedIconSkinIds: parsedOwnedIconSkins,
      adRewardsDate: data['ad_rewards_date'] is String
          ? data['ad_rewards_date'] as String
          : '',
      adRewardsCount: (_asInt(data['ad_rewards_count']) ?? 0).clamp(0, 10),
      goalConfig: goalConfig,
      streakRescueNotificationsEnabled:
          data['streak_rescue_notifications'] is bool
              ? data['streak_rescue_notifications'] as bool
              : true,
      notificationTone: NotificationTone.fromId(
        data['notification_tone']?.toString(),
      ),
      lastFreezeUsedDate: data['last_freeze_used_date'] != null
          ? DateTime.tryParse(data['last_freeze_used_date'].toString())
          : null,
      recentEfforts: _parseEfforts(data['recent_efforts']),
      activeWager: StreakWager.fromJson(data['active_wager']),
      earlyBirdChest: TimedChest.fromJson(
        data['early_bird_chest'],
        expectedKind: TimedChestKind.earlyBird,
      ),
      nightOwlChest: TimedChest.fromJson(
        data['night_owl_chest'],
        expectedKind: TimedChestKind.nightOwl,
      ),
      claimedAchievementTiers:
          _parseClaimedAchievementTiers(data['claimed_achievement_tiers']),
      totalQuestsCompleted:
          (_asInt(data['total_quests_completed']) ?? 0).clamp(0, 1000000),
      highestLeagueDivision:
          (_asInt(data['highest_league_division']) ?? 0).clamp(0, 4),
      leaguePodiums:
          (_asInt(data['league_podiums']) ?? 0).clamp(0, 10000),
      morningEveningWorkoutsCount:
          (_asInt(data['morning_evening_workouts_count']) ?? 0).clamp(0, 100000),
      claimedCourseChestIds:
          _parseStringSet(data['claimed_course_chest_ids']),
      monthlyQuestProgress: MonthlyChallengeProgress.fromJson(
        data['monthly_quest_progress'],
      ),
      unlockedMonthlyBadges: parsedMonthlyBadges,
      streakSocietyUnlocked: parsedStreakSocietyUnlocked,
    );
  }

  static Map<String, int> _parseClaimedAchievementTiers(dynamic raw) {
    if (raw is! Map) return const {};
    final out = <String, int>{};
    for (final entry in raw.entries) {
      if (entry.key == null) continue;
      final val = entry.value is num
          ? (entry.value as num).toInt()
          : int.tryParse(entry.value?.toString() ?? '');
      if (val != null && val > 0) {
        out[entry.key.toString()] = val.clamp(0, 5);
      }
    }
    return out;
  }

  static List<WorkoutEffort> _parseEfforts(dynamic raw) {
    if (raw is! List) return const [];
    final parsed = raw
        .where((e) => e != null)
        .map((e) => WorkoutEffort.fromId(e.toString()))
        .toList();
    if (parsed.length > EffortTracker.maxHistory) {
      return parsed.sublist(parsed.length - EffortTracker.maxHistory);
    }
    return parsed;
  }
}