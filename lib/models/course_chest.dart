import 'package:flutter/foundation.dart';

import 'course.dart';
import 'daily_quest.dart';
import 'streak_state.dart';

/// Интервал уроков на карте курса, после которого появляется сундук с кристаллами.
const int kCourseChestInterval = 5;

/// Детерминированные награды в кристаллах по порядковому номеру сундука (15–25 кр.).
const List<int> kCourseChestRewards = [15, 20, 25];

/// Детерминированный идентификатор сундука карты курса.
/// Формат синхронизирован с `functions/src/logic.ts`.
String buildCourseChestId(String courseId, int milestoneIndex) =>
    'course_${courseId}_chest_$milestoneIndex';

/// Детерминированная награда в кристаллах для сундука с порядковым номером [milestoneIndex] (1-based).
int courseChestRewardForMilestone(int milestoneIndex) {
  if (milestoneIndex < 1) return kCourseChestRewards.first;
  return kCourseChestRewards[(milestoneIndex - 1) % kCourseChestRewards.length];
}

/// Визуальный грейд сундука карты курса для [ChestOpeningDialog].
ChestRarity courseChestRarityForMilestone(int milestoneIndex) {
  final reward = courseChestRewardForMilestone(milestoneIndex);
  if (reward >= 25) return ChestRarity.legendary;
  if (reward >= 20) return ChestRarity.epic;
  return ChestRarity.rare;
}

/// Промежуточный сундук с кристаллами на карте курса (каждый 5-й урок).
@immutable
class CourseChest {
  final String id;
  final String courseId;
  final String lessonId;
  final int lessonIndex;
  final int lessonNumber;
  final int milestoneIndex;
  final int rewardCrystals;
  final ChestRarity rarity;

  const CourseChest({
    required this.id,
    required this.courseId,
    required this.lessonId,
    required this.lessonIndex,
    required this.lessonNumber,
    required this.milestoneIndex,
    required this.rewardCrystals,
    required this.rarity,
  });

  bool isUnlocked(Set<String> completedLessonIds) =>
      completedLessonIds.contains(lessonId);

  bool isClaimed(Set<String> claimedCourseChestIds) =>
      claimedCourseChestIds.contains(id);
}

/// Возвращает сундук, привязанный к уроку с индексом [lessonIndex] (0-based),
/// либо `null`, если этот урок не кратен 5.
CourseChest? chestAtLessonIndex(Course course, int lessonIndex) {
  if (lessonIndex < 0 || lessonIndex >= course.lessons.length) return null;
  final lessonNumber = lessonIndex + 1;
  if (lessonNumber % kCourseChestInterval != 0) return null;
  final milestoneIndex = lessonNumber ~/ kCourseChestInterval;
  final lesson = course.lessons[lessonIndex];
  return CourseChest(
    id: buildCourseChestId(course.id, milestoneIndex),
    courseId: course.id,
    lessonId: lesson.id,
    lessonIndex: lessonIndex,
    lessonNumber: lessonNumber,
    milestoneIndex: milestoneIndex,
    rewardCrystals: courseChestRewardForMilestone(milestoneIndex),
    rarity: courseChestRarityForMilestone(milestoneIndex),
  );
}

/// Возвращает все сундуки курса в порядке прохождения (каждый 5-й урок).
List<CourseChest> chestsForCourse(Course course) {
  final result = <CourseChest>[];
  for (var i = kCourseChestInterval - 1;
      i < course.lessons.length;
      i += kCourseChestInterval) {
    final chest = chestAtLessonIndex(course, i);
    if (chest != null) result.add(chest);
  }
  return result;
}

/// Возвращает открытые, но ещё не собранные сундуки для конкретного курса.
List<CourseChest> unclaimedCourseChestsForCourse(
  Course course,
  StreakState state,
) {
  return [
    for (final chest in chestsForCourse(course))
      if (chest.isUnlocked(state.completedLessonIds) &&
          !chest.isClaimed(state.claimedCourseChestIds))
        chest,
  ];
}

/// Есть ли хотя бы один открытый и ещё не собранный сундук карты курса в каталоге.
bool hasUnclaimedCourseChest(CourseCatalog catalog, StreakState state) {
  for (final course in catalog.courses) {
    for (final chest in chestsForCourse(course)) {
      if (chest.isUnlocked(state.completedLessonIds) &&
          !chest.isClaimed(state.claimedCourseChestIds)) {
        return true;
      }
    }
  }
  return false;
}
