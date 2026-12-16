"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.revenueCatWebhook = void 0;
const admin = require("firebase-admin");
const https_1 = require("firebase-functions/v2/https");
const logic_1 = require("./logic");
/**
 * Webhook RevenueCat → Firestore.
 * Fail-closed: без заданного REVENUECAT_WEBHOOK_SECRET отклоняет запросы (500).
 * Атомарно проверяет валидность UID, порядок event_timestamp_ms и идемпотентность по event.id.
 */
exports.revenueCatWebhook = (0, https_1.onRequest)(async (req, res) => {
    if (req.method !== "POST") {
        res.status(405).send("Method Not Allowed");
        return;
    }
    const authCheck = (0, logic_1.verifyWebhookBearer)(req.headers.authorization, process.env.REVENUECAT_WEBHOOK_SECRET);
    if (!authCheck.ok) {
        res
            .status(authCheck.status)
            .send(authCheck.status === 500 ? "Webhook secret not configured" : "Unauthorized");
        return;
    }
    const event = req.body?.event;
    const eventType = String(event?.type ?? "");
    const eventId = event?.id
        ? String(event.id).replace(/[^a-zA-Z0-9_-]/g, "_").slice(0, 120)
        : "";
    if (!event || !eventType) {
        res.status(400).send("Invalid payload");
        return;
    }
    const fromIds = Array.isArray(event.transferred_from)
        ? event.transferred_from.map(String).filter(logic_1.isValidRevenueCatUid)
        : [];
    const toIds = Array.isArray(event.transferred_to)
        ? event.transferred_to.map(String).filter(logic_1.isValidRevenueCatUid)
        : [];
    const appUserId = String(event.app_user_id ?? "").trim();
    // Валидируем UID ДО записи в _webhook_events.
    if (eventType === "TRANSFER") {
        if (fromIds.length === 0 && toIds.length === 0) {
            res.status(200).json({ ok: true, ignored: "anonymous_or_invalid_uid" });
            return;
        }
    }
    else if (!(0, logic_1.isValidRevenueCatUid)(appUserId)) {
        res.status(200).json({ ok: true, ignored: "anonymous_or_invalid_uid" });
        return;
    }
    const db = admin.firestore();
    const dedupRef = eventId ? db.collection("_webhook_events").doc(`rc_${eventId}`) : null;
    const eventTs = Number(event.event_timestamp_ms ?? 0);
    if (eventType === "TRANSFER") {
        const result = await db.runTransaction(async (tx) => {
            if (dedupRef) {
                const dedupSnap = await tx.get(dedupRef);
                if (dedupSnap.exists)
                    return { duplicate: true };
            }
            for (const uid of fromIds) {
                tx.set(db.collection("users").doc(uid), { is_pro: false, pro_updated_at: admin.firestore.FieldValue.serverTimestamp() }, { merge: true });
            }
            for (const uid of toIds) {
                tx.set(db.collection("users").doc(uid), {
                    is_pro: true,
                    pro_source: "revenuecat",
                    pro_updated_at: admin.firestore.FieldValue.serverTimestamp(),
                }, { merge: true });
            }
            if (dedupRef) {
                tx.set(dedupRef, {
                    type: eventType,
                    processed_at: admin.firestore.FieldValue.serverTimestamp(),
                });
            }
            return { duplicate: false };
        });
        res.status(200).json(result.duplicate ? { ok: true, duplicate: true } : { ok: true, transferred: true });
        return;
    }
    const isPro = (0, logic_1.resolveRevenueCatProChange)(event);
    const userRef = db.collection("users").doc(appUserId);
    const outcome = await db.runTransaction(async (tx) => {
        if (dedupRef) {
            const dedupSnap = await tx.get(dedupRef);
            if (dedupSnap.exists)
                return { duplicate: true, stale: false };
        }
        let stale = false;
        if (isPro !== null) {
            const userSnap = await tx.get(userRef);
            const prevTs = userSnap.exists ? Number(userSnap.data()?.rc_last_event_ms ?? 0) : 0;
            if (eventTs > 0 && prevTs > eventTs) {
                stale = true;
            }
            else {
                tx.set(userRef, {
                    is_pro: isPro,
                    pro_source: "revenuecat",
                    ...(eventTs > 0 ? { rc_last_event_ms: eventTs } : {}),
                    pro_updated_at: admin.firestore.FieldValue.serverTimestamp(),
                }, { merge: true });
            }
        }
        if (dedupRef) {
            tx.set(dedupRef, {
                type: eventType,
                processed_at: admin.firestore.FieldValue.serverTimestamp(),
            });
        }
        return { duplicate: false, stale };
    });
    if (outcome.duplicate) {
        res.status(200).json({ ok: true, duplicate: true });
        return;
    }
    res.status(200).json(outcome.stale ? { ok: true, stale: true } : { ok: true });
});
//# sourceMappingURL=revenuecat.js.map