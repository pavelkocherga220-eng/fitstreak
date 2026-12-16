package com.fitstreak.app

import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import ru.rustore.sdk.pay.RuStorePayClient
import ru.rustore.sdk.pay.model.AppUserId
import ru.rustore.sdk.pay.model.PreferredPurchaseType
import ru.rustore.sdk.pay.model.ProductId
import ru.rustore.sdk.pay.model.ProductPurchase
import ru.rustore.sdk.pay.model.ProductPurchaseParams
import ru.rustore.sdk.pay.model.PurchaseAvailabilityResult
import ru.rustore.sdk.pay.model.PurchaseId
import ru.rustore.sdk.pay.model.RuStorePaymentException
import ru.rustore.sdk.pay.model.SubscriptionPurchase

/**
 * Нативный мост RuStore Pay SDK (подключается только в rustore-флаворе).
 */
class StoreBillingBridge(private val activity: FlutterActivity) {
    private val configured: Boolean by lazy { readConsoleAppId().isNotBlank() }

    private fun readConsoleAppId(): String {
        return try {
            val appInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                activity.packageManager.getApplicationInfo(
                    activity.packageName,
                    PackageManager.ApplicationInfoFlags.of(PackageManager.GET_META_DATA.toLong()),
                )
            } else {
                @Suppress("DEPRECATION")
                activity.packageManager.getApplicationInfo(
                    activity.packageName,
                    PackageManager.GET_META_DATA,
                )
            }
            val bundle = appInfo.metaData ?: return ""
            (bundle.getString("console_app_id_value")
                ?: bundle.getInt("console_app_id_value", 0).takeIf { it != 0 }?.toString()
                ?: "").trim()
        } catch (_: Throwable) {
            ""
        }
    }

    fun handleIntent(intent: Intent?) {
        if (!configured || intent == null) return
        runCatching {
            RuStorePayClient.instance.getIntentInteractor().proceedIntent(intent)
        }
    }

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL_NAME).setMethodCallHandler { call, result ->
            when (call.method) {
                "isAvailable" -> {
                    if (!configured) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    RuStorePayClient.instance.getPurchaseInteractor()
                        .getPurchaseAvailability()
                        .addOnSuccessListener { availability ->
                            result.success(availability is PurchaseAvailabilityResult.Available)
                        }
                        .addOnFailureListener { result.success(false) }
                }

                "getProducts" -> {
                    if (!configured) {
                        result.success(emptyList<Map<String, Any?>>())
                        return@setMethodCallHandler
                    }
                    @Suppress("UNCHECKED_CAST")
                    val rawIds = (call.argument<List<String>>("productIds") ?: emptyList())
                        .map { ProductId(it) }
                    if (rawIds.isEmpty()) {
                        result.success(emptyList<Map<String, Any?>>())
                        return@setMethodCallHandler
                    }
                    RuStorePayClient.instance.getProductInteractor()
                        .getProducts(rawIds)
                        .addOnSuccessListener { products ->
                            val mapped = products.map { p ->
                                mapOf(
                                    "productId" to p.productId.value,
                                    "priceLabel" to p.amountLabel.value,
                                    "amount" to p.price?.let { it.value.toDouble() / 100.0 },
                                    "currency" to p.currency.value,
                                )
                            }
                            result.success(mapped)
                        }
                        .addOnFailureListener {
                            result.success(emptyList<Map<String, Any?>>())
                        }
                }

                "getPurchases" -> {
                    if (!configured) {
                        result.success(emptyList<Map<String, Any?>>())
                        return@setMethodCallHandler
                    }
                    RuStorePayClient.instance.getPurchaseInteractor()
                        .getPurchases()
                        .addOnSuccessListener { purchases ->
                            val mapped = purchases.map { p ->
                                val productId = when (p) {
                                    is SubscriptionPurchase -> p.productId.value
                                    is ProductPurchase -> p.productId.value
                                    else -> ""
                                }
                                val statusName = when (p) {
                                    is SubscriptionPurchase -> p.status.name
                                    is ProductPurchase -> p.status.name
                                    else -> p.status.toString()
                                }
                                val subscriptionToken = if (p is SubscriptionPurchase) {
                                    p.purchaseId.value
                                } else {
                                    p.invoiceId.value
                                }
                                mapOf(
                                    "purchaseId" to p.purchaseId.value,
                                    "invoiceId" to p.invoiceId.value,
                                    "productId" to productId,
                                    "status" to statusName,
                                    "subscriptionToken" to subscriptionToken,
                                )
                            }
                            result.success(mapped)
                        }
                        .addOnFailureListener {
                            result.success(emptyList<Map<String, Any?>>())
                        }
                }

                "purchase" -> {
                    val productIdStr = call.argument<String>("productId")
                    if (!configured || productIdStr.isNullOrBlank()) {
                        result.success(mapOf("status" to "error", "errorCode" to "not_configured"))
                        return@setMethodCallHandler
                    }
                    val appUserId = call.argument<String>("appUserId")
                    val params = ProductPurchaseParams(
                        productId = ProductId(productIdStr),
                        quantity = null,
                        orderId = null,
                        developerPayload = null,
                        appUserId = appUserId?.takeIf { it.isNotBlank() }?.let { AppUserId(it) },
                        appUserEmail = null,
                    )
                    RuStorePayClient.instance.getPurchaseInteractor()
                        .purchase(
                            params = params,
                            preferredPurchaseType = PreferredPurchaseType.ONE_STEP,
                        )
                        .addOnSuccessListener { res ->
                            val subscriptionToken = if (productIdStr == "fitstreak_pro_lifetime") {
                                res.invoiceId.value
                            } else {
                                res.purchaseId.value
                            }
                            result.success(
                                mapOf(
                                    "status" to "success",
                                    "purchaseId" to res.purchaseId.value,
                                    "invoiceId" to res.invoiceId.value,
                                    "subscriptionToken" to subscriptionToken,
                                )
                            )
                        }
                        .addOnFailureListener { err ->
                            val isCancelled = err is RuStorePaymentException.ProductPurchaseCancelled
                            if (isCancelled) {
                                result.success(mapOf("status" to "cancelled"))
                            } else {
                                result.success(
                                    mapOf(
                                        "status" to "error",
                                        "errorCode" to (err::class.simpleName ?: "purchase_failed"),
                                    )
                                )
                            }
                        }
                }

                "confirmPurchase" -> {
                    val purchaseId = call.argument<String>("purchaseId")
                    if (!configured || purchaseId.isNullOrBlank()) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    RuStorePayClient.instance.getPurchaseInteractor()
                        .confirmTwoStepPurchase(
                            purchaseId = PurchaseId(purchaseId),
                            developerPayload = null,
                        )
                        .addOnSuccessListener { result.success(null) }
                        .addOnFailureListener { result.success(null) }
                }

                else -> result.notImplemented()
            }
        }
    }

    companion object {
        private const val CHANNEL_NAME = "com.fitstreak.app/rustore_billing"
    }
}
