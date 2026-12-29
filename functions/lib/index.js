"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.verifyRuStorePurchase = exports.grantProFreezes = exports.claimAdReward = exports.repairStreak = exports.purchaseShopItem = exports.claimGoalReward = exports.claimQuestChest = exports.completeWorkout = exports.revenueCatWebhook = exports.processWeeklyLeagues = void 0;
const crypto = require("node:crypto");
const admin = require("firebase-admin");
const https_1 = require("firebase-functions/v2/https");
const logic_1 = require("./logic");
admin.initializeApp();
var leagues_1 = require("./leagues");
Object.defineProperty(exports, "processWeeklyLeagues", { enumerable: true, get: function () { return leagues_1.processWeeklyLeagues; } });
var revenuecat_1 = require("./revenuecat");
Object.defineProperty(exports, "revenueCatWebhook", { enumerable: true, get: function () { return revenuecat_1.revenueCatWebhook; } });
const db = admin.firestore();
const ENFORCE_APP_CHECK = process.env.ENFORCE_APP_CHECK === "true";
function sanitizeOpId(rawOpId) {
    if (typeof rawOpId !== "string")
        return null;
    const cleaned = rawOpId.trim().replace(/[^a-zA-Z0-9_-]/g, "_").slice(0, 100);
    return cleaned.length > 0 ? cleaned : null;
}
function resolveUserTz(data, requestedOffset, now) {
    const res = (0, logic_1.resolveEffectiveTzOffset)({
        requestedOffset,
        savedOffset: typeof data._last_tz_offset_minutes === "number"
            ? data._last_tz_offset_minutes
            : null,
        lastChangeAtIso: data._last_tz_change_at
            ? String(data._last_tz_change_at)
            : null,
        now,
    });
    return {
        tzOffsetMinutes: res.tzOffsetMinutes,
        tzPatch: res.changed
            ? {
                _last_tz_offset_minutes: res.tzOffsetMinutes,
                _last_tz_change_at: now.toISOString(),
            }
            : {},
    };
}
async function runIdempotentTx(uid, fnName, rawOpId, body) {
    const opId = sanitizeOpId(rawOpId);
    const opRef = opId
        ? db.collection("users").doc(uid).collection("processed_ops").doc(`${fnName}_${opId}`)
        : null;
    return db.runTransaction(async (tx) => {
        if (opRef) {
            const existingOp = await tx.get(opRef);
            if (existingOp.exists) {
                const cached = existingOp.data()?.result;
                if (cached && typeof cached === "object") {
                    return cached;
                }
            }
        }
        const result = await body(tx);
        if (opRef) {
            tx.set(opRef, {
                fn: fnName,
                result,
                created_at: admin.firestore.FieldValue.serverTimestamp(),
            });
        }
        return result;
    });
}
/**
 * Серверное завершение тренировки (часовые пояса, заморозки, daily/weekly стрики, идемпотентный opId).
 */
exports.completeWorkout = (0, https_1.onCall)({ enforceAppCheck: ENFORCE_APP_CHECK }, async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
        throw new https_1.HttpsError("unauthenticated", "Требуется авторизация.");
    }
    const rawSeconds = Number(request.data?.seconds ?? 0);
    const type = String(request.data?.type ?? "Силовая").slice(0, 30);
    const lessonId = request.data?.lessonId
        ? String(request.data.lessonId).slice(0, 60)
        : null;
    if (!Number.isFinite(rawSeconds) || rawSeconds < 10) {
        throw new https_1.HttpsError("invalid-argument", "Тренировка слишком короткая.");
    }
    const now = new Date();
    const userRef = db.collection("users").doc(uid);
    const lbRef = db.collection("leaderboard").doc(uid);
    return runIdempotentTx(uid, "completeWorkout", request.data?.opId, async (tx) => {
        const snap = await tx.get(userRef);
        const data = snap.exists ? snap.data() : {};
        const { tzOffsetMinutes, tzPatch } = resolveUserTz(data, request.data?.tzOffsetMinutes, now);
        const todayKey = (0, logic_1.localDateKeyWithOffset)(now, tzOffsetMinutes);
        const monthKey = (0, logic_1.localMonthKey)(now, tzOffsetMinutes);
        const goalCfg = data.goal_config && typeof data.goal_config === "object" ? data.goal_config : {};
        const computed = (0, logic_1.computeWorkoutUpdate)({
            now,
            rawSeconds,
            tzOffsetMinutes,
            prevXp: Number(data.xp ?? 0),
            prevWeeklyXp: Number(data.weekly_xp ?? 0),
            savedWeekIso: String(data.week_start_date ?? ""),
            prevStreak: Number(data.streak_count ?? 0),
            prevMaxStreak: Number(data.max_streak ?? 0),
            prevFreezes: Number(data.streak_freezes ?? 0),
            prevLostStreak: Number(data.lost_streak_count ?? 0),
            prevStreakLostAt: data.streak_lost_at ? String(data.streak_lost_at) : null,
            prevHasBoost: Boolean(data.has_xp_boost ?? false),
            prevLastCompletionDate: data.last_completion_date
                ? String(data.last_completion_date)
                : null,
            dailyXpDate: String(data._daily_xp_date ?? ""),
            dailyXpEarned: Number(data._daily_xp_earned ?? 0),
            isWeeklyMode: String(goalCfg.streak_mode ?? "daily") === "weekly",
            weeklyTarget: Number(goalCfg.weekly_workouts_target ?? 4),
            savedWeekKey: String(data._weekly_workouts_key ?? ""),
            prevWeekCount: Number(data._weekly_workouts_count ?? 0),
        });
        const prevDailyDate = String(data._daily_workouts_date ?? "");
        const nextDailyWorkouts = prevDailyDate === todayKey ? Number(data._daily_workouts_count ?? 0) + 1 : 1;
        const prevMonthKey = String(data._monthly_workouts_key ?? "");
        const nextMonthlyWorkouts = prevMonthKey === monthKey ? Number(data._monthly_workouts_count ?? 0) + 1 : 1;
        const completedLessons = Array.isArray(data.completed_lesson_ids)
            ? [...data.completed_lesson_ids]
            : [];
        if (lessonId && !completedLessons.includes(lessonId)) {
            completedLessons.push(lessonId);
        }
        const userName = String(data.user_name ?? "Атлет").slice(0, 30);
        const avatarIndex = Number(data.avatar_index ?? 0);
        const division = String(data.league_division ?? "bronze");
        tx.set(userRef, {
            xp: computed.xp,
            weekly_xp: computed.weeklyXp,
            week_start_date: computed.weekStartIso,
            streak_count: computed.streakCount,
            max_streak: computed.maxStreak,
            streak_freezes: computed.streakFreezes,
            lost_streak_count: computed.lostStreakCount,
            streak_lost_at: computed.streakLostAt,
            last_completion_date: now.toISOString(),
            total_workouts_completed: Number(data.total_workouts_completed ?? 0) + 1,
            total_seconds_spent: Number(data.total_seconds_spent ?? 0) + computed.seconds,
            has_xp_boost: computed.nextHasBoost,
            completed_lesson_ids: completedLessons,
            _daily_xp_date: computed.dailyXpDate,
            _daily_xp_earned: computed.dailyXpEarned,
            _daily_workouts_date: todayKey,
            _daily_workouts_count: nextDailyWorkouts,
            _weekly_workouts_key: computed.weekKey,
            _weekly_workouts_count: computed.nextWeekCount,
            _monthly_workouts_key: monthKey,
            _monthly_workouts_count: nextMonthlyWorkouts,
            ...tzPatch,
            updated_at: admin.firestore.FieldValue.serverTimestamp(),
        }, { merge: true });
        tx.set(lbRef, {
            user_name: userName,
            xp: computed.xp,
            weekly_xp: computed.weeklyXp,
            avatar_index: avatarIndex,
            division,
            updated_at: admin.firestore.FieldValue.serverTimestamp(),
        }, { merge: true });
        return {
            earnedXp: computed.earnedXp,
            xp: computed.xp,
            weeklyXp: computed.weeklyXp,
            streakCount: computed.streakCount,
            maxStreak: computed.maxStreak,
            boostApplied: computed.boostApplied,
            workoutType: type,
        };
    });
});
/**
 * Серверное открытие сундука за выполненный ежедневный квест.
 */
exports.claimQuestChest = (0, https_1.onCall)({ enforceAppCheck: ENFORCE_APP_CHECK }, async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
        throw new https_1.HttpsError("unauthenticated", "Требуется авторизация.");
    }
    const questId = String(request.data?.questId ?? "");
    const rarity = String(request.data?.rarity ?? "common");
    const now = new Date();
    const userRef = db.collection("users").doc(uid);
    const lbRef = db.collection("leaderboard").doc(uid);
    return runIdempotentTx(uid, "claimQuestChest", request.data?.opId, async (tx) => {
        const snap = await tx.get(userRef);
        const data = snap.exists ? snap.data() : {};
        const { tzOffsetMinutes, tzPatch } = resolveUserTz(data, request.data?.tzOffsetMinutes, now);
        const todayKey = (0, logic_1.localDateKeyWithOffset)(now, tzOffsetMinutes);
        const claimedDate = String(data._claimed_quests_date ?? "");
        const claimedIds = claimedDate === todayKey && Array.isArray(data._claimed_quest_ids)
            ? data._claimed_quest_ids.map(String)
            : [];
        const dailyWorkoutsCount = String(data._daily_workouts_date ?? "") === todayKey
            ? Number(data._daily_workouts_count ?? 0)
            : 0;
        const check = (0, logic_1.validateQuestClaim)({
            questId,
            rarity,
            claimedIdsToday: claimedIds,
            dailyWorkoutsCount,
            rngValue: Math.random(),
            rarityRng: Math.random(),
        });
        if (!check.ok) {
            throw new https_1.HttpsError(check.code, check.message);
        }
        const newCrystals = Number(data.crystals ?? 0) + check.gems;
        const newXp = Number(data.xp ?? 0) + check.xpReward;
        const newWeeklyXp = Number(data.weekly_xp ?? 0) + check.xpReward;
        const nextClaimedIds = [...claimedIds, questId];
        tx.set(userRef, {
            crystals: newCrystals,
            xp: newXp,
            weekly_xp: newWeeklyXp,
            _claimed_quests_date: todayKey,
            _claimed_quest_ids: nextClaimedIds,
            ...tzPatch,
            updated_at: admin.firestore.FieldValue.serverTimestamp(),
        }, { merge: true });
        tx.set(lbRef, {
            xp: newXp,
            weekly_xp: newWeeklyXp,
            updated_at: admin.firestore.FieldValue.serverTimestamp(),
        }, { merge: true });
        return {
            rarity: check.rolledRarity,
            gems: check.gems,
            xp: newXp,
            weeklyXp: newWeeklyXp,
            crystals: newCrystals,
        };
    });
});
/**
 * Серверная выдача награды за цель недели, цель месяца или веху ежедневного стрика.
 */
exports.claimGoalReward = (0, https_1.onCall)({ enforceAppCheck: ENFORCE_APP_CHECK }, async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
        throw new https_1.HttpsError("unauthenticated", "Требуется авторизация.");
    }
    const kind = String(request.data?.kind ?? "");
    const rawKey = String(request.data?.key ?? "");
    const milestoneDays = Number(request.data?.milestoneDays ?? 0);
    const now = new Date();
    const userRef = db.collection("users").doc(uid);
    const lbRef = db.collection("leaderboard").doc(uid);
    return runIdempotentTx(uid, "claimGoalReward", request.data?.opId, async (tx) => {
        const snap = await tx.get(userRef);
        const data = snap.exists ? snap.data() : {};
        const { tzOffsetMinutes, tzPatch } = resolveUserTz(data, request.data?.tzOffsetMinutes, now);
        const expectedWeekKey = (0, logic_1.localWeekKey)(now, tzOffsetMinutes);
        const expectedMonthKey = (0, logic_1.localMonthKey)(now, tzOffsetMinutes);
        const claimedKeys = Array.isArray(data._claimed_goal_keys)
            ? data._claimed_goal_keys.map(String)
            : [];
        const claimedDailyMilestones = Array.isArray(data._claimed_daily_milestones)
            ? data._claimed_daily_milestones.map(String)
            : [];
        const goalCfg = data.goal_config && typeof data.goal_config === "object" ? data.goal_config : {};
        const weeklyCount = String(data._weekly_workouts_key ?? "") === expectedWeekKey
            ? Number(data._weekly_workouts_count ?? 0)
            : 0;
        const monthlyCount = String(data._monthly_workouts_key ?? "") === expectedMonthKey
            ? Number(data._monthly_workouts_count ?? 0)
            : 0;
        const weeklyTarget = Math.min(Math.max(Number(goalCfg.weekly_workouts_target ?? 4), 2), 7);
        const rawMonthlyTarget = Number(goalCfg.monthly_workouts_target ?? 0);
        const monthlyTarget = rawMonthlyTarget > 0 ? rawMonthlyTarget : weeklyTarget * 4;
        const check = (0, logic_1.validateGoalClaim)({
            kind,
            rawKey,
            milestoneDays,
            claimedKeys,
            streakCount: Number(data.streak_count ?? 0),
            weeklyWorkoutsCount: weeklyCount,
            weeklyTarget,
            monthlyWorkoutsCount: monthlyCount,
            monthlyTarget,
            expectedWeekKey,
            expectedMonthKey,
            claimedDailyMilestones,
        });
        if (!check.ok) {
            throw new https_1.HttpsError(check.code, check.message);
        }
        const trimmedKeys = [...claimedKeys, check.claimToken].slice(-100);
        const nextDailyMilestones = kind === "daily_milestone"
            ? [...claimedDailyMilestones, `daily_${milestoneDays}`]
            : claimedDailyMilestones;
        const newXp = Number(data.xp ?? 0) + check.rewardXp;
        const newWeeklyXp = Number(data.weekly_xp ?? 0) + check.rewardXp;
        const newCrystals = Number(data.crystals ?? 0) + check.rewardCrystals;
        tx.set(userRef, {
            xp: newXp,
            weekly_xp: newWeeklyXp,
            crystals: newCrystals,
            _claimed_goal_keys: trimmedKeys,
            ...(kind === "daily_milestone"
                ? { _claimed_daily_milestones: nextDailyMilestones }
                : {}),
            ...tzPatch,
            updated_at: admin.firestore.FieldValue.serverTimestamp(),
        }, { merge: true });
        tx.set(lbRef, {
            xp: newXp,
            weekly_xp: newWeeklyXp,
            updated_at: admin.firestore.FieldValue.serverTimestamp(),
        }, { merge: true });
        return {
            xp: newXp,
            weeklyXp: newWeeklyXp,
            crystals: newCrystals,
            rewardXp: check.rewardXp,
            rewardCrystals: check.rewardCrystals,
        };
    });
});
/**
 * Серверная покупка предмета в магазине в транзакции.
 */
exports.purchaseShopItem = (0, https_1.onCall)({ enforceAppCheck: ENFORCE_APP_CHECK }, async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
        throw new https_1.HttpsError("unauthenticated", "Требуется авторизация.");
    }
    const itemId = String(request.data?.itemId ?? "");
    const price = logic_1.SHOP_PRICES[itemId];
    if (!price) {
        throw new https_1.HttpsError("invalid-argument", "Неизвестный товар.");
    }
    const userRef = db.collection("users").doc(uid);
    return runIdempotentTx(uid, "purchaseShopItem", request.data?.opId, async (tx) => {
        const snap = await tx.get(userRef);
        const data = snap.exists ? snap.data() : {};
        const crystals = Number(data.crystals ?? 0);
        if (crystals < price) {
            throw new https_1.HttpsError("failed-precondition", "Недостаточно кристаллов.");
        }
        if (itemId === "xp_boost" && Boolean(data.has_xp_boost ?? false)) {
            throw new https_1.HttpsError("failed-precondition", "Буст уже активен.");
        }
        const newCrystals = crystals - price;
        const updates = {
            crystals: newCrystals,
            updated_at: admin.firestore.FieldValue.serverTimestamp(),
        };
        if (itemId === "freeze") {
            const freezeCap = data.is_pro === true ? logic_1.MAX_PRO_FREEZES : logic_1.MAX_FREE_FREEZES;
            const currentFreezes = Number(data.streak_freezes ?? 0);
            if (currentFreezes >= freezeCap) {
                throw new https_1.HttpsError("failed-precondition", "Достигнут лимит заморозок.");
            }
            updates.streak_freezes = Math.min(currentFreezes + 1, freezeCap);
        }
        else if (itemId === "xp_boost") {
            updates.has_xp_boost = true;
            updates.xp_boost_expires_at = new Date(Date.now() + 30 * 60 * 1000).toISOString();
        }
        tx.set(userRef, updates, { merge: true });
        return {
            success: true,
            crystals: newCrystals,
            streakFreezes: Number(updates.streak_freezes ?? data.streak_freezes ?? 0),
            hasXpBoost: Boolean(updates.has_xp_boost ?? data.has_xp_boost ?? false),
        };
    });
});
/**
 * Серверное восстановление сгоревшего стрика за кристаллы (строго по серверному lost_streak_count в окне 48 ч).
 */
exports.repairStreak = (0, https_1.onCall)({ enforceAppCheck: ENFORCE_APP_CHECK }, async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
        throw new https_1.HttpsError("unauthenticated", "Требуется авторизация.");
    }
    const now = new Date();
    const userRef = db.collection("users").doc(uid);
    return runIdempotentTx(uid, "repairStreak", request.data?.opId, async (tx) => {
        const snap = await tx.get(userRef);
        const data = snap.exists ? snap.data() : {};
        const check = (0, logic_1.resolveRepairStreak)({
            serverLostStreak: Number(data.lost_streak_count ?? 0),
            streakLostAtIso: data.streak_lost_at ? String(data.streak_lost_at) : null,
            now,
            crystals: Number(data.crystals ?? 0),
            currentStreak: Number(data.streak_count ?? 0),
            maxStreak: Number(data.max_streak ?? 0),
        });
        if (!check.ok) {
            throw new https_1.HttpsError(check.code, check.message);
        }
        tx.set(userRef, {
            crystals: check.newCrystals,
            streak_count: check.restoredStreak,
            max_streak: check.newMaxStreak,
            lost_streak_count: 0,
            streak_lost_at: null,
            last_completion_date: now.toISOString(),
            updated_at: admin.firestore.FieldValue.serverTimestamp(),
        }, { merge: true });
        return { success: true, crystals: check.newCrystals, streakCount: check.restoredStreak };
    });
});
/**
 * Серверное начисление кристаллов за добровольный просмотр Rewarded-видео (до 2 раз/день).
 */
exports.claimAdReward = (0, https_1.onCall)({ enforceAppCheck: ENFORCE_APP_CHECK }, async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
        throw new https_1.HttpsError("unauthenticated", "Требуется авторизация.");
    }
    const now = new Date();
    const userRef = db.collection("users").doc(uid);
    return runIdempotentTx(uid, "claimAdReward", request.data?.opId, async (tx) => {
        const snap = await tx.get(userRef);
        const data = snap.exists ? snap.data() : {};
        const { tzOffsetMinutes, tzPatch } = resolveUserTz(data, request.data?.tzOffsetMinutes, now);
        const todayKey = (0, logic_1.localDateKeyWithOffset)(now, tzOffsetMinutes);
        const lastDate = String(data._ad_rewards_date ?? "");
        const used = lastDate === todayKey ? Number(data._ad_rewards_count ?? 0) : 0;
        if (used >= logic_1.MAX_REWARDED_ADS_PER_DAY) {
            throw new https_1.HttpsError("resource-exhausted", "Дневной лимит наград исчерпан.");
        }
        const newCrystals = Number(data.crystals ?? 0) + logic_1.REWARDED_AD_CRYSTALS;
        tx.set(userRef, {
            crystals: newCrystals,
            _ad_rewards_date: todayKey,
            _ad_rewards_count: used + 1,
            ...tzPatch,
            updated_at: admin.firestore.FieldValue.serverTimestamp(),
        }, { merge: true });
        return {
            success: true,
            crystals: newCrystals,
            remainingToday: logic_1.MAX_REWARDED_ADS_PER_DAY - (used + 1),
        };
    });
});
/**
 * Ежемесячное начисление +2 заморозок для активных подписчиков FitStreak Pro.
 */
exports.grantProFreezes = (0, https_1.onCall)({ enforceAppCheck: ENFORCE_APP_CHECK }, async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
        throw new https_1.HttpsError("unauthenticated", "Требуется авторизация.");
    }
    const now = new Date();
    const userRef = db.collection("users").doc(uid);
    return db.runTransaction(async (tx) => {
        const snap = await tx.get(userRef);
        const data = snap.exists ? snap.data() : {};
        const { tzOffsetMinutes, tzPatch } = resolveUserTz(data, request.data?.tzOffsetMinutes, now);
        const currentMonth = (0, logic_1.localMonthKey)(now, tzOffsetMinutes);
        if (data.is_pro !== true) {
            throw new https_1.HttpsError("permission-denied", "Требуется активная подписка Pro.");
        }
        if (String(data._pro_freezes_month ?? "") === currentMonth) {
            return { granted: false, streakFreezes: Number(data.streak_freezes ?? 0) };
        }
        const nextFreezes = Math.min(Number(data.streak_freezes ?? 0) + 2, logic_1.MAX_PRO_FREEZES);
        tx.set(userRef, {
            streak_freezes: nextFreezes,
            _pro_freezes_month: currentMonth,
            ...tzPatch,
            updated_at: admin.firestore.FieldValue.serverTimestamp(),
        }, { merge: true });
        return { granted: true, streakFreezes: nextFreezes };
    });
});
/**
 * Серверная валидация подписки/покупки RuStore через RuStore Public API (при активации Blaze).
 * Fail-closed при отсутствии настроенного ключа RUSTORE_API_KEY.
 */
exports.verifyRuStorePurchase = (0, https_1.onCall)({ enforceAppCheck: ENFORCE_APP_CHECK }, async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
        throw new https_1.HttpsError("unauthenticated", "Требуется авторизация.");
    }
    const productId = String(request.data?.productId ?? "").trim();
    const purchaseToken = String(request.data?.purchaseToken ?? "").trim();
    if (!productId || !purchaseToken) {
        throw new https_1.HttpsError("invalid-argument", "Не переданы productId или purchaseToken.");
    }
    if (!logic_1.ALLOWED_RUSTORE_PRODUCTS.has(productId)) {
        throw new https_1.HttpsError("invalid-argument", "Неизвестный идентификатор продукта.");
    }
    const publicToken = (process.env.RUSTORE_API_KEY ?? "").trim();
    if (!publicToken) {
        throw new https_1.HttpsError("failed-precondition", "Серверная проверка RuStore ещё не активирована (RUSTORE_API_KEY).");
    }
    const packageName = "com.fitstreak.app";
    const isLifetime = productId === "fitstreak_pro_lifetime";
    const url = (0, logic_1.buildRuStoreVerificationUrl)(packageName, productId, purchaseToken);
    const response = await fetch(url, {
        method: "GET",
        headers: { "Public-Token": publicToken },
        signal: AbortSignal.timeout(10_000),
    });
    if (!response.ok) {
        throw new https_1.HttpsError("permission-denied", "Чек RuStore не прошёл проверку.");
    }
    const rawJson = (await response.json());
    const payload = (rawJson?.body && typeof rawJson.body === "object" ? rawJson.body : rawJson);
    let active = false;
    if (isLifetime) {
        active = Boolean(payload.purchaseState === "CONFIRMED" ||
            payload.purchaseState === "PAID" ||
            payload.active === true);
    }
    else {
        const paymentState = Number(payload.paymentState);
        const expiryMs = Number(payload.expiryTimeMillis ?? 0);
        const isPaidOrTrial = paymentState === 1 || paymentState === 2;
        const notExpired = !Number.isFinite(expiryMs) || expiryMs <= 0
            ? Boolean(payload.active === true)
            : expiryMs > Date.now();
        active =
            (isPaidOrTrial && notExpired) ||
                Boolean(payload.active === true && (expiryMs <= 0 || expiryMs > Date.now()));
    }
    if (!active) {
        return { isPro: false };
    }
    const tokenHash = crypto
        .createHash("sha256")
        .update(`${productId}:${purchaseToken}`)
        .digest("hex");
    const tokenRef = db.collection("_rustore_tokens").doc(tokenHash);
    const userRef = db.collection("users").doc(uid);
    await db.runTransaction(async (tx) => {
        const tokenSnap = await tx.get(tokenRef);
        if (tokenSnap.exists) {
            const ownerUid = String(tokenSnap.data()?.uid ?? "");
            if (ownerUid && ownerUid !== uid) {
                throw new https_1.HttpsError("permission-denied", "Этот чек уже привязан к другому аккаунту.");
            }
        }
        tx.set(tokenRef, {
            uid,
            product_id: productId,
            verified_at: admin.firestore.FieldValue.serverTimestamp(),
        }, { merge: true });
        tx.set(userRef, {
            is_pro: true,
            pro_source: "rustore",
            pro_product_id: productId,
            pro_updated_at: admin.firestore.FieldValue.serverTimestamp(),
        }, { merge: true });
    });
    return { isPro: true };
});
//# sourceMappingURL=index.js.map