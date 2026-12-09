part of 'home_screen.dart';

// Диалоги: новый уровень и достижение (AppTheme Dark/Light + RU/EN).
extension _HomeDialogs on _StreakHomeScreenState {
  Future<void> _showLevelUpDialog() async {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final notifier = ref.read(streakProvider.notifier);

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sheet),
          side: BorderSide(color: c.border),
        ),
        title: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.success.withValues(alpha: 0.14),
                border: Border.all(color: c.success.withValues(alpha: 0.45)),
              ),
              child: Icon(
                Icons.auto_awesome_rounded,
                size: 32,
                color: c.success,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              s.t('Новый уровень!', 'Level Up!'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              s.t('Уровень ${notifier.level}', 'Level ${notifier.level}'),
              style: TextStyle(
                color: c.primary,
                fontSize: 28,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              s.t(
                'Отличная работа! Вы становитесь сильнее.',
                'Great job! You are getting stronger.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(color: c.textSecondary, fontSize: 14),
            ),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text(s.t('Продолжаем!', 'Keep going!')),
            ),
          ),
        ],
      )
          .animate()
          .scaleXY(begin: 0.85, duration: 300.ms, curve: Curves.easeOutBack)
          .fadeIn(duration: 180.ms),
    );
  }

  Future<void> _showAchievementDialog(Achievement ach) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final isWeekly = ref.read(streakProvider).isWeeklyStreak;

    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sheet),
          side: BorderSide(color: c.border),
        ),
        title: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.warning.withValues(alpha: 0.14),
                border: Border.all(color: c.warning.withValues(alpha: 0.45)),
              ),
              child: Icon(
                Icons.emoji_events_rounded,
                size: 32,
                color: c.warning,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              s.t('Новое достижение!', 'New Achievement!'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              ach.localizedTitle(s),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: c.primary,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              ach.localizedDescription(s, isWeeklyStreak: isWeekly),
              textAlign: TextAlign.center,
              style: TextStyle(color: c.textSecondary, fontSize: 14),
            ),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text(s.t('Круто!', 'Awesome!')),
            ),
          ),
        ],
      )
          .animate()
          .scaleXY(begin: 0.85, duration: 300.ms, curve: Curves.easeOutBack)
          .fadeIn(duration: 180.ms),
    );
  }
}