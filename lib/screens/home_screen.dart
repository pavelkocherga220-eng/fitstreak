import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';

import '../l10n/app_strings.dart';
import '../models/achievement.dart';
import '../models/app_theme.dart';
import '../models/custom_interval.dart';
import '../models/streak_state.dart';
import '../providers/course_provider.dart';
import '../providers/streak_provider.dart';
import '../providers/theme_provider.dart';
import '../services/notification_service.dart';
import '../services/paywall_helper.dart';
import '../services/subscription_service.dart';
import '../services/voice_service.dart';
import '../sound/sound_player.dart';
import '../theme/app_theme.dart';
import '../widgets/active_workout_panel.dart';
import '../widgets/chest_opening_dialog.dart';
import '../widgets/tactile_button.dart';
import '../widgets/widget_ui.dart';
import 'analytics_screen.dart';
import 'paywall_screen.dart';
import 'workout_player_screen.dart';
import 'workout_summary_screen.dart';

part 'home_screen_dialogs.dart';
part 'home_screen_sheets.dart';
part 'home_screen_data.dart';
part 'home_screen_helpers.dart';
part 'home_screen_circuit.dart';

bool _isSameDay(DateTime? a, DateTime? b) {
  if (a == null || b == null) return false;
  return a.year == b.year && a.month == b.month && a.day == b.day;
}

String _pluralRu(int count, String one, String few, String many) {
  final mod10 = count % 10;
  final mod100 = count % 100;
  if (mod10 == 1 && mod100 != 11) return '$count $one';
  if (mod10 >= 2 && mod10 <= 4 && (mod100 < 10 || mod100 >= 20)) {
    return '$count $few';
  }
  return '$count $many';
}

class StreakHomeScreen extends ConsumerStatefulWidget {
  final AppThemeData currentTheme;
  final List<AppThemeData> themes;
  final int selectedThemeIndex;
  final ValueChanged<int> onThemeChanged;
  final bool autoStartIntroWorkout;

  const StreakHomeScreen({
    super.key,
    required this.currentTheme,
    required this.themes,
    required this.selectedThemeIndex,
    required this.onThemeChanged,
    this.autoStartIntroWorkout = false,
  });

  @override
  ConsumerState<StreakHomeScreen> createState() => _StreakHomeScreenState();
}

class _StreakHomeScreenState extends ConsumerState<StreakHomeScreen>
    with WidgetsBindingObserver {
  bool _isWorkoutActive = false;
  String _workoutMode = 'Классический';
  int _intervalWorkTime = 30;
  int _intervalRestTime = 15;
  int _intervalRounds = 8;
  List<IntervalPhase> _activePhases = const [];


  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    VoiceService.instance.load();
    _onAppStart();
    if (widget.autoStartIntroWorkout) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startIntroTwoMinuteWorkout();
      });
    }
  }

  Future<void> _onAppStart() async {
    await ref.read(streakProvider.notifier).ready;
    if (!mounted) return;
    await _rescheduleReminders();
    _showAutoClaimed();
  }

  void _showAutoClaimed() {
    if (!mounted) return;
    final r = ref.read(streakProvider.notifier).takeAutoClaimed();
    if (r == null) return;
    final s = AppStrings.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          s.t(
            'Неоткрытые сундуки засчитаны: +${r.gems}, +${r.xp} XP',
            'Unclaimed chests collected: +${r.gems}, +${r.xp} XP',
          ),
        ),
      ),
    );
  }

  Future<void> _rescheduleReminders() async {
    if (!mounted) return;
    final state = ref.read(streakProvider);
    final doneToday = _isSameDay(state.lastCompletionDate, DateTime.now());
    final isEn =
        (ref.read(localeProvider)?.languageCode ??
            PlatformDispatcher.instance.locale.languageCode) ==
        'en';
    try {
      await scheduleReminders(
        state.reminderTimes,
        skipToday: doneToday,
        isEn: isEn,
        streakCount: state.streakCount,
        enableEveningRescue: state.streakRescueNotificationsEnabled,
      );
    } catch (e) {
      debugPrint('scheduleReminders error: $e');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    VoiceService.instance.stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      ref.read(streakProvider.notifier).flushCloud();
    }
    if (state == AppLifecycleState.resumed) {
      () async {
        await ref.read(streakProvider.notifier).reloadState();
        await _rescheduleReminders();
        _showAutoClaimed();
      }();
    }
  }

  List<IntervalPhase> _buildPhasesForMode() {
    if (_workoutMode == 'Классический') return const [];
    if (_workoutMode == 'Свои раунды') {
      final st = ref.read(streakProvider);
      return IntervalPhase.build(st.customCircuit, st.customLaps);
    }
    return IntervalPhase.build(
      List.generate(
        _intervalRounds,
        (_) => CustomInterval(
          name: '',
          workSeconds: _intervalWorkTime,
          restSeconds: _intervalRestTime,
        ),
      ),
      1,
    );
  }

  void _startIntroTwoMinuteWorkout() {
    final s = AppStrings.of(context);
    final introCircuit = [
      CustomInterval(
        name: s.t('Вращения плечами', 'Shoulder circles'),
        workSeconds: 25,
        restSeconds: 5,
      ),
      CustomInterval(
        name: s.t('Шаг на месте с высоким коленом', 'High-knee march'),
        workSeconds: 30,
        restSeconds: 5,
      ),
      CustomInterval(
        name: s.t('Полуприседания', 'Half squats'),
        workSeconds: 30,
        restSeconds: 5,
      ),
      CustomInterval(
        name: s.t('Махи руками и раскрытие груди', 'Arm swings & chest opener'),
        workSeconds: 25,
        restSeconds: 0,
      ),
    ];
    ref.read(streakProvider.notifier).selectWorkoutType('Растяжка');
    setState(() {
      _workoutMode = 'Свои раунды';
      _activePhases = IntervalPhase.build(introCircuit, 1);
      _isWorkoutActive = true;
    });
  }

  void _startWorkout() {
    setState(() {
      _activePhases = _buildPhasesForMode();
      _isWorkoutActive = true;
    });
  }

  Future<void> _onWorkoutFinished(int sessionSeconds) async {
    final s = AppStrings.of(context);
    final wasCapped = sessionSeconds > StreakNotifier.maxWorkoutSeconds;

    if (mounted) {
      setState(() => _isWorkoutActive = false);
    }

    if (sessionSeconds < 10) {
      if (mounted) {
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
      }
      return;
    }

    final state = ref.read(streakProvider);
    final note = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => WorkoutSummaryScreen(
          workoutType: state.selectedWorkoutType,
          durationSeconds: sessionSeconds,
        ),
      ),
    );
    if (!mounted) return;

    final result = await ref
        .read(streakProvider.notifier)
        .finishWorkout(
          sessionSeconds,
          note ?? '',
          type: state.selectedWorkoutType,
        );

    if (!mounted) return;

    if (wasCapped) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.t(
              'Время тренировки ограничено 3 часами (таймер работал слишком долго).',
              'Workout duration capped at 3 hours (timer ran too long).',
            ),
          ),
        ),
      );
    }

    if (result.boostApplied) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.t('Двойной опыт применён!', '2x XP Boost applied!')),
        ),
      );
    }

    if (result.leveledUp) {
      playSound('achievement');
      await _showLevelUpDialog();
    }

    for (final ach in result.newAchievements) {
      if (!mounted) break;
      playSound('achievement');
      await _showAchievementDialog(ach);
    }

    await _openPendingChests();
    if (mounted) {
      await maybeShowPostFirstWorkoutPaywall(context, ref);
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
      playSound('achievement');
      await showChestOpeningDialog(
        context,
        rarity: quest.chestRarity!,
        gems: chestResult.gems,
        xpReward: quest.xpReward,
      );
      if (chestResult.leveledUp && mounted) {
        playSound('achievement');
        await _showLevelUpDialog();
      }
    }
  }

  void _showIntervalSettingsSheet() {
    final s = AppStrings.of(context);
    final c = context.appColors;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      isScrollControlled: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (_, setModalState) {
          final currentState = ref.watch(streakProvider);
          final notifier = ref.read(streakProvider.notifier);

          return SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(sheetCtx).viewInsets.bottom,
              ),
              child: SingleChildScrollView(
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
                      s.t('Настройки интервалов', 'Interval settings'),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children:
                          [
                            ('Интервалы', s.t('Интервалы', 'Intervals')),
                            ('Табата', s.t('Табата', 'Tabata')),
                            ('Свои раунды', s.t('Свои раунды', 'Custom')),
                          ].map((entry) {
                            final isSelected = _workoutMode == entry.$1;
                            return ChoiceChip(
                              label: Text(entry.$2),
                              selected: isSelected,
                              selectedColor: c.primary,
                              backgroundColor: c.surfaceElevated,
                              side: BorderSide(
                                color: isSelected ? c.primary : c.border,
                              ),
                              labelStyle: TextStyle(
                                color: isSelected
                                    ? Colors.white
                                    : c.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                              onSelected: (_) {
                                setState(() {
                                  _workoutMode = entry.$1;
                                  if (entry.$1 == 'Табата') {
                                    _intervalWorkTime = 20;
                                    _intervalRestTime = 10;
                                    _intervalRounds = 8;
                                  } else if (entry.$1 == 'Интервалы') {
                                    _intervalWorkTime = 30;
                                    _intervalRestTime = 15;
                                    _intervalRounds = 10;
                                  }
                                });
                                setModalState(() {});
                              },
                            );
                          }).toList(),
                    ),
                    if (_workoutMode == 'Свои раунды') ...[
                      const SizedBox(height: 16),
                      Divider(color: c.border),
                      ..._buildCustomCircuitEditor(
                        currentState,
                        notifier,
                        () => setModalState(() {}),
                      ),
                    ] else ...[
                      const SizedBox(height: 20),
                      _SliderRow(
                        label: s.t('Работа', 'Work'),
                        valueText: s.t(
                          '$_intervalWorkTime сек',
                          '${_intervalWorkTime}s',
                        ),
                        value: _intervalWorkTime.toDouble(),
                        min: 10,
                        max: 120,
                        divisions: 22,
                        activeColor: c.primary,
                        onChanged: (v) {
                          setState(() => _intervalWorkTime = v.toInt());
                          setModalState(() {});
                        },
                      ),
                      _SliderRow(
                        label: s.t('Отдых', 'Rest'),
                        valueText: s.t(
                          '$_intervalRestTime сек',
                          '${_intervalRestTime}s',
                        ),
                        value: _intervalRestTime.toDouble(),
                        min: 5,
                        max: 60,
                        divisions: 11,
                        activeColor: c.success,
                        onChanged: (v) {
                          setState(() => _intervalRestTime = v.toInt());
                          setModalState(() {});
                        },
                      ),
                      _SliderRow(
                        label: s.t('Раунды', 'Rounds'),
                        valueText: '$_intervalRounds',
                        value: _intervalRounds.toDouble(),
                        min: 1,
                        max: 20,
                        divisions: 19,
                        activeColor: c.primary,
                        onChanged: (v) {
                          setState(() => _intervalRounds = v.toInt());
                          setModalState(() {});
                        },
                      ),
                    ],
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        s.t('Голосовые подсказки', 'Voice cues'),
                        style: TextStyle(color: c.textPrimary, fontSize: 14),
                      ),
                      value: VoiceService.instance.enabled,
                      onChanged: (v) async {
                        await VoiceService.instance.setEnabled(v);
                        setModalState(() {});
                      },
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.pop(sheetCtx);
                          _startWorkout();
                        },
                        child: Text(s.t('Начать тренировку', 'Start Workout')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildLoadFailedBanner() {
    final s = AppStrings.of(context);
    final c = context.appColors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: AppCard(
        borderColor: c.danger,
        backgroundColor: c.danger.withValues(alpha: 0.1),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.t(
                'Не удалось прочитать сохранённые данные',
                'Failed to read saved data',
              ),
              style: TextStyle(
                color: c.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              s.t(
                'Скопируйте резервную копию и восстановите её через импорт в профиле.',
                'Copy your backup and restore it via Import in Profile.',
              ),
              style: TextStyle(color: c.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: Text(s.t('Скопировать бэкап', 'Copy backup')),
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                final json = await ref
                    .read(streakProvider.notifier)
                    .readBackupJson();
                if (json == null) {
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(s.t('Бэкап не найден', 'Backup not found')),
                    ),
                  );
                  return;
                }
                await Clipboard.setData(ClipboardData(text: json));
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(s.t('Бэкап скопирован', 'Backup copied')),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _launchQuickTwoMinute() async {
    try {
      final catalog = await ref.read(courseCatalogProvider.future);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => WorkoutPlayerScreen(
            lesson: catalog.emergencyLesson,
            catalog: catalog,
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
          ),
        ),
      );
    } catch (e) {
      debugPrint('launchQuickTwoMinute error: $e');
    }
  }

  String _formatPreviewTime() {
    if (_workoutMode == 'Классический') return '00:00';
    final totalSec = _buildPhasesForMode().fold<int>(
      0,
      (sum, p) => sum + p.seconds,
    );
    final m = (totalSec ~/ 60).toString().padLeft(2, '0');
    final s = (totalSec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final state = ref.watch(streakProvider);
    final notifier = ref.read(streakProvider.notifier);

    if (!kIsWeb) {
      void pushHomeWidget(StreakState fullState, bool isDarkTheme) {
        HomeWidget.renderFlutterWidget(
              FitStreakWidgetUI(
                state: fullState,
                primaryColor: AppColors.primary,
                isDark: isDarkTheme,
              ),
              logicalSize: const Size(800, 400),
              key: 'widget_image',
            )
            .then((_) {
              HomeWidget.updateWidget(
                name: 'FitStreakWidget',
                androidName: 'FitStreakWidget',
              );
            })
            .catchError((e) => debugPrint('Widget error: $e'));
      }

      ref.listen(
        streakProvider.select(
          (st) => (
            st.userName,
            st.streakCount,
            st.crystals,
            st.avatarIndex,
            st.selectedWorkoutType,
            st.goalConfig.streakMode,
            st.sessions.length,
          ),
        ),
        (_, _) => pushHomeWidget(ref.read(streakProvider), context.isDarkTheme),
      );
      ref.listen(
        localeProvider,
        (_, _) => pushHomeWidget(ref.read(streakProvider), context.isDarkTheme),
      );
      ref.listen(
        themeModeProvider,
        (_, nextMode) =>
            pushHomeWidget(ref.read(streakProvider), nextMode == ThemeMode.dark),
      );
    }

    final isClassic = _workoutMode == 'Классический';

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        title: Text(s.tabTimer),
        actions: [
          IconButton(
            tooltip: s.t('Заметки', 'Notes'),
            icon: Icon(Icons.description_outlined, color: c.textSecondary),
            onPressed: _openNotesHistory,
          ),
          IconButton(
            tooltip: s.t('Аналитика', 'Analytics'),
            icon: Icon(Icons.bar_chart_rounded, color: c.textSecondary),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AnalyticsScreen()),
            ),
          ),
          const SizedBox(width: 4),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: c.border),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (ref.watch(loadFailedProvider)) _buildLoadFailedBanner(),

              // Сегментированный переключатель Классический / Интервалы
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(AppRadius.button),
                  border: Border.all(color: c.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _SegmentButton(
                        label: s.t('Классический', 'Classic'),
                        selected: isClassic,
                        onTap: _isWorkoutActive
                            ? null
                            : () =>
                                  setState(() => _workoutMode = 'Классический'),
                      ),
                    ),
                    Expanded(
                      child: _SegmentButton(
                        label: s.t('Интервалы', 'Intervals'),
                        selected: !isClassic,
                        onTap: _isWorkoutActive
                            ? null
                            : () => setState(() {
                                if (_workoutMode == 'Классический') {
                                  _workoutMode = 'Интервалы';
                                }
                              }),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Активный таймер или экран готовности
              if (_isWorkoutActive)
                ActiveWorkoutPanel(
                  workoutType: state.selectedWorkoutType,
                  workoutMode: _workoutMode,
                  phases: _activePhases,
                  primaryColor: AppColors.primary,
                  onFinish: _onWorkoutFinished,
                )
              else ...[
                Center(
                  child: _StudioTimerDial(
                    timeText: _formatPreviewTime(),
                    subtitleText: s.t('ГОТОВ', 'READY'),
                    modeBadge: isClassic
                        ? s.t('ТАЙМЕР', 'TIMER')
                        : s.t('ИНТЕРВАЛЫ', 'INTERVALS'),
                    accentColor: c.primary,
                    onTap: _startWorkout,
                  ),
                ),

                const SizedBox(height: 12),
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: c.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isClassic
                              ? Icons.timer_outlined
                              : Icons.repeat_rounded,
                          size: 14,
                          color: c.textMuted,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            isClassic
                                ? s.t(
                                    'Свободная тренировка · секундомер',
                                    'Free workout · stopwatch',
                                  )
                                : (_workoutMode == 'Свои раунды'
                                      ? s.t(
                                          '${_pluralRu(state.customCircuit.length, 'упражнение', 'упражнения', 'упражнений')} · ${_pluralRu(state.customLaps, 'круг', 'круга', 'кругов')}',
                                          '${state.customCircuit.length} exercises · ${state.customLaps} laps',
                                        )
                                      : s.t(
                                          '${_pluralRu(_intervalRounds, 'раунд', 'раунда', 'раундов')} · $_intervalWorkTimeс / $_intervalRestTimeс',
                                          '$_intervalRounds rounds · ${_intervalWorkTime}s / ${_intervalRestTime}s',
                                        )),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: c.textSecondary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                if (!isClassic) ...[
                  const SizedBox(height: 10),
                  Center(
                    child: InkWell(
                      onTap: _showIntervalSettingsSheet,
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: c.primary.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: c.primary.withValues(alpha: 0.28),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.tune_rounded,
                              size: 15,
                              color: c.primary,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                s.t('Настроить интервалы', 'Configure intervals'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: c.primary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 20),

                // Выбор направления тренировки
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    ...notifier.workoutTypes.map((type) {
                      final selected = state.selectedWorkoutType == type;
                      return _WorkoutTypePill(
                        label: s.workoutType(type),
                        icon: _iconForWorkoutType(type),
                        selected: selected,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          notifier.selectWorkoutType(type);
                        },
                        onLongPress: state.customWorkoutTypes.contains(type)
                            ? () => _confirmRemoveCustomWorkoutType(type)
                            : null,
                      );
                    }),
                    InkWell(
                      onTap: _showAddCustomWorkoutDialog,
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: c.border),
                        ),
                        child: Icon(
                          Icons.add_rounded,
                          size: 17,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 22),

                Tactile3DButton(
                  onPressed: _startWorkout,
                  color: c.primary,
                  icon: Icons.play_arrow_rounded,
                  label: s.t('Начать тренировку', 'Start Workout'),
                ),
                const SizedBox(height: 10),
                AppCard(
                  onTap: _launchQuickTwoMinute,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 13,
                  ),
                  backgroundColor: c.surface,
                  borderColor: c.border,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.bolt_rounded, color: c.warning, size: 18),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          s.t('Быстрая 2-минутка', 'Quick 2-Min Warm-Up'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.1,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  const _SegmentButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.badge),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? c.surfaceElevated : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.badge),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? c.textPrimary : c.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final Color activeColor;
  final ValueChanged<double> onChanged;

  const _SliderRow({
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.activeColor,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: TextStyle(color: c.textSecondary, fontSize: 13)),
            Text(
              valueText,
              style: TextStyle(
                color: c.textPrimary,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
        ),
        Slider(
          value: value,
          min: min,
          max: max,
          divisions: divisions,
          activeColor: activeColor,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

IconData _iconForWorkoutType(String type) {
  switch (type) {
    case 'Силовая':
      return Icons.fitness_center_rounded;
    case 'Кардио':
      return Icons.directions_run_rounded;
    case 'Йога':
      return Icons.self_improvement_rounded;
    case 'Растяжка':
      return Icons.accessibility_new_rounded;
    default:
      return Icons.bolt_rounded;
  }
}

/// Премиальный студийный циферблат таймера с радиальной глубиной и прецизионным ободом.
class _StudioTimerDial extends StatelessWidget {
  final String timeText;
  final String subtitleText;
  final String modeBadge;
  final Color accentColor;
  final VoidCallback onTap;

  const _StudioTimerDial({
    required this.timeText,
    required this.subtitleText,
    required this.modeBadge,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final diameter = math.min(
          248.0,
          math.max(196.0, constraints.maxWidth * 0.68),
        );

        return Container(
          width: diameter,
          height: diameter,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: accentColor.withValues(alpha: isDark ? 0.16 : 0.12),
                blurRadius: 34,
                spreadRadius: 2,
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.08),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            child: InkWell(
              onTap: onTap,
              customBorder: const CircleBorder(),
              child: CustomPaint(
                painter: _TimerDialRimPainter(
                  accentColor: accentColor,
                  trackColor: c.border,
                  tickColor: c.textMuted.withValues(alpha: isDark ? 0.35 : 0.4),
                ),
                child: Container(
                  margin: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      center: const Alignment(0, -0.25),
                      radius: 0.9,
                      colors: isDark
                          ? [
                              c.surfaceElevated,
                              c.surface,
                              const Color(0xFF12151B),
                            ]
                          : [
                              c.surface,
                              c.surfaceElevated,
                            ],
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: isDark ? 0.08 : 0.7),
                      width: 1,
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            modeBadge,
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              color: accentColor,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              timeText,
                              maxLines: 1,
                              softWrap: false,
                              style: TextStyle(
                                fontSize: 52,
                                fontWeight: FontWeight.w800,
                                color: c.textPrimary,
                                letterSpacing: -1.5,
                                height: 1.05,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          subtitleText,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: c.textMuted,
                            letterSpacing: 1.1,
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
      },
    );
  }
}

class _TimerDialRimPainter extends CustomPainter {
  final Color accentColor;
  final Color trackColor;
  final Color tickColor;

  const _TimerDialRimPainter({
    required this.accentColor,
    required this.trackColor,
    required this.tickColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 4;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // Внешний тонкий трек обода
    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = trackColor;
    canvas.drawCircle(center, radius, trackPaint);

    // Акцентная дуга прогресса
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: math.pi * 1.15,
        colors: [
          accentColor.withValues(alpha: 0.25),
          accentColor,
        ],
      ).createShader(rect);
    canvas.drawArc(rect, -math.pi / 2, math.pi * 1.35, false, arcPaint);

    // Деликатные минутные риски по окружности
    final tickPaint = Paint()
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round
      ..color = tickColor;
    const totalTicks = 24;
    for (var i = 0; i < totalTicks; i++) {
      final angle = (i * 2 * math.pi) / totalTicks;
      final isMajor = i % 6 == 0;
      final outer = radius - 3;
      final inner = outer - (isMajor ? 5.0 : 2.5);
      final p1 = Offset(
        center.dx + math.cos(angle) * inner,
        center.dy + math.sin(angle) * inner,
      );
      final p2 = Offset(
        center.dx + math.cos(angle) * outer,
        center.dy + math.sin(angle) * outer,
      );
      canvas.drawLine(p1, p2, tickPaint);
    }
  }

  @override
  bool shouldRepaint(_TimerDialRimPainter oldDelegate) =>
      oldDelegate.accentColor != accentColor ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.tickColor != tickColor;
}

class _WorkoutTypePill extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _WorkoutTypePill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(
            color: selected
                ? c.primary.withValues(alpha: 0.14)
                : c.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? c.primary.withValues(alpha: 0.85) : c.border,
              width: selected ? 1.3 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 15,
                color: selected ? c.primary : c.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? c.textPrimary : c.textSecondary,
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
