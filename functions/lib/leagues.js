"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.processWeeklyLeagues = void 0;
const admin = require("firebase-admin");
const scheduler_1 = require("firebase-functions/v2/scheduler");
const logic_1 = require("./logic");
const PAGE_LIMIT = logic_1.ROOM_SIZE * 10; // 300 записей за страницу, кратно размеру комнаты
/**
 * Еженедельный пересчёт лиг по воскресеньям в 23:59 UTC (2 фазы: чтение всех дивизионов → батч-запись).
 */
exports.processWeeklyLeagues = (0, scheduler_1.onSchedule)({ schedule: "59 23 * * 0", timeZone: "UTC" }, async () => {
    const db = admin.firestore();
    const now = new Date();
    const seasonWeek = (0, logic_1.localWeekKey)(now, 0);
    const allTransitions = [];
    // Фаза 1: читаем все дивизионы до любых записей, чтобы исключить двойное повышение за сезон.
    for (let dIdx = 0; dIdx < logic_1.DIVISIONS.length; dIdx++) {
        const division = logic_1.DIVISIONS[dIdx];
        let lastDoc = null;
        while (true) {
            let query = db
                .collection("leaderboard")
                .where("division", "==", division)
                .orderBy("weekly_xp", "desc")
                .limit(PAGE_LIMIT);
            if (lastDoc) {
                query = query.startAfter(lastDoc);
            }
            const snap = await query.get();
            if (snap.empty)
                break;
            const eligible = snap.docs
                .filter((doc) => String(doc.data().processed_season_week ?? "") !== seasonWeek)
                .map((doc) => ({
                uid: doc.id,
                weeklyXp: Number(doc.data().weekly_xp ?? 0),
            }));
            if (eligible.length > 0) {
                allTransitions.push(...(0, logic_1.computeLeagueTransitions)(dIdx, eligible));
            }
            if (snap.docs.length < PAGE_LIMIT)
                break;
            lastDoc = snap.docs[snap.docs.length - 1];
        }
    }
    // Фаза 2: атомарно применяем переходы (на игрока идёт 2 set → до 200 игроков на батч).
    for (let i = 0; i < allTransitions.length; i += 200) {
        const chunk = allTransitions.slice(i, i + 200);
        const batch = db.batch();
        const processedAtIso = now.toISOString();
        for (const item of chunk) {
            const userRef = db.collection("users").doc(item.uid);
            const lbRef = db.collection("leaderboard").doc(item.uid);
            batch.set(userRef, {
                league_division: item.newDivision,
                weekly_xp: 0,
                processed_season_week: seasonWeek,
                ...(item.rewardCrystals > 0
                    ? { crystals: admin.firestore.FieldValue.increment(item.rewardCrystals) }
                    : {}),
                last_league_summary: {
                    previous_division: item.previousDivision,
                    new_division: item.newDivision,
                    rank: item.rank,
                    weekly_xp: item.weeklyXp,
                    outcome: item.outcome,
                    reward_crystals: item.rewardCrystals,
                    processed_at: processedAtIso,
                },
                updated_at: admin.firestore.FieldValue.serverTimestamp(),
            }, { merge: true });
            batch.set(lbRef, {
                division: item.newDivision,
                weekly_xp: 0,
                processed_season_week: seasonWeek,
                updated_at: admin.firestore.FieldValue.serverTimestamp(),
            }, { merge: true });
        }
        await batch.commit();
    }
});
//# sourceMappingURL=leagues.js.map