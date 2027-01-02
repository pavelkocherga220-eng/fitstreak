import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logic/league_engine.dart';
import 'error_reporter.dart';

/// Инъектируемый источник данных таблицы Гибридной лиги.
/// Позволяет тестировать UI, ошибки сети, повтор загрузки и оффлайн-расчёт без живого Firebase.
abstract class LeagueDataSource {
  Stream<List<LeagueMember>> watchDivision({
    required String division,
    required String seasonWeek,
  });

  Future<List<LeagueMember>> fetchDivision({
    required String division,
    required String seasonWeek,
  });
}

String? _readOptionalId(Object? raw) {
  if (raw is! String) return null;
  final trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// Разбирает документ таблицы лидеров в [LeagueMember], включая опциональную косметику.
LeagueMember leagueMemberFromDocData(
  String uid,
  Map<String, dynamic> data,
) {
  final rawName = (data['user_name'] as String?)?.trim() ?? '';
  final avatarUpdatedRaw = data['avatar_updated_at'];
  DateTime? avatarUpdatedAt;
  if (avatarUpdatedRaw is Timestamp) {
    avatarUpdatedAt = avatarUpdatedRaw.toDate();
  } else if (avatarUpdatedRaw is String) {
    avatarUpdatedAt = DateTime.tryParse(avatarUpdatedRaw);
  }
  return LeagueMember(
    uid: uid,
    userName: rawName.isEmpty ? 'Атлет' : rawName,
    weeklyXp: (data['weekly_xp'] as num?)?.toInt() ?? 0,
    avatarIndex: ((data['avatar_index'] as num?)?.toInt() ?? 0).clamp(0, 20),
    avatarB64: data['avatar_b64'] as String?,
    avatarMime: data['avatar_mime'] as String?,
    avatarUpdatedAt: avatarUpdatedAt,
    equippedFrameId: _readOptionalId(data['equipped_frame_id']),
    equippedBadgeId: _readOptionalId(data['equipped_badge_id']),
    isBot: false,
  );
}

LeagueMember _memberFromDoc(
  QueryDocumentSnapshot<Map<String, dynamic>> doc,
) =>
    leagueMemberFromDocData(doc.id, doc.data());

List<LeagueMember> _filterBySeason(
  Iterable<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  String seasonWeek,
) {
  final out = <LeagueMember>[];
  for (final doc in docs) {
    final docSeason = (doc.data()['season_week'] as String?) ?? '';
    // Клиентская фильтрация по UTC season_week исключает смешивание недель без нового композитного индекса.
    if (seasonWeek.isNotEmpty && docSeason.isNotEmpty && docSeason != seasonWeek) {
      continue;
    }
    out.add(_memberFromDoc(doc));
  }
  return out;
}

List<LeagueMember> _sortAndTakeTop(List<LeagueMember> members) {
  final sorted = List<LeagueMember>.from(members)
    ..sort((a, b) {
      final xpCmp = b.weeklyXp.compareTo(a.weeklyXp);
      return xpCmp != 0 ? xpCmp : a.uid.compareTo(b.uid);
    });
  if (sorted.length <= leagueRoomSize) return sorted;
  return sorted.sublist(0, leagueRoomSize);
}

class FirestoreLeagueDataSource implements LeagueDataSource {
  const FirestoreLeagueDataSource();

  Query<Map<String, dynamic>> _fallbackQuery(String division) {
    return FirebaseFirestore.instance
        .collection('leaderboard')
        .where('division', isEqualTo: division)
        .limit(leagueRoomSize * 2);
  }

  @override
  Stream<List<LeagueMember>> watchDivision({
    required String division,
    required String seasonWeek,
  }) {
    if (Firebase.apps.isEmpty) {
      return Stream<List<LeagueMember>>.value(const []);
    }

    late final StreamController<List<LeagueMember>> controller;
    StreamSubscription<List<LeagueMember>>? activeSub;
    var usingFallback = false;

    void listenFallback() {
      usingFallback = true;
      activeSub = _fallbackQuery(division)
          .snapshots()
          .map((snap) => _sortAndTakeTop(_filterBySeason(snap.docs, seasonWeek)))
          .listen(
        (members) {
          if (!controller.isClosed) controller.add(members);
        },
        onError: (Object error, StackTrace stackTrace) {
          if (!controller.isClosed) controller.addError(error, stackTrace);
        },
      );
    }

    controller = StreamController<List<LeagueMember>>(
      onListen: () {
        activeSub = FirebaseFirestore.instance
            .collection('leaderboard')
            .where('division', isEqualTo: division)
            .orderBy('weekly_xp', descending: true)
            .limit(leagueRoomSize)
            .snapshots()
            .map((snap) => _filterBySeason(snap.docs, seasonWeek))
            .listen(
          (members) {
            if (!controller.isClosed) controller.add(members);
          },
          onError: (Object error, StackTrace stackTrace) {
            if (!usingFallback &&
                error is FirebaseException &&
                error.code == 'failed-precondition') {
              ErrorReporter.record(
                error,
                stackTrace,
                reason: 'FirestoreLeagueDataSource.watchDivision.indexFallback',
              );
              final prev = activeSub;
              activeSub = null;
              if (prev != null) {
                unawaited(prev.cancel());
              }
              if (!controller.isClosed) {
                listenFallback();
              }
              return;
            }
            if (!controller.isClosed) controller.addError(error, stackTrace);
          },
        );
      },
      onCancel: () async {
        final sub = activeSub;
        activeSub = null;
        await sub?.cancel();
      },
    );

    return controller.stream;
  }

  @override
  Future<List<LeagueMember>> fetchDivision({
    required String division,
    required String seasonWeek,
  }) async {
    if (Firebase.apps.isEmpty) return const [];
    try {
      final snap = await FirebaseFirestore.instance
          .collection('leaderboard')
          .where('division', isEqualTo: division)
          .orderBy('weekly_xp', descending: true)
          .limit(leagueRoomSize)
          .get();
      return _filterBySeason(snap.docs, seasonWeek);
    } on FirebaseException catch (e, stack) {
      if (e.code == 'failed-precondition') {
        ErrorReporter.record(
          e,
          stack,
          reason: 'FirestoreLeagueDataSource.fetchDivision.indexFallback',
        );
        try {
          final snap = await _fallbackQuery(division).get();
          return _sortAndTakeTop(_filterBySeason(snap.docs, seasonWeek));
        } catch (fallbackErr, fallbackStack) {
          ErrorReporter.record(
            fallbackErr,
            fallbackStack,
            reason: 'FirestoreLeagueDataSource.fetchDivision.fallback',
          );
          return const [];
        }
      }
      ErrorReporter.record(
        e,
        stack,
        reason: 'FirestoreLeagueDataSource.fetchDivision',
      );
      return const [];
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'FirestoreLeagueDataSource.fetchDivision',
      );
      return const [];
    }
  }
}

final leagueDataSourceProvider = Provider<LeagueDataSource>(
  (ref) => const FirestoreLeagueDataSource(),
);

typedef CachedLeagueRoom = ({
  String division,
  String seasonWeek,
  String? userUid,
  List<LeagueMember> members,
});

/// Последняя загруженная комната Гибридной лиги для точного расчёта
/// расстояния до зоны повышения в локальных уведомлениях.
final lastLeagueRoomProvider = StateProvider<CachedLeagueRoom?>((ref) => null);
