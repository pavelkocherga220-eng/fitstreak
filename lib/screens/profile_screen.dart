import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/legal_config.dart';
import '../l10n/app_strings.dart';
import '../providers/streak_provider.dart';
import '../models/achievement.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../services/subscription_service.dart';
import 'paywall_screen.dart';
import 'shop_screen.dart';

const List<Map<String, dynamic>> avatars = [
  {'icon': Icons.fitness_center, 'color': Colors.orange},
  {'icon': Icons.directions_run, 'color': Colors.lightBlueAccent},
  {'icon': Icons.self_improvement, 'color': Colors.green},
  {'icon': Icons.directions_bike, 'color': Colors.purpleAccent},
  {'icon': Icons.sports_martial_arts, 'color': Colors.redAccent},
  {'icon': Icons.sports_basketball, 'color': Colors.amber},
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

  Future<void> _openUrl(Uri url) async {
    try {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось открыть ссылку')),
      );
    }
  }

  Future<void> _handleSignOut() async {
    if (_isProcessingAccount) return;
    setState(() => _isProcessingAccount = true);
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
        const SnackBar(
          content: Text('Вы вышли из аккаунта. Локальные данные очищены.'),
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
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await AuthService().deleteAccount();
      if (!mounted) return;

      switch (result) {
        case DeleteAccountResult.success:
          await ref.read(streakProvider.notifier).resetLocalData();
          messenger.showSnackBar(
            const SnackBar(
              content: Text('Аккаунт и все данные успешно удалены.'),
              backgroundColor: Colors.green,
            ),
          );
        case DeleteAccountResult.cancelled:
          messenger.showSnackBar(
            const SnackBar(content: Text('Удаление отменено.')),
          );
        case DeleteAccountResult.requiresRecentLogin:
        case DeleteAccountResult.failed:
          messenger.showSnackBar(
            const SnackBar(
              content: Text(
                'Не удалось удалить аккаунт. Проверьте интернет и попробуйте снова.',
              ),
              backgroundColor: Colors.redAccent,
            ),
          );
      }
    } finally {
      if (mounted) setState(() => _isProcessingAccount = false);
    }
  }

  Future<void> _handleResetLocalOnly() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        title: const Text(
          'Сбросить локальные данные?',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'Стрик, опыт, квесты и заметки на этом устройстве будут удалены без возможности восстановления.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Отмена', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: const Text(
              'Сбросить',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(streakProvider.notifier).resetLocalData();
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Локальные данные сброшены.')));
  }

  void _showLanguageSelector() {
    final currentLocale = ref.read(localeProvider);
    final s = AppStrings.of(context);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              s.languageTitle,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 16),
            for (final opt in [
              (code: null, label: s.languageSystem),
              (code: 'ru', label: s.languageRu),
              (code: 'en', label: s.languageEn),
            ])
              ListTile(
                title: Text(
                  opt.label,
                  style: TextStyle(
                    color: currentLocale?.languageCode == opt.code
                        ? widget.primaryColor
                        : Colors.white,
                    fontWeight: currentLocale?.languageCode == opt.code
                        ? FontWeight.bold
                        : FontWeight.normal,
                  ),
                ),
                trailing: currentLocale?.languageCode == opt.code
                    ? Icon(Icons.check_circle, color: widget.primaryColor)
                    : null,
                onTap: () {
                  ref.read(localeProvider.notifier).setLocaleCode(opt.code);
                  Navigator.pop(sheetCtx);
                },
              ),
          ],
        ),
      ),
    );
  }

  String _formatTime(int totalSeconds) {
    final h = totalSeconds ~/ 3600;
    final m = (totalSeconds % 3600) ~/ 60;
    if (h > 0) return '$h ч $m мин';
    return '$m мин';
  }

  Future<void> _showEditNameDialog() async {
    final state = ref.read(streakProvider);
    final newName = await showDialog<String>(
      context: context,
      builder: (_) => _EditNameDialog(
        initialName: state.userName,
        primaryColor: widget.primaryColor,
      ),
    );
    if (newName != null && mounted) {
      ref.read(streakProvider.notifier).updateUserName(newName);
    }
  }

  void _showAvatarSelector() {
    final state = ref.read(streakProvider);
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Выберите аватар',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 16,
              runSpacing: 16,
              alignment: WrapAlignment.center,
              children: List.generate(avatars.length, (index) {
                final isSelected = state.avatarIndex == index;
                final avatar = avatars[index];
                return GestureDetector(
                  onTap: () {
                    ref.read(streakProvider.notifier).updateAvatar(index);
                    Navigator.pop(sheetCtx);
                  },
                  child: Container(
                    width: 70,
                    height: 70,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: avatar['color'].withValues(
                        alpha: isSelected ? 0.3 : 0.1,
                      ),
                      border: Border.all(
                        color: isSelected
                            ? avatar['color']
                            : Colors.transparent,
                        width: 3,
                      ),
                    ),
                    child: Icon(
                      avatar['icon'],
                      color: avatar['color'],
                      size: 32,
                    ),
                  ),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(streakProvider);
    final notifier = ref.read(streakProvider.notifier);
    final progress = notifier.levelProgress;
    final currentAvatar = avatars[state.avatarIndex % avatars.length];

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(
        title: const Text('👤 Мой профиль'),
        centerTitle: true,
        backgroundColor: const Color(0xFF1E1E1E),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            // --- АВТОРИЗАЦИЯ ---
            StreamBuilder<User?>(
              stream: _userStream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const SizedBox(
                    height: 50,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final user = snapshot.data;
                if (user == null) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.login),
                      label: const Text(
                        'Войти через Google',
                        style: TextStyle(fontSize: 16),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        minimumSize: const Size(double.infinity, 50),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        final creds = await AuthService().signInWithGoogle();
                        if (creds == null) {
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Вход не выполнен. Попробуйте ещё раз.',
                              ),
                            ),
                          );
                          return;
                        }
                        final switched = await ref
                            .read(streakProvider.notifier)
                            .loadFromCloud();
                        // Облачные данные могли принести другие времена напоминаний
                        try {
                          await scheduleReminders(
                            ref.read(streakProvider).reminderTimes,
                          );
                        } catch (_) {}
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              switched
                                  ? 'Вход под другим аккаунтом: загружен его прогресс. Прежние данные сохранены локально.'
                                  : 'Успешный вход! Прогресс синхронизирован.',
                            ),
                          ),
                        );
                      },
                    ),
                  );
                } else {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: Row(
                      children: [
                        user.photoURL != null && user.photoURL!.isNotEmpty
                            ? CircleAvatar(
                                backgroundImage: NetworkImage(user.photoURL!),
                              )
                            : const CircleAvatar(child: Icon(Icons.person)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                user.displayName ?? 'Пользователь',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                user.email ?? '',
                                style: const TextStyle(
                                  color: Colors.white54,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: _isProcessingAccount
                              ? null
                              : _handleSignOut,
                          child: const Text(
                            'Выйти',
                            style: TextStyle(color: Colors.redAccent),
                          ),
                        ),
                      ],
                    ),
                  );
                }
              },
            ),

            // --- АВАТАР И УРОВЕНЬ ---
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    currentAvatar['color'].withValues(alpha: 0.2),
                    Colors.transparent,
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: currentAvatar['color'].withValues(alpha: 0.5),
                ),
              ),
              child: Column(
                children: [
                  GestureDetector(
                    onTap: _showAvatarSelector,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0.8, end: 1.0),
                      duration: const Duration(milliseconds: 500),
                      curve: Curves.easeOutBack,
                      builder: (context, scale, child) =>
                          Transform.scale(scale: scale, child: child),
                      child: Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          CircleAvatar(
                            radius: 50,
                            backgroundColor: currentAvatar['color'].withValues(
                              alpha: 0.2,
                            ),
                            child: Icon(
                              currentAvatar['icon'],
                              size: 60,
                              color: currentAvatar['color'],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: const BoxDecoration(
                              color: Colors.black54,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.edit,
                              size: 16,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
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
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.edit, size: 16, color: Colors.white54),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '🏅 Уровень ${notifier.level}',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: widget.primaryColor,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${notifier.currentLevelXp} / ${notifier.requiredLevelXp} XP',
                    style: const TextStyle(color: Colors.white54, fontSize: 14),
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 10,
                      backgroundColor: Colors.grey[800],
                      valueColor: AlwaysStoppedAnimation<Color>(
                        widget.secondaryColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            // --- СТАТИСТИКА ---
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '📊 Общая статистика',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _buildStatCard(
                    'Тренировок',
                    '${state.totalWorkoutsCompleted}',
                    Icons.fitness_center,
                    widget.primaryColor,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildStatCard(
                    'Время',
                    _formatTime(state.totalSecondsSpent),
                    Icons.timer,
                    Colors.lightBlueAccent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _buildStatCard(
                    'Рекорд стрика',
                    '${state.maxStreak} дн.',
                    Icons.local_fire_department,
                    Colors.orange,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildStatCard(
                    'Заморозки',
                    '${state.streakFreezes}',
                    Icons.ac_unit,
                    Colors.lightBlueAccent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 32),

            // --- ДОСТИЖЕНИЯ ---
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '🏆 Достижения',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1E1E1E),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey[850]!),
              ),
              child: Wrap(
                spacing: 16,
                runSpacing: 16,
                alignment: WrapAlignment.center,
                children: notifier.achievements.map((ach) {
                  final isUnlocked = ach.isSecret
                      ? state.unlockedAchievements.contains(ach.id)
                      : state.regularUnlocked.contains(ach.id);
                  return _buildAchievementBadge(ach, isUnlocked);
                }).toList(),
              ),
            ),
            const SizedBox(height: 32),

            // --- НАСТРОЙКИ ---
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '⚙️ Настройки и данные',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Material(
                color: const Color(0xFF1E1E1E),
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(
                        Icons.workspace_premium,
                        color: Colors.amber,
                      ),
                      title: Text(
                        ref.watch(subscriptionProvider).isPro
                            ? 'FitStreak Pro активен'
                            : 'FitStreak Pro (7 дней бесплатно)',
                        style: const TextStyle(
                          color: Colors.amber,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right,
                        color: Colors.amber,
                      ),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              PaywallScreen(primaryColor: widget.primaryColor),
                        ),
                      ),
                    ),
                    const Divider(height: 1, color: Colors.black26),
                    ListTile(
                      leading: const Icon(
                        Icons.storefront,
                        color: Colors.greenAccent,
                      ),
                      title: Text(
                        AppStrings.of(context).t('Магазин', 'Shop'),
                        style: TextStyle(color: Colors.white),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right,
                        color: Colors.white54,
                      ),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => ShopScreen(
                            primaryColor: widget.primaryColor,
                            secondaryColor: widget.secondaryColor,
                          ),
                        ),
                      ),
                    ),
                    const Divider(height: 1, color: Colors.black26),
                    ListTile(
                      leading: const Icon(
                        Icons.palette_outlined,
                        color: Colors.purpleAccent,
                      ),
                      title: const Text(
                        'Тема оформления',
                        style: TextStyle(color: Colors.white),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right,
                        color: Colors.white54,
                      ),
                      onTap: widget.onTheme,
                    ),
                    const Divider(height: 1, color: Colors.black26),
                    Builder(
                      builder: (ctx) {
                        final s = AppStrings.of(ctx);
                        final loc = ref.watch(localeProvider);
                        final label = loc == null
                            ? s.languageSystem
                            : (loc.languageCode == 'en'
                                  ? s.languageEn
                                  : s.languageRu);
                        return ListTile(
                          leading: const Icon(
                            Icons.language,
                            color: Colors.lightBlueAccent,
                          ),
                          title: Text(
                            s.languageTitle,
                            style: const TextStyle(color: Colors.white),
                          ),
                          subtitle: Text(
                            label,
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 12,
                            ),
                          ),
                          trailing: const Icon(
                            Icons.chevron_right,
                            color: Colors.white54,
                          ),
                          onTap: _showLanguageSelector,
                        );
                      },
                    ),
                    const Divider(height: 1, color: Colors.black26),
                    ListTile(
                      leading: const Icon(
                        Icons.notifications_active,
                        color: Colors.amberAccent,
                      ),
                      title: const Text(
                        'Напоминания',
                        style: TextStyle(color: Colors.white),
                      ),
                      subtitle: Text(
                        state.reminderTimes
                            .map(
                              (t) =>
                                  '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}',
                            )
                            .join(', '),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                        ),
                      ),
                      trailing: IconButton(
                        icon: Icon(Icons.add, color: widget.primaryColor),
                        onPressed: () async {
                          final picked = await showTimePicker(
                            context: context,
                            initialTime: const TimeOfDay(hour: 12, minute: 0),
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
                    ...state.reminderTimes.map((time) {
                      return ListTile(
                        leading: const SizedBox(width: 24),
                        title: Text(
                          '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
                          style: const TextStyle(color: Colors.white),
                        ),
                        trailing: IconButton(
                          icon: const Icon(
                            Icons.delete,
                            color: Colors.redAccent,
                            size: 20,
                          ),
                          onPressed: () {
                            final newTimes = state.reminderTimes
                                .where((t) => t != time)
                                .toList();
                            ref
                                .read(streakProvider.notifier)
                                .setReminderTimes(newTimes);
                            scheduleReminders(newTimes);
                          },
                        ),
                      );
                    }),
                    const Divider(height: 1, color: Colors.black26),
                    ListTile(
                      leading: const Icon(
                        Icons.upload,
                        color: Colors.greenAccent,
                      ),
                      title: const Text(
                        'Экспорт данных (Бэкап)',
                        style: TextStyle(color: Colors.white),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right,
                        color: Colors.white54,
                      ),
                      onTap: widget.onExport,
                    ),
                    const Divider(height: 1, color: Colors.black26),
                    ListTile(
                      leading: const Icon(
                        Icons.download,
                        color: Colors.lightBlueAccent,
                      ),
                      title: const Text(
                        'Импорт данных',
                        style: TextStyle(color: Colors.white),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right,
                        color: Colors.white54,
                      ),
                      onTap: widget.onImport,
                    ),
                    const Divider(height: 1, color: Colors.black26),
                    ListTile(
                      leading: const Icon(
                        Icons.bug_report_outlined,
                        color: Colors.orangeAccent,
                      ),
                      title: const Text(
                        'Сообщить об ошибке',
                        style: TextStyle(color: Colors.white),
                      ),
                      trailing: const Icon(
                        Icons.mail_outline,
                        color: Colors.white54,
                        size: 18,
                      ),
                      onTap: () => _openUrl(LegalConfig.bugReportUri),
                    ),
                    const Divider(height: 1, color: Colors.black26),
                    ListTile(
                      leading: const Icon(
                        Icons.privacy_tip_outlined,
                        color: Colors.white70,
                      ),
                      title: const Text(
                        'Политика конфиденциальности',
                        style: TextStyle(color: Colors.white),
                      ),
                      trailing: const Icon(
                        Icons.open_in_new,
                        color: Colors.white54,
                        size: 18,
                      ),
                      onTap: () => _openUrl(LegalConfig.privacyPolicyUrl),
                    ),
                    const Divider(height: 1, color: Colors.black26),
                    ListTile(
                      leading: const Icon(
                        Icons.description_outlined,
                        color: Colors.white70,
                      ),
                      title: const Text(
                        'Условия использования',
                        style: TextStyle(color: Colors.white),
                      ),
                      trailing: const Icon(
                        Icons.open_in_new,
                        color: Colors.white54,
                        size: 18,
                      ),
                      onTap: () => _openUrl(LegalConfig.termsOfUseUrl),
                    ),
                    const Divider(height: 1, color: Colors.black26),
                    StreamBuilder<User?>(
                      stream: _userStream,
                      builder: (context, snapshot) {
                        final isSignedIn = snapshot.data != null;
                        return ListTile(
                          leading: const Icon(
                            Icons.delete_forever,
                            color: Colors.redAccent,
                          ),
                          title: Text(
                            isSignedIn
                                ? 'Удалить аккаунт и все данные'
                                : 'Сбросить локальные данные',
                            style: const TextStyle(color: Colors.redAccent),
                          ),
                          trailing: _isProcessingAccount
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.chevron_right,
                                  color: Colors.redAccent,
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
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'FitStreak v${LegalConfig.appVersion}',
              style: TextStyle(color: Colors.white38, fontSize: 12),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildAchievementBadge(Achievement ach, bool unlocked) {
    return SizedBox(
      width: 72,
      child: Column(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: unlocked
                  ? widget.primaryColor.withValues(alpha: 0.2)
                  : Colors.grey[800],
              border: Border.all(
                color: unlocked ? widget.primaryColor : Colors.grey[700]!,
                width: 2,
              ),
              boxShadow: unlocked
                  ? [
                      BoxShadow(
                        color: widget.primaryColor.withValues(alpha: 0.3),
                        blurRadius: 8,
                        spreadRadius: 2,
                      ),
                    ]
                  : [],
            ),
            child: Icon(
              unlocked
                  ? ach.icon
                  : (ach.isSecret ? Icons.question_mark : Icons.lock_outline),
              color: unlocked ? widget.primaryColor : Colors.grey[500],
              size: 28,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            unlocked ? ach.title : (ach.isSecret ? '???' : 'Закрыто'),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              color: unlocked ? Colors.white : Colors.grey[500],
              fontWeight: unlocked ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey[850]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 12),
          Text(
            value,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: const TextStyle(fontSize: 11, color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

class _EditNameDialog extends StatefulWidget {
  final String initialName;
  final Color primaryColor;

  const _EditNameDialog({
    required this.initialName,
    required this.primaryColor,
  });

  @override
  State<_EditNameDialog> createState() => _EditNameDialogState();
}

class _EditNameDialogState extends State<_EditNameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1E1E1E),
      title: const Text('Ваше имя', style: TextStyle(color: Colors.white)),
      content: TextField(
        controller: _controller,
        maxLength: 15,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          filled: true,
          fillColor: Colors.black26,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Отмена', style: TextStyle(color: Colors.grey)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: widget.primaryColor),
          onPressed: () => Navigator.pop(context, _controller.text),
          child: const Text('Сохранить', style: TextStyle(color: Colors.white)),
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
    return AlertDialog(
      backgroundColor: const Color(0xFF1E1E1E),
      title: const Text(
        'Удалить аккаунт?',
        style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Будут безвозвратно удалены:\n'
            '• ваш аккаунт FitStreak;\n'
            '• весь облачный прогресс и запись в лиге;\n'
            '• все локальные данные на этом устройстве.',
            style: TextStyle(color: Colors.white70, height: 1.4),
          ),
          const SizedBox(height: 12),
          CheckboxListTile(
            value: _understood,
            onChanged: (v) => setState(() => _understood = v ?? false),
            activeColor: Colors.redAccent,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text(
              'Я понимаю, что данные нельзя восстановить',
              style: TextStyle(color: Colors.white, fontSize: 13),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Отмена', style: TextStyle(color: Colors.grey)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.redAccent,
            disabledBackgroundColor: Colors.grey[800],
          ),
          onPressed: _understood ? () => Navigator.pop(context, true) : null,
          child: const Text(
            'Удалить навсегда',
            style: TextStyle(color: Colors.white),
          ),
        ),
      ],
    );
  }
}
