"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.processWeeklyLeagues = void 0;
const admin = require("firebase-admin");
const scheduler_1 = require("firebase-functions/v2/scheduler");
const DIVISIONS = ["bronze", "silver", "gold", "sapphire", "diamond"];
const ROOM_SIZE = 30;
const PROMOTE_COUNT = 5;
const DEMOTE_COUNT = 5;
const TOP_REWARDS = [150, 100, 50];
/**
 * Еженедельный пересчёт лиг по воскресеньям в 23:59 UTC:
 * - разбивает участников каждого дивизиона на комнаты до 30 человек;
 * - топ-5 (с weekly_xp > 0) переходят в следующий дивизион;
 * - нижние 5 (в комнатах от 10 человек) опускаются на дивизион ниже;
 * - топ-3 получают награду в кристаллах;
 * - обнуляет weekly_xp на новую неделю.
 */
exports.processWeeklyLeagues = (0, scheduler_1.onSchedule)({ schedule: "59 23 * * 0", timeZone: "UTC" }, async () => {
    const db = admin.firestore();
    for (let dIdx = 0; dIdx < DIVISIONS.length; dIdx++) {
        const division = DIVISIONS[dIdx];
        const snap = await db
            .collection("leaderboard")
            .where("division", "==", division)
            .orderBy("weekly_xp", "desc")
            .get();
        if (snap.empty)
            continue;
        const docs = snap.docs;
        for (let start = 0; start < docs.length; start += ROOM_SIZE) {
            const room = docs.slice(start, start + ROOM_SIZE);
            const batch = db.batch();
            room.forEach((doc, idx) => {
                const uid = doc.id;
                const data = doc.data();
                const weeklyXp = Number(data.weekly_xp ?? 0);
                const rank = idx + 1;
                let nextDivision = division;
                let outcome = "stayed";
                if (idx < PROMOTE_COUNT && weeklyXp > 0 && dIdx < DIVISIONS.length - 1) {
                    nextDivision = DIVISIONS[dIdx + 1];
                    outcome = "promoted";
                }
                else if (room.length >= 10 &&
                    idx >= room.length - DEMOTE_COUNT &&
                    dIdx > 0) {
                    nextDivision = DIVISIONS[dIdx - 1];
                    outcome = "demoted";
                }
                const rewardCrystals = idx < TOP_REWARDS.length && weeklyXp > 0
                    ? TOP_REWARDS[idx]
                    : 0;
                const userRef = db.collection("users").doc(uid);
                const lbRef = db.collection("leaderboard").doc(uid);
                batch.set(userRef, {
                    league_division: nextDivision,
                    weekly_xp: 0,
                    ...(rewardCrystals > 0
                        ? { crystals: admin.firestore.FieldValue.increment(rewardCrystals) }
                        : {}),
                    last_league_summary: {
                        previous_division: division,
                        new_division: nextDivision,
                        rank,
                        weekly_xp: weeklyXp,
                        outcome,
                        reward_crystals: rewardCrystals,
                        processed_at: new Date().toISOString(),
                    },
                    updated_at: admin.firestore.FieldValue.serverTimestamp(),
                }, { merge: true });
                batch.set(lbRef, {
                    division: nextDivision,
                    weekly_xp: 0,
                    updated_at: admin.firestore.FieldValue.serverTimestamp(),
                }, { merge: true });
            });
            await batch.commit();
        }
    }
});
//# sourceMappingURL=leagues.js.map