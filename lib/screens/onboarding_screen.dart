import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/legal_config.dart';
import '../l10n/app_strings.dart';
import '../models/user_profile.dart';
import '../services/analytics_service.dart';
import '../theme/app_theme.dart';
import '../widgets/mascot_companion.dart';
import '../widgets/tactile_button.dart';

/// 4-шаговый онбординг для новичков: цель, уровень, режим стрика и напоминание.
class OnboardingScreen extends StatefulWidget {
  final Color primaryColor;
  final void Function({
    required UserProfile profile,
    required TimeOfDay reminderTime,
    required bool startIntroWorkout,
  })
  onCompleted;
  final Future<bool> Function(Uri url)? onOpenUrl;

  const OnboardingScreen({
    super.key,
    required this.primaryColor,
    required this.onCompleted,
    this.onOpenUrl,
  });

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const int _totalSteps = 4;

  final PageController _pageController = PageController();
  int _step = 0;
  bool _submitting = false;

  String _goal = 'habit';
  String _level = 'zero';
  int _dailyMinutes = 5;
  String _streakMode = 'weekly';
  int _weeklyWorkoutsTarget = 4;
  int _dailyStreakTarget = 14;
  TimeOfDay _reminderTime = const TimeOfDay(hour: 8, minute: 30);

  static const List<String> _stepNames = [
    'goal',
    'level',
    'streak_mode',
    'plan_ready_reminder',
  ];

  @override
  void initState() {
    super.initState();
    unawaited(AnalyticsService.logOnboardingStarted());
    unawaited(
      AnalyticsService.logOnboardingStepViewed(
        stepIndex: 0,
        stepName: _stepNames[0],
      ),
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  UserProfile get _currentProfile => UserProfile(
    goal: _goal,
    level: _level,
    limitations: const {},
    dailyMinutes: _dailyMinutes,
    streakMode: _streakMode,
    weeklyWorkoutsTarget: _weeklyWorkoutsTarget,
    dailyStreakTarget: _dailyStreakTarget,
    onboardingCompleted: true,
  );

  void _nextStep() {
    if (_step < _totalSteps - 1) {
      setState(() => _step++);
      unawaited(
        AnalyticsService.logOnboardingStepViewed(
          stepIndex: _step,
          stepName: _stepNames[_step],
        ),
      );
      _pageController.animateToPage(
        _step,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
      );
    }
  }

  void _prevStep() {
    if (_submitting) return;
    if (_step > 0) {
      setState(() => _step--);
      _pageController.animateToPage(
        _step,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _openLegalUrl(Uri url) async {
    final s = AppStrings.of(context);
    try {
      final launcher = widget.onOpenUrl;
      final ok = launcher != null
          ? await launcher(url)
          : await launchUrl(url, mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              s.t('Не удалось открыть ссылку', 'Could not open link'),
            ),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.t('Не удалось открыть ссылку', 'Could not open link'),
          ),
        ),
      );
    }
  }

  Future<void> _pickReminderTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _reminderTime,
    );
    if (picked != null && mounted) {
      setState(() => _reminderTime = picked);
    }
  }

  void _finish({required bool startIntroWorkout}) {
    if (_submitting) return;
    setState(() => _submitting = true);
    final profile = _currentProfile;
    AnalyticsService.logOnboardingCompleted(
      goal: profile.goal,
      level: profile.level,
      dailyMinutes: profile.dailyMinutes,
    );
    widget.onCompleted(
      profile: profile,
      reminderTime: _reminderTime,
      startIntroWorkout: startIntroWorkout,
    );
  }

  String _formatTime(TimeOfDay t) {
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final progress = (_step + 1) / _totalSteps;

    return PopScope(
      canPop: _step == 0 && !_submitting,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_step > 0 && !_submitting) {
          _prevStep();
        }
      },
      child: Scaffold(
        backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            // Верхняя навигация и прогресс-бар
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 20, 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      if (_step > 0)
                        IconButton(
                          icon: Icon(
                            Icons.arrow_back_rounded,
                            color: c.textPrimary,
                          ),
                          onPressed: _prevStep,
                        )
                      else
                        const SizedBox(width: 48, height: 48),
                      const Spacer(),
                      Text(
                        s.t(
                          'ШАГ ${_step + 1} ИЗ $_totalSteps',
                          'STEP ${_step + 1} OF $_totalSteps',
                        ),
                        style: TextStyle(
                          color: c.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: _SlimProgressBar(progress: progress, c: c),
                  ),
                ],
              ),
            ),

            // Шаги онбординга
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _buildGoalStep(s, c),
                  _buildLevelStep(s, c),
                  _buildStreakModeStep(s, c),
                  _buildReminderStep(s, c),
                ],
              ),
            ),

            // Нижняя кнопка действия
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_step < _totalSteps - 1)
                    Tactile3DButton(
                      onPressed: _nextStep,
                      color: c.primary,
                      label: s.t('Продолжить', 'Continue'),
                    )
                  else ...[
                    Tactile3DButton(
                      onPressed: _submitting
                          ? null
                          : () => _finish(startIntroWorkout: false),
                      color: c.primary,
                      label: s.t('Начать мой план', 'Start My Plan'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _submitting
                          ? null
                          : () => _finish(startIntroWorkout: true),
                      child: Text(
                        s.t(
                          'Начать сразу с 2-минутной разминки',
                          'Start with a 2-min warm-up now',
                        ),
                        style: TextStyle(
                          color: c.textSecondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildGoalStep(AppStrings s, AppThemeColors c) {
    final goals = [
      (
        id: 'habit',
        title: s.t('Выработать привычку', 'Build a Habit'),
        subtitle: s.t(
          'Начать с малого и не бросать',
          'Start small, stay consistent',
        ),
        icon: Icons.local_fire_department_rounded,
      ),
      (
        id: 'morning',
        title: s.t('Утренняя зарядка', 'Morning Energy'),
        subtitle: s.t(
          'Бодрый старт дня за 5 минут',
          'Wake up energized in 5 minutes',
        ),
        icon: Icons.wb_sunny_outlined,
      ),
      (
        id: 'back',
        title: s.t('Здоровая спина', 'Mobility & Posture'),
        subtitle: s.t(
          'Гибкость, осанка и снятие зажимов',
          'Flexibility, posture, and core care',
        ),
        icon: Icons.accessibility_new_rounded,
      ),
      (
        id: 'cardio',
        title: s.t('Тонус и выносливость', 'Active Cardio'),
        subtitle: s.t(
          'Домашнее кардио без лишней нагрузки',
          'Low-impact home cardio',
        ),
        icon: Icons.directions_run_rounded,
      ),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepHeaderGuidance(
            title: s.t('Какая у вас главная цель?', 'What is your main goal?'),
            subtitle: s.t(
              'Подберём комфортный стартовый курс под вас',
              'We will match a comfortable starter course for you',
            ),
          ),
          const SizedBox(height: 22),
          for (final g in goals)
            _OnboardingOptionCard(
              title: g.title,
              subtitle: g.subtitle,
              icon: g.icon,
              selected: _goal == g.id,
              onTap: () => setState(() => _goal = g.id),
            ),
        ],
      ),
    );
  }

  Widget _buildLevelStep(AppStrings s, AppThemeColors c) {
    final levels = [
      (
        id: 'zero',
        title: s.t('Начинаю с нуля', 'Starting from scratch'),
        subtitle: s.t(
          'Давно не занимался, хочу мягкий вход',
          'Haven’t trained in a while, gentle start',
        ),
        icon: Icons.spa_outlined,
        minutes: 5,
      ),
      (
        id: 'beginner',
        title: s.t('Возвращаюсь в форму', 'Getting back in shape'),
        subtitle: s.t(
          'Иногда тренируюсь, нужен стабильный ритм',
          'Occasional workouts, want consistency',
        ),
        icon: Icons.trending_up_rounded,
        minutes: 10,
      ),
      (
        id: 'basic',
        title: s.t('Уверенная база', 'Solid foundation'),
        subtitle: s.t(
          'Готов к бодрым интервалам и нагрузке',
          'Ready for energetic sessions',
        ),
        icon: Icons.bolt_rounded,
        minutes: 15,
      ),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepHeaderGuidance(
            title: s.t('Ваш стартовый уровень', 'Your starting level'),
            subtitle: s.t(
              'Нагрузку и сложность упражнений можно менять в любой момент',
              'You can adjust intensity anytime',
            ),
          ),
          const SizedBox(height: 22),
          for (final lv in levels)
            _OnboardingOptionCard(
              title: lv.title,
              subtitle: lv.subtitle,
              icon: lv.icon,
              selected: _level == lv.id,
              onTap: () => setState(() {
                _level = lv.id;
                _dailyMinutes = lv.minutes;
              }),
            ),
        ],
      ),
    );
  }

  Widget _buildStreakModeStep(AppStrings s, AppThemeColors c) {
    final isWeekly = _streakMode == 'weekly';
    const dailyGoalOptions = [7, 14, 30, 60];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepHeaderGuidance(
            title: s.t(
              'Как считать ваш стрик?',
              'How should we track your streak?',
            ),
            subtitle: s.t(
              'Режим можно поменять в любой момент на вкладке «Цели»',
              'You can switch modes anytime in the Goals tab',
            ),
          ),
          const SizedBox(height: 22),

          _OnboardingOptionCard(
            title: s.t('Понедельный план', 'Weekly plan'),
            subtitle: s.t(
              'Тренируйтесь в удобные дни — выходные не сжигают стрик',
              'Train on your schedule — rest days never break your streak',
            ),
            icon: Icons.date_range_rounded,
            selected: isWeekly,
            onTap: () => setState(() => _streakMode = 'weekly'),
          ),
          _OnboardingOptionCard(
            title: s.t('Ежедневный стрик', 'Daily streak'),
            subtitle: s.t(
              'Классический челлендж: тренировка каждый день подряд',
              'Classic challenge: show up every single day in a row',
            ),
            icon: Icons.local_fire_department_rounded,
            selected: !isWeekly,
            onTap: () => setState(() => _streakMode = 'daily'),
          ),

          const SizedBox(height: 8),

          if (isWeekly)
            AppCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.t('Сколько тренировок в неделю?', 'Workouts per week'),
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (var n = 2; n <= 7; n++)
                        InkWell(
                          onTap: () =>
                              setState(() => _weeklyWorkoutsTarget = n),
                          customBorder: const CircleBorder(),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            width: 40,
                            height: 40,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _weeklyWorkoutsTarget == n
                                  ? c.primary
                                  : c.surfaceElevated,
                              border: Border.all(
                                color: _weeklyWorkoutsTarget == n
                                    ? c.primary
                                    : c.border,
                                width: _weeklyWorkoutsTarget == n ? 2 : 1,
                              ),
                              boxShadow: _weeklyWorkoutsTarget == n
                                  ? [
                                      BoxShadow(
                                        color: c.primary.withValues(alpha: 0.30),
                                        blurRadius: 10,
                                        offset: const Offset(0, 2),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Text(
                              '$n',
                              style: TextStyle(
                                color: _weeklyWorkoutsTarget == n
                                    ? Colors.white
                                    : c.textPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline_rounded,
                          size: 16, color: c.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.t(
                            'Считаем недели подряд: выполните $_weeklyWorkoutsTarget трен. в любые дни недели и заберите бонусный сундук.',
                            'Counts consecutive weeks: hit $_weeklyWorkoutsTarget workouts on any days to keep your streak and earn a bonus chest.',
                          ),
                          style: TextStyle(
                            color: c.textSecondary,
                            fontSize: 12.5,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            )
          else
            AppCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.t(
                      'Ваша первая цель дней подряд',
                      'Your first daily streak goal',
                    ),
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      for (var i = 0; i < dailyGoalOptions.length; i++) ...[
                        Expanded(
                          child: InkWell(
                            onTap: () => setState(
                              () => _dailyStreakTarget = dailyGoalOptions[i],
                            ),
                            borderRadius: BorderRadius.circular(12),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: _dailyStreakTarget == dailyGoalOptions[i]
                                    ? c.primary
                                    : c.surfaceElevated,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: _dailyStreakTarget ==
                                          dailyGoalOptions[i]
                                      ? c.primary
                                      : c.border,
                                  width: _dailyStreakTarget ==
                                          dailyGoalOptions[i]
                                      ? 1.8
                                      : 1,
                                ),
                              ),
                              child: Text(
                                s.t(
                                  '${dailyGoalOptions[i]} дн.',
                                  '${dailyGoalOptions[i]} d',
                                ),
                                style: TextStyle(
                                  color: _dailyStreakTarget ==
                                          dailyGoalOptions[i]
                                      ? Colors.white
                                      : c.textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (i < dailyGoalOptions.length - 1)
                          const SizedBox(width: 8),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.local_fire_department_rounded,
                        size: 16,
                        color: c.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.t(
                            'Тренируйтесь каждый день, чтобы закрыть серию в $_dailyStreakTarget дн. подряд и получить награду за веху.',
                            'Train every day to reach $_dailyStreakTarget days in a row and unlock your milestone reward.',
                          ),
                          style: TextStyle(
                            color: c.textSecondary,
                            fontSize: 12.5,
                            height: 1.35,
                          ),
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
  }
  String _recommendedCourseTitle(AppStrings s) {
    switch (_currentProfile.recommendedCourseId) {
      case 'morning_charge':
        return s.t('Утренний заряд', 'Morning Energy');
      case 'healthy_back':
        return s.t('Здоровая спина и осанка', 'Healthy Back & Posture');
      case 'quiet_cardio':
        return s.t('Тихое кардио без прыжков', 'Quiet Low-Impact Cardio');
      case 'starter_habit':
      default:
        return s.t('С нуля до привычки', 'Zero to Habit');
    }
  }

  Widget _buildPlanReadyCard(AppStrings s, AppThemeColors c) {
    final cadence = _streakMode == 'weekly'
        ? s.t(
            '$_weeklyWorkoutsTarget трен/нед · ~$_dailyMinutes мин',
            '$_weeklyWorkoutsTarget workouts/wk · ~$_dailyMinutes min',
          )
        : s.t(
            'Цель: $_dailyStreakTarget дн. подряд · ~$_dailyMinutes мин',
            'Goal: $_dailyStreakTarget-day streak · ~$_dailyMinutes min',
          );

    return AppCard(
      padding: const EdgeInsets.all(14),
      borderColor: c.primary.withValues(alpha: 0.45),
      backgroundColor: c.primary.withValues(alpha: 0.08),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: c.primary.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.auto_awesome_rounded, color: c.primary, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        s.t('Твой персональный план готов', 'Your personal plan is ready'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: c.success.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        s.t('День 1 бесплатно', 'Day 1 free'),
                        style: TextStyle(
                          color: c.success,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '${_recommendedCourseTitle(s)} · $cadence',
                  style: TextStyle(
                    color: c.textSecondary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReminderStep(AppStrings s, AppThemeColors c) {
    final presets = [
      (label: s.t('Утро', 'Morning'), time: const TimeOfDay(hour: 8, minute: 30)),
      (label: s.t('День', 'Midday'), time: const TimeOfDay(hour: 13, minute: 0)),
      (label: s.t('Вечер', 'Evening'), time: const TimeOfDay(hour: 19, minute: 30)),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StepHeaderGuidance(
            title: s.t('Напоминание о тренировке', 'Workout reminder'),
            subtitle: s.t(
              'Мягкий сигнал в удобное время поможет не пропустить занятие',
              'A gentle cue at your best time keeps you on track',
            ),
          ),
          const SizedBox(height: 16),
          _buildPlanReadyCard(s, c),
          const SizedBox(height: 14),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: Column(
              children: [
                Text(
                  s.t('ВРЕМЯ НАПОМИНАНИЯ', 'REMINDER TIME'),
                  style: TextStyle(
                    color: c.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: _pickReminderTime,
                  borderRadius: BorderRadius.circular(AppRadius.input),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    child: Column(
                      children: [
                        Text(
                          _formatTime(_reminderTime),
                          style: TextStyle(
                            fontSize: 48,
                            fontWeight: FontWeight.w700,
                            color: c.textPrimary,
                            letterSpacing: -1.0,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          s.t('НАЖМИТЕ, ЧТОБЫ ИЗМЕНИТЬ', 'TAP TO ADJUST'),
                          style: TextStyle(
                            color: c.primary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    for (var i = 0; i < presets.length; i++) ...[
                      Expanded(
                        child: _PresetPill(
                          label: presets[i].label,
                          selected:
                              _reminderTime.hour == presets[i].time.hour &&
                              _reminderTime.minute == presets[i].time.minute,
                          onTap: () =>
                              setState(() => _reminderTime = presets[i].time),
                        ),
                      ),
                      if (i < presets.length - 1) const SizedBox(width: 8),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            s.t(
              'Регулярность важнее идеальности. Время всегда можно поменять в настройках.',
              'Consistency is key. You can change this anytime in settings.',
            ),
            textAlign: TextAlign.center,
            style: TextStyle(color: c.textMuted, fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 14),
          Center(
            child: Text(
              s.t(
                'Продолжая, вы принимаете условия (12+):',
                'By continuing, you agree to our terms (12+):',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(color: c.textMuted, fontSize: 11.5),
            ),
          ),
          const SizedBox(height: 4),
          Center(
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 2,
              children: [
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(48, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => _openLegalUrl(
                    LegalConfig.privacyPolicyUrlForLocale(
                      Localizations.maybeLocaleOf(context),
                    ),
                  ),
                  child: Text(
                    s.t('Политика конфиденциальности', 'Privacy Policy'),
                    style: TextStyle(
                      color: c.textSecondary,
                      fontSize: 11.5,
                      decoration: TextDecoration.underline,
                      decorationColor: c.textSecondary,
                    ),
                  ),
                ),
                Text('·', style: TextStyle(color: c.textMuted)),
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(48, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => _openLegalUrl(
                    LegalConfig.termsOfUseUrlForLocale(
                      Localizations.maybeLocaleOf(context),
                    ),
                  ),
                  child: Text(
                    s.t('Условия использования', 'Terms of Use'),
                    style: TextStyle(
                      color: c.textSecondary,
                      fontSize: 11.5,
                      decoration: TextDecoration.underline,
                      decorationColor: c.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SlimProgressBar extends StatelessWidget {
  final double progress;
  final AppThemeColors c;

  const _SlimProgressBar({required this.progress, required this.c});

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDarkTheme;
    return Container(
      height: 5,
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.08)
            : c.surfaceElevated,
        borderRadius: BorderRadius.circular(999),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final targetWidth =
              (constraints.maxWidth * progress.clamp(0.0, 1.0));
          return Align(
            alignment: Alignment.centerLeft,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              width: targetWidth,
              height: 5,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: LinearGradient(
                  colors: [
                    Color.lerp(c.primary, Colors.white, 0.16) ?? c.primary,
                    c.primary,
                  ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: c.primary.withValues(alpha: isDark ? 0.38 : 0.22),
                    blurRadius: 8,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _StepHeaderGuidance extends StatelessWidget {
  final String title;
  final String subtitle;

  const _StepHeaderGuidance({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.w800,
            color: c.textPrimary,
            letterSpacing: -0.5,
            height: 1.18,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.surfaceElevated,
                border: Border.all(
                  color: c.primary.withValues(alpha: 0.50),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: c.primary.withValues(alpha: isDark ? 0.22 : 0.12),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: ClipOval(
                child: MascotCompanion(
                  pose: 'bear_icon',
                  size: 34,
                  animate: false,
                  fit: BoxFit.cover,
                  fallback: Icon(
                    Icons.pets_rounded,
                    size: 16,
                    color: c.primary,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                subtitle,
                style: TextStyle(
                  color: c.textSecondary,
                  fontSize: 13.5,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _OnboardingOptionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _OnboardingOptionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;

    final BoxDecoration decoration;
    if (isDark) {
      decoration = BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: selected
            ? LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  c.primary.withValues(alpha: 0.16),
                  c.surface.withValues(alpha: 0.94),
                ],
              )
            : null,
        color: selected ? null : c.surface,
        border: Border.all(
          color: selected
              ? c.primary.withValues(alpha: 0.80)
              : Colors.white.withValues(alpha: 0.09),
          width: selected ? 1.5 : 1,
        ),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: c.primary.withValues(alpha: 0.22),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ]
            : const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
      );
    } else {
      decoration = BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: selected
            ? LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  c.primary.withValues(alpha: 0.08),
                  c.surface,
                ],
              )
            : null,
        color: selected ? null : c.surface,
        border: Border.all(
          color: selected ? c.primary : c.border,
          width: selected ? 1.5 : 1,
        ),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: c.primary.withValues(alpha: 0.14),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
                const BoxShadow(
                  color: Color(0x0D0F172A),
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ]
            : const [
                BoxShadow(
                  color: Color(0x0A0F172A),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          splashColor: Colors.transparent,
          highlightColor: c.primary.withValues(alpha: 0.06),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
            decoration: decoration,
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(11),
                    color: selected
                        ? c.primary.withValues(alpha: isDark ? 0.22 : 0.12)
                        : c.surfaceElevated,
                    border: Border.all(
                      color: selected
                          ? c.primary.withValues(alpha: 0.35)
                          : c.border,
                    ),
                  ),
                  child: Icon(
                    icon,
                    size: 20,
                    color: selected ? c.primary : c.textSecondary,
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: c.textSecondary,
                          fontSize: 12.5,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? c.primary : Colors.transparent,
                    border: Border.all(
                      color: selected ? c.primary : c.border,
                      width: 1.5,
                    ),
                  ),
                  child: selected
                      ? const Icon(
                          Icons.check_rounded,
                          color: Colors.white,
                          size: 14,
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PresetPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _PresetPill({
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
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? c.primary.withValues(alpha: 0.12)
              : c.surfaceElevated,
          borderRadius: BorderRadius.circular(AppRadius.badge),
          border: Border.all(
            color: selected ? c.primary : c.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? c.primary : c.textSecondary,
            fontSize: 13,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}