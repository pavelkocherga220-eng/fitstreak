import '../l10n/app_strings.dart';

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vibration/vibration.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../models/course.dart';
import '../models/exercise.dart';
import '../models/workout_lesson.dart';
import '../providers/streak_provider.dart';
import '../services/analytics_service.dart';
import '../services/voice_service.dart';
import '../sound/sound_player.dart';
import '../widgets/exercise_visual.dart';

class _PlayerStep {
  String exerciseId;
  final int seconds;
  final bool isRest;
  final int stepNumber;

  _PlayerStep({
    required this.exerciseId,
    required this.seconds,
    required this.isRest,
    required this.stepNumber,
  });
}

/// Полноэкранный плеер урока с подсказками по технике, паузой, пропуском
/// и заменой сложного упражнения на облегчённый вариант в один клик.
class WorkoutPlayerScreen extends ConsumerStatefulWidget {
  final WorkoutLesson lesson;
  final CourseCatalog catalog;
  final Color primaryColor;
  final Color secondaryColor;
  final int prepareSeconds;

  const WorkoutPlayerScreen({
    super.key,
    required this.lesson,
    required this.catalog,
    required this.primaryColor,
    required this.secondaryColor,
    this.prepareSeconds = 3,
  });

  @override
  ConsumerState<WorkoutPlayerScreen> createState() =>
      _WorkoutPlayerScreenState();
}

class _WorkoutPlayerScreenState extends ConsumerState<WorkoutPlayerScreen> {
  late List<_PlayerStep> _queue;
  int _idx = 0;
  int _totalWorkSteps = 1;

  Timer? _timer;
  bool _isPreparing = true;
  bool _isPaused = false;
  bool _isCompleted = false;
  int _prepareLeft = 3;

  int _phaseTimeLeft = 0;
  DateTime? _phaseEndTime;
  int _pausedPhaseMsLeft = 0;

  int _accumulatedWorkMs = 0;
  DateTime? _segmentStart;

  int _earnedXp = 0;
  bool _leveledUp = false;
  bool _skippedAnyStep = false;

  @override
  void initState() {
    super.initState();
    _prepareLeft = widget.prepareSeconds;
    _isPreparing = _prepareLeft > 0;
    _buildQueue();
    _startPlayer();
    AnalyticsService.logLessonStarted(lessonId: widget.lesson.id);
  }

  void _buildQueue() {
    final list = <_PlayerStep>[];
    var workNum = 0;
    for (var lap = 0; lap < widget.lesson.laps; lap++) {
      for (var i = 0; i < widget.lesson.steps.length; i++) {
        final s = widget.lesson.steps[i];
        workNum++;
        list.add(
          _PlayerStep(
            exerciseId: s.exerciseId,
            seconds: s.workSeconds,
            isRest: false,
            stepNumber: workNum,
          ),
        );
        final isLast =
            lap == widget.lesson.laps - 1 &&
            i == widget.lesson.steps.length - 1;
        if (!isLast && s.restSeconds > 0) {
          list.add(
            _PlayerStep(
              exerciseId: s.exerciseId,
              seconds: s.restSeconds,
              isRest: true,
              stepNumber: workNum,
            ),
          );
        }
      }
    }
    _queue = list;
    _totalWorkSteps = workNum > 0 ? workNum : 1;
    _phaseTimeLeft = _queue.isNotEmpty ? _queue.first.seconds : 0;
  }

  void _startPlayer() {
    if (!kIsWeb) {
      try {
        WakelockPlus.enable();
      } catch (_) {}
    }

    if (!_isPreparing && _queue.isNotEmpty) {
      final now = DateTime.now();
      _segmentStart = now;
      _phaseEndTime = now.add(Duration(seconds: _queue.first.seconds));
      _speakCurrentStep();
    } else {
      playSound('countdown');
    }

    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  @override
  void dispose() {
    _timer?.cancel();
    VoiceService.instance.stop();
    if (!kIsWeb) {
      try {
        WakelockPlus.disable();
      } catch (_) {}
    }
    super.dispose();
  }

  _PlayerStep? get _currentStep =>
      (_idx >= 0 && _idx < _queue.length) ? _queue[_idx] : null;

  Exercise? get _currentExercise {
    final step = _currentStep;
    if (step == null) return null;
    if (step.isRest) {
      for (var i = _idx + 1; i < _queue.length; i++) {
        if (!_queue[i].isRest) {
          return widget.catalog.exerciseById(_queue[i].exerciseId);
        }
      }
      return null;
    }
    return widget.catalog.exerciseById(step.exerciseId);
  }

  int get _elapsedSeconds {
    final runningMs = (!_isPaused && _segmentStart != null)
        ? DateTime.now().difference(_segmentStart!).inMilliseconds
        : 0;
    return (_accumulatedWorkMs + runningMs) ~/ 1000;
  }

  void _speakCurrentStep() {
    final step = _currentStep;
    if (step == null) return;
    final ex = _currentExercise;
    final text = step.isRest
        ? (ex != null
              ? AppStrings.of(context)
                    .t('Отдых. Далее: ${ex.name}', 'Rest. Next: ${ex.name}')
              : AppStrings.of(context).t('Отдых', 'Rest'))
        : (ex?.name ?? AppStrings.of(context).t('Упражнение', 'Exercise'));
    Future.delayed(const Duration(milliseconds: 500), () {
      if (!mounted || _isCompleted || _isPaused) return;
      VoiceService.instance.speak(text);
    });
  }

  Future<void> _signalTransition() async {
    playSound('beep');
    if (!kIsWeb) {
      try {
        final hasVib = await Vibration.hasVibrator();
        if (hasVib == true) {
          Vibration.vibrate(pattern: [0, 300, 150, 300]);
        }
      } catch (_) {}
    }
  }

  void _onTick() {
    if (!mounted || _isPaused || _isCompleted) return;

    if (_isPreparing) {
      setState(() {
        _prepareLeft--;
        if (_prepareLeft <= 0) {
          _isPreparing = false;
          final now = DateTime.now();
          _segmentStart = now;
          if (_queue.isNotEmpty) {
            _phaseEndTime = now.add(Duration(seconds: _queue.first.seconds));
            _phaseTimeLeft = _queue.first.seconds;
            _speakCurrentStep();
          }
        }
      });
      return;
    }

    if (_phaseEndTime == null) return;
    final now = DateTime.now();
    if (!now.isBefore(_phaseEndTime!)) {
      _advanceStep();
    } else {
      final msLeft = _phaseEndTime!.difference(now).inMilliseconds;
      setState(() {
        _phaseTimeLeft = (msLeft / 1000).ceil().clamp(0, 3600);
      });
    }
  }

  void _advanceStep({bool skipped = false}) {
    if (skipped && _currentStep != null && !_currentStep!.isRest) {
      _skippedAnyStep = true;
    }
    if (_idx >= _queue.length - 1) {
      _finishLesson(completedAll: true);
      return;
    }
    setState(() {
      _idx++;
      final next = _queue[_idx];
      _phaseTimeLeft = next.seconds;
      _phaseEndTime = DateTime.now().add(Duration(seconds: next.seconds));
    });
    _signalTransition();
    _speakCurrentStep();
  }

  void _togglePause() {
    if (_isCompleted) return;
    setState(() {
      if (!_isPaused) {
        _isPaused = true;
        VoiceService.instance.stop();
        if (!_isPreparing) {
          if (_segmentStart != null) {
            _accumulatedWorkMs += DateTime.now()
                .difference(_segmentStart!)
                .inMilliseconds;
            _segmentStart = null;
          }
          if (_phaseEndTime != null) {
            _pausedPhaseMsLeft = _phaseEndTime!
                .difference(DateTime.now())
                .inMilliseconds
                .clamp(0, 3600000);
            _phaseEndTime = null;
          }
        }
      } else {
        _isPaused = false;
        if (!_isPreparing) {
          final now = DateTime.now();
          _segmentStart = now;
          _phaseEndTime = now.add(Duration(milliseconds: _pausedPhaseMsLeft));
        }
      }
    });
  }

  void _simplifyCurrentExercise() {
    final step = _currentStep;
    if (step == null || step.isRest) return;
    final currentId = step.exerciseId;
    final easier = widget.catalog.regressionFor(currentId);
    if (easier == null) return;

    setState(() {
      for (var i = _idx; i < _queue.length; i++) {
        if (!_queue[i].isRest && _queue[i].exerciseId == currentId) {
          _queue[i].exerciseId = easier.id;
        }
      }
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppStrings.of(context).t(
            'Заменено на облегчённый вариант: ${easier.name}',
            'Switched to easier variation: ${easier.name}',
          ),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _finishLesson({required bool completedAll}) async {
    if (_isCompleted) return;
    _timer?.cancel();
    VoiceService.instance.stop();
    if (!kIsWeb) {
      try {
        WakelockPlus.disable();
      } catch (_) {}
    }

    final seconds = completedAll
        ? widget.lesson.estimatedSeconds
        : _elapsedSeconds;

    if (!completedAll && seconds < 10) {
      if (mounted) Navigator.pop(context, false);
      return;
    }

    playSound('finish');
    final notifier = ref.read(streakProvider.notifier);
    final result = await notifier.finishWorkout(
      seconds,
      AppStrings.of(context)
          .t('Урок: ${widget.lesson.title}', 'Lesson: ${widget.lesson.title}'),
      type: widget.lesson.workoutType,
      isLesson: true,
      skippedAnyStep: _skippedAnyStep,
    );
    notifier.markLessonCompleted(widget.lesson.id);
    AnalyticsService.logLessonCompleted(
      lessonId: widget.lesson.id,
      seconds: seconds,
      skippedAny: _skippedAnyStep,
    );

    final baseXp = 10 + (seconds ~/ 60) * 10;
    if (!mounted) return;
    setState(() {
      _isCompleted = true;
      _earnedXp = result.boostApplied ? baseXp * 2 : baseXp;
      _leveledUp = result.leveledUp;
    });
  }

  Future<bool> _confirmExit() async {
    if (_isCompleted) return true;
    final exit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        title: Text(
          AppStrings.of(context).t('Выйти из урока?', 'Exit lesson?'),
          style: TextStyle(color: Colors.white),
        ),
        content: Text(
          AppStrings.of(context).t(
            'Текущий прогресс урока не будет засчитан.',
            'Current lesson progress will not be saved.',
          ),
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              AppStrings.of(context).t(
                AppStrings.of(context).t('Продолжить', 'Continue'),
                'Continue',
              ),
              style: const TextStyle(color: Colors.grey),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              AppStrings.of(context).t('Выйти', 'Exit'),
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
    return exit ?? false;
  }

  String _formatTime(int s) =>
      '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    if (_isCompleted) {
      return _buildSummaryScreen();
    }

    final step = _currentStep;
    final exercise = _currentExercise;
    final isRest = step?.isRest ?? false;
    final easier = (!isRest && exercise != null)
        ? widget.catalog.regressionFor(exercise.id)
        : null;
    final progress = _queue.isEmpty ? 0.0 : (_idx + 1) / _queue.length;
    final accent = _isPaused
        ? Colors.amber
        : (_isPreparing
              ? Colors.orange
              : (isRest ? Colors.blueAccent : widget.primaryColor));

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmExit() && context.mounted) {
          Navigator.pop(context, false);
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF121212),
        appBar: AppBar(
          backgroundColor: const Color(0xFF1E1E1E),
          leading: IconButton(
            icon: const Icon(Icons.close, color: Colors.white),
            onPressed: () async {
              if (await _confirmExit() && context.mounted) {
                Navigator.pop(context, false);
              }
            },
          ),
          title: Column(
            children: [
              Text(
                widget.lesson.title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 6,
                  backgroundColor: Colors.grey[800],
                  valueColor: AlwaysStoppedAnimation<Color>(
                    widget.primaryColor,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Text(
                  '${step?.stepNumber ?? 1}/$_totalWorkSteps',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: accent, width: 1.5),
                          ),
                          child: Column(
                            children: [
                              Text(
                                _isPaused
                                    ? AppStrings.of(context)
                                          .t('ПАУЗА', 'PAUSED')
                                    : (_isPreparing
                                          ? AppStrings.of(context)
                                                .t('ПРИГОТОВЬТЕСЬ', 'GET READY')
                                          : (isRest
                                                ? AppStrings.of(context)
                                                      .t('ОТДЫХ', 'REST')
                                                : AppStrings.of(context)
                                                      .t('ВЫПОЛНЯЕМ', 'WORK'))),
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: accent,
                                  letterSpacing: 2,
                                ),
                              ),
                              const SizedBox(height: 16),
                              ExerciseVisual(
                                iconName: exercise?.iconName ?? 'fitness',
                                accentColor: accent,
                                isAnimating:
                                    !_isPaused && !_isPreparing && !isRest,
                              ),
                              const SizedBox(height: 16),
                              Text(
                                isRest
                                    ? (exercise != null
                                          ? AppStrings.of(context).t(
                                              'Далее: ${exercise.name}',
                                              'Next: ${exercise.name}',
                                            )
                                          : AppStrings.of(context).t(
                                              'Восстановите дыхание',
                                              'Catch your breath',
                                            ))
                                    : (exercise?.name ??
                                          AppStrings.of(context)
                                              .t('Упражнение', 'Exercise')),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                              if (exercise != null && !isRest) ...[
                                const SizedBox(height: 6),
                                Text(
                                  exercise.muscleGroup,
                                  style: const TextStyle(
                                    color: Colors.white60,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 20),
                              Text(
                                _isPreparing
                                    ? '$_prepareLeft'
                                    : _formatTime(_phaseTimeLeft),
                                style: const TextStyle(
                                  fontSize: 56,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                  letterSpacing: 2,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (exercise != null && exercise.tips.isNotEmpty)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1E1E1E),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: Colors.grey[850]!),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  AppStrings.of(context)
                                      .t('Техника выполнения:', 'Form tips:'),
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                for (final tip in exercise.tips)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '• ',
                                          style: TextStyle(
                                            color: widget.primaryColor,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Expanded(
                                          child: Text(
                                            tip,
                                            style: const TextStyle(
                                              color: Colors.white70,
                                              fontSize: 13,
                                              height: 1.4,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        if (easier != null) ...[
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _simplifyCurrentExercise,
                              icon: const Icon(Icons.auto_fix_high, size: 18),
                              label: Text(
                                AppStrings.of(context).t(
                                  'Слишком тяжело → упростить (${easier.name})',
                                  'Too hard → make it easier (${easier.name})',
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.lightBlueAccent,
                                side: const BorderSide(
                                  color: Colors.lightBlueAccent,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                  horizontal: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _togglePause,
                        icon: Icon(_isPaused ? Icons.play_arrow : Icons.pause),
                        label: Text(
                          _isPaused
                              ? AppStrings.of(context).t(
                                  AppStrings.of(context)
                                      .t('Продолжить', 'Continue'),
                                  'Resume',
                                )
                              : AppStrings.of(context).t('Пауза', 'Pause'),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.amberAccent,
                          side: const BorderSide(color: Colors.amberAccent),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _isPreparing
                            ? null
                            : () => _advanceStep(skipped: true),
                        icon: const Icon(Icons.skip_next),
                        label: Text(
                          AppStrings.of(context).t('Пропустить', 'Skip'),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: widget.primaryColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryScreen() {
    final state = ref.watch(streakProvider);

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(Icons.emoji_events, size: 84, color: Colors.amber),
              const SizedBox(height: 20),
              Text(
                AppStrings.of(context).t('Урок пройден!', 'Lesson complete!'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                widget.lesson.title,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 16),
              ),
              const SizedBox(height: 28),
              Row(
                children: [
                  Expanded(
                    child: _SummaryCard(
                      icon: Icons.star,
                      color: Colors.amberAccent,
                      value: '+$_earnedXp XP',
                      label: AppStrings.of(context).t('Опыт', 'XP'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _SummaryCard(
                      icon: Icons.local_fire_department,
                      color: Colors.orange,
                      value: AppStrings.of(
                        context,
                      ).t('${state.streakCount} дн.', '${state.streakCount} d'),
                      label: AppStrings.of(context).t('Стрик', 'Streak'),
                    ),
                  ),
                ],
              ),
              if (_leveledUp) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: widget.secondaryColor.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: widget.secondaryColor),
                  ),
                  child: Text(
                    AppStrings.of(context).t(
                      '🎉 Новый уровень: ${ref.read(streakProvider.notifier).level}!',
                      '🎉 New level: ${ref.read(streakProvider.notifier).level}!',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 36),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: widget.primaryColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  AppStrings.of(context).t('Продолжить', 'Continue'),
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String value;
  final String label;

  const _SummaryCard({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey[850]!),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 32),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            label,
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
