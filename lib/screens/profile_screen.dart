import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/legal_config.dart';
import '../l10n/app_strings.dart';
import '../models/league_division.dart';
import '../providers/streak_provider.dart';
import '../providers/theme_provider.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../services/subscription_service.dart';
import '../services/workout_music_service.dart';
import '../theme/app_theme.dart';
import 'achievements_screen.dart';
import 'analytics_screen.dart';
import 'paywall_screen.dart';
import 'shop_screen.dart';

class _AvatarStyle {
  final Color accent;
  final IconData? emblem;
  final bool isHex;

  const _AvatarStyle({required this.accent, this.emblem, this.isHex = false});
}

const _avatarStyles = [
  _AvatarStyle(accent: AppColors.primary),
  _AvatarStyle(accent: AppColors.success),
  _AvatarStyle(accent: Color(0xFF94A3B8)),
  _AvatarStyle(accent: AppColors.primary, isHex: true),
  _AvatarStyle(accent: Color(0xFF38BDF8), emblem: Icons.shield_outlined),
  _AvatarStyle(accent: AppColors.warning, emblem: Icons.bolt_rounded),
];

const Color _skyBlue = Color(0xFF38BDF8);
const Color _violetAccent = Color(0xFFA78BFA);

bool _isSameDay(DateTime? a, DateTime? b) {
  if (a == null || b == null) return false;
  return a.year == b.year && a.month == b.month && a.day == b.day;
}

class ProfileScreen extends ConsumerStatefulWidget {
  final Color primaryColor;
  final Color secondaryColor;
  final VoidCallback onExport;
  final VoidCallback onImport;
  final VoidCallback onTheme;

  const ProfileScreen({
    super.key,
    required this.primaryColor,
    required this.secondaryColor,
    required this.onExport,
    required this.onImport,
    required this.onTheme,
  });

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  late final Stream<User?> _userStream;
  bool _isProcessingAccount = false;
  bool? _notificationsEnabled;

  @override
  void initState() {
    super.initState();
    _userStream = Firebase.apps.isNotEmpty
        ? AuthService().userStream
        : Stream<User?>.value(null).asBroadcastStream();
    _refreshNotificationStatus();
  }

  Future<void> _refreshNotificationStatus() async {
    try {
      final enabled = await areNotificationsEnabled();
      if (mounted) {
        setState(() => _notificationsEnabled = enabled);
      }
    } catch (_) {}
  }

  Future<void> _rescheduleProfileReminders({
    required bool isEn,
    List<TimeOfDay>? overrideTimes,
    bool? overrideRescue,
  }) async {
    final st = ref.read(streakProvider);
    final doneToday = _isSameDay(st.lastCompletionDate, DateTime.now());
    await scheduleReminders(
      overrideTimes ?? st.reminderTimes,
      skipToday: doneToday,
      isEn: isEn,
      streakCount: st.streakCount,
      enableEveningRescue:
          overrideRescue ?? st.streakRescueNotificationsEnabled,
    );
  }

  Future<void> _requestNotificationPermissions() async {
    final isEn = AppStrings.of(context).isEn;
    final granted = await requestNotificationPermission();
    if (!mounted) return;
    setState(() => _notificationsEnabled = granted);
    if (granted) {
      try {
        await _rescheduleProfileReminders(isEn: isEn);
      } catch (_) {}
    }
  }

  Future<void> _onTestNotification() async {
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final sent = await sendTestNotification(isEn: s.isEn);
    if (!mounted) return;
    await _refreshNotificationStatus();
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          sent
              ? s.t('Тестовое уведомление отправлено', 'Test notification sent')
              : s.t(
                  'Разрешите уведомления в настройках',
                  'Allow notifications in settings',
                ),
        ),
      ),
    );
  }

  String _initials(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'A';
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  Future<void> _openUrl(Uri url) async {
    try {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (!mounted) return;
      final s = AppStrings.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.t('Не удалось открыть ссылку', 'Could not open link'),
          ),
        ),
      );
    }
  }

  Future<void> _handleSignOut() async {
    if (_isProcessingAccount) return;
    setState(() => _isProcessingAccount = true);
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final notifier = ref.read(streakProvider.notifier);
      await notifier.flushCloud();
      await AuthService().signOut();
      await notifier.resetLocalData();
      try {
        await _rescheduleProfileReminders(isEn: s.isEn);
      } catch (_) {}
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            s.t(
              'Вы вышли из аккаунта. Локальные данные очищены.',
              'Signed out. Local data cleared.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isProcessingAccount = false);
    }
  }

  Future<void> _handleDeleteAccount() async {
    if (_isProcessingAccount) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const _DeleteAccountDialog(),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isProcessingAccount = true);
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await AuthService().deleteAccount();
      if (!mounted) return;

      switch (result) {
        case DeleteAccountResult.success:
          await ref.read(streakProvider.notifier).resetLocalData();
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                s.t(
                  'Аккаунт и все данные успешно удалены.',
                  'Account and all data deleted.',
                ),
              ),
            ),
          );
        case DeleteAccountResult.cancelled:
          messenger.showSnackBar(
            SnackBar(
              content: Text(s.t('Удаление отменено.', 'Deletion cancelled.')),
            ),
          );
        case DeleteAccountResult.requiresRecentLogin:
        case DeleteAccountResult.failed:
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                s.t(
                  'Не удалось удалить аккаунт. Проверьте интернет и попробуйте снова.',
                  'Could not delete account. Check your connection and try again.',
                ),
              ),
            ),
          );
      }
    } finally {
      if (mounted) setState(() => _isProcessingAccount = false);
    }
  }

  Future<void> _handleResetLocalOnly() async {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(color: c.border),
        ),
        title: Text(
          s.t('Сбросить локальные данные?', 'Reset local data?'),
          style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700),
        ),
        content: Text(
          s.t(
            'Стрик, опыт, квесты и заметки на этом устройстве будут удалены без возможности восстановления.',
            'Streak, XP, quests, and notes on this device will be permanently deleted.',
          ),
          style: TextStyle(color: c.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: Text(s.t('Отмена', 'Cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: c.danger),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: Text(s.t('Сбросить', 'Reset')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(streakProvider.notifier).resetLocalData();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(s.t('Локальные данные сброшены.', 'Local data reset.')),
      ),
    );
  }

  void _showLanguageSelector() {
    final currentLocale = ref.read(localeProvider);
    final s = AppStrings.of(context);
    final c = context.appColors;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      builder: (sheetCtx) => SafeArea(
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
                s.languageTitle,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: 14),
              for (final opt in [
                (code: null, label: s.languageSystem),
                (code: 'ru', label: s.languageRu),
                (code: 'en', label: s.languageEn),
              ]) ...[
                AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  borderColor: currentLocale?.languageCode == opt.code
                      ? c.primary
                      : c.border,
                  backgroundColor: c.surfaceElevated,
                  onTap: () {
                    ref.read(localeProvider.notifier).setLocaleCode(opt.code);
                    Navigator.pop(sheetCtx);
                  },
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          opt.label,
                          style: TextStyle(
                            color: c.textPrimary,
                            fontWeight: currentLocale?.languageCode == opt.code
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                      if (currentLocale?.languageCode == opt.code)
                        Icon(
                          Icons.check_circle_rounded,
                          color: c.primary,
                          size: 20,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _formatClockTime(int totalSeconds) {
    final h = totalSeconds ~/ 3600;
    final m = (totalSeconds % 3600) ~/ 60;
    final sec = totalSeconds % 60;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
  }

  Future<void> _showEditNameDialog() async {
    final state = ref.read(streakProvider);
    final newName = await showDialog<String>(
      context: context,
      builder: (_) => _EditNameDialog(initialName: state.userName),
    );
    if (newName != null && newName.trim().isNotEmpty && mounted) {
      ref.read(streakProvider.notifier).updateUserName(newName.trim());
    }
  }

  void _showAvatarSelector() {
    final state = ref.read(streakProvider);
    final s = AppStrings.of(context);
    final c = context.appColors;
    final initials = _initials(state.userName);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: c.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Text(
                s.t('Стиль аватара', 'Avatar style'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: List.generate(_avatarStyles.length, (index) {
                  final isSelected =
                      (state.avatarIndex % _avatarStyles.length) == index;
                  final style = _avatarStyles[index];
                  return GestureDetector(
                    onTap: () {
                      ref.read(streakProvider.notifier).updateAvatar(index);
                      Navigator.pop(sheetCtx);
                    },
                    child: Container(
                      width: 48,
                      height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.surfaceElevated,
                        borderRadius: BorderRadius.circular(
                          style.isHex ? 12 : 24,
                        ),
                        border: Border.all(
                          color: isSelected ? style.accent : c.border,
                          width: isSelected ? 2 : 1,
                        ),
                      ),
                      child: style.emblem != null
                          ? Icon(style.emblem, color: style.accent, size: 22)
                          : Text(
                              initials,
                              style: TextStyle(
                                color: isSelected
                                    ? style.accent
                                    : c.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openAnalytics() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AnalyticsScreen()),
    );
  }

  void _openPaywall() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const PaywallScreen(
          primaryColor: AppColors.primary,
          trigger: PaywallTrigger.profileBanner,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final state = ref.watch(streakProvider);
    final notifier = ref.read(streakProvider.notifier);
    final themeMode = ref.watch(themeModeProvider);
    final isDark = themeMode == ThemeMode.dark;
    final isPro = ref.watch(subscriptionProvider).isPro;
    final avatarStyle = _avatarStyles[state.avatarIndex % _avatarStyles.length];
    final initials = _initials(state.userName);
    final division = LeagueDivision.fromId(state.leagueDivision);

    final loc = ref.watch(localeProvider);
    final langShort = loc == null
        ? s.t('Авто', 'Auto')
        : (loc.languageCode == 'en' ? 'EN' : 'RU');

    var unlockedCount = 0;
    for (final ach in notifier.achievements) {
      final isUnlocked = ach.isSecret
          ? state.unlockedAchievements.contains(ach.id)
          : state.regularUnlocked.contains(ach.id);
      if (isUnlocked) unlockedCount++;
    }

    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.bg,
        title: Text(s.tabProfile),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: c.border),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 36),
        children: [
          // 1. Hero Athlete Card
          _EntranceMotion(
            delayFactor: 0,
            child: _HeroAthleteCard(
              userName: state.userName,
              initials: initials,
              avatarStyle: avatarStyle,
              level: notifier.level,
              currentLevelXp: notifier.currentLevelXp,
              requiredLevelXp: notifier.requiredLevelXp,
              levelProgress: notifier.levelProgress,
              isPro: isPro,
              division: division,
              s: s,
              onTapAvatar: _showAvatarSelector,
              onTapName: _showEditNameDialog,
              onTapPro: _openPaywall,
            ),
          ),
          const SizedBox(height: 14),

          // 2. 2x2 Bento Stats Grid
          _EntranceMotion(
            delayFactor: 1,
            child: Column(
              children: [
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _BentoStatTile(
                          icon: Icons.local_fire_department_rounded,
                          accent: c.primary,
                          highlightRim: true,
                          label: s.t('Стрик', 'Streak'),
                          value: s.streakShort(
                            state.streakCount,
                            isWeekly: state.isWeeklyStreak,
                          ),
                          subtitle: s.t(
                            'Рекорд: ${s.streakShort(state.maxStreak, isWeekly: state.isWeeklyStreak)}',
                            'Best: ${s.streakShort(state.maxStreak, isWeekly: state.isWeeklyStreak)}',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _BentoStatTile(
                          icon: Icons.bolt_rounded,
                          accent: c.warning,
                          label: s.t('Всего XP', 'Total XP'),
                          value: '${state.xp}',
                          subtitle: s.t(
                            'Уровень ${notifier.level}',
                            'Level ${notifier.level}',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _BentoStatTile(
                          icon: Icons.fitness_center_rounded,
                          accent: c.success,
                          label: s.t('Тренировки', 'Workouts'),
                          value: '${state.totalWorkoutsCompleted}',
                          subtitle: s.t('Аналитика →', 'Analytics →'),
                          onTap: _openAnalytics,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _BentoStatTile(
                          icon: Icons.timer_rounded,
                          accent: _skyBlue,
                          label: s.t('Время', 'Active time'),
                          value: _formatClockTime(state.totalSecondsSpent),
                          subtitle: s.t(
                            '${state.totalSecondsSpent ~/ 60} мин всего',
                            '${state.totalSecondsSpent ~/ 60} min total',
                          ),
                          onTap: _openAnalytics,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          // 3. Progress & Rewards
          _SectionHeader(
            title: s.t('ПРОГРЕСС И НАГРАДЫ', 'PROGRESS & REWARDS'),
          ),
          _SettingsGroupCard(
            children: [
              _SettingsRow(
                icon: Icons.bar_chart_rounded,
                iconAccent: c.success,
                title: s.t('Аналитика и история', 'Analytics & History'),
                subtitle: s.t(
                  'Календарь, баланс мышц и прогресс',
                  'Calendar, muscle balance & history',
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: c.textMuted,
                  size: 20,
                ),
                onTap: _openAnalytics,
              ),
              const _SettingsDivider(),
              _SettingsRow(
                icon: Icons.military_tech_rounded,
                iconAccent: c.primary,
                title: s.t(
                  'Достижения ($unlockedCount из ${notifier.achievements.length})',
                  'Achievements ($unlockedCount of ${notifier.achievements.length})',
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: c.textMuted,
                  size: 20,
                ),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const AchievementsScreen(),
                  ),
                ),
              ),
              const _SettingsDivider(),
              _SettingsRow(
                icon: Icons.storefront_rounded,
                iconAccent: _skyBlue,
                title: s.t(
                  'Магазин (${state.crystals} кристаллов)',
                  'Shop (${state.crystals} crystals)',
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: c.textMuted,
                  size: 20,
                ),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const ShopScreen(
                      primaryColor: AppColors.primary,
                      secondaryColor: AppColors.success,
                    ),
                  ),
                ),
              ),
              const _SettingsDivider(),
              _SettingsRow(
                icon: Icons.workspace_premium_rounded,
                iconAccent: c.warning,
                title: 'FitStreak Pro',
                titleColor: c.warning,
                subtitle: isPro
                    ? s.t('Подписка активна', 'Subscription active')
                    : s.t('7 дней бесплатно', '7-day free trial'),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: c.textMuted,
                  size: 20,
                ),
                onTap: _openPaywall,
              ),
            ],
          ),
          const SizedBox(height: 20),

          // 4. Training & Preferences
          _SectionHeader(
            title: s.t(
              'ТРЕНИРОВКА И НАПОМИНАНИЯ',
              'TRAINING & PREFERENCES',
            ),
          ),
          _SettingsGroupCard(
            children: [
              _SettingsRow(
                icon: isDark
                    ? Icons.dark_mode_rounded
                    : Icons.light_mode_rounded,
                iconAccent: _violetAccent,
                title: s.t('Тема', 'Theme'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isDark
                          ? s.t('Тёмная', 'Dark')
                          : s.t('Светлая', 'Light'),
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Switch(
                      value: isDark,
                      onChanged: (_) =>
                          ref.read(themeModeProvider.notifier).toggle(),
                    ),
                  ],
                ),
              ),
              const _SettingsDivider(),
              _SettingsRow(
                icon: Icons.music_note_rounded,
                iconAccent: c.primary,
                title: s.t('Фоновая музыка', 'Background music'),
                subtitle: s.t(
                  'Автоподбор под режим тренировки',
                  'Auto-matched to workout mode',
                ),
                trailing: Switch(
                  value: ref.watch(musicEnabledProvider),
                  onChanged: (v) =>
                      ref.read(musicEnabledProvider.notifier).setEnabled(v),
                ),
              ),
              const _SettingsDivider(),
              _SettingsRow(
                icon: Icons.language_rounded,
                iconAccent: _skyBlue,
                title: s.languageTitle,
                trailing: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: c.surfaceElevated,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: c.border),
                  ),
                  child: Text(
                    langShort,
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                onTap: _showLanguageSelector,
              ),
              const _SettingsDivider(),
              _SettingsRow(
                icon: Icons.notifications_active_outlined,
                iconAccent: c.warning,
                title: s.t('Напоминания', 'Reminders'),
                subtitle: state.reminderTimes.isEmpty
                    ? s.t('Выключены', 'Off')
                    : s.t('Ежедневный сигнал', 'Daily reminder active'),
                trailing: Material(
                  color: c.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () async {
                      final isEn = s.isEn;
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: const TimeOfDay(hour: 9, minute: 0),
                      );
                      if (picked != null) {
                        final newTimes = [...state.reminderTimes, picked]
                          ..sort(
                            (a, b) => (a.hour * 60 + a.minute).compareTo(
                              b.hour * 60 + b.minute,
                            ),
                          );
                        ref
                            .read(streakProvider.notifier)
                            .setReminderTimes(newTimes);
                        try {
                          await _rescheduleProfileReminders(
                            isEn: isEn,
                            overrideTimes: newTimes,
                          );
                        } catch (_) {}
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(7),
                      child: Icon(
                        Icons.add_rounded,
                        color: c.primary,
                        size: 20,
                      ),
                    ),
                  ),
                ),
              ),
              if (_notificationsEnabled == false)
                Padding(
                  padding: const EdgeInsets.fromLTRB(64, 0, 14, 12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: c.warning.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: c.warning.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.notifications_off_outlined,
                          size: 16,
                          color: c.warning,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            s.t(
                              'Уведомления отключены в системе',
                              'Notifications disabled on device',
                            ),
                            style: TextStyle(
                              color: c.textPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: _requestNotificationPermissions,
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            foregroundColor: c.warning,
                          ),
                          child: Text(
                            s.t('Включить разрешения', 'Enable permissions'),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (state.reminderTimes.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(64, 0, 14, 14),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final time in state.reminderTimes)
                          Container(
                            padding: const EdgeInsets.fromLTRB(10, 5, 6, 5),
                            decoration: BoxDecoration(
                              color: c.surfaceElevated,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: c.border),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
                                  style: TextStyle(
                                    color: c.textPrimary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 4),
                                InkWell(
                                  onTap: () {
                                    final newTimes = state.reminderTimes
                                        .where((t) => t != time)
                                        .toList();
                                    ref
                                        .read(streakProvider.notifier)
                                        .setReminderTimes(newTimes);
                                    _rescheduleProfileReminders(
                                      isEn: s.isEn,
                                      overrideTimes: newTimes,
                                    ).catchError((_) {});
                                  },
                                  borderRadius: BorderRadius.circular(10),
                                  child: Icon(
                                    Icons.close_rounded,
                                    color: c.textMuted,
                                    size: 16,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              const _SettingsDivider(),
              _SettingsRow(
                icon: Icons.nights_stay_rounded,
                iconAccent: c.warning,
                title: s.t(
                  'Вечернее спасение стрика',
                  'Evening streak rescue',
                ),
                subtitle: s.t(
                  'Пуш в 21:00 и 22:30, если тренировка не завершена',
                  'Smart nudge at 21:00 & 22:30 if unfinished',
                ),
                trailing: Switch(
                  value: state.streakRescueNotificationsEnabled,
                  onChanged: (val) async {
                    final isEn = s.isEn;
                    ref.read(streakProvider.notifier).setStreakRescueEnabled(val);
                    try {
                      await _rescheduleProfileReminders(
                        isEn: isEn,
                        overrideRescue: val,
                      );
                    } catch (_) {}
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(64, 2, 14, 14),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: _onTestNotification,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      minimumSize: const Size(0, 34),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      side: BorderSide(color: c.border),
                      backgroundColor: c.surfaceElevated,
                      foregroundColor: c.textPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: Icon(
                      Icons.notifications_none_rounded,
                      size: 16,
                      color: c.primary,
                    ),
                    label: Text(
                      s.t('Проверить уведомление', 'Test notification'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // 5. Account & Data
          _SectionHeader(
            title: s.t('АККАУНТ И ДАННЫЕ', 'ACCOUNT & DATA'),
          ),
          _SettingsGroupCard(
            children: [
              StreamBuilder<User?>(
                stream: _userStream,
                initialData: Firebase.apps.isNotEmpty
                    ? FirebaseAuth.instance.currentUser
                    : null,
                builder: (context, snapshot) {
                  final user = snapshot.data ??
                      (Firebase.apps.isNotEmpty
                          ? FirebaseAuth.instance.currentUser
                          : null);
                  if (user == null) {
                    return _SettingsRow(
                      icon: Icons.login_rounded,
                      iconAccent: c.primary,
                      title: s.t('Войти через Google', 'Sign in with Google'),
                      subtitle: s.t(
                        'Синхронизация прогресса и лиг',
                        'Sync progress & leaderboards',
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: c.textMuted,
                        size: 20,
                      ),
                      onTap: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        final creds = await AuthService().signInWithGoogle();
                        if (creds == null) {
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                s.t(
                                  'Вход не выполнен. Попробуйте ещё раз.',
                                  'Sign-in failed. Please try again.',
                                ),
                              ),
                            ),
                          );
                          return;
                        }
                        await ref
                            .read(streakProvider.notifier)
                            .loadFromCloud();
                        try {
                          await _rescheduleProfileReminders(isEn: s.isEn);
                        } catch (_) {}
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              s.t(
                                'Прогресс синхронизирован.',
                                'Progress synced.',
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  }
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        user.photoURL != null && user.photoURL!.isNotEmpty
                            ? CircleAvatar(
                                radius: 18,
                                backgroundImage: NetworkImage(user.photoURL!),
                              )
                            : CircleAvatar(
                                radius: 18,
                                backgroundColor: c.surfaceElevated,
                                child: Icon(
                                  Icons.person_rounded,
                                  size: 18,
                                  color: c.textSecondary,
                                ),
                              ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                user.displayName ??
                                    s.t('Пользователь', 'User'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: c.textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if ((user.email ?? '').isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  user.email!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: c.textSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed:
                              _isProcessingAccount ? null : _handleSignOut,
                          child: Text(
                            s.t('Выйти', 'Sign out'),
                            style: TextStyle(
                              color: c.danger,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const _SettingsDivider(),
              _SettingsRow(
                icon: Icons.upload_rounded,
                iconAccent: c.success,
                title: s.t('Экспорт данных', 'Export backup'),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: c.textMuted,
                  size: 20,
                ),
                onTap: widget.onExport,
              ),
              const _SettingsDivider(),
              _SettingsRow(
                icon: Icons.download_rounded,
                iconAccent: _skyBlue,
                title: s.t('Импорт данных', 'Import backup'),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: c.textMuted,
                  size: 20,
                ),
                onTap: widget.onImport,
              ),
              const _SettingsDivider(),
              StreamBuilder<User?>(
                stream: _userStream,
                builder: (context, snapshot) {
                  final isSignedIn = snapshot.data != null;
                  return _SettingsRow(
                    icon: Icons.delete_outline_rounded,
                    iconAccent: c.danger,
                    title: isSignedIn
                        ? s.t(
                            'Удалить аккаунт и данные',
                            'Delete account & data',
                          )
                        : s.t(
                            'Сбросить локальные данные',
                            'Reset local data',
                          ),
                    titleColor: c.danger,
                    trailing: _isProcessingAccount
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            Icons.chevron_right_rounded,
                            color: c.danger,
                            size: 20,
                          ),
                    onTap: _isProcessingAccount
                        ? null
                        : (isSignedIn
                            ? _handleDeleteAccount
                            : _handleResetLocalOnly),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 20),

          // 6. About
          _SectionHeader(title: s.t('О ПРИЛОЖЕНИИ', 'ABOUT')),
          _SettingsGroupCard(
            children: [
              _SettingsRow(
                icon: Icons.bug_report_outlined,
                iconAccent: c.textSecondary,
                title: s.t('Сообщить об ошибке', 'Report a bug'),
                trailing: Icon(
                  Icons.open_in_new_rounded,
                  color: c.textMuted,
                  size: 17,
                ),
                onTap: () => _openUrl(LegalConfig.bugReportUri),
              ),
              const _SettingsDivider(),
              _SettingsRow(
                icon: Icons.privacy_tip_outlined,
                iconAccent: c.textSecondary,
                title: s.t('Политика конфиденциальности', 'Privacy Policy'),
                trailing: Icon(
                  Icons.open_in_new_rounded,
                  color: c.textMuted,
                  size: 17,
                ),
                onTap: () => _openUrl(LegalConfig.privacyPolicyUrl),
              ),
              const _SettingsDivider(),
              _SettingsRow(
                icon: Icons.description_outlined,
                iconAccent: c.textSecondary,
                title: s.t('Условия использования', 'Terms of Use'),
                trailing: Icon(
                  Icons.open_in_new_rounded,
                  color: c.textMuted,
                  size: 17,
                ),
                onTap: () => _openUrl(LegalConfig.termsOfUseUrl),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Text(
            'FitStreak v${LegalConfig.appVersion}',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: c.textMuted,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          GestureDetector(
            onTap: () => _openUrl(Uri.parse('https://repdb.co')),
            child: Text(
              'Exercise data by RepDB (repdb.co)',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: c.textMuted,
                fontSize: 11,
                decoration: TextDecoration.underline,
                decorationColor: c.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroAthleteCard extends StatelessWidget {
  final String userName;
  final String initials;
  final _AvatarStyle avatarStyle;
  final int level;
  final int currentLevelXp;
  final int requiredLevelXp;
  final double levelProgress;
  final bool isPro;
  final LeagueDivision division;
  final AppStrings s;
  final VoidCallback onTapAvatar;
  final VoidCallback onTapName;
  final VoidCallback onTapPro;

  const _HeroAthleteCard({
    required this.userName,
    required this.initials,
    required this.avatarStyle,
    required this.level,
    required this.currentLevelXp,
    required this.requiredLevelXp,
    required this.levelProgress,
    required this.isPro,
    required this.division,
    required this.s,
    required this.onTapAvatar,
    required this.onTapName,
    required this.onTapPro,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    final clampedProgress = levelProgress.clamp(0.0, 1.0);

    final innerCard = Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(19),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(19),
                gradient: RadialGradient(
                  center: const Alignment(-0.9, -1.0),
                  radius: 1.45,
                  colors: [
                    c.primary.withValues(alpha: isDark ? 0.16 : 0.08),
                    c.primary.withValues(alpha: isDark ? 0.04 : 0.015),
                    Colors.transparent,
                  ],
                  stops: const [0.0, 0.45, 1.0],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _XpAvatarRing(
                  initials: initials,
                  avatarStyle: avatarStyle,
                  level: level,
                  progress: clampedProgress,
                  onTap: onTapAvatar,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: onTapName,
                        behavior: HitTestBehavior.opaque,
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                userName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.4,
                                  color: c.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: c.surfaceElevated,
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(color: c.border),
                              ),
                              child: Icon(
                                Icons.edit_rounded,
                                size: 12,
                                color: c.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _ProPill(isPro: isPro, s: s, onTap: onTapPro),
                          _LeaguePill(division: division, s: s),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              '$currentLevelXp / $requiredLevelXp XP',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: c.textSecondary,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            s.t('Ур. ${level + 1}', 'Lvl ${level + 1}'),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: c.textMuted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: clampedProgress),
                        duration: const Duration(milliseconds: 600),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, _) {
                          return ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: value,
                              minHeight: 5,
                              backgroundColor: isDark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : c.surfaceElevated,
                              valueColor:
                                  AlwaysStoppedAnimation<Color>(c.primary),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.all(1),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [
                  c.primary.withValues(alpha: 0.45),
                  Colors.white.withValues(alpha: 0.14),
                  Colors.white.withValues(alpha: 0.05),
                ]
              : [
                  c.primary.withValues(alpha: 0.25),
                  c.border,
                  c.border,
                ],
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.35)
                : const Color(0xFF0F172A).withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: innerCard,
    );
  }
}

class _XpAvatarRing extends StatelessWidget {
  final String initials;
  final _AvatarStyle avatarStyle;
  final int level;
  final double progress;
  final VoidCallback onTap;

  const _XpAvatarRing({
    required this.initials,
    required this.avatarStyle,
    required this.level,
    required this.progress,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;

    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 86,
        height: 94,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            SizedBox(
              width: 82,
              height: 82,
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: progress),
                duration: const Duration(milliseconds: 650),
                curve: Curves.easeOutCubic,
                builder: (context, animValue, child) {
                  return CustomPaint(
                    painter: _XpRingPainter(
                      progress: animValue,
                      trackColor: isDark
                          ? Colors.white.withValues(alpha: 0.09)
                          : c.border,
                      startColor: c.primary,
                      endColor: c.warning,
                    ),
                    child: child,
                  );
                },
                child: Center(
                  child: Container(
                    width: 64,
                    height: 64,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isDark ? c.surfaceElevated : c.bg,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: avatarStyle.accent.withValues(alpha: 0.55),
                        width: 1.5,
                      ),
                    ),
                    child: avatarStyle.emblem != null
                        ? Icon(
                            avatarStyle.emblem,
                            size: 28,
                            color: avatarStyle.accent,
                          )
                        : Text(
                            initials,
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: c.textPrimary,
                            ),
                          ),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [c.primary, const Color(0xFFFF7A52)],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: c.surface, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: c.primary.withValues(alpha: 0.35),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  'LVL $level',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _XpRingPainter extends CustomPainter {
  final double progress;
  final Color trackColor;
  final Color startColor;
  final Color endColor;

  _XpRingPainter({
    required this.progress,
    required this.trackColor,
    required this.startColor,
    required this.endColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 4.5;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);

    if (progress <= 0) return;

    const startAngle = -math.pi / 2;
    final sweepAngle = 2 * math.pi * progress.clamp(0.0, 1.0);

    final progressPaint = Paint()
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: 2 * math.pi,
        colors: [startColor, endColor, startColor],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, startAngle, sweepAngle, false, progressPaint);
  }

  @override
  bool shouldRepaint(covariant _XpRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.startColor != startColor ||
        oldDelegate.endColor != endColor;
  }
}

class _ProPill extends StatelessWidget {
  final bool isPro;
  final AppStrings s;
  final VoidCallback onTap;

  const _ProPill({
    required this.isPro,
    required this.s,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          gradient: isPro
              ? const LinearGradient(
                  colors: [Color(0xFFF59E0B), Color(0xFFFDE047)],
                )
              : null,
          color: isPro ? null : c.surfaceElevated,
          borderRadius: BorderRadius.circular(20),
          border: isPro ? null : Border.all(color: c.border, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isPro
                  ? Icons.workspace_premium_rounded
                  : Icons.person_outline_rounded,
              size: 12,
              color: isPro ? const Color(0xFF1F1600) : c.textSecondary,
            ),
            const SizedBox(width: 4),
            Text(
              isPro ? 'PRO' : s.t('Базовый', 'Free'),
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: isPro ? FontWeight.w800 : FontWeight.w600,
                letterSpacing: isPro ? 0.5 : 0.2,
                color: isPro ? const Color(0xFF1F1600) : c.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LeaguePill extends StatelessWidget {
  final LeagueDivision division;
  final AppStrings s;

  const _LeaguePill({required this.division, required this.s});

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDarkTheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: division.color.withValues(alpha: isDark ? 0.14 : 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: division.color.withValues(alpha: isDark ? 0.35 : 0.45),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.shield_rounded, size: 12, color: division.color),
          const SizedBox(width: 4),
          Text(
            division.localizedTitle(s),
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: isDark ? division.color : Color.lerp(division.color, Colors.black, 0.35),
            ),
          ),
        ],
      ),
    );
  }
}

class _BentoStatTile extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final String label;
  final String value;
  final String subtitle;
  final bool highlightRim;
  final VoidCallback? onTap;

  const _BentoStatTile({
    required this.icon,
    required this.accent,
    required this.label,
    required this.value,
    required this.subtitle,
    this.highlightRim = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;

    final borderColor = highlightRim
        ? accent.withValues(alpha: isDark ? 0.42 : 0.35)
        : c.border;

    final tile = Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: highlightRim
            ? (isDark
                  ? Color.alphaBlend(
                      accent.withValues(alpha: 0.08),
                      c.surface,
                    )
                  : Color.alphaBlend(
                      accent.withValues(alpha: 0.05),
                      c.surface,
                    ))
            : c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: isDark
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.22),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ]
            : [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.16 : 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: accent.withValues(alpha: isDark ? 0.28 : 0.22),
                  ),
                ),
                child: Icon(icon, color: accent, size: 18),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  maxLines: 1,
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: highlightRim ? accent : c.textMuted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );

    if (onTap == null) return tile;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        splashColor: Colors.transparent,
        highlightColor: accent.withValues(alpha: 0.08),
        child: tile,
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          color: c.textMuted,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.0,
        ),
      ),
    );
  }
}

class _SettingsGroupCard extends StatelessWidget {
  final List<Widget> children;

  const _SettingsGroupCard({required this.children});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border, width: 1),
        boxShadow: isDark
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.22),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ]
            : [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: children,
          ),
        ),
      ),
    );
  }
}

class _SettingsDivider extends StatelessWidget {
  const _SettingsDivider();

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Divider(
      height: 1,
      thickness: 1,
      indent: 64,
      color: c.border,
    );
  }
}

class _SettingsRow extends StatelessWidget {
  final IconData icon;
  final Color iconAccent;
  final String title;
  final Color? titleColor;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _SettingsRow({
    required this.icon,
    required this.iconAccent,
    required this.title,
    this.titleColor,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final isDark = context.isDarkTheme;

    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: iconAccent.withValues(alpha: isDark ? 0.14 : 0.10),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: iconAccent.withValues(alpha: isDark ? 0.24 : 0.18),
              ),
            ),
            child: Icon(icon, color: iconAccent, size: 19),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: titleColor ?? c.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      color: c.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            trailing!,
          ],
        ],
      ),
    );

    if (onTap == null) return content;
    return InkWell(
      onTap: onTap,
      splashColor: Colors.transparent,
      highlightColor: c.primary.withValues(alpha: 0.06),
      child: content,
    );
  }
}

class _EntranceMotion extends StatelessWidget {
  final int delayFactor;
  final Widget child;

  const _EntranceMotion({
    required this.delayFactor,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 280 + delayFactor * 80),
      curve: Curves.easeOutCubic,
      builder: (context, t, inner) {
        return Opacity(
          opacity: 0.65 + 0.35 * t,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * 8),
            child: inner,
          ),
        );
      },
      child: child,
    );
  }
}

class _EditNameDialog extends StatefulWidget {
  final String initialName;

  const _EditNameDialog({required this.initialName});

  @override
  State<_EditNameDialog> createState() => _EditNameDialogState();
}

class _EditNameDialogState extends State<_EditNameDialog> {
  late String _name;

  @override
  void initState() {
    super.initState();
    _name = widget.initialName;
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
        s.t('Ваше имя', 'Your name'),
        style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700),
      ),
      content: TextFormField(
        initialValue: widget.initialName,
        maxLength: 15,
        onChanged: (v) => _name = v,
        style: TextStyle(color: c.textPrimary),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.t('Отмена', 'Cancel')),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, _name),
          child: Text(s.t('Сохранить', 'Save')),
        ),
      ],
    );
  }
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  bool _understood = false;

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
        s.t('Удалить аккаунт?', 'Delete account?'),
        style: TextStyle(color: c.danger, fontWeight: FontWeight.w700),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.t(
              'Будут безвозвратно удалены:\n• ваш аккаунт FitStreak;\n• весь облачный прогресс и запись в лиге;\n• все локальные данные на этом устройстве.',
              'This permanently deletes:\n• your FitStreak account;\n• all cloud progress and league records;\n• all local data on this device.',
            ),
            style: TextStyle(color: c.textSecondary, height: 1.4, fontSize: 13),
          ),
          const SizedBox(height: 12),
          CheckboxListTile(
            value: _understood,
            onChanged: (v) => setState(() => _understood = v ?? false),
            activeColor: c.danger,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(
              s.t(
                'Я понимаю, что данные нельзя восстановить',
                'I understand data cannot be recovered',
              ),
              style: TextStyle(color: c.textPrimary, fontSize: 13),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(s.t('Отмена', 'Cancel')),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: c.danger),
          onPressed: _understood ? () => Navigator.pop(context, true) : null,
          child: Text(s.t('Удалить навсегда', 'Delete permanently')),
        ),
      ],
    );
  }
}
