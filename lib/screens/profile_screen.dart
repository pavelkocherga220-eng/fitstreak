import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/legal_config.dart';
import '../config/store_config.dart';
import '../logic/notification_phrases.dart';
import '../providers/app_info_provider.dart';
import '../providers/auth_provider.dart';
import '../services/ad_service.dart';
import '../l10n/app_strings.dart';
import '../logic/league_engine.dart' as league_engine;
import '../logic/monthly_challenge_logic.dart' as monthly_logic;
import '../logic/streak_society_logic.dart' as streak_society_logic;
import '../models/cosmetic_item.dart';
import '../models/league_division.dart';
import '../providers/streak_provider.dart';
import '../providers/theme_provider.dart';
import '../services/auth_service.dart';
import '../services/avatar_service.dart';
import '../services/error_reporter.dart';
import '../services/home_widget_sync_service.dart';
import '../services/league_data_source.dart';
import '../services/notification_service.dart';
import '../services/paywall_navigator.dart';
import '../services/remote_config_service.dart';
import '../services/review_service.dart';
import '../services/subscription_service.dart';
import '../services/workout_music_service.dart';
import '../theme/app_theme.dart';
import '../widgets/icon_skin_picker_sheet.dart';
import '../widgets/cosmetic_backgrounds.dart';
import '../widgets/crystal_shop_pill.dart';
import '../widgets/monthly_badges_shelf.dart';
import '../widgets/user_avatar.dart';
import 'achievements_screen.dart';
import 'analytics_screen.dart';
import 'auth_dialogs.dart';
import 'avatar_picker_sheet.dart';
import 'shop_screen.dart';


part 'profile_screen_hero.dart';
part 'profile_screen_widgets.dart';
part 'profile_screen_dialogs.dart';

const Color _skyBlue = Color(0xFF38BDF8);
const Color _violetAccent = Color(0xFFA78BFA);

class ProfileScreen extends ConsumerStatefulWidget {
  final Color primaryColor;
  final Color secondaryColor;
  final VoidCallback onExport;
  final VoidCallback onImport;

  const ProfileScreen({
    super.key,
    required this.primaryColor,
    required this.secondaryColor,
    required this.onExport,
    required this.onImport,
  });

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _isProcessingAccount = false;
  bool _accountDialogOpen = false;
  bool? _notificationsEnabled;

  void _setProcessingAccount(bool value) {
    if (!mounted) return;
    setState(() => _isProcessingAccount = value);
  }

  @override
  void initState() {
    super.initState();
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
    NotificationTone? overrideTone,
  }) async {
    final st = ref.read(streakProvider);
    final hasProAccess = ref.read(hasProAccessProvider);
    final cachedRoom = ref.read(lastLeagueRoomProvider);
    final seasonWeek = st.seasonWeek.isNotEmpty
        ? st.seasonWeek
        : league_engine.utcSeasonWeekKey(clock.now().toUtc());
    final useCached = cachedRoom != null &&
        cachedRoom.division == st.leagueDivision &&
        cachedRoom.seasonWeek == seasonWeek;
    await scheduleRemindersForState(
      st,
      isEn: isEn,
      overrideTimes: overrideTimes,
      overrideRescue: overrideRescue,
      overrideTone: overrideTone,
      hasProAccess: hasProAccess,
      leagueRealMembers: useCached ? cachedRoom.members : const [],
      currentUserUid: useCached ? cachedRoom.userUid : null,
    );
  }

  Future<void> _safeRescheduleReminders({
    required bool isEn,
    List<TimeOfDay>? overrideTimes,
    bool? overrideRescue,
    NotificationTone? overrideTone,
  }) async {
    try {
      await _rescheduleProfileReminders(
        isEn: isEn,
        overrideTimes: overrideTimes,
        overrideRescue: overrideRescue,
        overrideTone: overrideTone,
      );
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'ProfileScreen.rescheduleReminders',
      );
    }
  }

  Future<void> _requestNotificationPermissions() async {
    final isEn = AppStrings.of(context).isEn;
    final granted = await requestNotificationPermission();
    if (!mounted) return;
    setState(() => _notificationsEnabled = granted);
    if (granted) {
      await _safeRescheduleReminders(isEn: isEn);
    }
  }

  Future<void> _onTestNotification() async {
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final accentThemeId = ref.read(effectiveAccentThemeIdProvider);
    final accentColor = resolveAccentPalette(
      accentThemeId,
      brightness: Brightness.dark,
    ).primary;
    final sent = await sendTestNotification(
      isEn: s.isEn,
      accentColor: accentColor,
    );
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

  Future<void> _openUrl(Uri url) async {
    final s = AppStrings.of(context);
    try {
      final ok = await launchUrl(url, mode: LaunchMode.externalApplication);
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

  Future<void> _handleLinkEmail() async {
    if (_isProcessingAccount || _accountDialogOpen) return;
    final authService = ref.read(authServiceProvider);
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    _accountDialogOpen = true;
    try {
      final result = await showLinkEmailDialog(
        context,
        onLink: (email, password) => authService.linkWithEmailPassword(
          email: email,
          password: password,
        ),
        onConfirmSwitch: (email, password) =>
            authService.switchToExistingEmailAccount(
          email: email,
          password: password,
        ),
      );
      if (!mounted || result == null || !result.isSuccess) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            s.t(
              'Email привязан. Прогресс сохранён.',
              'Email linked. Your progress is preserved.',
            ),
          ),
        ),
      );
    } finally {
      _accountDialogOpen = false;
    }
  }

  Future<void> _handleSignInEmail({required bool isGuest}) async {
    if (_isProcessingAccount || _accountDialogOpen) return;
    final authService = ref.read(authServiceProvider);
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    _accountDialogOpen = true;
    try {
      final result = await showSignInEmailDialog(
        context,
        confirmSwitchFromGuest: isGuest,
        onSignIn: (email, password) => authService.switchToExistingEmailAccount(
          email: email,
          password: password,
        ),
        onForgotPassword: (email) => authService.sendPasswordResetEmail(email),
      );
      if (!mounted || result == null || !result.isSuccess) return;
      await _safeRescheduleReminders(isEn: s.isEn);
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            s.t('Прогресс синхронизирован.', 'Progress synced.'),
          ),
        ),
      );
    } finally {
      _accountDialogOpen = false;
    }
  }

  Future<void> _handleGoogleSignIn({required bool isGuest}) async {
    if (_isProcessingAccount || _accountDialogOpen) return;
    if (!ref.read(storeConfigProvider).isGooglePlay) return;
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (isGuest) {
      _accountDialogOpen = true;
      bool confirmed;
      try {
        confirmed = await showAccountConflictDialog(
          context,
          targetAccountLabel: 'Google',
        );
      } finally {
        _accountDialogOpen = false;
      }
      if (!mounted || !confirmed) return;
    }
    setState(() => _isProcessingAccount = true);
    try {
      final authService = ref.read(authServiceProvider);
      final result = await authService.signInWithGoogle(backupPrevious: isGuest);
      if (!mounted) return;
      if (!result.isSuccess) {
        if (result.status == AuthActionStatus.cancelled) return;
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
      await ref.read(streakProvider.notifier).loadFromCloud();
      if (!mounted) return;
      await _safeRescheduleReminders(isEn: s.isEn);
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            s.t('Прогресс синхронизирован.', 'Progress synced.'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isProcessingAccount = false);
    }
  }

  Future<void> _handleSignOut() async {
    if (_isProcessingAccount) return;
    setState(() => _isProcessingAccount = true);
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(authServiceProvider).signOut();
      if (!mounted) return;
      await _safeRescheduleReminders(isEn: s.isEn);
      if (!mounted) return;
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
    if (_isProcessingAccount || _accountDialogOpen) return;
    final authService = ref.read(authServiceProvider);
    final user =
        ref.read(authUserStreamProvider).valueOrNull ?? authService.currentUser;
    if (user == null) return;

    _accountDialogOpen = true;
    DeleteDialogResult? dialogResult;
    try {
      dialogResult = await showDeleteAccountDialog(
        context,
        user: user,
        onForgotPassword: (email) => authService.sendPasswordResetEmail(email),
      );
    } finally {
      _accountDialogOpen = false;
    }
    if (dialogResult == null || !dialogResult.confirmed || !mounted) return;

    setState(() => _isProcessingAccount = true);
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await authService.deleteAccount(
        password: dialogResult.password,
      );
      if (!mounted) return;

      switch (result) {
        case DeleteAccountResult.success:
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
        case DeleteAccountResult.offline:
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                s.t(
                  'Удаление аккаунта доступно только при подключении к интернету.',
                  'Account deletion requires an internet connection.',
                ),
              ),
            ),
          );
        case DeleteAccountResult.invalidCredentials:
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                s.t(
                  'Неверный пароль. Попробуйте снова или нажмите «Забыли пароль?».',
                  'Incorrect password. Try again or tap "Forgot password?".',
                ),
              ),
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


  String _formatClockTime(int totalSeconds) {
    final h = totalSeconds ~/ 3600;
    final m = (totalSeconds % 3600) ~/ 60;
    final sec = totalSeconds % 60;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
  }


  void _openAnalytics() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AnalyticsScreen()),
    );
  }

  void _openPaywall() {
    PaywallNavigator.open(
      context,
      ref,
      trigger: PaywallTrigger.profileBanner,
    );
  }

  void _showWidgetPinSheet() {
    final s = AppStrings.of(context);
    final c = context.appColors;

    Future<void> pin(BuildContext sheetCtx, HomeWidgetFormat format) async {
      Navigator.pop(sheetCtx);
      final messenger = ScaffoldMessenger.of(context);
      final service = ref.read(homeWidgetSyncServiceProvider);
      await service.sync(
        ref.read(streakProvider),
        localeCode: s.isEn ? 'en' : 'ru',
        force: true,
      );
      final ok = await service.requestPinWidget(format);
      if (!mounted) return;
      if (!ok) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              s.t(
                'Добавьте виджет FitStreak вручную через меню рабочего стола.',
                'Add the FitStreak widget manually from your home screen menu.',
              ),
            ),
          ),
        );
      }
    }

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheetLg)),
      ),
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
                s.t('Живой виджет на рабочий стол', 'Live home screen widget'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                s.t(
                  'Обновляется автоматически утром и вечером без открытия приложения.',
                  'Updates automatically morning and evening without opening the app.',
                ),
                style: TextStyle(fontSize: 13, color: c.textSecondary),
              ),
              const SizedBox(height: 16),
              AppCard(
                onTap: () => pin(sheetCtx, HomeWidgetFormat.compact2x2),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                backgroundColor: c.surfaceElevated,
                borderColor: c.border,
                child: Row(
                  children: [
                    Icon(Icons.widgets_rounded, color: c.primary, size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.t('2×2 · Компактный', '2×2 · Compact'),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: c.textPrimary,
                            ),
                          ),
                          Text(
                            s.t(
                              'Стрик, маскот и быстрый старт',
                              'Streak, mascot & quick start',
                            ),
                            style: TextStyle(fontSize: 12, color: c.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.add_circle_outline_rounded, color: c.primary),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              AppCard(
                onTap: () => pin(sheetCtx, HomeWidgetFormat.wide4x2),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                backgroundColor: c.surfaceElevated,
                borderColor: c.border,
                child: Row(
                  children: [
                    Icon(Icons.view_agenda_rounded, color: c.success, size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.t('4×2 · Широкий', '4×2 · Wide'),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: c.textPrimary,
                            ),
                          ),
                          Text(
                            s.t(
                              'Стрик, 7-дневный прогресс, маскот и спасение',
                              'Streak, 7-day strip, mascot & rescue',
                            ),
                            style: TextStyle(fontSize: 12, color: c.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.add_circle_outline_rounded, color: c.success),
                  ],
                ),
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
    final billingEnabled = ref.watch(storeConfigProvider).billingEnabled;
    final isPro = ref.watch(subscriptionProvider).isPro;
    final avatarRecord = ref.watch(userAvatarProvider);
    final currentUserInfo = ref.watch(authUserStreamProvider).valueOrNull ??
        ref.read(authServiceProvider).currentUser;
    final avatarUid = currentUserInfo?.uid ?? 'me';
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
        actions: const [
          Center(child: CrystalShopPill()),
          SizedBox(width: 16),
        ],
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
              uid: avatarUid,
              userName: state.userName,
              avatarIndex: state.avatarIndex,
              avatarB64: avatarRecord?.hasPhoto == true
                  ? avatarRecord!.base64
                  : null,
              avatarMime: avatarRecord?.hasPhoto == true
                  ? avatarRecord!.mime
                  : null,
              avatarUpdatedAt: avatarRecord?.updatedAt,
              level: notifier.level,
              currentLevelXp: notifier.currentLevelXp,
              requiredLevelXp: notifier.requiredLevelXp,
              levelProgress: notifier.levelProgress,
              isPro: isPro,
              showProBadge: billingEnabled,
              equippedFrameId: state.equippedFrameId,
              equippedBadgeId: state.equippedBadgeId,
              equippedProfileBgId: state.equippedProfileBgId,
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
                        child: Builder(
                          builder: (_) {
                            final societyActive =
                                streak_society_logic.isStreakSocietyActive(
                              state,
                              now: clock.now(),
                            );
                            final streakAccent = societyActive
                                ? (isDark
                                    ? const Color(0xFFF5B731)
                                    : const Color(0xFFB45309))
                                : c.primary;
                            final bestLabel = s.t(
                              'Рекорд: ${s.streakShort(state.maxStreak, isWeekly: state.isWeeklyStreak)}',
                              'Best: ${s.streakShort(state.maxStreak, isWeekly: state.isWeeklyStreak)}',
                            );
                            return _BentoStatTile(
                              icon: Icons.local_fire_department_rounded,
                              accent: streakAccent,
                              highlightRim: true,
                              label: societyActive
                                  ? s.t('Клуб стрика', 'Streak Society')
                                  : s.t('Стрик', 'Streak'),
                              value: s.streakShort(
                                state.streakCount,
                                isWeekly: state.isWeeklyStreak,
                              ),
                              subtitle: bestLabel,
                            );
                          },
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
          const SizedBox(height: 18),

          // 2.5. Collectible Monthly Badges Shelf (Wave 2 #56)
          MonthlyBadgesShelf(
            unlockedBadges: state.unlockedMonthlyBadges,
            currentProgress: monthly_logic.resolveMonthlyChallenge(
              state.monthlyQuestProgress,
              clock.now(),
              unlockedMonthlyBadges: state.unlockedMonthlyBadges,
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
              if (billingEnabled) ...[
                const _SettingsDivider(),
                _SettingsRow(
                  icon: Icons.workspace_premium_rounded,
                  iconAccent: c.warning,
                  title: 'FitStreak Pro',
                  titleColor: c.warning,
                  subtitle: isPro
                      ? s.t('Подписка активна', 'Subscription active')
                      : s.proOfferFor(
                          RemoteConfigService.current.paywallTrialDays,
                        ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: c.textMuted,
                    size: 20,
                  ),
                  onTap: _openPaywall,
                ),
              ],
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
                icon: Icons.widgets_rounded,
                iconAccent: c.success,
                title: s.t('Виджет на рабочий стол', 'Home screen widget'),
                subtitle: s.t(
                  'Живой виджет 2×2 или 4×2 с маскотом',
                  'Live 2×2 or 4×2 widget with mascot',
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: c.textMuted,
                  size: 20,
                ),
                onTap: _showWidgetPinSheet,
              ),
              if (ref.watch(storeConfigProvider).iconSkinsSupported) ...[
                const _SettingsDivider(),
                _SettingsRow(
                  icon: Icons.app_shortcut_rounded,
                  iconAccent: c.primary,
                  title: s.t('Скин иконки', 'Icon skin'),
                  subtitle: s.t(
                    'Выберите оформление ярлыка приложения',
                    'Choose your app icon style',
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: c.textMuted,
                    size: 20,
                  ),
                  onTap: () => showIconSkinPickerSheet(context),
                ),
              ],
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
                      final messenger = ScaffoldMessenger.of(context);
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: const TimeOfDay(hour: 9, minute: 0),
                      );
                      if (picked == null || !mounted) return;
                      final currentTimes = ref.read(streakProvider).reminderTimes;
                      final isDuplicate = currentTimes.any(
                        (t) =>
                            t.hour == picked.hour && t.minute == picked.minute,
                      );
                      if (isDuplicate) {
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              s.t(
                                'Это время уже добавлено.',
                                'This time is already added.',
                              ),
                            ),
                          ),
                        );
                        return;
                      }
                      final newTimes = [...currentTimes, picked]
                        ..sort(
                          (a, b) => (a.hour * 60 + a.minute).compareTo(
                            b.hour * 60 + b.minute,
                          ),
                        );
                      ref
                          .read(streakProvider.notifier)
                          .setReminderTimes(newTimes);
                      await _safeRescheduleReminders(
                        isEn: isEn,
                        overrideTimes: newTimes,
                      );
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
                            padding: const EdgeInsets.only(left: 12),
                            decoration: BoxDecoration(
                              color: c.surfaceElevated,
                              borderRadius: BorderRadius.circular(12),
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
                                Semantics(
                                  button: true,
                                  label: s.t(
                                    'Удалить напоминание ${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
                                    'Remove reminder ${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
                                  ),
                                  child: InkWell(
                                    onTap: () {
                                      final newTimes = state.reminderTimes
                                          .where((t) => t != time)
                                          .toList();
                                      ref
                                          .read(streakProvider.notifier)
                                          .setReminderTimes(newTimes);
                                      _safeRescheduleReminders(
                                        isEn: s.isEn,
                                        overrideTimes: newTimes,
                                      );
                                    },
                                    borderRadius: BorderRadius.circular(12),
                                    child: SizedBox(
                                      width: 48,
                                      height: 48,
                                      child: Icon(
                                        Icons.close_rounded,
                                        color: c.textMuted,
                                        size: 16,
                                      ),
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
              const _SettingsDivider(),
              _SettingsRow(
                icon: Icons.nights_stay_rounded,
                iconAccent: c.warning,
                title: s.t(
                  'Вечернее спасение стрика',
                  'Evening streak rescue',
                ),
                subtitle: s.t(
                  'Напоминания в 20:00 и 22:00, если тренировка не завершена',
                  'Smart nudges at 20:00 & 22:00 if unfinished',
                ),
                trailing: Switch(
                  value: state.streakRescueNotificationsEnabled,
                  onChanged: (val) async {
                    final isEn = s.isEn;
                    ref.read(streakProvider.notifier).setStreakRescueEnabled(val);
                    await _safeRescheduleReminders(
                      isEn: isEn,
                      overrideRescue: val,
                    );
                  },
                ),
              ),
              const _SettingsDivider(),
              _SettingsRow(
                icon: Icons.record_voice_over_rounded,
                iconAccent: c.primary,
                title: s.t('Тон уведомлений', 'Notification tone'),
                subtitle: state.notificationTone.localizedDescription(s),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(64, 0, 14, 14),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final tone in NotificationTone.values)
                        Semantics(
                          button: true,
                          selected: state.notificationTone == tone,
                          label: tone.localizedLabel(s),
                          child: InkWell(
                            key: Key('notification_tone_${tone.id}'),
                            borderRadius: BorderRadius.circular(12),
                            onTap: () async {
                              final isEn = s.isEn;
                              ref
                                  .read(streakProvider.notifier)
                                  .setNotificationTone(tone);
                              await _safeRescheduleReminders(
                                isEn: isEn,
                                overrideTone: tone,
                              );
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              constraints: const BoxConstraints(
                                minHeight: 48,
                                minWidth: 48,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: state.notificationTone == tone
                                    ? c.primary.withValues(alpha: 0.14)
                                    : c.surfaceElevated,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: state.notificationTone == tone
                                      ? c.primary
                                      : c.border,
                                  width: state.notificationTone == tone
                                      ? 1.5
                                      : 1,
                                ),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    tone.localizedLabel(s),
                                    style: TextStyle(
                                      color: state.notificationTone == tone
                                          ? c.primary
                                          : c.textPrimary,
                                      fontSize: 12.5,
                                      fontWeight: state.notificationTone == tone
                                          ? FontWeight.w700
                                          : FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const _SettingsDivider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(64, 12, 14, 14),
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
          Builder(
            builder: (context) {
              final storeConfig = ref.watch(storeConfigProvider);
              final authService = ref.watch(authServiceProvider);
              final authAsync = ref.watch(authUserStreamProvider);
              final currentUser =
                  authAsync.valueOrNull ?? authService.currentUser;
              final isSignedIn = currentUser != null;
              final isGuest = currentUser?.isAnonymous ?? false;

              return _SettingsGroupCard(
                children: [
                  if (currentUser == null) ...[
                    _SettingsRow(
                      icon: Icons.email_outlined,
                      iconAccent: c.primary,
                      title: s.t('Войти по Email', 'Sign in with Email'),
                      subtitle: s.t(
                        'Синхронизация прогресса и лиг',
                        'Sync progress & leaderboards',
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: c.textMuted,
                        size: 20,
                      ),
                      onTap: _isProcessingAccount
                          ? null
                          : () => _handleSignInEmail(isGuest: false),
                    ),
                    if (storeConfig.isGooglePlay) ...[
                      const _SettingsDivider(),
                      _SettingsRow(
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
                        onTap: _isProcessingAccount
                            ? null
                            : () => _handleGoogleSignIn(isGuest: false),
                      ),
                    ],
                  ] else if (isGuest) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: c.primary.withValues(alpha: 0.14),
                            child: Icon(
                              Icons.person_outline_rounded,
                              size: 18,
                              color: c.primary,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.t('Гостевой профиль', 'Guest profile'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: c.textPrimary,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  s.t(
                                    'Привяжите Email, чтобы не потерять прогресс',
                                    'Link Email to protect your progress',
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: c.textSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const _SettingsDivider(),
                    _SettingsRow(
                      icon: Icons.link_rounded,
                      iconAccent: c.primary,
                      title: s.t('Привязать Email', 'Link Email'),
                      subtitle: s.t(
                        'Сохраняет текущий ID, кристаллы и лигу',
                        'Keeps your current ID, crystals & league',
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: c.textMuted,
                        size: 20,
                      ),
                      onTap: _isProcessingAccount ? null : _handleLinkEmail,
                    ),
                    const _SettingsDivider(),
                    _SettingsRow(
                      icon: Icons.login_rounded,
                      iconAccent: _skyBlue,
                      title: s.t(
                        'Войти в существующий аккаунт',
                        'Sign in to existing account',
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: c.textMuted,
                        size: 20,
                      ),
                      onTap: _isProcessingAccount
                          ? null
                          : () => _handleSignInEmail(isGuest: true),
                    ),
                    if (storeConfig.isGooglePlay) ...[
                      const _SettingsDivider(),
                      _SettingsRow(
                        icon: Icons.account_circle_outlined,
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
                        onTap: _isProcessingAccount
                            ? null
                            : () => _handleGoogleSignIn(isGuest: true),
                      ),
                    ],
                  ] else ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          UserAvatar(
                            uid: currentUser.uid,
                            displayName: currentUser.displayName ??
                                state.userName,
                            avatarIndex: state.avatarIndex,
                            avatarB64: avatarRecord?.hasPhoto == true
                                ? avatarRecord!.base64
                                : null,
                            avatarMime: avatarRecord?.hasPhoto == true
                                ? avatarRecord!.mime
                                : null,
                            avatarUpdatedAt: avatarRecord?.updatedAt,
                            showPresetEmblem: true,
                            size: 36,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  currentUser.displayName ??
                                      s.t('Пользователь', 'User'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: c.textPrimary,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if ((currentUser.email ?? '').isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    currentUser.email!,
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
                    ),
                  ],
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
                  _SettingsRow(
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
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),

          // 6. About
          _SectionHeader(title: s.t('О ПРИЛОЖЕНИИ', 'ABOUT')),
          _SettingsGroupCard(
            children: [
              _SettingsRow(
                icon: Icons.star_outline_rounded,
                iconAccent: c.primary,
                title: s.t('Оценить приложение', 'Rate the app'),
                trailing: Icon(
                  Icons.open_in_new_rounded,
                  color: c.textMuted,
                  size: 17,
                ),
                onTap: () async {
                  final ok = await ReviewService.openManualReview(
                    storeConfig: ref.read(storeConfigProvider),
                  );
                  if (!ok && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          s.t('Не удалось открыть ссылку', 'Could not open link'),
                        ),
                      ),
                    );
                  }
                },
              ),
              const _SettingsDivider(),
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
                onTap: () => _openUrl(
                  LegalConfig.privacyPolicyUrlForLocale(
                    Localizations.maybeLocaleOf(context),
                  ),
                ),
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
                onTap: () => _openUrl(
                  LegalConfig.termsOfUseUrlForLocale(
                    Localizations.maybeLocaleOf(context),
                  ),
                ),
              ),
              if (ref.watch(storeConfigProvider).adsSupported &&
                  AdService.isPrivacyOptionsRequired) ...[
                const _SettingsDivider(),
                _SettingsRow(
                  icon: Icons.privacy_tip_rounded,
                  iconAccent: c.textSecondary,
                  title: s.t(
                    'Настройки рекламы (GDPR)',
                    'Ad privacy settings',
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: c.textMuted,
                    size: 20,
                  ),
                  onTap: () async {
                    await AdService.showPrivacyOptionsForm();
                    if (mounted) setState(() {});
                  },
                ),
              ],
            ],
          ),
          const SizedBox(height: 22),
          Text(
            'FitStreak v${ref.watch(appVersionProvider).valueOrNull ?? LegalConfig.displayVersion}',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: c.textMuted,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          GestureDetector(
            onTap: () => _openUrl(LegalConfig.repdbUrl),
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
