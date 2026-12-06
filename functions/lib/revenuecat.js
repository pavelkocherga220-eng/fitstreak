"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.revenueCatWebhook = void 0;
const admin = require("firebase-admin");
const https_1 = require("firebase-functions/v2/https");
const ACTIVE_EVENTS = new Set([
    "INITIAL_PURCHASE",
    "RENEWAL",
    "UNCANCELLATION",
    "NON_RENEWING_PURCHASE",
]);
const INACTIVE_EVENTS = new Set(["EXPIRATION", "REFUND"]);
/**
 * Webhook RevenueCat → Firestore.
 * В настройках RevenueCat укажите заголовок Authorization: Bearer <REVENUECAT_WEBHOOK_SECRET>
 * и задайте переменную окружения REVENUECAT_WEBHOOK_SECRET в Firebase Functions.
 */
exports.revenueCatWebhook = (0, https_1.onRequest)(async (req, res) => {
    if (req.method !== "POST") {
        res.status(405).send("Method Not Allowed");
        return;
    }
    const secret = process.env.REVENUECAT_WEBHOOK_SECRET;
    const authHeader = req.headers.authorization ?? "";
    if (secret && authHeader !== `Bearer ${secret}`) {
        res.status(401).send("Unauthorized");
        return;
    }
    const event = req.body?.event;
    const appUserId = String(event?.app_user_id ?? "");
    const eventType = String(event?.type ?? "");
    if (!appUserId || !eventType) {
        res.status(400).send("Invalid payload");
        return;
    }
    let isPro = null;
    if (ACTIVE_EVENTS.has(eventType)) {
        isPro = true;
    }
    else if (INACTIVE_EVENTS.has(eventType)) {
        isPro = false;
    }
    if (isPro !== null) {
        const db = admin.firestore();
        await db.collection("users").doc(appUserId).set({
            is_pro: isPro,
            pro_updated_at: admin.firestore.FieldValue.serverTimestamp(),
        }, { merge: true });
    }
    res.status(200).json({ ok: true });
});
//# sourceMappingURL=revenuecat.js.map