/// Описание одного упражнения из каталога.
class Exercise {
  final String id;
  final String name;
  final String muscleGroup;
  final List<String> tips;
  final String? regressionId;
  final String iconName;
  final String? animationAsset;

  const Exercise({
    required this.id,
    required this.name,
    required this.muscleGroup,
    required this.tips,
    this.regressionId,
    this.iconName = 'fitness',
    this.animationAsset,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'muscle_group': muscleGroup,
        'tips': tips,
        if (regressionId != null) 'regression_id': regressionId,
        'icon': iconName,
        if (animationAsset != null) 'animation_asset': animationAsset,
      };

  factory Exercise.fromJson(Map<String, dynamic> json) => Exercise(
        id: (json['id'] as String?) ?? 'unknown',
        name: (json['name'] as String?) ?? '',
        muscleGroup: (json['muscle_group'] as String?) ?? 'Всё тело',
        tips: ((json['tips'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
        regressionId: json['regression_id'] as String?,
        iconName: (json['icon'] as String?) ?? 'fitness',
        animationAsset: json['animation_asset'] as String?,
      );
}
