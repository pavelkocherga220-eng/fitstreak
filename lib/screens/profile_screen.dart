import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/legal_config.dart';
import '../l10n/app_strings.dart';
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

  @override
  void initState() {
    super.initState();
    _userStream = AuthService().userStream;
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
        await scheduleReminders(ref.read(streakProvider).reminderTimes);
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

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final state = ref.watch(streakProvider);
    final notifier = ref.read(streakProvider.notifier);
    final themeMode = ref.watch(themeModeProvider);
    final isDark = themeMode == ThemeMode.dark;
    final avatarStyle = _avatarStyles[state.avatarIndex % _avatarStyles.length];
    final initials = _initials(state.userName);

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
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
        children: [
          // 1. Атлетичный верхний баннер (Концепт 2)
          Container(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [c.surfaceElevated, c.surface],
              ),
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(color: c.border),
            ),
            child: Column(
              children: [
                GestureDetector(
                  onTap: _showAvatarSelector,
                  child: Container(
                    width: 68,
                    height: 68,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.bg,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: avatarStyle.accent.withValues(alpha: 0.7),
                        width: 2,
                      ),
                    ),
                    child: avatarStyle.emblem != null
                        ? Icon(
                            avatarStyle.emblem,
                            size: 30,
                            color: avatarStyle.accent,
                          )
                        : Text(
                            initials,
                            style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              color: c.textPrimary,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: _showEditNameDialog,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          state.userName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: c.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(Icons.edit_outlined, size: 15, color: c.textMuted),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  s.t(
                    'Уровень ${notifier.level} · ${notifier.currentLevelXp} / ${notifier.requiredLevelXp} XP',
                    'Level ${notifier.level} · ${notifier.currentLevelXp} / ${notifier.requiredLevelXp} XP',
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    color: c.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: notifier.levelProgress,
                    minHeight: 6,
                    backgroundColor: c.bg,
                    valueColor: AlwaysStoppedAnimation<Color>(c.primary),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 2. Асимметричная bento-сетка: Стрик слева + Тренировки и Время справа
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: AppCard(
                    padding: const EdgeInsets.all(16),
                    borderColor: c.primary.withValues(alpha: 0.65),
                    backgroundColor: c.primary.withValues(alpha: 0.08),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              s.t('Стрик', 'Streak'),
                              style: TextStyle(
                                color: c.primary,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Icon(
                              Icons.local_fire_department_rounded,
                              color: c.primary,
                              size: 22,
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.streakShort(
                                state.streakCount,
                                isWeekly: state.isWeeklyStreak,
                              ),
                              style: TextStyle(
                                color: c.textPrimary,
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.6,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              s.t(
                                'Рекорд: ${s.streakShort(state.maxStreak, isWeekly: state.isWeeklyStreak)}',
                                'Best: ${s.streakShort(state.maxStreak, isWeekly: state.isWeeklyStreak)}',
                              ),
                              style: TextStyle(
                                color: c.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    children: [
                      Expanded(
                        child: AppCard(
                          padding: const EdgeInsets.all(14),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const AnalyticsScreen(),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      s.t('Тренировки', 'Workouts'),
                                      style: TextStyle(
                                        color: c.textSecondary,
                                        fontSize: 12,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${state.totalWorkoutsCompleted}',
                                      style: TextStyle(
                                        color: c.textPrimary,
                                        fontSize: 20,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.bar_chart_rounded,
                                color: c.primary,
                                size: 22,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: AppCard(
                          padding: const EdgeInsets.all(14),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const AnalyticsScreen(),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      s.t('Всего времени', 'Total time'),
                                      style: TextStyle(
                                        color: c.textSecondary,
                                        fontSize: 12,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _formatClockTime(state.totalSecondsSpent),
                                      style: TextStyle(
                                        color: c.textPrimary,
                                        fontSize: 20,
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.schedule_rounded,
                                color: c.textSecondary,
                                size: 22,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              s.t('ПРОГРЕСС', 'PROGRESS'),
              style: TextStyle(
                color: c.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.9,
              ),
            ),
          ),

          // 3. Полноширинные строки: Аналитика, Достижения и Магазин
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    Icons.bar_chart_rounded,
                    color: c.success,
                    size: 22,
                  ),
                  title: Text(
                    s.t('Аналитика и история', 'Analytics & History'),
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    s.t(
                      'Календарь, баланс мышц и прогресс',
                      'Calendar, muscle balance & history',
                    ),
                    style: TextStyle(color: c.textSecondary, fontSize: 12),
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: c.textMuted,
                  ),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const AnalyticsScreen(),
                    ),
                  ),
                ),
                Divider(height: 1, color: c.border),
                ListTile(
                  leading: Icon(
                    Icons.military_tech_rounded,
                    color: c.primary,
                    size: 22,
                  ),
                  title: Text(
                    s.t(
                      'Достижения ($unlockedCount из ${notifier.achievements.length})',
                      'Achievements ($unlockedCount of ${notifier.achievements.length})',
                    ),
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: c.textMuted,
                  ),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const AchievementsScreen(),
                    ),
                  ),
                ),
                Divider(height: 1, color: c.border),
                ListTile(
                  leading: const Icon(
                    Icons.storefront_rounded,
                    color: Color(0xFF38BDF8),
                    size: 22,
                  ),
                  title: Text(
                    s.t(
                      'Магазин (${state.crystals} кристаллов)',
                      'Shop (${state.crystals} crystals)',
                    ),
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: c.textMuted,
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
              ],
            ),
          ),
          const SizedBox(height: 16),

          Padding(
            padding: const EdgeInsets.only(left: 4, top: 4, bottom: 8),
            child: Text(
              s.t('НАСТРОЙКИ', 'SETTINGS'),
              style: TextStyle(
                color: c.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.9,
              ),
            ),
          ),
          // 4. Настройки
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    isDark
                        ? Icons.dark_mode_outlined
                        : Icons.light_mode_outlined,
                    color: c.textSecondary,
                    size: 21,
                  ),
                  title: Text(
                    s.t('Тема', 'Theme'),
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        isDark
                            ? s.t('Тёмная', 'Dark')
                            : s.t('Светлая', 'Light'),
                        style: TextStyle(color: c.textSecondary, fontSize: 12),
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
                Divider(height: 1, color: c.border),
                ListTile(
                  leading: Icon(
                    Icons.music_note_rounded,
                    color: c.textSecondary,
                    size: 21,
                  ),
                  title: Text(
                    s.t('Фоновая музыка', 'Background music'),
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  subtitle: Text(
                    s.t(
                      'Автоподбор под режим тренировки',
                      'Auto-matched to workout mode',
                    ),
                    style: TextStyle(color: c.textMuted, fontSize: 12),
                  ),
                  trailing: Switch(
                    value: ref.watch(musicEnabledProvider),
                    onChanged: (v) =>
                        ref.read(musicEnabledProvider.notifier).setEnabled(v),
                  ),
                ),
                Divider(height: 1, color: c.border),
                ListTile(
                  leading: Icon(
                    Icons.language_rounded,
                    color: c.textSecondary,
                    size: 21,
                  ),
                  title: Text(
                    s.languageTitle,
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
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
                Divider(height: 1, color: c.border),
                ListTile(
                  leading: Icon(
                    Icons.notifications_none_rounded,
                    color: c.textSecondary,
                    size: 21,
                  ),
                  title: Text(
                    s.t('Напоминания', 'Reminders'),
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  subtitle: Text(
                    state.reminderTimes.isEmpty
                        ? s.t('Выключены', 'Off')
                        : s.t(
                            'Ежедневный сигнал',
                            'Daily reminder active',
                          ),
                    style: TextStyle(color: c.textMuted, fontSize: 12),
                  ),
                  trailing: IconButton(
                    icon: Icon(Icons.add_rounded, color: c.primary),
                    onPressed: () async {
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
                        await scheduleReminders(newTimes);
                      }
                    },
                  ),
                ),
                if (state.reminderTimes.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(54, 0, 16, 12),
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
                                      scheduleReminders(newTimes);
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
                Divider(height: 1, color: c.border),
                ListTile(
                  leading: Icon(
                    Icons.workspace_premium_rounded,
                    color: c.warning,
                    size: 21,
                  ),
                  title: Text(
                    'FitStreak Pro',
                    style: TextStyle(
                      color: c.warning,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: Text(
                    ref.watch(subscriptionProvider).isPro
                        ? s.t('Подписка активна', 'Subscription active')
                        : s.t('7 дней бесплатно', '7-day free trial'),
                    style: TextStyle(color: c.textSecondary, fontSize: 12),
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: c.textMuted,
                  ),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          const PaywallScreen(primaryColor: AppColors.primary),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          Padding(
            padding: const EdgeInsets.only(left: 4, top: 4, bottom: 8),
            child: Text(
              s.t('АККАУНТ И ДАННЫЕ', 'ACCOUNT & DATA'),
              style: TextStyle(
                color: c.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.9,
              ),
            ),
          ),
          // 5. Аккаунт и данные
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                StreamBuilder<User?>(
                  stream: _userStream,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Padding(
                        padding: EdgeInsets.all(16),
                        child: Center(
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      );
                    }
                    final user = snapshot.data;
                    if (user == null) {
                      return ListTile(
                        leading: Icon(
                          Icons.login_rounded,
                          color: c.primary,
                          size: 21,
                        ),
                        title: Text(
                          s.t('Войти через Google', 'Sign in with Google'),
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          s.t(
                            'Синхронизация прогресса и лиг',
                            'Sync progress & leaderboards',
                          ),
                          style: TextStyle(
                            color: c.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: c.textMuted,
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
                            await scheduleReminders(
                              ref.read(streakProvider).reminderTimes,
                            );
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
                    return ListTile(
                      leading:
                          user.photoURL != null && user.photoURL!.isNotEmpty
                          ? CircleAvatar(
                              radius: 16,
                              backgroundImage: NetworkImage(user.photoURL!),
                            )
                          : CircleAvatar(
                              radius: 16,
                              backgroundColor: c.surfaceElevated,
                              child: Icon(
                                Icons.person_rounded,
                                size: 18,
                                color: c.textSecondary,
                              ),
                            ),
                      title: Text(
                        user.displayName ?? s.t('Пользователь', 'User'),
                        style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        user.email ?? '',
                        style: TextStyle(color: c.textSecondary, fontSize: 12),
                      ),
                      trailing: TextButton(
                        onPressed: _isProcessingAccount ? null : _handleSignOut,
                        child: Text(
                          s.t('Выйти', 'Sign out'),
                          style: TextStyle(
                            color: c.danger,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    );
                  },
                ),
                Divider(height: 1, color: c.border),
                ListTile(
                  leading: Icon(
                    Icons.upload_outlined,
                    color: c.textSecondary,
                    size: 21,
                  ),
                  title: Text(
                    s.t('Экспорт данных', 'Export backup'),
                    style: TextStyle(color: c.textPrimary, fontSize: 14),
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: c.textMuted,
                  ),
                  onTap: widget.onExport,
                ),
                Divider(height: 1, color: c.border),
                ListTile(
                  leading: Icon(
                    Icons.download_outlined,
                    color: c.textSecondary,
                    size: 21,
                  ),
                  title: Text(
                    s.t('Импорт данных', 'Import backup'),
                    style: TextStyle(color: c.textPrimary, fontSize: 14),
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: c.textMuted,
                  ),
                  onTap: widget.onImport,
                ),
                Divider(height: 1, color: c.border),
                ListTile(
                  leading: Icon(
                    Icons.bug_report_outlined,
                    color: c.textSecondary,
                    size: 21,
                  ),
                  title: Text(
                    s.t('Сообщить об ошибке', 'Report a bug'),
                    style: TextStyle(color: c.textPrimary, fontSize: 14),
                  ),
                  trailing: Icon(
                    Icons.open_in_new_rounded,
                    color: c.textMuted,
                    size: 17,
                  ),
                  onTap: () => _openUrl(LegalConfig.bugReportUri),
                ),
                Divider(height: 1, color: c.border),
                ListTile(
                  leading: Icon(
                    Icons.privacy_tip_outlined,
                    color: c.textSecondary,
                    size: 21,
                  ),
                  title: Text(
                    s.t('Политика конфиденциальности', 'Privacy Policy'),
                    style: TextStyle(color: c.textPrimary, fontSize: 14),
                  ),
                  trailing: Icon(
                    Icons.open_in_new_rounded,
                    color: c.textMuted,
                    size: 17,
                  ),
                  onTap: () => _openUrl(LegalConfig.privacyPolicyUrl),
                ),
                Divider(height: 1, color: c.border),
                ListTile(
                  leading: Icon(
                    Icons.description_outlined,
                    color: c.textSecondary,
                    size: 21,
                  ),
                  title: Text(
                    s.t('Условия использования', 'Terms of Use'),
                    style: TextStyle(color: c.textPrimary, fontSize: 14),
                  ),
                  trailing: Icon(
                    Icons.open_in_new_rounded,
                    color: c.textMuted,
                    size: 17,
                  ),
                  onTap: () => _openUrl(LegalConfig.termsOfUseUrl),
                ),
                Divider(height: 1, color: c.border),
                StreamBuilder<User?>(
                  stream: _userStream,
                  builder: (context, snapshot) {
                    final isSignedIn = snapshot.data != null;
                    return ListTile(
                      leading: Icon(
                        Icons.delete_outline_rounded,
                        color: c.danger,
                        size: 21,
                      ),
                      title: Text(
                        isSignedIn
                            ? s.t(
                                'Удалить аккаунт и данные',
                                'Delete account & data',
                              )
                            : s.t(
                                'Сбросить локальные данные',
                                'Reset local data',
                              ),
                        style: TextStyle(color: c.danger, fontSize: 14),
                      ),
                      trailing: _isProcessingAccount
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(Icons.chevron_right_rounded, color: c.danger),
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
          ),
          const SizedBox(height: 20),
          Text(
            'FitStreak v${LegalConfig.appVersion}',
            textAlign: TextAlign.center,
            style: TextStyle(color: c.textMuted, fontSize: 12),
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
