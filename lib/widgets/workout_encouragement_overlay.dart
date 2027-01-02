import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'mascot_companion.dart';

/// Неблокирующий компактный мини-оверлей подбадривания от Маскота-компаньона
/// во время тренировки (на отметке 50% и при переходе к последнему упражнению).
class WorkoutEncouragementOverlay extends StatelessWidget {
  final String? phrase;
  final String pose;
  final bool isFinal;

  const WorkoutEncouragementOverlay({
    super.key,
    required this.phrase,
    required this.pose,
    this.isFinal = false,
  });

  @override
  Widget build(BuildContext context) {
    final text = phrase;
    final visible = text != null && text.isNotEmpty;
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final accent = isFinal ? c.warning : c.primary;

    final child = visible
        ? ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 324),
            child: Container(
              key: const Key('workout_encouragement_overlay'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xEE181B22)
                    : const Color(0xF5FFFFFF),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: accent.withValues(alpha: isDark ? 0.55 : 0.45),
                  width: 1.25,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.42 : 0.14),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  MascotCompanion(
                    pose: pose,
                    size: 40,
                    animate: !disableAnim,
                    enableIdle: !disableAnim,
                    fallback: Icon(
                      isFinal
                          ? Icons.emoji_events_rounded
                          : Icons.local_fire_department_rounded,
                      size: 24,
                      color: accent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      text,
                      key: const Key('workout_encouragement_text'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: c.textPrimary,
                        height: 1.22,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
        : const SizedBox.shrink();

    if (disableAnim) {
      return IgnorePointer(child: child);
    }

    return IgnorePointer(
      child: AnimatedSlide(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        offset: visible ? Offset.zero : const Offset(0, -0.35),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 220),
          opacity: visible ? 1.0 : 0.0,
          child: child,
        ),
      ),
    );
  }
}
