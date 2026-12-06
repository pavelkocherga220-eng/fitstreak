import '../l10n/app_strings.dart';

import 'package:flutter/material.dart';

import '../models/user_profile.dart';
import '../services/analytics_service.dart';

/// Персонализированный 5-шаговый онбординг для новичков.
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
  static const int _totalSteps = 5;

  final PageController _pageController = PageController();
  int _step = 0;

  String _goal = 'habit';
  String _level = 'zero';
  final Set<String> _limitations = {};
  int _dailyMinutes = 5;
  TimeOfDay _reminderTime = const TimeOfDay(hour: 19, minute: 30);

  static const _goals = [
    (
      id: 'habit',
      title: 'Выработать привычку',
      subtitle: 'Короткие тренировки без стресса, чтобы не бросить',
      icon: Icons.local_fire_department,
    ),
    (
      id: 'morning',
      title: 'Утренняя зарядка',
      subtitle: 'Просыпаться за 4–5 минут и заряжаться энергией',
      icon: Icons.wb_sunny_outlined,
    ),
    (
      id: 'back',
      title: 'Здоровая спина',
      subtitle: 'Снять усталость после сидячей работы и укрепить кор',
      icon: Icons.accessibility_new,
    ),
    (
      id: 'cardio',
      title: 'Кардио без прыжков',
      subtitle: 'Тонус и выносливость дома — мягко для коленей',
      icon: Icons.directions_walk,
    ),
  ];

  static const _levels = [
    (
      id: 'zero',
      title: 'Полный ноль',
      subtitle: 'Давно не занимался(лась), хочу начать максимально мягко',
    ),
    (
      id: 'beginner',
      title: 'Иногда занимаюсь',
      subtitle: 'Делаю зарядку время от времени, нужна регулярность',
    ),
    (
      id: 'basic',
      title: 'Базовая форма',
      subtitle: 'Готов(а) к умеренным круговым и интервальным нагрузкам',
    ),
  ];

  static const _limitationOptions = [
    (id: 'knees', label: 'Беречь колени'),
    (id: 'back', label: 'Беречь поясницу'),
    (id: 'wrists', label: 'Беречь запястья'),
  ];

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
    limitations: Set.unmodifiable(_limitations),
    dailyMinutes: _dailyMinutes,
    onboardingCompleted: true,
  );

  String _courseTitleFor(String courseId) {
    switch (courseId) {
      case 'morning_charge':
        return 'Утренняя зарядка';
      case 'healthy_back':
        return 'Здоровая спина';
      case 'quiet_cardio':
        return 'Кардио без прыжков';
      case 'starter_habit':
      default:
        return 'С нуля к привычке';
    }
  }

  void _nextStep() {
    if (_step < _totalSteps - 1) {
      setState(() => _step++);
      _pageController.animateToPage(
        _step,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  void _prevStep() {
    if (_step > 0) {
      setState(() => _step--);
      _pageController.animateToPage(
        _step,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _pickReminderTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _reminderTime,
      builder: (context, child) => Theme(
        data: ThemeData.dark().copyWith(
          colorScheme: ColorScheme.dark(
            primary: widget.primaryColor,
            onPrimary: Colors.white,
            surface: const Color(0xFF1E1E1E),
            onSurface: Colors.white,
          ),
        ),
        child: child!,
      ),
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

  @override
  Widget build(BuildContext context) {
    final progress = (_step + 1) / _totalSteps;

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  if (_step > 0)
                    IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      onPressed: _prevStep,
                    )
                  else
                    const SizedBox(width: 48),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 8,
                        backgroundColor: Colors.grey[850],
                        valueColor: AlwaysStoppedAnimation<Color>(
                          widget.primaryColor,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '${_step + 1}/$_totalSteps',
                    style: const TextStyle(color: Colors.white54, fontSize: 13),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _buildGoalStep(),
                  _buildLevelStep(),
                  _buildLimitationsStep(),
                  _buildScheduleStep(),
                  _buildSummaryStep(),
                ],
              ),
            ),
            if (_step < _totalSteps - 1)
              Padding(
                padding: const EdgeInsets.all(24),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _nextStep,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: widget.primaryColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Далее',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildGoalStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Какая у вас главная цель?',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Подберём первый курс так, чтобы было легко втянуться.',
            style: TextStyle(color: Colors.white60, fontSize: 14),
          ),
          const SizedBox(height: 24),
          for (final g in _goals)
            _OptionCard(
              title: g.title,
              subtitle: g.subtitle,
              icon: g.icon,
              selected: _goal == g.id,
              primaryColor: widget.primaryColor,
              onTap: () => setState(() => _goal = g.id),
            ),
        ],
      ),
    );
  }

  Widget _buildLevelStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Какой у вас сейчас уровень?',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Честный ответ поможет не перегореть в первую неделю.',
            style: TextStyle(color: Colors.white60, fontSize: 14),
          ),
          const SizedBox(height: 24),
          for (final lvl in _levels)
            _OptionCard(
              title: lvl.title,
              subtitle: lvl.subtitle,
              selected: _level == lvl.id,
              primaryColor: widget.primaryColor,
              onTap: () => setState(() => _level = lvl.id),
            ),
        ],
      ),
    );
  }

  Widget _buildLimitationsStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Есть ли зоны, которые нужно беречь?',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Можно выбрать несколько вариантов или пропустить этот шаг.',
            style: TextStyle(color: Colors.white60, fontSize: 14),
          ),
          const SizedBox(height: 24),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final opt in _limitationOptions)
                FilterChip(
                  label: Text(opt.label),
                  selected: _limitations.contains(opt.id),
                  selectedColor: widget.primaryColor.withValues(alpha: 0.3),
                  checkmarkColor: widget.primaryColor,
                  backgroundColor: const Color(0xFF1E1E1E),
                  labelStyle: TextStyle(
                    color: _limitations.contains(opt.id)
                        ? Colors.white
                        : Colors.white70,
                    fontWeight: FontWeight.w600,
                  ),
                  side: BorderSide(
                    color: _limitations.contains(opt.id)
                        ? widget.primaryColor
                        : Colors.grey[800]!,
                  ),
                  onSelected: (selected) {
                    setState(() {
                      if (selected) {
                        _limitations.add(opt.id);
                      } else {
                        _limitations.remove(opt.id);
                      }
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF1E1E1E),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.grey[850]!),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline, color: Colors.lightBlueAccent),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Во время любой тренировки вы сможете в один клик заменить сложное упражнение на облегчённый вариант.',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScheduleStep() {
    final timeStr =
        '${_reminderTime.hour.toString().padLeft(2, '0')}:${_reminderTime.minute.toString().padLeft(2, '0')}';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Сколько времени готовы уделять?',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Даже 5 минут в день формируют устойчивую привычку.',
            style: TextStyle(color: Colors.white60, fontSize: 14),
          ),
          const SizedBox(height: 20),
          Row(
            children: [5, 10, 15].map((min) {
              final selected = _dailyMinutes == min;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: SizedBox(
                      width: double.infinity,
                      child: Text('$min мин', textAlign: TextAlign.center),
                    ),
                    selected: selected,
                    selectedColor: widget.primaryColor,
                    backgroundColor: const Color(0xFF1E1E1E),
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : Colors.white70,
                      fontWeight: FontWeight.bold,
                    ),
                    onSelected: (_) => setState(() => _dailyMinutes = min),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 32),
          const Text(
            'Когда удобно напомнить о тренировке?',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          ListTile(
            tileColor: const Color(0xFF1E1E1E),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: Colors.grey[800]!),
            ),
            leading: Icon(
              Icons.notifications_active,
              color: widget.primaryColor,
            ),
            title: const Text(
              'Ежедневное напоминание',
              style: TextStyle(color: Colors.white),
            ),
            trailing: Text(
              timeStr,
              style: TextStyle(
                color: widget.primaryColor,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            onTap: _pickReminderTime,
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryStep() {
    final profile = _currentProfile;
    final courseTitle = _courseTitleFor(profile.recommendedCourseId);
    final timeStr =
        '${_reminderTime.hour.toString().padLeft(2, '0')}:${_reminderTime.minute.toString().padLeft(2, '0')}';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(Icons.rocket_launch, size: 64, color: widget.primaryColor),
          const SizedBox(height: 16),
          Text(
            AppStrings.of(context).t('Ваш план готов!', 'Your plan is ready!'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Начните с короткой 2-минутной разминки прямо сейчас, чтобы зажечь свой первый огонёк стрика.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, fontSize: 14),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF1E1E1E),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: widget.primaryColor.withValues(alpha: 0.6),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppStrings.of(context)
                      .t('Рекомендуемый курс', 'Recommended course'),
                  style: TextStyle(
                    color: widget.primaryColor,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  courseTitle,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(
                      Icons.timer_outlined,
                      size: 18,
                      color: Colors.white60,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      AppStrings.of(context).t(
                        '~$_dailyMinutes мин в день',
                        '~$_dailyMinutes min/day',
                      ),
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(width: 16),
                    const Icon(
                      Icons.notifications_none,
                      size: 18,
                      color: Colors.white60,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      AppStrings.of(context)
                          .t('Напоминание в $timeStr', 'Reminder at $timeStr'),
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
          ElevatedButton.icon(
            onPressed: () => _finish(startIntroWorkout: true),
            icon: const Icon(Icons.play_arrow),
            label: Text(
              AppStrings.of(context)
                  .t('Начать 2-минутную разминку', 'Start 2-min warm-up'),
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: widget.primaryColor,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => _finish(startIntroWorkout: false),
            child: Text(
              AppStrings.of(context)
                  .t('Перейти на главный экран', 'Go to home screen'),
              style: TextStyle(color: Colors.white70),
            ),
          ),
        ],
      ),
    );
  }
}

class _OptionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData? icon;
  final bool selected;
  final Color primaryColor;
  final VoidCallback onTap;

  const _OptionCard({
    required this.title,
    required this.subtitle,
    this.icon,
    required this.selected,
    required this.primaryColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: selected
              ? primaryColor.withValues(alpha: 0.18)
              : const Color(0xFF1E1E1E),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? primaryColor : Colors.grey[850]!,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, color: selected ? primaryColor : Colors.white54),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(color: Colors.white60, fontSize: 13),
                  ),
                ],
              ),
            ),
            Icon(
              selected ? Icons.check_circle : Icons.radio_button_unchecked,
              color: selected ? primaryColor : Colors.grey,
            ),
          ],
        ),
      ),
    );
  }
}
