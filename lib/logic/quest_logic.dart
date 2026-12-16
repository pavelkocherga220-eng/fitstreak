import 'dart:math';

import '../models/daily_quest.dart';
import '../models/workout_session.dart';

/// Бросок кристаллов в зависимости от редкости сундука.
int rollChestGems(ChestRarity rarity, [Random? random]) {
  final rng = random ?? Random();
  switch (rarity) {
    case ChestRarity.common:
      return 10 + rng.nextInt(11);
    case ChestRarity.rare:
      return 30 + rng.nextInt(21);
    case ChestRarity.epic:
      return 80 + rng.nextInt(41);
    case ChestRarity.legendary:
      return 200 + rng.nextInt(101);
  }
}

/// Выбирает редкость сундука для выполненного квеста.
ChestRarity rollChestRarity([Random? random]) {
  final rand = (random ?? Random()).nextDouble();
  if (rand < 0.05) return ChestRarity.legendary;
  if (rand < 0.20) return ChestRarity.epic;
  if (rand < 0.50) return ChestRarity.rare;
  return ChestRarity.common;
}

/// Генерирует 3 ежедневных квеста (2 из общего пула + 1 по случайному типу тренировки).
List<DailyQuest> generateDailyQuests({
  required List<String> workoutTypes,
  Random? random,
}) {
  final rng = random ?? Random();
  final pool = [
    {'id': 'lesson_1', 'title': 'Пройди 1 урок на карте пути', 'xp': 60},
    {'id': 'lesson_clean', 'title': 'Пройди урок без пропусков', 'xp': 75},
    {'id': 'min_15', 'title': 'Тренируйся 15 минут', 'xp': 50},
    {'id': 'min_30', 'title': 'Тренируйся 30 минут', 'xp': 100},
    {'id': 'double', 'title': 'Заверши 2 тренировки за день', 'xp': 150},
    {'id': 'early', 'title': 'Заверши тренировку до 12:00', 'xp': 50},
    {'id': 'night', 'title': 'Заверши тренировку после 20:00', 'xp': 50},
  ];
  pool.shuffle(rng);

  final newQuests = [
    DailyQuest(
      id: pool[0]['id'] as String,
      title: pool[0]['title'] as String,
      xpReward: pool[0]['xp'] as int,
    ),
    DailyQuest(
      id: pool[1]['id'] as String,
      title: pool[1]['title'] as String,
      xpReward: pool[1]['xp'] as int,
    ),
  ];

  final randomType = workoutTypes[rng.nextInt(workoutTypes.length)];
  newQuests.add(
    DailyQuest(
      id: 'type_$randomType',
      title: 'Попробуй тип "$randomType"',
      xpReward: 50,
    ),
  );
  return newQuests;
}

/// Собирает награды за выполненные, но не открытые вчерашние сундуки.
({int gems, int xp}) collectUnclaimedChestRewards(
  List<DailyQuest> quests, [
  Random? random,
]) {
  var autoGems = 0;
  var autoXp = 0;
  for (final q in quests) {
    if (q.isCompleted && !q.isRewardClaimed && q.chestRarity != null) {
      autoGems += rollChestGems(q.chestRarity!, random);
      autoXp += q.xpReward;
    }
  }
  return (gems: autoGems, xp: autoXp);
}

/// Проверяет выполнение квестов дня по списку сессий и флагам урока.
({List<DailyQuest> quests, bool changed}) evaluateDailyQuests({
  required List<DailyQuest> quests,
  required List<WorkoutSession> sessions,
  required DateTime now,
  bool completedLesson = false,
  bool skippedAnyStep = false,
  Random? random,
}) {
  var changed = false;
  final todaySessions = sessions
      .where(
        (s) =>
            s.date.year == now.year &&
            s.date.month == now.month &&
            s.date.day == now.day,
      )
      .toList();
  final todaySeconds = todaySessions.fold(
    0,
    (total, s) => total + s.durationSeconds,
  );
  final todayCount = todaySessions.length;

  final updatedQuests = quests.map((quest) {
    if (quest.isCompleted) return quest;

    var completed = false;
    if (quest.id == 'lesson_1') {
      completed = completedLesson;
    } else if (quest.id == 'lesson_clean') {
      completed = completedLesson && !skippedAnyStep;
    } else if (quest.id == 'min_15') {
      completed = todaySeconds >= 15 * 60;
    } else if (quest.id == 'min_30') {
      completed = todaySeconds >= 30 * 60;
    } else if (quest.id == 'double') {
      completed = todayCount >= 2;
    } else if (quest.id == 'early') {
      completed = todaySessions.any((s) => s.date.hour < 12);
    } else if (quest.id == 'night') {
      completed = todaySessions.any((s) => s.date.hour >= 20);
    } else if (quest.id.startsWith('type_')) {
      final typeName = quest.id.substring(5);
      completed = todaySessions.any((s) => s.type == typeName);
    }

    if (completed) {
      changed = true;
      return quest.copyWith(
        isCompleted: true,
        chestRarity: rollChestRarity(random),
      );
    }
    return quest;
  }).toList();

  return (quests: updatedQuests, changed: changed);
}
