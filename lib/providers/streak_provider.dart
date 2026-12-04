import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../models/achievement.dart';
import '../models/custom_interval.dart';
import '../models/daily_quest.dart';
import '../models/streak_state.dart';
import '../models/workout_note.dart';
import '../models/workout_session.dart';

final streakProvider = NotifierProvider<StreakNotifier, StreakState>(StreakNotifier.new);

/// true, если локальные данные не удалось прочитать (сохранение заблокировано).
final loadFailedProvider = StateProvider<bool>((ref) => false);

class StreakNotifier extends Notifier<StreakState> {
  static const List<String> defaultWorkoutTypes = ['Силовая', 'Кардио', 'Йога', 'Растяжка'];

  // Флаг: если парсинг при загрузке упал — блокируем saveAll
  /// Максимум секунд, засчитываемых за одну тренировку (защита от «забытого» таймера)
  static const int maxWorkoutSeconds = 3 * 60 * 60;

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

  /// Первая успешная синхронизация с облаком (чтение/разбор документа)
  /// выполнена. Пока флаг не поднят, в облако НЕ пишем: иначе вход офлайн
  /// (doc.get() падает, а owner_uid уже записан) приведёт к тому, что пустое
  /// дефолтное состояние перезапишет весь облачный прогресс (set без merge).
  bool _cloudReady = false;

  // Завершается, когда первичная загрузка из Hive закончилась (успешно или нет)
  final Completer<void> _ready = Completer<void>();
  Future<void> get ready => _ready.future;

  void _setLoadFailed(bool value) {
    _loadFailed = value;
    ref.read(loadFailedProvider.notifier).state = value;
  }

  final List<Achievement> achievements = const [
    Achievement(id: 'first', title: 'Первый шаг', description: 'Завершите 1 тренировку', icon: Icons.flag, requiredStreak: 1),
    Achievement(id: 'week', title: 'Недельный ритм', description: 'Стрик в 7 дней подряд', icon: Icons.local_fire_department, requiredStreak: 7),
    Achievement(id: 'two_weeks', title: 'Железная воля', description: 'Стрик в 14 дней подряд', icon: Icons.bolt, requiredStreak: 14),
    Achievement(id: 'month', title: 'Легенда фитнеса', description: 'Стрик в 30 дней подряд', icon: Icons.military_tech, requiredStreak: 30),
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
    final now = DateTime.now();
    // Через конструктор DateTime — безопаснее при переводе часов
    return DateTime(now.year, now.month, now.day - (now.weekday - 1));
  }

  void _checkWeekReset() {
    final currentWeek = _currentWeekStart();
    final savedWeek = state.weekStartDate;

    if (savedWeek == null ||
        DateTime(savedWeek.year, savedWeek.month, savedWeek.day)
            .isBefore(currentWeek)) {
      state = state.copyWith(weeklyXp: 0, weekStartDate: currentWeek);
    }
  }

  // ============================================================
  // УРОВНИ И ОПЫТ
  // ============================================================

  int _getXpRequirement(int level) {
    if (level <= 10) return level * 100;
    if (level <= 20) return 1000 + (level - 10) * 500;
    return 6000 + (level - 20) * 1000;
  }

  /// Публичный геттер уровня: вычисляет levelInfo один раз и кэширует его
  /// до следующего изменения xp (раньше каждый из четырёх геттеров
  /// перезапускал цикл пересчёта уровня).
  ({int level, int currentXp, int requiredXp})? _levelCache;
  int _levelCacheXp = -1;

  ({int level, int currentXp, int requiredXp}) get cachedLevelInfo {
    if (_levelCache == null || _levelCacheXp != state.xp) {
      _levelCacheXp = state.xp;
      _levelCache = levelInfo;
    }
    return _levelCache!;
  }

  ({int level, int currentXp, int requiredXp}) get levelInfo {
    int level = 1;
    int xpRemaining = state.xp;
    while (true) {
      final req = _getXpRequirement(level);
      if (xpRemaining >= req) {
        xpRemaining -= req;
        level++;
      } else {
        return (level: level, currentXp: xpRemaining, requiredXp: req);
      }
    }
  }

  int get level => levelInfo.level;
  int get currentLevelXp => levelInfo.currentXp;
  int get requiredLevelXp => levelInfo.requiredXp;
  double get levelProgress => currentLevelXp / requiredLevelXp;

  // ============================================================
  // ЗАГРУЗКА
  // ============================================================

  Future<void> _loadData() async {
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
    final box = await Hive.openBox('fitstreak_box');
    final raw = box.get('fitstreak_data');

    if (raw == null) {
      // Первый запуск — дефолтное состояние, всё ок
      _setLoadFailed(false);
      processGapIfNeeded();
      generateDailyQuests();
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
      await box.put('fitstreak_data_backup', raw);
      _setLoadFailed(true);
      return; // Не вызываем processGap/quests/saveAll — ждём ручного разбора
    }

    _checkWeekReset();
    processGapIfNeeded();
    generateDailyQuests();
  }

  /// Вызывается из home_screen при возврате приложения (AppLifecycleState.resumed)
  Future<void> reloadState() async {
    if (_loadFailed) {
      // При ошибке парсинга не трогаем ничего, пока пользователь не разберётся
      return;
    }

    final box = await Hive.openBox('fitstreak_box');
    final raw = box.get('fitstreak_data');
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

  static const String _ownerKey = 'owner_uid';

  Timer? _cloudTimer;
  static const _cloudDelay = Duration(seconds: 2);

  /// Локально сохраняем сразу, в облако — не чаще раза в пару секунд:
  /// серия быстрых изменений даёт одну запись в Firestore.
  /// [cloud] = false — только локально (например, выбор типа тренировки).
  Future<void> saveAll({bool cloud = true}) async {
    // Защита: если парсинг при старте упал — не перезаписываем данные
    if (_loadFailed) {
      debugPrint(
          'saveAll заблокирован: предыдущая загрузка упала. Сырые данные в fitstreak_data_backup');
      return;
    }

    final box = await Hive.openBox('fitstreak_box');
    await box.put('fitstreak_data', state.toJson());
    // Метка локального сохранения в UTC — для корректного LWW-сравнения
    // между устройствами в разных таймзонах.
    await box.put('local_updated_at', DateTime.now().toUtc().toIso8601String());

    if (!cloud) return;
    _cloudTimer?.cancel();
    _cloudTimer = Timer(_cloudDelay, () {
      _pushToCloud();
    });
  }

  /// Немедленно отправляет отложенные изменения (вызывать при сворачивании
  /// приложения). Ничего не делает, если отправлять нечего.
  Future<void> flushCloud() async {
    if (_cloudTimer == null || !_cloudTimer!.isActive) return;
    _cloudTimer!.cancel();
    await _pushToCloud();
  }

  Future<void> _pushToCloud() async {
    if (_loadFailed) return;
    // Ещё ни разу успешно не прочитали облако — любое действие, вызвавшее
    // saveAll, может отправить устаревшее/пустое состояние и затереть прогресс.
    if (!_cloudReady) return;
    if (Firebase.apps.isEmpty) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final box = await Hive.openBox('fitstreak_box');
    // Локальные данные принадлежат другому аккаунту — в облако не пишем,
    // пока loadFromCloud не разберётся со сменой аккаунта.
    final owner = box.get(_ownerKey) as String?;
    if (owner != null && owner != user.uid) {
      debugPrint('saveAll: локальные данные другого аккаунта, облако пропущено');
      return;
    }

    final data = state.toJson();
    try {
      // Без merge: личный документ целиком принадлежит владельцу, иначе удалённые
      // ключи вложенных словарей (planned_workouts) остаются в облаке.
      // updated_at — серверная метка для корректного LWW-разрешения конфликтов
      // (не зависит от часов/таймзоны устройства).
      data['updated_at'] = FieldValue.serverTimestamp();
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .set(data);

      await FirebaseFirestore.instance
          .collection('leaderboard')
          .doc(user.uid)
          .set({
            'user_name': state.userName,
            'xp': state.xp,
            'weekly_xp': state.weeklyXp, // для недельной лиги
            'avatar_index': state.avatarIndex,
          }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Ошибка сохранения в облако: $e');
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
      final box = await Hive.openBox('fitstreak_box');
      final owner = box.get(_ownerKey) as String?;

      // Читаем облако ДО записи владельца и ДО любых изменений состояния:
      // если get() упадёт (офлайн), ничего не трогаем — _cloudReady не поднят,
      // _pushToCloud блокирован, облачный прогресс в безопасности.
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get(const GetOptions(source: Source.server));

      if (owner != null && owner != user.uid) {
        // Вход под другим аккаунтом: не переносим чужой прогресс.
        // Владелец меняется только здесь — после успешного чтения облака.
        await box.put('fitstreak_data_prev_owner', box.get('fitstreak_data'));
        state = const StreakState();
        await box.put(_ownerKey, user.uid);
        switchedAccount = true;
      } else if (owner == null) {
        await box.put(_ownerKey, user.uid); // первый вход: локальный прогресс остаётся
      }

      _cloudReady = true; // чтение прошло успешно — можно писать в облако

      if (!doc.exists || doc.data() == null) {
        await saveAll();
        return switchedAccount;
      }

      final cloudData = doc.data()!;
      final cloudState = StreakState.fromJson(cloudData);

      // Разрешение конфликта: сначала — last-write-wins по серверной метке
      // updated_at (FieldValue.serverTimestamp, не зависит от таймзон устройств).
      final cloudUpdatedAt =
          (cloudData['updated_at'] as Timestamp?)?.toDate();
      final localUpdatedAt = box.get('local_updated_at') as String?;
      final localUpdatedDt =
          localUpdatedAt == null ? null : DateTime.tryParse(localUpdatedAt);

      bool useCloud;
      if (switchedAccount) {
        // Новый аккаунт на устройстве — всегда берём облако.
        useCloud = true;
      } else if (cloudUpdatedAt != null && localUpdatedDt != null) {
        useCloud = !cloudUpdatedAt.isBefore(localUpdatedDt);
      } else {
        // Метки нет (первая синхронизация или старый документ) — эвристика:
        // больше XP / стрик / свежее дата последней тренировки.
        // NOTE: корректное решение — слияние по полям (счётчики max,
        // sessions union по id) или транзакция; требует миграции данных.
        final localXp = state.xp;
        final localStreak = state.streakCount;
        final localLastCompletion = state.lastCompletionDate;
        final cloudXp = cloudState.xp;
        final cloudStreak = cloudState.streakCount;
        final cloudLastCompletion = cloudState.lastCompletionDate;

        useCloud = (cloudXp > localXp) ||
            (cloudStreak > localStreak) ||
            (cloudLastCompletion != null &&
                (localLastCompletion == null ||
                    cloudLastCompletion.isAfter(localLastCompletion)));
      }

      if (useCloud) {
        state = cloudState;
      }

      _checkWeekReset();
      await saveAll();
      debugPrint(
          'Синхронизация завершена. Источник: ${useCloud ? 'облако' : 'локально'}');
    } catch (e) {
      // Офлайн/ошибка сети: состояние и owner НЕ меняли, в облако не пишем,
      // пока не выполним хотя бы одно успешное чтение.
      debugPrint('Ошибка загрузки из облака: $e');
    }
    return switchedAccount;
  }

  // ============================================================
  // СТРИКИ И ЗАМОРОЗКИ
  // ============================================================

  void processGapIfNeeded() {
    // Инвариант: streakCount > 0 требует даты последней тренировки.
    // Импортированный/битый стейт без даты не может «гореть» корректно —
    // обнуляем стрик, иначе он навсегда останется живым.
    if (state.lastCompletionDate == null) {
      if (state.streakCount > 0) {
        state = state.copyWith(streakCount: 0);
        saveAll();
      }
      return;
    }

    DateTime dateOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);
    final today = dateOnly(DateTime.now());
    final lastDay = dateOnly(state.lastCompletionDate!);

    final charged = state.lastGapProcessedDate == null
        ? lastDay
        : dateOnly(state.lastGapProcessedDate!).subtract(const Duration(days: 1));

    final anchor = charged.isAfter(lastDay) ? charged : lastDay;
    final missed = today.difference(anchor).inDays - 1;

    if (missed > 0) {
      int newStreak = state.streakCount;
      int newFreezes = state.streakFreezes;
      final newPlanned = Map<int, String>.from(state.plannedWorkouts);

      if (newFreezes >= missed) {
        newFreezes -= missed;
      } else {
        newStreak = 0;
        newFreezes = 0;
        newPlanned.clear();
      }

      state = state.copyWith(
        streakCount: newStreak,
        streakFreezes: newFreezes,
        plannedWorkouts: newPlanned,
        lastGapProcessedDate: today,
        todayWorkoutsCount: 0,
      );
      saveAll();
    } else if (state.lastGapProcessedDate == null ||
        !dateOnly(state.lastGapProcessedDate!).isAtSameMomentAs(today)) {
      state = state.copyWith(lastGapProcessedDate: today);
      saveAll();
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

  void generateDailyQuests() {
    final now = DateTime.now();
    final todayStr = '${now.year}-${now.month}-${now.day}';
    if (state.questDate == todayStr && state.dailyQuests.length == 3) return;

    final pool = [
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
    saveAll();
  }

  void evaluateQuests() {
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
      if (quest.id == 'min_15') {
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
        final rarity = rand < 0.05
            ? ChestRarity.legendary
            : rand < 0.20
                ? ChestRarity.epic
                : rand < 0.50
                    ? ChestRarity.rare
                    : ChestRarity.common;
        changed = true;
        return quest.copyWith(isCompleted: true, chestRarity: rarity);
      }
      return quest;
    }).toList();

    if (changed) {
      state = state.copyWith(dailyQuests: updatedQuests);
      saveAll();
    }
  }

  // ============================================================
  // ЗАВЕРШЕНИЕ ТРЕНИРОВКИ
  // ============================================================

  Future<({bool leveledUp, List<Achievement> newAchievements, bool boostApplied})>
      finishWorkout(int seconds, String note, {required String type}) async {
    // Смена дня/недели при незакрытом через полночь приложении:
    // иначе XP попадёт в старую неделю, а квесты зачтут «вчерашние» сессии.
    _checkWeekReset();
    generateDailyQuests();

    seconds = seconds.clamp(0, maxWorkoutSeconds);
    final oldLevel = level;
    final now = DateTime.now();
    final wasCompletedToday = state.lastCompletionDate != null &&
        state.lastCompletionDate!.year == now.year &&
        state.lastCompletionDate!.month == now.month &&
        state.lastCompletionDate!.day == now.day;

    final newSession =
        WorkoutSession(date: now, type: type, durationSeconds: seconds);
    final newSessions = [...state.sessions, newSession];
    if (newSessions.length > 365) newSessions.removeAt(0);

    int baseXp = 10 + (seconds ~/ 60) * 10;
    int earnedXp = baseXp;
    bool boostApplied = state.hasXpBoost;
    if (boostApplied) earnedXp *= 2;

    final newNotes = note.trim().isNotEmpty
        ? [WorkoutNote(type: type, text: note.trim(), date: now), ...state.notes]
        : state.notes;

    final counts = Map<String, int>.from(state.workoutTypeCounts);
    counts[type] = (counts[type] ?? 0) + 1;

    state = state.copyWith(
      streakCount: wasCompletedToday ? state.streakCount : state.streakCount + 1,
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

    evaluateQuests();

    final newlyUnlocked = <Achievement>[];
    final nowTime = DateTime.now();

    final regUnlocked = Set<String>.from(state.regularUnlocked);
    for (var ach in achievements) {
      if (ach.isSecret) continue;
      if (state.streakCount >= ach.requiredStreak &&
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
    return (
      leveledUp: level > oldLevel,
      newAchievements: newlyUnlocked,
      boostApplied: boostApplied
    );
  }

  // ============================================================
  // СУНДУКИ И МАГАЗИН
  // ============================================================

  /// Открывает сундук квеста. Ищем квест в состоянии по id (а не мутируем
  /// переданный из UI экземпляр): после reloadState в state лежат новые
  /// объекты, и клейм «отсоединённого» квеста приводил к повторной награде.
  Future<int> openChest(String questId) async {
    final i = state.dailyQuests.indexWhere((q) => q.id == questId);
    if (i < 0) return 0;
    final q = state.dailyQuests[i];
    if (q.chestRarity == null || q.isRewardClaimed) return 0;

    final gems = _rollGems(q.chestRarity!);

    final quests = [...state.dailyQuests];
    quests[i] = q.copyWith(isRewardClaimed: true);
    state = state.copyWith(
        dailyQuests: quests,
        crystals: state.crystals + gems,
        xp: state.xp + q.xpReward,
        weeklyXp: state.weeklyXp + q.xpReward);
    await saveAll();
    return gems;
  }

  Future<bool> buyItem(String itemId) async {
    if (itemId == 'freeze') {
      if (state.crystals < 100) return false;
      state = state.copyWith(
        crystals: state.crystals - 100,
        streakFreezes: state.streakFreezes + 1,
      );
      await saveAll();
      return true;
    }

    if (itemId == 'xp_boost') {
      if (state.crystals < 150 || state.hasXpBoost) return false;
      state = state.copyWith(crystals: state.crystals - 150, hasXpBoost: true);
      await saveAll();
      return true;
    }

    return false;
  }

  // ============================================================
  // ПРОЧИЕ СЕТТЕРЫ
  // ============================================================

  void setReminderTimes(List<TimeOfDay> times) {
    // Дедупликация: два одинаковых времени = одно напоминание.
    final seen = <String>{};
    final deduped = <TimeOfDay>[];
    for (final t in times) {
      final key = '${t.hour}:${t.minute}';
      if (seen.add(key)) deduped.add(t);
    }
    state = state.copyWith(reminderTimes: deduped);
    saveAll();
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

  void updateUserName(String name) {
    if (name.trim().isEmpty) return;
    state = state.copyWith(userName: name.trim());
    saveAll();
  }

  void updateAvatar(int index) {
    state = state.copyWith(avatarIndex: index);
    saveAll();
  }

  // ============================================================
  // ЭКСПОРТ / ИМПОРТ
  // ============================================================

  /// Сырые данные, сохранённые при ошибке загрузки (или null)
  Future<String?> readBackupJson() async {
    try {
      final box = await Hive.openBox('fitstreak_box');
      final raw = box.get('fitstreak_data_backup');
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

  Future<void> importJson(String jsonString) async {
    final data = jsonDecode(jsonString) as Map<String, dynamic>;
    final imported = StreakState.fromJson(data); // бросит исключение до изменения state
    state = imported;
    _setLoadFailed(false); // импорт — осознанное восстановление, разблокируем сохранение
    _checkWeekReset();
    processGapIfNeeded();    // пропуски/сгоревший стрик должны примениться сразу,
    generateDailyQuests();   // а не «догоняться» на следующем resume
    await saveAll();
  }
}