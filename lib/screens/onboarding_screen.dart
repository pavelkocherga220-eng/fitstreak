import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/user_profile.dart';
import '../services/analytics_service.dart';
import '../theme/app_theme.dart';

/// Быстрый 3-шаговый онбординг для новичков в единой дизайн-системе FitStreak.
class OnboardingScreen extends StatefulWidget {
  final Color primaryColor;
  final void Function({
    required UserProfile profile,
    required TimeOfDay reminderTime,
    required bool startIntroWorkout,
  })
  onCompleted;

  const OnboardingScreen({
    super.key,
    required this.primaryColor,
    required this.onCompleted,
  });

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const int _totalSteps = 3;

  final PageController _pageController = PageController();
  int _step = 0;

  String _goal = 'habit';
  String _level = 'zero';
  int _dailyMinutes = 5;
  TimeOfDay _reminderTime = const TimeOfDay(hour: 8, minute: 30);

  @override
  void initState() {
    super.initState();
    AnalyticsService.logOnboardingStarted();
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
    onboardingCompleted: true,
  );

  void _nextStep() {
    if (_step < _totalSteps - 1) {
      setState(() => _step++);
      _pageController.animateToPage(
        _step,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
      );
    }
  }

  void _prevStep() {
    if (_step > 0) {
      setState(() => _step--);
      _pageController.animateToPage(
        _step,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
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

    return Scaffold(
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
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 5,
                        backgroundColor: c.surfaceElevated,
                        valueColor: AlwaysStoppedAnimation<Color>(c.primary),
                      ),
                    ),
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
                    ElevatedButton(
                      onPressed: _nextStep,
                      child: Text(s.t('Продолжить', 'Continue')),
                    )
                  else ...[
                    ElevatedButton(
                      onPressed: () => _finish(startIntroWorkout: false),
                      child: Text(s.t('Начать мой план', 'Start My Plan')),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => _finish(startIntroWorkout: true),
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
          'Low-impact stamina at home',
        ),
        icon: Icons.bolt_rounded,
      ),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.t('Какая у вас цель?', 'What is your goal?'),
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            s.t(
              'Выберите то, что важнее всего прямо сейчас',
              'Choose what matters most to you',
            ),
            style: TextStyle(color: c.textSecondary, fontSize: 14),
          ),
          const SizedBox(height: 24),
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
        minutes: 5,
        title: s.t('Новичок', 'Beginner'),
        subtitle: s.t(
          '5–10 мин/день · Опыт не нужен',
          '5–10 min/day · Zero experience needed',
        ),
        icon: Icons.signal_cellular_alt_1_bar_rounded,
      ),
      (
        id: 'beginner',
        minutes: 10,
        title: s.t('Возвращаюсь в форму', 'Returning'),
        subtitle: s.t(
          '10–15 мин/день · Восстанавливаю ритм',
          '10–15 min/day · Getting back on track',
        ),
        icon: Icons.history_rounded,
      ),
      (
        id: 'basic',
        minutes: 15,
        title: s.t('Активный', 'Active'),
        subtitle: s.t(
          '15–20 мин/день · Готов к нагрузке',
          '15–20 min/day · Ready to push harder',
        ),
        icon: Icons.keyboard_double_arrow_up_rounded,
      ),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.t('Ваш стартовый уровень?', 'Your starting level?'),
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            s.t(
              'Мы подстроим ежедневный темп под вас',
              'We will adapt your daily pace',
            ),
            style: TextStyle(color: c.textSecondary, fontSize: 14),
          ),
          const SizedBox(height: 24),
          for (final lvl in levels)
            _OnboardingOptionCard(
              title: lvl.title,
              subtitle: lvl.subtitle,
              icon: lvl.icon,
              selected: _level == lvl.id,
              onTap: () => setState(() {
                _level = lvl.id;
                _dailyMinutes = lvl.minutes;
              }),
            ),
        ],
      ),
    );
  }

  Widget _buildReminderStep(AppStrings s, AppThemeColors c) {
    final presets = [
      (
        label: s.t('Утро', 'Morning'),
        time: const TimeOfDay(hour: 8, minute: 30),
      ),
      (
        label: s.t('День', 'Afternoon'),
        time: const TimeOfDay(hour: 13, minute: 30),
      ),
      (
        label: s.t('Вечер', 'Evening'),
        time: const TimeOfDay(hour: 19, minute: 30),
      ),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.t('Ежедневное напоминание', 'Daily reminder'),
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            s.t(
              'Короткие шаги каждый день создают крепкий стрик',
              'Small daily steps build lasting streaks',
            ),
            style: TextStyle(color: c.textSecondary, fontSize: 14),
          ),
          const SizedBox(height: 28),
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
        ],
      ),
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        borderColor: selected ? c.primary : c.border,
        backgroundColor: selected
            ? c.primary.withValues(alpha: 0.08)
            : c.surface,
        child: Row(
          children: [
            Icon(icon, size: 22, color: selected ? c.primary : c.textSecondary),
            const SizedBox(width: 14),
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
                    style: TextStyle(color: c.textSecondary, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (selected) Icon(Icons.check_rounded, color: c.primary, size: 20),
          ],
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
