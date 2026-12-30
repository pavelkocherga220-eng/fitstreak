import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:vibration/vibration.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../l10n/app_strings.dart';
import '../logic/workout_timer_controller.dart';
import '../models/custom_interval.dart';
import '../services/error_reporter.dart';
import '../services/voice_service.dart';
import '../services/workout_music_service.dart';
import '../sound/sound_player.dart';
import '../theme/app_theme.dart';

/// Изолированная панель активной тренировки с собственным таймером и паузой.
class ActiveWorkoutPanel extends StatefulWidget {
  final String workoutType;
  final String workoutMode;
  final List<IntervalPhase> phases;
  final Color primaryColor;
  final ValueChanged<int> onFinish;
  final VoidCallback? onCancel;
  final ValueNotifier<int>? pauseSignal;

  const ActiveWorkoutPanel({
    super.key,
    required this.workoutType,
    required this.workoutMode,
    required this.phases,
    required this.primaryColor,
    required this.onFinish,
    this.onCancel,
    this.pauseSignal,
  });

  @override
  State<ActiveWorkoutPanel> createState() => _ActiveWorkoutPanelState();
}

class _ActiveWorkoutPanelState extends State<ActiveWorkoutPanel> {
  final WorkoutTimerController _timerController = WorkoutTimerController();
  Timer? _timer;
  bool _isPreparing = true;
  bool _isPaused = false;
  bool _finished = false;
  int _prepareCountdown = 5;

  DateTime? _phaseEndTime;
  int _pausedPhaseMsLeft = 0;
  int _phaseIdx = 0;
  int _phaseTimeLeft = 0;
  bool _isResting = false;
  int _currentRound = 1;
  int _totalRounds = 1;
  int _scheduledSeconds = 0;
  String _phaseLabel = '';

  bool get _isIntervalMode => widget.workoutMode != 'Классический';

  int get _currentElapsedSeconds => _timerController.elapsedSeconds;

  String? get _nextExerciseLabel {
    for (var i = _phaseIdx + 1; i < widget.phases.length; i++) {
      if (!widget.phases[i].isRest) return widget.phases[i].label;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    unawaited(preloadSounds());
    widget.pauseSignal?.addListener(_onExternalPauseSignal);
    _initWorkout();
  }

  @override
  void didUpdateWidget(covariant ActiveWorkoutPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pauseSignal != widget.pauseSignal) {
      oldWidget.pauseSignal?.removeListener(_onExternalPauseSignal);
      widget.pauseSignal?.addListener(_onExternalPauseSignal);
    }
  }

  void _onExternalPauseSignal() {
    if (!mounted || _finished || _isPaused) return;
    _pause();
    final s = AppStrings.of(context);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          s.t('Тренировка поставлена на паузу', 'Workout paused'),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _initWorkout() {
    playSound('countdown');
    WorkoutMusicService.instance.start(
      WorkoutMusicMode.fromWorkout(
        workoutMode: widget.workoutMode,
        workoutType: widget.workoutType,
      ),
    );

    if (_isIntervalMode && widget.phases.isNotEmpty) {
      _totalRounds = widget.phases.last.round;
      _scheduledSeconds = widget.phases.fold(0, (sum, p) => sum + p.seconds);
      _phaseIdx = 0;
      _applyPhase();
      _phaseTimeLeft = widget.phases.first.seconds;
    }

    try {
      WakelockPlus.enable();
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'ActiveWorkoutPanel.wakelockEnable',
      );
    }

    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  @override
  void dispose() {
    widget.pauseSignal?.removeListener(_onExternalPauseSignal);
    _timer?.cancel();
    _timerController.dispose();
    if (!_finished) {
      VoiceService.instance.stop();
    }
    WorkoutMusicService.instance.stop();
    try {
      WakelockPlus.disable();
    } catch (_) {}
    super.dispose();
  }

  void _applyPhase() {
    if (widget.phases.isEmpty) return;
    final p = widget.phases[_phaseIdx];
    _isResting = p.isRest;
    WorkoutMusicService.instance.setRestPhase(p.isRest);
    _currentRound = p.round;
    _phaseLabel = p.label;
  }

  void _speakAfterBeep(String text, {bool allowAfterComplete = false}) {
    Future.delayed(const Duration(milliseconds: 700), () {
      if (allowAfterComplete) {
        if (!_isPaused) {
          VoiceService.instance.speak(text);
        }
        return;
      }
      if (!mounted || _finished || _isPaused) return;
      WorkoutMusicService.instance.duck();
      VoiceService.instance.speak(text);
    });
  }

  void _speakCurrentPhase() {
    if (!mounted || widget.phases.isEmpty) return;
    final s = AppStrings.of(context);
    final p = widget.phases[_phaseIdx];
    if (p.isRest) {
      final next = _nextExerciseLabel;
      _speakAfterBeep(
        next != null && next.isNotEmpty
            ? s.t('Отдых. Далее: $next', 'Rest. Next: $next')
            : s.t('Отдых', 'Rest'),
      );
    } else {
      _speakAfterBeep(
        p.label.isNotEmpty
            ? p.label
            : s.t('Раунд ${p.round}', 'Round ${p.round}'),
      );
    }
  }

  Future<void> _signalPhaseChange() async {
    playSound('beep');
    if (!kIsWeb) {
      try {
        final hasVibrator = await Vibration.hasVibrator();
        if (hasVibrator == true) {
          Vibration.vibrate(pattern: [0, 300, 150, 300]);
        }
      } catch (_) {}
    }
  }

  bool _advanceIntervalPhases() {
    final now = clock.now();
    var changed = false;

    while (_phaseEndTime != null && !now.isBefore(_phaseEndTime!)) {
      changed = true;
      if (_phaseIdx >= widget.phases.length - 1) {
        _phaseEndTime = null;
        _phaseTimeLeft = 0;
        _signalPhaseChange();
        if (mounted) {
          _speakAfterBeep(
            AppStrings.of(context)
                .t('Тренировка завершена', 'Workout complete'),
            allowAfterComplete: true,
          );
        }
        return true;
      }
      _phaseIdx++;
      _applyPhase();
      _phaseEndTime = _phaseEndTime!.add(
        Duration(seconds: widget.phases[_phaseIdx].seconds),
      );
    }

    if (changed) {
      _signalPhaseChange();
      _speakCurrentPhase();
    }

    if (_phaseEndTime != null) {
      final msLeft = _phaseEndTime!.difference(now).inMilliseconds;
      final nextSec = (msLeft / 1000).ceil().clamp(0, 3600);
      if (nextSec != _phaseTimeLeft && nextSec >= 1 && nextSec <= 3) {
        HapticFeedback.lightImpact();
      }
      _phaseTimeLeft = nextSec;
    }
    return false;
  }

  void _onTick() {
    if (!mounted || _isPaused || _finished) return;

    if (_isPreparing) {
      setState(() {
        _prepareCountdown--;
        if (_prepareCountdown >= 1 && _prepareCountdown <= 3) {
          HapticFeedback.lightImpact();
        }
        if (_prepareCountdown <= 0) {
          HapticFeedback.mediumImpact();
          _isPreparing = false;
          _timerController.start();
          if (_isIntervalMode && widget.phases.isNotEmpty) {
            final now = clock.now();
            final firstSec = widget.phases.first.seconds;
            _phaseEndTime = now.add(Duration(seconds: firstSec));
            _phaseTimeLeft = firstSec;
            _speakCurrentPhase();
          }
        }
      });
      return;
    }

    var completedAllPhases = false;
    setState(() {
      if (_isIntervalMode) {
        completedAllPhases = _advanceIntervalPhases();
      }
    });

    if (completedAllPhases) {
      _complete(_scheduledSeconds);
    }
  }

  void _pause() {
    if (_finished || _isPaused) return;
    setState(() {
      _isPaused = true;
      VoiceService.instance.stop();
      WorkoutMusicService.instance.pause();
      if (!_isPreparing) {
        _timerController.pause();
        if (_isIntervalMode && _phaseEndTime != null) {
          _pausedPhaseMsLeft = _phaseEndTime!
              .difference(clock.now())
              .inMilliseconds
              .clamp(0, 3600000);
          _phaseEndTime = null;
        }
      }
    });
  }

  void _resume() {
    if (_finished || !_isPaused) return;
    setState(() {
      _isPaused = false;
      WorkoutMusicService.instance.resume();
      if (!_isPreparing) {
        if (_timerController.isRunning) {
          _timerController.resume();
        } else {
          _timerController.start();
        }
        if (_isIntervalMode) {
          _phaseEndTime = clock.now().add(
            Duration(milliseconds: _pausedPhaseMsLeft),
          );
        }
      }
    });
  }

  void _togglePause() {
    if (_finished) return;
    HapticFeedback.selectionClick();
    if (!_isPaused) {
      _pause();
    } else {
      _resume();
    }
  }

  Future<bool> _confirmExit() async {
    if (_finished) return true;
    final s = AppStrings.of(context);
    final c = context.appColors;
    final exit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(color: c.border),
        ),
        title: Text(
          s.t('Выйти из тренировки?', 'Exit workout?'),
          style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700),
        ),
        content: Text(
          s.t(
            'Текущая тренировка не будет сохранена.',
            'Current workout will not be saved.',
          ),
          style: TextStyle(color: c.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.t('Продолжить', 'Continue')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: c.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.t('Выйти', 'Exit')),
          ),
        ],
      ),
    );
    return exit ?? false;
  }

  void _cancel() {
    if (_finished) return;
    _finished = true;
    _timer?.cancel();
    _timerController.finish();
    VoiceService.instance.stop();
    WorkoutMusicService.instance.stop();
    try {
      WakelockPlus.disable();
    } catch (_) {}
    widget.onCancel?.call();
  }

  void _complete(int seconds) {
    if (_finished) return;
    _finished = true;
    _timer?.cancel();
    final trackedSeconds = _timerController.finish();
    final finalSeconds = _isIntervalMode ? seconds : trackedSeconds;
    WorkoutMusicService.instance.stop();
    try {
      WakelockPlus.disable();
    } catch (_) {}
    HapticFeedback.heavyImpact();
    playSound('finish');
    widget.onFinish(finalSeconds);
  }

  String _formatTime(int seconds) =>
      '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;

    final accentColor = _isPaused
        ? c.warning
        : (_isPreparing
              ? c.warning
              : (_isIntervalMode && _isResting ? c.success : c.primary));

    final statusLabel = _isPaused
        ? s.t('ПАУЗА', 'PAUSED')
        : (_isPreparing
              ? s.t('ПРИГОТОВЬТЕСЬ', 'GET READY')
              : (_isIntervalMode
                    ? (_isResting
                          ? s.t('ОТДЫХ', 'REST')
                          : s.t('РАБОТА', 'WORK'))
                    : s.t('АКТИВНАЯ ТРЕНИРОВКА', 'ACTIVE WORKOUT')));

    return PopScope(
      canPop: _finished,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await _confirmExit() && mounted) {
          if (widget.onCancel != null) {
            _cancel();
          } else if (navigator.canPop()) {
            navigator.pop();
          }
        }
      },
      child: Column(
        children: [
        Container(
          width: 248,
          height: 248,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: c.surface,
            border: Border.all(color: accentColor, width: 6),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _isPreparing
                        ? '00:0$_prepareCountdown'
                        : (_isIntervalMode
                              ? _formatTime(_phaseTimeLeft)
                              : _formatTime(_currentElapsedSeconds)),
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 52,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                      letterSpacing: -1.5,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    statusLabel,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: accentColor,
                      letterSpacing: 1.6,
                    ),
                  ),
                ),
                if (!_isPreparing && _isIntervalMode) ...[
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      s.t(
                        'Раунд $_currentRound из $_totalRounds',
                        'Round $_currentRound of $_totalRounds',
                      ),
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(fontSize: 12, color: c.textSecondary),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        if (!_isPreparing && _isIntervalMode && _phaseLabel.isNotEmpty)
          Text(
            _phaseLabel,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
            ),
          )
        else
          Text(
            s.workoutType(widget.workoutType),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: c.textPrimary,
            ),
          ),
        if (!_isPreparing &&
            _isIntervalMode &&
            _isResting &&
            _nextExerciseLabel != null &&
            _nextExerciseLabel!.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            s.t('Далее: $_nextExerciseLabel', 'Next: $_nextExerciseLabel'),
            style: TextStyle(fontSize: 13, color: c.textSecondary),
          ),
        ],
        const SizedBox(height: 28),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _togglePause,
                icon: Icon(
                  _isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                  size: 22,
                ),
                label: Text(
                  _isPaused
                      ? s.t('Продолжить', 'Resume')
                      : s.t('Пауза', 'Pause'),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () => _complete(_currentElapsedSeconds),
                style: ElevatedButton.styleFrom(backgroundColor: c.danger),
                icon: const Icon(Icons.stop_rounded, size: 22),
                label: Text(s.t('Завершить', 'Finish')),
              ),
            ),
          ],
        ),
      ],
    ),
    );
  }
}
