import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import '../theme/app_theme.dart';

/// Плеер индивидуальной Lottie-анимации для каждого упражнения (`assets/animations/<exerciseId>.json`).
/// Если файл для упражнения ещё не добавлен — виджет аккуратно скрывается без заглушек.
class ExerciseVisual extends StatefulWidget {
  final String exerciseId;
  final Color accentColor;
  final bool isAnimating;

  const ExerciseVisual({
    super.key,
    required this.exerciseId,
    required this.accentColor,
    required this.isAnimating,
  });

  @override
  State<ExerciseVisual> createState() => _ExerciseVisualState();
}

class _ExerciseVisualState extends State<ExerciseVisual>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _loaded = false;
  bool _missing = false;

  String get _assetPath => 'assets/animations/${widget.exerciseId}.json';

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
  }

  @override
  void didUpdateWidget(covariant ExerciseVisual oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.exerciseId != widget.exerciseId) {
      _controller.stop();
      _controller.reset();
      _loaded = false;
      _missing = false;
    } else if (oldWidget.isAnimating != widget.isAnimating && _loaded) {
      if (widget.isAnimating) {
        _controller.repeat();
      } else {
        _controller.stop();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_missing) return const SizedBox.shrink();

    final c = context.appColors;

    return Container(
      width: 184,
      height: 120,
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: c.border),
      ),
      child: Lottie.asset(
        _assetPath,
        controller: _controller,
        fit: BoxFit.contain,
        onLoaded: (composition) {
          _controller.duration = composition.duration;
          _loaded = true;
          if (widget.isAnimating) {
            _controller.repeat();
          }
        },
        errorBuilder: (_, _, _) {
          if (!_missing) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) setState(() => _missing = true);
            });
          }
          return const SizedBox.shrink();
        },
      ),
    );
  }
}
