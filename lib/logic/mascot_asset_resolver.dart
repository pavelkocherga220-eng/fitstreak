/// Резолвер ассетов 3D-образов Маскота-компаньона («Витринный комплект», Волна 2, #54).
///
/// Каждый сменный образ поставляется с 3 позами (`bear_ready`, `bear_victory`, `bear_icon`).
/// Редкие состояния (`bear_sad`, `bear_urgent`, `bear_freeze`, `bear_welcome`), `null`
/// и любые неизвестные ID безопасно откатываются к базовому маскоту `assets/mascot/`.
class MascotAssetResolver {
  const MascotAssetResolver._();

  static const Set<String> knownLookFolders = {
    'fire_warrior',
    'arctic_athlete',
    'neon_sprinter',
  };

  static const Set<String> showcasePoses = {
    'bear_ready',
    'bear_victory',
    'bear_icon',
  };

  /// Приводит косметический ID (`mascot_fire_warrior`) или короткий ключ (`fire_warrior`)
  /// к имени папки образа, либо возвращает `null` для базового/неизвестного образа.
  static String? normalizeLookFolder(String? lookId) {
    if (lookId == null || lookId.isEmpty) return null;
    final folder = lookId.startsWith('mascot_')
        ? lookId.substring('mascot_'.length)
        : lookId;
    return knownLookFolders.contains(folder) ? folder : null;
  }

  /// Детерминированный путь к WebP-ассету позы с безопасным откатом к базовому маскоту.
  static String resolvePoseAssetPath(String pose, {String? lookId}) {
    final folder = normalizeLookFolder(lookId);
    if (folder != null && showcasePoses.contains(pose)) {
      return 'assets/mascot/looks/$folder/$pose.webp';
    }
    return 'assets/mascot/$pose.webp';
  }

  /// Возвращает пути-кандидаты в порядке приоритета (сначала образ, затем базовый маскот).
  static List<String> candidatePrefixes(String pose, {String? lookId}) {
    final folder = normalizeLookFolder(lookId);
    final base = 'assets/mascot/$pose';
    if (folder != null && showcasePoses.contains(pose)) {
      return ['assets/mascot/looks/$folder/$pose', base];
    }
    return [base];
  }
}
