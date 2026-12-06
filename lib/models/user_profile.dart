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

  /// Пройден ли онбординг
  final bool onboardingCompleted;

  const UserProfile({
    this.goal = 'habit',
    this.level = 'zero',
    this.limitations = const {},
    this.dailyMinutes = 5,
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
    bool? onboardingCompleted,
  }) {
    return UserProfile(
      goal: goal ?? this.goal,
      level: level ?? this.level,
      limitations: limitations ?? this.limitations,
      dailyMinutes: dailyMinutes ?? this.dailyMinutes,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
    );
  }

  Map<String, dynamic> toJson() => {
        'goal': goal,
        'level': level,
        'limitations': limitations.toList(),
        'daily_minutes': dailyMinutes,
        'onboarding_completed': onboardingCompleted,
      };

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        goal: (json['goal'] as String?) ?? 'habit',
        level: (json['level'] as String?) ?? 'zero',
        limitations: ((json['limitations'] as List?) ?? const [])
            .map((e) => e.toString())
            .toSet(),
        dailyMinutes: ((json['daily_minutes'] as num?)?.toInt() ?? 5).clamp(2, 60),
        onboardingCompleted: json['onboarding_completed'] as bool? ?? false,
      );
}
