import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vibration/vibration.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../l10n/app_strings.dart';
import '../models/course.dart';
import '../models/exercise.dart';
import '../models/workout_lesson.dart';
import '../providers/streak_provider.dart';
import '../services/analytics_service.dart';
import '../services/voice_service.dart';
import '../services/workout_music_service.dart';
import '../sound/sound_player.dart';
import '../theme/app_theme.dart';
import '../widgets/chest_opening_dialog.dart';
import '../widgets/exercise_visual.dart';
import 'quests_screen.dart';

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

/// Полноэкранный плеер урока в режиме максимального фокуса:
/// верхний прогресс раундов, крупное кольцо таймера, 2 большие плоские кнопки.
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
    this.prepareSeconds = 5,
  });

  @override
  ConsumerState<WorkoutPlayerScreen> createState() =>
      _WorkoutPlayerScreenState();
}

class _WorkoutPlayerScreenState extends ConsumerState<WorkoutPlayerScreen>
    with SingleTickerProviderStateMixin {
  late List<_PlayerStep> _queue;
  int _idx = 0;
  int _totalWorkSteps = 1;

  Timer? _timer;
  late final AnimationController _ringController;
  bool _isPreparing = true;
  bool _isPaused = false;
  bool _isCompleted = false;
  bool _isMuted = false;
  int _prepareLeft = 5;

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
    _ringController = AnimationController(vsync: this, value: 1.0);
    _prepareLeft = widget.prepareSeconds;
    _isPreparing = _prepareLeft > 0;
    _buildQueue();
    _startPlayer();
    AnalyticsService.logLessonStarted(lessonId: widget.lesson.id);
    WorkoutMusicService.instance.start(
      WorkoutMusicMode.fromWorkout(workoutType: widget.lesson.workoutType),
    );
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
      _startRingAnimation(Duration(seconds: _queue.first.seconds));
      _speakCurrentStep();
    } else {
      if (_isPreparing) {
        _startRingAnimation(Duration(seconds: widget.prepareSeconds));
      }
      if (!_isMuted) {
        playSound('countdown');
      }
    }

    _timer = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => _onTick(),
    );
  }

  void _startRingAnimation(Duration duration) {
    _ringController.stop();
    if (duration.inMilliseconds <= 0) {
      _ringController.value = 0.0;
      return;
    }
    _ringController.duration = duration;
    _ringController.reverse(from: 1.0);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ringController.dispose();
    VoiceService.instance.stop();
    WorkoutMusicService.instance.stop();
    if (!kIsWeb) {
      try {
        WakelockPlus.disable();
      } catch (_) {}
    }
    super.dispose();
  }

  _PlayerStep? get _currentStep =>
      (_idx >= 0 && _idx < _queue.length) ? _queue[_idx] : null;

  _PlayerStep? get _nextStep =>
      (_idx + 1 < _queue.length) ? _queue[_idx + 1] : null;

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


  void _toggleMute() {
    setState(() => _isMuted = !_isMuted);
    if (_isMuted) {
      VoiceService.instance.stop();
      WorkoutMusicService.instance.pause();
    } else if (!_isPaused) {
      WorkoutMusicService.instance.resume();
    }
  }

  void _showAudioSheet() {
    final s = AppStrings.of(context);
    final c = context.appColors;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      builder: (sheetCtx) => Consumer(
        builder: (_, sheetRef, _) {
          final musicOn = sheetRef.watch(musicEnabledProvider);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.t('Звук тренировки', 'Workout audio'),
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      s.t('Фоновая музыка', 'Background music'),
                      style: TextStyle(color: c.textPrimary),
                    ),
                    value: musicOn,
                    onChanged: (v) => sheetRef
                        .read(musicEnabledProvider.notifier)
                        .setEnabled(v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      s.t('Сигналы и голос', 'Cues & voice'),
                      style: TextStyle(color: c.textPrimary),
                    ),
                    value: !_isMuted,
                    onChanged: (v) {
                      setState(() => _isMuted = !v);
                      if (_isMuted) VoiceService.instance.stop();
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _speakCurrentStep() {
    if (_isMuted) return;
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
      if (!mounted || _isCompleted || _isPaused || _isMuted) return;
      WorkoutMusicService.instance.duck();
      VoiceService.instance.speak(text);
    });
  }

  Future<void> _signalTransition() async {
    if (!_isMuted) {
      playSound('beep');
    }
    if (!kIsWeb) {
      try {
        final hasVib = await Vibration.hasVibrator();
        if (hasVib == true) {
          Vibration.vibrate(pattern: [0, 220, 120, 220]);
        }
      } catch (_) {}
    }
  }

  int _prepareTicks = 0;

  void _onTick() {
    if (!mounted || _isPaused || _isCompleted) return;

    if (_isPreparing) {
      _prepareTicks++;
      if (_prepareTicks < 4) return;
      _prepareTicks = 0;
      setState(() {
        _prepareLeft--;
        if (_prepareLeft <= 0) {
          _isPreparing = false;
          final now = DateTime.now();
          _segmentStart = now;
          if (_queue.isNotEmpty) {
            _phaseEndTime = now.add(Duration(seconds: _queue.first.seconds));
            _phaseTimeLeft = _queue.first.seconds;
            _startRingAnimation(Duration(seconds: _queue.first.seconds));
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
      final nextSec = (msLeft / 1000).ceil().clamp(0, 3600);
      if (nextSec != _phaseTimeLeft) {
        setState(() => _phaseTimeLeft = nextSec);
      }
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
    _startRingAnimation(Duration(seconds: _queue[_idx].seconds));
    WorkoutMusicService.instance.setRestPhase(_queue[_idx].isRest);
    _signalTransition();
    _speakCurrentStep();
  }

  void _togglePause() {
    if (_isCompleted) return;
    setState(() {
      if (!_isPaused) {
        _isPaused = true;
        _ringController.stop();
        VoiceService.instance.stop();
        WorkoutMusicService.instance.pause();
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
        if (!_isMuted) WorkoutMusicService.instance.resume();
        if (!_isPreparing) {
          final now = DateTime.now();
          _segmentStart = now;
          _phaseEndTime = now.add(Duration(milliseconds: _pausedPhaseMsLeft));
          _ringController.animateTo(
            0.0,
            duration: Duration(milliseconds: _pausedPhaseMsLeft),
          );
        } else {
          _ringController.reverse();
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

  void _showTipsSheet(Exercise exercise) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: c.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                exercise.name,
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                s.t('Техника выполнения', 'Form tips'),
                style: TextStyle(color: c.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 16),
              for (final tip in exercise.tips)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        margin: const EdgeInsets.only(top: 7, right: 10),
                        decoration: BoxDecoration(
                          color: c.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          tip,
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 14,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _finishLesson({required bool completedAll}) async {
    if (_isCompleted) return;
    _timer?.cancel();
    _ringController.stop();
    VoiceService.instance.stop();
    WorkoutMusicService.instance.stop();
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

    if (!_isMuted) {
      playSound('finish');
    }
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
    await _openPendingChests();
    if (mounted &&
        ref.read(streakProvider).dailyQuests.any((q) => !q.isCompleted)) {
      await showDailyQuestsSheet(context);
    }
  }

  Future<void> _openPendingChests() async {
    final pending = ref
        .read(streakProvider)
        .dailyQuests
        .where(
          (q) => q.isCompleted && !q.isRewardClaimed && q.chestRarity != null,
        )
        .toList();
    for (final quest in pending) {
      if (!mounted) break;
      final chestResult = await ref
          .read(streakProvider.notifier)
          .openChest(quest);
      if (chestResult.gems == 0 || !mounted) continue;
      if (!_isMuted) playSound('achievement');
      await showChestOpeningDialog(
        context,
        rarity: quest.chestRarity!,
        gems: chestResult.gems,
        xpReward: quest.xpReward,
      );
    }
  }

  Future<bool> _confirmExit() async {
    if (_isCompleted) return true;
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
          s.t('Выйти из урока?', 'Exit lesson?'),
          style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700),
        ),
        content: Text(
          s.t(
            'Текущий прогресс урока не будет засчитан.',
            'Current lesson progress will not be saved.',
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

  String _formatTime(int s) =>
      '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    if (_isCompleted) {
      return _buildSummaryScreen();
    }

    final s = AppStrings.of(context);
    final c = context.appColors;
    final step = _currentStep;
    final nextStep = _nextStep;
    final exercise = _currentExercise;
    final isRest = step?.isRest ?? false;
    final easier = (!isRest && exercise != null)
        ? widget.catalog.regressionFor(exercise.id)
        : null;

    final accent = _isPaused
        ? c.warning
        : (_isPreparing ? c.warning : (isRest ? c.success : c.primary));

    final phaseLabel = _isPaused
        ? s.t('ПАУЗА', 'PAUSED')
        : (_isPreparing
              ? s.t('ПРИГОТОВЬТЕСЬ', 'GET READY')
              : (isRest ? s.t('ОТДЫХ', 'REST') : s.t('РАБОТА', 'WORK')));

    final mainTitle = isRest
        ? s.t('Восстановите дыхание', 'Catch your breath')
        : (exercise?.name ?? s.t('Упражнение', 'Exercise'));

    String? nextLabel;
    if (isRest && exercise != null) {
      nextLabel = s.t('Далее: ${exercise.name}', 'Next: ${exercise.name}');
    } else if (!isRest && nextStep != null) {
      if (nextStep.isRest) {
        nextLabel = s.t(
          'Далее: Отдых ${nextStep.seconds}с',
          'Next: Rest ${nextStep.seconds}s',
        );
      } else {
        final nextEx = widget.catalog.exerciseById(nextStep.exerciseId);
        if (nextEx != null) {
          nextLabel = s.t('Далее: ${nextEx.name}', 'Next: ${nextEx.name}');
        }
      }
    }

    final currentRound = step?.stepNumber ?? 1;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmExit() && context.mounted) {
          Navigator.pop(context, false);
        }
      },
      child: Scaffold(
        backgroundColor: c.bg,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              children: [
                // Верхняя панель: закрыть · сегменты раундов · звук
                Row(
                  children: [
                    IconButton(
                      onPressed: () async {
                        if (await _confirmExit() && context.mounted) {
                          Navigator.pop(context, false);
                        }
                      },
                      icon: Icon(Icons.close_rounded, color: c.textSecondary),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            s.t(
                              'РАУНД $currentRound ИЗ $_totalWorkSteps',
                              'ROUND $currentRound OF $_totalWorkSteps',
                            ),
                            style: TextStyle(
                              color: c.textSecondary,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.0,
                            ),
                          ),
                          const SizedBox(height: 8),
                          _SegmentedRoundBar(
                            total: _totalWorkSteps,
                            current: currentRound,
                            activeColor: c.primary,
                            inactiveColor: c.surfaceElevated,
                          ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onLongPress: _showAudioSheet,
                      child: IconButton(
                        onPressed: _toggleMute,
                        icon: Icon(
                          _isMuted
                              ? Icons.volume_off_rounded
                              : Icons.volume_up_rounded,
                          color: _isMuted ? c.textMuted : c.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),

                const Spacer(),

                // Векторная анимация упражнения (наглядность для новичка)
                if (exercise != null) ...[
                  ExerciseVisual(
                    exerciseId: exercise.id,
                    accentColor: accent,
                    isAnimating: !_isPaused && !_isPreparing && !isRest,
                  ),
                ],

                // Центральное кольцо прогресса и таймер
                SizedBox(
                  width: 196,
                  height: 196,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      RepaintBoundary(
                        child: AnimatedBuilder(
                          animation: _ringController,
                          builder: (_, _) => CustomPaint(
                            size: const Size(196, 196),
                            painter: _TimerRingPainter(
                              progress: _ringController.value,
                              activeColor: accent,
                              trackColor: c.surfaceElevated,
                              strokeWidth: 10,
                            ),
                          ),
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _isPreparing
                                ? '00:0$_prepareLeft'
                                : _formatTime(_phaseTimeLeft),
                            style: TextStyle(
                              fontSize: 44,
                              fontWeight: FontWeight.w700,
                              color: c.textPrimary,
                              letterSpacing: -1.5,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            phaseLabel,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: accent,
                              letterSpacing: 2.0,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // Название упражнения и следующий шаг
                Text(
                  mainTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                    letterSpacing: -0.3,
                  ),
                ),
                if (!isRest &&
                    exercise != null &&
                    exercise.tips.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    exercise.tips.first,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: c.textSecondary,
                      height: 1.35,
                    ),
                  ),
                ],
                if (nextLabel != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    nextLabel,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: c.textSecondary),
                  ),
                ],

                // Компактные чипы: техника и упрощение
                if ((exercise != null && exercise.tips.isNotEmpty) ||
                    easier != null) ...[
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      if (exercise != null && exercise.tips.isNotEmpty)
                        _FocusActionChip(
                          icon: Icons.info_outline_rounded,
                          label: s.t('Техника', 'Form tips'),
                          onTap: () => _showTipsSheet(exercise),
                        ),
                      if (easier != null)
                        _FocusActionChip(
                          icon: Icons.auto_fix_high_rounded,
                          label: s.t('Упростить', 'Make easier'),
                          onTap: _simplifyCurrentExercise,
                        ),
                    ],
                  ),
                ],

                const Spacer(),

                // 2 крупные плоские кнопки снизу
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _togglePause,
                        icon: Icon(
                          _isPaused
                              ? Icons.play_arrow_rounded
                              : Icons.pause_rounded,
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
                        onPressed: _isPreparing
                            ? null
                            : () => _advanceStep(skipped: true),
                        icon: const Icon(Icons.skip_next_rounded, size: 22),
                        label: Text(s.t('Далее', 'Next')),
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
    final s = AppStrings.of(context);
    final c = context.appColors;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Center(
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: c.success,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    color: Colors.white,
                    size: 38,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                s.t('Тренировка завершена', 'Workout Complete'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${widget.lesson.title} · ${widget.lesson.estimatedMinutes} ${s.t('мин', 'min')}',
                textAlign: TextAlign.center,
                style: TextStyle(color: c.textSecondary, fontSize: 14),
              ),
              const SizedBox(height: 28),
              Row(
                children: [
                  Expanded(
                    child: _SummaryStatCard(
                      icon: Icons.bolt_rounded,
                      color: c.warning,
                      value: '+$_earnedXp XP',
                      label: s.t('Опыт', 'Experience Points'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _SummaryStatCard(
                      icon: Icons.local_fire_department_rounded,
                      color: c.primary,
                      value: s.t(
                        '${state.streakCount} дн.',
                        '${state.streakCount} Days',
                      ),
                      label: s.t('Стрик', 'Current Streak'),
                    ),
                  ),
                ],
              ),
              if (_leveledUp) ...[
                const SizedBox(height: 12),
                AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  borderColor: c.success,
                  backgroundColor: c.success.withValues(alpha: 0.1),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.trending_up_rounded, color: c.success),
                      const SizedBox(width: 8),
                      Text(
                        s.t(
                          'Новый уровень: ${ref.read(streakProvider.notifier).level}',
                          'Level Up: ${ref.read(streakProvider.notifier).level}',
                        ),
                        style: TextStyle(
                          color: c.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const Spacer(),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(s.t('Готово', 'Done')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SegmentedRoundBar extends StatelessWidget {
  final int total;
  final int current;
  final Color activeColor;
  final Color inactiveColor;

  const _SegmentedRoundBar({
    required this.total,
    required this.current,
    required this.activeColor,
    required this.inactiveColor,
  });

  @override
  Widget build(BuildContext context) {
    final segments = total.clamp(1, 16);
    return Row(
      children: [
        for (var i = 0; i < segments; i++) ...[
          Expanded(
            child: Container(
              height: 4,
              decoration: BoxDecoration(
                color: i < current ? activeColor : inactiveColor,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          if (i < segments - 1) const SizedBox(width: 4),
        ],
      ],
    );
  }
}

class _TimerRingPainter extends CustomPainter {
  final double progress;
  final Color activeColor;
  final Color trackColor;
  final double strokeWidth;

  _TimerRingPainter({
    required this.progress,
    required this.activeColor,
    required this.trackColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    final activePaint = Paint()
      ..color = activeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress.clamp(0.0, 1.0),
      false,
      activePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _TimerRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.trackColor != trackColor;
  }
}

class _FocusActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _FocusActionChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.badge),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppRadius.badge),
          border: Border.all(color: c.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: c.textSecondary),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryStatCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String value;
  final String label;

  const _SummaryStatCard({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      child: Column(
        children: [
          Icon(icon, color: color, size: 26),
          const SizedBox(height: 10),
          Text(
            value,
            style: TextStyle(
              color: c.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(color: c.textSecondary, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
