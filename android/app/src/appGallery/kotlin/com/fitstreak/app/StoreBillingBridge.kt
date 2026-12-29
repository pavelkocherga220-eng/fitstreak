package com.fitstreak.app

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Заглушка моста RuStore для сборки Huawei AppGallery: гарантирует отсутствие RuStore SDK в appGallery-флаворе.
 */
class StoreBillingBridge(@Suppress("UNUSED_PARAMETER") private val activity: FlutterActivity) {
    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL_NAME).setMethodCallHandler { call, result ->
            when (call.method) {
                "isAvailable" -> result.success(false)
                "getProducts" -> result.success(emptyList<Map<String, Any?>>())
                "getPurchases" -> result.success(emptyList<Map<String, Any?>>())
                "purchase" -> result.success(mapOf("status" to "error", "errorCode" to "not_supported"))
                "confirmPurchase" -> result.success(null)
                else -> result.notImplemented()
            }
        }
    }

    fun handleIntent(@Suppress("UNUSED_PARAMETER") intent: Intent?) {}

    companion object {
        private const val CHANNEL_NAME = "com.fitstreak.app/rustore_billing"
    }
}
