package com.fitstreak.app

import android.app.ActivityOptions
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import androidx.core.content.ContextCompat
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import java.util.Calendar

/**
 * Renders both native XML Live Widgets (`2x2` and `4x2`) from read-only `widget_state_v2`.
 * Never accesses Hive or writes back user progress.
 */
object FitStreakWidgetRenderer {
    private const val WIDGET_STATE_KEY = "widget_state_v2"
    private const val OPEN_APP_URI = "fitstreak://home_widget"
    private const val OPEN_APP_REQ_CODE = 2001

    private val dayDotIds = intArrayOf(
        R.id.widget_day_dot_0,
        R.id.widget_day_dot_1,
        R.id.widget_day_dot_2,
        R.id.widget_day_dot_3,
        R.id.widget_day_dot_4,
        R.id.widget_day_dot_5,
        R.id.widget_day_dot_6,
    )

    private val dayLabelIds = intArrayOf(
        R.id.widget_day_label_0,
        R.id.widget_day_label_1,
        R.id.widget_day_label_2,
        R.id.widget_day_label_3,
        R.id.widget_day_label_4,
        R.id.widget_day_label_5,
        R.id.widget_day_label_6,
    )

    private val weekLabelsRu = arrayOf("Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс")
    private val weekLabelsEn = arrayOf("Mo", "Tu", "We", "Th", "Fr", "Sa", "Su")

    fun updateAllWidgets(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        val compactIds = manager.getAppWidgetIds(ComponentName(context, FitStreakWidget::class.java))
        if (compactIds.isNotEmpty()) {
            updateCompactWidgets(context, manager, compactIds)
        }
        val wideIds = manager.getAppWidgetIds(ComponentName(context, FitStreakWideWidget::class.java))
        if (wideIds.isNotEmpty()) {
            updateWideWidgets(context, manager, wideIds)
        }
    }

    fun hasAnyWidgets(context: Context): Boolean {
        val manager = AppWidgetManager.getInstance(context)
        val compact = manager.getAppWidgetIds(ComponentName(context, FitStreakWidget::class.java))
        val wide = manager.getAppWidgetIds(ComponentName(context, FitStreakWideWidget::class.java))
        return compact.isNotEmpty() || wide.isNotEmpty()
    }

    fun updateCompactWidgets(
        context: Context,
        manager: AppWidgetManager,
        widgetIds: IntArray,
    ) {
        val projection = loadProjection(context)
        val views = buildCompactViews(context, projection)
        for (id in widgetIds) {
            manager.updateAppWidget(id, views)
        }
    }

    fun updateWideWidgets(
        context: Context,
        manager: AppWidgetManager,
        widgetIds: IntArray,
    ) {
        val projection = loadProjection(context)
        val views = buildWideViews(context, projection)
        for (id in widgetIds) {
            manager.updateAppWidget(id, views)
        }
    }

    private fun loadProjection(context: Context): WidgetProjection {
        val prefs = HomeWidgetPlugin.getData(context)
        val rawJson = prefs.getString(WIDGET_STATE_KEY, null)
        val state = WidgetStateProjection.parseJson(rawJson) ?: WidgetStateV2()

        val cal = Calendar.getInstance()
        val year = cal.get(Calendar.YEAR)
        val month = cal.get(Calendar.MONTH) + 1
        val day = cal.get(Calendar.DAY_OF_MONTH)
        val hour = cal.get(Calendar.HOUR_OF_DAY)
        val minute = cal.get(Calendar.MINUTE)
        val nowMs = cal.timeInMillis

        val midnightCal = Calendar.getInstance().apply {
            set(year, month - 1, day, 0, 0, 0)
            set(Calendar.MILLISECOND, 0)
        }
        val localNow = LocalNow(
            year = year,
            month = month,
            day = day,
            hour = hour,
            minute = minute,
            nowEpochMs = nowMs,
            todayMidnightEpochMs = midnightCal.timeInMillis,
        )

        return WidgetStateProjection.project(
            state = state,
            now = localNow,
            epochDayToMidnightMs = { epochDay ->
                val (y, m, d) = EpochDay.toCivil(epochDay)
                Calendar.getInstance().apply {
                    set(y, m - 1, d, 0, 0, 0)
                    set(Calendar.MILLISECOND, 0)
                }.timeInMillis
            },
        )
    }

    private fun buildCompactViews(context: Context, p: WidgetProjection): RemoteViews {
        val isEn = p.locale == "en"
        val isWeekly = p.streakMode == "weekly"
        val views = RemoteViews(context.packageName, R.layout.widget_layout_2x2)

        views.setInt(R.id.widget_root, "setBackgroundResource", backgroundDrawableRes(p.backgroundStyle))

        val displayCount = if (p.isStreakLost && p.canRepair) p.lostStreakCount else p.streakCount
        views.setTextViewText(R.id.widget_streak_value, displayCount.toString())

        val label = when {
            p.isStreakLost && p.canRepair -> if (isEn) "lost · save" else "потерян"
            isWeekly -> if (isEn) "wk streak" else "нед. стрик"
            else -> if (isEn) "d streak" else "дн. стрик"
        }
        views.setTextViewText(R.id.widget_streak_label, label)

        if (p.freezesRemaining > 0) {
            views.setViewVisibility(R.id.widget_freeze_badge, View.VISIBLE)
            views.setTextViewText(R.id.widget_freeze_count, p.freezesRemaining.toString())
        } else {
            views.setViewVisibility(R.id.widget_freeze_badge, View.GONE)
        }

        views.setImageViewResource(
            R.id.widget_mascot,
            mascotDrawableRes(p.mascotDrawableName, p.mascotPose),
        )

        if (p.mascotPhrase.isNotBlank()) {
            views.setViewVisibility(R.id.widget_mascot_phrase, View.VISIBLE)
            views.setTextViewText(R.id.widget_mascot_phrase, p.mascotPhrase)
        } else {
            views.setViewVisibility(R.id.widget_mascot_phrase, View.GONE)
        }

        bindCtaButton(context, views, p, isCompact = true)

        views.setOnClickPendingIntent(
            R.id.widget_root,
            buildLaunchPendingIntent(context, OPEN_APP_URI, OPEN_APP_REQ_CODE),
        )
        return views
    }

    private fun buildWideViews(context: Context, p: WidgetProjection): RemoteViews {
        val isEn = p.locale == "en"
        val isWeekly = p.streakMode == "weekly"
        val views = RemoteViews(context.packageName, R.layout.widget_layout_4x2)

        views.setInt(R.id.widget_root, "setBackgroundResource", backgroundDrawableRes(p.backgroundStyle))

        val streakTitle = when {
            p.isStreakLost && p.canRepair -> if (isEn) {
                "Streak lost (${p.lostStreakCount})"
            } else {
                "Стрик потерян (${p.lostStreakCount})"
            }
            isWeekly -> if (isEn) "${p.streakCount} wk streak" else "${p.streakCount} нед. стрик"
            else -> if (isEn) "${p.streakCount} d streak" else "${p.streakCount} дн. стрик"
        }
        views.setTextViewText(R.id.widget_streak_title, streakTitle)

        if (p.freezesRemaining > 0) {
            views.setViewVisibility(R.id.widget_freeze_badge, View.VISIBLE)
            views.setTextViewText(R.id.widget_freeze_count, p.freezesRemaining.toString())
        } else {
            views.setViewVisibility(R.id.widget_freeze_badge, View.GONE)
        }

        views.setTextViewText(R.id.widget_xp_badge, "${p.weeklyXp} XP")
        views.setImageViewResource(
            R.id.widget_mascot,
            mascotDrawableRes(p.mascotDrawableName, p.mascotPose),
        )

        val dayLabels = if (isEn) weekLabelsEn else weekLabelsRu
        val accentColor = ContextCompat.getColor(context, accentResources(p.accentThemeId).colorRes)
        val mutedColor = ContextCompat.getColor(context, R.color.widget_text_muted)

        for (i in 0..6) {
            val done = p.weeklyCompletedDays.contains(i)
            val isToday = i == p.todayDayIndex

            val dotBg = when {
                isToday && done -> R.drawable.widget_day_today_done
                done -> R.drawable.widget_day_done
                isToday -> R.drawable.widget_day_today
                else -> R.drawable.widget_day_idle
            }
            views.setInt(dayDotIds[i], "setBackgroundResource", dotBg)
            views.setTextViewText(dayDotIds[i], "")
            views.setTextViewText(dayLabelIds[i], dayLabels[i])
            views.setTextColor(dayLabelIds[i], if (isToday) accentColor else mutedColor)
        }

        if (p.mascotPhrase.isNotBlank()) {
            views.setViewVisibility(R.id.widget_mascot_phrase, View.VISIBLE)
            views.setTextViewText(R.id.widget_mascot_phrase, p.mascotPhrase)
        } else {
            views.setViewVisibility(R.id.widget_mascot_phrase, View.GONE)
        }

        if (p.dailyQuestsTotal > 0) {
            views.setViewVisibility(R.id.widget_quests_badge, View.VISIBLE)
            val questsText = if (isEn) {
                "Quests ${p.dailyQuestsDone}/${p.dailyQuestsTotal}"
            } else {
                "Квесты ${p.dailyQuestsDone}/${p.dailyQuestsTotal}"
            }
            views.setTextViewText(R.id.widget_quests_badge, questsText)
            val questsColor = if (p.dailyQuestsDone >= p.dailyQuestsTotal) {
                ContextCompat.getColor(context, R.color.widget_success)
            } else {
                ContextCompat.getColor(context, R.color.widget_text_secondary)
            }
            views.setTextColor(R.id.widget_quests_badge, questsColor)
        } else {
            views.setViewVisibility(R.id.widget_quests_badge, View.GONE)
        }

        val statusText = when {
            p.mascotPose == WidgetMascotPose.WELCOME ->
                if (isEn) "Start your first workout" else "Начни первую тренировку"
            p.isStreakLost && p.canRepair ->
                if (isEn) "48h window to restore" else "48 ч на восстановление"
            p.isStreakLost ->
                if (isEn) "Start a fresh streak" else "Начни новый стрик"
            p.usedFreeze ->
                if (isEn) "Streak saved by freeze" else "Стрик спасён заморозкой"
            p.isEveningUrgent ->
                if (isEn) "Evening — keep it alive!" else "Вечер — успей закрыть!"
            p.doneToday || p.isWeeklyGoalDone ->
                if (isWeekly) {
                    if (isEn) "Week: ${p.weeklyWorkoutsDone}/${p.weeklyWorkoutsTarget} · Done"
                    else "Неделя: ${p.weeklyWorkoutsDone}/${p.weeklyWorkoutsTarget} · Готово"
                } else {
                    if (isEn) "Completed today" else "Выполнено сегодня"
                }
            isWeekly ->
                if (isEn) "Week: ${p.weeklyWorkoutsDone}/${p.weeklyWorkoutsTarget} ready"
                else "Неделя: ${p.weeklyWorkoutsDone}/${p.weeklyWorkoutsTarget}"
            p.workoutLabel.isNotBlank() ->
                if (isEn) "${p.workoutLabel} · Ready" else "${p.workoutLabel} · Ждёт"
            else ->
                if (isEn) "Ready for today" else "Ждёт сегодня"
        }
        views.setTextViewText(R.id.widget_status_text, statusText)

        bindCtaButton(context, views, p, isCompact = false)
        views.setOnClickPendingIntent(
            R.id.widget_root,
            buildLaunchPendingIntent(context, OPEN_APP_URI, OPEN_APP_REQ_CODE),
        )
        return views
    }

    private fun bindCtaButton(
        context: Context,
        views: RemoteViews,
        p: WidgetProjection,
        isCompact: Boolean,
    ) {
        val isEn = p.locale == "en"
        val (label, bgRes) = when (p.ctaAction) {
            WidgetCtaAction.DONE -> Pair(
                if (isEn) "Done" else "Готово",
                R.drawable.widget_btn_done,
            )
            WidgetCtaAction.REPAIR -> Pair(
                if (isCompact) {
                    if (isEn) "Save" else "Спасти"
                } else {
                    if (isEn) "Restore" else "Починить"
                },
                R.drawable.widget_btn_repair,
            )
            WidgetCtaAction.RESCUE -> Pair(
                if (isCompact) {
                    if (isEn) "2m save" else "Спасти"
                } else {
                    if (isEn) "Save · 2m" else "Спасти · 2м"
                },
                R.drawable.widget_btn_rescue,
            )
            WidgetCtaAction.START -> Pair(
                if (isEn) "Start" else "Старт",
                accentResources(p.accentThemeId).startButtonBgRes,
            )
        }

        views.setTextViewText(R.id.widget_cta_button, label)
        views.setInt(R.id.widget_cta_button, "setBackgroundResource", bgRes)
        views.setOnClickPendingIntent(
            R.id.widget_cta_button,
            buildLaunchPendingIntent(context, p.ctaAction.deepLinkUri, p.ctaAction.requestCode),
        )
    }

    private fun backgroundDrawableRes(style: WidgetBackgroundStyle): Int = when (style) {
        WidgetBackgroundStyle.HOT_STREAK -> R.drawable.widget_bg_hot_streak
        WidgetBackgroundStyle.FREEZE -> R.drawable.widget_bg_freeze
        WidgetBackgroundStyle.EVENING_URGENT -> R.drawable.widget_bg_urgent
        WidgetBackgroundStyle.ACCENT_CORAL -> R.drawable.widget_bg_accent_coral
        WidgetBackgroundStyle.ACCENT_EMERALD -> R.drawable.widget_bg_accent_emerald
        WidgetBackgroundStyle.ACCENT_NEON_INDIGO -> R.drawable.widget_bg_accent_neon_indigo
        WidgetBackgroundStyle.ACCENT_ULTRAVIOLET -> R.drawable.widget_bg_accent_ultraviolet
        WidgetBackgroundStyle.ACCENT_ARCTIC_ICE -> R.drawable.widget_bg_accent_arctic_ice
        WidgetBackgroundStyle.ACCENT_GOLD_CHAMPION -> R.drawable.widget_bg_accent_gold_champion
    }

    private data class AccentWidgetResources(
        val colorRes: Int,
        val startButtonBgRes: Int,
    )

    private fun accentResources(accentThemeId: String): AccentWidgetResources = when (accentThemeId) {
        "emerald" -> AccentWidgetResources(R.color.widget_accent_emerald, R.drawable.widget_btn_accent_emerald)
        "neon_indigo" -> AccentWidgetResources(R.color.widget_accent_neon_indigo, R.drawable.widget_btn_accent_neon_indigo)
        "ultraviolet" -> AccentWidgetResources(R.color.widget_accent_ultraviolet, R.drawable.widget_btn_accent_ultraviolet)
        "arctic_ice" -> AccentWidgetResources(R.color.widget_accent_arctic_ice, R.drawable.widget_btn_accent_arctic_ice)
        "gold_champion" -> AccentWidgetResources(R.color.widget_accent_gold_champion, R.drawable.widget_btn_accent_gold_champion)
        else -> AccentWidgetResources(R.color.widget_accent_coral, R.drawable.widget_btn_primary)
    }

    private fun mascotDrawableRes(drawableName: String, fallbackPose: WidgetMascotPose): Int =
        when (drawableName) {
            "bear_fire_warrior_ready" -> R.drawable.bear_fire_warrior_ready
            "bear_fire_warrior_victory" -> R.drawable.bear_fire_warrior_victory
            "bear_arctic_athlete_ready" -> R.drawable.bear_arctic_athlete_ready
            "bear_arctic_athlete_victory" -> R.drawable.bear_arctic_athlete_victory
            "bear_neon_sprinter_ready" -> R.drawable.bear_neon_sprinter_ready
            "bear_neon_sprinter_victory" -> R.drawable.bear_neon_sprinter_victory
            "bear_welcome" -> R.drawable.bear_welcome
            "bear_ready" -> R.drawable.bear_ready
            "bear_victory" -> R.drawable.bear_victory
            "bear_urgent" -> R.drawable.bear_urgent
            "bear_freeze" -> R.drawable.bear_freeze
            "bear_sad" -> R.drawable.bear_sad
            else -> when (fallbackPose) {
                WidgetMascotPose.WELCOME -> R.drawable.bear_welcome
                WidgetMascotPose.READY -> R.drawable.bear_ready
                WidgetMascotPose.VICTORY -> R.drawable.bear_victory
                WidgetMascotPose.URGENT -> R.drawable.bear_urgent
                WidgetMascotPose.FREEZE -> R.drawable.bear_freeze
                WidgetMascotPose.SAD -> R.drawable.bear_sad
            }
        }

    /**
     * Always targets explicit [MainActivity] so deep links survive `<activity-alias>` icon skins.
     * Matches `HomeWidgetLaunchIntent.HOME_WIDGET_LAUNCH_ACTION` so Flutter receives the URI.
     */
    private fun buildLaunchPendingIntent(
        context: Context,
        uri: String,
        requestCode: Int,
    ): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            action = HomeWidgetLaunchIntent.HOME_WIDGET_LAUNCH_ACTION
            data = Uri.parse(uri)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }

        var piFlags = PendingIntent.FLAG_UPDATE_CURRENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            piFlags = piFlags or PendingIntent.FLAG_IMMUTABLE
        }

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            return PendingIntent.getActivity(context, requestCode, intent, piFlags)
        }

        val options = ActivityOptions.makeBasic()
        if (Build.VERSION.SDK_INT >= 35) {
            options.setPendingIntentCreatorBackgroundActivityStartMode(
                ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED,
            )
        } else {
            options.pendingIntentBackgroundActivityStartMode =
                ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED
        }
        return PendingIntent.getActivity(context, requestCode, intent, piFlags, options.toBundle())
    }
}
