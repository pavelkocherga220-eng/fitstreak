import 'goal_config.dart';

/// Статус активного или завершённого **Пари на стрик**.
enum WagerStatus {
  active('active'),
  completed('completed'),
  failed('failed');

  final String id;
  const WagerStatus(this.id);

  static WagerStatus fromId(String? id) {
    switch (id) {
      case 'completed':
        return WagerStatus.completed;
      case 'failed':
        return WagerStatus.failed;
      default:
        return WagerStatus.active;
    }
  }
}

/// Причина провала **Пари на стрик** (без возврата ставки).
enum WagerFailureReason {
  freezeTriggered('freeze_triggered'),
  streakBroken('streak_broken');

  final String id;
  const WagerFailureReason(this.id);

  static WagerFailureReason? fromId(String? id) {
    switch (id) {
      case 'freeze_triggered':
        return WagerFailureReason.freezeTriggered;
      case 'streak_broken':
        return WagerFailureReason.streakBroken;
      default:
        return null;
    }
  }
}

/// Состояние добровольной ставки Кристаллов на непрерывность Стрика.
class StreakWager {
  final int stakeCrystals;
  final int rewardCrystals;
  final StreakMode mode;
  final int targetCount;
  final int progressCount;
  final WagerStatus status;
  final WagerFailureReason? failureReason;
  final DateTime startedAt;
  final String startPeriodKey;
  final String? lastProgressKey;

  const StreakWager({
    required this.stakeCrystals,
    required this.rewardCrystals,
    required this.mode,
    required this.targetCount,
    this.progressCount = 0,
    this.status = WagerStatus.active,
    this.failureReason,
    required this.startedAt,
    required this.startPeriodKey,
    this.lastProgressKey,
  });

  bool get isActive => status == WagerStatus.active;
  bool get canClaim => status == WagerStatus.completed;
  bool get isFailed => status == WagerStatus.failed;

  double get ratio =>
      targetCount <= 0 ? 1.0 : (progressCount / targetCount).clamp(0.0, 1.0);

  StreakWager copyWith({
    int? stakeCrystals,
    int? rewardCrystals,
    StreakMode? mode,
    int? targetCount,
    int? progressCount,
    WagerStatus? status,
    WagerFailureReason? failureReason,
    bool clearFailureReason = false,
    DateTime? startedAt,
    String? startPeriodKey,
    String? lastProgressKey,
    bool clearLastProgressKey = false,
  }) {
    return StreakWager(
      stakeCrystals: stakeCrystals ?? this.stakeCrystals,
      rewardCrystals: rewardCrystals ?? this.rewardCrystals,
      mode: mode ?? this.mode,
      targetCount: targetCount ?? this.targetCount,
      progressCount: progressCount ?? this.progressCount,
      status: status ?? this.status,
      failureReason:
          clearFailureReason ? null : (failureReason ?? this.failureReason),
      startedAt: startedAt ?? this.startedAt,
      startPeriodKey: startPeriodKey ?? this.startPeriodKey,
      lastProgressKey:
          clearLastProgressKey ? null : (lastProgressKey ?? this.lastProgressKey),
    );
  }

  Map<String, dynamic> toJson() => {
        'stake_crystals': stakeCrystals,
        'reward_crystals': rewardCrystals,
        'mode': mode.id,
        'target_count': targetCount,
        'progress_count': progressCount,
        'status': status.id,
        if (failureReason != null) 'failure_reason': failureReason!.id,
        'started_at': startedAt.toIso8601String(),
        'start_period_key': startPeriodKey,
        if (lastProgressKey != null) 'last_progress_key': lastProgressKey,
      };

  static StreakWager? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    try {
      final map = Map<String, dynamic>.from(raw);
      final startedAt = DateTime.tryParse(map['started_at']?.toString() ?? '');
      final startPeriodKey = map['start_period_key']?.toString();
      if (startedAt == null ||
          startPeriodKey == null ||
          startPeriodKey.isEmpty) {
        return null;
      }
      final mode = StreakMode.fromId(map['mode']?.toString());
      final defaultTarget = mode == StreakMode.weekly ? 2 : 7;
      final targetCount =
          ((map['target_count'] as num?)?.toInt() ?? defaultTarget).clamp(1, 30);
      final progressCount =
          ((map['progress_count'] as num?)?.toInt() ?? 0).clamp(0, targetCount);

      return StreakWager(
        stakeCrystals:
            ((map['stake_crystals'] as num?)?.toInt() ?? 100).clamp(1, 10000),
        rewardCrystals:
            ((map['reward_crystals'] as num?)?.toInt() ?? 200).clamp(1, 20000),
        mode: mode,
        targetCount: targetCount,
        progressCount: progressCount,
        status: WagerStatus.fromId(map['status']?.toString()),
        failureReason:
            WagerFailureReason.fromId(map['failure_reason']?.toString()),
        startedAt: startedAt,
        startPeriodKey: startPeriodKey,
        lastProgressKey: map['last_progress_key'] is String
            ? map['last_progress_key'] as String
            : null,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Тип сундука из системы **Сундуков утра и вечера**.
enum TimedChestKind {
  earlyBird('early_bird'),
  nightOwl('night_owl');

  final String id;
  const TimedChestKind(this.id);

  static TimedChestKind? fromId(String? id) {
    switch (id) {
      case 'early_bird':
        return TimedChestKind.earlyBird;
      case 'night_owl':
        return TimedChestKind.nightOwl;
      default:
        return null;
    }
  }
}

/// Актуальная доступность временного сундука на конкретный момент времени.
enum TimedChestAvailability { upcoming, open, expired, claimed }

/// Временный сундук утра (06:00–12:00) или вечера (18:00–23:59) с бустом 2x XP на 15 мин.
class TimedChest {
  final TimedChestKind kind;
  final DateTime unlockedAt;
  final DateTime availableFrom;
  final DateTime availableUntil;
  final bool isClaimed;

  const TimedChest({
    required this.kind,
    required this.unlockedAt,
    required this.availableFrom,
    required this.availableUntil,
    this.isClaimed = false,
  });

  TimedChestAvailability availabilityAt(DateTime now) {
    if (isClaimed) return TimedChestAvailability.claimed;
    if (now.isBefore(availableFrom)) return TimedChestAvailability.upcoming;
    if (now.isBefore(availableUntil)) return TimedChestAvailability.open;
    return TimedChestAvailability.expired;
  }

  bool isOpenAt(DateTime now) =>
      availabilityAt(now) == TimedChestAvailability.open;

  TimedChest copyWith({
    TimedChestKind? kind,
    DateTime? unlockedAt,
    DateTime? availableFrom,
    DateTime? availableUntil,
    bool? isClaimed,
  }) {
    return TimedChest(
      kind: kind ?? this.kind,
      unlockedAt: unlockedAt ?? this.unlockedAt,
      availableFrom: availableFrom ?? this.availableFrom,
      availableUntil: availableUntil ?? this.availableUntil,
      isClaimed: isClaimed ?? this.isClaimed,
    );
  }

  Map<String, dynamic> toJson() => {
        'kind': kind.id,
        'unlocked_at': unlockedAt.toIso8601String(),
        'available_from': availableFrom.toIso8601String(),
        'available_until': availableUntil.toIso8601String(),
        'is_claimed': isClaimed,
      };

  static TimedChest? fromJson(
    dynamic raw, {
    TimedChestKind? expectedKind,
  }) {
    if (raw is! Map) return null;
    try {
      final map = Map<String, dynamic>.from(raw);
      final kind =
          TimedChestKind.fromId(map['kind']?.toString()) ?? expectedKind;
      final unlockedAt =
          DateTime.tryParse(map['unlocked_at']?.toString() ?? '');
      final availableFrom =
          DateTime.tryParse(map['available_from']?.toString() ?? '');
      final availableUntil =
          DateTime.tryParse(map['available_until']?.toString() ?? '');
      if (kind == null ||
          unlockedAt == null ||
          availableFrom == null ||
          availableUntil == null) {
        return null;
      }
      return TimedChest(
        kind: kind,
        unlockedAt: unlockedAt,
        availableFrom: availableFrom,
        availableUntil: availableUntil,
        isClaimed: map['is_claimed'] is bool ? map['is_claimed'] as bool : false,
      );
    } catch (_) {
      return null;
    }
  }
}
