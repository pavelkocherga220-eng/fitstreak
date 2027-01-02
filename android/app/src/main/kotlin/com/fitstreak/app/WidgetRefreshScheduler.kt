package com.fitstreak.app

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import java.util.Calendar
import java.util.concurrent.TimeUnit

/**
 * Triple refresh loop for native Live Widgets WITHOUT `SCHEDULE_EXACT_ALARM`:
 * 1. `AlarmManager.setAndAllowWhileIdle` for `00:01` and `19:00`
 * 2. System broadcasts handled by [WidgetRefreshReceiver]
 * 3. Periodic 6-hour [WorkManager] fallback ([WidgetRefreshWorker])
 */
object WidgetRefreshScheduler {
    const val ACTION_REFRESH_WIDGETS = "com.fitstreak.app.ACTION_REFRESH_WIDGETS"
    private const val WORK_NAME = "fitstreak_widget_refresh"
    private const val REQ_CODE_MORNING = 4001
    private const val REQ_CODE_EVENING = 4002

    fun scheduleAll(context: Context) {
        scheduleInexactAlarms(context)
        schedulePeriodicWork(context)
    }

    fun cancelIfNoWidgets(context: Context) {
        if (FitStreakWidgetRenderer.hasAnyWidgets(context)) return
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
        alarmManager?.cancel(buildAlarmIntent(context, REQ_CODE_MORNING))
        alarmManager?.cancel(buildAlarmIntent(context, REQ_CODE_EVENING))
        WorkManager.getInstance(context).cancelUniqueWork(WORK_NAME)
    }

    private fun scheduleInexactAlarms(context: Context) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val now = Calendar.getInstance()
        val (morning, evening) = WidgetRefreshSchedule.nextRefreshTargets(
            year = now.get(Calendar.YEAR),
            month = now.get(Calendar.MONTH) + 1,
            day = now.get(Calendar.DAY_OF_MONTH),
            hour = now.get(Calendar.HOUR_OF_DAY),
            minute = now.get(Calendar.MINUTE),
        )

        setInexactIdleAlarm(alarmManager, toEpochMs(morning), buildAlarmIntent(context, REQ_CODE_MORNING))
        setInexactIdleAlarm(alarmManager, toEpochMs(evening), buildAlarmIntent(context, REQ_CODE_EVENING))
    }

    private fun setInexactIdleAlarm(
        alarmManager: AlarmManager,
        triggerAtMs: Long,
        pendingIntent: PendingIntent,
    ) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMs, pendingIntent)
            } else {
                alarmManager.set(AlarmManager.RTC_WAKEUP, triggerAtMs, pendingIntent)
            }
        } catch (_: SecurityException) {
            // Fallback silently on restrictive OEM builds; WorkManager + broadcasts still run.
        }
    }

    private fun schedulePeriodicWork(context: Context) {
        val request = PeriodicWorkRequestBuilder<WidgetRefreshWorker>(6, TimeUnit.HOURS).build()
        WorkManager.getInstance(context).enqueueUniquePeriodicWork(
            WORK_NAME,
            ExistingPeriodicWorkPolicy.KEEP,
            request,
        )
    }

    private fun buildAlarmIntent(context: Context, requestCode: Int): PendingIntent {
        val intent = Intent(context, WidgetRefreshReceiver::class.java).apply {
            action = ACTION_REFRESH_WIDGETS
        }
        var flags = PendingIntent.FLAG_UPDATE_CURRENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags = flags or PendingIntent.FLAG_IMMUTABLE
        }
        return PendingIntent.getBroadcast(context, requestCode, intent, flags)
    }

    private fun toEpochMs(target: LocalDateTimeTarget): Long =
        Calendar.getInstance().apply {
            set(target.year, target.month - 1, target.day, target.hour, target.minute, 0)
            set(Calendar.MILLISECOND, 0)
        }.timeInMillis
}
