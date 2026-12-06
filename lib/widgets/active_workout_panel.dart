
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:vibration/vibration.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../models/custom_interval.dart';
import '../services/voice_service.dart';
import '../sound/sound_player.dart';

/// Изолированная панель активной тренировки с собственным таймером и паузой.
/// Вынесена из StreakHomeScreen, чтобы секундный тик не перерисовывал весь экран.
class ActiveWorkoutPanel extends StatefulWidget {
  final String workoutType;
  final String workoutMode;
  final List<IntervalPhase> phases;
  final Color primaryColor;
  final ValueChanged<int> onFinish;

  const ActiveWorkoutPanel({
    super.key,
    required this.workoutType,
    required this.workoutMode,
    required this.phases,
    required this.primaryColor,
    required this.onFinish,
  });

  @override
  State<ActiveWorkoutPanel> createState() => _ActiveWorkoutPanelState();
}

class _ActiveWorkoutPanelState extends State<ActiveWorkoutPanel> {
  Timer? _timer;
  bool _isPreparing = true;
  bool _isPaused = false;
  bool _finished = false;
  int _prepareCountdown = 5;

  // Учёт прошедшего времени с поддержкой паузы и блокировки экрана
  int _accumulatedMs = 0;
  DateTime? _segmentStart;

  // Состояние интервального режима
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

  int get _currentElapsedSeconds {
    final runningMs = (!_isPaused && _segmentStart != null)
        ? DateTime.now().difference(_segmentStart!).inMilliseconds
        : 0;
    return (_accumulatedMs + runningMs) ~/ 1000;
  }

  String? get _nextExerciseLabel {
    for (var i = _phaseIdx + 1; i < widget.phases.length; i++) {
      if (!widget.phases[i].isRest) return widget.phases[i].label;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _initWorkout();
  }

  void _initWorkout() {
    playSound('countdown');

    if (_isIntervalMode && widget.phases.isNotEmpty) {
      _totalRounds = widget.phases.last.round;
      _scheduledSeconds = widget.phases.fold(0, (sum, p) => sum + p.seconds);
      _phaseIdx = 0;
      _applyPhase();
      _phaseTimeLeft = widget.phases.first.seconds;
    }

    try {
      WakelockPlus.enable();
    } catch (e) {
      debugPrint('wakelock enable error: $e');
    }

    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  @override
  void dispose() {
    _timer?.cancel();
    VoiceService.instance.stop();
    try {
      WakelockPlus.disable();
    } catch (_) {}
    super.dispose();
  }

  void _applyPhase() {
    if (widget.phases.isEmpty) return;
    final p = widget.phases[_phaseIdx];
    _isResting = p.isRest;
    _currentRound = p.round;
    _phaseLabel = p.label;
  }

  void _speakAfterBeep(String text) {
    Future.delayed(const Duration(milliseconds: 700), () {
      if (!mounted || _finished || _isPaused) return;
      VoiceService.instance.speak(text);
    });
  }

  void _speakCurrentPhase() {
    if (widget.phases.isEmpty) return;
    final p = widget.phases[_phaseIdx];
    if (p.isRest) {
      final next = _nextExerciseLabel;
      _speakAfterBeep(
        next != null && next.isNotEmpty ? 'Отдых. Далее: $next' : 'Отдых',
      );
    } else {
      _speakAfterBeep(p.label.isNotEmpty ? p.label : 'Раунд ${p.round}');
    }
  }

  Future<void> _signalPhaseChange() async {
    playSound('beep');
    if (!kIsWeb) {
      try {
        final hasVibrator = await Vibration.hasVibrator();
        if (hasVibrator == true) {
          Vibration.vibrate(pattern: [0, 500, 200, 500]);
        }
      } catch (_) {}
    }
  }

  bool _advanceIntervalPhases() {
    final now = DateTime.now();
    var changed = false;

    while (_phaseEndTime != null && !now.isBefore(_phaseEndTime!)) {
      changed = true;
      if (_phaseIdx >= widget.phases.length - 1) {
        _phaseEndTime = null;
        _phaseTimeLeft = 0;
        _signalPhaseChange();
        _speakAfterBeep('Тренировка завершена');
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
      _phaseTimeLeft = (msLeft / 1000).ceil().clamp(0, 3600);
    }
    return false;
  }

  void _onTick() {
    if (!mounted || _isPaused || _finished) return;

    if (_isPreparing) {
      setState(() {
        _prepareCountdown--;
        if (_prepareCountdown <= 0) {
          _isPreparing = false;
          final now = DateTime.now();
          _segmentStart = now;
          if (_isIntervalMode && widget.phases.isNotEmpty) {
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

  void _togglePause() {
    if (_finished) return;
    setState(() {
      if (!_isPaused) {
        _isPaused = true;
        VoiceService.instance.stop();
        if (!_isPreparing) {
          if (_segmentStart != null) {
            _accumulatedMs += DateTime.now()
                .difference(_segmentStart!)
                .inMilliseconds;
            _segmentStart = null;
          }
          if (_isIntervalMode && _phaseEndTime != null) {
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
          if (_isIntervalMode) {
            _phaseEndTime = now.add(Duration(milliseconds: _pausedPhaseMsLeft));
          }
        }
      }
    });
  }

  void _complete(int seconds) {
    if (_finished) return;
    _finished = true;
    _timer?.cancel();
    VoiceService.instance.stop();
    try {
      WakelockPlus.disable();
    } catch (_) {}
    playSound('finish');
    widget.onFinish(seconds);
  }

  String _formatTime(int seconds) =>
      '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final accentColor = _isPaused
        ? Colors.amber
        : (_isPreparing
              ? Colors.orange
              : (_isIntervalMode && _isResting
                    ? Colors.blueAccent
                    : widget.primaryColor));

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.2),
            border: Border.all(color: accentColor),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              if (_isPaused)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text(
                    'ПАУЗА',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.amber,
                      letterSpacing: 2,
                    ),
                  ),
                ),
              if (_isPreparing) ...[
                const Text(
                  'ПРИГОТОВЬТЕСЬ',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.orange,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '$_prepareCountdown',
                  style: const TextStyle(
                    fontSize: 64,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ] else ...[
                if (_isIntervalMode) ...[
                  Text(
                    _isResting ? 'ОТДЫХ' : 'РАБОТА',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: _isResting
                          ? Colors.blueAccent
                          : widget.primaryColor,
                      letterSpacing: 2,
                    ),
                  ),
                  if (_phaseLabel.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        _phaseLabel,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  Text(
                    'Раунд $_currentRound из $_totalRounds',
                    style: const TextStyle(fontSize: 12, color: Colors.white54),
                  ),
                  if (_isResting &&
                      _nextExerciseLabel != null &&
                      _nextExerciseLabel!.isNotEmpty)
                    Text(
                      'Далее: $_nextExerciseLabel',
                      style: const TextStyle(
                        fontSize: 13,
                        color: Colors.white70,
                      ),
                    ),
                  const SizedBox(height: 8),
                ],
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.timer, color: accentColor, size: 32),
                    const SizedBox(width: 12),
                    Text(
                      _isIntervalMode
                          ? _formatTime(_phaseTimeLeft)
                          : _formatTime(_currentElapsedSeconds),
                      style: const TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: 2,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          _isPaused
              ? '⏸️ Тренировка «${widget.workoutType}» на паузе'
              : '⚡ Идёт тренировка «${widget.workoutType}»...',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            color: accentColor,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _togglePause,
                icon: Icon(_isPaused ? Icons.play_arrow : Icons.pause),
                label: Text(_isPaused ? 'Продолжить' : 'Пауза'),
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
                onPressed: () => _complete(_currentElapsedSeconds),
                icon: const Icon(Icons.stop),
                label: const Text('Завершить'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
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
    );
  }
}
