import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../config/store_config.dart';
import '../l10n/app_strings.dart';
import '../providers/auth_provider.dart';
import '../providers/streak_provider.dart';
import '../services/avatar_processor.dart';
import '../services/avatar_service.dart';
import '../services/error_reporter.dart';
import '../theme/app_theme.dart';
import '../widgets/user_avatar.dart';
import 'avatar_crop_screen.dart';

/// Opens the profile photo & preset selector sheet.
/// Isolated in its own file so merging `profile_screen.dart` stays minimal.
Future<void> showAvatarPickerSheet(
  BuildContext context,
  WidgetRef ref,
) {
  final c = context.appColors;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: c.surface,
    isScrollControlled: true,
    builder: (sheetCtx) => const _AvatarPickerSheetBody(),
  );
}

class _AvatarPickerSheetBody extends ConsumerStatefulWidget {
  const _AvatarPickerSheetBody();

  @override
  ConsumerState<_AvatarPickerSheetBody> createState() =>
      _AvatarPickerSheetBodyState();
}

class _AvatarPickerSheetBodyState extends ConsumerState<_AvatarPickerSheetBody> {
  bool _busy = false;

  Future<void> _processAndSaveBytes(Uint8List rawBytes) async {
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final currentUser = ref.read(authUserStreamProvider).valueOrNull ??
        ref.read(authServiceProvider).currentUser;

    final cropped = await navigator.push<Uint8List>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => AvatarCropScreen(sourceBytes: rawBytes),
      ),
    );
    if (!mounted || cropped == null) return;

    setState(() => _busy = true);
    try {
      await ref.read(userAvatarProvider.notifier).setAvatar(
            cropped,
            uid: currentUser?.uid,
          );
      if (!mounted) return;
      navigator.pop();
    } on AvatarCompressionException {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            s.t(
              'Не удалось сжать фото до 20 КБ',
              'Could not compress photo under 20 KB',
            ),
          ),
        ),
      );
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'AvatarPickerSheet.save');
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            s.t('Не удалось сохранить фото', 'Could not save photo'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickFromSource(ImageSource source) async {
    if (_busy) return;
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    Uint8List? rawBytes;
    try {
      rawBytes = await ref
          .read(imagePickerGatewayProvider)
          .pickImageBytes(source: source);
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'AvatarPickerSheet.pick($source)');
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            s.t('Не удалось получить изображение', 'Could not pick image'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted || rawBytes == null) return;
    await _processAndSaveBytes(rawBytes);
  }

  Future<void> _importFromGoogle(String photoUrl) async {
    if (_busy) return;
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    Uint8List? rawBytes;
    try {
      rawBytes = await ref.read(photoUrlDownloaderProvider)(photoUrl);
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'AvatarPickerSheet.googleImport');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    if (rawBytes == null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            s.t(
              'Не удалось загрузить фото из Google',
              'Could not load photo from Google',
            ),
          ),
        ),
      );
      return;
    }
    await _processAndSaveBytes(rawBytes);
  }

  Future<void> _resetPhoto({int? presetIndex}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final currentUser = ref.read(authUserStreamProvider).valueOrNull ??
        ref.read(authServiceProvider).currentUser;
    try {
      if (presetIndex != null) {
        ref.read(streakProvider.notifier).updateAvatar(presetIndex);
      }
      final currentAvatar = ref.read(userAvatarProvider);
      if (currentAvatar != null && currentAvatar.hasPhoto) {
        await ref.read(userAvatarProvider.notifier).resetToPreset(
              uid: currentUser?.uid,
            );
      }
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(streakProvider);
    final avatarRecord = ref.watch(userAvatarProvider);
    final storeConfig = ref.watch(storeConfigProvider);
    final currentUser = ref.watch(authUserStreamProvider).valueOrNull ??
        ref.read(authServiceProvider).currentUser;
    final googlePhotoUrl = currentUser?.photoUrl;
    final canImportGoogle = storeConfig.isGooglePlay &&
        googlePhotoUrl != null &&
        googlePhotoUrl.isNotEmpty;
    final hasCustomPhoto = avatarRecord != null && avatarRecord.hasPhoto;

    final s = AppStrings.of(context);
    final c = context.appColors;
    final initials = UserAvatar.initialsFor(state.userName, twoChars: false);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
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
              s.t('Фото профиля', 'Profile photo'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            if (_busy)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              _AvatarActionTile(
                icon: Icons.photo_library_outlined,
                label: s.t('Выбрать из галереи', 'Choose from gallery'),
                onTap: () => _pickFromSource(ImageSource.gallery),
              ),
              const SizedBox(height: 8),
              _AvatarActionTile(
                icon: Icons.photo_camera_outlined,
                label: s.t('Сделать фото', 'Take photo'),
                onTap: () => _pickFromSource(ImageSource.camera),
              ),
              if (canImportGoogle) ...[
                const SizedBox(height: 8),
                _AvatarActionTile(
                  key: const Key('import_google_photo_btn'),
                  icon: Icons.account_circle_outlined,
                  label: s.t('Импортировать из Google', 'Import from Google'),
                  onTap: () => _importFromGoogle(googlePhotoUrl),
                ),
              ],
              if (hasCustomPhoto) ...[
                const SizedBox(height: 8),
                _AvatarActionTile(
                  key: const Key('reset_avatar_photo_btn'),
                  icon: Icons.delete_outline_rounded,
                  label: s.t('Сбросить на пресет', 'Reset to preset'),
                  isDestructive: true,
                  onTap: () => _resetPhoto(),
                ),
              ],
            ],
            const SizedBox(height: 18),
            Text(
              s.t('Пресеты', 'Presets'),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: c.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: List.generate(kUserAvatarStyles.length, (index) {
                final isSelected = !hasCustomPhoto &&
                    (state.avatarIndex % kUserAvatarStyles.length) == index;
                final style = kUserAvatarStyles[index];
                return Semantics(
                  button: true,
                  selected: isSelected,
                  label: s.t('Пресет ${index + 1}', 'Preset ${index + 1}'),
                  child: InkWell(
                    onTap: _busy ? null : () => _resetPhoto(presetIndex: index),
                    borderRadius: BorderRadius.circular(style.isHex ? 12 : 24),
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
                                color: isSelected ? style.accent : c.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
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
}

class _AvatarActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isDestructive;

  const _AvatarActionTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.isDestructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final fg = isDestructive ? c.danger : c.textPrimary;
    return Material(
      color: c.surfaceElevated,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: c.border),
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: isDestructive ? c.danger : c.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: fg,
                    fontSize: 14,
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
