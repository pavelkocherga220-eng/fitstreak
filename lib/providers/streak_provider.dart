import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show PlatformDispatcher, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/store_config.dart';
import '../l10n/app_strings.dart';
import '../logic/achievement_tier_logic.dart' as achievement_tier_logic;
import '../logic/goal_logic.dart' as goal_logic;
import '../logic/league_engine.dart' as league_engine;
import '../logic/monthly_challenge_logic.dart' as monthly_logic;
import '../logic/notification_phrases.dart';
import '../logic/quest_logic.dart' as quest_logic;
import '../logic/streak_logic.dart' as logic;
import '../logic/streak_society_logic.dart' as streak_society_logic;
import '../logic/wager_and_timed_chests_logic.dart' as wager_logic;
import '../logic/workout_session_logic.dart' as session_logic;
import '../models/achievement.dart';
import '../models/achievement_tier.dart';
import '../models/cosmetic_item.dart';
import '../models/course_chest.dart';
import '../models/custom_interval.dart';
import '../models/daily_quest.dart';
import '../models/goal_config.dart';
import '../models/league_division.dart';
import '../models/streak_state.dart';
import '../models/streak_wager.dart';
import '../models/user_profile.dart';
import '../models/workout_effort.dart';
import '../models/workout_note.dart';
import '../models/workout_session.dart';
import '../services/analytics_service.dart';
import '../services/avatar_service.dart';
import '../services/backend_service.dart';
import '../services/error_reporter.dart';
import '../services/home_widget_sync_service.dart';
import '../services/notification_service.dart';
import '../services/remote_config_service.dart';
import '../services/review_service.dart';
import '../services/storage_service.dart';
import '../services/streak_repository.dart';
import '../services/subscription_service.dart';
import 'streak_cloud_sync.dart';

final streakProvider = NotifierProvider<StreakNotifier, StreakState>(
  StreakNotifier.new,
);

/// true, если локальные данные не удалось прочитать (сохранение заблокировано).
final loadFailedProvider = StateProvider<bool>((ref) => false);

/// Инкрементируется при отказе мутатора в режиме `loadFailed` для показа уведомления в UI.
final storageActionRefusedProvider = StateProvider<int>((ref) => 0);

/// Инъектируемый шов чтения облачной копии пользователя для авто-восстановления при сбое Keystore.
final cloudStateFetcherProvider = Provider<Future<StreakState?> Function()>(
  (ref) => StreakCloudSync.tryFetchCurrentUserState,
);

class StreakNotifier extends Notifier<StreakState> {
  static const List<String> defaultWorkoutTypes = [
    'Силовая',
    'Кардио',
    'Йога',
    'Растяжка',
  ];

  StreakRepository get _repo => ref.read(streakRepositoryProvider);

  /// Максимум секунд, засчитываемых за одну тренировку (защита от «забытого» таймера).
  static const int maxWorkoutSeconds = logic.maxWorkoutSeconds;

  ({int gems, int xp})? _pendingAutoClaim;

  /// Возвращает и очищает сводку автоначисленных наград (или null).
  ({int gems, int xp})? takeAutoClaimed() {
    final r = _pendingAutoClaim;
    _pendingAutoClaim = null;
    return r;
  }

  bool _loadFailed = false;
  bool get loadFailed => _loadFailed;

  bool _loadStarted = false;
  final Completer<void> _ready = Completer<void>();
  Future<void> get ready => _loadStarted ? _ready.future : Future.value();

  // Синхронные re-entrancy guards для всех async-мутаторов экономики и состояния.
  bool _finishing = false;
  bool _deletingSession = false;
  bool _openingChest = false;
  bool _claimingCourseChest = false;
  bool _buyingItem = false;
  bool _repairingStreak = false;
  bool _grantingProFreezes = false;
  bool _claimingAdReward = false;
  bool _completingOnboarding = false;
  bool _claimingWeeklyGoal = false;
  bool _claimingMonthlyGoal = false;
  bool _claimingMonthlyChallenge = false;
  bool _claimingMilestone = false;
  bool _claimingAchievementTier = false;
  bool _settlingLeague = false;
  bool _startingWager = false;
  bool _claimingWager = false;
  bool _claimingTimedChest = false;
  String? _lastGrantedProFreezesMonth;

  Future<void> _awaitReadyIfLoading() async {
    if (_loadStarted && !_ready.isCompleted) {
      await ready;
    }
  }

  void _notifyLoadFailed() {
    ref.read(storageActionRefusedProvider.notifier).state++;
  }

  bool _guardWriteAllowed() {
    if (_loadFailed) {
      _notifyLoadFailed();
      return false;
    }
    return true;
  }

  bool _guardSyncWriteAllowed() {
    if (_loadStarted && !_ready.isCompleted) {
      return false;
    }
    return _guardWriteAllowed();
  }

  void _setLoadFailed(bool value) {
    _loadFailed = value;
    ref.read(loadFailedProvider.notifier).state = value;
  }

  final List<Achievement> achievements = session_logic.defaultAchievements;

  bool _disposed = false;

  List<AchievementTierProgress> get achievementTiers =>
      achievement_tier_logic.computeAllTrackProgress(state);

  @override
  StreakState build() {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      _cloudTimer?.cancel();
    });
    _loadData();
    return const StreakState();
  }

  List<String> get workoutTypes => [
    ...defaultWorkoutTypes,
    ...state.customWorkoutTypes,
  ];

  // ============================================================
  // НЕДЕЛЬНЫЙ СБРОС И УРОВНИ
  // ============================================================

  DateTime _currentWeekStart() => logic.weekStart(clock.now());

  void _checkWeekReset() {
    final now = clock.now();
    final nowUtc = now.toUtc();
    final currentWeek = logic.weekStart(now);
    final currentSeasonWeek = league_engine.utcSeasonWeekKey(nowUtc);

    final hasExistingSeason = state.seasonWeek.isNotEmpty;
    if (hasExistingSeason && state.seasonWeek != currentSeasonWeek) {
      final shouldSnapshot = state.pendingLeagueWeek == null &&
          state.processedSeasonWeek != state.seasonWeek &&
          state.weeklyXp > 0;
      state = state.copyWith(
        weeklyXp: 0,
        weekStartDate: currentWeek,
        seasonWeek: currentSeasonWeek,
        pendingLeagueWeek:
            shouldSnapshot ? state.seasonWeek : state.pendingLeagueWeek,
        pendingLeagueXp:
            shouldSnapshot ? state.weeklyXp : state.pendingLeagueXp,
        pendingLeagueDivision: shouldSnapshot
            ? state.leagueDivision
            : state.pendingLeagueDivision,
      );
      return;
    }

    if (!hasExistingSeason &&
        logic.needsWeekReset(state.weekStartDate, currentWeek)) {
      final savedStart = state.weekStartDate;
      final inferredOldSeason = savedStart != null
          ? league_engine.utcSeasonWeekKey(savedStart.toUtc())
          : '';
      final shouldSnapshot = savedStart != null &&
          inferredOldSeason.isNotEmpty &&
          inferredOldSeason != currentSeasonWeek &&
          state.pendingLeagueWeek == null &&
          state.processedSeasonWeek != inferredOldSeason &&
          state.weeklyXp > 0;
      state = state.copyWith(
        weeklyXp: 0,
        weekStartDate: currentWeek,
        seasonWeek: currentSeasonWeek,
        pendingLeagueWeek:
            shouldSnapshot ? inferredOldSeason : state.pendingLeagueWeek,
        pendingLeagueXp:
            shouldSnapshot ? state.weeklyXp : state.pendingLeagueXp,
        pendingLeagueDivision: shouldSnapshot
            ? state.leagueDivision
            : state.pendingLeagueDivision,
      );
      return;
    }

    if (!hasExistingSeason) {
      state = state.copyWith(
        seasonWeek: currentSeasonWeek,
        weekStartDate: state.weekStartDate ?? currentWeek,
      );
    }
  }

  /// Идемпотентно рассчитывает итоги завершённого UTC-сезона (Spark).
  /// Не трогает XP новой недели, набранный оффлайн в понедельник утром.
  Future<league_engine.LeagueSeasonSummary?> settlePendingLeagueSeason({
    List<league_engine.LeagueMember> finishedSeasonMembers = const [],
    String? userUid,
    bool useCloudFunctions = false,
  }) async {
    if (useCloudFunctions || _settlingLeague) return null;
    _settlingLeague = true;
    try {
      await _awaitReadyIfLoading();
      if (!_guardWriteAllowed()) return null;
      _checkWeekReset();

      final pendingWeek = state.pendingLeagueWeek;
      if (pendingWeek == null || pendingWeek.isEmpty) return null;

      // Идемпотентность: если сезон уже обработан, чистим зависший снапшот без повторной награды.
      if (state.processedSeasonWeek == pendingWeek ||
          state.lastLeagueSummary?.effectiveKey == pendingWeek) {
        state = state.copyWith(clearPendingLeague: true);
        await saveAll();
        return null;
      }

      final finishedXp = state.pendingLeagueXp ?? 0;
      final finishedDiv = state.pendingLeagueDivision ?? state.leagueDivision;
      if (finishedXp <= 0) {
        state = state.copyWith(
          processedSeasonWeek: pendingWeek,
          clearPendingLeague: true,
        );
        await saveAll();
        return null;
      }

      final summary = league_engine.computeUserSeasonSettlement(
        seasonWeek: pendingWeek,
        divisionId: finishedDiv,
        userWeeklyXp: finishedXp,
        userUid: userUid ?? 'local_user',
        userName: state.userName,
        realMembersFromFinishedSeason: finishedSeasonMembers,
        settledAtUtc: clock.now().toUtc(),
      );

      final nextHighestDivision = math.max(
        state.highestLeagueDivision,
        math.max(
          LeagueDivision.fromId(summary.previousDivision).index,
          LeagueDivision.fromId(summary.newDivision).index,
        ),
      );
      final podiumDelta =
          (summary.rank <= 3 && summary.weeklyXp > 0) ? 1 : 0;

      state = state.copyWith(
        leagueDivision: summary.newDivision,
        crystals: (state.crystals + summary.rewardCrystals).clamp(0, 1000000),
        processedSeasonWeek: pendingWeek,
        lastLeagueSummary: summary,
        clearPendingLeague: true,
        highestLeagueDivision: nextHighestDivision,
        leaguePodiums: state.leaguePodiums + podiumDelta,
      );
      await saveAll();
      return summary;
    } finally {
      _settlingLeague = false;
    }
  }

  /// Помечает итоги последнего сезона как просмотренные (убирает бейдж вкладки «Лига»).
  Future<void> markLeagueSummarySeen() async {
    await _awaitReadyIfLoading();
    if (!_guardWriteAllowed()) return;
    final summary = state.lastLeagueSummary;
    if (summary == null) return;
    if (state.seenLeagueSummaryWeek == summary.effectiveKey) return;
    state = state.copyWith(seenLeagueSummaryWeek: summary.effectiveKey);
    await saveAll();
  }

  ({int level, int currentXp, int requiredXp}) get levelInfo =>
      logic.levelFromXp(state.xp);

  int get level => levelInfo.level;
  int get currentLevelXp => levelInfo.currentXp;
  int get requiredLevelXp => levelInfo.requiredXp;
  double get levelProgress => currentLevelXp / requiredLevelXp;

  // ============================================================
  // ЗАГРУЗКА И СОХРАНЕНИЕ
  // ============================================================

  Future<void> _loadData() async {
    _loadStarted = true;
    try {
      await _loadDataImpl();
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'StreakNotifier._loadData');
      await _attemptCloudRecovery();
      _setLoadFailed(true);
    } finally {
      if (!_ready.isCompleted) _ready.complete();
    }
  }

  Future<bool> _attemptCloudRecovery() async {
    try {
      final cloudState = await ref.read(cloudStateFetcherProvider)();
      if (cloudState != null) {
        state = cloudState;
        return true;
      }
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'StreakNotifier._attemptCloudRecovery',
      );
    }
    return false;
  }

  /// Повторно пытается открыть хранилище и загрузить данные; при неудаче пытается
  /// подтянуть облачную копию в память без перезаписи локального файла.
  Future<bool> retryLoadAndRecover() async {
    await _awaitReadyIfLoading();
    try {
      final raw = await _repo.readRawState();
      if (raw == null) {
        _setLoadFailed(false);
        return true;
      }
      final data = Map<String, dynamic>.from(raw);
      final loaded = StreakState.fromJson(data);
      final migrated = streak_society_logic.syncStreakSocietyRewards(
        achievement_tier_logic.migrateAchievementState(loaded),
        now: clock.now(),
      );
      final didMigrate = !achievement_tier_logic
          .hasSameAchievementMigrationState(loaded, migrated);
      state = migrated;
      _setLoadFailed(false);
      _checkWeekReset();
      if (didMigrate) {
        await _saveAllUnlocked(cloud: false);
      }
      await _processGapIfNeeded(unlockedSave: true);
      await _generateDailyQuests(unlockedSave: true);
      return true;
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'StreakNotifier.retryLoadAndRecover',
      );
      await _attemptCloudRecovery();
      _setLoadFailed(true);
      return false;
    }
  }

  Future<void> _loadDataImpl() async {
    final raw = await _repo.readRawState();
    if (raw == null) {
      _setLoadFailed(false);
      await _processGapIfNeeded(unlockedSave: true);
      await _generateDailyQuests(unlockedSave: true);
      return;
    }

    var didMigrateOnLoad = false;
    try {
      final data = Map<String, dynamic>.from(raw);
      final loaded = StreakState.fromJson(data);
      final migrated = streak_society_logic.syncStreakSocietyRewards(
        achievement_tier_logic.migrateAchievementState(loaded),
        now: clock.now(),
      );
      final didMigrateAchievements = !achievement_tier_logic
          .hasSameAchievementMigrationState(loaded, migrated);
      final didMigrateStreakSociety =
          loaded.streakSocietyUnlocked != migrated.streakSocietyUnlocked ||
          loaded.ownedCosmetics.length != migrated.ownedCosmetics.length ||
          loaded.ownedIconSkinIds.length != migrated.ownedIconSkinIds.length;
      didMigrateOnLoad = didMigrateAchievements || didMigrateStreakSociety;
      state = migrated;
      _setLoadFailed(false);
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'StreakNotifier._loadDataImpl');
      await _repo.writeBackupState(raw);
      _setLoadFailed(true);
      return;
    }

    _checkWeekReset();
    if (didMigrateOnLoad) {
      await _saveAllUnlocked(cloud: false);
    }
    await _migrateLegacyEffortsIfNeeded();
    await _processGapIfNeeded(unlockedSave: true);
    await _generateDailyQuests(unlockedSave: true);
  }

  Future<void> _migrateLegacyEffortsIfNeeded() async {
    if (state.recentEfforts.isNotEmpty) return;
    final legacy = await EffortTracker.loadRecent();
    if (legacy.isEmpty) return;
    state = state.copyWith(recentEfforts: legacy);
    await _saveAllUnlocked(cloud: false);
    await EffortTracker.clearLegacyStorage();
  }

  /// Вызывается из `MainShell` при возврате приложения (`AppLifecycleState.resumed`).
  Future<void> reloadState() async {
    await _awaitReadyIfLoading();
    if (_loadFailed) return;

    final raw = await _repo.readRawState();
    if (raw == null) return;

    try {
      final data = Map<String, dynamic>.from(raw);
      final loaded = StreakState.fromJson(data);
      final migrated = streak_society_logic.syncStreakSocietyRewards(
        achievement_tier_logic.migrateAchievementState(loaded),
        now: clock.now(),
      );
      final didMigrateAchievements = !achievement_tier_logic
          .hasSameAchievementMigrationState(loaded, migrated);
      final didMigrateStreakSociety =
          loaded.streakSocietyUnlocked != migrated.streakSocietyUnlocked ||
          loaded.ownedCosmetics.length != migrated.ownedCosmetics.length ||
          loaded.ownedIconSkinIds.length != migrated.ownedIconSkinIds.length;
      state = migrated;
      _checkWeekReset();
      if (didMigrateAchievements || didMigrateStreakSociety) {
        await _saveAllUnlocked(cloud: false);
      }
      await _processGapIfNeeded();
      await _generateDailyQuests();
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'StreakNotifier.reloadState');
    }
  }

  Timer? _cloudTimer;
  static const _cloudDelay = Duration(seconds: 2);

  Future<void> _saveAllUnlocked({bool cloud = true}) async {
    if (_loadFailed) {
      ErrorReporter.log(
        'saveAll заблокирован: предыдущая загрузка упала. Сырые данные в fitstreak_data_backup',
      );
      return;
    }

    await _repo.writeStateWithBackup(state.toJson());
    if (!cloud || _disposed) return;
    _cloudTimer?.cancel();
    _cloudTimer = Timer(_cloudDelay, _pushToCloud);
  }

  /// Локально сохраняем сразу, в облако — не чаще раза в пару секунд.
  Future<void> saveAll({bool cloud = true}) async {
    if (_loadStarted && !_ready.isCompleted) {
      await ready;
    }
    await _saveAllUnlocked(cloud: cloud);
  }

  /// Немедленно отправляет отложенные изменения при сворачивании приложения.
  Future<void> flushCloud() async {
    await BackendService.flushQueue();
    if (_cloudTimer == null || !_cloudTimer!.isActive) return;
    _cloudTimer!.cancel();
    await _pushToCloud();
  }

  static const Set<String> serverEconomyFields =
      StreakCloudSync.serverEconomyFields;

  static Map<String, dynamic> buildClientCloudPayload(
    StreakState s, {
    required bool isCreate,
    bool includeEconomy = false,
  }) => StreakCloudSync.buildClientCloudPayload(
    s,
    isCreate: isCreate,
    includeEconomy: includeEconomy,
  );

  static bool shouldPreferCloud({
    required StreakState local,
    required StreakState cloud,
    DateTime? cloudUpdatedAt,
  }) => StreakCloudSync.shouldPreferCloud(
    local: local,
    cloud: cloud,
    cloudUpdatedAt: cloudUpdatedAt,
  );

  Future<void> _pushToCloud() async {
    if (_loadFailed || _disposed) return;
    final avatarRecord = ref.read(userAvatarProvider);
    await StreakCloudSync.pushToCloud(
      state: state,
      repo: _repo,
      avatarRecord: avatarRecord,
    );
  }

  /// Возвращает true, если локальные данные принадлежали другому аккаунту
  /// и были заменены (их копия сохранена в ключе `fitstreak_data_prev_owner`).
  Future<bool> loadFromCloud() async {
    await _awaitReadyIfLoading();
    if (!_guardWriteAllowed()) return false;
    return StreakCloudSync.loadFromCloud(
      repo: _repo,
      getCurrentState: () => state,
      setState: (next) => state = next,
      onCheckWeekReset: _checkWeekReset,
      onPersistLocal: () => saveAll(cloud: false),
      onPushCloud: _pushToCloud,
      onCloudAvatarData: ({
        required String uid,
        String? cloudB64,
        String? cloudMime,
        DateTime? cloudUpdatedAt,
      }) => ref.read(userAvatarProvider.notifier).reconcileWithCloud(
        uid: uid,
        cloudB64: cloudB64,
        cloudMime: cloudMime,
        cloudUpdatedAt: cloudUpdatedAt,
      ),
    );
  }

  // ============================================================
  // СТРИКИ И ЗАМОРОЗКИ
  // ============================================================

  void processGapIfNeeded() {
    unawaited(_processGapIfNeededChecked());
  }

  Future<void> _processGapIfNeededChecked() async {
    await _awaitReadyIfLoading();
    if (!_guardWriteAllowed()) return;
    await _processGapIfNeeded();
  }

  Future<void> _processGapIfNeeded({
    bool unlockedSave = false,
    bool persist = true,
  }) async {
    final now = clock.now();
    DateTime dateOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);
    final today = dateOnly(now);

    if (state.lastCompletionDate == null) {
      final currentWager = state.activeWager;
      if (currentWager != null && currentWager.isActive) {
        final nextWager = wager_logic.evaluateWagerOnGapOrFreeze(
          wager: currentWager,
          now: now,
          gapMissed: 0,
          freezesBefore: state.streakFreezes,
          freezesAfter: state.streakFreezes,
          streakLost: false,
        );
        if (nextWager.status != currentWager.status) {
          state = state.copyWith(activeWager: nextWager);
          if (persist) {
            if (unlockedSave) {
              await _saveAllUnlocked();
            } else {
              await saveAll();
            }
          }
        }
      }
      return;
    }

    final freezesBefore = state.streakFreezes;
    final gap = state.goalConfig.streakMode == StreakMode.weekly
        ? goal_logic.processWeeklyStreakGap(
            sessions: state.sessions,
            lastCompletion: state.lastCompletionDate!,
            lastGapProcessed: state.lastGapProcessedDate,
            now: now,
            streak: state.streakCount,
            freezes: state.streakFreezes,
            weeklyWorkoutsTarget: state.goalConfig.weeklyWorkoutsTarget,
          )
        : logic.processGap(
            lastCompletion: state.lastCompletionDate!,
            lastGapProcessed: state.lastGapProcessedDate,
            now: now,
            streak: state.streakCount,
            freezes: state.streakFreezes,
          );

    final currentWager = state.activeWager;
    final nextWager = (currentWager != null && currentWager.isActive)
        ? wager_logic.evaluateWagerOnGapOrFreeze(
            wager: currentWager,
            now: now,
            gapMissed: gap.missed,
            freezesBefore: freezesBefore,
            freezesAfter: gap.freezes,
            streakLost: gap.streakLost,
          )
        : currentWager;
    final wagerChanged =
        currentWager != null && nextWager?.status != currentWager.status;

    if (gap.missed > 0 || wagerChanged) {
      final newPlanned = Map<int, String>.from(state.plannedWorkouts);
      if (gap.streakLost) newPlanned.clear();

      final freezeConsumed = gap.missed > 0 && gap.freezes < freezesBefore;
      final freezeYesterdayUtc = DateTime.utc(now.year, now.month, now.day - 1);

      final prevStreak = state.streakCount;
      if (gap.streakLost && prevStreak > 0) {
        unawaited(AnalyticsService.logStreakLost(lostStreak: prevStreak));
      }
      state = state.copyWith(
        streakCount: gap.missed > 0 ? gap.streak : state.streakCount,
        streakFreezes: gap.missed > 0 ? gap.freezes : state.streakFreezes,
        plannedWorkouts: newPlanned,
        lastGapProcessedDate: today,
        lastFreezeUsedDate:
            freezeConsumed ? freezeYesterdayUtc : state.lastFreezeUsedDate,
        todayWorkoutsCount: gap.missed > 0 ? 0 : state.todayWorkoutsCount,
        lostStreakCount: (gap.streakLost && prevStreak > 0)
            ? prevStreak
            : state.lostStreakCount,
        streakLostAt: (gap.streakLost && prevStreak > 0)
            ? now
            : state.streakLostAt,
        activeWager: nextWager,
      );
      if (persist) {
        if (unlockedSave) {
          await _saveAllUnlocked();
        } else {
          await saveAll();
        }
      }
    } else if (state.lastGapProcessedDate == null ||
        !dateOnly(state.lastGapProcessedDate!).isAtSameMomentAs(today)) {
      state = state.copyWith(lastGapProcessedDate: today);
      if (persist) {
        if (unlockedSave) {
          await _saveAllUnlocked();
        } else {
          await saveAll();
        }
      }
    }
  }

  // ============================================================
  // КВЕСТЫ
  // ============================================================

  void generateDailyQuests({bool syncCloud = true}) {
    unawaited(_generateDailyQuestsChecked(syncCloud: syncCloud));
  }

  Future<void> _generateDailyQuestsChecked({bool syncCloud = true}) async {
    await _awaitReadyIfLoading();
    if (!_guardWriteAllowed()) return;
    await _generateDailyQuests(syncCloud: syncCloud);
  }

  Future<void> _generateDailyQuests({
    bool syncCloud = true,
    bool unlockedSave = false,
  }) async {
    final now = clock.now();
    final todayStr = '${now.year}-${now.month}-${now.day}';
    if (state.questDate == todayStr && state.dailyQuests.length == 3) return;

    final newQuests = quest_logic.generateDailyQuests(
      workoutTypes: workoutTypes,
    );
    final auto = quest_logic.collectUnclaimedChestRewards(state.dailyQuests);
    if (auto.gems > 0 || auto.xp > 0) {
      final prev = _pendingAutoClaim;
      _pendingAutoClaim = (
        gems: auto.gems + (prev?.gems ?? 0),
        xp: auto.xp + (prev?.xp ?? 0),
      );
    }

    state = state.copyWith(
      questDate: todayStr,
      dailyQuests: newQuests,
      crystals: state.crystals + auto.gems,
      xp: state.xp + auto.xp,
      weeklyXp: state.weeklyXp + auto.xp,
    );
    if (unlockedSave) {
      await _saveAllUnlocked(cloud: syncCloud);
    } else {
      await saveAll(cloud: syncCloud);
    }
  }

  void evaluateQuests({
    bool completedLesson = false,
    bool skippedAnyStep = false,
    bool persist = true,
  }) {
    if (!_guardSyncWriteAllowed()) return;
    final prevCompleted =
        state.dailyQuests.where((q) => q.isCompleted).length;
    final result = quest_logic.evaluateDailyQuests(
      quests: state.dailyQuests,
      sessions: state.sessions,
      now: clock.now(),
      completedLesson: completedLesson,
      skippedAnyStep: skippedAnyStep,
    );
    if (result.changed) {
      final nextCompleted =
          result.quests.where((q) => q.isCompleted).length;
      final delta = (nextCompleted - prevCompleted).clamp(0, 10);
      final now = clock.now();
      state = state.copyWith(
        dailyQuests: result.quests,
        totalQuestsCompleted: state.totalQuestsCompleted + delta,
        monthlyQuestProgress: delta > 0
            ? monthly_logic.recordCompletedDailyQuests(
                state.monthlyQuestProgress,
                delta,
                now,
                unlockedMonthlyBadges: state.unlockedMonthlyBadges,
              )
            : state.monthlyQuestProgress,
      );
      if (persist) {
        saveAll();
      }
    }
  }

  // ============================================================
  // ЗАВЕРШЕНИЕ И УДАЛЕНИЕ ТРЕНИРОВОК
  // ============================================================

  Future<({bool leveledUp, List<Achievement> newAchievements, bool boostApplied})>
  finishWorkout(
    int seconds,
    String note, {
    required String type,
    bool isLesson = false,
    bool skippedAnyStep = false,
    String? title,
    String? lessonId,
    String? courseId,
    int laps = 1,
    List<String> exerciseIds = const [],
  }) async {
    const empty = (
      leveledUp: false,
      newAchievements: <Achievement>[],
      boostApplied: false,
    );
    if (_finishing || seconds < 10) return empty;
    _finishing = true;
    try {
      await _awaitReadyIfLoading();
      if (!_guardWriteAllowed()) return empty;
      _checkWeekReset();
      await _processGapIfNeeded(persist: false);
      final oldLevel = level;
      final now = clock.now();

      final outcome = session_logic.applyFinishedWorkout(
        state: state,
        seconds: seconds,
        note: note,
        type: type,
        now: now,
        weekStart: _currentWeekStart(),
        title: title,
        lessonId: lessonId,
        courseId: courseId,
        laps: laps,
        exerciseIds: exerciseIds,
      );
      final nextWager = outcome.state.activeWager != null
          ? wager_logic.advanceWagerAfterWorkout(
              wager: outcome.state.activeWager!,
              updatedState: outcome.state,
              now: now,
            )
          : null;
      final nextTimedChests = wager_logic.unlockTimedChestForWorkout(
        now: now,
        currentEarlyBird: outcome.state.earlyBirdChest,
        currentNightOwl: outcome.state.nightOwlChest,
      );
      state = streak_society_logic.syncStreakSocietyRewards(
        outcome.state.copyWith(
          activeWager: nextWager,
          earlyBirdChest: nextTimedChests.earlyBirdChest,
          nightOwlChest: nextTimedChests.nightOwlChest,
        ),
        now: now,
      );

      evaluateQuests(
        completedLesson: isLesson,
        skippedAnyStep: skippedAnyStep,
        persist: false,
      );

      final achOutcome = session_logic.evaluateAchievements(
        state: state,
        achievements: achievements,
        now: now,
      );
      state = state.copyWith(
        regularUnlocked: achOutcome.regularUnlocked,
        unlockedAchievements: achOutcome.secretUnlocked,
      );

      await saveAll();
      unawaited(
        BackendService.completeWorkout(
          seconds: seconds.clamp(0, maxWorkoutSeconds),
          type: type,
          lessonId: lessonId,
        ),
      );
      unawaited(
        ReviewService.maybeRequestReview(
          state.totalWorkoutsCompleted,
          storeConfig: ref.read(storeConfigProvider),
        ),
      );
      if (!kIsWeb) {
        try {
          final isEn =
              (ref.read(localeProvider)?.languageCode ??
                  PlatformDispatcher.instance.locale.languageCode) ==
              'en';
          await scheduleRemindersForState(
            state,
            isEn: isEn,
            skipToday: true,
            hasProAccess: ref.read(hasProAccessProvider),
          );
        } catch (e, stack) {
          ErrorReporter.record(
            e,
            stack,
            reason: 'StreakNotifier.finishWorkout.scheduleReminders',
          );
        }
      }
      return (
        leveledUp: level > oldLevel,
        newAchievements: achOutcome.newlyUnlocked,
        boostApplied: outcome.boostApplied,
      );
    } finally {
      _finishing = false;
    }
  }

  /// Идемпотентно добавляет или обновляет заметку к уже сохранённой тренировке.
  Future<void> updateSessionNote(String sessionId, String note) async {
    await _awaitReadyIfLoading();
    if (!_guardWriteAllowed()) return;
    final trimmed = note.trim();
    if (trimmed.isEmpty) return;
    final idx = state.sessions.indexWhere((s) => s.id == sessionId);
    if (idx == -1) return;
    final target = state.sessions[idx];
    if (target.note == trimmed) return;

    final updatedSession = WorkoutSession(
      id: target.id,
      date: target.date,
      type: target.type,
      durationSeconds: target.durationSeconds,
      title: target.title,
      lessonId: target.lessonId,
      courseId: target.courseId,
      xpEarned: target.xpEarned,
      laps: target.laps,
      exerciseIds: target.exerciseIds,
      note: trimmed,
    );
    final nextSessions = [...state.sessions]..[idx] = updatedSession;

    final noteIdx = state.notes.indexWhere(
      (n) => n.date == target.date && n.type == target.type,
    );
    final nextNote = WorkoutNote(
      type: target.type,
      text: trimmed,
      date: target.date,
    );
    final nextNotes = [...state.notes];
    if (noteIdx >= 0) {
      nextNotes[noteIdx] = nextNote;
    } else {
      nextNotes.insert(0, nextNote);
    }

    state = state.copyWith(sessions: nextSessions, notes: nextNotes);
    await saveAll();
  }

  /// Удаляет ошибочную запись тренировки из истории и пересчитывает статистику.
  Future<void> deleteSession(WorkoutSession target) async {
    if (_deletingSession) return;
    _deletingSession = true;
    try {
      await _awaitReadyIfLoading();
      if (!_guardWriteAllowed()) return;
      final next = session_logic.applyDeletedSession(
        state: state,
        target: target,
        now: DateTime.now(),
        currentWeek: _currentWeekStart(),
        defaultWorkoutTypes: defaultWorkoutTypes,
      );
      if (next == null) return;
      state = next;
      await saveAll();
    } finally {
      _deletingSession = false;
    }
  }

  // ============================================================
  // СУНДУКИ, МАГАЗИН И РЕКЛАМА
  // ============================================================

  Future<({int gems, bool leveledUp})> openChest(DailyQuest quest) async {
    const empty = (gems: 0, leveledUp: false);
    if (_openingChest) return empty;
    _openingChest = true;
    try {
      // Inline check avoids an unnecessary microtask suspension when already loaded,
      // keeping `isRewardClaimed: true` synchronous against concurrent double-taps.
      if (_loadStarted && !_ready.isCompleted) {
        await ready;
      }
      if (!_guardWriteAllowed()) return empty;
      final current = state.dailyQuests
          .where((q) => q.id == quest.id)
          .firstOrNull;
      if (current == null ||
          !current.isCompleted ||
          current.chestRarity == null ||
          current.isRewardClaimed) {
        return empty;
      }

      final oldLevel = level;
      final gems = quest_logic.rollChestGems(current.chestRarity!);
      final updatedQuests = state.dailyQuests
          .map(
            (q) => q.id == current.id ? q.copyWith(isRewardClaimed: true) : q,
          )
          .toList();

      state = state.copyWith(
        dailyQuests: updatedQuests,
        crystals: state.crystals + gems,
        xp: state.xp + current.xpReward,
        weeklyXp: state.weeklyXp + current.xpReward,
      );
      final leveledUp = level > oldLevel;
      await saveAll();
      unawaited(
        BackendService.claimQuestChest(
          questId: current.id,
          rarity: current.chestRarity!.name,
          xpReward: current.xpReward,
        ),
      );
      unawaited(
        AnalyticsService.logChestOpened(chestType: current.chestRarity!.name),
      );
      return (gems: gems, leveledUp: leveledUp);
    } finally {
      _openingChest = false;
    }
  }

  /// Разово открывает промежуточный сундук карты курса (каждый 5-й урок)
  /// после завершения соответствующего урока, с синхронной защитой от повторного получения.
  Future<({int crystals, bool claimed})> claimCourseChest(
    CourseChest chest,
  ) async {
    const empty = (crystals: 0, claimed: false);
    if (_claimingCourseChest) return empty;
    _claimingCourseChest = true;
    try {
      if (_loadStarted && !_ready.isCompleted) {
        await ready;
      }
      if (!_guardWriteAllowed()) return empty;
      if (chest.milestoneIndex < 1) return empty;
      if (chest.id != buildCourseChestId(chest.courseId, chest.milestoneIndex)) {
        return empty;
      }
      final expectedReward = courseChestRewardForMilestone(chest.milestoneIndex);
      if (chest.rewardCrystals != expectedReward) return empty;
      if (state.claimedCourseChestIds.contains(chest.id)) return empty;
      if (!state.completedLessonIds.contains(chest.lessonId)) return empty;

      state = state.copyWith(
        crystals: state.crystals + expectedReward,
        claimedCourseChestIds: {...state.claimedCourseChestIds, chest.id},
      );
      await saveAll();
      unawaited(
        BackendService.claimCourseChest(
          courseId: chest.courseId,
          milestoneIndex: chest.milestoneIndex,
        ),
      );
      unawaited(
        AnalyticsService.logChestOpened(
          chestType: 'course_${chest.rarity.name}',
        ),
      );
      return (crystals: expectedReward, claimed: true);
    } finally {
      _claimingCourseChest = false;
    }
  }

  Future<bool> buyItem(String itemId) async {
    if (_buyingItem) return false;
    _buyingItem = true;
    try {
      await _awaitReadyIfLoading();
      if (!_guardWriteAllowed()) return false;
      final rc = RemoteConfigService.current;
      if (itemId == 'freeze') {
        final price = rc.freezePrice;
        final isRealPro =
            ref.read(storeConfigProvider).billingEnabled &&
            ref.read(subscriptionProvider).isPro;
        final cap = isRealPro ? logic.maxProFreezes : logic.maxFreeFreezes;
        if (state.crystals < price || state.streakFreezes >= cap) return false;
        state = state.copyWith(
          crystals: state.crystals - price,
          streakFreezes: state.streakFreezes + 1,
        );
        await saveAll();
        unawaited(BackendService.purchaseShopItem(itemId: itemId));
        return true;
      }

      if (itemId == 'xp_boost') {
        final price = rc.xpBoostPrice;
        final now = clock.now();
        if (state.crystals < price || state.isXpBoostActive(now)) return false;
        state = state.copyWith(
          crystals: state.crystals - price,
          hasXpBoost: true,
          xpBoostExpiresAt: now.add(logic.xpBoostDuration),
        );
        await saveAll();
        unawaited(BackendService.purchaseShopItem(itemId: itemId));
        return true;
      }

      final cosmetic = cosmeticById(itemId);
      if (cosmetic != null) {
        if (cosmetic.isFreeDefault ||
            cosmetic.isProExclusive ||
            cosmetic.isRewardOnly) {
          return false;
        }
        if (cosmetic.wave > 2) return false;
        if (cosmetic.slot == CosmeticSlot.iconSkin &&
            !ref.read(storeConfigProvider).iconSkinsSupported) {
          return false;
        }
        if (state.ownedCosmetics.contains(cosmetic.id) ||
            state.crystals < cosmetic.price) {
          return false;
        }
        final nextOwned = [...state.ownedCosmetics, cosmetic.id];
        final nextOwnedIconSkins = cosmetic.slot == CosmeticSlot.iconSkin &&
                cosmetic.iconSkinId != null &&
                !state.ownedIconSkinIds.contains(cosmetic.iconSkinId)
            ? [...state.ownedIconSkinIds, cosmetic.iconSkinId!]
            : state.ownedIconSkinIds;
        state = state.copyWith(
          crystals: state.crystals - cosmetic.price,
          ownedCosmetics: nextOwned,
          ownedIconSkinIds: nextOwnedIconSkins,
          equippedFrameId: cosmetic.slot == CosmeticSlot.frame
              ? cosmetic.id
              : state.equippedFrameId,
          equippedBadgeId: cosmetic.slot == CosmeticSlot.badge
              ? cosmetic.id
              : state.equippedBadgeId,
          equippedAccentThemeId: cosmetic.slot == CosmeticSlot.accentTheme
              ? cosmetic.id
              : state.equippedAccentThemeId,
          equippedProfileBgId: cosmetic.slot == CosmeticSlot.profileBackground
              ? cosmetic.id
              : state.equippedProfileBgId,
          equippedVictoryBgId: cosmetic.slot == CosmeticSlot.victoryBackground
              ? cosmetic.id
              : state.equippedVictoryBgId,
          equippedMascotLookId: cosmetic.slot == CosmeticSlot.mascotLook
              ? cosmetic.id
              : state.equippedMascotLookId,
        );
        await saveAll();
        if (cosmetic.slot == CosmeticSlot.accentTheme ||
            cosmetic.slot == CosmeticSlot.mascotLook) {
          _syncHomeWidgetAppearance();
        }
        unawaited(BackendService.purchaseShopItem(itemId: itemId));
        return true;
      }

      return false;
    } finally {
      _buyingItem = false;
    }
  }

  void _syncHomeWidgetAppearance() {
    if (kIsWeb || _disposed) return;
    final explicitCode = ref.exists(localeProvider)
        ? ref.read(localeProvider)?.languageCode
        : null;
    final localeCode =
        (explicitCode ?? PlatformDispatcher.instance.locale.languageCode) ==
                'en'
            ? 'en'
            : 'ru';
    final effectiveAccent = resolveEffectiveAccentThemeId(
      state,
      hasProAccess: ref.read(hasProAccessProvider),
    );
    unawaited(
      ref.read(homeWidgetSyncServiceProvider).sync(
            state,
            localeCode: localeCode,
            now: clock.now(),
            accentThemeId: effectiveAccent,
          ),
    );
  }

  /// Надевает или снимает купленный косметический предмет профиля/темы/постера.
  void equipCosmetic(String itemId) {
    if (!_guardSyncWriteAllowed()) return;
    final cosmetic = cosmeticById(itemId);
    if (cosmetic == null) return;
    final unlocked = cosmetic.isFreeDefault ||
        (cosmetic.isProExclusive && ref.read(hasProAccessProvider)) ||
        (cosmetic.id == streak_society_logic.kStreakSocietyFrameId &&
            state.streakSocietyUnlocked) ||
        state.ownedCosmetics.contains(cosmetic.id);
    if (!unlocked) return;

    switch (cosmetic.slot) {
      case CosmeticSlot.frame:
        final already = state.equippedFrameId == cosmetic.id;
        state = state.copyWith(
          equippedFrameId: already ? null : cosmetic.id,
          clearEquippedFrameId: already,
        );
      case CosmeticSlot.badge:
        final already = state.equippedBadgeId == cosmetic.id;
        state = state.copyWith(
          equippedBadgeId: already ? null : cosmetic.id,
          clearEquippedBadgeId: already,
        );
      case CosmeticSlot.accentTheme:
        if (cosmetic.isFreeDefault) {
          state = state.copyWith(clearEquippedAccentThemeId: true);
        } else {
          state = state.copyWith(equippedAccentThemeId: cosmetic.id);
        }
      case CosmeticSlot.profileBackground:
        final already = state.equippedProfileBgId == cosmetic.id;
        state = state.copyWith(
          equippedProfileBgId: already ? null : cosmetic.id,
          clearEquippedProfileBgId: already,
        );
      case CosmeticSlot.victoryBackground:
        final already = state.equippedVictoryBgId == cosmetic.id;
        state = state.copyWith(
          equippedVictoryBgId: already ? null : cosmetic.id,
          clearEquippedVictoryBgId: already,
        );
      case CosmeticSlot.mascotLook:
        final already = state.equippedMascotLookId == cosmetic.id;
        state = state.copyWith(
          equippedMascotLookId: already ? null : cosmetic.id,
          clearEquippedMascotLookId: already,
        );
      case CosmeticSlot.iconSkin:
        return;
    }
    saveAll();
    if (cosmetic.slot == CosmeticSlot.accentTheme ||
        cosmetic.slot == CosmeticSlot.mascotLook) {
      _syncHomeWidgetAppearance();
    }
  }

  bool get canRepairStreak => logic.canRepairStreak(
    lostStreak: state.lostStreakCount,
    lostAt: state.streakLostAt,
    now: clock.now(),
  );

  /// Доступна ли 1 бесплатная починка стрика в этом месяце для активного FitStreak Pro.
  /// При Спящем биллинге (`BILLING_ENABLED=false`) всегда возвращает `false`.
  bool hasFreeProRepairAvailable({DateTime? now}) {
    final isRealPro =
        ref.read(storeConfigProvider).billingEnabled &&
        ref.read(subscriptionProvider).isPro;
    if (!isRealPro) return false;
    return state.lastFreeRepairMonth != goal_logic.monthKey(now ?? clock.now());
  }

  /// Восстанавливает сгоревший стрик в течение 48 часов:
  /// - 1 раз в месяц бесплатно для реального FitStreak Pro (`billingEnabled && isPro`);
  /// - иначе за кристаллы (`RemoteConfigService.current.streakRepairCost`).
  Future<bool> repairStreak({DateTime? now}) async {
    if (_repairingStreak) return false;
    _repairingStreak = true;
    try {
      await _awaitReadyIfLoading();
      if (!_guardWriteAllowed()) return false;
      final effectiveNow = now ?? clock.now();
      final repairable = logic.canRepairStreak(
        lostStreak: state.lostStreakCount,
        lostAt: state.streakLostAt,
        now: effectiveNow,
      );
      if (!repairable) return false;

      final useFreeProRepair = hasFreeProRepairAvailable(now: effectiveNow);
      final cost = RemoteConfigService.current.streakRepairCost;
      if (!useFreeProRepair && state.crystals < cost) return false;

      final yesterday = DateTime(
        effectiveNow.year,
        effectiveNow.month,
        effectiveNow.day - 1,
        12,
      );
      final restoredStreak = state.lostStreakCount;
      state = streak_society_logic.syncStreakSocietyRewards(
        state.copyWith(
          crystals: useFreeProRepair ? state.crystals : state.crystals - cost,
          streakCount: restoredStreak,
          lostStreakCount: 0,
          clearStreakLostAt: true,
          lastFreeRepairMonth: useFreeProRepair
              ? goal_logic.monthKey(effectiveNow)
              : state.lastFreeRepairMonth,
          lastCompletionDate: yesterday,
          lastGapProcessedDate: DateTime.utc(
            effectiveNow.year,
            effectiveNow.month,
            effectiveNow.day,
          ),
        ),
        now: effectiveNow,
      );
      await saveAll();
      unawaited(BackendService.repairStreak(lostStreak: restoredStreak));
      return true;
    } finally {
      _repairingStreak = false;
    }
  }

  int get remainingAdRewardsToday {
    final now = DateTime.now();
    final todayKey = '${now.year}-${now.month}-${now.day}';
    final used = state.adRewardsDate == todayKey ? state.adRewardsCount : 0;
    return (logic.maxRewardedAdsPerDay - used).clamp(
      0,
      logic.maxRewardedAdsPerDay,
    );
  }

  /// Максимальный запас заморозок при ежемесячном начислении FitStreak Pro.
  static const int maxProFreezes = logic.maxProFreezes;

  /// Сохраняет оценку сложности тренировки в `StreakState.recentEfforts` (последние 10).
  Future<void> recordWorkoutEffort(WorkoutEffort effort) async {
    await _awaitReadyIfLoading();
    if (!_guardWriteAllowed()) return;
    final updated = EffortTracker.recordInList(state.recentEfforts, effort);
    state = state.copyWith(recentEfforts: updated);
    await saveAll();
  }

  /// Начисляет +2 заморозки стрика подписчикам FitStreak Pro один раз в календарный месяц.
  /// Работает только при активном коммерческом биллинге (`BILLING_ENABLED=true`)
  /// и реальной подписке (`subscription.isPro == true`).
  Future<bool> grantMonthlyProFreezesIfNeeded({DateTime? now}) async {
    if (_grantingProFreezes) return false;
    _grantingProFreezes = true;
    try {
      if (!ref.read(storeConfigProvider).billingEnabled ||
          !ref.read(subscriptionProvider).isPro) {
        return false;
      }
      await ready;
      if (!_guardWriteAllowed()) return false;
      final currentMonth = goal_logic.monthKey(now ?? DateTime.now());
      if (_lastGrantedProFreezesMonth == currentMonth) return false;
      final lastGranted = await _repo.readProFreezesMonth();
      if (lastGranted == currentMonth) {
        _lastGrantedProFreezesMonth = currentMonth;
        return false;
      }
      if (state.streakFreezes >= maxProFreezes) {
        return false;
      }
      final nextFreezes = (state.streakFreezes + 2).clamp(0, maxProFreezes);
      state = state.copyWith(streakFreezes: nextFreezes);
      _lastGrantedProFreezesMonth = currentMonth;
      await _repo.writeProFreezesMonth(currentMonth);
      await saveAll();
      unawaited(BackendService.grantProFreezes());
      return true;
    } catch (e, stack) {
      ErrorReporter.record(
        e,
        stack,
        reason: 'StreakNotifier.grantMonthlyProFreezesIfNeeded',
      );
      return false;
    } finally {
      _grantingProFreezes = false;
    }
  }

  /// Начисляет +10 кристаллов после просмотра Rewarded-видео (не более 2 раз в день).
  Future<bool> claimAdReward() async {
    if (_claimingAdReward) return false;
    _claimingAdReward = true;
    try {
      if (!ref.read(storeConfigProvider).adsSupported) return false;
      await _awaitReadyIfLoading();
      if (!_guardWriteAllowed()) return false;
      if (remainingAdRewardsToday <= 0) return false;
      final now = DateTime.now();
      final todayKey = '${now.year}-${now.month}-${now.day}';
      final used = state.adRewardsDate == todayKey ? state.adRewardsCount : 0;

      state = state.copyWith(
        crystals: state.crystals + logic.rewardedAdCrystals,
        adRewardsDate: todayKey,
        adRewardsCount: used + 1,
      );
      await saveAll();
      unawaited(BackendService.claimAdReward());
      unawaited(
        AnalyticsService.logRewardedAdCompleted(
          rewardCrystals: logic.rewardedAdCrystals,
        ),
      );
      return true;
    } finally {
      _claimingAdReward = false;
    }
  }

  // ============================================================
  // ПРОЧИЕ СЕТТЕРЫ И НАСТРОЙКИ
  // ============================================================

  void setReminderTimes(List<TimeOfDay> times) {
    if (!_guardSyncWriteAllowed()) return;
    state = state.copyWith(reminderTimes: times);
    saveAll();
  }

  void setStreakRescueEnabled(bool enabled) {
    if (!_guardSyncWriteAllowed()) return;
    state = state.copyWith(streakRescueNotificationsEnabled: enabled);
    saveAll(cloud: false);
  }

  void setNotificationTone(NotificationTone tone) {
    if (!_guardSyncWriteAllowed()) return;
    if (state.notificationTone == tone) return;
    state = state.copyWith(notificationTone: tone);
    saveAll();
  }

  void setCustomCircuit(List<CustomInterval> circuit, int laps) {
    if (!_guardSyncWriteAllowed()) return;
    if (circuit.isEmpty) return;
    final clampedLaps = laps.clamp(1, 20);
    final immutableCircuit = List<CustomInterval>.unmodifiable(circuit);
    final presets = state.effectiveCircuitPresets;
    final activeId = state.activeCircuitPreset.id;
    final updatedPresets = presets
        .map(
          (p) => p.id == activeId
              ? p.copyWith(exercises: immutableCircuit, laps: clampedLaps)
              : p,
        )
        .toList();
    state = state.copyWith(
      customCircuit: immutableCircuit,
      customLaps: clampedLaps,
      circuitPresets: state.circuitPresets.isNotEmpty ? updatedPresets : state.circuitPresets,
      activeCircuitPresetId:
          state.circuitPresets.isNotEmpty ? activeId : state.activeCircuitPresetId,
    );
    saveAll();
  }

  bool selectCircuitPreset(String presetId) {
    if (!_guardSyncWriteAllowed()) return false;
    final presets = state.effectiveCircuitPresets;
    final target = presets.where((p) => p.id == presetId).firstOrNull;
    if (target == null) return false;
    state = state.copyWith(
      activeCircuitPresetId: target.id,
      circuitPresets: presets,
      customCircuit: List<CustomInterval>.unmodifiable(target.exercises),
      customLaps: target.laps.clamp(1, 20),
    );
    saveAll();
    return true;
  }

  bool createCircuitPreset({
    required String name,
    List<CustomInterval>? exercises,
    int laps = 1,
  }) {
    if (!_guardSyncWriteAllowed()) return false;
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;
    final presets = state.effectiveCircuitPresets;
    final hasProAccess = ref.read(hasProAccessProvider);
    final maxPresets = hasProAccess
        ? CustomCircuitPreset.maxProPresets
        : CustomCircuitPreset.maxFreePresets;
    if (presets.length >= maxPresets) return false;

    final safeName = trimmed.length > CustomCircuitPreset.maxNameLength
        ? trimmed.substring(0, CustomCircuitPreset.maxNameLength)
        : trimmed;
    final safeExercises = (exercises == null || exercises.isEmpty)
        ? CustomInterval.defaults
        : List<CustomInterval>.unmodifiable(exercises);
    final safeLaps = laps.clamp(1, 20);
    final newId = 'preset_${clock.now().microsecondsSinceEpoch}_${presets.length}';
    final created = CustomCircuitPreset(
      id: newId,
      name: safeName,
      exercises: safeExercises,
      laps: safeLaps,
    );
    state = state.copyWith(
      circuitPresets: [...presets, created],
      activeCircuitPresetId: newId,
      customCircuit: safeExercises,
      customLaps: safeLaps,
    );
    saveAll();
    return true;
  }

  bool renameCircuitPreset(String presetId, String name) {
    if (!_guardSyncWriteAllowed()) return false;
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;
    final safeName = trimmed.length > CustomCircuitPreset.maxNameLength
        ? trimmed.substring(0, CustomCircuitPreset.maxNameLength)
        : trimmed;
    final presets = state.effectiveCircuitPresets;
    final exists = presets.any((p) => p.id == presetId);
    if (!exists) return false;
    final updated = presets
        .map((p) => p.id == presetId ? p.copyWith(name: safeName) : p)
        .toList();
    state = state.copyWith(
      circuitPresets: updated,
      activeCircuitPresetId: state.activeCircuitPreset.id,
    );
    saveAll();
    return true;
  }

  bool deleteCircuitPreset(String presetId) {
    if (!_guardSyncWriteAllowed()) return false;
    final presets = state.effectiveCircuitPresets;
    if (presets.length <= 1) return false;
    final nextPresets = presets.where((p) => p.id != presetId).toList();
    if (nextPresets.length == presets.length) return false;
    final activeId = state.activeCircuitPreset.id;
    final nextActive = activeId == presetId
        ? nextPresets.first
        : nextPresets.firstWhere(
            (p) => p.id == activeId,
            orElse: () => nextPresets.first,
          );
    state = state.copyWith(
      circuitPresets: nextPresets,
      activeCircuitPresetId: nextActive.id,
      customCircuit: List<CustomInterval>.unmodifiable(nextActive.exercises),
      customLaps: nextActive.laps.clamp(1, 20),
    );
    saveAll();
    return true;
  }

  void selectWorkoutType(String type) {
    if (!_guardSyncWriteAllowed()) return;
    state = state.copyWith(selectedWorkoutType: type);
    saveAll(cloud: false);
  }

  void planWorkout(int dayIndex, String? type) {
    if (!_guardSyncWriteAllowed()) return;
    final newMap = Map<int, String>.from(state.plannedWorkouts);
    if (type == null) {
      newMap.remove(dayIndex);
    } else {
      newMap[dayIndex] = type;
    }
    state = state.copyWith(plannedWorkouts: newMap);
    saveAll();
  }

  void addCustomWorkoutType(String type) {
    if (!_guardSyncWriteAllowed()) return;
    if (type.isEmpty || workoutTypes.contains(type)) return;
    final newSet = Set<String>.from(state.customWorkoutTypes)..add(type);
    final counts = Map<String, int>.from(state.workoutTypeCounts)..[type] = 0;
    state = state.copyWith(
      customWorkoutTypes: newSet,
      workoutTypeCounts: counts,
      selectedWorkoutType: type,
    );
    saveAll();
  }

  void removeCustomWorkoutType(String type) {
    if (!_guardSyncWriteAllowed()) return;
    if (!state.customWorkoutTypes.contains(type)) return;
    final newSet = Set<String>.from(state.customWorkoutTypes)..remove(type);
    final counts = Map<String, int>.from(state.workoutTypeCounts);
    if ((counts[type] ?? 0) <= 0) {
      counts.remove(type);
    }
    final nextSelected = state.selectedWorkoutType == type
        ? defaultWorkoutTypes.first
        : state.selectedWorkoutType;
    state = state.copyWith(
      customWorkoutTypes: newSet,
      workoutTypeCounts: counts,
      selectedWorkoutType: nextSelected,
    );
    saveAll();
  }

  void updateUserName(String name) {
    if (!_guardSyncWriteAllowed()) return;
    if (name.trim().isEmpty) return;
    state = state.copyWith(userName: name.trim());
    saveAll();
  }

  void updateAvatar(int index) {
    if (!_guardSyncWriteAllowed()) return;
    state = state.copyWith(avatarIndex: index);
    saveAll();
  }

  void setActiveCourse(String courseId) {
    if (!_guardSyncWriteAllowed()) return;
    if (courseId.isEmpty || state.activeCourseId == courseId) return;
    state = state.copyWith(activeCourseId: courseId);
    saveAll();
  }

  void markLessonCompleted(String lessonId) {
    if (!_guardSyncWriteAllowed()) return;
    if (lessonId.isEmpty || state.completedLessonIds.contains(lessonId)) return;
    state = state.copyWith(
      completedLessonIds: {...state.completedLessonIds, lessonId},
    );
    saveAll();
  }

  Future<void> completeOnboarding({
    required UserProfile profile,
    required TimeOfDay reminderTime,
  }) async {
    if (_completingOnboarding) return;
    _completingOnboarding = true;
    try {
      await _awaitReadyIfLoading();
      if (!_guardWriteAllowed()) return;
      final completedProfile = profile.copyWith(onboardingCompleted: true);
      final mode = StreakMode.fromId(completedProfile.streakMode);
      final weeklyWorkouts = completedProfile.weeklyWorkoutsTarget.clamp(2, 7);
      final suggestedMinutes =
          (weeklyWorkouts *
                  (completedProfile.dailyMinutes < 10
                      ? 15
                      : completedProfile.dailyMinutes))
              .clamp(30, 180);
      final nextGoals = state.goalConfig.copyWith(
        streakMode: mode,
        weeklyWorkoutsTarget: weeklyWorkouts,
        weeklyMinutesTarget: suggestedMinutes,
        dailyStreakTarget: completedProfile.dailyStreakTarget,
      );
      state = state.copyWith(
        userProfile: completedProfile,
        goalConfig: nextGoals,
        activeCourseId: completedProfile.recommendedCourseId,
        reminderTimes: [reminderTime],
      );
      await saveAll();
      unawaited(
        AnalyticsService.setUserProperties(
          goal: completedProfile.goal,
          level: completedProfile.level,
          streakMode: completedProfile.streakMode,
        ),
      );
    } finally {
      _completingOnboarding = false;
    }
  }

  // ============================================================
  // ПРОАКТИВНАЯ СИСТЕМА ЦЕЛЕЙ И РЕЖИМ СТРИКА
  // ============================================================

  Future<void> updateGoalConfig(GoalConfig nextConfig) async {
    await _awaitReadyIfLoading();
    if (!_guardWriteAllowed()) return;
    final prevMode = state.goalConfig.streakMode;
    final modeChanged = prevMode != nextConfig.streakMode;
    var nextStreak = state.streakCount;
    final now = clock.now();
    if (modeChanged) {
      nextStreak = nextConfig.streakMode == StreakMode.weekly
          ? goal_logic.computeWeeklyGoalStreak(state.sessions, nextConfig, now)
          : goal_logic.computeDailyStreakFromSessions(state.sessions, now);
    }
    state = streak_society_logic.syncStreakSocietyRewards(
      state.copyWith(
        goalConfig: nextConfig,
        streakCount: nextStreak,
        clearLastGapProcessedDate: modeChanged,
        maxStreak: modeChanged
            ? state.maxStreak
            : (nextStreak > state.maxStreak ? nextStreak : state.maxStreak),
        userProfile: state.userProfile.copyWith(
          streakMode: nextConfig.streakMode.id,
          weeklyWorkoutsTarget: nextConfig.weeklyWorkoutsTarget,
        ),
      ),
      now: now,
    );
    await saveAll();
  }

  Future<({int xp, int crystals, bool leveledUp})>
  claimWeeklyGoalReward() async {
    const empty = (xp: 0, crystals: 0, leveledUp: false);
    if (_claimingWeeklyGoal) return empty;
    _claimingWeeklyGoal = true;
    try {
      await _awaitReadyIfLoading();
      if (!_guardWriteAllowed()) return empty;
      final now = clock.now();
      final progress = goal_logic.computeWeeklyProgress(
        state.sessions,
        state.goalConfig,
        now,
      );
      if (!progress.canClaim) return empty;
      final oldLevel = level;
      final nextConfig = state.goalConfig.copyWith(
        claimedWeeklyKeys: {...state.goalConfig.claimedWeeklyKeys, progress.key},
      );
      state = state.copyWith(
        goalConfig: nextConfig,
        xp: state.xp + progress.rewardXp,
        weeklyXp: state.weeklyXp + progress.rewardXp,
        crystals: state.crystals + progress.rewardCrystals,
      );
      await saveAll();
      unawaited(BackendService.claimGoalReward(kind: 'weekly', key: progress.key));
      return (
        xp: progress.rewardXp,
        crystals: progress.rewardCrystals,
        leveledUp: level > oldLevel,
      );
    } finally {
      _claimingWeeklyGoal = false;
    }
  }

  /// Разово выдаёт кристаллы за следующий достигнутый уровень [trackId].
  /// Защищено синхронным re-entrancy guard и проверкой [_loadFailed].
  Future<({int crystals, int claimedTier})> claimAchievementTier(
    String trackId,
  ) async {
    const empty = (crystals: 0, claimedTier: 0);
    if (_claimingAchievementTier) return empty;
    _claimingAchievementTier = true;
    try {
      await _awaitReadyIfLoading();
      if (!_guardWriteAllowed()) return empty;
      final outcome = achievement_tier_logic.claimAchievementTier(
        state: state,
        trackId: trackId,
      );
      if (outcome.crystals <= 0) return empty;
      state = outcome.state;
      await saveAll();
      unawaited(
        BackendService.claimAchievementTier(
          trackId: trackId,
          tier: outcome.claimedTier,
        ),
      );
      return (crystals: outcome.crystals, claimedTier: outcome.claimedTier);
    } finally {
      _claimingAchievementTier = false;
    }
  }

  Future<({int xp, int crystals, bool leveledUp})>
  claimMonthlyGoalReward() async {
    const empty = (xp: 0, crystals: 0, leveledUp: false);
    if (_claimingMonthlyGoal) return empty;
    _claimingMonthlyGoal = true;
    try {
      await _awaitReadyIfLoading();
      if (!_guardWriteAllowed()) return empty;
      final now = clock.now();
      final progress = goal_logic.computeMonthlyProgress(
        state.sessions,
        state.goalConfig,
        now,
      );
      if (!progress.canClaim) return empty;
      final oldLevel = level;
      final nextConfig = state.goalConfig.copyWith(
        claimedMonthlyKeys: {
          ...state.goalConfig.claimedMonthlyKeys,
          progress.key,
        },
      );
      state = state.copyWith(
        goalConfig: nextConfig,
        xp: state.xp + progress.rewardXp,
        weeklyXp: state.weeklyXp + progress.rewardXp,
        crystals: state.crystals + progress.rewardCrystals,
        regularUnlocked: {...state.regularUnlocked, 'monthly_goal_champ'},
      );
      await saveAll();
      unawaited(
        BackendService.claimGoalReward(kind: 'monthly', key: progress.key),
      );
      return (
        xp: progress.rewardXp,
        crystals: progress.rewardCrystals,
        leveledUp: level > oldLevel,
      );
    } finally {
      _claimingMonthlyGoal = false;
    }
  }

  /// Единоразово забирает награду Месячного вызова (`+100` кристаллов и
  /// постоянный коллекционный SVG-бейдж `YYYY-MM`) с синхронной защитой от двойного клика.
  Future<({int crystals, String? badgeMonthKey})>
  claimMonthlyChallengeReward() async {
    const empty = (crystals: 0, badgeMonthKey: null);
    if (_claimingMonthlyChallenge) return empty;
    _claimingMonthlyChallenge = true;
    try {
      await _awaitReadyIfLoading();
      if (!_guardWriteAllowed()) return empty;
      final res = monthly_logic.claimMonthlyChallenge(state, clock.now());
      if (res.crystalsEarned <= 0 || res.unlockedBadgeMonthKey == null) {
        return empty;
      }
      state = res.state;
      await saveAll();
      unawaited(
        BackendService.claimMonthlyChallenge(
          monthKey: res.unlockedBadgeMonthKey!,
        ),
      );
      return (
        crystals: res.crystalsEarned,
        badgeMonthKey: res.unlockedBadgeMonthKey,
      );
    } finally {
      _claimingMonthlyChallenge = false;
    }
  }

  Future<({int xp, int crystals, bool leveledUp})> claimDailyMilestoneReward(
    int milestoneDays,
  ) async {
    const empty = (xp: 0, crystals: 0, leveledUp: false);
    if (_claimingMilestone) return empty;
    _claimingMilestone = true;
    try {
      await _awaitReadyIfLoading();
      if (!_guardWriteAllowed()) return empty;
      if (state.goalConfig.streakMode != StreakMode.daily) return empty;
      final milestone = goal_logic.dailyStreakMilestones
          .where((m) => m.days == milestoneDays)
          .firstOrNull;
      if (milestone == null) return empty;
      if (state.streakCount < milestone.days ||
          state.goalConfig.claimedDailyMilestones.contains(milestone.days)) {
        return empty;
      }
      final oldLevel = level;
      final nextConfig = state.goalConfig.copyWith(
        claimedDailyMilestones: {
          ...state.goalConfig.claimedDailyMilestones,
          milestone.days,
        },
      );
      state = state.copyWith(
        goalConfig: nextConfig,
        xp: state.xp + milestone.rewardXp,
        weeklyXp: state.weeklyXp + milestone.rewardXp,
        crystals: state.crystals + milestone.rewardCrystals,
      );
      await saveAll();
      unawaited(
        BackendService.claimGoalReward(
          kind: 'daily_milestone',
          key: 'daily_${milestone.days}',
          milestoneDays: milestone.days,
        ),
      );
      return (
        xp: milestone.rewardXp,
        crystals: milestone.rewardCrystals,
        leveledUp: level > oldLevel,
      );
    } finally {
      _claimingMilestone = false;
    }
  }

  Future<void> acceptGoalAdaptation(
    goal_logic.GoalAdaptationSuggestion suggestion,
  ) async {
    await _awaitReadyIfLoading();
    if (!_guardWriteAllowed()) return;
    final curKey = goal_logic.weekKey(clock.now());
    final next = state.goalConfig.copyWith(
      weeklyWorkoutsTarget: suggestion.suggestedWorkouts,
      weeklyMinutesTarget: suggestion.suggestedMinutes,
      dismissedAdaptationWeekKey: curKey,
    );
    await updateGoalConfig(next);
  }

  Future<void> dismissGoalAdaptation() async {
    await _awaitReadyIfLoading();
    if (!_guardWriteAllowed()) return;
    final curKey = goal_logic.weekKey(clock.now());
    state = state.copyWith(
      goalConfig: state.goalConfig.copyWith(dismissedAdaptationWeekKey: curKey),
    );
    await saveAll();
  }

  // ============================================================
  // ПАРИ НА СТРИК И СУНДУКИ УТРА И ВЕЧЕРА
  // ============================================================

  Future<bool> startWager() async {
    if (_startingWager) return false;
    _startingWager = true;
    try {
      await _awaitReadyIfLoading();
      if (!_guardWriteAllowed()) return false;
      final res = wager_logic.startStreakWager(state, clock.now());
      if (!res.started) return false;
      state = res.state;
      await saveAll();
      unawaited(
        BackendService.startStreakWager(mode: state.activeWager!.mode.id),
      );
      return true;
    } finally {
      _startingWager = false;
    }
  }

  Future<int> claimWagerReward() async {
    if (_claimingWager) return 0;
    _claimingWager = true;
    try {
      await _awaitReadyIfLoading();
      if (!_guardWriteAllowed()) return 0;
      final res = wager_logic.claimStreakWagerReward(state);
      if (res.crystalsEarned == 0) return 0;
      state = res.state;
      await saveAll();
      unawaited(BackendService.claimStreakWager());
      return res.crystalsEarned;
    } finally {
      _claimingWager = false;
    }
  }

  Future<void> dismissFailedWager() async {
    await _awaitReadyIfLoading();
    if (!_guardWriteAllowed()) return;
    if (state.activeWager?.isFailed != true) return;
    state = state.copyWith(clearActiveWager: true);
    await saveAll();
  }

  Future<bool> claimTimedChest(TimedChestKind kind) async {
    if (_claimingTimedChest) return false;
    _claimingTimedChest = true;
    try {
      await _awaitReadyIfLoading();
      if (!_guardWriteAllowed()) return false;
      final res = wager_logic.claimTimedChest(
        state: state,
        kind: kind,
        now: clock.now(),
      );
      if (!res.claimed) return false;
      state = res.state;
      await saveAll();
      unawaited(BackendService.claimTimedChest(kind: kind.id));
      return true;
    } finally {
      _claimingTimedChest = false;
    }
  }

  // ============================================================
  // СБРОС ЛОКАЛЬНЫХ ДАННЫХ И ЭКСПОРТ / ИМПОРТ
  // ============================================================

  /// Очищает локальный прогресс и привязку к аккаунту без отправки в облако.
  Future<void> resetLocalData({
    bool clearOwner = true,
    bool resetCorruptedBox = false,
  }) async {
    _cloudTimer?.cancel();
    _pendingAutoClaim = null;
    _lastGrantedProFreezesMonth = null;
    _setLoadFailed(false);

    if (resetCorruptedBox) {
      try {
        await ref.read(storageServiceProvider).resetSecureBox();
      } catch (e, stack) {
        ErrorReporter.record(
          e,
          stack,
          reason: 'StreakNotifier.resetLocalData.resetSecureBox',
        );
      }
    }

    try {
      await _repo.clearAll(clearOwner: clearOwner);
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'StreakNotifier.resetLocalData');
    }

    state = const StreakState();
    generateDailyQuests(syncCloud: false);
  }

  /// Сырые данные, сохранённые при ошибке загрузки (или null).
  Future<String?> readBackupJson() async {
    try {
      final raw = await _repo.readBackupState();
      if (raw == null) return null;
      return const JsonEncoder.withIndent('  ').convert(raw);
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'StreakNotifier.readBackupJson');
      return null;
    }
  }

  String exportJson() =>
      const JsonEncoder.withIndent('  ').convert(state.toJson());

  /// Безопасный импорт: восстанавливает только пользовательские настройки.
  static StreakState mergeSafeImport(StreakState current, StreakState imported) {
    return current.copyWith(
      customCircuit: imported.customCircuit,
      customLaps: imported.customLaps,
      customWorkoutTypes: imported.customWorkoutTypes,
      plannedWorkouts: imported.plannedWorkouts,
      reminderTimes: imported.reminderTimes,
      notes: imported.notes,
      userName: imported.userName,
      avatarIndex: imported.avatarIndex,
    );
  }

  Future<bool> importJson(String jsonString) async {
    await ready;
    if (!_guardWriteAllowed()) return false;
    final data = jsonDecode(jsonString) as Map<String, dynamic>;
    final imported = StreakState.fromJson(data);
    state = mergeSafeImport(state, imported);
    _checkWeekReset();
    await saveAll();
    return true;
  }
}
