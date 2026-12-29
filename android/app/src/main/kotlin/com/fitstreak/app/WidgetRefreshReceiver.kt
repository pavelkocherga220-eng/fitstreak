package com.fitstreak.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Handles inexact alarm ticks (`00:01`, `19:00`) and system calendar/lifecycle broadcasts
 * so Live Widgets stay accurate without opening the app or requesting exact-alarm permissions.
 */
class WidgetRefreshReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        if (action in SUPPORTED_ACTIONS) {
            FitStreakWidgetRenderer.updateAllWidgets(context)
            WidgetRefreshScheduler.scheduleAll(context)
        }
    }

    companion object {
        private val SUPPORTED_ACTIONS = setOf(
            WidgetRefreshScheduler.ACTION_REFRESH_WIDGETS,
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_DATE_CHANGED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
        )
    }
}
