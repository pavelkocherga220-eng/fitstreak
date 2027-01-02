package com.fitstreak.app

import android.app.Application

/**
 * Application entry point for flavors with `<activity-alias>` icon skins (`rustore`, `googlePlay`).
 * Enforces the invariant that exactly one launcher alias is enabled on startup.
 */
class FitStreakApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        IconSkinBridge.ensureInvariant(this)
    }
}
