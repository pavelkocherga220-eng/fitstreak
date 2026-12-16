"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.processWeeklyLeagues = void 0;
const admin = require("firebase-admin");
const scheduler_1 = require("firebase-functions/v2/scheduler");
const logic_1 = require("./logic");
const PAGE_LIMIT = logic_1.ROOM_SIZE * 10; // 300 записей за страницу, кратно размеру комнаты
/**
 * Еженедельный пересчёт лиг по воскресеньям в 23:59 UTC (курсорная пагинация).
 */
exports.processWeeklyLeagues = (0, scheduler_1.onSchedule)({ schedule: "59 23 * * 0", timeZone: "UTC" }, async () => {
    const db = admin.firestore();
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
            const transitions = (0, logic_1.computeLeagueTransitions)(dIdx, snap.docs.map((doc) => ({
                uid: doc.id,
                weeklyXp: Number(doc.data().weekly_xp ?? 0),
            })));
            // В одном Firestore batch максимум 500 операций (на игрока идёт 2 set → до 200 игроков на батч).
            for (let i = 0; i < transitions.length; i += 200) {
                const chunk = transitions.slice(i, i + 200);
                const batch = db.batch();
                for (const item of chunk) {
                    const userRef = db.collection("users").doc(item.uid);
                    const lbRef = db.collection("leaderboard").doc(item.uid);
                    batch.set(userRef, {
                        league_division: item.newDivision,
                        weekly_xp: 0,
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
                            processed_at: new Date().toISOString(),
                        },
                        updated_at: admin.firestore.FieldValue.serverTimestamp(),
                    }, { merge: true });
                    batch.set(lbRef, {
                        division: item.newDivision,
                        weekly_xp: 0,
                        updated_at: admin.firestore.FieldValue.serverTimestamp(),
                    }, { merge: true });
                }
                await batch.commit();
            }
            if (snap.docs.length < PAGE_LIMIT)
                break;
            lastDoc = snap.docs[snap.docs.length - 1];
        }
    }
});
//# sourceMappingURL=leagues.js.map