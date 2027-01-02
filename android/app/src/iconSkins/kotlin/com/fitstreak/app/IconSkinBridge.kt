package com.fitstreak.app

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Foreground-only MethodChannel bridge for manual `<activity-alias>` icon skins.
 * Included only in `rustore` and `googlePlay` via the `iconSkins` source set.
 */
class IconSkinBridge(private val activity: FlutterActivity) {
    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL_NAME).setMethodCallHandler { call, result ->
            when (call.method) {
                "getActiveSkin" -> result.success(getActiveSkinId(activity))
                "ensureInvariant" -> result.success(ensureInvariant(activity))
                "setActiveSkin" -> {
                    val skinId = call.argument<String>("skinId")
                    if (skinId == null || aliases.none { it.skinId == skinId }) {
                        result.error("invalid_skin", "Unknown icon skin: $skinId", null)
                        return@setMethodCallHandler
                    }
                    try {
                        val applied = applySkin(activity, skinId)
                        result.success(applied)
                    } catch (t: Throwable) {
                        result.error(
                            "switch_failed",
                            t.message ?: "Failed to switch app icon alias",
                            null,
                        )
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    companion object {
        private const val CHANNEL_NAME = "com.fitstreak.app/icon_skins"
        private const val CLASSIC_ID = "classic"

        private data class AliasSpec(
            val skinId: String,
            val className: String,
            val defaultEnabled: Boolean,
        )

        private val aliases = listOf(
            AliasSpec(CLASSIC_ID, "com.fitstreak.app.MainActivityClassic", true),
            AliasSpec("dark_athlete", "com.fitstreak.app.MainActivityDarkAthlete", false),
            AliasSpec("fire_streak", "com.fitstreak.app.MainActivityFireStreak", false),
            AliasSpec("gold_champion", "com.fitstreak.app.MainActivityGoldChampion", false),
            AliasSpec("emerald_pulse", "com.fitstreak.app.MainActivityEmeraldPulse", false),
            AliasSpec("arctic_ice", "com.fitstreak.app.MainActivityArcticIce", false),
            AliasSpec("neon_indigo", "com.fitstreak.app.MainActivityNeonIndigo", false),
            AliasSpec("streak_society", "com.fitstreak.app.MainActivityStreakSociety", false),
        )

        private fun componentFor(context: Context, spec: AliasSpec): ComponentName =
            ComponentName(context, spec.className)

        private fun isAliasEnabled(
            pm: PackageManager,
            component: ComponentName,
            defaultEnabled: Boolean,
        ): Boolean = when (pm.getComponentEnabledSetting(component)) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
            PackageManager.COMPONENT_ENABLED_STATE_DISABLED -> false
            PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> defaultEnabled
            else -> defaultEnabled
        }

        private fun enabledAliases(context: Context): List<AliasSpec> {
            val pm = context.packageManager
            return aliases.filter { spec ->
                isAliasEnabled(pm, componentFor(context, spec), spec.defaultEnabled)
            }
        }

        fun getActiveSkinId(context: Context): String {
            val enabled = enabledAliases(context)
            return if (enabled.size == 1) enabled.first().skinId else CLASSIC_ID
        }

        /**
         * Ensures exactly one launcher `<activity-alias>` is enabled.
         * Restores `classic` if zero or multiple aliases are active.
         */
        fun ensureInvariant(context: Context): String {
            val enabled = enabledAliases(context)
            if (enabled.size == 1) {
                return enabled.first().skinId
            }
            return try {
                applySkin(context, CLASSIC_ID)
            } catch (_: Throwable) {
                CLASSIC_ID
            }
        }

        private fun applySkin(context: Context, targetSkinId: String): String {
            val pm = context.packageManager
            val current = enabledAliases(context)
            if (current.size == 1 && current.first().skinId == targetSkinId) {
                return targetSkinId
            }

            val target = aliases.first { it.skinId == targetSkinId }
            // Enable the target alias first to avoid a transient state with 0 launcher icons.
            pm.setComponentEnabledSetting(
                componentFor(context, target),
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                PackageManager.DONT_KILL_APP,
            )
            for (spec in aliases) {
                if (spec.skinId != targetSkinId) {
                    pm.setComponentEnabledSetting(
                        componentFor(context, spec),
                        PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                        PackageManager.DONT_KILL_APP,
                    )
                }
            }
            return targetSkinId
        }
    }
}
