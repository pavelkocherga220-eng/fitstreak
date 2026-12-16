part of 'profile_screen.dart';

extension _ProfileDialogs on _ProfileScreenState {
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
