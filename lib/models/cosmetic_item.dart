import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import 'streak_state.dart';

/// Идентификатор бесплатной акцентной темы по умолчанию.
const String kDefaultAccentThemeId = 'coral';

/// Идентификатор эксклюзивной Pro-темы (FitStreak Pro / Спящий биллинг).
const String kProAccentThemeId = 'gold_champion';

/// Слот постоянного косметического предмета из магазина кристаллов (ADR 0006, 0013).
enum CosmeticSlot {
  frame,
  badge,
  accentTheme,
  profileBackground,
  victoryBackground,
  iconSkin,
  mascotLook,
}

extension CosmeticSlotLabel on CosmeticSlot {
  String localizedLabel(AppStrings s) {
    switch (this) {
      case CosmeticSlot.frame:
        return s.t('Рамки', 'Frames');
      case CosmeticSlot.badge:
        return s.t('Титулы', 'Titles');
      case CosmeticSlot.accentTheme:
        return s.t('Темы', 'Themes');
      case CosmeticSlot.profileBackground:
        return s.t('Фоны профиля', 'Profile');
      case CosmeticSlot.victoryBackground:
        return s.t('Фоны победы', 'Victory');
      case CosmeticSlot.iconSkin:
        return s.t('Иконки', 'Icons');
      case CosmeticSlot.mascotLook:
        return s.t('Образы', 'Looks');
    }
  }
}

/// Производная цветовая палитра активной акцентной темы поверх Dark / Light.
@immutable
class AccentPalette {
  final String id;
  final Color primary;
  final Color primaryPressed;
  final Color glow;

  const AccentPalette({
    required this.id,
    required this.primary,
    required this.primaryPressed,
    required this.glow,
  });

  static const AccentPalette coral = AccentPalette(
    id: kDefaultAccentThemeId,
    primary: Color(0xFFFF5A36),
    primaryPressed: Color(0xFFE04826),
    glow: Color(0xFFFF9F1C),
  );
}

/// Постоянное оформление профиля, тем и постера победы (ADR 0013).
@immutable
class CosmeticItem {
  final String id;
  final CosmeticSlot slot;
  final int price;
  final List<Color> gradientColors;
  final IconData icon;
  final int wave;
  final bool isFreeDefault;
  final bool isProExclusive;
  final bool isRewardOnly;
  final Color? accentPrimaryDark;
  final Color? accentPrimaryLight;
  final Color? accentPressed;
  final Color? accentGlow;
  final String? iconSkinId;
  final String? mascotLookFolder;

  const CosmeticItem({
    required this.id,
    required this.slot,
    required this.price,
    required this.gradientColors,
    required this.icon,
    this.wave = 1,
    this.isFreeDefault = false,
    this.isProExclusive = false,
    this.isRewardOnly = false,
    this.accentPrimaryDark,
    this.accentPrimaryLight,
    this.accentPressed,
    this.accentGlow,
    this.iconSkinId,
    this.mascotLookFolder,
  });

  /// Путь к превью-ассету для слотов иконок и образов маскота (Волна 2).
  String? get previewAssetPath {
    if (iconSkinId != null) {
      return 'assets/icons/skins/$iconSkinId.webp';
    }
    if (mascotLookFolder != null) {
      return 'assets/mascot/looks/$mascotLookFolder/bear_icon.webp';
    }
    return null;
  }

  /// Короткое название для бейджа на карточке профиля и в компактных плашках.
  String shortLabel(AppStrings s) {
    switch (id) {
      case 'badge_first_spark':
        return s.t('Первая искра', 'First Spark');
      case 'badge_momentum':
        return s.t('В ритме', 'In Rhythm');
      case 'badge_iron_will':
        return s.t('Стальная воля', 'Iron Will');
      case 'badge_legend':
        return s.t('Легенда зала', 'Gym Legend');
      default:
        return title(s);
    }
  }

  String title(AppStrings s) {
    switch (id) {
      // Рамки (v2.0 + Wave 1)
      case 'frame_cobalt':
        return s.t('Рамка «Кобальт»', 'Cobalt Frame');
      case 'frame_ember':
        return s.t('Рамка «Пламя»', 'Ember Frame');
      case 'frame_aurora':
        return s.t('Рамка «Северное сияние»', 'Aurora Frame');
      case 'frame_solar_flare':
        return s.t('Рамка «Солнечный шторм»', 'Solar Flare Frame');
      case 'frame_streak_society':
        return s.t('Рамка «Клуб стрика»', 'Streak Society Frame');
      // Титулы (v2.0 + Wave 1)
      case 'badge_first_spark':
        return s.t('Титул «Первая искра»', 'First Spark Title');
      case 'badge_momentum':
        return s.t('Титул «В ритме»', 'In Rhythm Title');
      case 'badge_iron_will':
        return s.t('Титул «Стальная воля»', 'Iron Will Badge');
      case 'badge_legend':
        return s.t('Титул «Легенда зала»', 'Gym Legend Title');
      // Акцентные темы
      case 'coral':
        return s.t('Коралл', 'Coral');
      case 'emerald':
        return s.t('Изумруд', 'Emerald');
      case 'neon_indigo':
        return s.t('Неон-индиго', 'Neon Indigo');
      case 'ultraviolet':
        return s.t('Ультрафиолет', 'Ultraviolet');
      case 'arctic_ice':
        return s.t('Арктический лёд', 'Arctic Ice');
      case 'gold_champion':
        return s.t('Золото чемпиона', 'Champion Gold');
      // Фоны карточки профиля
      case 'profile_bg_graphite':
        return s.t('Графитовый рассвет', 'Graphite Dawn');
      case 'profile_bg_ember':
        return s.t('Тёплый импульс', 'Warm Pulse');
      case 'profile_bg_ocean':
        return s.t('Глубокий океан', 'Deep Ocean');
      // Фоны постера победы
      case 'victory_bg_neon_grid':
        return s.t('Неоновая сетка', 'Neon Grid');
      case 'victory_bg_aurora_veil':
        return s.t('Северное свечение', 'Aurora Veil');
      case 'victory_bg_gold_horizon':
        return s.t('Золотой горизонт', 'Gold Horizon');
      // Образы маскота (Волна 2)
      case 'mascot_fire_warrior':
        return s.t('Образ «Огненный воин»', 'Fire Warrior Look');
      case 'mascot_arctic_athlete':
        return s.t('Образ «Арктический атлет»', 'Arctic Athlete Look');
      case 'mascot_neon_sprinter':
        return s.t('Образ «Неоновый спринтер»', 'Neon Sprinter Look');
      // Покупные скины иконки (Волна 2)
      case 'skin_emerald_pulse':
        return s.t('Иконка «Изумрудный пульс»', 'Emerald Pulse Icon');
      case 'skin_arctic_ice':
        return s.t('Иконка «Арктический лёд»', 'Arctic Ice Icon');
      case 'skin_neon_indigo':
        return s.t('Иконка «Неон-индиго»', 'Neon Indigo Icon');
      case 'skin_streak_society':
        return s.t('Иконка «Клуб стрика»', 'Streak Society Icon');
      default:
        return id;
    }
  }

  String description(AppStrings s) {
    switch (id) {
      case 'frame_cobalt':
        return s.t(
          'Чистое сапфировое кольцо вокруг фото профиля.',
          'Clean sapphire ring around your profile photo.',
        );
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
      case 'frame_solar_flare':
        return s.t(
          'Легендарная золотисто-огненная рамка с ярким сиянием.',
          'Legendary solar-flare ring with radiant glow.',
        );
      case 'frame_streak_society':
        return s.t(
          'Почётная золотая рамка Клуба стрика навсегда за 30 дней или 4 недели серии.',
          'Permanent golden Streak Society frame unlocked at a 30-day or 4-week streak.',
        );
      case 'badge_first_spark':
        return s.t(
          'Стартовый титул для первых уверенных шагов.',
          'Starter title celebrating your first spark.',
        );
      case 'badge_momentum':
        return s.t(
          'Знак регулярного ритма на карточке профиля.',
          'Badge of steady rhythm on your profile card.',
        );
      case 'badge_iron_will':
        return s.t(
          'Постоянный знак упорства на карточке профиля.',
          'Permanent badge displayed on your profile hero card.',
        );
      case 'badge_legend':
        return s.t(
          'Легендарный титул для самых стойких атлетов.',
          'Legendary title reserved for relentless athletes.',
        );
      case 'coral':
        return s.t(
          'Фирменный коралловый акцент FitStreak по умолчанию.',
          'Signature default coral accent of FitStreak.',
        );
      case 'emerald':
        return s.t(
          'Свежий изумрудный акцент поверх тёмной и светлой тем.',
          'Fresh emerald accent across dark and light themes.',
        );
      case 'neon_indigo':
        return s.t(
          'Спортивный индиго-акцент для кнопок и свечений.',
          'Electric indigo accent for buttons and glows.',
        );
      case 'ultraviolet':
        return s.t(
          'Глубокий ультрафиолетовый стиль интерфейса.',
          'Deep ultraviolet accent styling across the app.',
        );
      case 'arctic_ice':
        return s.t(
          'Холодный ледяной акцент с чистым контрастом.',
          'Crisp arctic blue accent with clean contrast.',
        );
      case 'gold_champion':
        return s.t(
          'Эксклюзив FitStreak Pro с чемпионским золотом.',
          'FitStreak Pro exclusive championship gold accent.',
        );
      case 'profile_bg_graphite':
        return s.t(
          'Сдержанный стальной градиент для карточки профиля.',
          'Subtle steel gradient backdrop for your profile card.',
        );
      case 'profile_bg_ember':
        return s.t(
          'Тёплое янтарное свечение за статистикой профиля.',
          'Warm ember glow behind your profile hero card.',
        );
      case 'profile_bg_ocean':
        return s.t(
          'Глубокий сине-бирюзовый фон карточки атлета.',
          'Deep oceanic gradient for your athlete card.',
        );
      case 'victory_bg_neon_grid':
        return s.t(
          'Геометрическая неоновая сетка для постера победы.',
          'Geometric neon grid backdrop for your victory card.',
        );
      case 'victory_bg_aurora_veil':
        return s.t(
          'Мягкие ленты северного сияния для сторис-постера.',
          'Soft aurora ribbons behind your victory poster.',
        );
      case 'victory_bg_gold_horizon':
        return s.t(
          'Торжественный золотой горизонт после тренировки.',
          'Triumphant golden horizon for post-workout stories.',
        );
      case 'mascot_fire_warrior':
        return s.t(
          '3D-образ с огненной повязкой на витринных экранах и постере победы.',
          '3D look with flame headband across showcase screens and victory poster.',
        );
      case 'mascot_arctic_athlete':
        return s.t(
          'Холодный ледяной стиль маскота в 3 позах витринного комплекта.',
          'Crisp arctic look for your mascot across 3 showcase poses.',
        );
      case 'mascot_neon_sprinter':
        return s.t(
          'Неоновая повязка и напульсники для скоростных тренировок.',
          'Neon headband and wrist wraps built for high-tempo sessions.',
        );
      case 'skin_emerald_pulse':
        return s.t(
          'Изумрудная иконка приложения на рабочий стол. Применяется вручную.',
          'Emerald home screen app icon. Applied manually with confirmation.',
        );
      case 'skin_arctic_ice':
        return s.t(
          'Ледяная иконка приложения на рабочий стол. Применяется вручную.',
          'Arctic ice home screen app icon. Applied manually with confirmation.',
        );
      case 'skin_neon_indigo':
        return s.t(
          'Неоново-индиговая иконка на рабочий стол. Применяется вручную.',
          'Neon indigo home screen app icon. Applied manually with confirmation.',
        );
      case 'skin_streak_society':
        return s.t(
          'Престижная иконка Клуба стрика навсегда. Применяется вручную.',
          'Permanent prestigious Streak Society app icon. Applied manually with confirmation.',
        );
      default:
        return '';
    }
  }
}

/// Единый детерминированный каталог косметики Волны 1 (ADR 0013).
/// Цены синхронизированы с `SHOP_PRICES` в `functions/src/logic.ts`.
const List<CosmeticItem> kCosmeticItems = [
  // --- Рамки (v2.0: frame_ember 600, frame_aurora 1200) ---
  CosmeticItem(
    id: 'frame_cobalt',
    slot: CosmeticSlot.frame,
    price: 500,
    gradientColors: [Color(0xFF38BDF8), Color(0xFF2563EB), Color(0xFF60A5FA)],
    icon: Icons.radio_button_checked_rounded,
  ),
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
    id: 'frame_solar_flare',
    slot: CosmeticSlot.frame,
    price: 2200,
    gradientColors: [Color(0xFFFDE047), Color(0xFFF97316), Color(0xFFE11D48)],
    icon: Icons.wb_sunny_rounded,
  ),
  CosmeticItem(
    id: 'frame_streak_society',
    slot: CosmeticSlot.frame,
    wave: 2,
    price: 0,
    isRewardOnly: true,
    gradientColors: [Color(0xFFFDE047), Color(0xFFF59E0B), Color(0xFFB45309)],
    icon: Icons.local_fire_department_rounded,
  ),

  // --- Титулы (v2.0: badge_iron_will 1800) ---
  CosmeticItem(
    id: 'badge_first_spark',
    slot: CosmeticSlot.badge,
    price: 150,
    gradientColors: [Color(0xFFFB923C), Color(0xFFFDE68A)],
    icon: Icons.bolt_rounded,
  ),
  CosmeticItem(
    id: 'badge_momentum',
    slot: CosmeticSlot.badge,
    price: 300,
    gradientColors: [Color(0xFF34D399), Color(0xFF38BDF8)],
    icon: Icons.trending_up_rounded,
  ),
  CosmeticItem(
    id: 'badge_iron_will',
    slot: CosmeticSlot.badge,
    price: 1800,
    gradientColors: [Color(0xFFF59E0B), Color(0xFFFDE047)],
    icon: Icons.military_tech_rounded,
  ),
  CosmeticItem(
    id: 'badge_legend',
    slot: CosmeticSlot.badge,
    price: 2400,
    gradientColors: [Color(0xFFC084FC), Color(0xFFF59E0B), Color(0xFFFDE047)],
    icon: Icons.workspace_premium_rounded,
  ),

  // --- Акцентные темы (Коралл бесплатно + 4 покупные 450–900 + Pro Золото) ---
  CosmeticItem(
    id: kDefaultAccentThemeId,
    slot: CosmeticSlot.accentTheme,
    price: 0,
    isFreeDefault: true,
    gradientColors: [Color(0xFFFF5A36), Color(0xFFFF9F1C)],
    icon: Icons.palette_rounded,
    accentPrimaryDark: Color(0xFFFF5A36),
    accentPrimaryLight: Color(0xFFFF5A36),
    accentPressed: Color(0xFFE04826),
    accentGlow: Color(0xFFFF9F1C),
  ),
  CosmeticItem(
    id: 'emerald',
    slot: CosmeticSlot.accentTheme,
    price: 500,
    gradientColors: [Color(0xFF10B981), Color(0xFF34D399)],
    icon: Icons.eco_rounded,
    accentPrimaryDark: Color(0xFF10B981),
    accentPrimaryLight: Color(0xFF059669),
    accentPressed: Color(0xFF047857),
    accentGlow: Color(0xFF34D399),
  ),
  CosmeticItem(
    id: 'neon_indigo',
    slot: CosmeticSlot.accentTheme,
    price: 650,
    gradientColors: [Color(0xFF6366F1), Color(0xFF818CF8)],
    icon: Icons.electric_bolt_rounded,
    accentPrimaryDark: Color(0xFF6366F1),
    accentPrimaryLight: Color(0xFF4F46E5),
    accentPressed: Color(0xFF4338CA),
    accentGlow: Color(0xFF818CF8),
  ),
  CosmeticItem(
    id: 'ultraviolet',
    slot: CosmeticSlot.accentTheme,
    price: 750,
    gradientColors: [Color(0xFF8B5CF6), Color(0xFFC084FC)],
    icon: Icons.auto_fix_high_rounded,
    accentPrimaryDark: Color(0xFF8B5CF6),
    accentPrimaryLight: Color(0xFF7C3AED),
    accentPressed: Color(0xFF6D28D9),
    accentGlow: Color(0xFFC084FC),
  ),
  CosmeticItem(
    id: 'arctic_ice',
    slot: CosmeticSlot.accentTheme,
    price: 850,
    gradientColors: [Color(0xFF0EA5E9), Color(0xFF38BDF8)],
    icon: Icons.ac_unit_rounded,
    accentPrimaryDark: Color(0xFF0EA5E9),
    accentPrimaryLight: Color(0xFF0284C7),
    accentPressed: Color(0xFF0369A1),
    accentGlow: Color(0xFF38BDF8),
  ),
  CosmeticItem(
    id: kProAccentThemeId,
    slot: CosmeticSlot.accentTheme,
    price: 0,
    isProExclusive: true,
    gradientColors: [Color(0xFFF5B731), Color(0xFFB45309)],
    icon: Icons.workspace_premium_rounded,
    accentPrimaryDark: Color(0xFFE5A00D),
    accentPrimaryLight: Color(0xFFB45309),
    accentPressed: Color(0xFF92400E),
    accentGlow: Color(0xFFF5B731),
  ),

  // --- Фоны карточки профиля (150–350 кр.) ---
  CosmeticItem(
    id: 'profile_bg_graphite',
    slot: CosmeticSlot.profileBackground,
    price: 200,
    gradientColors: [Color(0xFF334155), Color(0xFF0F172A)],
    icon: Icons.gradient_rounded,
  ),
  CosmeticItem(
    id: 'profile_bg_ember',
    slot: CosmeticSlot.profileBackground,
    price: 280,
    gradientColors: [Color(0xFFEA580C), Color(0xFF7C2D12)],
    icon: Icons.whatshot_rounded,
  ),
  CosmeticItem(
    id: 'profile_bg_ocean',
    slot: CosmeticSlot.profileBackground,
    price: 350,
    gradientColors: [Color(0xFF0284C7), Color(0xFF0F766E)],
    icon: Icons.water_rounded,
  ),

  // --- Фоны постера победы (500–1 000 кр.) ---
  CosmeticItem(
    id: 'victory_bg_neon_grid',
    slot: CosmeticSlot.victoryBackground,
    price: 550,
    gradientColors: [Color(0xFF4F46E5), Color(0xFF06B6D4)],
    icon: Icons.grid_on_rounded,
  ),
  CosmeticItem(
    id: 'victory_bg_aurora_veil',
    slot: CosmeticSlot.victoryBackground,
    price: 800,
    gradientColors: [Color(0xFF10B981), Color(0xFF6366F1)],
    icon: Icons.waves_rounded,
  ),
  CosmeticItem(
    id: 'victory_bg_gold_horizon',
    slot: CosmeticSlot.victoryBackground,
    price: 950,
    gradientColors: [Color(0xFFF59E0B), Color(0xFFDC2626)],
    icon: Icons.wb_twilight_rounded,
  ),

  // --- Образы маскота — Волна 2 (1 000–2 000 кр.) ---
  CosmeticItem(
    id: 'mascot_fire_warrior',
    slot: CosmeticSlot.mascotLook,
    wave: 2,
    price: 1200,
    mascotLookFolder: 'fire_warrior',
    gradientColors: [Color(0xFFFF5A36), Color(0xFFFF9F1C), Color(0xFFDC2626)],
    icon: Icons.local_fire_department_rounded,
  ),
  CosmeticItem(
    id: 'mascot_arctic_athlete',
    slot: CosmeticSlot.mascotLook,
    wave: 2,
    price: 1500,
    mascotLookFolder: 'arctic_athlete',
    gradientColors: [Color(0xFF38BDF8), Color(0xFF0EA5E9), Color(0xFF0284C7)],
    icon: Icons.ac_unit_rounded,
  ),
  CosmeticItem(
    id: 'mascot_neon_sprinter',
    slot: CosmeticSlot.mascotLook,
    wave: 2,
    price: 1800,
    mascotLookFolder: 'neon_sprinter',
    gradientColors: [Color(0xFF6366F1), Color(0xFFA855F7), Color(0xFF38BDF8)],
    icon: Icons.bolt_rounded,
  ),

  // --- Покупные скины иконки — Волна 2 (800–1 200 кр., скрыты в appGallery) ---
  CosmeticItem(
    id: 'skin_emerald_pulse',
    slot: CosmeticSlot.iconSkin,
    wave: 2,
    price: 850,
    iconSkinId: 'emerald_pulse',
    gradientColors: [Color(0xFF10B981), Color(0xFF065F46)],
    icon: Icons.apps_rounded,
  ),
  CosmeticItem(
    id: 'skin_arctic_ice',
    slot: CosmeticSlot.iconSkin,
    wave: 2,
    price: 950,
    iconSkinId: 'arctic_ice',
    gradientColors: [Color(0xFF38BDF8), Color(0xFF0369A1)],
    icon: Icons.ac_unit_rounded,
  ),
  CosmeticItem(
    id: 'skin_neon_indigo',
    slot: CosmeticSlot.iconSkin,
    wave: 2,
    price: 1150,
    iconSkinId: 'neon_indigo',
    gradientColors: [Color(0xFF6366F1), Color(0xFF312E81)],
    icon: Icons.electric_bolt_rounded,
  ),
  CosmeticItem(
    id: 'skin_streak_society',
    slot: CosmeticSlot.iconSkin,
    wave: 2,
    price: 0,
    isRewardOnly: true,
    iconSkinId: 'streak_society',
    gradientColors: [Color(0xFFF59E0B), Color(0xFF4A320A)],
    icon: Icons.local_fire_department_rounded,
  ),
];

/// Поиск косметического предмета по ID.
CosmeticItem? cosmeticById(String? id) {
  if (id == null || id.isEmpty) return null;
  for (final item in kCosmeticItems) {
    if (item.id == id) return item;
  }
  return null;
}

/// Поиск косметического скина иконки по нативному `iconSkinId` (например, `'emerald_pulse'`).
CosmeticItem? cosmeticByIconSkinId(String? skinId) {
  if (skinId == null || skinId.isEmpty) return null;
  for (final item in kCosmeticItems) {
    if (item.slot == CosmeticSlot.iconSkin && item.iconSkinId == skinId) {
      return item;
    }
  }
  return null;
}

/// Предметы, видимые на текущей витрине магазина (с учётом флагов Волны 2 и Стор-флавора).
/// Наградные предметы (`isRewardOnly`) скрыты на витрине покупки и отображаются в Гардеробе
/// при `includeRewardOnly: true`.
List<CosmeticItem> visibleShopCosmetics({
  bool includeWave2 = true,
  bool includeIconSkins = true,
  bool includeRewardOnly = false,
}) {
  return kCosmeticItems.where((item) {
    if (!includeWave2 && item.wave > 1) return false;
    if (!includeIconSkins && item.slot == CosmeticSlot.iconSkin) return false;
    if (!includeRewardOnly && item.isRewardOnly) return false;
    return true;
  }).toList(growable: false);
}

/// Предметы, которые можно купить за кристаллы (без бесплатных, Pro-эксклюзивов и наградных).
List<CosmeticItem> purchasableCosmetics({
  bool includeWave2 = true,
  bool includeIconSkins = true,
}) {
  return visibleShopCosmetics(
    includeWave2: includeWave2,
    includeIconSkins: includeIconSkins,
  )
      .where(
        (item) =>
            !item.isFreeDefault &&
            !item.isProExclusive &&
            !item.isRewardOnly &&
            item.price > 0,
      )
      .toList(growable: false);
}

/// Хватает ли пользователю кристаллов на хотя бы один некупленный предмет витрины.
bool canAffordAnyUnownedCosmetic(
  StreakState state, {
  bool includeWave2 = true,
  bool includeIconSkins = true,
}) {
  final owned = state.ownedCosmetics;
  final crystals = state.crystals;
  for (final item in purchasableCosmetics(
    includeWave2: includeWave2,
    includeIconSkins: includeIconSkins,
  )) {
    if (!owned.contains(item.id) && crystals >= item.price) {
      return true;
    }
  }
  return false;
}

/// Возвращает надетый ID для указанного слота.
String? equippedIdForSlot(StreakState state, CosmeticSlot slot) {
  switch (slot) {
    case CosmeticSlot.frame:
      return state.equippedFrameId;
    case CosmeticSlot.badge:
      return state.equippedBadgeId;
    case CosmeticSlot.accentTheme:
      return state.equippedAccentThemeId ?? kDefaultAccentThemeId;
    case CosmeticSlot.profileBackground:
      return state.equippedProfileBgId;
    case CosmeticSlot.victoryBackground:
      return state.equippedVictoryBgId;
    case CosmeticSlot.mascotLook:
      return state.equippedMascotLookId;
    case CosmeticSlot.iconSkin:
      return null;
  }
}

/// Применяет экипировку [cosmetic] к [state].
/// При `toggle: true` повторная экипировка уже надетого предмета снимает его
/// (кроме [CosmeticSlot.accentTheme], который откатывается к теме по умолчанию).
StreakState applyCosmeticEquip(
  StreakState state,
  CosmeticItem cosmetic, {
  required bool toggle,
}) {
  switch (cosmetic.slot) {
    case CosmeticSlot.frame:
      final clear = toggle && state.equippedFrameId == cosmetic.id;
      return state.copyWith(
        equippedFrameId: clear ? null : cosmetic.id,
        clearEquippedFrameId: clear,
      );
    case CosmeticSlot.badge:
      final clear = toggle && state.equippedBadgeId == cosmetic.id;
      return state.copyWith(
        equippedBadgeId: clear ? null : cosmetic.id,
        clearEquippedBadgeId: clear,
      );
    case CosmeticSlot.accentTheme:
      if (cosmetic.isFreeDefault) {
        return state.copyWith(clearEquippedAccentThemeId: true);
      }
      return state.copyWith(equippedAccentThemeId: cosmetic.id);
    case CosmeticSlot.profileBackground:
      final clear = toggle && state.equippedProfileBgId == cosmetic.id;
      return state.copyWith(
        equippedProfileBgId: clear ? null : cosmetic.id,
        clearEquippedProfileBgId: clear,
      );
    case CosmeticSlot.victoryBackground:
      final clear = toggle && state.equippedVictoryBgId == cosmetic.id;
      return state.copyWith(
        equippedVictoryBgId: clear ? null : cosmetic.id,
        clearEquippedVictoryBgId: clear,
      );
    case CosmeticSlot.mascotLook:
      final clear = toggle && state.equippedMascotLookId == cosmetic.id;
      return state.copyWith(
        equippedMascotLookId: clear ? null : cosmetic.id,
        clearEquippedMascotLookId: clear,
      );
    case CosmeticSlot.iconSkin:
      return state;
  }
}

/// Нормализует ID акцентной темы, безопасно откатывая неизвестные/пустые к `coral`.
String normalizeAccentThemeId(String? themeId) {
  if (themeId == null || themeId.isEmpty) return kDefaultAccentThemeId;
  final item = cosmeticById(themeId);
  if (item == null || item.slot != CosmeticSlot.accentTheme) {
    return kDefaultAccentThemeId;
  }
  return item.id;
}

/// Вычисляет эффективный ID акцентной темы с учётом владения предметом и Pro-доступа.
String resolveEffectiveAccentThemeId(
  StreakState state, {
  required bool hasProAccess,
}) {
  final equipped = state.equippedAccentThemeId;
  if (equipped == null || equipped.isEmpty) {
    return kDefaultAccentThemeId;
  }
  final item = cosmeticById(equipped);
  if (item == null || item.slot != CosmeticSlot.accentTheme) {
    return kDefaultAccentThemeId;
  }
  if (item.isFreeDefault) {
    return item.id;
  }
  if (item.isProExclusive) {
    return hasProAccess ? item.id : kDefaultAccentThemeId;
  }
  return state.ownedCosmetics.contains(item.id)
      ? item.id
      : kDefaultAccentThemeId;
}

/// Резолвит цветовую палитру акцента поверх Dark/Light с безопасным откатом на Коралл.
AccentPalette resolveAccentPalette(
  String? themeId, {
  required Brightness brightness,
}) {
  final item = cosmeticById(themeId);
  if (item == null || item.slot != CosmeticSlot.accentTheme) {
    return AccentPalette.coral;
  }
  final primary = brightness == Brightness.light
      ? (item.accentPrimaryLight ?? item.accentPrimaryDark)
      : item.accentPrimaryDark;
  if (primary == null) return AccentPalette.coral;
  return AccentPalette(
    id: item.id,
    primary: primary,
    primaryPressed: item.accentPressed ?? primary,
    glow: item.accentGlow ?? primary,
  );
}
