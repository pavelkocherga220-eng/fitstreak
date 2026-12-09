import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';

class Achievement {
  final String id;
  final String title;
  final String description;
  final IconData icon;
  final int requiredStreak;
  final bool isSecret;
  const Achievement({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    this.requiredStreak = 0,
    this.isSecret = false,
  });

  String localizedTitle(AppStrings s) {
    if (!s.isEn) return title;
    switch (id) {
      case 'first':
        return 'First Step';
      case 'week':
        return 'Weekly Rhythm';
      case 'two_weeks':
        return 'Iron Will';
      case 'month':
        return 'Fitness Legend';
      case 'night_owl':
        return 'Night Owl';
      case 'marathoner':
        return 'Marathoner';
      default:
        return title;
    }
  }

  String localizedDescription(AppStrings s, {required bool isWeeklyStreak}) {
    if (!isSecret && requiredStreak > 1) {
      return s.streakAchievementDesc(requiredStreak, isWeekly: isWeeklyStreak);
    }
    if (!s.isEn) return description;
    switch (id) {
      case 'first':
        return 'Complete 1 workout';
      case 'night_owl':
        return 'Complete a workout between 22:00 and 04:00';
      case 'marathoner':
        return 'Complete 2 workouts in a single day';
      default:
        return description;
    }
  }
}