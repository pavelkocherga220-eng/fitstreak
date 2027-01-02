import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../logic/achievement_tier_logic.dart' as achievement_tier_logic;
import '../logic/streak_society_logic.dart' as streak_society_logic;
import '../models/streak_state.dart';
import '../services/avatar_service.dart';
import '../services/backend_service.dart';
import '../services/error_reporter.dart';
import '../services/streak_repository.dart';

/// Синхронизация прогресса [StreakState] с Cloud Firestore и таблицей лидеров.
class StreakCloudSync {
  StreakCloudSync._();

  /// Поля, которыми управляет исключительно бэкенд (Cloud Functions + firestore.rules).
  static const Set<String> serverEconomyFields = {
    'xp',
    'weekly_xp',
    'crystals',
    'streak_count',
    'max_streak',
    'streak_freezes',
    'has_xp_boost',
    'league_division',
    'season_week',
    'processed_season_week',
    'last_league_summary',
    '_daily_xp_date',
    '_daily_xp_earned',
    '_claimed_quests_date',
    '_claimed_quest_ids',
    '_weekly_workouts_key',
    '_weekly_workouts_count',
    '_claimed_goal_keys',
    '_ad_rewards_date',
    '_ad_rewards_count',
    '_pro_freezes_month',
    'last_completion_date',
    'lost_streak_count',
    'streak_lost_at',
    'week_start_date',
    'total_workouts_completed',
    'total_seconds_spent',
    'completed_lesson_ids',
    'active_wager',
    'early_bird_chest',
    'night_owl_chest',
    'claimed_achievement_tiers',
    'claimed_course_chest_ids',
    'monthly_quest_progress',
    'unlocked_monthly_badges',
    'streak_society_unlocked',
  };

  static const Set<String> _validDivisions = {
    'bronze',
    'silver',
    'gold',
    'sapphire',
    'diamond',
  };

  static String safeUserName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'Атлет';
    return trimmed.length > 30 ? trimmed.substring(0, 30) : trimmed;
  }

  static String safeDivision(String raw) =>
      _validDivisions.contains(raw) ? raw : 'bronze';

  /// Собирает безопасный клиентский payload для `users/{uid}`, совместимый с `firestore.rules`.
  static Map<String, dynamic> buildClientCloudPayload(
    StreakState s, {
    required bool isCreate,
    bool includeEconomy = false,
  }) {
    final data = Map<String, dynamic>.from(s.toJson());
    data.remove('is_pro');
    data.remove('pro_updated_at');
    // Локальные поля UI и оффлайн-снапшота не отправляются на сервер.
    data.remove('seen_league_summary_week');
    data.remove('pending_league_week');
    data.remove('pending_league_xp');
    data.remove('pending_league_division');

    if (!includeEconomy) {
      for (final field in serverEconomyFields) {
        data.remove(field);
      }
    }

    data['user_name'] = safeUserName(s.userName);

    if (includeEconomy) {
      data['xp'] = s.xp.clamp(0, 10000000);
      data['weekly_xp'] = s.weeklyXp.clamp(0, 1000000);
      data['crystals'] = s.crystals.clamp(0, 1000000);
      data['streak_count'] = s.streakCount.clamp(0, 10000);
      data['max_streak'] = s.maxStreak.clamp(0, 10000);
      data['streak_freezes'] = s.streakFreezes.clamp(0, 99);
      data['has_xp_boost'] = s.hasXpBoost;
      data['league_division'] = safeDivision(s.leagueDivision);
      if (s.seasonWeek.isNotEmpty) {
        data['season_week'] = s.seasonWeek;
      }
      if (s.processedSeasonWeek.isNotEmpty) {
        data['processed_season_week'] = s.processedSeasonWeek;
      }
      if (s.lastLeagueSummary != null) {
        data['last_league_summary'] = s.lastLeagueSummary!.toJson();
      }
    } else if (isCreate) {
      data['xp'] = 0;
      data['weekly_xp'] = 0;
      data['crystals'] = 0;
      data['streak_count'] = 0;
      data['max_streak'] = 0;
      data['streak_freezes'] = 1;
      data['has_xp_boost'] = false;
      data['league_division'] = 'bronze';
    }
    return data;
  }

  /// Определяет источник истины при синхронизации: серверный timestamp `updated_at`
  /// имеет приоритет (если нет более свежей локальной оффлайн-тренировки).
  static bool shouldPreferCloud({
    required StreakState local,
    required StreakState cloud,
    DateTime? cloudUpdatedAt,
  }) {
    final localLast = local.lastCompletionDate;
    final cloudLast = cloud.lastCompletionDate;

    if (cloudUpdatedAt != null) {
      if (localLast == null || !localLast.isAfter(cloudUpdatedAt)) {
        return true;
      }
    }

    if (cloudLast != null && localLast != null) {
      if (cloudLast.isAfter(localLast)) return true;
      if (localLast.isAfter(cloudLast)) return false;
      return cloud.xp >= local.xp;
    }
    if (cloudLast != null) return true;
    if (localLast != null) return false;
    return cloud.xp >= local.xp;
  }

  static DateTime? parseCloudTimestamp(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is String) return DateTime.tryParse(raw);
    return null;
  }

  /// Best-effort read of the current user's cloud backup for Keystore/storage recovery.
  /// Returns `null` when Firebase is unavailable, signed out, offline, or no document exists.
  static Future<StreakState?> tryFetchCurrentUserState() async {
    if (Firebase.apps.isEmpty) return null;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      if (!doc.exists || doc.data() == null) return null;
      return StreakState.fromJson(doc.data()!);
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'StreakCloudSync.tryFetchCurrentUserState',
      );
      return null;
    }
  }

  /// Собирает payload для документа `leaderboard/{uid}` (включая опциональные рамку и титул).
  static Map<String, dynamic> buildLeaderboardPayload(
    StreakState state, {
    AvatarRecord? avatarRecord,
    bool includeServerTimestamp = true,
  }) {
    final frameId = state.equippedFrameId?.trim();
    final badgeId = state.equippedBadgeId?.trim();
    final lbData = <String, dynamic>{
      'user_name': safeUserName(state.userName),
      'xp': state.xp.clamp(0, 10000000),
      'weekly_xp': state.weeklyXp.clamp(0, 1000000),
      'avatar_index': state.avatarIndex.clamp(0, 20),
      'division': safeDivision(state.leagueDivision),
      if (state.seasonWeek.isNotEmpty) 'season_week': state.seasonWeek,
      if (state.processedSeasonWeek.isNotEmpty)
        'processed_season_week': state.processedSeasonWeek,
      'equipped_frame_id':
          (frameId != null && frameId.isNotEmpty) ? frameId : FieldValue.delete(),
      'equipped_badge_id':
          (badgeId != null && badgeId.isNotEmpty) ? badgeId : FieldValue.delete(),
      if (includeServerTimestamp) 'updated_at': FieldValue.serverTimestamp(),
    };
    if (avatarRecord != null) {
      lbData.addAll(buildAvatarFirestorePatch(avatarRecord, isCreate: false));
    }
    return lbData;
  }

  static Future<void> pushToCloud({
    required StreakState state,
    required StreakRepository repo,
    AvatarRecord? avatarRecord,
  }) async {
    if (Firebase.apps.isEmpty) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    // Локальные данные принадлежат другому аккаунту — в облако не пишем,
    // пока loadFromCloud не разберётся со сменой аккаунта.
    final owner = await repo.readLastOwner();
    if (owner != null && owner != user.uid) {
      ErrorReporter.log(
        'saveAll: локальные данные другого аккаунта, облако пропущено',
      );
      return;
    }
    if (owner == null) await repo.writeLastOwner(user.uid);

    final sparkDirectSync = !BackendService.useCloudFunctions;
    final userRef =
        FirebaseFirestore.instance.collection('users').doc(user.uid);
    final updateData = buildClientCloudPayload(
      state,
      isCreate: false,
      includeEconomy: sparkDirectSync,
    )..['updated_at'] = FieldValue.serverTimestamp();
    if (avatarRecord != null) {
      updateData.addAll(buildAvatarFirestorePatch(avatarRecord, isCreate: false));
    }

    try {
      await userRef.update(updateData);
    } on FirebaseException catch (e, stack) {
      if (e.code == 'not-found') {
        try {
          final createData = buildClientCloudPayload(
            state,
            isCreate: true,
            includeEconomy: sparkDirectSync,
          )..['updated_at'] = FieldValue.serverTimestamp();
          if (avatarRecord != null) {
            createData.addAll(
              buildAvatarFirestorePatch(avatarRecord, isCreate: true),
            );
          }
          await userRef.set(createData);
        } catch (createErr, createStack) {
          ErrorReporter.record(
            createErr,
            createStack,
            reason: 'StreakCloudSync.createUser',
          );
        }
      } else {
        ErrorReporter.record(
          e,
          stack,
          reason: 'StreakCloudSync.updateUser(${e.code})',
        );
      }
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'StreakCloudSync.pushToCloud');
    }

    if (sparkDirectSync) {
      try {
        final lbRef =
            FirebaseFirestore.instance.collection('leaderboard').doc(user.uid);
        final lbData = buildLeaderboardPayload(
          state,
          avatarRecord: avatarRecord,
        );
        await lbRef.set(lbData, SetOptions(merge: true));
      } catch (e, stack) {
        ErrorReporter.record(
          e,
          stack,
          reason: 'StreakCloudSync.updateLeaderboard',
        );
      }
    }
  }

  /// Загружает профиль из Firestore, разрешает конфликты и при смене аккаунта
  /// сохраняет локальный бэкап предыдущего владельца.
  static Future<bool> loadFromCloud({
    required StreakRepository repo,
    required StreakState Function() getCurrentState,
    required void Function(StreakState next) setState,
    required void Function() onCheckWeekReset,
    required Future<void> Function() onPersistLocal,
    required Future<void> Function() onPushCloud,
    Future<void> Function({
      required String uid,
      String? cloudB64,
      String? cloudMime,
      DateTime? cloudUpdatedAt,
    })? onCloudAvatarData,
  }) async {
    if (Firebase.apps.isEmpty) return false;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;

    var switchedAccount = false;
    try {
      final owner = await repo.readLastOwner();
      if (owner != null && owner != user.uid) {
        // Вход под другим аккаунтом: не переносим чужой прогресс.
        await repo.writePrevOwnerBackup();
        setState(const StreakState());
        await repo.writeLastOwner(user.uid);
        switchedAccount = true;
      } else if (owner == null) {
        await repo.writeLastOwner(user.uid);
      }

      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();

      if (!doc.exists || doc.data() == null) {
        await onPersistLocal();
        await onPushCloud();
        return switchedAccount;
      }

      final cloudData = doc.data()!;
      if (onCloudAvatarData != null) {
        await onCloudAvatarData(
          uid: user.uid,
          cloudB64: cloudData['avatar_b64'] as String?,
          cloudMime: cloudData['avatar_mime'] as String?,
          cloudUpdatedAt: AvatarRecord.parseTimestamp(
            cloudData['avatar_updated_at'],
          ),
        );
      }
      final cloudState = StreakState.fromJson(cloudData);
      final cloudUpdatedAt = parseCloudTimestamp(cloudData['updated_at']);
      final current = getCurrentState();

      final useCloud = switchedAccount ||
          shouldPreferCloud(
            local: current,
            cloud: cloudState,
            cloudUpdatedAt: cloudUpdatedAt,
          );

      if (useCloud) {
        final mergedClaimedTiers = <String, int>{
          ...cloudState.claimedAchievementTiers,
        };
        for (final entry in current.claimedAchievementTiers.entries) {
          final existing = mergedClaimedTiers[entry.key] ?? 0;
          if (entry.value > existing) {
            mergedClaimedTiers[entry.key] = entry.value;
          }
        }
        final mergedMonthlyBadges = {
          ...cloudState.unlockedMonthlyBadges,
          ...current.unlockedMonthlyBadges,
        }.toList()
          ..sort();
        setState(
          streak_society_logic.syncStreakSocietyRewards(
            achievement_tier_logic.migrateAchievementState(
              cloudState.copyWith(
                unlockedAchievements: {
                  ...cloudState.unlockedAchievements,
                  ...current.unlockedAchievements,
                },
                regularUnlocked: {
                  ...cloudState.regularUnlocked,
                  ...current.regularUnlocked,
                },
                completedLessonIds: {
                  ...cloudState.completedLessonIds,
                  ...current.completedLessonIds,
                },
                ownedCosmetics: {
                  ...cloudState.ownedCosmetics,
                  ...current.ownedCosmetics,
                }.toList(),
                ownedIconSkinIds: {
                  ...cloudState.ownedIconSkinIds,
                  ...current.ownedIconSkinIds,
                }.toList(),
                claimedCourseChestIds: {
                  ...cloudState.claimedCourseChestIds,
                  ...current.claimedCourseChestIds,
                },
                claimedAchievementTiers: mergedClaimedTiers,
                unlockedMonthlyBadges: mergedMonthlyBadges,
                streakSocietyUnlocked: cloudState.streakSocietyUnlocked ||
                    current.streakSocietyUnlocked,
                totalQuestsCompleted: math.max(
                  cloudState.totalQuestsCompleted,
                  current.totalQuestsCompleted,
                ),
                highestLeagueDivision: math.max(
                  cloudState.highestLeagueDivision,
                  current.highestLeagueDivision,
                ),
                leaguePodiums: math.max(
                  cloudState.leaguePodiums,
                  current.leaguePodiums,
                ),
                morningEveningWorkoutsCount: math.max(
                  cloudState.morningEveningWorkoutsCount,
                  current.morningEveningWorkoutsCount,
                ),
              ),
            ),
          ),
        );
      }

      onCheckWeekReset();
      await onPersistLocal();
      await onPushCloud();
      ErrorReporter.log(
        'Синхронизация завершена. Источник: ${useCloud ? 'облако' : 'локально'}',
      );
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'StreakCloudSync.loadFromCloud');
    }
    return switchedAccount;
  }
}
