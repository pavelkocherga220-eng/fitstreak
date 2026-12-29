import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/cosmetic_item.dart';
import '../services/avatar_service.dart';
import '../theme/app_theme.dart';

/// Shared preset style descriptor for avatars without a custom photo.
class UserAvatarStyle {
  final Color accent;
  final IconData? emblem;
  final bool isHex;

  const UserAvatarStyle({
    required this.accent,
    this.emblem,
    this.isHex = false,
  });
}

const List<UserAvatarStyle> kUserAvatarStyles = [
  UserAvatarStyle(accent: AppColors.primary),
  UserAvatarStyle(accent: AppColors.success),
  UserAvatarStyle(accent: Color(0xFF94A3B8)),
  UserAvatarStyle(accent: AppColors.primary, isHex: true),
  UserAvatarStyle(accent: Color(0xFF38BDF8), emblem: Icons.shield_outlined),
  UserAvatarStyle(accent: AppColors.warning, emblem: Icons.bolt_rounded),
];

/// Unified avatar widget for Profile, Account, and Hybrid League (podium + list rows).
///
/// - Respects [photoHidden] (UGC moderation) without decoding untrusted bytes.
/// - Validates base64 size (`≤27 KB`), raw size (`≤20 KB`), and JPEG/PNG/WebP magic bytes
///   through [avatarLruCacheProvider] keyed by `uid + avatar_updated_at`.
/// - Falls back smoothly to preset emblem/initials if missing, invalid, or decode fails.
class UserAvatar extends ConsumerWidget {
  final String uid;
  final String displayName;
  final int avatarIndex;
  final String? avatarB64;
  final String? avatarMime;
  final DateTime? avatarUpdatedAt;
  final double size;
  final Color? accentColor;
  final bool isMe;
  final bool photoHidden;
  final bool showPresetEmblem;
  final bool useTwoCharInitials;
  final double borderWidth;
  final String? frameId;

  const UserAvatar({
    super.key,
    required this.uid,
    required this.displayName,
    this.avatarIndex = 0,
    this.avatarB64,
    this.avatarMime,
    this.avatarUpdatedAt,
    this.size = 36,
    this.accentColor,
    this.isMe = false,
    this.photoHidden = false,
    this.showPresetEmblem = false,
    this.useTwoCharInitials = true,
    this.borderWidth = 1.2,
    this.frameId,
  });

  static String initialsFor(String name, {bool twoChars = true}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'A';
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length == 1) {
      final word = parts.first;
      if (twoChars && word.length >= 2) {
        return word.substring(0, 2).toUpperCase();
      }
      return word.substring(0, 1).toUpperCase();
    }
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.appColors;
    final style = kUserAvatarStyles[avatarIndex.abs() % kUserAvatarStyles.length];
    final effectiveAccent = accentColor ?? (showPresetEmblem ? style.accent : null);

    final bg = photoHidden
        ? c.surfaceElevated
        : (showPresetEmblem
            ? (context.isDarkTheme ? c.surfaceElevated : c.bg)
            : (isMe
                ? c.primary
                : (effectiveAccent != null
                    ? effectiveAccent.withValues(alpha: 0.16)
                    : c.surfaceElevated)));
    final fg = showPresetEmblem
        ? c.textPrimary
        : (isMe ? Colors.white : (effectiveAccent ?? c.textPrimary));

    Uint8List? imageBytes;
    if (!photoHidden && avatarB64 != null && avatarB64!.isNotEmpty) {
      final cache = ref.read(avatarLruCacheProvider);
      imageBytes = cache.getOrDecode(
        uid: uid,
        updatedAt: avatarUpdatedAt,
        base64: avatarB64,
        expectedMime: avatarMime,
      );
    }

    Widget fallbackContent() {
      if (photoHidden) {
        return Icon(
          Icons.person_rounded,
          size: size * 0.55,
          color: c.textMuted,
        );
      }
      if (showPresetEmblem && style.emblem != null) {
        return Icon(
          style.emblem,
          size: size * 0.44,
          color: style.accent,
        );
      }
      return Text(
        initialsFor(displayName, twoChars: useTwoCharInitials),
        style: TextStyle(
          color: fg,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.34,
        ),
      );
    }

    final avatarCircle = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: Border.all(
          color: effectiveAccent != null
              ? effectiveAccent.withValues(alpha: showPresetEmblem ? 0.55 : 0.5)
              : c.border,
          width: effectiveAccent != null ? borderWidth : 0.8,
        ),
      ),
      child: imageBytes != null
          ? ClipOval(
              child: Image.memory(
                imageBytes,
                width: size,
                height: size,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (context, error, stackTrace) => Center(
                  child: fallbackContent(),
                ),
              ),
            )
          : fallbackContent(),
    );

    final frame = cosmeticById(frameId);
    if (frame == null || frame.slot != CosmeticSlot.frame) {
      return avatarCircle;
    }
    return Container(
      width: size + 6,
      height: size + 6,
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: frame.gradientColors,
        ),
      ),
      child: avatarCircle,
    );
  }
}
