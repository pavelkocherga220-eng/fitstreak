/// Персональный профиль новичка, заполняемый на онбординге.
class UserProfile {
  /// Цель: 'habit', 'morning', 'back', 'cardio'
  final String goal;

  /// Уровень подготовки: 'zero', 'beginner', 'basic'
  final String level;

  /// Ограничения: 'knees', 'back', 'wrists'
  final Set<String> limitations;

  /// Желаемая длительность тренировки в минутах: 5, 10, 15
  final int dailyMinutes;

  /// Режим отсчёта стрика: 'daily' (ежедневно) или 'weekly' (понедельный план)
  final String streakMode;

  /// Целевое количество тренировок в неделю (2–7) для понедельного режима
  final int weeklyWorkoutsTarget;

  /// Первая цель дней подряд (7 / 14 / 30 / 60) для ежедневного режима
  final int dailyStreakTarget;

  /// Пройден ли онбординг
  final bool onboardingCompleted;

  const UserProfile({
    this.goal = 'habit',
    this.level = 'zero',
    this.limitations = const {},
    this.dailyMinutes = 5,
    this.streakMode = 'daily',
    this.weeklyWorkoutsTarget = 4,
    this.dailyStreakTarget = 14,
    this.onboardingCompleted = false,
  });

  /// Подбирает стартовый курс на основе выбранной цели.
  String get recommendedCourseId {
    switch (goal) {
      case 'morning':
        return 'morning_charge';
      case 'back':
        return 'healthy_back';
      case 'cardio':
        return 'quiet_cardio';
      case 'habit':
      default:
        return 'starter_habit';
    }
  }

  UserProfile copyWith({
    String? goal,
    String? level,
    Set<String>? limitations,
    int? dailyMinutes,
    String? streakMode,
    int? weeklyWorkoutsTarget,
    int? dailyStreakTarget,
    bool? onboardingCompleted,
  }) {
    return UserProfile(
      goal: goal ?? this.goal,
      level: level ?? this.level,
      limitations: limitations ?? this.limitations,
      dailyMinutes: dailyMinutes ?? this.dailyMinutes,
      streakMode: streakMode ?? this.streakMode,
      weeklyWorkoutsTarget:
          (weeklyWorkoutsTarget ?? this.weeklyWorkoutsTarget).clamp(2, 7),
      dailyStreakTarget:
          (dailyStreakTarget ?? this.dailyStreakTarget).clamp(7, 60),
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
    );
  }

  Map<String, dynamic> toJson() => {
        'goal': goal,
        'level': level,
        'limitations': limitations.toList(),
        'daily_minutes': dailyMinutes,
        'streak_mode': streakMode,
        'weekly_workouts_target': weeklyWorkoutsTarget,
        'daily_streak_target': dailyStreakTarget,
        'onboarding_completed': onboardingCompleted,
      };

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        goal: (json['goal'] as String?) ?? 'habit',
        level: (json['level'] as String?) ?? 'zero',
        limitations: ((json['limitations'] as List?) ?? const [])
            .map((e) => e.toString())
            .toSet(),
        dailyMinutes:
            ((json['daily_minutes'] as num?)?.toInt() ?? 5).clamp(2, 60),
        streakMode: (json['streak_mode'] as String?) == 'weekly'
            ? 'weekly'
            : 'daily',
        weeklyWorkoutsTarget:
            ((json['weekly_workouts_target'] as num?)?.toInt() ?? 4)
                .clamp(2, 7),
        dailyStreakTarget:
            ((json['daily_streak_target'] as num?)?.toInt() ?? 14).clamp(7, 60),
        onboardingCompleted: json['onboarding_completed'] as bool? ?? false,
      );
}