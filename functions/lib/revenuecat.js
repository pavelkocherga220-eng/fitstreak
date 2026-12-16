"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.revenueCatWebhook = void 0;
const admin = require("firebase-admin");
const https_1 = require("firebase-functions/v2/https");
const logic_1 = require("./logic");
/**
 * Webhook RevenueCat → Firestore.
 * Fail-closed: без заданного REVENUECAT_WEBHOOK_SECRET отклоняет запросы (500).
 * Поддерживает идемпотентность по event.id и перенос подписки (TRANSFER).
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
    const eventId = event?.id ? String(event.id).replace(/[^a-zA-Z0-9_-]/g, "_").slice(0, 120) : "";
    if (!event || !eventType) {
        res.status(400).send("Invalid payload");
        return;
    }
    const db = admin.firestore();
    // Идемпотентность по ID события RevenueCat
    if (eventId) {
        const dedupRef = db.collection("_webhook_events").doc(`rc_${eventId}`);
        const alreadyProcessed = await db.runTransaction(async (tx) => {
            const snap = await tx.get(dedupRef);
            if (snap.exists)
                return true;
            tx.set(dedupRef, {
                type: eventType,
                processed_at: admin.firestore.FieldValue.serverTimestamp(),
            });
            return false;
        });
        if (alreadyProcessed) {
            res.status(200).json({ ok: true, duplicate: true });
            return;
        }
    }
    // Обработка переноса покупки между аккаунтами
    if (eventType === "TRANSFER") {
        const batch = db.batch();
        const fromIds = Array.isArray(event.transferred_from) ? event.transferred_from : [];
        const toIds = Array.isArray(event.transferred_to) ? event.transferred_to : [];
        for (const uid of fromIds) {
            if (!uid)
                continue;
            batch.set(db.collection("users").doc(String(uid)), { is_pro: false, pro_updated_at: admin.firestore.FieldValue.serverTimestamp() }, { merge: true });
        }
        for (const uid of toIds) {
            if (!uid)
                continue;
            batch.set(db.collection("users").doc(String(uid)), {
                is_pro: true,
                pro_source: "revenuecat",
                pro_updated_at: admin.firestore.FieldValue.serverTimestamp(),
            }, { merge: true });
        }
        await batch.commit();
        res.status(200).json({ ok: true, transferred: true });
        return;
    }
    const appUserId = String(event.app_user_id ?? "");
    if (!appUserId) {
        res.status(400).send("Missing app_user_id");
        return;
    }
    const isPro = (0, logic_1.resolveRevenueCatProChange)(event);
    if (isPro !== null) {
        await db.collection("users").doc(appUserId).set({
            is_pro: isPro,
            pro_source: "revenuecat",
            pro_updated_at: admin.firestore.FieldValue.serverTimestamp(),
        }, { merge: true });
    }
    res.status(200).json({ ok: true });
});
//# sourceMappingURL=revenuecat.js.map