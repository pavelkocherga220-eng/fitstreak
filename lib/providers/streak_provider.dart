import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart' show PlatformDispatcher, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../l10n/app_strings.dart';

import '../logic/streak_logic.dart' as logic;
import '../models/achievement.dart';
import '../models/custom_interval.dart';
import '../models/daily_quest.dart';
import '../models/streak_state.dart';
import '../logic/goal_logic.dart' as goal_logic;
import '../models/goal_config.dart';
import '../models/user_profile.dart';
import '../models/workout_note.dart';
import '../models/workout_session.dart';
import '../services/analytics_service.dart';
import '../services/backend_service.dart';
import '../services/notification_service.dart';
import '../services/remote_config_service.dart';
import '../services/review_service.dart';
import '../services/streak_repository.dart';

final streakProvider = NotifierProvider<StreakNotifier, StreakState>(StreakNotifier.new);

/// true, если локальные данные не удалось прочитать (сохранение заблокировано).
final loadFailedProvider = StateProvider<bool>((ref) => false);

class StreakNotifier extends Notifier<StreakState> {
  static const List<String> defaultWorkoutTypes = ['Силовая', 'Кардио', 'Йога', 'Растяжка'];

  StreakRepository get _repo => ref.read(streakRepositoryProvider);

  // Флаг: если парсинг при загрузке упал — блокируем saveAll
  /// Максимум секунд, засчитываемых за одну тренировку (защита от «забытого» таймера)
  static const int maxWorkoutSeconds = logic.maxWorkoutSeconds;

  // Автоначисленные награды за неоткрытые сундуки прошлого дня (показываем один раз)
  ({int gems, int xp})? _pendingAutoClaim;

  /// Возвращает и очищает сводку автоначисленных наград (или null).
  ({int gems, int xp})? takeAutoClaimed() {
    final r = _pendingAutoClaim;
    _pendingAutoClaim = null;
    return r;
  }

  bool _loadFailed = false;
  bool get loadFailed => _loadFailed;

  // Завершается, когда первичная загрузка из Hive закончилась (успешно или нет)
  bool _loadStarted = false;
  final Completer<void> _ready = Completer<void>();
  Future<void> get ready => _loadStarted ? _ready.future : Future.value();

  void _setLoadFailed(bool value) {
    _loadFailed = value;
    ref.read(loadFailedProvider.notifier).state = value;
  }

  final List<Achievement> achievements = const [
    Achievement(id: 'first', title: 'Первый шаг', description: 'Завершите 1 тренировку', icon: Icons.flag, requiredStreak: 1),
    Achievement(id: 'week', title: 'Недельный ритм', description: 'Стрик в 7 дней подряд', icon: Icons.local_fire_department, requiredStreak: 7),
    Achievement(id: 'two_weeks', title: 'Железная воля', description: 'Стрик в 14 дней подряд', icon: Icons.bolt, requiredStreak: 14),
    Achievement(id: 'month', title: 'Легенда фитнеса', description: 'Стрик в 30 дней подряд', icon: Icons.military_tech, requiredStreak: 30),
    Achievement(id: 'monthly_goal_champ', title: 'Чемпион месяца', description: 'Выполните цель месяца', icon: Icons.workspace_premium, requiredStreak: 0),
    Achievement(id: 'night_owl', title: '🌙 Ночная мотивация', description: 'Выполните тренировку с 22:00 до 04:00', icon: Icons.nightlight_round, isSecret: true),
    Achievement(id: 'marathoner', title: '🚀 Марафонец', description: 'Выполните 2 тренировки за один день', icon: Icons.flash_on, isSecret: true),
  ];

  @override
  StreakState build() {
    ref.onDispose(() => _cloudTimer?.cancel());
    _loadData();
    return const StreakState();
  }

  List<String> get workoutTypes =>
      [...defaultWorkoutTypes, ...state.customWorkoutTypes];

  // ============================================================
  // НЕДЕЛЬНЫЙ СБРОС
  // ============================================================

  DateTime _currentWeekStart() {
    return logic.weekStart(DateTime.now());
  }

  void _checkWeekReset() {
    final currentWeek = _currentWeekStart();
    final savedWeek = state.weekStartDate;

    if (logic.needsWeekReset(savedWeek, currentWeek)) {
      state = state.copyWith(weeklyXp: 0, weekStartDate: currentWeek);
    }
  }

  // ============================================================
  // УРОВНИ И ОПЫТ
  // ============================================================

  ({int level, int currentXp, int requiredXp}) get levelInfo {
    return logic.levelFromXp(state.xp);
  }

  int get level => levelInfo.level;
  int get currentLevelXp => levelInfo.currentXp;
  int get requiredLevelXp => levelInfo.requiredXp;
  double get levelProgress => currentLevelXp / requiredLevelXp;

  // ============================================================
  // ЗАГРУЗКА
  // ============================================================

  Future<void> _loadData() async {
    _loadStarted = true;
    try {
      await _loadDataImpl();
    } catch (e) {
      debugPrint('Ошибка открытия хранилища: $e');
      _setLoadFailed(true);
    } finally {
      if (!_ready.isCompleted) _ready.complete();
    }
  }

  Future<void> _loadDataImpl() async {
    final raw = await _repo.readRawState();

    if (raw == null) {
      // Первый запуск — дефолтное состояние, всё ок
      _setLoadFailed(false);
      await _processGapIfNeeded(unlockedSave: true);
      await _generateDailyQuests(unlockedSave: true);
      return;
    }

    try {
      final data = Map<String, dynamic>.from(raw);
      state = StreakState.fromJson(data);
      _setLoadFailed(false);
    } catch (e) {
      // Сохраняем сырые данные в резервный ключ,
      // чтобы не потерять их при последующих saveAll
      debugPrint('Ошибка парсинга данных. Сохраняем backup и НЕ перезаписываем: $e');
      await _repo.writeBackupState(raw);
      _setLoadFailed(true);
      return; // Не вызываем processGap/quests/saveAll — ждём ручного разбора
    }

    _checkWeekReset();
    await _processGapIfNeeded(unlockedSave: true);
    await _generateDailyQuests(unlockedSave: true);
  }

  /// Вызывается из home_screen при возврате приложения (AppLifecycleState.resumed)
  Future<void> reloadState() async {
    if (_loadFailed) {
      // При ошибке парсинга не трогаем ничего, пока пользователь не разберётся
      return;
    }

    final raw = await _repo.readRawState();
    if (raw == null) return;

    try {
      final data = Map<String, dynamic>.from(raw);
      state = StreakState.fromJson(data);
      _checkWeekReset();
      processGapIfNeeded();
      generateDailyQuests();
    } catch (e) {
      debugPrint('reloadState: ошибка парсинга $e');
    }
  }

  Timer? _cloudTimer;
  static const _cloudDelay = Duration(seconds: 2);

  /// Сохраняет состояние без ожидания [_ready] (используется внутри [_loadDataImpl]).
  Future<void> _saveAllUnlocked({bool cloud = true}) async {
    // Защита: если парсинг при старте упал — не перезаписываем данные
    if (_loadFailed) {
      debugPrint(
          'saveAll заблокирован: предыдущая загрузка упала. Сырые данные в fitstreak_data_backup');
      return;
    }

    await _repo.writeStateWithBackup(state.toJson());

    if (!cloud) return;
    _cloudTimer?.cancel();
    _cloudTimer = Timer(_cloudDelay, () {
      _pushToCloud();
    });
  }

  /// Локально сохраняем сразу, в облако — не чаще раза в пару секунд:
  /// серия быстрых изменений даёт одну запись в Firestore.
  /// [cloud] = false — только локально (например, выбор типа тренировки).
  Future<void> saveAll({bool cloud = true}) async {
    if (_loadStarted && !_ready.isCompleted) {
      await ready;
    }
    await _saveAllUnlocked(cloud: cloud);
  }

  /// Немедленно отправляет отложенные изменения (вызывать при сворачивании
  /// приложения). Ничего не делает, если отправлять нечего.
  Future<void> flushCloud() async {
    await BackendService.flushQueue();
    if (_cloudTimer == null || !_cloudTimer!.isActive) return;
    _cloudTimer!.cancel();
    await _pushToCloud();
  }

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
  };

  /// Собирает безопасный клиентский payload для users/{uid}, совместимый с firestore.rules.
  /// При обновлении исключает все серверные поля экономики; при создании задаёт нулевой старт.
  static const Set<String> _validDivisions = {
    'bronze',
    'silver',
    'gold',
    'sapphire',
    'diamond',
  };

  static String _safeUserName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'Атлет';
    return trimmed.length > 30 ? trimmed.substring(0, 30) : trimmed;
  }

  static String _safeDivision(String raw) =>
      _validDivisions.contains(raw) ? raw : 'bronze';

  static Map<String, dynamic> buildClientCloudPayload(
    StreakState s, {
    required bool isCreate,
    bool includeEconomy = false,
  }) {
    final data = Map<String, dynamic>.from(s.toJson());
    data.remove('is_pro');
    data.remove('pro_updated_at');

    if (!includeEconomy) {
      for (final field in serverEconomyFields) {
        data.remove(field);
      }
    }

    data['user_name'] = _safeUserName(s.userName);

    if (includeEconomy) {
      data['xp'] = s.xp.clamp(0, 10000000);
      data['weekly_xp'] = s.weeklyXp.clamp(0, 1000000);
      data['crystals'] = s.crystals.clamp(0, 1000000);
      data['streak_count'] = s.streakCount.clamp(0, 10000);
      data['max_streak'] = s.maxStreak.clamp(0, 10000);
      data['streak_freezes'] = s.streakFreezes.clamp(0, 99);
      data['has_xp_boost'] = s.hasXpBoost;
      data['league_division'] = _safeDivision(s.leagueDivision);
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

  static DateTime? _parseCloudTimestamp(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is String) return DateTime.tryParse(raw);
    return null;
  }

  Future<void> _pushToCloud() async {
    if (_loadFailed) return;
    if (Firebase.apps.isEmpty) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    // Локальные данные принадлежат другому аккаунту — в облако не пишем,
    // пока loadFromCloud не разберётся со сменой аккаунта.
    final owner = await _repo.readLastOwner();
    if (owner != null && owner != user.uid) {
      debugPrint('saveAll: локальные данные другого аккаунта, облако пропущено');
      return;
    }
    if (owner == null) await _repo.writeLastOwner(user.uid);

    final sparkDirectSync = !BackendService.useCloudFunctions;
    final userRef = FirebaseFirestore.instance.collection('users').doc(user.uid);
    final updateData = buildClientCloudPayload(
      state,
      isCreate: false,
      includeEconomy: sparkDirectSync,
    )..['updated_at'] = FieldValue.serverTimestamp();

    try {
      await userRef.update(updateData);
    } on FirebaseException catch (e) {
      if (e.code == 'not-found') {
        try {
          final createData = buildClientCloudPayload(
            state,
            isCreate: true,
            includeEconomy: sparkDirectSync,
          )..['updated_at'] = FieldValue.serverTimestamp();
          await userRef.set(createData);
        } catch (createErr) {
          debugPrint('Ошибка создания профиля в облаке: $createErr');
        }
      } else {
        debugPrint('Ошибка сохранения в облако (${e.code}): ${e.message}');
      }
    } catch (e) {
      debugPrint('Ошибка сохранения в облако: $e');
    }

    if (sparkDirectSync) {
      try {
        final lbRef =
            FirebaseFirestore.instance.collection('leaderboard').doc(user.uid);
        await lbRef.set({
          'user_name': _safeUserName(state.userName),
          'xp': state.xp.clamp(0, 10000000),
          'weekly_xp': state.weeklyXp.clamp(0, 1000000),
          'avatar_index': state.avatarIndex.clamp(0, 20),
          'division': _safeDivision(state.leagueDivision),
          'updated_at': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (e) {
        debugPrint('Ошибка обновления таблицы лидеров: $e');
      }
    }
  }

  // ============================================================
  // ЗАГРУЗКА ИЗ ОБЛАКА
  // ============================================================

  /// Возвращает true, если локальные данные принадлежали другому аккаунту
  /// и были заменены (их копия сохранена в ключе fitstreak_data_prev_owner).
  Future<bool> loadFromCloud() async {
    if (_loadFailed) return false;
    if (Firebase.apps.isEmpty) return false;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;

    bool switchedAccount = false;
    try {
      final owner = await _repo.readLastOwner();
      if (owner != null && owner != user.uid) {
        // Вход под другим аккаунтом: не переносим чужой прогресс.
        await _repo.writePrevOwnerBackup();
        state = const StreakState();
        await _repo.writeLastOwner(user.uid);
        switchedAccount = true;
      } else if (owner == null) {
        await _repo.writeLastOwner(user.uid); // первый вход: локальный прогресс остаётся
      }

      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();

      if (!doc.exists || doc.data() == null) {
        await saveAll(cloud: false);
        await _pushToCloud();
        return switchedAccount;
      }

      final cloudData = doc.data()!;
      final cloudState = StreakState.fromJson(cloudData);
      final cloudUpdatedAt = _parseCloudTimestamp(cloudData['updated_at']);

      final useCloud = switchedAccount ||
          shouldPreferCloud(
            local: state,
            cloud: cloudState,
            cloudUpdatedAt: cloudUpdatedAt,
          );

      if (useCloud) {
        state = cloudState.copyWith(
          unlockedAchievements: {
            ...cloudState.unlockedAchievements,
            ...state.unlockedAchievements,
          },
          regularUnlocked: {
            ...cloudState.regularUnlocked,
            ...state.regularUnlocked,
          },
          completedLessonIds: {
            ...cloudState.completedLessonIds,
            ...state.completedLessonIds,
          },
        );
      }

      _checkWeekReset();
      await saveAll(cloud: false);
      await _pushToCloud();
      debugPrint(
          'Синхронизация завершена. Источник: ${useCloud ? 'облако' : 'локально'}');
    } catch (e) {
      debugPrint('Ошибка загрузки из облака: $e');
    }
    return switchedAccount;
  }

  // ============================================================
  // СТРИКИ И ЗАМОРОЗКИ
  // ============================================================

  void processGapIfNeeded() {
    unawaited(_processGapIfNeeded());
  }

  Future<void> _processGapIfNeeded({
    bool unlockedSave = false,
    bool persist = true,
  }) async {
    if (state.lastCompletionDate == null) return;

    DateTime dateOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);
    final today = dateOnly(DateTime.now());

    final gap = state.goalConfig.streakMode == StreakMode.weekly
        ? goal_logic.processWeeklyStreakGap(
            sessions: state.sessions,
            lastCompletion: state.lastCompletionDate!,
            lastGapProcessed: state.lastGapProcessedDate,
            now: DateTime.now(),
            streak: state.streakCount,
            freezes: state.streakFreezes,
            weeklyWorkoutsTarget: state.goalConfig.weeklyWorkoutsTarget,
          )
        : logic.processGap(
            lastCompletion: state.lastCompletionDate!,
            lastGapProcessed: state.lastGapProcessedDate,
            now: DateTime.now(),
            streak: state.streakCount,
            freezes: state.streakFreezes,
          );

    if (gap.missed > 0) {
      final newStreak = gap.streak;
      final newFreezes = gap.freezes;
      final newPlanned = Map<int, String>.from(state.plannedWorkouts);
      if (gap.streakLost) newPlanned.clear();

      final prevStreak = state.streakCount;
      if (gap.streakLost && prevStreak > 0) {
        unawaited(AnalyticsService.logStreakLost(lostStreak: prevStreak));
      }
      state = state.copyWith(
        streakCount: newStreak,
        streakFreezes: newFreezes,
        plannedWorkouts: newPlanned,
        lastGapProcessedDate: today,
        todayWorkoutsCount: 0,
        lostStreakCount:
            (gap.streakLost && prevStreak > 0) ? prevStreak : state.lostStreakCount,
        streakLostAt:
            (gap.streakLost && prevStreak > 0) ? DateTime.now() : state.streakLostAt,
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

  int _rollGems(ChestRarity rarity) {
    switch (rarity) {
      case ChestRarity.common:
        return 10 + Random().nextInt(11);
      case ChestRarity.rare:
        return 30 + Random().nextInt(21);
      case ChestRarity.epic:
        return 80 + Random().nextInt(41);
      case ChestRarity.legendary:
        return 200 + Random().nextInt(101);
    }
  }

  void generateDailyQuests({bool syncCloud = true}) {
    unawaited(_generateDailyQuests(syncCloud: syncCloud));
  }

  Future<void> _generateDailyQuests({
    bool syncCloud = true,
    bool unlockedSave = false,
  }) async {
    final now = DateTime.now();
    final todayStr = '${now.year}-${now.month}-${now.day}';
    if (state.questDate == todayStr && state.dailyQuests.length == 3) return;

    final pool = [
      {'id': 'lesson_1', 'title': 'Пройди 1 урок на карте пути', 'xp': 60},
      {'id': 'lesson_clean', 'title': 'Пройди урок без пропусков', 'xp': 75},
      {'id': 'min_15', 'title': 'Тренируйся 15 минут', 'xp': 50},
      {'id': 'min_30', 'title': 'Тренируйся 30 минут', 'xp': 100},
      {'id': 'double', 'title': 'Заверши 2 тренировки за день', 'xp': 150},
      {'id': 'early', 'title': 'Заверши тренировку до 12:00', 'xp': 50},
      {'id': 'night', 'title': 'Заверши тренировку после 20:00', 'xp': 50},
    ];
    pool.shuffle(Random());

    final newQuests = [
      DailyQuest(
          id: pool[0]['id'] as String,
          title: pool[0]['title'] as String,
          xpReward: pool[0]['xp'] as int),
      DailyQuest(
          id: pool[1]['id'] as String,
          title: pool[1]['title'] as String,
          xpReward: pool[1]['xp'] as int),
    ];

    final randomType = workoutTypes[Random().nextInt(workoutTypes.length)];
    newQuests.add(DailyQuest(
        id: 'type_$randomType',
        title: 'Попробуй тип "$randomType"',
        xpReward: 50));

    // Неоткрытые сундуки вчерашнего дня начисляем автоматически, чтобы награда не пропала
    int autoGems = 0;
    int autoXp = 0;
    for (final q in state.dailyQuests) {
      if (q.isCompleted && !q.isRewardClaimed && q.chestRarity != null) {
        autoGems += _rollGems(q.chestRarity!);
        autoXp += q.xpReward;
      }
    }
    if (autoGems > 0 || autoXp > 0) {
      final prev = _pendingAutoClaim;
      _pendingAutoClaim = (
        gems: autoGems + (prev?.gems ?? 0),
        xp: autoXp + (prev?.xp ?? 0),
      );
    }

    state = state.copyWith(
      questDate: todayStr,
      dailyQuests: newQuests,
      crystals: state.crystals + autoGems,
      xp: state.xp + autoXp,
      weeklyXp: state.weeklyXp + autoXp,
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
    bool changed = false;
    final today = DateTime.now();
    final todaySessions = state.sessions
        .where((s) =>
            s.date.year == today.year &&
            s.date.month == today.month &&
            s.date.day == today.day)
        .toList();
    final todaySeconds =
        todaySessions.fold(0, (total, s) => total + s.durationSeconds);
    final todayCount = todaySessions.length;

    final updatedQuests = state.dailyQuests.map((quest) {
      if (quest.isCompleted) return quest;

      bool completed = false;
      if (quest.id == 'lesson_1') {
        completed = completedLesson;
      } else if (quest.id == 'lesson_clean') {
        completed = completedLesson && !skippedAnyStep;
      } else if (quest.id == 'min_15') {
        completed = todaySeconds >= 15 * 60;
      } else if (quest.id == 'min_30') {
        completed = todaySeconds >= 30 * 60;
      } else if (quest.id == 'double') {
        completed = todayCount >= 2;
      } else if (quest.id == 'early') {
        completed = todaySessions.any((s) => s.date.hour < 12);
      } else if (quest.id == 'night') {
        completed = todaySessions.any((s) => s.date.hour >= 20);
      } else if (quest.id.startsWith('type_')) {
        final typeName = quest.id.substring(5);
        completed = todaySessions.any((s) => s.type == typeName);
      }

      if (completed) {
        final rand = Random().nextDouble();
        final ChestRarity rarity;
        if (rand < 0.05) {
          rarity = ChestRarity.legendary;
        } else if (rand < 0.20) {
          rarity = ChestRarity.epic;
        } else if (rand < 0.50) {
          rarity = ChestRarity.rare;
        } else {
          rarity = ChestRarity.common;
        }
        changed = true;
        return quest.copyWith(isCompleted: true, chestRarity: rarity);
      }
      return quest;
    }).toList();

    if (changed) {
      state = state.copyWith(dailyQuests: updatedQuests);
      if (persist) {
        saveAll();
      }
    }
  }

  // ============================================================
  // ЗАВЕРШЕНИЕ ТРЕНИРОВКИ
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
    if (seconds < 10) {
      return (
        leveledUp: false,
        newAchievements: const <Achievement>[],
        boostApplied: false,
      );
    }
    _checkWeekReset();
    await _processGapIfNeeded(persist: false);
    seconds = seconds.clamp(0, maxWorkoutSeconds);
    final oldLevel = level;
    final now = DateTime.now();
    final wasCompletedToday = state.lastCompletionDate != null &&
        state.lastCompletionDate!.year == now.year &&
        state.lastCompletionDate!.month == now.month &&
        state.lastCompletionDate!.day == now.day;

    int baseXp = 10 + (seconds ~/ 60) * 10;
    int earnedXp = baseXp;
    bool boostApplied = state.hasXpBoost;
    if (boostApplied) earnedXp *= 2;

    final newSession = WorkoutSession(
      id: '${now.microsecondsSinceEpoch}',
      date: now,
      type: type,
      durationSeconds: seconds,
      title: title,
      lessonId: lessonId,
      courseId: courseId,
      xpEarned: earnedXp,
      laps: laps,
      exerciseIds: exerciseIds,
      note: note.trim().isNotEmpty ? note.trim() : null,
    );
    final newSessions = [...state.sessions, newSession];
    if (newSessions.length > 365) newSessions.removeAt(0);

    final newNotes = note.trim().isNotEmpty
        ? [WorkoutNote(type: type, text: note.trim(), date: now), ...state.notes]
        : state.notes;

    final counts = Map<String, int>.from(state.workoutTypeCounts);
    counts[type] = (counts[type] ?? 0) + 1;

    final weeklyModeActive = state.goalConfig.streakMode == StreakMode.weekly;
    final int nextStreak;
    if (weeklyModeActive) {
      final target = state.goalConfig.weeklyWorkoutsTarget;
      final prevWeekWorkouts = goal_logic
          .computeWeeklyProgress(state.sessions, state.goalConfig, now)
          .workoutsDone;
      final afterWeekWorkouts = goal_logic
          .computeWeeklyProgress(newSessions, state.goalConfig, now)
          .workoutsDone;
      nextStreak = (prevWeekWorkouts < target && afterWeekWorkouts >= target)
          ? state.streakCount + 1
          : state.streakCount;
    } else {
      nextStreak = wasCompletedToday ? state.streakCount : state.streakCount + 1;
    }
    final nextMaxStreak =
        nextStreak > state.maxStreak ? nextStreak : state.maxStreak;

    state = state.copyWith(
      streakCount: nextStreak,
      maxStreak: nextMaxStreak,
      lastCompletionDate: now,
      totalWorkoutsCompleted: state.totalWorkoutsCompleted + 1,
      totalSecondsSpent: state.totalSecondsSpent + seconds,
      xp: state.xp + earnedXp,
      weeklyXp: state.weeklyXp + earnedXp,
      weekStartDate: state.weekStartDate ?? _currentWeekStart(),
      hasXpBoost: false,
      sessions: newSessions,
      notes: newNotes,
      todayWorkoutsCount: wasCompletedToday ? state.todayWorkoutsCount + 1 : 1,
      workoutTypeCounts: counts,
    );

    evaluateQuests(
      completedLesson: isLesson,
      skippedAnyStep: skippedAnyStep,
      persist: false,
    );

    final newlyUnlocked = <Achievement>[];
    final nowTime = DateTime.now();

    final regUnlocked = Set<String>.from(state.regularUnlocked);
    for (var ach in achievements) {
      if (ach.isSecret) continue;
      final achMet = ach.id == 'first'
          ? state.totalWorkoutsCompleted >= 1
          : state.streakCount >= ach.requiredStreak;
      if (achMet &&
          !regUnlocked.contains(ach.id)) {
        regUnlocked.add(ach.id);
        newlyUnlocked.add(ach);
      }
    }

    final secUnlocked = Set<String>.from(state.unlockedAchievements);
    if ((nowTime.hour >= 22 || nowTime.hour < 4) &&
        !secUnlocked.contains('night_owl')) {
      secUnlocked.add('night_owl');
      newlyUnlocked.add(achievements.firstWhere((a) => a.id == 'night_owl'));
    }
    if (state.todayWorkoutsCount >= 2 &&
        !secUnlocked.contains('marathoner')) {
      secUnlocked.add('marathoner');
      newlyUnlocked.add(achievements.firstWhere((a) => a.id == 'marathoner'));
    }

    state = state.copyWith(
        regularUnlocked: regUnlocked, unlockedAchievements: secUnlocked);

    if (state.streakCount > state.maxStreak) {
      state = state.copyWith(maxStreak: state.streakCount);
    }

    await saveAll();
    // Синхронизируем тренировку через серверную функцию (или кладём в оффлайн-очередь)
    unawaited(BackendService.completeWorkout(seconds: seconds, type: type, lessonId: lessonId));
    unawaited(ReviewService.maybeRequestReview(state.totalWorkoutsCompleted));
    // Тренировка сегодня уже сделана — переносим вечерние напоминания на завтра
    if (!kIsWeb) {
      try {
        final isEn = (ref.read(localeProvider)?.languageCode ??
                PlatformDispatcher.instance.locale.languageCode) ==
            'en';
        await scheduleReminders(
          state.reminderTimes,
          skipToday: true,
          isEn: isEn,
          streakCount: state.streakCount,
          enableEveningRescue: state.streakRescueNotificationsEnabled,
        );
      } catch (_) {}
    }
    return (
      leveledUp: level > oldLevel,
      newAchievements: newlyUnlocked,
      boostApplied: boostApplied
    );
  }

  // ============================================================
  // СУНДУКИ И МАГАЗИН
  // ============================================================

  /// Удаляет ошибочную запись тренировки из истории и пересчитывает статистику.
  Future<void> deleteSession(WorkoutSession target) async {
    final idx = state.sessions.indexWhere(
      (s) =>
          s.id == target.id ||
          (s.date.isAtSameMomentAs(target.date) &&
              s.durationSeconds == target.durationSeconds &&
              s.type == target.type),
    );
    if (idx == -1) return;

    final removed = state.sessions[idx];
    final updatedSessions = [...state.sessions]..removeAt(idx);

    final now = DateTime.now();
    bool sameDay(DateTime a, DateTime b) =>
        a.year == b.year && a.month == b.month && a.day == b.day;

    final wasToday = sameDay(removed.date, now);
    final remainingTodayCount =
        updatedSessions.where((s) => sameDay(s.date, now)).length;

    final counts = Map<String, int>.from(state.workoutTypeCounts);
    if (counts.containsKey(removed.type)) {
      counts[removed.type] = (counts[removed.type]! - 1).clamp(0, 100000);
    }
    counts.removeWhere(
      (k, v) =>
          v <= 0 &&
          !defaultWorkoutTypes.contains(k) &&
          !state.customWorkoutTypes.contains(k),
    );

    final currentWeek = _currentWeekStart();
    final isInCurrentWeek = !removed.date.isBefore(currentWeek);

    DateTime? nextLastCompletion;
    if (updatedSessions.isNotEmpty) {
      nextLastCompletion = updatedSessions
          .map((s) => s.date)
          .reduce((a, b) => a.isAfter(b) ? a : b);
    }

    final remainingRemovedDayCount =
        updatedSessions.where((s) => sameDay(s.date, removed.date)).length;
    int nextStreak = state.streakCount;
    if (state.goalConfig.streakMode == StreakMode.weekly) {
      final target = state.goalConfig.weeklyWorkoutsTarget;
      final beforeRemovedWeek =
          goal_logic.workoutsInWeekFor(state.sessions, removed.date);
      final afterRemovedWeek =
          goal_logic.workoutsInWeekFor(updatedSessions, removed.date);
      if (beforeRemovedWeek >= target && afterRemovedWeek < target) {
        if (isInCurrentWeek) {
          nextStreak = (nextStreak - 1).clamp(0, 10000);
        } else {
          final recomputed = goal_logic.computeWeeklyGoalStreak(
            updatedSessions,
            state.goalConfig,
            now,
          );
          nextStreak = min(nextStreak, recomputed).clamp(0, 10000);
        }
      }
    } else if (remainingRemovedDayCount == 0 && nextStreak > 0) {
      final todayDate = DateTime.utc(now.year, now.month, now.day);
      final removedDate = DateTime.utc(
        removed.date.year,
        removed.date.month,
        removed.date.day,
      );
      final daysAgo = todayDate.difference(removedDate).inDays;
      final recomputed =
          goal_logic.computeDailyStreakFromSessions(updatedSessions, now);
      if (wasToday) {
        final yesterday = DateTime(now.year, now.month, now.day - 1);
        final hasYesterday =
            updatedSessions.any((s) => sameDay(s.date, yesterday));
        nextStreak = hasYesterday
            ? (nextStreak - 1).clamp(0, 10000)
            : min(nextStreak - 1, recomputed).clamp(0, 10000);
      } else if (daysAgo >= 0 && daysAgo <= nextStreak) {
        nextStreak = min(nextStreak, recomputed).clamp(0, 10000);
      }
    }

    state = state.copyWith(
      sessions: updatedSessions,
      totalWorkoutsCompleted:
          (state.totalWorkoutsCompleted - 1).clamp(0, 100000),
      totalSecondsSpent:
          (state.totalSecondsSpent - removed.durationSeconds).clamp(0, 100000000),
      xp: (state.xp - removed.xpEarned).clamp(0, 10000000),
      weeklyXp: isInCurrentWeek
          ? (state.weeklyXp - removed.xpEarned).clamp(0, 1000000)
          : state.weeklyXp,
      workoutTypeCounts: counts,
      todayWorkoutsCount: remainingTodayCount,
      streakCount: nextStreak,
      lastCompletionDate: nextLastCompletion,
      clearLastCompletionDate: nextLastCompletion == null,
    );

    await saveAll();
  }

  Future<({int gems, bool leveledUp})> openChest(DailyQuest quest) async {
    final current = state.dailyQuests
        .where((q) => q.id == quest.id)
        .firstOrNull;
    if (current == null ||
        !current.isCompleted ||
        current.chestRarity == null ||
        current.isRewardClaimed) {
      return (gems: 0, leveledUp: false);
    }

    final oldLevel = level;
    final gems = _rollGems(current.chestRarity!);
    final updatedQuests = state.dailyQuests
        .map((q) => q.id == current.id ? q.copyWith(isRewardClaimed: true) : q)
        .toList();

    state = state.copyWith(
        dailyQuests: updatedQuests,
        crystals: state.crystals + gems,
        xp: state.xp + current.xpReward,
        weeklyXp: state.weeklyXp + current.xpReward);
    final leveledUp = level > oldLevel;
    await saveAll();
    unawaited(BackendService.claimQuestChest(
      questId: current.id,
      rarity: current.chestRarity!.name,
      xpReward: current.xpReward,
    ));
    unawaited(
      AnalyticsService.logChestOpened(chestType: current.chestRarity!.name),
    );
    return (gems: gems, leveledUp: leveledUp);
  }

  Future<bool> buyItem(String itemId) async {
    final rc = RemoteConfigService.current;
    if (itemId == 'freeze') {
      final price = rc.freezePrice;
      if (state.crystals < price) return false;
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
      if (state.crystals < price || state.hasXpBoost) return false;
      state = state.copyWith(crystals: state.crystals - price, hasXpBoost: true);
      await saveAll();
      unawaited(BackendService.purchaseShopItem(itemId: itemId));
      return true;
    }

    return false;
  }

  bool get canRepairStreak => logic.canRepairStreak(
        lostStreak: state.lostStreakCount,
        lostAt: state.streakLostAt,
        now: DateTime.now(),
      );

  /// Восстанавливает сгоревший стрик за кристаллы (в течение 48 часов).
  Future<bool> repairStreak() async {
    final cost = RemoteConfigService.current.streakRepairCost;
    if (!canRepairStreak || state.crystals < cost) {
      return false;
    }
    final now = DateTime.now();
    final yesterday = DateTime(now.year, now.month, now.day - 1, 12);
    final restoredStreak = state.lostStreakCount;
    state = state.copyWith(
      crystals: state.crystals - cost,
      streakCount: restoredStreak,
      lostStreakCount: 0,
      clearStreakLostAt: true,
      lastCompletionDate: yesterday,
      lastGapProcessedDate: DateTime.utc(now.year, now.month, now.day),
    );
    await saveAll();
    unawaited(BackendService.repairStreak(lostStreak: restoredStreak));
    return true;
  }

  int get remainingAdRewardsToday {
    final now = DateTime.now();
    final todayKey = '${now.year}-${now.month}-${now.day}';
    final used = state.adRewardsDate == todayKey ? state.adRewardsCount : 0;
    return (logic.maxRewardedAdsPerDay - used).clamp(0, logic.maxRewardedAdsPerDay);
  }

  /// Начисляет +2 заморозки стрика подписчикам FitStreak Pro один раз в календарный месяц.
  Future<bool> grantMonthlyProFreezesIfNeeded({DateTime? now}) async {
    await ready;
    if (_loadFailed) return false;
    final currentMonth = goal_logic.monthKey(now ?? DateTime.now());
    try {
      final lastGranted = await _repo.readProFreezesMonth();
      if (lastGranted == currentMonth) return false;
      final nextFreezes = (state.streakFreezes + 2).clamp(0, 99);
      state = state.copyWith(streakFreezes: nextFreezes);
      await _repo.writeProFreezesMonth(currentMonth);
      await saveAll();
      unawaited(BackendService.grantProFreezes());
      return true;
    } catch (e) {
      debugPrint('grantMonthlyProFreezesIfNeeded error: $e');
      return false;
    }
  }

  /// Начисляет +25 кристаллов после просмотра Rewarded-видео (не более 2 раз в день).
  Future<bool> claimAdReward() async {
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
  }

  // ============================================================
  // ПРОЧИЕ СЕТТЕРЫ
  // ============================================================

  void setReminderTimes(List<TimeOfDay> times) {
    state = state.copyWith(reminderTimes: times);
    saveAll();
  }

  void setStreakRescueEnabled(bool enabled) {
    state = state.copyWith(streakRescueNotificationsEnabled: enabled);
    saveAll(cloud: false);
  }

  void setCustomCircuit(List<CustomInterval> circuit, int laps) {
    if (circuit.isEmpty) return;
    state = state.copyWith(
        customCircuit: List.unmodifiable(circuit), customLaps: laps.clamp(1, 20));
    saveAll();
  }

  void selectWorkoutType(String type) {
    state = state.copyWith(selectedWorkoutType: type);
    saveAll(cloud: false);
  }

  void planWorkout(int dayIndex, String? type) {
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
    if (type.isEmpty || workoutTypes.contains(type)) return;
    final newSet = Set<String>.from(state.customWorkoutTypes)..add(type);
    final counts = Map<String, int>.from(state.workoutTypeCounts)..[type] = 0;
    state = state.copyWith(
        customWorkoutTypes: newSet,
        workoutTypeCounts: counts,
        selectedWorkoutType: type);
    saveAll();
  }

  void removeCustomWorkoutType(String type) {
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
    if (name.trim().isEmpty) return;
    state = state.copyWith(userName: name.trim());
    saveAll();
  }

  void updateAvatar(int index) {
    state = state.copyWith(avatarIndex: index);
    saveAll();
  }

  void setActiveCourse(String courseId) {
    if (courseId.isEmpty || state.activeCourseId == courseId) return;
    state = state.copyWith(activeCourseId: courseId);
    saveAll();
  }

  void markLessonCompleted(String lessonId) {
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
    final completedProfile = profile.copyWith(onboardingCompleted: true);
    final mode = StreakMode.fromId(completedProfile.streakMode);
    final weeklyWorkouts = completedProfile.weeklyWorkoutsTarget.clamp(2, 7);
    final suggestedMinutes =
        (weeklyWorkouts * (completedProfile.dailyMinutes < 10 ? 15 : completedProfile.dailyMinutes))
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
  }

  // ============================================================
  // ПРОАКТИВНАЯ СИСТЕМА ЦЕЛЕЙ И РЕЖИМ СТРИКА
  // ============================================================

  Future<void> updateGoalConfig(GoalConfig nextConfig) async {
    final prevMode = state.goalConfig.streakMode;
    final modeChanged = prevMode != nextConfig.streakMode;
    var nextStreak = state.streakCount;
    if (modeChanged) {
      final now = DateTime.now();
      nextStreak = nextConfig.streakMode == StreakMode.weekly
          ? goal_logic.computeWeeklyGoalStreak(state.sessions, nextConfig, now)
          : goal_logic.computeDailyStreakFromSessions(state.sessions, now);
    }
    state = state.copyWith(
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
    );
    await saveAll();
  }

  Future<({int xp, int crystals, bool leveledUp})> claimWeeklyGoalReward() async {
    final now = DateTime.now();
    final progress = goal_logic.computeWeeklyProgress(
      state.sessions,
      state.goalConfig,
      now,
    );
    if (!progress.canClaim) {
      return (xp: 0, crystals: 0, leveledUp: false);
    }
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
  }

  Future<({int xp, int crystals, bool leveledUp})> claimMonthlyGoalReward() async {
    final now = DateTime.now();
    final progress = goal_logic.computeMonthlyProgress(
      state.sessions,
      state.goalConfig,
      now,
    );
    if (!progress.canClaim) {
      return (xp: 0, crystals: 0, leveledUp: false);
    }
    final oldLevel = level;
    final nextConfig = state.goalConfig.copyWith(
      claimedMonthlyKeys: {...state.goalConfig.claimedMonthlyKeys, progress.key},
    );
    state = state.copyWith(
      goalConfig: nextConfig,
      xp: state.xp + progress.rewardXp,
      weeklyXp: state.weeklyXp + progress.rewardXp,
      crystals: state.crystals + progress.rewardCrystals,
      regularUnlocked: {...state.regularUnlocked, 'monthly_goal_champ'},
    );
    await saveAll();
    unawaited(BackendService.claimGoalReward(kind: 'monthly', key: progress.key));
    return (
      xp: progress.rewardXp,
      crystals: progress.rewardCrystals,
      leveledUp: level > oldLevel,
    );
  }

  Future<({int xp, int crystals, bool leveledUp})> claimDailyMilestoneReward(
    int milestoneDays,
  ) async {
    if (state.goalConfig.streakMode != StreakMode.daily) {
      return (xp: 0, crystals: 0, leveledUp: false);
    }
    final milestone = goal_logic.dailyStreakMilestones
        .where((m) => m.days == milestoneDays)
        .firstOrNull;
    if (milestone == null) {
      return (xp: 0, crystals: 0, leveledUp: false);
    }
    if (state.streakCount < milestone.days ||
        state.goalConfig.claimedDailyMilestones.contains(milestone.days)) {
      return (xp: 0, crystals: 0, leveledUp: false);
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
  }

  Future<void> acceptGoalAdaptation(
    goal_logic.GoalAdaptationSuggestion suggestion,
  ) async {
    final curKey = goal_logic.weekKey(DateTime.now());
    final next = state.goalConfig.copyWith(
      weeklyWorkoutsTarget: suggestion.suggestedWorkouts,
      weeklyMinutesTarget: suggestion.suggestedMinutes,
      dismissedAdaptationWeekKey: curKey,
    );
    await updateGoalConfig(next);
  }

  Future<void> dismissGoalAdaptation() async {
    final curKey = goal_logic.weekKey(DateTime.now());
    state = state.copyWith(
      goalConfig: state.goalConfig.copyWith(
        dismissedAdaptationWeekKey: curKey,
      ),
    );
    await saveAll();
  }

  // ============================================================
  // СБРОС ЛОКАЛЬНЫХ ДАННЫХ (ВЫХОД / УДАЛЕНИЕ АККАУНТА)
  // ============================================================

  /// Очищает локальный прогресс и привязку к аккаунту без отправки в облако.
  Future<void> resetLocalData({bool clearOwner = true}) async {
    _cloudTimer?.cancel();
    _pendingAutoClaim = null;
    _setLoadFailed(false);

    try {
      await _repo.clearAll(clearOwner: clearOwner);
    } catch (e) {
      debugPrint('resetLocalData error: $e');
    }

    state = const StreakState();
    generateDailyQuests(syncCloud: false);
  }

  // ============================================================
  // ЭКСПОРТ / ИМПОРТ
  // ============================================================

  /// Сырые данные, сохранённые при ошибке загрузки (или null)
  Future<String?> readBackupJson() async {
    try {
      final raw = await _repo.readBackupState();
      if (raw == null) return null;
      return const JsonEncoder.withIndent('  ').convert(raw);
    } catch (e) {
      debugPrint('Не удалось прочитать бэкап: $e');
      return null;
    }
  }

  String exportJson() {
    return const JsonEncoder.withIndent('  ').convert(state.toJson());
  }

  /// Безопасный импорт: восстанавливает только пользовательские настройки
  /// (кастомные круги, типы тренировок, заметки, план и напоминания),
  /// не позволяя накрутить XP, кристаллы или стрик через правку JSON.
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
    if (_loadFailed) return false;
    final data = jsonDecode(jsonString) as Map<String, dynamic>;
    final imported = StreakState.fromJson(data); // бросит исключение до изменения state
    state = mergeSafeImport(state, imported);
    _checkWeekReset();
    await saveAll();
    return true;
  }
}