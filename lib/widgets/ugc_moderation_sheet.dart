import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/legal_config.dart';
import '../l10n/app_strings.dart';
import '../logic/league_engine.dart';
import '../services/ugc_moderation_service.dart';
import '../theme/app_theme.dart';

/// Открывает меню модерации UGC для любого другого участника лиги (реального или бота).
Future<void> showUgcModerationSheet({
  required BuildContext context,
  required WidgetRef ref,
  required LeagueMember member,
  required String divisionId,
  required String seasonWeek,
}) async {
  final rootMessenger = ScaffoldMessenger.maybeOf(context);
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: context.appColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetCtx) => _UgcModerationSheetBody(
      member: member,
      divisionId: divisionId,
      seasonWeek: seasonWeek,
      parentContext: context,
      messenger: rootMessenger,
    ),
  );
}

class _UgcModerationSheetBody extends ConsumerWidget {
  final LeagueMember member;
  final String divisionId;
  final String seasonWeek;
  final BuildContext parentContext;
  final ScaffoldMessengerState? messenger;

  const _UgcModerationSheetBody({
    required this.member,
    required this.divisionId,
    required this.seasonWeek,
    required this.parentContext,
    required this.messenger,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final c = context.appColors;
    final moderation = ref.watch(ugcModerationProvider);
    final isPhotoHidden = moderation.isPhotoHidden(member.uid);
    final isNameHidden = moderation.isNameHidden(member.uid);
    final displayTitle = isNameHidden
        ? s.t('Участник', 'Participant')
        : member.userName;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: c.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              displayTitle,
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              s.t(
                'Настройки отображения действуют локально на этом устройстве.',
                'Display settings apply locally on this device.',
              ),
              style: TextStyle(color: c.textSecondary, fontSize: 12.5),
            ),
            const SizedBox(height: 14),
            _ModerationActionTile(
              icon: isPhotoHidden
                  ? Icons.visibility_rounded
                  : Icons.visibility_off_rounded,
              color: c.textPrimary,
              label: isPhotoHidden
                  ? s.t('Показать фото', 'Show photo')
                  : s.t('Скрыть фото', 'Hide photo'),
              onTap: () async {
                await ref
                    .read(ugcModerationProvider.notifier)
                    .toggleHidePhoto(member.uid);
                if (context.mounted) Navigator.pop(context);
              },
            ),
            const SizedBox(height: 8),
            _ModerationActionTile(
              icon: isNameHidden
                  ? Icons.badge_rounded
                  : Icons.person_off_rounded,
              color: c.textPrimary,
              label: isNameHidden
                  ? s.t('Показать имя', 'Show name')
                  : s.t('Скрыть имя', 'Hide name'),
              onTap: () async {
                await ref
                    .read(ugcModerationProvider.notifier)
                    .toggleHideName(member.uid);
                if (context.mounted) Navigator.pop(context);
              },
            ),
            const SizedBox(height: 8),
            _ModerationActionTile(
              icon: Icons.flag_rounded,
              color: c.danger,
              label: s.t('Пожаловаться', 'Report'),
              onTap: () async {
                final uri = buildUgcReportUri(
                  uid: member.uid,
                  userName: member.userName,
                  division: divisionId,
                  seasonWeek: seasonWeek,
                );
                final launcher = ref.read(externalUrlLauncherProvider);
                Navigator.pop(context);
                final opened = await launcher(uri);
                if (!opened && parentContext.mounted) {
                  await _showFallbackReportDialog(
                    parentContext,
                    uri: uri,
                    messenger: messenger,
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ModerationActionTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  const _ModerationActionTile({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    return Material(
      color: c.surfaceElevated,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: c.border),
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 18, color: c.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _showFallbackReportDialog(
  BuildContext context, {
  required Uri uri,
  required ScaffoldMessengerState? messenger,
}) {
  final s = AppStrings.of(context);
  final c = context.appColors;
  final email = LegalConfig.moderationEmail;
  final reportBody = uri.queryParameters['body'] ?? '';

  return showDialog<void>(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: c.border),
      ),
      title: Text(
        s.t('Отправить жалобу вручную', 'Send report manually'),
        style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.t(
                'Почтовый клиент не найден. Скопируйте адрес и текст жалобы и отправьте письмо:',
                'No email app found. Copy the address and report text to send an email:',
              ),
              style: TextStyle(color: c.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 10),
            SelectableText(
              email,
              style: TextStyle(
                color: c.primary,
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: c.surfaceElevated,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: c.border),
              ),
              child: SelectableText(
                reportBody,
                style: TextStyle(color: c.textPrimary, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: email));
            messenger?.showSnackBar(
              SnackBar(content: Text(s.t('Email скопирован', 'Email copied'))),
            );
          },
          child: Text(s.t('Скопировать email', 'Copy email')),
        ),
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: reportBody));
            messenger?.showSnackBar(
              SnackBar(
                content: Text(s.t('Текст жалобы скопирован', 'Report copied')),
              ),
            );
          },
          child: Text(s.t('Скопировать текст', 'Copy text')),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(dialogCtx),
          child: Text(s.t('Закрыть', 'Close')),
        ),
      ],
    ),
  );
}
