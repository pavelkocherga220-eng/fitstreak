import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'storage_service.dart';

/// Отложенная операция для оффлайн-очереди синхронизации с Cloud Functions.
class PendingSyncOp {
  final String functionName;
  final Map<String, dynamic> payload;
  final DateTime createdAt;

  const PendingSyncOp({
    required this.functionName,
    required this.payload,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'fn': functionName,
        'payload': payload,
        'created_at': createdAt.toIso8601String(),
      };

  factory PendingSyncOp.fromJson(Map<String, dynamic> json) => PendingSyncOp(
        functionName: json['fn'] as String,
        payload: Map<String, dynamic>.from(json['payload'] as Map),
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
            DateTime.now(),
      );
}

/// Обёртка над Firebase Cloud Functions с оффлайн-очередью в Hive.
class BackendService {
  static const String _queueKey = 'pending_sync_ops';

  static bool get isAvailable =>
      Firebase.apps.isNotEmpty && FirebaseAuth.instance.currentUser != null;

  static Future<Map<String, dynamic>?> _call(
    String name,
    Map<String, dynamic> payload, {
    bool enqueueOnError = true,
  }) async {
    if (!isAvailable) {
      if (enqueueOnError) await _enqueue(PendingSyncOp(
        functionName: name,
        payload: payload,
        createdAt: DateTime.now(),
      ));
      return null;
    }

    try {
      final callable = FirebaseFunctions.instance.httpsCallable(name);
      final res = await callable.call<dynamic>(payload);
      if (res.data is Map) {
        return Map<String, dynamic>.from(res.data as Map);
      }
      return const {};
    } catch (e) {
      debugPrint('Cloud Function $name error: $e');
      if (enqueueOnError) {
        await _enqueue(PendingSyncOp(
          functionName: name,
          payload: payload,
          createdAt: DateTime.now(),
        ));
      }
      return null;
    }
  }

  static Future<Map<String, dynamic>?> completeWorkout({
    required int seconds,
    required String type,
    String? lessonId,
  }) =>
      _call('completeWorkout', {
        'seconds': seconds,
        'type': type,
        if (lessonId != null) 'lessonId': lessonId,
      });

  static Future<Map<String, dynamic>?> claimQuestChest({
    required String questId,
    required String rarity,
    required int xpReward,
  }) =>
      _call('claimQuestChest', {
        'questId': questId,
        'rarity': rarity,
        'xpReward': xpReward,
      });

  static Future<Map<String, dynamic>?> purchaseShopItem({
    required String itemId,
  }) =>
      _call(
        'purchaseShopItem',
        {'itemId': itemId},
        enqueueOnError: false,
      );

  static Future<void> _enqueue(PendingSyncOp op) async {
    try {
      final box = await StorageService.open();
      final raw = (box.get(_queueKey) as List?) ?? [];
      final updated = [...raw, op.toJson()];
      // Храним не более 50 последних оффлайн-операций
      final trimmed = updated.length > 50
          ? updated.sublist(updated.length - 50)
          : updated;
      await box.put(_queueKey, trimmed);
    } catch (e) {
      debugPrint('enqueue sync op error: $e');
    }
  }

  /// Отправляет накопленные оффлайн-операции при восстановлении сети.
  static Future<void> flushQueue() async {
    if (!isAvailable) return;
    try {
      final box = await StorageService.open();
      final raw = (box.get(_queueKey) as List?) ?? [];
      if (raw.isEmpty) return;

      final remaining = <Map<String, dynamic>>[];
      for (final item in raw) {
        final op = PendingSyncOp.fromJson(Map<String, dynamic>.from(item as Map));
        final res = await _call(op.functionName, op.payload, enqueueOnError: false);
        if (res == null) {
          remaining.add(op.toJson());
        }
      }
      await box.put(_queueKey, remaining);
    } catch (e) {
      debugPrint('flushQueue error: $e');
    }
  }
}
