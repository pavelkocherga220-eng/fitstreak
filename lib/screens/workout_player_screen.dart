import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vibration/vibration.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../l10n/app_strings.dart';
import '../logic/mascot_phrases.dart';
import '../models/course.dart';
import '../models/course_chest.dart';
import '../models/exercise.dart';
import '../models/workout_lesson.dart';
import '../providers/streak_provider.dart';
import '../services/analytics_service.dart';
import '../services/paywall_navigator.dart';
import '../services/subscription_service.dart';
import '../services/voice_service.dart';
import '../services/workout_music_service.dart';
import '../sound/sound_player.dart';
import '../theme/app_theme.dart';
import '../widgets/muscle_map_widget.dart';
import '../widgets/chest_opening_dialog.dart';
import '../widgets/exercise_visual.dart';
import '../widgets/victory_ritual_overlay.dart';
import '../widgets/victory_story_card.dart';
import '../widgets/workout_encouragement_overlay.dart';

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

/// Полноэкранный премиальный плеер урока:
/// круглый студийный медальон с упражнением внутри гладкого неонового кольца
/// таймера (60–120 FPS), парящая капсула времени и тёмный стеклянный док снизу.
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
  bool _finishing = false;
  bool _exitingSummary = false;
  bool _isMuted = false;
  int _prepareLeft = 5;

  int _phaseTimeLeft = 0;
  DateTime? _phaseEndTime;
  int _pausedPhaseMsLeft = 0;

  int _accumulatedWorkMs = 0;
  DateTime? _segmentStart;

  int _earnedXp = 0;
  bool _leveledUp = false;
  bool _ritualDone = false;
  int _previousStreak = 0;
  bool _boostApplied = false;
  int _ritualCompletedQuests = 0;
  int _ritualReadyChests = 0;
  int? _unlockedCourseChestCrystals;
  bool _skippedAnyStep = false;
  int _skippedWorkSteps = 0;

  Timer? _encouragementTimer;
  String? _encouragementPhrase;
  String _encouragementPose = 'bear_ready';
  bool _encouragementIsFinal = false;
  bool _shownHalfwayEncouragement = false;
  bool _shownFinalEncouragement = false;

  @override
  void initState() {
    super.initState();
    unawaited(preloadSounds());
    _ringController = AnimationController(vsync: this, value: 1.0);
    _prepareLeft = widget.prepareSeconds;
    _isPreparing = _prepareLeft > 0;
    _buildQueue();
    _startPlayer();
    AnalyticsService.logLessonStarted(lessonId: widget.lesson.id);
    WorkoutMusicService.instance.start(
      WorkoutMusicMode.fromWorkout(
        workoutType: widget.lesson.workoutType,
        lessonTitle: widget.lesson.title,
        courseId: widget.lesson.id,
      ),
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
      final now = clock.now();
      _segmentStart = now;
      _phaseEndTime = now.add(Duration(seconds: _queue.first.seconds));
      _startRingAnimation(Duration(seconds: _queue.first.seconds));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_isPreparing && !_isCompleted && !_finishing) {
          _speakCurrentStep();
        }
      });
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
    _encouragementTimer?.cancel();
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
        ? clock.now().difference(_segmentStart!).inMilliseconds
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
    final isRu = Localizations.localeOf(context).languageCode == 'ru';

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (_, setSheetState) => Consumer(
          builder: (_, sheetRef, _) {
            final musicOn = sheetRef.watch(musicEnabledProvider);
            final currentMode = WorkoutMusicService.instance.currentMode;

            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: c.border,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Text(
                      s.t('Звук и музыка', 'Audio & Music'),
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        s.t('Фоновая музыка', 'Background music'),
                        style: TextStyle(color: c.textPrimary),
                      ),
                      subtitle: Text(
                        s.t(
                          'Автоматически приглушается под голос тренера',
                          'Automatically ducks during voice cues',
                        ),
                        style: TextStyle(color: c.textSecondary, fontSize: 12),
                      ),
                      value: musicOn && !_isMuted,
                      onChanged: (v) {
                        if (v && _isMuted) {
                          setState(() => _isMuted = false);
                        }
                        sheetRef
                            .read(musicEnabledProvider.notifier)
                            .setEnabled(v);
                        setSheetState(() {});
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        s.t('Сигналы и голос тренера', 'Cues & voice coach'),
                        style: TextStyle(color: c.textPrimary),
                      ),
                      value: !_isMuted,
                      onChanged: (v) {
                        setState(() => _isMuted = !v);
                        if (_isMuted) {
                          VoiceService.instance.stop();
                          WorkoutMusicService.instance.pause();
                        } else if (!_isPaused && musicOn) {
                          WorkoutMusicService.instance.resume();
                        }
                        setSheetState(() {});
                      },
                    ),
                    if (musicOn && !_isMuted) ...[
                      const SizedBox(height: 8),
                      Text(
                        s.t('Ритм тренировки', 'Workout vibe'),
                        style: TextStyle(
                          color: c.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final mode in WorkoutMusicMode.values)
                            ChoiceChip(
                              label: Text(mode.label(isRu: isRu)),
                              selected: currentMode == mode,
                              selectedColor: c.primary.withValues(alpha: 0.22),
                              side: BorderSide(
                                color: currentMode == mode
                                    ? c.primary
                                    : c.border,
                              ),
                              labelStyle: TextStyle(
                                color: currentMode == mode
                                    ? c.primary
                                    : c.textPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                              onSelected: (_) async {
                                await WorkoutMusicService.instance
                                    .switchMode(mode);
                                setSheetState(() {});
                              },
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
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
          final now = clock.now();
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
    final now = clock.now();
    if (!now.isBefore(_phaseEndTime!)) {
      _advanceStep();
    } else {
      final msLeft = _phaseEndTime!.difference(now).inMilliseconds;
      final nextSec = (msLeft / 1000).ceil().clamp(0, 3600);
      if (nextSec != _phaseTimeLeft) {
        if (nextSec >= 1 && nextSec <= 3 && !_isMuted) {
          HapticFeedback.lightImpact();
        }
        setState(() => _phaseTimeLeft = nextSec);
      }
    }
  }

  void _advanceStep({bool skipped = false}) {
    if (_isCompleted || _finishing) return;
    if (skipped && _currentStep != null && !_currentStep!.isRest) {
      _skippedAnyStep = true;
      _skippedWorkSteps++;
    }
    if (_idx >= _queue.length - 1) {
      _finishLesson(completedAll: true);
      return;
    }
    setState(() {
      _idx++;
      final next = _queue[_idx];
      _phaseTimeLeft = next.seconds;
      _phaseEndTime = clock.now().add(Duration(seconds: next.seconds));
    });
    _startRingAnimation(Duration(seconds: _queue[_idx].seconds));
    HapticFeedback.mediumImpact();
    WorkoutMusicService.instance.setRestPhase(_queue[_idx].isRest);
    _signalTransition();
    _speakCurrentStep();
    if (!_queue[_idx].isRest) {
      _maybeTriggerEncouragement(_queue[_idx].stepNumber);
    }
  }

  void _maybeTriggerEncouragement(int stepNumber) {
    final milestone = workoutEncouragementForStep(
      stepNumber: stepNumber,
      totalWorkSteps: _totalWorkSteps,
    );
    if (milestone == null) return;
    if (milestone == WorkoutEncouragementMilestone.halfway &&
        _shownHalfwayEncouragement) {
      return;
    }
    if (milestone == WorkoutEncouragementMilestone.finalExercise &&
        _shownFinalEncouragement) {
      return;
    }

    final isFinal = milestone == WorkoutEncouragementMilestone.finalExercise;
    if (isFinal) {
      _shownFinalEncouragement = true;
    } else {
      _shownHalfwayEncouragement = true;
    }
    final s = AppStrings.of(context);
    final pool = mascotPhrasesFor(
      isFinal
          ? MascotPhraseContext.workoutFinal
          : MascotPhraseContext.workoutHalfway,
      s,
    );
    final phrase = pool[widget.lesson.id.hashCode.abs() % pool.length];
    _encouragementTimer?.cancel();
    setState(() {
      _encouragementPhrase = phrase;
      _encouragementPose = isFinal ? 'bear_victory' : 'bear_ready';
      _encouragementIsFinal = isFinal;
    });
    _encouragementTimer = Timer(const Duration(milliseconds: 3000), () {
      if (!mounted) return;
      setState(() => _encouragementPhrase = null);
    });
  }

  void _togglePause() {
    if (_isCompleted) return;
    setState(() {
      HapticFeedback.selectionClick();
      if (!_isPaused) {
        _isPaused = true;
        _ringController.stop();
        VoiceService.instance.stop();
        WorkoutMusicService.instance.pause();
        if (!_isPreparing) {
          if (_segmentStart != null) {
            _accumulatedWorkMs += clock.now()
                .difference(_segmentStart!)
                .inMilliseconds;
            _segmentStart = null;
          }
          if (_phaseEndTime != null) {
            _pausedPhaseMsLeft = _phaseEndTime!
                .difference(clock.now())
                .inMilliseconds
                .clamp(0, 3600000);
            _phaseEndTime = null;
          }
        }
      } else {
        _isPaused = false;
        if (!_isMuted) WorkoutMusicService.instance.resume();
        if (!_isPreparing) {
          final now = clock.now();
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

    HapticFeedback.mediumImpact();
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
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: c.bg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: c.border),
                ),
                child: AnatomicalMuscleMap.forExercise(
                  exercise: exercise,
                  figureHeight: 132,
                ),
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
    if (_isCompleted || _finishing) return;
    _finishing = true;
    _timer?.cancel();
    _ringController.stop();
    VoiceService.instance.stop();
    WorkoutMusicService.instance.stop();
    if (!kIsWeb) {
      try {
        WakelockPlus.disable();
      } catch (_) {}
    }

    if (!_isPaused && _segmentStart != null) {
      _accumulatedWorkMs += clock.now()
          .difference(_segmentStart!)
          .inMilliseconds;
      _segmentStart = null;
    }

    final seconds = _elapsedSeconds;
    final skippedMajority = _skippedWorkSteps * 2 > _totalWorkSteps;
    final isValidLessonCompletion = completedAll && !skippedMajority;

    if (seconds < 10) {
      if (mounted) {
        final s = AppStrings.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              s.t(
                'Тренировка короче 10 сек не засчитана.',
                'Workouts under 10s are not recorded.',
              ),
            ),
          ),
        );
        Navigator.pop(context, false);
      }
      return;
    }

    HapticFeedback.heavyImpact();
    if (!_isMuted) {
      playSound('finish');
    }
    final course = widget.catalog.courses
        .where((cr) => cr.lessons.any((l) => l.id == widget.lesson.id))
        .firstOrNull;
    final exerciseIds = _queue
        .where((step) => !step.isRest && step.exerciseId.isNotEmpty)
        .map((step) => step.exerciseId)
        .toSet()
        .toList();
    final notifier = ref.read(streakProvider.notifier);
    final beforeState = ref.read(streakProvider);
    final beforeCompletedQuests =
        beforeState.dailyQuests.where((q) => q.isCompleted).length;
    final result = await notifier.finishWorkout(
      seconds,
      AppStrings.of(context)
          .t('Урок: ${widget.lesson.title}', 'Lesson: ${widget.lesson.title}'),
      type: widget.lesson.workoutType,
      isLesson: isValidLessonCompletion,
      skippedAnyStep: _skippedAnyStep,
      title: widget.lesson.title,
      lessonId: widget.lesson.id,
      courseId: course?.id,
      laps: widget.lesson.laps,
      exerciseIds: exerciseIds,
    );
    if (isValidLessonCompletion) {
      notifier.markLessonCompleted(widget.lesson.id);
    }
    AnalyticsService.logLessonCompleted(
      lessonId: widget.lesson.id,
      seconds: seconds,
      skippedAny: _skippedAnyStep,
    );

    final afterState = ref.read(streakProvider);
    final afterCompletedQuests =
        afterState.dailyQuests.where((q) => q.isCompleted).length;
    final completedQuestsDelta =
        (afterCompletedQuests - beforeCompletedQuests).clamp(0, 10);
    final readyChestsCount = afterState.dailyQuests
        .where((q) => q.isCompleted && !q.isRewardClaimed && q.chestRarity != null)
        .length;
    int? unlockedCourseChestCrystals;
    if (isValidLessonCompletion && course != null) {
      for (final chest in chestsForCourse(course)) {
        if (chest.lessonId == widget.lesson.id &&
            !afterState.claimedCourseChestIds.contains(chest.id)) {
          unlockedCourseChestCrystals = chest.rewardCrystals;
          break;
        }
      }
    }

    final clampedSeconds = seconds.clamp(0, StreakNotifier.maxWorkoutSeconds);
    final baseXp = 10 + (clampedSeconds ~/ 60) * 10;
    if (!mounted) return;
    setState(() {
      _isCompleted = true;
      _ritualDone = false;
      _previousStreak = beforeState.streakCount;
      _boostApplied = result.boostApplied;
      _ritualCompletedQuests = completedQuestsDelta;
      _ritualReadyChests = readyChestsCount;
      _unlockedCourseChestCrystals = unlockedCourseChestCrystals;
      _earnedXp = result.boostApplied ? baseXp * 2 : baseXp;
      _leveledUp = result.leveledUp;
    });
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
      if (!mounted || _exitingSummary) break;
      final chestResult = await ref
          .read(streakProvider.notifier)
          .openChest(quest);
      if (chestResult.gems == 0 || !mounted || _exitingSummary) continue;
      if (!_isMuted) playSound('achievement');
      await showChestOpeningDialog(
        context,
        rarity: quest.chestRarity!,
        gems: chestResult.gems,
        xpReward: quest.xpReward,
      );
      if (chestResult.leveledUp && mounted) {
        setState(() => _leveledUp = true);
      }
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
      if (!_ritualDone) {
        final state = ref.watch(streakProvider);
        return VictoryRitualOverlay(
          previousStreak: _previousStreak,
          streakCount: state.streakCount,
          isWeeklyStreak: state.isWeeklyStreak,
          earnedXp: _earnedXp,
          boostApplied: _boostApplied,
          completedQuestsCount: _ritualCompletedQuests,
          readyChestsCount: _ritualReadyChests,
          unlockedCourseChestCrystals: _unlockedCourseChestCrystals,
          leveledUp: _leveledUp,
          currentLevel: ref.read(streakProvider.notifier).level,
          onCompleted: () {
            if (!mounted) return;
            setState(() => _ritualDone = true);
            unawaited(_openPendingChests());
          },
        );
      }
      return _buildSummaryScreen();
    }

    final s = AppStrings.of(context);
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final musicOn = ref.watch(musicEnabledProvider);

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
    final accentLight = Color.lerp(accent, const Color(0xFFFFB07C), 0.35)!;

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
    final timeText = _isPreparing
        ? '00:0$_prepareLeft'
        : _formatTime(_phaseTimeLeft);

    final bgColor = isDark ? const Color(0xFF0C0E13) : c.bg;
    final dockColor = isDark ? const Color(0xFF151821) : c.surface;
    final dockBorder = isDark
        ? Colors.white.withValues(alpha: 0.09)
        : c.border;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmExit() && context.mounted) {
          Navigator.pop(context, false);
        }
      },
      child: Scaffold(
        backgroundColor: bgColor,
        body: Stack(
          children: [
            // Мягкое амбиентное свечение за медальоном
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 420),
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0, -0.22),
                      radius: 0.85,
                      colors: [
                        accent.withValues(alpha: isDark ? 0.20 : 0.12),
                        accent.withValues(alpha: isDark ? 0.05 : 0.02),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.52, 1.0],
                    ),
                  ),
                ),
              ),
            ),

            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxHeight < 700;
                  final ringDiameter = math.min(
                    constraints.maxWidth - 68,
                    compact ? 220.0 : 272.0,
                  ).clamp(196.0, 286.0);
                  final innerDiameter = ringDiameter - 32;
                  final capsuleOverlap = compact ? 38.0 : 46.0;

                  return Padding(
                    padding: EdgeInsets.fromLTRB(
                      18,
                      compact ? 8 : 12,
                      18,
                      compact ? 14 : 18,
                    ),
                    child: Column(
                      children: [
                        // 1. Верхняя панель: круглая кнопка закрытия · раунды · звук
                        Row(
                          children: [
                            _GlassCircleIconButton(
                              icon: Icons.close_rounded,
                              semanticsLabel: s.t('Закрыть тренировку', 'Close workout'),
                              onTap: () async {
                                if (await _confirmExit() && context.mounted) {
                                  Navigator.pop(context, false);
                                }
                              },
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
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
                                      letterSpacing: 1.3,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  _SegmentedRoundBar(
                                    total: _totalWorkSteps,
                                    current: currentRound,
                                    activeColor: accent,
                                    inactiveColor: isDark
                                        ? Colors.white.withValues(alpha: 0.10)
                                        : c.surfaceElevated,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 14),
                            _GlassCircleIconButton(
                              icon: _isMuted
                                  ? Icons.volume_off_rounded
                                  : (musicOn
                                        ? Icons.volume_up_rounded
                                        : Icons.record_voice_over_rounded),
                              semanticsLabel: s.t('Настройки звука', 'Audio settings'),
                              iconColor: _isMuted
                                  ? c.textMuted
                                  : c.textPrimary,
                              showActiveDot: !_isMuted && musicOn,
                              dotColor: accent,
                              onTap: _showAudioSheet,
                              onLongPress: _toggleMute,
                            ),
                          ],
                        ),

                        const Spacer(),

                        // 2. Центральный медальон с упражнением внутри неонового кольца + капсула времени
                        SizedBox(
                          width: ringDiameter + 24,
                          height: ringDiameter + capsuleOverlap + 22,
                          child: Stack(
                            alignment: Alignment.topCenter,
                            clipBehavior: Clip.none,
                            children: [
                              // Неоновое кольцо + круглый медальон
                              SizedBox(
                                width: ringDiameter,
                                height: ringDiameter,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    // Гладкое светящееся кольцо 60–120 FPS (без насечек)
                                    RepaintBoundary(
                                      child: AnimatedBuilder(
                                        animation: _ringController,
                                        builder: (_, _) => CustomPaint(
                                          size: Size(
                                            ringDiameter,
                                            ringDiameter,
                                          ),
                                          painter: _GlowTimerRingPainter(
                                            progress: _ringController.value,
                                            activeColor: accent,
                                            highlightColor: accentLight,
                                            trackColor: isDark
                                                ? Colors.white.withValues(
                                                    alpha: 0.08,
                                                  )
                                                : c.surfaceElevated,
                                            strokeWidth: 11,
                                          ),
                                        ),
                                      ),
                                    ),

                                    // Бесшовный круглый медальон с иллюстрацией упражнения
                                    if (exercise != null)
                                      AnimatedOpacity(
                                        duration: const Duration(
                                          milliseconds: 250,
                                        ),
                                        opacity: isRest ? 0.84 : 1.0,
                                        child: ExerciseVisual(
                                          exerciseId: exercise.id,
                                          accentColor: accent,
                                          isAnimating:
                                              !_isPaused &&
                                              !_isPreparing &&
                                              !isRest,
                                          circular: true,
                                          size: innerDiameter,
                                          backgroundColor:
                                              ExerciseVisual.studioBackdrop,
                                          fallback: _MedallionFallback(
                                            size: innerDiameter,
                                            accent: accent,
                                            isRest: isRest,
                                          ),
                                        ),
                                      )
                                    else
                                      _MedallionFallback(
                                        size: innerDiameter,
                                        accent: accent,
                                        isRest: isRest,
                                      ),
                                  ],
                                ),
                              ),

                              // Парящая тёмно-стеклянная капсула времени поверх нижней дуги
                              Positioned(
                                bottom: 0,
                                child: _FloatingTimeCapsule(
                                  timeText: timeText,
                                  phaseLabel: phaseLabel,
                                  accent: accent,
                                  isDark: isDark,
                                  compact: compact,
                                ),
                              ),
                            ],
                          ),
                        ),

                        const Spacer(),

                        // 3. Нижний стеклянный док с описанием, чипами и кнопками управления
                        Container(
                          width: double.infinity,
                          padding: EdgeInsets.fromLTRB(
                            18,
                            compact ? 14 : 18,
                            18,
                            compact ? 14 : 16,
                          ),
                          decoration: BoxDecoration(
                            color: dockColor,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: dockBorder, width: 1),
                            boxShadow: [
                              if (isDark)
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.38),
                                  blurRadius: 24,
                                  offset: const Offset(0, 10),
                                ),
                            ],
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                mainTitle,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: compact ? 20 : 22,
                                  fontWeight: FontWeight.w700,
                                  color: c.textPrimary,
                                  letterSpacing: -0.3,
                                  height: 1.2,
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

                              // Ряд компактных стеклянных пилюль: Далее / Техника / Упростить
                              if (nextLabel != null ||
                                  (exercise != null &&
                                      exercise.tips.isNotEmpty) ||
                                  easier != null) ...[
                                SizedBox(height: compact ? 10 : 14),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  alignment: WrapAlignment.center,
                                  children: [
                                    if (nextLabel != null)
                                      _DockInfoPill(label: nextLabel),
                                    if (exercise != null &&
                                        exercise.tips.isNotEmpty)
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

                              SizedBox(height: compact ? 14 : 18),

                              // 2 крупные эргономичные кнопки: Пауза и Далее
                              Row(
                                children: [
                                  Expanded(
                                    child: _DockSecondaryButton(
                                      icon: _isPaused
                                          ? Icons.play_arrow_rounded
                                          : Icons.pause_rounded,
                                      label: _isPaused
                                          ? s.t('Продолжить', 'Resume')
                                          : s.t('Пауза', 'Pause'),
                                      onTap: _togglePause,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: _DockPrimaryButton(
                                      icon: Icons.skip_next_rounded,
                                      label: s.t('Далее', 'Next'),
                                      accent: c.primary,
                                      onTap: _isPreparing
                                          ? null
                                          : () => _advanceStep(skipped: true),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            // Неблокирующее мини-подбадривание от Маскота-компаньона (50% / финал).
            Positioned(
              top: 66,
              left: 16,
              right: 16,
              child: SafeArea(
                bottom: false,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: WorkoutEncouragementOverlay(
                    phrase: _encouragementPhrase,
                    pose: _encouragementPose,
                    isFinal: _encouragementIsFinal,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryScreen() {
    final state = ref.watch(streakProvider);
    final isPro = ref.watch(hasProAccessProvider);
    final s = AppStrings.of(context);
    final course = widget.catalog.courses
        .where((cr) => cr.lessons.any((l) => l.id == widget.lesson.id))
        .firstOrNull;
    final lessonIndex = course == null
        ? -1
        : course.lessons.indexWhere((l) => l.id == widget.lesson.id);
    final isProDay1Upsell =
        course != null && course.isPro && !isPro && lessonIndex == 0;
    final remainingProDays =
        course != null ? (course.lessons.length - 1).clamp(1, 365) : 1;
    final regions = MuscleMapAnalyzer.regionsForLesson(
      widget.lesson,
      widget.catalog,
    );
    final durationText = _elapsedSeconds >= 60
        ? s.t(
            '${(_elapsedSeconds / 60).round().clamp(1, 180)} мин',
            '${(_elapsedSeconds / 60).round().clamp(1, 180)} min',
          )
        : s.t('$_elapsedSeconds сек', '${_elapsedSeconds}s');
    final exCount = widget.lesson.steps.length;

    return VictoryScreenBody(
      streakCount: state.streakCount,
      isWeeklyStreak: state.isWeeklyStreak,
      title: widget.lesson.title,
      subtitle: course != null
          ? s.t('Курс «${course.title}» · Выполнено', '${course.title} · Completed')
          : s.t('Урок завершён', 'Lesson completed'),
      durationValue: durationText,
      xpValue: '+$_earnedXp XP',
      thirdValue: s.t('$exCount упр.', '$exCount ex.'),
      thirdLabel: s.t('Выполнено', 'Completed'),
      activeRegions: regions,
      leveledUp: _leveledUp,
      currentLevel: ref.read(streakProvider.notifier).level,
      proUpsellCourseTitle: isProDay1Upsell ? course.title : null,
      proUpsellRemainingDays: isProDay1Upsell ? remainingProDays : null,
      onOpenProUpsell: isProDay1Upsell
          ? () {
              PaywallNavigator.open(
                context,
                ref,
                trigger: PaywallTrigger.postProDay1,
                courseTitle: course.title,
              );
            }
          : null,
      onDone: (_, _) {
        _exitingSummary = true;
        final route = ModalRoute.of(context);
        if (route != null && !route.isCurrent) {
          Navigator.of(context).popUntil((r) => r == route);
        }
        Navigator.pop(context, true);
      },
    );
  }
}
class _GlassCircleIconButton extends StatelessWidget {
  final IconData icon;
  final String? semanticsLabel;
  final Color? iconColor;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool showActiveDot;
  final Color? dotColor;

  const _GlassCircleIconButton({
    required this.icon,
    this.semanticsLabel,
    required this.onTap,
    this.iconColor,
    this.onLongPress,
    this.showActiveDot = false,
    this.dotColor,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    return Semantics(
      button: true,
      label: semanticsLabel,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1A1E29) : c.surface,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.10)
                      : c.border,
                  width: 1,
                ),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(icon, size: 20, color: iconColor ?? c.textPrimary),
                  if (showActiveDot)
                    Positioned(
                      right: 9,
                      top: 9,
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: dotColor ?? c.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
            ),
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
    final segments = total.clamp(1, 20);
    final gap = segments > 12 ? 3.0 : 5.0;
    return Row(
      key: const Key('segmented_round_bar'),
      children: [
        for (var i = 0; i < segments; i++) ...[
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 280),
              height: 5,
              decoration: BoxDecoration(
                color: i < current ? activeColor : inactiveColor,
                borderRadius: BorderRadius.circular(3),
                boxShadow: i == current - 1
                    ? [
                        BoxShadow(
                          color: activeColor.withValues(alpha: 0.55),
                          blurRadius: 8,
                          spreadRadius: 0.5,
                        ),
                      ]
                    : null,
              ),
            ),
          ),
          if (i < segments - 1) SizedBox(width: gap),
        ],
      ],
    );
  }
}

class _GlowTimerRingPainter extends CustomPainter {
  final double progress;
  final Color activeColor;
  final Color highlightColor;
  final Color trackColor;
  final double strokeWidth;

  _GlowTimerRingPainter({
    required this.progress,
    required this.activeColor,
    required this.highlightColor,
    required this.trackColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final p = progress.clamp(0.0, 1.0);

    // Базовый трек кольца
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    if (p <= 0.001) return;

    const startAngle = -math.pi / 2;
    final sweepAngle = 2 * math.pi * p;

    // Мягкое внешнее свечение активной дуги
    final glowPaint = Paint()
      ..color = activeColor.withValues(alpha: 0.42)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth + 6
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9);
    canvas.drawArc(rect, startAngle, sweepAngle, false, glowPaint);

    // Гладкий градиентный прогресс
    final arcPaint = Paint()
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi * 2,
        colors: [highlightColor, activeColor, highlightColor],
        stops: const [0.0, 0.55, 1.0],
        transform: const GradientRotation(startAngle),
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, startAngle, sweepAngle, false, arcPaint);

    // Световая точка на кончике прогресса
    final endAngle = startAngle + sweepAngle;
    final tip = Offset(
      center.dx + radius * math.cos(endAngle),
      center.dy + radius * math.sin(endAngle),
    );
    canvas.drawCircle(
      tip,
      strokeWidth * 0.36,
      Paint()..color = Colors.white.withValues(alpha: 0.92),
    );
  }

  @override
  bool shouldRepaint(covariant _GlowTimerRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.highlightColor != highlightColor ||
        oldDelegate.trackColor != trackColor;
  }
}

class _MedallionFallback extends StatelessWidget {
  final double size;
  final Color accent;
  final bool isRest;

  const _MedallionFallback({
    required this.size,
    required this.accent,
    required this.isRest,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDarkTheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            accent.withValues(alpha: 0.16),
            isDark ? const Color(0xFF161A23) : const Color(0xFFEAF0F6),
          ],
        ),
      ),
      child: Icon(
        isRest ? Icons.self_improvement_rounded : Icons.fitness_center_rounded,
        size: size * 0.34,
        color: accent.withValues(alpha: 0.85),
      ),
    );
  }
}

class _FloatingTimeCapsule extends StatelessWidget {
  final String timeText;
  final String phaseLabel;
  final Color accent;
  final bool isDark;
  final bool compact;

  const _FloatingTimeCapsule({
    required this.timeText,
    required this.phaseLabel,
    required this.accent,
    required this.isDark,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Container(
      constraints: BoxConstraints(minWidth: compact ? 156 : 178),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 22 : 28,
        vertical: compact ? 10 : 12,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(34),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? [const Color(0xEE232734), const Color(0xF513161E)]
              : [Colors.white, const Color(0xFFF3F6FA)],
        ),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.38 : 0.45),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.48 : 0.12),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: accent.withValues(alpha: isDark ? 0.16 : 0.10),
            blurRadius: 18,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            timeText,
            style: TextStyle(
              fontSize: compact ? 34 : 40,
              fontWeight: FontWeight.w800,
              color: c.textPrimary,
              height: 1.05,
              letterSpacing: -1.0,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: accent.withValues(alpha: 0.45),
                width: 1,
              ),
            ),
            child: Text(
              phaseLabel,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: accent,
                letterSpacing: 1.6,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DockInfoPill extends StatelessWidget {
  final String label;

  const _DockInfoPill({required this.label});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : c.surfaceElevated,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : c.border,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: c.textSecondary,
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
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
    final isDark = context.isDarkTheme;
    return Material(
      color: isDark ? Colors.white.withValues(alpha: 0.06) : c.surfaceElevated,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark ? Colors.white.withValues(alpha: 0.12) : c.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: c.textSecondary),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DockSecondaryButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _DockSecondaryButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    return Material(
      color: isDark ? const Color(0xFF212532) : c.surfaceElevated,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          height: 52,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark ? Colors.white.withValues(alpha: 0.12) : c.border,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: c.textPrimary),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DockPrimaryButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color accent;
  final VoidCallback? onTap;

  const _DockPrimaryButton({
    required this.icon,
    required this.label,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final topColor = Color.lerp(accent, const Color(0xFFFF965A), 0.28)!;
    return Opacity(
      opacity: enabled ? 1.0 : 0.48,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [topColor, accent],
          ),
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.40),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 52,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 21, color: Colors.white),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
