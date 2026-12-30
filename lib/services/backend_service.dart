import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'error_reporter.dart';
import 'storage_service.dart';

typedef JsonMap = Map<String, dynamic>;

/// Отложенная операция для оффлайн-очереди синхронизации с Cloud Functions.
class PendingSyncOp {
  static int _opSeq = 0;

  final String opId;
  final String? uid;
  final String functionName;
  final JsonMap payload;
  final DateTime createdAt;

  PendingSyncOp({
    String? opId,
    this.uid,
    required this.functionName,
    required this.payload,
    required this.createdAt,
  }) : opId = (opId != null && opId.isNotEmpty)
            ? opId
            : '${createdAt.microsecondsSinceEpoch}_${++_opSeq}_$functionName';

  JsonMap toJson() => {
        'op_id': opId,
        if (uid != null) 'uid': uid,
        'fn': functionName,
        'payload': payload,
        'created_at': createdAt.toIso8601String(),
      };

  factory PendingSyncOp.fromJson(JsonMap json) {
    final fn = json['fn'] as String;
    final createdAt = DateTime.tryParse(json['created_at'] as String? ?? '') ??
        DateTime.now();
    final rawOpId = json['op_id'] as String?;
    return PendingSyncOp(
      opId: (rawOpId != null && rawOpId.isNotEmpty)
          ? rawOpId
          : '${createdAt.microsecondsSinceEpoch}_${++_opSeq}_$fn',
      uid: json['uid'] as String?,
      functionName: fn,
      payload: Map<String, dynamic>.from(json['payload'] as Map),
      createdAt: createdAt,
    );
  }
}

/// Обёртка над Firebase Cloud Functions с оффлайн-очередью в Hive.
class BackendService {
  static const String _queueKey = 'pending_sync_ops';
  static bool _isFlushing = false;
  static int _callSeq = 0;

  static String _generateOpId(String fn) =>
      '${DateTime.now().microsecondsSinceEpoch}_${++_callSeq}_$fn';

  /// true только на тарифе Firebase Blaze (--dart-define=ENABLE_CLOUD_FUNCTIONS=true).
  static const bool useCloudFunctions = bool.fromEnvironment(
    'ENABLE_CLOUD_FUNCTIONS',
    defaultValue: false,
  );

  static bool get isAvailable =>
      Firebase.apps.isNotEmpty && FirebaseAuth.instance.currentUser != null;

  static const Set<String> _permanentErrorCodes = {
    'invalid-argument',
    'failed-precondition',
    'permission-denied',
    'not-found',
    'already-exists',
    'unauthenticated',
  };

  static Future<({JsonMap? data, bool permanentFailure})> _callInternal(
    String name,
    JsonMap payload, {
    bool enqueueOnError = true,
    String? opId,
  }) async {
    if (!useCloudFunctions || Firebase.apps.isEmpty) {
      return (data: null, permanentFailure: false);
    }
    final effectiveOpId =
        (opId != null && opId.isNotEmpty) ? opId : _generateOpId(name);
    final currentUid = FirebaseAuth.instance.currentUser?.uid;

    if (!isAvailable) {
      if (enqueueOnError) {
        await _enqueue(
          PendingSyncOp(
            opId: effectiveOpId,
            uid: currentUid,
            functionName: name,
            payload: payload,
            createdAt: DateTime.now(),
          ),
        );
      }
      return (data: null, permanentFailure: false);
    }

    try {
      final callable = FirebaseFunctions.instance.httpsCallable(
        name,
        options: HttpsCallableOptions(timeout: const Duration(seconds: 15)),
      );
      final res = await callable.call<dynamic>({
        ...payload,
        'opId': effectiveOpId,
      });
      if (res.data is Map) {
        return (
          data: Map<String, dynamic>.from(res.data as Map),
          permanentFailure: false,
        );
      }
      return (data: const <String, dynamic>{}, permanentFailure: false);
    } on FirebaseFunctionsException catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'BackendService._call($name)');
      final isPermanent = _permanentErrorCodes.contains(e.code);
      if (enqueueOnError && !isPermanent) {
        await _enqueue(
          PendingSyncOp(
            opId: effectiveOpId,
            uid: currentUid,
            functionName: name,
            payload: payload,
            createdAt: DateTime.now(),
          ),
        );
      }
      return (data: null, permanentFailure: isPermanent);
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'BackendService._call($name)');
      if (enqueueOnError) {
        await _enqueue(
          PendingSyncOp(
            opId: effectiveOpId,
            uid: currentUid,
            functionName: name,
            payload: payload,
            createdAt: DateTime.now(),
          ),
        );
      }
      return (data: null, permanentFailure: false);
    }
  }

  static Future<JsonMap?> _call(
    String name,
    JsonMap payload, {
    bool enqueueOnError = true,
    String? opId,
  }) async {
    final result = await _callInternal(
      name,
      payload,
      enqueueOnError: enqueueOnError,
      opId: opId,
    );
    return result.data;
  }

  static Future<JsonMap?> completeWorkout({
    required int seconds,
    required String type,
    String? lessonId,
    int? tzOffsetMinutes,
  }) =>
      _call('completeWorkout', {
        'seconds': seconds,
        'type': type,
        'lessonId': ?lessonId,
        'tzOffsetMinutes': tzOffsetMinutes ?? DateTime.now().timeZoneOffset.inMinutes,
      });

  static Future<JsonMap?> verifyRuStorePurchase({
    required String productId,
    required String purchaseToken,
  }) =>
      _call(
        'verifyRuStorePurchase',
        {
          'productId': productId,
          'purchaseToken': purchaseToken,
        },
        enqueueOnError: true,
      );

  static Future<JsonMap?> claimQuestChest({
    required String questId,
    required String rarity,
    required int xpReward,
    int? tzOffsetMinutes,
  }) =>
      _call('claimQuestChest', {
        'questId': questId,
        'rarity': rarity,
        'xpReward': xpReward,
        'tzOffsetMinutes': tzOffsetMinutes ?? DateTime.now().timeZoneOffset.inMinutes,
      });

  static Future<JsonMap?> claimGoalReward({
    required String kind,
    required String key,
    int? milestoneDays,
    int? tzOffsetMinutes,
  }) =>
      _call('claimGoalReward', {
        'kind': kind,
        'key': key,
        'milestoneDays': ?milestoneDays,
        'tzOffsetMinutes': tzOffsetMinutes ?? DateTime.now().timeZoneOffset.inMinutes,
      });

  static Future<JsonMap?> claimAchievementTier({
    required String trackId,
    required int tier,
  }) =>
      _call('claimAchievementTier', {
        'trackId': trackId,
        'tier': tier,
      });

  static Future<JsonMap?> claimCourseChest({
    required String courseId,
    required int milestoneIndex,
  }) =>
      _call('claimCourseChest', {
        'courseId': courseId,
        'milestoneIndex': milestoneIndex,
      });

  static Future<JsonMap?> claimMonthlyChallenge({
    required String monthKey,
  }) =>
      _call('claimMonthlyChallenge', {
        'monthKey': monthKey,
      });

  static Future<JsonMap?> purchaseShopItem({
    required String itemId,
  }) =>
      _call(
        'purchaseShopItem',
        {'itemId': itemId},
        enqueueOnError: false,
      );

  static Future<JsonMap?> repairStreak({
    required int lostStreak,
  }) =>
      _call(
        'repairStreak',
        {'lostStreak': lostStreak},
        enqueueOnError: false,
      );

  static Future<JsonMap?> claimAdReward({int? tzOffsetMinutes}) => _call(
        'claimAdReward',
        {
          'tzOffsetMinutes':
              tzOffsetMinutes ?? DateTime.now().timeZoneOffset.inMinutes,
        },
        enqueueOnError: false,
      );

  static Future<JsonMap?> grantProFreezes({int? tzOffsetMinutes}) => _call(
        'grantProFreezes',
        {
          'tzOffsetMinutes':
              tzOffsetMinutes ?? DateTime.now().timeZoneOffset.inMinutes,
        },
        enqueueOnError: false,
      );

  static Future<JsonMap?> startStreakWager({
    required String mode,
    int? tzOffsetMinutes,
  }) =>
      _call(
        'startStreakWager',
        {
          'mode': mode,
          'tzOffsetMinutes':
              tzOffsetMinutes ?? DateTime.now().timeZoneOffset.inMinutes,
        },
        enqueueOnError: false,
      );

  static Future<JsonMap?> claimStreakWager() => _call(
        'claimStreakWager',
        const {},
        enqueueOnError: false,
      );

  static Future<JsonMap?> claimTimedChest({
    required String kind,
    int? tzOffsetMinutes,
  }) =>
      _call(
        'claimTimedChest',
        {
          'kind': kind,
          'tzOffsetMinutes':
              tzOffsetMinutes ?? DateTime.now().timeZoneOffset.inMinutes,
        },
        enqueueOnError: false,
      );

  static Future<void> _enqueue(PendingSyncOp op) async {
    if (!Hive.isBoxOpen(StorageService.secureBoxName)) return;
    try {
      final box = await StorageService.openSecureBox();
      final raw = (box.get(_queueKey) as List?) ?? [];
      final updated = [...raw, op.toJson()];
      final trimmed = updated.length > 50
          ? updated.sublist(updated.length - 50)
          : updated;
      await box.put(_queueKey, trimmed);
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'BackendService._enqueue');
    }
  }

  /// Отправляет накопленные оффлайн-операции при восстановлении сети.
  static Future<void> flushQueue() async {
    if (_isFlushing || !useCloudFunctions || !isAvailable) return;
    _isFlushing = true;
    try {
      final box = await StorageService.openSecureBox();
      final snapshot = List<dynamic>.from((box.get(_queueKey) as List?) ?? []);
      if (snapshot.isEmpty) return;

      final currentUid = FirebaseAuth.instance.currentUser?.uid;
      final processedIds = <String>{};
      final retryOps = <JsonMap>[];

      for (final item in snapshot) {
        if (item is! Map) continue;
        final op = PendingSyncOp.fromJson(Map<String, dynamic>.from(item));
        processedIds.add(op.opId);
        // Не воспроизводим анонимные или чужие оффлайн-операции под текущим UID.
        if (op.uid == null || op.uid != currentUid) {
          continue;
        }
        final res = await _callInternal(
          op.functionName,
          op.payload,
          enqueueOnError: false,
          opId: op.opId,
        );
        if (res.data == null && !res.permanentFailure) {
          retryOps.add(op.toJson());
        }
      }

      // Сливаем с элементами, добавленными параллельно во время flushQueue.
      final latestRaw = (box.get(_queueKey) as List?) ?? [];
      final merged = <JsonMap>[...retryOps];
      for (final item in latestRaw) {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final id = map['op_id'] as String?;
        if (id != null && !processedIds.contains(id)) {
          merged.add(map);
        }
      }
      final trimmed =
          merged.length > 50 ? merged.sublist(merged.length - 50) : merged;
      await box.put(_queueKey, trimmed);
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'BackendService.flushQueue');
    } finally {
      _isFlushing = false;
    }
  }
}