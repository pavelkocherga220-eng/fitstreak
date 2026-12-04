enum ChestRarity { common, rare, epic, legendary }

/// Иммутабельная квест-модель: все поля final, изменения — только через
/// [copyWith]. Это гарантирует, что мутация «отсоединившегося» экземпляра
/// (например, после reloadState) не приведёт к дюпу наград.
class DailyQuest {
  final String id;
  final String title;
  final int xpReward;
  final bool isCompleted;
  final bool isRewardClaimed;
  final ChestRarity? chestRarity;

  const DailyQuest({
    required this.id,
    required this.title,
    required this.xpReward,
    this.isCompleted = false,
    this.isRewardClaimed = false,
    this.chestRarity,
  });

  DailyQuest copyWith({
    bool? isCompleted,
    bool? isRewardClaimed,
    ChestRarity? chestRarity,
  }) =>
      DailyQuest(
        id: id,
        title: title,
        xpReward: xpReward,
        isCompleted: isCompleted ?? this.isCompleted,
        isRewardClaimed: isRewardClaimed ?? this.isRewardClaimed,
        chestRarity: chestRarity ?? this.chestRarity,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'xpReward': xpReward,
        'isCompleted': isCompleted,
        'isRewardClaimed': isRewardClaimed,
        'chestRarity': chestRarity?.name,
      };

  factory DailyQuest.fromJson(Map<String, dynamic> j) {
    final id = j['id'];
    final title = j['title'];
    if (id is! String || id.isEmpty || title is! String) {
      throw FormatException('DailyQuest: некорректные id/title', j);
    }
    return DailyQuest(
      id: id,
      title: title,
      xpReward: (j['xpReward'] as num?)?.toInt() ?? 0,
      isCompleted: j['isCompleted'] as bool? ?? false,
      isRewardClaimed: j['isRewardClaimed'] as bool? ?? false,
      chestRarity: j['chestRarity'] != null
          ? ChestRarity.values.firstWhere(
              (e) => e.name == j['chestRarity'],
              orElse: () => ChestRarity.common,
            )
          : null,
    );
  }
}