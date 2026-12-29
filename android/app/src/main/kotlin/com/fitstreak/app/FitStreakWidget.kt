package com.fitstreak.app

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context

/**
 * Compact 2x2 native XML Live Widget provider (preserves existing v1.0 pinned widgets).
 */
class FitStreakWidget : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        FitStreakWidgetRenderer.updateCompactWidgets(context, appWidgetManager, appWidgetIds)
        WidgetRefreshScheduler.scheduleAll(context)
    }

    override fun onEnabled(context: Context) {
        WidgetRefreshScheduler.scheduleAll(context)
    }

    override fun onDisabled(context: Context) {
        WidgetRefreshScheduler.cancelIfNoWidgets(context)
    }
}
