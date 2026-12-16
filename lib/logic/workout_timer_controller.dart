import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

/// Pure-Dart workout session timer and step-skipping tracker for anti-cheat
/// completion validation, using `package:clock` for deterministic testing.
class WorkoutTimerController extends ChangeNotifier {
  final int totalWorkSteps;

  bool _isRunning = false;
  bool _isPaused = false;
  int _accumulatedWorkMs = 0;
  DateTime? _segmentStart;

  int _completedWorkSteps = 0;
  int _skippedWorkSteps = 0;
  bool _skippedAnyStep = false;

  WorkoutTimerController({this.totalWorkSteps = 0})
      : assert(totalWorkSteps >= 0, 'totalWorkSteps must be non-negative');

  bool get isRunning => _isRunning;
  bool get isPaused => _isPaused;

  /// Accumulated work milliseconds flushed on [pause] and [finish].
  int get accumulatedWorkMs => _accumulatedWorkMs;

  /// Total elapsed active work seconds (including any currently active segment).
  int get elapsedSeconds {
    final runningMs = (_isRunning && !_isPaused && _segmentStart != null)
        ? clock.now().difference(_segmentStart!).inMilliseconds.clamp(0, 1 << 30)
        : 0;
    return (_accumulatedWorkMs + runningMs) ~/ 1000;
  }

  int get completedWorkSteps => _completedWorkSteps;
  int get skippedWorkSteps => _skippedWorkSteps;
  bool get skippedAnyStep => _skippedAnyStep;

  /// Starts tracking active workout time if not already running.
  void start() {
    if (_isRunning) return;
    _isRunning = true;
    _isPaused = false;
    _segmentStart = clock.now();
    notifyListeners();
  }

  /// Pauses active timing and flushes the current work segment into [accumulatedWorkMs].
  void pause() {
    if (!_isRunning || _isPaused) return;
    _flushActiveSegment();
    _isPaused = true;
    notifyListeners();
  }

  /// Resumes timing from a paused state.
  void resume() {
    if (!_isRunning || !_isPaused) return;
    _isPaused = false;
    _segmentStart = clock.now();
    notifyListeners();
  }

  /// Records a completed work step.
  void markWorkStepCompleted() {
    _completedWorkSteps++;
    notifyListeners();
  }

  /// Records a skipped work step and flags [skippedAnyStep].
  void markWorkStepSkipped() {
    _skippedAnyStep = true;
    _skippedWorkSteps++;
    notifyListeners();
  }

  /// Finalizes timing, flushes any active work segment, and returns [elapsedSeconds].
  int finish() {
    if (_isRunning) {
      if (!_isPaused) {
        _flushActiveSegment();
      }
      _segmentStart = null;
      _isRunning = false;
      _isPaused = false;
      notifyListeners();
    }
    return elapsedSeconds;
  }

  /// Stage 1 anti-cheat completion check:
  /// requires full completion, at most half of work steps skipped, and
  /// minimum active duration if any step was skipped.
  bool isValidCompletion({
    required bool completedAll,
    int minSecondsIfSkipped = 10,
  }) {
    return completedAll &&
        skippedWorkSteps * 2 <= totalWorkSteps &&
        (!skippedAnyStep || elapsedSeconds >= minSecondsIfSkipped);
  }

  void _flushActiveSegment() {
    if (_segmentStart == null) return;
    final deltaMs = clock.now().difference(_segmentStart!).inMilliseconds;
    if (deltaMs > 0) {
      _accumulatedWorkMs += deltaMs;
    }
    _segmentStart = null;
  }
}
