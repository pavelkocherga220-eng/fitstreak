import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';

/// Слот постоянного косметического предмета из магазина кристаллов (ADR 0006).
enum CosmeticSlot { frame, badge }

/// Постоянное оформление профиля, покупаемое за кристаллы (600–1 800 кр.).
@immutable
class CosmeticItem {
  final String id;
  final CosmeticSlot slot;
  final int price;
  final List<Color> gradientColors;
  final IconData icon;

  const CosmeticItem({
    required this.id,
    required this.slot,
    required this.price,
    required this.gradientColors,
    required this.icon,
  });

  String title(AppStrings s) {
    switch (id) {
      case 'frame_ember':
        return s.t('Рамка «Пламя»', 'Ember Frame');
      case 'frame_aurora':
        return s.t('Рамка «Северное сияние»', 'Aurora Frame');
      case 'badge_iron_will':
        return s.t('Титул «Стальная воля»', 'Iron Will Badge');
      default:
        return id;
    }
  }

  String description(AppStrings s) {
    switch (id) {
      case 'frame_ember':
        return s.t(
          'Огненное кольцо вокруг фото профиля навсегда.',
          'Permanent ember ring around your profile photo.',
        );
      case 'frame_aurora':
        return s.t(
          'Премиальная градиентная рамка профиля навсегда.',
          'Permanent aurora gradient ring around your profile.',
        );
      case 'badge_iron_will':
        return s.t(
          'Постоянный знак упорства на карточке профиля.',
          'Permanent badge displayed on your profile hero card.',
        );
      default:
        return '';
    }
  }
}

const List<CosmeticItem> kCosmeticItems = [
  CosmeticItem(
    id: 'frame_ember',
    slot: CosmeticSlot.frame,
    price: 600,
    gradientColors: [Color(0xFFFF5A36), Color(0xFFFF9F1C), Color(0xFFEF4444)],
    icon: Icons.local_fire_department_rounded,
  ),
  CosmeticItem(
    id: 'frame_aurora',
    slot: CosmeticSlot.frame,
    price: 1200,
    gradientColors: [Color(0xFF38BDF8), Color(0xFF818CF8), Color(0xFF10B981)],
    icon: Icons.auto_awesome_rounded,
  ),
  CosmeticItem(
    id: 'badge_iron_will',
    slot: CosmeticSlot.badge,
    price: 1800,
    gradientColors: [Color(0xFFF59E0B), Color(0xFFFDE047)],
    icon: Icons.military_tech_rounded,
  ),
];

CosmeticItem? cosmeticById(String? id) {
  if (id == null || id.isEmpty) return null;
  for (final item in kCosmeticItems) {
    if (item.id == id) return item;
  }
  return null;
}
