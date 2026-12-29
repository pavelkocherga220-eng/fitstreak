/// Режим подсчёта серии (стрика): каждый день или по выполнению недельного плана.
enum StreakMode {
  daily('daily'),
  weekly('weekly');

  final String id;
  const StreakMode(this.id);

  static StreakMode fromId(String? id) {
    if (id == 'weekly') return StreakMode.weekly;
    return StreakMode.daily;
  }
}

/// Ограничивает множество ISO-ключей (YYYY-MM-DD / YYYY-MM) последними [limit] записями.
Set<String> _capRecentKeys(Set<String> keys, int limit) {
  if (keys.length <= limit) return keys;
  final sorted = keys.toList()..sort();
  return sorted.sublist(sorted.length - limit).toSet();
}

/// Конфигурация целей пользователя и история полученных наград.
class GoalConfig {
  static const int maxClaimedWeeklyKeys = 52;
  static const int maxClaimedMonthlyKeys = 24;

  final StreakMode streakMode;
  final int weeklyWorkoutsTarget;
  final int weeklyMinutesTarget;
  final int dailyStreakTarget;
  final Set<String> claimedWeeklyKeys;
  final Set<String> claimedMonthlyKeys;
  final Set<int> claimedDailyMilestones;
  final String dismissedAdaptationWeekKey;

  const GoalConfig({
    this.streakMode = StreakMode.daily,
    this.weeklyWorkoutsTarget = 4,
    this.weeklyMinutesTarget = 60,
    this.dailyStreakTarget = 7,
    this.claimedWeeklyKeys = const {},
    this.claimedMonthlyKeys = const {},
    this.claimedDailyMilestones = const {},
    this.dismissedAdaptationWeekKey = '',
  });

  int get monthlyWorkoutsTarget => weeklyWorkoutsTarget * 4;
  int get monthlyMinutesTarget => weeklyMinutesTarget * 4;

  GoalConfig copyWith({
    StreakMode? streakMode,
    int? weeklyWorkoutsTarget,
    int? weeklyMinutesTarget,
    int? dailyStreakTarget,
    Set<String>? claimedWeeklyKeys,
    Set<String>? claimedMonthlyKeys,
    Set<int>? claimedDailyMilestones,
    String? dismissedAdaptationWeekKey,
  }) {
    return GoalConfig(
      streakMode: streakMode ?? this.streakMode,
      weeklyWorkoutsTarget:
          (weeklyWorkoutsTarget ?? this.weeklyWorkoutsTarget).clamp(2, 7),
      weeklyMinutesTarget:
          (weeklyMinutesTarget ?? this.weeklyMinutesTarget).clamp(20, 300),
      dailyStreakTarget:
          (dailyStreakTarget ?? this.dailyStreakTarget).clamp(3, 100),
      claimedWeeklyKeys: _capRecentKeys(
        claimedWeeklyKeys ?? this.claimedWeeklyKeys,
        maxClaimedWeeklyKeys,
      ),
      claimedMonthlyKeys: _capRecentKeys(
        claimedMonthlyKeys ?? this.claimedMonthlyKeys,
        maxClaimedMonthlyKeys,
      ),
      claimedDailyMilestones:
          claimedDailyMilestones ?? this.claimedDailyMilestones,
      dismissedAdaptationWeekKey:
          dismissedAdaptationWeekKey ?? this.dismissedAdaptationWeekKey,
    );
  }

  Map<String, dynamic> toJson() => {
        'streak_mode': streakMode.id,
        'weekly_workouts_target': weeklyWorkoutsTarget,
        'weekly_minutes_target': weeklyMinutesTarget,
        'monthly_workouts_target': monthlyWorkoutsTarget,
        'daily_streak_target': dailyStreakTarget,
        'claimed_weekly_keys': claimedWeeklyKeys.toList(),
        'claimed_monthly_keys': claimedMonthlyKeys.toList(),
        'claimed_daily_milestones': claimedDailyMilestones.toList(),
        'dismissed_adaptation_week_key': dismissedAdaptationWeekKey,
      };

  factory GoalConfig.fromJson(Map<String, dynamic> json) {
    final weeklyKeys = ((json['claimed_weekly_keys'] as List?) ?? const [])
        .map((e) => e.toString())
        .toSet();
    final monthlyKeys = ((json['claimed_monthly_keys'] as List?) ?? const [])
        .map((e) => e.toString())
        .toSet();
    final dailyMilestones =
        ((json['claimed_daily_milestones'] as List?) ?? const [])
            .map((e) => e is num ? e.toInt() : int.tryParse(e.toString()))
            .whereType<int>()
            .toSet();

    return GoalConfig(
      streakMode: StreakMode.fromId(json['streak_mode'] as String?),
      weeklyWorkoutsTarget:
          ((json['weekly_workouts_target'] as num?)?.toInt() ?? 4).clamp(2, 7),
      weeklyMinutesTarget:
          ((json['weekly_minutes_target'] as num?)?.toInt() ?? 60)
              .clamp(20, 300),
      dailyStreakTarget:
          ((json['daily_streak_target'] as num?)?.toInt() ?? 7).clamp(3, 100),
      claimedWeeklyKeys: _capRecentKeys(weeklyKeys, maxClaimedWeeklyKeys),
      claimedMonthlyKeys: _capRecentKeys(monthlyKeys, maxClaimedMonthlyKeys),
      claimedDailyMilestones: dailyMilestones,
      dismissedAdaptationWeekKey:
          (json['dismissed_adaptation_week_key'] as String?) ?? '',
    );
  }
}