package com.fitstreak.app

import android.content.Context
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Safe no-op stub for Huawei AppGallery: guarantees zero `<activity-alias>` usage.
 */
class IconSkinBridge(@Suppress("UNUSED_PARAMETER") private val activity: FlutterActivity) {
    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL_NAME).setMethodCallHandler { call, result ->
            when (call.method) {
                "getActiveSkin" -> result.success("classic")
                "ensureInvariant" -> result.success("classic")
                "setActiveSkin" -> result.error(
                    "not_supported",
                    "Icon skins are not supported in AppGallery",
                    null,
                )
                else -> result.notImplemented()
            }
        }
    }

    companion object {
        private const val CHANNEL_NAME = "com.fitstreak.app/icon_skins"

        @Suppress("UNUSED_PARAMETER")
        fun ensureInvariant(context: Context): String = "classic"
    }
}
