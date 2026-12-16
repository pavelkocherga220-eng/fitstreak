part of 'home_screen.dart';

// Добавление и удаление пользовательских типов тренировок (RU/EN + AppTheme).
extension _HomeData on _StreakHomeScreenState {
  Future<void> _showAddCustomWorkoutDialog() async {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final controller = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(color: c.border),
        ),
        title: Text(
          s.t('Новое направление', 'New workout type'),
          style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700),
        ),
        content: TextField(
          controller: controller,
          style: TextStyle(color: c.textPrimary),
          decoration: InputDecoration(
            hintText: s.t('Пилатес, Бег...', 'Pilates, Running...'),
          ),
        ),
        actions: [
          TextButton(
            child: Text(s.t('Отмена', 'Cancel')),
            onPressed: () => Navigator.pop(dialogCtx),
          ),
          ElevatedButton(
            child: Text(s.t('Добавить', 'Add')),
            onPressed: () {
              final value = controller.text.trim();
              if (value.isNotEmpty) {
                ref.read(streakProvider.notifier).addCustomWorkoutType(value);
              }
              if (!dialogCtx.mounted) return;
              Navigator.pop(dialogCtx);
            },
          ),
        ],
      ),
    );
    Future.delayed(const Duration(milliseconds: 350), controller.dispose);
  }

  Future<void> _confirmRemoveCustomWorkoutType(String type) async {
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
          s.t('Удалить «$type»?', 'Delete "$type"?'),
          style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700),
        ),
        content: Text(
          s.t(
            'Направление исчезнет из списка выбора, но история прошлых тренировок сохранится.',
            'This type will be removed from the picker, while past workout history stays intact.',
          ),
          style: TextStyle(color: c.textSecondary, fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: Text(s.t('Отмена', 'Cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: c.danger),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: Text(s.t('Удалить', 'Delete')),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      ref.read(streakProvider.notifier).removeCustomWorkoutType(type);
    }
  }
}