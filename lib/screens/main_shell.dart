import 'dart:async';

import 'package:flutter/foundation.dart' show PlatformDispatcher, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';

import '../l10n/app_strings.dart';
import '../logic/goal_logic.dart' as goal_logic;
import '../models/app_theme.dart';
import '../providers/course_provider.dart';
import '../providers/streak_provider.dart';
import '../providers/theme_provider.dart';
import '../services/analytics_service.dart';
import '../services/deep_link_service.dart';
import '../services/error_reporter.dart';
import '../services/home_widget_sync_service.dart';
import '../services/notification_service.dart';
import '../services/paywall_helper.dart';
import '../theme/app_theme.dart';
import 'goals_screen.dart';
import 'home_screen.dart';
import 'league_screen.dart';
import 'path_screen.dart';
import 'profile_screen.dart';
import 'workout_player_screen.dart';

/// Главная оболочка приложения с 5 вкладками: Путь, Таймер, Цели, Лига, Профиль.
class MainShell extends ConsumerStatefulWidget {
  final AppThemeData currentTheme;
  final List<AppThemeData> themes;
  final int selectedThemeIndex;
  final ValueChanged<int> onThemeChanged;
  final bool autoStartIntroWorkout;

  const MainShell({
    super.key,
    required this.currentTheme,
    required this.themes,
    required this.selectedThemeIndex,
    required this.onThemeChanged,
    this.autoStartIntroWorkout = false,
  });

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell>
    with WidgetsBindingObserver {
  int _tabIndex = 0;
  final ValueNotifier<int> _pauseWorkoutSignal = ValueNotifier<int>(0);
  StreamSubscription<String>? _deepLinkSub;
  StreamSubscription<Uri?>? _homeWidgetSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _deepLinkSub = DeepLinkService.stream.listen(_handleDeepLinkPayload);
    unawaited(_onAppStart());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final pending = DeepLinkService.consumePending();
      if (pending != null) {
        _handleDeepLinkPayload(pending);
      } else if (widget.autoStartIntroWorkout) {
        _launchIntroLesson();
      }
      unawaited(_initHomeWidget());
    });
  }

  static bool _isSameDay(DateTime? a, DateTime? b) {
    if (a == null || b == null) return false;
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  Future<void> _onAppStart() async {
    await ref.read(streakProvider.notifier).ready;
    if (!mounted) return;
    await _rescheduleReminders();
    unawaited(_syncHomeWidget(force: true));
    _showAutoClaimed();
  }

  Future<void> _onAppResumed() async {
    await ref.read(streakProvider.notifier).reloadState();
    if (!mounted) return;
    await _rescheduleReminders();
    unawaited(_syncHomeWidget(force: true));
    _showAutoClaimed();
  }

  String _currentLocaleCode() {
    final code = ref.read(localeProvider)?.languageCode ??
        PlatformDispatcher.instance.locale.languageCode;
    return code == 'en' ? 'en' : 'ru';
  }

  Future<void> _syncHomeWidget({bool force = false}) async {
    if (!mounted || kIsWeb) return;
    await ref.read(homeWidgetSyncServiceProvider).sync(
          ref.read(streakProvider),
          localeCode: _currentLocaleCode(),
          force: force,
        );
  }

  void _showAutoClaimed() {
    if (!mounted) return;
    final r = ref.read(streakProvider.notifier).takeAutoClaimed();
    if (r == null) return;
    final s = AppStrings.of(context);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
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
    if (!mounted || kIsWeb) return;
    final state = ref.read(streakProvider);
    final doneToday = _isSameDay(state.lastCompletionDate, DateTime.now());
    final isEn =
        (ref.read(localeProvider)?.languageCode ??
            PlatformDispatcher.instance.locale.languageCode) ==
        'en';
    try {
      final hasUnclaimedChest = state.dailyQuests.any(
        (q) => q.isCompleted && !q.isRewardClaimed && q.chestRarity != null,
      );
      await scheduleReminders(
        state.reminderTimes,
        skipToday: doneToday,
        isEn: isEn,
        streakCount: state.streakCount,
        enableEveningRescue: state.streakRescueNotificationsEnabled,
        streakFreezes: state.streakFreezes,
        isWeeklyStreak: state.isWeeklyStreak,
        plannedWorkouts: state.plannedWorkouts,
        hasUnclaimedChest: hasUnclaimedChest,
        weeklyXp: state.weeklyXp,
      );
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'MainShell._rescheduleReminders');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      unawaited(ref.read(streakProvider.notifier).flushCloud());
    } else if (state == AppLifecycleState.resumed) {
      unawaited(_onAppResumed());
    }
  }

  Future<void> _initHomeWidget() async {
    if (kIsWeb) return;
    try {
      final uri = await HomeWidget.initiallyLaunchedFromHomeWidget();
      if (!mounted) return;
      if (uri != null) {
        _handleHomeWidgetUri(uri);
      }
      _homeWidgetSub ??= HomeWidget.widgetClicked.listen(
        (clickedUri) {
          if (!mounted) return;
          _handleHomeWidgetUri(clickedUri);
        },
        onError: (_) {},
      );
    } catch (_) {
      // Плагин home_widget не зарегистрирован в тестовом окружении.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _deepLinkSub?.cancel();
    _homeWidgetSub?.cancel();
    _pauseWorkoutSignal.dispose();
    super.dispose();
  }

  void _handleHomeWidgetUri(Uri? uri) {
    if (!mounted) return;
    unawaited(AnalyticsService.logHomeWidgetOpened());
    final host = uri?.host.toLowerCase() ?? '';
    if (host == 'rescue' || host == 'workout') {
      unawaited(_launchIntroLesson());
    } else if (host == 'repair') {
      _selectTab(0);
    } else {
      _selectTab(0);
    }
  }

  void _handleDeepLinkPayload(String payload) {
    if (!mounted) return;
    unawaited(AnalyticsService.logNotificationOpened(payload: payload));
    switch (payload) {
      case kPayloadRescue2Min:
      case kPayloadWinBack:
        unawaited(_launchIntroLesson());
        break;
      case kPayloadTrialReminder:
        _selectTab(4);
        break;
      case kPayloadGoals:
        _selectTab(2);
        break;
      case kPayloadLeague:
        _selectTab(3);
        break;
      case kPayloadHomeWidget:
        unawaited(AnalyticsService.logHomeWidgetOpened());
        _selectTab(0);
        break;
      case kPayloadDailyLesson:
      default:
        _selectTab(0);
        break;
    }
  }

  Future<void> _launchIntroLesson() async {
    try {
      final catalog = await ref.read(courseCatalogProvider.future);
      if (!mounted) return;
      final completed = await Navigator.push<bool>(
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
      if (completed == true && mounted) {
        await maybeShowPostFirstWorkoutPaywall(context, ref);
      }
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'MainShell._launchIntroLesson');
    }
  }

  void _openThemeSelector() {
    final s = AppStrings.of(context);
    final currentMode = ref.read(themeModeProvider);
    final c = context.appColors;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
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
                s.t('Тема оформления', 'Appearance'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: 16),
              _ThemeOptionTile(
                icon: Icons.dark_mode_outlined,
                title: s.t('Тёмная', 'Dark'),
                subtitle: s.t(
                  'Глубокий графит для фокуса',
                  'Deep graphite for focus',
                ),
                selected: currentMode == ThemeMode.dark,
                onTap: () {
                  ref
                      .read(themeModeProvider.notifier)
                      .setThemeMode(ThemeMode.dark);
                  Navigator.pop(sheetCtx);
                },
              ),
              const SizedBox(height: 10),
              _ThemeOptionTile(
                icon: Icons.light_mode_outlined,
                title: s.t('Светлая', 'Light'),
                subtitle: s.t(
                  'Чистая дневная палитра',
                  'Crisp daylight palette',
                ),
                selected: currentMode == ThemeMode.light,
                onTap: () {
                  ref
                      .read(themeModeProvider.notifier)
                      .setThemeMode(ThemeMode.light);
                  Navigator.pop(sheetCtx);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _exportData() async {
    final s = AppStrings.of(context);
    final jsonString = ref.read(streakProvider.notifier).exportJson();
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    await showDialog<void>(
      context: context,
      builder: (_) => _ExportJsonDialog(
        jsonString: jsonString,
        onCopied: () => messenger.showSnackBar(
          SnackBar(content: Text(s.t('Бэкап скопирован', 'Backup copied'))),
        ),
      ),
    );
  }

  Future<void> _importData() async {
    final s = AppStrings.of(context);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final raw = await showDialog<String>(
      context: context,
      builder: (_) => const _ImportJsonDialog(),
    );
    if (raw == null || !mounted) return;
    try {
      final ok = await ref.read(streakProvider.notifier).importJson(raw);
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? s.t('Данные восстановлены', 'Data restored')
                : s.t('Ошибка импорта', 'Import failed'),
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(s.t('Ошибка импорта', 'Import failed'))),
      );
    }
  }

  void _selectTab(int index) {
    if (_tabIndex == index) return;
    if (_tabIndex == 1) {
      _pauseWorkoutSignal.value++;
    }
    HapticFeedback.selectionClick();
    setState(() => _tabIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final state = ref.watch(streakProvider);
    final hasGoalsBadge = goal_logic.hasPendingGoalsBadge(
      state,
      DateTime.now(),
    );

    if (!kIsWeb) {
      ref.listen(
        streakProvider.select(
          (st) => (
            st.streakCount,
            st.streakFreezes,
            st.lastCompletionDate,
            st.lastGapProcessedDate,
            st.lostStreakCount,
            st.streakLostAt,
            st.totalWorkoutsCompleted,
            st.weeklyXp,
            st.selectedWorkoutType,
            st.goalConfig.streakMode,
            st.goalConfig.weeklyWorkoutsTarget,
            st.sessions.length,
          ),
        ),
        (_, _) => unawaited(_syncHomeWidget()),
      );
      ref.listen(
        localeProvider,
        (_, _) => unawaited(_syncHomeWidget(force: true)),
      );
    }

    return Scaffold(
      body: IndexedStack(
        index: _tabIndex,
        children: [
          PathScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
            onOpenGoals: () => _selectTab(2),
          ),
          StreakHomeScreen(
            currentTheme: widget.currentTheme,
            themes: widget.themes,
            selectedThemeIndex: widget.selectedThemeIndex,
            onThemeChanged: widget.onThemeChanged,
            pauseSignal: _pauseWorkoutSignal,
          ),
          const GoalsScreen(showBackButton: false),
          const LeagueScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
          ),
          ProfileScreen(
            primaryColor: AppColors.primary,
            secondaryColor: AppColors.success,
            onExport: _exportData,
            onImport: _importData,
            onTheme: _openThemeSelector,
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: c.surface,
          border: Border(top: BorderSide(color: c.border, width: 1)),
          boxShadow: [
            BoxShadow(
              color: isDark
                  ? Colors.black.withValues(alpha: 0.28)
                  : const Color(0xFF0F172A).withValues(alpha: 0.05),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Row(
              children: [
                _NavTabItem(
                  icon: Icons.local_fire_department_outlined,
                  activeIcon: Icons.local_fire_department_rounded,
                  label: s.tabPath,
                  selected: _tabIndex == 0,
                  onTap: () => _selectTab(0),
                ),
                _NavTabItem(
                  icon: Icons.timer_outlined,
                  activeIcon: Icons.timer_rounded,
                  label: s.tabTimer,
                  selected: _tabIndex == 1,
                  onTap: () => _selectTab(1),
                ),
                _NavTabItem(
                  icon: Icons.flag_outlined,
                  activeIcon: Icons.flag_rounded,
                  label: s.tabGoals,
                  selected: _tabIndex == 2,
                  showBadge: hasGoalsBadge,
                  onTap: () => _selectTab(2),
                ),
                _NavTabItem(
                  icon: Icons.emoji_events_outlined,
                  activeIcon: Icons.emoji_events_rounded,
                  label: s.tabLeague,
                  selected: _tabIndex == 3,
                  showBadge: state.hasUnreadLeagueSummary,
                  onTap: () => _selectTab(3),
                ),
                _NavTabItem(
                  icon: Icons.person_outline_rounded,
                  activeIcon: Icons.person_rounded,
                  label: s.tabProfile,
                  selected: _tabIndex == 4,
                  onTap: () => _selectTab(4),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTabItem extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final bool showBadge;
  final VoidCallback onTap;

  const _NavTabItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    this.showBadge = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final color = selected ? c.primary : c.textMuted;

    return Expanded(
      child: InkWell(
        onTap: onTap,
        splashColor: c.primary.withValues(alpha: 0.08),
        highlightColor: Colors.transparent,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(
                color: selected
                    ? c.primary.withValues(alpha: 0.14)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(selected ? activeIcon : icon, size: 22, color: color),
                  if (showBadge)
                    Positioned(
                      right: -3,
                      top: -2,
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: c.primary,
                          shape: BoxShape.circle,
                          border: Border.all(color: c.surface, width: 1.2),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThemeOptionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeOptionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      borderColor: selected ? c.primary : c.border,
      backgroundColor: c.surfaceElevated,
      child: Row(
        children: [
          Icon(icon, color: selected ? c.primary : c.textSecondary, size: 22),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 12, color: c.textSecondary),
                ),
              ],
            ),
          ),
          if (selected)
            Icon(Icons.check_circle_rounded, color: c.primary, size: 22),
        ],
      ),
    );
  }
}

class _ExportJsonDialog extends StatefulWidget {
  final String jsonString;
  final VoidCallback onCopied;

  const _ExportJsonDialog({required this.jsonString, required this.onCopied});

  @override
  State<_ExportJsonDialog> createState() => _ExportJsonDialogState();
}

class _ExportJsonDialogState extends State<_ExportJsonDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.jsonString);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;

    return AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: c.border),
      ),
      title: Text(
        s.t('Экспорт данных', 'Export data'),
        style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700),
      ),
      content: TextField(
        readOnly: true,
        maxLines: 8,
        controller: _controller,
        style: TextStyle(color: c.success, fontSize: 11),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: widget.jsonString));
            if (!context.mounted) return;
            Navigator.pop(context);
            widget.onCopied();
          },
          child: Text(s.t('Копировать', 'Copy')),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.t('Закрыть', 'Close')),
        ),
      ],
    );
  }
}

class _ImportJsonDialog extends StatefulWidget {
  const _ImportJsonDialog();

  @override
  State<_ImportJsonDialog> createState() => _ImportJsonDialogState();
}

class _ImportJsonDialogState extends State<_ImportJsonDialog> {
  String _raw = '';

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;

    return AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: c.border),
      ),
      title: Text(
        s.t('Импорт данных', 'Import data'),
        style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700),
      ),
      content: TextField(
        maxLines: 8,
        onChanged: (v) => _raw = v,
        style: TextStyle(color: c.textPrimary, fontSize: 11),
        decoration: InputDecoration(
          hintText: s.t('Вставьте JSON...', 'Paste JSON...'),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.t('Отмена', 'Cancel')),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, _raw),
          child: Text(s.t('Восстановить', 'Restore')),
        ),
      ],
    );
  }
}