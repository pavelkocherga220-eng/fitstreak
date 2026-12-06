"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.purchaseShopItem = exports.claimQuestChest = exports.completeWorkout = exports.revenueCatWebhook = exports.processWeeklyLeagues = void 0;
const admin = require("firebase-admin");
const https_1 = require("firebase-functions/v2/https");
admin.initializeApp();
var leagues_1 = require("./leagues");
Object.defineProperty(exports, "processWeeklyLeagues", { enumerable: true, get: function () { return leagues_1.processWeeklyLeagues; } });
var revenuecat_1 = require("./revenuecat");
Object.defineProperty(exports, "revenueCatWebhook", { enumerable: true, get: function () { return revenuecat_1.revenueCatWebhook; } });
const db = admin.firestore();
const MAX_WORKOUT_SECONDS = 3 * 60 * 60;
const MAX_XP_PER_DAY = 3000;
const SHOP_PRICES = {
    freeze: 100,
    xp_boost: 150,
};
function utcDateKey(date) {
    return `${date.getUTCFullYear()}-${date.getUTCMonth() + 1}-${date.getUTCDate()}`;
}
function weekStartIso(now) {
    const day = now.getUTCDay(); // 0 = Sun, 1 = Mon ...
    const diffToMonday = day === 0 ? 6 : day - 1;
    const monday = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() - diffToMonday));
    return monday.toISOString();
}
function rollChestGems(rarity) {
    switch (rarity) {
        case "legendary":
            return 200 + Math.floor(Math.random() * 101);
        case "epic":
            return 80 + Math.floor(Math.random() * 41);
        case "rare":
            return 30 + Math.floor(Math.random() * 21);
        case "common":
        default:
            return 10 + Math.floor(Math.random() * 11);
    }
}
/**
 * Серверное завершение тренировки с проверкой времени, дневного лимита XP
 * и атомарным обновлением users/{uid} и leaderboard/{uid}.
 */
exports.completeWorkout = (0, https_1.onCall)({ enforceAppCheck: false }, async (request) => {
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
    const seconds = Math.min(Math.floor(rawSeconds), MAX_WORKOUT_SECONDS);
    const now = new Date();
    const todayKey = utcDateKey(now);
    const currentWeekIso = weekStartIso(now);
    const userRef = db.collection("users").doc(uid);
    const lbRef = db.collection("leaderboard").doc(uid);
    return db.runTransaction(async (tx) => {
        const snap = await tx.get(userRef);
        const data = snap.exists ? snap.data() : {};
        const prevXp = Number(data.xp ?? 0);
        const prevStreak = Number(data.streak_count ?? 0);
        const prevMaxStreak = Number(data.max_streak ?? 0);
        const prevTotalWorkouts = Number(data.total_workouts_completed ?? 0);
        const prevTotalSeconds = Number(data.total_seconds_spent ?? 0);
        const prevHasBoost = Boolean(data.has_xp_boost ?? false);
        const prevLastDate = data.last_completion_date
            ? new Date(String(data.last_completion_date))
            : null;
        // Античит: дневной лимит XP
        const dailyXpDate = String(data._daily_xp_date ?? "");
        const dailyXpEarned = dailyXpDate === todayKey ? Number(data._daily_xp_earned ?? 0) : 0;
        let earnedXp = 10 + Math.floor(seconds / 60) * 10;
        if (prevHasBoost) {
            earnedXp *= 2;
        }
        const allowedXp = Math.max(0, Math.min(earnedXp, MAX_XP_PER_DAY - dailyXpEarned));
        // Сброс недельного XP при смене недели
        const savedWeekIso = String(data.week_start_date ?? "");
        const baseWeeklyXp = savedWeekIso && savedWeekIso >= currentWeekIso ? Number(data.weekly_xp ?? 0) : 0;
        const wasCompletedToday = prevLastDate !== null && utcDateKey(prevLastDate) === todayKey;
        const newStreak = wasCompletedToday ? prevStreak : prevStreak + 1;
        const newMaxStreak = Math.max(prevMaxStreak, newStreak);
        const newXp = prevXp + allowedXp;
        const newWeeklyXp = baseWeeklyXp + allowedXp;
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
            xp: newXp,
            weekly_xp: newWeeklyXp,
            week_start_date: currentWeekIso,
            streak_count: newStreak,
            max_streak: newMaxStreak,
            last_completion_date: now.toISOString(),
            total_workouts_completed: prevTotalWorkouts + 1,
            total_seconds_spent: prevTotalSeconds + seconds,
            has_xp_boost: false,
            completed_lesson_ids: completedLessons,
            _daily_xp_date: todayKey,
            _daily_xp_earned: dailyXpEarned + allowedXp,
            updated_at: admin.firestore.FieldValue.serverTimestamp(),
        }, { merge: true });
        tx.set(lbRef, {
            user_name: userName,
            xp: newXp,
            weekly_xp: newWeeklyXp,
            avatar_index: avatarIndex,
            division,
            updated_at: admin.firestore.FieldValue.serverTimestamp(),
        }, { merge: true });
        return {
            earnedXp: allowedXp,
            xp: newXp,
            weeklyXp: newWeeklyXp,
            streakCount: newStreak,
            maxStreak: newMaxStreak,
            boostApplied: prevHasBoost,
            workoutType: type,
        };
    });
});
/**
 * Серверное открытие сундука за выполненный ежедневный квест.
 */
exports.claimQuestChest = (0, https_1.onCall)({ enforceAppCheck: false }, async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
        throw new https_1.HttpsError("unauthenticated", "Требуется авторизация.");
    }
    const questId = String(request.data?.questId ?? "");
    const rarity = String(request.data?.rarity ?? "common");
    const xpReward = Math.min(Math.max(Number(request.data?.xpReward ?? 50), 0), 200);
    if (!questId) {
        throw new https_1.HttpsError("invalid-argument", "Не указан questId.");
    }
    const userRef = db.collection("users").doc(uid);
    const lbRef = db.collection("leaderboard").doc(uid);
    const todayKey = utcDateKey(new Date());
    return db.runTransaction(async (tx) => {
        const snap = await tx.get(userRef);
        const data = snap.exists ? snap.data() : {};
        const claimedDate = String(data._claimed_quests_date ?? "");
        const claimedIds = claimedDate === todayKey && Array.isArray(data._claimed_quest_ids)
            ? [...data._claimed_quest_ids]
            : [];
        if (claimedIds.includes(questId) || claimedIds.length >= 3) {
            throw new https_1.HttpsError("already-exists", "Награда за этот квест уже получена.");
        }
        const gems = rollChestGems(rarity);
        const newCrystals = Number(data.crystals ?? 0) + gems;
        const newXp = Number(data.xp ?? 0) + xpReward;
        const newWeeklyXp = Number(data.weekly_xp ?? 0) + xpReward;
        claimedIds.push(questId);
        tx.set(userRef, {
            crystals: newCrystals,
            xp: newXp,
            weekly_xp: newWeeklyXp,
            _claimed_quests_date: todayKey,
            _claimed_quest_ids: claimedIds,
            updated_at: admin.firestore.FieldValue.serverTimestamp(),
        }, { merge: true });
        tx.set(lbRef, {
            xp: newXp,
            weekly_xp: newWeeklyXp,
            updated_at: admin.firestore.FieldValue.serverTimestamp(),
        }, { merge: true });
        return { gems, xp: newXp, weeklyXp: newWeeklyXp, crystals: newCrystals };
    });
});
/**
 * Серверная покупка предмета в магазине в транзакции.
 */
exports.purchaseShopItem = (0, https_1.onCall)({ enforceAppCheck: false }, async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
        throw new https_1.HttpsError("unauthenticated", "Требуется авторизация.");
    }
    const itemId = String(request.data?.itemId ?? "");
    const price = SHOP_PRICES[itemId];
    if (!price) {
        throw new https_1.HttpsError("invalid-argument", "Неизвестный товар.");
    }
    const userRef = db.collection("users").doc(uid);
    return db.runTransaction(async (tx) => {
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
            updates.streak_freezes = Math.min(Number(data.streak_freezes ?? 0) + 1, 99);
        }
        else if (itemId === "xp_boost") {
            updates.has_xp_boost = true;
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
//# sourceMappingURL=index.js.map