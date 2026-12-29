import '../l10n/app_strings.dart';

enum ChestRarity { common, rare, epic, legendary }

class DailyQuest {
  final String id;
  final String title;
  final int xpReward;
  bool isCompleted;
  bool isRewardClaimed;
  ChestRarity? chestRarity;

  DailyQuest({
    required this.id,
    required this.title,
    required this.xpReward,
    this.isCompleted = false,
    this.isRewardClaimed = false,
    this.chestRarity,
  });

  static String _localizeWorkoutType(String type, AppStrings s) {
    if (!s.isEn) return type;
    switch (type) {
      case 'Силовая':
        return 'Strength';
      case 'Кардио':
        return 'Cardio';
      case 'Йога':
        return 'Yoga';
      case 'Растяжка':
        return 'Stretch';
      default:
        return type;
    }
  }

  /// Возвращает локализованное название квеста по его id (с безопасным fallback на title).
  String localizedTitle(AppStrings s) {
    if (!s.isEn) return title;

    if (id.startsWith('type_')) {
      final rawType = id.substring(5);
      final enType = _localizeWorkoutType(rawType, s);
      return 'Complete a "$enType" workout';
    }

    switch (id) {
      case 'lesson':
      case 'lesson_1':
      case 'path_lesson':
        return 'Complete 1 lesson on the Path';
      case 'no_skip':
      case 'lesson_clean':
      case 'clean_lesson':
        return 'Finish a lesson without skipping exercises';
      case 'morning':
      case 'early':
        return 'Complete a morning workout (before 12:00)';
      case 'night':
      case 'evening':
        return 'Complete an evening workout (after 20:00)';
      case 'duration_5':
      case 'min_5':
        return 'Train for at least 5 minutes today';
      case 'duration_10':
      case 'min_10':
        return 'Train for at least 10 minutes today';
      case 'duration_15':
      case 'min_15':
        return 'Train for at least 15 minutes today';
      case 'duration_30':
      case 'min_30':
        return 'Train for at least 30 minutes today';
      case 'two_workouts':
      case 'double':
        return 'Complete 2 workouts today';
      case 'any_workout':
      case 'workout':
        return 'Complete any workout today';
      default:
        break;
    }

    final lower = title.toLowerCase();
    if (lower.contains('урок')) return 'Complete 1 lesson on the Path';
    if (lower.contains('без пропуск')) return 'Finish a lesson without skipping';
    if (lower.contains('утр') || lower.contains('12:00')) {
      return 'Complete a morning workout (before 12:00)';
    }
    if (lower.contains('вечер') || lower.contains('20:00')) {
      return 'Complete an evening workout (after 20:00)';
    }
    if (lower.contains('2 трениров')) return 'Complete 2 workouts today';
    if (lower.contains('30 мин')) return 'Train for at least 30 minutes today';
    if (lower.contains('15 мин')) return 'Train for at least 15 minutes today';
    if (lower.contains('10 мин')) return 'Train for at least 10 minutes today';
    if (lower.contains('5 мин')) return 'Train for at least 5 minutes today';
    return title;
  }

  DailyQuest copyWith({
    bool? isCompleted,
    bool? isRewardClaimed,
    ChestRarity? chestRarity,
  }) =>
      DailyQuest(
        id: id,
        title: title,
        xpReward: xpReward,
        isCompleted: isCompleted ?? this.isCompleted,
        isRewardClaimed: isRewardClaimed ?? this.isRewardClaimed,
        chestRarity: chestRarity ?? this.chestRarity,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'xpReward': xpReward,
        'isCompleted': isCompleted,
        'isRewardClaimed': isRewardClaimed,
        'chestRarity': chestRarity?.name,
      };

  factory DailyQuest.fromJson(Map<String, dynamic> j) => DailyQuest(
        id: (j['id'] as String?) ?? 'unknown',
        title: (j['title'] as String?) ?? '',
        xpReward: ((j['xpReward'] as num?)?.toInt() ?? 25).clamp(0, 10000),
        isCompleted: j['isCompleted'] as bool? ?? false,
        isRewardClaimed: j['isRewardClaimed'] as bool? ?? false,
        chestRarity: j['chestRarity'] != null
            ? ChestRarity.values.firstWhere(
                (e) => e.name == j['chestRarity'],
                orElse: () => ChestRarity.common,
              )
            : null,
      );
}