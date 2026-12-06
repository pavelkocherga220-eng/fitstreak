import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

/// Визуальная карточка упражнения с ритмичной анимацией в плеере урока.
class ExerciseVisual extends StatelessWidget {
  final String iconName;
  final Color accentColor;
  final bool isAnimating;

  const ExerciseVisual({
    super.key,
    required this.iconName,
    required this.accentColor,
    required this.isAnimating,
  });

  static IconData iconFor(String name) {
    switch (name) {
      case 'cardio':
        return Icons.directions_run;
      case 'squat':
        return Icons.accessibility_new;
      case 'pushup':
        return Icons.fitness_center;
      case 'plank':
        return Icons.horizontal_rule;
      case 'back':
      case 'stretch':
        return Icons.self_improvement;
      case 'core':
        return Icons.bolt;
      default:
        return Icons.sports_gymnastics;
    }
  }

  @override
  Widget build(BuildContext context) {
    final badge = Container(
      width: 96,
      height: 96,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: accentColor.withValues(alpha: 0.2),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.7),
          width: 2.5,
        ),
        boxShadow: isAnimating
            ? [
                BoxShadow(
                  color: accentColor.withValues(alpha: 0.35),
                  blurRadius: 18,
                  spreadRadius: 3,
                ),
              ]
            : const [],
      ),
      child: Icon(
        iconFor(iconName),
        size: 48,
        color: accentColor,
      ),
    );

    if (!isAnimating) return badge;

    return badge
        .animate(onPlay: (controller) => controller.repeat(reverse: true))
        .scaleXY(
          begin: 0.94,
          end: 1.06,
          duration: 900.ms,
          curve: Curves.easeInOut,
        );
  }
}
