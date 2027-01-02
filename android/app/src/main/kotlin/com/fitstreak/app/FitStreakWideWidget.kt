package com.fitstreak.app

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context

/**
 * Wide 4x2 native XML Live Widget provider with 7-day progress strip and mascot companion.
 */
class FitStreakWideWidget : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        FitStreakWidgetRenderer.updateWideWidgets(context, appWidgetManager, appWidgetIds)
        WidgetRefreshScheduler.scheduleAll(context)
    }

    override fun onEnabled(context: Context) {
        WidgetRefreshScheduler.scheduleAll(context)
    }

    override fun onDisabled(context: Context) {
        WidgetRefreshScheduler.cancelIfNoWidgets(context)
    }
}
