import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../providers/streak_provider.dart';
import '../theme/app_theme.dart';

/// Unified banner shown on the main screen (`PathScreen`) and `HomeScreen` when
/// encrypted local storage or Keystore cannot be read.
/// Never wipes user progress silently; provides 3 explicit recovery actions.
class StorageFailureBanner extends ConsumerWidget {
  const StorageFailureBanner({super.key});

  Future<void> _onRestore(BuildContext context, WidgetRef ref) async {
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await ref.read(streakProvider.notifier).retryLoadAndRecover();
    if (!context.mounted) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? s.t('Данные восстановлены', 'Data restored')
                : s.t(
                    'Не удалось восстановить данные',
                    'Could not restore data',
                  ),
          ),
        ),
      );
  }

  Future<void> _onCopyBackup(BuildContext context, WidgetRef ref) async {
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final json = await ref.read(streakProvider.notifier).readBackupJson();
    if (json == null) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(s.t('Бэкап не найден', 'Backup not found')),
          ),
        );
      return;
    }
    await Clipboard.setData(ClipboardData(text: json));
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(s.t('Бэкап скопирован', 'Backup copied')),
        ),
      );
  }

  Future<void> _onResetLocal(BuildContext context, WidgetRef ref) async {
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          s.t(
            'Сбросить локальные данные?',
            'Reset local data?',
          ),
        ),
        content: Text(
          s.t(
            'Локальное зашифрованное хранилище будет пересоздано. Если у вас есть аккаунт, данные можно будет загрузить из облака.',
            'Local encrypted storage will be recreated. If you have an account, data can be reloaded from the cloud.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(s.t('Отмена', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(s.t('Сбросить', 'Reset')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref
        .read(streakProvider.notifier)
        .resetLocalData(clearOwner: true, resetCorruptedBox: true);
    if (!context.mounted) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            s.t(
              'Локальные данные сброшены',
              'Local data has been reset',
            ),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final c = context.appColors;

    ref.listen<int>(storageActionRefusedProvider, (prev, next) {
      if (prev == next || !context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.t(
              'Сохранение временно заблокировано из-за ошибки хранилища',
              'Saving is temporarily blocked due to a storage error',
            ),
          ),
        ),
      );
    });

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: AppCard(
        borderColor: c.danger,
        backgroundColor: c.danger.withValues(alpha: 0.1),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.shield_outlined, color: c.danger, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.t(
                      'Не удалось прочитать сохранённые данные',
                      'Failed to read saved data',
                    ),
                    style: TextStyle(
                      color: c.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              s.t(
                'Запись временно приостановлена, чтобы не перезаписать ваш прогресс. Попробуйте восстановить данные или сохраните резервную копию.',
                'Writing is paused to protect your progress. Try restoring your data or copy the backup.',
              ),
              style: TextStyle(color: c.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                TextButton.icon(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(s.t('Восстановить', 'Restore')),
                  onPressed: () => _onRestore(context, ref),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: Text(s.t('Скопировать бэкап', 'Copy backup')),
                  onPressed: () => _onCopyBackup(context, ref),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: c.danger,
                    minimumSize: const Size(48, 48),
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: Text(
                    s.t(
                      'Сбросить локальные данные',
                      'Reset local data',
                    ),
                  ),
                  onPressed: () => _onResetLocal(context, ref),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
