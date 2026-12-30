/// Чистая доменная логика Гибридной лиги на Firebase Spark:
/// - единый UTC-ключ сезона (`season_week`), совместимый с `processWeeklyLeagues`;
/// - детерминированные адаптивные боты для заполнения комнат до 30 мест;
/// - расчёт итогов сезона, призовых Кристаллов (100 / 60 / 30) и мягкого вылета;
/// - формирование предзаполненного mailto-запроса жалобы UGC.
library;

import 'dart:math' as math;

import '../config/legal_config.dart';
import '../models/cosmetic_item.dart';
import '../models/league_division.dart';

/// Размер комнаты в каждом дивизионе (совпадает с `ROOM_SIZE` в `functions/src/logic.ts`).
const int leagueRoomSize = 30;

/// Награды в Кристаллах за Топ-3 сезона (ADR 0006).
const List<int> leagueTopRewards = [100, 60, 30];

/// Понедельник 00:00:00 UTC для недели, содержащей [now].
DateTime utcSeasonWeekStart(DateTime now) {
  final utc = now.toUtc();
  final diffToMonday = utc.weekday - DateTime.monday;
  return DateTime.utc(utc.year, utc.month, utc.day - diffToMonday);
}

/// Единый UTC-ключ сезона `YYYY-MM-DD`, совпадающий с `localWeekKey(now, 0)` в Cloud Functions.
String utcSeasonWeekKey(DateTime now) {
  final mon = utcSeasonWeekStart(now);
  final mm = mon.month.toString().padLeft(2, '0');
  final dd = mon.day.toString().padLeft(2, '0');
  return '${mon.year}-$mm-$dd';
}

/// Доля прошедшей UTC-недели в диапазоне `[0.0, 1.0]` (Пн 00:00 → Вс 23:59:59).
double weekProgressFraction(DateTime now) {
  final utc = now.toUtc();
  final start = utcSeasonWeekStart(utc);
  const totalSeconds = 7 * 24 * 60 * 60 - 1;
  final elapsed = utc.difference(start).inSeconds;
  return (elapsed / totalSeconds).clamp(0.0, 1.0);
}

/// Итог завершённого сезона лиги (схема совместима с `users/{uid}.last_league_summary` в Blaze).
class LeagueSeasonSummary {
  final String seasonWeek;
  final String previousDivision;
  final String newDivision;
  final int rank;
  final int weeklyXp;
  final String outcome; // 'promoted' | 'demoted' | 'stayed'
  final int rewardCrystals;
  final DateTime processedAt;

  const LeagueSeasonSummary({
    required this.seasonWeek,
    required this.previousDivision,
    required this.newDivision,
    required this.rank,
    required this.weeklyXp,
    required this.outcome,
    required this.rewardCrystals,
    required this.processedAt,
  });

  /// Ключ идемпотентности для отслеживания просмотра итогов.
  String get effectiveKey =>
      seasonWeek.isNotEmpty ? seasonWeek : processedAt.toUtc().toIso8601String();

  bool get isPromoted => outcome == 'promoted';
  bool get isDemoted => outcome == 'demoted';

  Map<String, dynamic> toJson() => {
        'season_week': seasonWeek,
        'previous_division': previousDivision,
        'new_division': newDivision,
        'rank': rank,
        'weekly_xp': weeklyXp,
        'outcome': outcome,
        'reward_crystals': rewardCrystals,
        'processed_at': processedAt.toUtc().toIso8601String(),
      };

  static LeagueSeasonSummary? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final prev = map['previous_division']?.toString() ?? '';
    final next = map['new_division']?.toString() ?? '';
    if (prev.isEmpty || next.isEmpty) return null;
    final processedAt = DateTime.tryParse(map['processed_at']?.toString() ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    final seasonWeek = map['season_week']?.toString() ?? '';
    final rankRaw = map['rank'];
    final xpRaw = map['weekly_xp'];
    final crystalsRaw = map['reward_crystals'];
    final outcomeRaw = map['outcome']?.toString() ?? 'stayed';
    return LeagueSeasonSummary(
      seasonWeek: seasonWeek,
      previousDivision: prev,
      newDivision: next,
      rank: rankRaw is num ? rankRaw.toInt().clamp(1, 1000) : 1,
      weeklyXp: xpRaw is num ? xpRaw.toInt().clamp(0, 1000000) : 0,
      outcome: (outcomeRaw == 'promoted' ||
              outcomeRaw == 'demoted' ||
              outcomeRaw == 'stayed')
          ? outcomeRaw
          : 'stayed',
      rewardCrystals: crystalsRaw is num ? crystalsRaw.toInt().clamp(0, 10000) : 0,
      processedAt: processedAt.toUtc(),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LeagueSeasonSummary &&
        other.seasonWeek == seasonWeek &&
        other.previousDivision == previousDivision &&
        other.newDivision == newDivision &&
        other.rank == rank &&
        other.weeklyXp == weeklyXp &&
        other.outcome == outcome &&
        other.rewardCrystals == rewardCrystals &&
        other.processedAt == processedAt;
  }

  @override
  int get hashCode => Object.hash(
        seasonWeek,
        previousDivision,
        newDivision,
        rank,
        weeklyXp,
        outcome,
        rewardCrystals,
        processedAt,
      );
}

/// Участник комнаты дивизиона (реальный игрок или детерминированный бот).
class LeagueMember {
  final String uid;
  final String userName;
  final int weeklyXp;
  final int avatarIndex;
  final String? avatarB64;
  final String? avatarMime;
  final DateTime? avatarUpdatedAt;
  final String? equippedFrameId;
  final String? equippedBadgeId;
  final bool isBot;
  final bool isMe;

  const LeagueMember({
    required this.uid,
    required this.userName,
    required this.weeklyXp,
    this.avatarIndex = 0,
    this.avatarB64,
    this.avatarMime,
    this.avatarUpdatedAt,
    this.equippedFrameId,
    this.equippedBadgeId,
    this.isBot = false,
    this.isMe = false,
  });

  LeagueMember copyWith({
    String? uid,
    String? userName,
    int? weeklyXp,
    int? avatarIndex,
    String? avatarB64,
    String? avatarMime,
    DateTime? avatarUpdatedAt,
    String? equippedFrameId,
    bool clearEquippedFrameId = false,
    String? equippedBadgeId,
    bool clearEquippedBadgeId = false,
    bool? isBot,
    bool? isMe,
  }) {
    return LeagueMember(
      uid: uid ?? this.uid,
      userName: userName ?? this.userName,
      weeklyXp: weeklyXp ?? this.weeklyXp,
      avatarIndex: avatarIndex ?? this.avatarIndex,
      avatarB64: avatarB64 ?? this.avatarB64,
      avatarMime: avatarMime ?? this.avatarMime,
      avatarUpdatedAt: avatarUpdatedAt ?? this.avatarUpdatedAt,
      equippedFrameId: clearEquippedFrameId
          ? null
          : (equippedFrameId ?? this.equippedFrameId),
      equippedBadgeId: clearEquippedBadgeId
          ? null
          : (equippedBadgeId ?? this.equippedBadgeId),
      isBot: isBot ?? this.isBot,
      isMe: isMe ?? this.isMe,
    );
  }
}

const List<String> _botFirstNames = [
  'Алексей',
  'Мария',
  'Дмитрий',
  'Анна',
  'Иван',
  'Елена',
  'Сергей',
  'Ольга',
  'Андрей',
  'Наталья',
  'Максим',
  'Екатерина',
  'Артём',
  'Дарья',
  'Никита',
  'София',
  'Кирилл',
  'Полина',
  'Павел',
  'Юлия',
  'Денис',
  'Виктория',
  'Роман',
  'Алина',
  'Егор',
  'Ксения',
  'Михаил',
  'Вероника',
  'Тимур',
  'Валерия',
  'Илья',
  'Татьяна',
  'Глеб',
  'Кристина',
  'Владимир',
  'Диана',
  'Олег',
  'Светлана',
  'Виктор',
  'Марина',
];

const List<String> _botLastInitials = [
  'А.',
  'Б.',
  'В.',
  'Г.',
  'Д.',
  'Е.',
  'Ж.',
  'З.',
  'И.',
  'К.',
  'Л.',
  'М.',
  'Н.',
  'О.',
  'П.',
  'Р.',
  'С.',
  'Т.',
  'У.',
  'Ф.',
];

int _fnv1a32(String input) {
  var hash = 0x811c9dc5;
  for (var i = 0; i < input.length; i++) {
    hash ^= input.codeUnitAt(i);
    hash = (hash * 0x01000193) & 0x7fffffff;
  }
  return hash;
}

({int minXp, int maxXp}) _divisionXpRange(String division) {
  switch (LeagueDivision.fromId(division)) {
    case LeagueDivision.bronze:
      return (minXp: 40, maxXp: 380);
    case LeagueDivision.silver:
      return (minXp: 90, maxXp: 540);
    case LeagueDivision.gold:
      return (minXp: 160, maxXp: 720);
    case LeagueDivision.sapphire:
      return (minXp: 250, maxXp: 940);
    case LeagueDivision.diamond:
      return (minXp: 360, maxXp: 1220);
  }
}

/// Назначает детерминированную магазинную косметику боту по ID и дивизиону.
/// В Бронзе и Серебре косметика отсутствует; от Золота до Алмаза — часть каталога.
({String? frameId, String? badgeId}) _deterministicBotCosmetics({
  required LeagueDivision division,
  required String botUid,
}) {
  final int framePct;
  final int badgePct;
  final int maxFrameTier;
  final int maxBadgeTier;
  switch (division) {
    case LeagueDivision.bronze:
    case LeagueDivision.silver:
      return (frameId: null, badgeId: null);
    case LeagueDivision.gold:
      framePct = 40;
      badgePct = 35;
      maxFrameTier = 3;
      maxBadgeTier = 3;
    case LeagueDivision.sapphire:
      framePct = 60;
      badgePct = 50;
      maxFrameTier = 4;
      maxBadgeTier = 4;
    case LeagueDivision.diamond:
      framePct = 80;
      badgePct = 70;
      maxFrameTier = 4;
      maxBadgeTier = 4;
  }

  final frames = kCosmeticItems
      .where((item) => item.slot == CosmeticSlot.frame && item.wave == 1)
      .take(maxFrameTier)
      .toList(growable: false);
  final badges = kCosmeticItems
      .where((item) => item.slot == CosmeticSlot.badge && item.wave == 1)
      .take(maxBadgeTier)
      .toList(growable: false);

  String? frameId;
  if (frames.isNotEmpty) {
    final hash = _fnv1a32('$botUid|frame');
    if (hash % 100 < framePct) {
      final index = division == LeagueDivision.diamond && frames.length > 1
          ? ((hash ~/ 100) % (frames.length - 1)) + 1
          : (hash ~/ 100) % frames.length;
      frameId = frames[index].id;
    }
  }

  String? badgeId;
  if (badges.isNotEmpty) {
    final hash = _fnv1a32('$botUid|badge');
    if (hash % 100 < badgePct) {
      final index = division == LeagueDivision.diamond && badges.length > 1
          ? ((hash ~/ 100) % (badges.length - 1)) + 1
          : (hash ~/ 100) % badges.length;
      badgeId = badges[index].id;
    }
  }

  return (frameId: frameId, badgeId: badgeId);
}

/// Генерирует детерминированный список адаптивных ботов-соперников.
/// При одинаковых `division` и `seasonWeek` состав и прогресс идентичны между перезапусками.
List<LeagueMember> generateDivisionBots({
  required String division,
  required String seasonWeek,
  required int count,
  required DateTime nowUtc,
  int referenceUserWeeklyXp = 0,
}) {
  if (count <= 0) return const [];
  final divisionEnum = LeagueDivision.fromId(division);
  final safeDiv = divisionEnum.id;
  final seed = _fnv1a32('$safeDiv|$seasonWeek|fitstreak_hybrid_v2');
  final rng = math.Random(seed);

  final namePool = <String>[];
  for (final first in _botFirstNames) {
    for (final init in _botLastInitials) {
      namePool.add('$first $init');
    }
  }
  // Fisher-Yates shuffle with deterministic RNG
  for (var i = namePool.length - 1; i > 0; i--) {
    final j = rng.nextInt(i + 1);
    final tmp = namePool[i];
    namePool[i] = namePool[j];
    namePool[j] = tmp;
  }

  final range = _divisionXpRange(safeDiv);
  final progress = weekProgressFraction(nowUtc);
  final paceScale = 0.08 + 0.92 * progress;
  final userFactor = referenceUserWeeklyXp > 0
      ? (referenceUserWeeklyXp * 0.25).round()
      : 0;

  final bots = <LeagueMember>[];
  for (var i = 0; i < count; i++) {
    // Плавное распределение, чтобы у вершины комнаты была конкуренция, а внизу — проходимые соперники.
    final quantile = count == 1 ? 0.5 : i / (count - 1);
    final baseNormalized = math.pow(quantile, 1.35).toDouble();
    final jitter = (rng.nextDouble() - 0.5) * 0.14;
    final factor = (baseNormalized + jitter).clamp(0.0, 1.0);
    final targetFullWeek = range.minXp + factor * (range.maxXp - range.minXp);
    final adaptiveBonus = (userFactor * (0.3 + 0.7 * factor)).round();
    final xp = ((targetFullWeek * paceScale).round() + adaptiveBonus)
        .clamp(0, 100000);
    final avatarIdx = rng.nextInt(8);
    final botUid = 'bot_${safeDiv}_${seasonWeek}_$i';
    final cosmetics = _deterministicBotCosmetics(
      division: divisionEnum,
      botUid: botUid,
    );

    bots.add(
      LeagueMember(
        uid: botUid,
        userName: namePool[i % namePool.length],
        weeklyXp: xp,
        avatarIndex: avatarIdx,
        equippedFrameId: cosmetics.frameId,
        equippedBadgeId: cosmetics.badgeId,
        isBot: true,
      ),
    );
  }
  return bots;
}

/// Собирает комнату на [roomSize] мест из реальных участников и детерминированных ботов.
/// Текущий пользователь всегда закрепляется в комнате, даже если его XP ниже Топ-30.
List<LeagueMember> buildHybridRoom({
  required String division,
  required String seasonWeek,
  required List<LeagueMember> realMembers,
  required LeagueMember? currentUser,
  required DateTime nowUtc,
  int roomSize = leagueRoomSize,
}) {
  final byUid = <String, LeagueMember>{};
  for (final member in realMembers) {
    if (member.uid.isEmpty) continue;
    final isMe = currentUser != null && member.uid == currentUser.uid;
    byUid[member.uid] = isMe ? member.copyWith(isMe: true, isBot: false) : member;
  }
  if (currentUser != null && currentUser.uid.isNotEmpty) {
    byUid[currentUser.uid] = currentUser.copyWith(isMe: true, isBot: false);
  }

  final members = byUid.values.toList()..sort(_compareMembers);

  if (members.length > roomSize) {
    final trimmed = members.sublist(0, roomSize);
    if (currentUser != null &&
        currentUser.uid.isNotEmpty &&
        !trimmed.any((m) => m.uid == currentUser.uid)) {
      final meEntry = byUid[currentUser.uid]!;
      trimmed[roomSize - 1] = meEntry;
    }
    return trimmed;
  }

  final botsNeeded = roomSize - members.length;
  if (botsNeeded > 0) {
    final bots = generateDivisionBots(
      division: division,
      seasonWeek: seasonWeek,
      count: botsNeeded,
      nowUtc: nowUtc,
      referenceUserWeeklyXp: currentUser?.weeklyXp ?? 0,
    );
    members.addAll(bots);
    members.sort(_compareMembers);
  }
  return members;
}

int _compareMembers(LeagueMember a, LeagueMember b) {
  final xpCmp = b.weeklyXp.compareTo(a.weeklyXp);
  if (xpCmp != 0) return xpCmp;
  return a.uid.compareTo(b.uid);
}

/// Вычисляет итог завершённого сезона для пользователя с мягким понижением
/// (не более чем на 1 дивизион) и призами Топ-3 (`100 / 60 / 30`).
LeagueSeasonSummary computeUserSeasonSettlement({
  required String seasonWeek,
  required String divisionId,
  required int userWeeklyXp,
  required String userUid,
  required String userName,
  required List<LeagueMember> realMembersFromFinishedSeason,
  required DateTime settledAtUtc,
}) {
  final division = LeagueDivision.fromId(divisionId);
  // Итоги считаются на конец завершённой UTC-недели (progress = 1.0).
  final weekEnd = utcSeasonWeekStart(
    DateTime.tryParse('${seasonWeek}T00:00:00Z') ?? settledAtUtc.toUtc(),
  ).add(const Duration(days: 6, hours: 23, minutes: 59, seconds: 59));

  final me = LeagueMember(
    uid: userUid.isEmpty ? 'local_user' : userUid,
    userName: userName,
    weeklyXp: userWeeklyXp.clamp(0, 1000000),
    isMe: true,
  );

  final room = buildHybridRoom(
    division: division.id,
    seasonWeek: seasonWeek,
    realMembers: realMembersFromFinishedSeason
        .where((m) => m.uid != me.uid)
        .toList(),
    currentUser: me,
    nowUtc: weekEnd,
  );

  final zeroIndex = room.indexWhere((m) => m.uid == me.uid);
  final effectiveIdx = zeroIndex < 0 ? room.length - 1 : zeroIndex;
  final rank = effectiveIdx + 1;

  var nextDivision = division;
  var outcome = 'stayed';
  if (effectiveIdx < LeagueDivision.promotionCount &&
      me.weeklyXp > 0 &&
      division.next != null) {
    nextDivision = division.next!;
    outcome = 'promoted';
  } else if (room.length >= 10 &&
      effectiveIdx >= room.length - LeagueDivision.demotionCount &&
      division.previous != null) {
    nextDivision = division.previous!;
    outcome = 'demoted';
  }

  final rewardCrystals =
      effectiveIdx < leagueTopRewards.length && me.weeklyXp > 0
          ? leagueTopRewards[effectiveIdx]
          : 0;

  return LeagueSeasonSummary(
    seasonWeek: seasonWeek,
    previousDivision: division.id,
    newDivision: nextDivision.id,
    rank: rank,
    weeklyXp: me.weeklyXp,
    outcome: outcome,
    rewardCrystals: rewardCrystals,
    processedAt: settledAtUtc.toUtc(),
  );
}

/// Формирует предзаполненную ссылку `mailto:` для жалобы на участника лиги (UGC).
Uri buildUgcReportUri({
  required String uid,
  required String userName,
  required String division,
  required String seasonWeek,
  String email = LegalConfig.moderationEmail,
}) {
  final subject =
      'FitStreak UGC жалоба — $division ($seasonWeek)';
  final body = [
    'Жалоба на участника Гибридной лиги FitStreak:',
    'UID: $uid',
    'Имя: $userName',
    'Дивизион: $division',
    'Сезон (UTC): $seasonWeek',
    '',
    'Опишите причину жалобы:',
    '',
  ].join('\n');

  final query =
      'subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(body)}';
  return Uri(
    scheme: 'mailto',
    path: email,
    query: query,
  );
}
