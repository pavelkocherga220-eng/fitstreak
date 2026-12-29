import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/store_config.dart';
import '../l10n/app_strings.dart';
import '../models/course.dart';
import '../models/workout_lesson.dart';
import '../models/workout_session.dart';
import '../models/workout_type.dart';
import '../providers/course_provider.dart';
import '../providers/streak_provider.dart';
import '../services/paywall_helper.dart';
import '../services/paywall_navigator.dart';
import '../services/review_service.dart';
import '../services/subscription_service.dart';
import '../theme/app_theme.dart';
import '../widgets/muscle_map_widget.dart';
import 'workout_player_screen.dart';

enum _AnalyticsPeriod { week, month, all }

class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  _AnalyticsPeriod _period = _AnalyticsPeriod.month;
  late DateTime _calendarMonth;
  DateTime? _selectedDate;
  String _selectedTypeFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _calendarMonth = DateTime(now.year, now.month, 1);
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  DateTime _dayOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  List<WorkoutSession> _filterByPeriod(List<WorkoutSession> all) {
    final now = DateTime.now();
    final today = _dayOnly(now);
    switch (_period) {
      case _AnalyticsPeriod.week:
        final cutoff = today.subtract(const Duration(days: 6));
        return all.where((s) => !_dayOnly(s.date).isBefore(cutoff)).toList();
      case _AnalyticsPeriod.month:
        final cutoff = today.subtract(const Duration(days: 29));
        return all.where((s) => !_dayOnly(s.date).isBefore(cutoff)).toList();
      case _AnalyticsPeriod.all:
        return all;
    }
  }

  /// Процент изменения минут относительно предыдущего аналогичного периода.
  int? _calcMinutesGrowthPercent(List<WorkoutSession> all) {
    if (_period == _AnalyticsPeriod.all) return null;
    final now = DateTime.now();
    final today = _dayOnly(now);
    final spanDays = _period == _AnalyticsPeriod.week ? 7 : 30;
    final currStart = today.subtract(Duration(days: spanDays - 1));
    final prevStart = currStart.subtract(Duration(days: spanDays));

    int currSec = 0;
    int prevSec = 0;
    for (final s in all) {
      final d = _dayOnly(s.date);
      if (!d.isBefore(currStart)) {
        currSec += s.durationSeconds;
      } else if (!d.isBefore(prevStart) && d.isBefore(currStart)) {
        prevSec += s.durationSeconds;
      }
    }
    if (prevSec <= 0 || currSec <= 0) return null;
    return (((currSec - prevSec) / prevSec) * 100).round();
  }

  Map<String, int> _computeWorkloadBalance(
    List<WorkoutSession> sessions,
    CourseCatalog? catalog,
  ) {
    final weights = <String, double>{
      'legs': 0,
      'core': 0,
      'upper': 0,
      'back': 0,
      'cardio': 0,
    };

    for (final session in sessions) {
      if (session.exerciseIds.isNotEmpty && catalog != null) {
        for (final exId in session.exerciseIds) {
          final mg = (catalog.exerciseById(exId)?.muscleGroup ?? '').toLowerCase();
          final key = '$exId $mg'.toLowerCase();
          if (key.contains('кардио') ||
              key.contains('cardio') ||
              key.contains('burpee') ||
              key.contains('climber') ||
              key.contains('jack') ||
              key.contains('march')) {
            weights['cardio'] = weights['cardio']! + 1;
          } else if (key.contains('ног') ||
              key.contains('ягодиц') ||
              key.contains('икр') ||
              key.contains('бедр') ||
              key.contains('leg') ||
              key.contains('glute') ||
              key.contains('squat') ||
              key.contains('lunge') ||
              key.contains('calf')) {
            weights['legs'] = weights['legs']! + 1;
          } else if (key.contains('груд') ||
              key.contains('плеч') ||
              key.contains('трицепс') ||
              key.contains('рук') ||
              key.contains('chest') ||
              key.contains('shoulder') ||
              key.contains('tricep') ||
              key.contains('pushup') ||
              key.contains('dip')) {
            weights['upper'] = weights['upper']! + 1;
          } else if (key.contains('спин') ||
              key.contains('позвоноч') ||
              key.contains('шея') ||
              key.contains('растяж') ||
              key.contains('гибк') ||
              key.contains('back') ||
              key.contains('spine') ||
              key.contains('stretch') ||
              key.contains('pose') ||
              key.contains('cat_cow')) {
            weights['back'] = weights['back']! + 1;
          } else {
            weights['core'] = weights['core']! + 1;
          }
        }
      } else {
        final t = session.type.toLowerCase();
        if (t.contains('кардио') || t.contains('cardio')) {
          weights['cardio'] = weights['cardio']! + 3;
          weights['legs'] = weights['legs']! + 1;
        } else if (t.contains('йог') ||
            t.contains('yoga') ||
            t.contains('растяж') ||
            t.contains('stretch')) {
          weights['back'] = weights['back']! + 3;
          weights['core'] = weights['core']! + 1;
        } else {
          weights['legs'] = weights['legs']! + 1.5;
          weights['upper'] = weights['upper']! + 1.5;
          weights['core'] = weights['core']! + 1;
        }
      }
    }

    final total = weights.values.fold<double>(0, (a, b) => a + b);
    if (total <= 0) {
      return const {'legs': 0, 'core': 0, 'upper': 0, 'back': 0, 'cardio': 0};
    }

    final rounded = weights.map((k, v) => MapEntry(k, ((v / total) * 100).round()));
    final sum = rounded.values.fold<int>(0, (a, b) => a + b);
    if (sum > 0 && sum != 100) {
      final topKey = rounded.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
      rounded[topKey] = (rounded[topKey]! + (100 - sum)).clamp(0, 100);
    }
    return rounded;
  }

  String _formatDurationShort(int seconds, AppStrings s) {
    final mins = (seconds / 60).round().clamp(1, 9999);
    if (seconds == 0) return s.t('0 мин', '0 min');
    if (mins >= 60) {
      final h = mins ~/ 60;
      final m = mins % 60;
      return m == 0 ? s.t('$h ч', '${h}h') : s.t('$h ч $m м', '${h}h ${m}m');
    }
    return s.t('$mins мин', '$mins min');
  }

  String _formatNumber(int value) {
    final str = value.toString();
    final buf = StringBuffer();
    for (var i = 0; i < str.length; i++) {
      final left = str.length - i;
      if (i > 0 && left % 3 == 0) buf.write(' ');
      buf.write(str[i]);
    }
    return buf.toString();
  }

  String _monthTitle(DateTime dt, AppStrings s) {
    const ruMonths = [
      'Январь',
      'Февраль',
      'Март',
      'Апрель',
      'Май',
      'Июнь',
      'Июль',
      'Август',
      'Сентябрь',
      'Октябрь',
      'Ноябрь',
      'Декабрь',
    ];
    const enMonths = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    final name = s.isEn ? enMonths[dt.month - 1] : ruMonths[dt.month - 1];
    return '$name ${dt.year}';
  }

  String _formatSessionDate(DateTime dt, AppStrings s) {
    final now = DateTime.now();
    final today = _dayOnly(now);
    final target = _dayOnly(dt);
    final diff = today.difference(target).inDays;
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    if (diff == 0) return s.t('Сегодня, $hh:$mm', 'Today, $hh:$mm');
    if (diff == 1) return s.t('Вчера, $hh:$mm', 'Yesterday, $hh:$mm');
    const ruShort = [
      'янв', 'фев', 'мар', 'апр', 'май', 'июн',
      'июл', 'авг', 'сен', 'окт', 'ноя', 'дек',
    ];
    const enShort = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final mon = s.isEn ? enShort[dt.month - 1] : ruShort[dt.month - 1];
    return '${dt.day} $mon, $hh:$mm';
  }

  String _normalizeFilterKey(String raw) {
    final known = WorkoutType.tryFromKey(raw);
    return known != null ? known.id : raw.trim().toLowerCase();
  }

  List<({String key, String label})> _buildFilterOptions(
    AppStrings s,
    Set<String> customWorkoutTypes,
    List<WorkoutSession> sessions,
  ) {
    final options = <({String key, String label})>[
      (key: 'ALL', label: s.t('Все', 'All')),
    ];
    final seen = <String>{'ALL'};

    void addRaw(String raw) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return;
      final key = _normalizeFilterKey(trimmed);
      if (seen.add(key)) {
        options.add((key: key, label: s.workoutType(trimmed)));
      }
    }

    for (final t in WorkoutType.values) {
      addRaw(t.id);
    }
    for (final t in customWorkoutTypes) {
      addRaw(t);
    }
    for (final session in sessions) {
      addRaw(session.type);
    }
    return options;
  }

  IconData _iconForType(String type) {
    switch (WorkoutType.tryFromKey(type)) {
      case WorkoutType.cardio:
        return Icons.directions_run_rounded;
      case WorkoutType.yoga:
        return Icons.self_improvement_rounded;
      case WorkoutType.stretch:
        return Icons.accessibility_new_rounded;
      case WorkoutType.strength:
      case null:
        return Icons.fitness_center_rounded;
    }
  }

  Future<void> _confirmDeleteSession(WorkoutSession session) async {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(color: c.border),
        ),
        title: Text(
          s.t('Удалить запись?', 'Delete workout?'),
          style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700),
        ),
        content: Text(
          s.t(
            'Тренировка будет удалена из истории, а статистика и XP пересчитаются.',
            'This workout will be removed from history and your stats & XP will be recalculated.',
          ),
          style: TextStyle(color: c.textSecondary, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.t('Отмена', 'Cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: c.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.t('Удалить', 'Delete')),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await ref.read(streakProvider.notifier).deleteSession(session);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              s.t('Запись удалена из истории', 'Workout removed from history'),
            ),
          ),
        );
      }
    }
  }

  void _openSessionDetails(WorkoutSession session, CourseCatalog? catalog) {
    final s = AppStrings.of(context);
    final c = context.appColors;

    final WorkoutLesson? linkedLesson =
        (session.lessonId != null && catalog != null)
            ? catalog.lessonById(session.lessonId!)
            : null;
    final Course? linkedCourse =
        (session.courseId != null && catalog != null)
            ? catalog.courseById(session.courseId!)
            : null;

    final displayTitle = (session.title != null && session.title!.isNotEmpty)
        ? session.title!
        : (linkedLesson?.title ?? s.workoutType(session.type));

    final exIds = session.exerciseIds.isNotEmpty
        ? session.exerciseIds
        : (linkedLesson?.steps.map((e) => e.exerciseId).toSet().toList() ??
            const <String>[]);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: c.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayTitle,
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          linkedCourse != null
                              ? '${linkedCourse.title} · ${_formatSessionDate(session.date, s)}'
                              : '${s.workoutType(session.type)} · ${_formatSessionDate(session.date, s)}',
                          style: TextStyle(
                            color: linkedCourse != null
                                ? c.primary
                                : c.textSecondary,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: s.t('Удалить запись', 'Delete entry'),
                    onPressed: () async {
                      Navigator.pop(sheetCtx);
                      await _confirmDeleteSession(session);
                    },
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      color: c.danger,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // 3 мини-плашки статистики
              Row(
                children: [
                  Expanded(
                    child: _DetailStatPill(
                      icon: Icons.schedule_rounded,
                      iconColor: c.textSecondary,
                      label: _formatDurationShort(session.durationSeconds, s),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _DetailStatPill(
                      icon: Icons.repeat_rounded,
                      iconColor: c.textSecondary,
                      label: s.t(
                        '${session.laps} ${_lapsWordRu(session.laps)}',
                        '${session.laps} ${session.laps == 1 ? 'round' : 'rounds'}',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _DetailStatPill(
                      icon: Icons.local_fire_department_rounded,
                      iconColor: c.primary,
                      label: '+${session.xpEarned} XP',
                      highlightText: true,
                    ),
                  ),
                ],
              ),

              if (session.note != null &&
                  session.note!.isNotEmpty &&
                  !session.note!.startsWith('Урок:') &&
                  !session.note!.startsWith('Lesson:')) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: c.surfaceElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: c.border),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.notes_rounded,
                          size: 18, color: c.textSecondary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          session.note!,
                          style: TextStyle(color: c.textPrimary, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              if (exIds.isNotEmpty && catalog != null) ...[
                const SizedBox(height: 16),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 240),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: exIds.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final exId = exIds[i];
                      final ex = catalog.exerciseById(exId);
                      final stepInfo = linkedLesson?.steps
                          .where((st) => st.exerciseId == exId)
                          .firstOrNull;
                      final sub = stepInfo != null
                          ? s.t(
                              '${stepInfo.workSeconds} сек · ${linkedLesson!.laps} ${_setsWordRu(linkedLesson.laps)}',
                              '${stepInfo.workSeconds}s · ${linkedLesson.laps} sets',
                            )
                          : (ex?.muscleGroup ?? '');
                      return Row(
                        children: [
                          _ExerciseThumb(exerciseId: exId),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  ex?.name ?? exId,
                                  style: TextStyle(
                                    color: c.textPrimary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (sub.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    sub,
                                    style: TextStyle(
                                      color: c.textSecondary,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],

              if (linkedLesson != null && catalog != null) ...[
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  onPressed: () async {
                    Navigator.pop(sheetCtx);
                    final completed = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => WorkoutPlayerScreen(
                          lesson: linkedLesson,
                          catalog: catalog,
                          primaryColor: AppColors.primary,
                          secondaryColor: AppColors.success,
                        ),
                      ),
                    );
                    if (completed == true && mounted) {
                      await maybeShowPostFirstWorkoutPaywall(context, ref);
                      if (mounted) {
                        await ReviewService.maybeShowPendingSoftReview(
                          context,
                          storeConfig: ref.read(storeConfigProvider),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.play_arrow_rounded, size: 22),
                  label: Text(s.t('Повторить тренировку', 'Repeat Workout')),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _lapsWordRu(int n) {
    if (n % 10 == 1 && n % 100 != 11) return 'круг';
    if (n % 10 >= 2 && n % 10 <= 4 && (n % 100 < 10 || n % 100 >= 20)) {
      return 'круга';
    }
    return 'кругов';
  }

  String _setsWordRu(int n) {
    if (n % 10 == 1 && n % 100 != 11) return 'подход';
    if (n % 10 >= 2 && n % 10 <= 4 && (n % 100 < 10 || n % 100 >= 20)) {
      return 'подхода';
    }
    return 'подходов';
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final state = ref.watch(streakProvider);
    final hasProAccess = ref.watch(hasProAccessProvider);
    final catalog = ref.watch(courseCatalogProvider).valueOrNull;

    final allSessions = [...state.sessions]
      ..sort((a, b) => b.date.compareTo(a.date));
    final periodSessions = _filterByPeriod(allSessions);

    final periodCount = _period == _AnalyticsPeriod.all
        ? math.max(state.totalWorkoutsCompleted, periodSessions.length)
        : periodSessions.length;
    final periodSeconds = _period == _AnalyticsPeriod.all
        ? math.max(
            state.totalSecondsSpent,
            periodSessions.fold<int>(0, (acc, e) => acc + e.durationSeconds),
          )
        : periodSessions.fold<int>(0, (acc, e) => acc + e.durationSeconds);
    final periodXp = _period == _AnalyticsPeriod.all
        ? state.xp
        : periodSessions.fold<int>(0, (acc, e) => acc + e.xpEarned);

    final growthPct = _calcMinutesGrowthPercent(allSessions);
    final balance = _computeWorkloadBalance(periodSessions, catalog);

    final filterOptions = _buildFilterOptions(
      s,
      state.customWorkoutTypes,
      allSessions,
    );
    final activeFilter = filterOptions.any((f) => f.key == _selectedTypeFilter)
        ? _selectedTypeFilter
        : 'ALL';

    // Фильтрация ленты истории (по дню календаря + по нормализованному типу)
    final filteredHistory = allSessions.where((item) {
      if (_selectedDate != null && !_sameDay(item.date, _selectedDate!)) {
        return false;
      }
      if (activeFilter != 'ALL' &&
          _normalizeFilterKey(item.type) != activeFilter) {
        return false;
      }
      return true;
    }).toList();

    // Группировка ленты по месяцам
    final grouped = <String, List<WorkoutSession>>{};
    for (final item in filteredHistory) {
      final key = _monthTitle(item.date, s);
      grouped.putIfAbsent(key, () => []).add(item);
    }

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        title: Text(s.t('Аналитика', 'Analytics')),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: c.border),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          // 1. Переключатель периода (Неделя / Месяц / Всё)
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: c.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _PeriodPill(
                    label: s.t('Неделя', 'Week'),
                    selected: _period == _AnalyticsPeriod.week,
                    onTap: () =>
                        setState(() => _period = _AnalyticsPeriod.week),
                  ),
                ),
                Expanded(
                  child: _PeriodPill(
                    label: s.t('Месяц', 'Month'),
                    selected: _period == _AnalyticsPeriod.month,
                    onTap: () =>
                        setState(() => _period = _AnalyticsPeriod.month),
                  ),
                ),
                Expanded(
                  child: _PeriodPill(
                    label: s.t('Всё', 'All'),
                    selected: _period == _AnalyticsPeriod.all,
                    onTap: () => setState(() => _period = _AnalyticsPeriod.all),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 2. Три KPI-карточки
          Row(
            children: [
              Expanded(
                child: _KpiCard(
                  value: '$periodCount',
                  label: s.t('тренировок', 'workouts'),
                  icon: Icons.event_available_rounded,
                  iconColor: c.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _KpiCard(
                  value: '${(periodSeconds / 60).round()} ${s.t('мин', 'min')}',
                  label: s.t('время', 'time'),
                  badgeText: growthPct != null
                      ? '${growthPct >= 0 ? '+' : ''}$growthPct%'
                      : null,
                  badgePositive: (growthPct ?? 0) >= 0,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _KpiCard(
                  value: '${_formatNumber(periodXp)} XP',
                  label: s.t('опыт', 'xp'),
                  icon: Icons.local_fire_department_rounded,
                  iconColor: c.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 3. Интерактивный календарь активности (Heatmap)
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.t('Активность', 'Activity'),
                            style: TextStyle(
                              color: c.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _monthTitle(_calendarMonth, s),
                            style: TextStyle(
                              color: c.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() {
                        _calendarMonth = DateTime(
                          _calendarMonth.year,
                          _calendarMonth.month - 1,
                          1,
                        );
                      }),
                      icon: Icon(
                        Icons.chevron_left_rounded,
                        color: c.textSecondary,
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        final now = DateTime.now();
                        final next = DateTime(
                          _calendarMonth.year,
                          _calendarMonth.month + 1,
                          1,
                        );
                        if (!next.isAfter(DateTime(now.year, now.month, 1))) {
                          setState(() => _calendarMonth = next);
                        }
                      },
                      icon: Icon(
                        Icons.chevron_right_rounded,
                        color: c.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _MonthlyHeatmapGrid(
                  month: _calendarMonth,
                  sessions: allSessions,
                  selectedDate: _selectedDate,
                  onSelectDate: (date) {
                    setState(() {
                      if (_selectedDate != null &&
                          _sameDay(_selectedDate!, date)) {
                        _selectedDate = null;
                      } else {
                        _selectedDate = date;
                      }
                    });
                  },
                ),
                const SizedBox(height: 14),
                Text(
                  s.t(
                    'Текущий стрик: ${s.streakShort(state.streakCount, isWeekly: state.isWeeklyStreak)} · Рекорд: ${s.streakShort(state.maxStreak, isWeekly: state.isWeeklyStreak)}',
                    'Current streak: ${s.streakShort(state.streakCount, isWeekly: state.isWeeklyStreak)} · Record: ${s.streakShort(state.maxStreak, isWeekly: state.isWeeklyStreak)}',
                  ),
                  style: TextStyle(color: c.textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 4. Баланс нагрузки по группам мышц
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.t('Баланс нагрузки', 'Workload Balance'),
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  s.t(
                    'Фокус тренировок по группам мышц',
                    'Training focus by muscle group',
                  ),
                  style: TextStyle(color: c.textSecondary, fontSize: 12),
                ),
                if (!hasProAccess) ...[
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: c.surfaceElevated,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: c.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.lock_outline_rounded,
                              size: 18,
                              color: c.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                s.t(
                                  'Детальный баланс мышц и тренды доступны в FitStreak Pro',
                                  'Detailed muscle balance and trends are available in FitStreak Pro',
                                ),
                                style: TextStyle(
                                  color: c.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: () => PaywallNavigator.open(
                            context,
                            ref,
                            trigger: PaywallTrigger.advancedAnalytics,
                          ),
                          child: Text(
                            s.t(
                              'Открыть в FitStreak Pro',
                              'Unlock in FitStreak Pro',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                if (periodSessions.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Builder(
                    builder: (_) {
                      final heat = MuscleMapAnalyzer.profileForSessions(
                        periodSessions,
                        catalog,
                      );
                      return Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          color: c.bg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: c.border),
                        ),
                        child: AnatomicalMuscleMap(
                          primaryRegions: heat.primary,
                          secondaryRegions: heat.secondary,
                          figureHeight: 146,
                        ),
                      );
                    },
                  ),
                ],
                const SizedBox(height: 16),
                _WorkloadBarRow(
                  icon: Icons.directions_walk_rounded,
                  label: s.t('Ноги и ягодицы', 'Legs & Glutes'),
                  percent: balance['legs'] ?? 0,
                ),
                const SizedBox(height: 12),
                _WorkloadBarRow(
                  icon: Icons.shield_outlined,
                  label: s.t('Кор и пресс', 'Core & Abs'),
                  percent: balance['core'] ?? 0,
                ),
                const SizedBox(height: 12),
                _WorkloadBarRow(
                  icon: Icons.fitness_center_rounded,
                  label: s.t('Грудь и руки', 'Upper Body'),
                  percent: balance['upper'] ?? 0,
                ),
                const SizedBox(height: 12),
                _WorkloadBarRow(
                  icon: Icons.accessibility_new_rounded,
                  label: s.t('Спина и гибкость', 'Back & Mobility'),
                  percent: balance['back'] ?? 0,
                ),
                const SizedBox(height: 12),
                _WorkloadBarRow(
                  icon: Icons.favorite_border_rounded,
                  label: s.t('Кардио', 'Cardio'),
                  percent: balance['cardio'] ?? 0,
                ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),

          // 5. Живая история тренировок
          Row(
            children: [
              Expanded(
                child: Text(
                  s.t('История тренировок', 'Workout History'),
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (_selectedDate != null)
                InputChip(
                  label: Text(
                    '${_selectedDate!.day.toString().padLeft(2, '0')}.${_selectedDate!.month.toString().padLeft(2, '0')}',
                    style: TextStyle(
                      color: c.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  deleteIcon: Icon(Icons.close_rounded,
                      size: 16, color: c.primary),
                  onDeleted: () => setState(() => _selectedDate = null),
                  backgroundColor: c.primary.withValues(alpha: 0.14),
                  side: BorderSide(color: c.primary.withValues(alpha: 0.4)),
                ),
            ],
          ),
          const SizedBox(height: 12),

          // Фильтр-чипы по типу
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final f in filterOptions) ...[
                  _FilterChipPill(
                    label: f.label,
                    selected: activeFilter == f.key,
                    onTap: () => setState(() => _selectedTypeFilter = f.key),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          if (filteredHistory.isEmpty)
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
              child: Column(
                children: [
                  Icon(Icons.history_rounded, size: 36, color: c.textMuted),
                  const SizedBox(height: 10),
                  Text(
                    _selectedDate != null
                        ? s.t(
                            'В этот день тренировок не было',
                            'No workouts recorded on this day',
                          )
                        : s.t(
                            'История пока пуста — завершите первую тренировку!',
                            'No workouts yet — complete your first session!',
                          ),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: c.textSecondary, fontSize: 14),
                  ),
                ],
              ),
            )
          else
            for (final entry in grouped.entries) ...[
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 10),
                child: Text(
                  entry.key,
                  style: TextStyle(
                    color: c.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              for (final session in entry.value) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _HistorySessionCard(
                    icon: _iconForType(session.type),
                    title: (session.title != null && session.title!.isNotEmpty)
                        ? session.title!
                        : s.workoutType(session.type),
                    subtitle:
                        '${_formatSessionDate(session.date, s)} · ${s.workoutType(session.type)}',
                    duration: _formatDurationShort(session.durationSeconds, s),
                    xpText: '+${session.xpEarned} XP',
                    onTap: () => _openSessionDetails(session, catalog),
                  ),
                ),
              ],
            ],
        ],
      ),
    );
  }
}

class _PeriodPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _PeriodPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? c.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: selected ? Colors.white : c.textSecondary,
            fontSize: 13,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String value;
  final String label;
  final IconData? icon;
  final Color? iconColor;
  final String? badgeText;
  final bool badgePositive;

  const _KpiCard({
    required this.value,
    required this.label,
    this.icon,
    this.iconColor,
    this.badgeText,
    this.badgePositive = true,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
              if (badgeText != null) ...[
                const SizedBox(width: 4),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: (badgePositive ? c.success : c.danger)
                        .withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    badgeText!,
                    style: TextStyle(
                      color: badgePositive ? c.success : c.danger,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ] else if (icon != null) ...[
                const SizedBox(width: 4),
                Icon(icon, size: 16, color: iconColor ?? c.primary),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: c.textSecondary, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _MonthlyHeatmapGrid extends StatelessWidget {
  final DateTime month;
  final List<WorkoutSession> sessions;
  final DateTime? selectedDate;
  final ValueChanged<DateTime> onSelectDate;

  const _MonthlyHeatmapGrid({
    required this.month,
    required this.sessions,
    required this.selectedDate,
    required this.onSelectDate,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final weekdays = s.isEn
        ? const ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su']
        : const ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

    // Суммируем секунды по дням текущего месяца
    final secByDay = <int, int>{};
    for (final item in sessions) {
      if (item.date.year == month.year && item.date.month == month.month) {
        secByDay[item.date.day] =
            (secByDay[item.date.day] ?? 0) + item.durationSeconds;
      }
    }

    final firstWeekday = DateTime(month.year, month.month, 1).weekday; // 1..7
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leadingBlanks = firstWeekday - 1;
    final totalCells = ((leadingBlanks + daysInMonth + 6) ~/ 7) * 7;
    final now = DateTime.now();

    return Column(
      children: [
        Row(
          children: [
            for (final w in weekdays)
              Expanded(
                child: Text(
                  w,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: c.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: totalCells,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
            childAspectRatio: 1.0,
          ),
          itemBuilder: (_, index) {
            final dayNum = index - leadingBlanks + 1;
            if (dayNum < 1 || dayNum > daysInMonth) {
              return const SizedBox.shrink();
            }

            final cellDate = DateTime(month.year, month.month, dayNum);
            final secs = secByDay[dayNum] ?? 0;
            final isToday = cellDate.year == now.year &&
                cellDate.month == now.month &&
                cellDate.day == now.day;
            final isSelected = selectedDate != null &&
                selectedDate!.year == cellDate.year &&
                selectedDate!.month == cellDate.month &&
                selectedDate!.day == cellDate.day;

            Color bg;
            if (secs == 0) {
              bg = c.surfaceElevated;
            } else if (secs < 240) {
              bg = c.primary.withValues(alpha: 0.42);
            } else if (secs < 600) {
              bg = c.primary.withValues(alpha: 0.72);
            } else {
              bg = c.primary;
            }

            return InkWell(
              onTap: () => onSelectDate(cellDate),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(8),
                  border: isSelected
                      ? Border.all(
                          color: context.isDarkTheme
                              ? Colors.white
                              : c.textPrimary,
                          width: 2,
                        )
                      : (isToday
                          ? Border.all(color: c.primary, width: 1.5)
                          : null),
                  boxShadow: secs >= 600
                      ? [
                          BoxShadow(
                            color: c.primary.withValues(alpha: 0.35),
                            blurRadius: 8,
                          ),
                        ]
                      : null,
                ),
                child: Text(
                  '$dayNum',
                  style: TextStyle(
                    color: secs > 0 ? Colors.white : c.textMuted,
                    fontSize: 12,
                    fontWeight:
                        secs > 0 || isToday ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _WorkloadBarRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final int percent;

  const _WorkloadBarRow({
    required this.icon,
    required this.label,
    required this.percent,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final clamped = (percent / 100).clamp(0.0, 1.0);

    return Column(
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: c.textSecondary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Text(
              '$percent%',
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: clamped,
            minHeight: 7,
            backgroundColor: c.surfaceElevated,
            valueColor: AlwaysStoppedAnimation<Color>(c.primary),
          ),
        ),
      ],
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChipPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? c.primary : c.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? c.primary : c.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : c.textSecondary,
            fontSize: 13,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _HistorySessionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String duration;
  final String xpText;
  final VoidCallback onTap;

  const _HistorySessionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.duration,
    required this.xpText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: c.surfaceElevated,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: c.border),
            ),
            child: Icon(icon, color: c.primary, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                duration,
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: c.primary,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  xpText,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DetailStatPill extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final bool highlightText;

  const _DetailStatPill({
    required this.icon,
    required this.iconColor,
    required this.label,
    this.highlightText = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: c.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 15, color: iconColor),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: highlightText ? c.primary : c.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExerciseThumb extends StatelessWidget {
  final String exerciseId;

  const _ExerciseThumb({required this.exerciseId});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: c.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(
        'assets/exercises/${exerciseId}_start.webp',
        fit: BoxFit.contain,
        cacheWidth: 120,
        errorBuilder: (_, _, _) => Image.asset(
          'assets/exercises/$exerciseId.webp',
          fit: BoxFit.contain,
          cacheWidth: 120,
          errorBuilder: (_, _, _) => Icon(
            Icons.fitness_center_rounded,
            size: 20,
            color: c.textMuted,
          ),
        ),
      ),
    );
  }
}