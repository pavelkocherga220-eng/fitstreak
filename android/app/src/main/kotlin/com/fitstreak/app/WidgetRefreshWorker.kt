package com.fitstreak.app

import android.content.Context
import androidx.work.Worker
import androidx.work.WorkerParameters

/**
 * 6-hour WorkManager fallback keeping native Live Widgets fresh if OEM Doze drops alarms.
 */
class WidgetRefreshWorker(
    context: Context,
    params: WorkerParameters,
) : Worker(context, params) {
    override fun doWork(): Result {
        return try {
            FitStreakWidgetRenderer.updateAllWidgets(applicationContext)
            WidgetRefreshScheduler.scheduleAll(applicationContext)
            Result.success()
        } catch (_: Exception) {
            Result.retry()
        }
    }
}
