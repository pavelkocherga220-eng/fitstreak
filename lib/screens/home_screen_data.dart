// ignore_for_file: unused_element
part of 'home_screen.dart';

// Экспорт, импорт и свои типы тренировок (полная локализация RU / EN).
extension _HomeData on _StreakHomeScreenState {
  Future<void> _exportData() async {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final jsonString = ref.read(streakProvider.notifier).exportJson();
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final controller = TextEditingController(text: jsonString);

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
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
          controller: controller,
          style: TextStyle(color: c.success, fontSize: 11),
        ),
        actions: [
          TextButton(
            child: Text(s.t('Копировать', 'Copy')),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: jsonString));
              if (!dialogCtx.mounted) return;
              Navigator.pop(dialogCtx);
              messenger.showSnackBar(
                SnackBar(
                  content: Text(s.t('Бэкап скопирован', 'Backup copied')),
                ),
              );
            },
          ),
          ElevatedButton(
            child: Text(s.t('Закрыть', 'Close')),
            onPressed: () => Navigator.pop(dialogCtx),
          ),
        ],
      ),
    );
    controller.dispose();
  }

  Future<void> _importDataDialog() async {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final importController = TextEditingController();
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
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
          controller: importController,
          maxLines: 8,
          style: TextStyle(color: c.textPrimary, fontSize: 11),
          decoration: InputDecoration(
            hintText: s.t('Вставьте JSON...', 'Paste JSON...'),
          ),
        ),
        actions: [
          TextButton(
            child: Text(s.t('Отмена', 'Cancel')),
            onPressed: () => Navigator.pop(dialogCtx),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: c.danger),
            child: Text(s.t('Восстановить', 'Restore')),
            onPressed: () async {
              try {
                await ref
                    .read(streakProvider.notifier)
                    .importJson(importController.text);
                if (!dialogCtx.mounted) return;
                Navigator.pop(dialogCtx);
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(
                      s.t('Данные восстановлены', 'Data restored'),
                    ),
                  ),
                );
              } catch (_) {
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(s.t('Ошибка импорта', 'Import failed')),
                  ),
                );
              }
            },
          ),
        ],
      ),
    );
    importController.dispose();
  }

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
    controller.dispose();
  }
}