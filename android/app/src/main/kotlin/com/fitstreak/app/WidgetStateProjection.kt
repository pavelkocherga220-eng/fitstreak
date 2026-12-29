package com.fitstreak.app

import org.json.JSONObject

/**
 * 6 emotional poses of the 3D Mascot Companion stored in `res/drawable-nodpi/bear_*.webp`.
 */
enum class WidgetMascotPose(val drawableName: String) {
    WELCOME("bear_welcome"),
    READY("bear_ready"),
    VICTORY("bear_victory"),
    URGENT("bear_urgent"),
    FREEZE("bear_freeze"),
    SAD("bear_sad"),
}

/**
 * Primary action zone for the native Live Widget CTA button.
 */
enum class WidgetCtaAction(val deepLinkUri: String, val requestCode: Int) {
    START("fitstreak://workout", 2002),
    RESCUE("fitstreak://rescue", 2003),
    REPAIR("fitstreak://repair", 2004),
    DONE("fitstreak://home_widget", 2001),
}

/**
 * Compact `widget_state_v2` JSON snapshot written by Flutter's `HomeWidgetSyncService`.
 * Read-only in Kotlin: never writes back to Hive or modifies user data.
 */
data class WidgetStateV2(
    val version: Int = 2,
    val locale: String = "ru",
    val streakMode: String = "daily",
    val streakCount: Int = 0,
    val streakFreezes: Int = 0,
    val totalWorkoutsCompleted: Int = 0,
    val lastCompletionDate: String? = null,
    val lastGapProcessedDate: String? = null,
    val lostStreakCount: Int = 0,
    val streakLostAtMs: Long? = null,
    val repairWindowHours: Int = 48,
    val weeklyWorkoutsTarget: Int = 4,
    val weeklyWorkoutsDone: Int = 0,
    val weekStartDate: String? = null,
    val weeklyCompletedDays: Set<Int> = emptySet(),
    val weekCounts: Map<String, Int> = emptyMap(),
    val weeklyXp: Int = 0,
    val workoutLabel: String = "",
    val eveningHour: Int = 19,
    val updatedAtMs: Long = 0L,
)

/**
 * Local wall-clock snapshot passed into [WidgetStateProjection.project]
 * so DST handling stays exact on Android and deterministic in JVM tests.
 */
data class LocalNow(
    val year: Int,
    val month: Int,
    val day: Int,
    val hour: Int,
    val minute: Int,
    val nowEpochMs: Long,
    val todayMidnightEpochMs: Long,
)

/**
 * Read-only projection of [WidgetStateV2] at a specific [LocalNow].
 */
data class WidgetProjection(
    val mascotPose: WidgetMascotPose,
    val ctaAction: WidgetCtaAction,
    val streakMode: String,
    val streakCount: Int,
    val lostStreakCount: Int,
    val freezesRemaining: Int,
    val doneToday: Boolean,
    val isWeeklyGoalDone: Boolean,
    val isEveningUrgent: Boolean,
    val isStreakLost: Boolean,
    val canRepair: Boolean,
    val usedFreeze: Boolean,
    val weeklyWorkoutsDone: Int,
    val weeklyWorkoutsTarget: Int,
    val weeklyCompletedDays: Set<Int>,
    val weeklyXp: Int,
    val todayDayIndex: Int, // 0 = Mon ... 6 = Sun
    val locale: String,
    val workoutLabel: String,
)

/**
 * Target local wall-clock date/time for scheduled widget refreshes.
 */
data class LocalDateTimeTarget(
    val year: Int,
    val month: Int,
    val day: Int,
    val hour: Int,
    val minute: Int,
)

/**
 * DST-safe civil calendar day helpers (Howard Hinnant's algorithm).
 * Matches Dart's `DateTime.utc(y, m, d).difference(...).inDays` identically.
 */
object EpochDay {
    fun fromCivil(year: Int, month: Int, day: Int): Long {
        val y = if (month <= 2) year - 1L else year.toLong()
        val era = (if (y >= 0L) y else y - 399L) / 400L
        val yoe = y - era * 400L
        val m = month.toLong()
        val d = day.toLong()
        val doy = (153L * (m + (if (m > 2L) -3L else 9L)) + 2L) / 5L + d - 1L
        val doe = yoe * 365L + yoe / 4L - yoe / 100L + doy
        return era * 146097L + doe - 719468L
    }

    fun toCivil(epochDay: Long): Triple<Int, Int, Int> {
        val z = epochDay + 719468L
        val era = (if (z >= 0L) z else z - 146096L) / 146097L
        val doe = z - era * 146097L
        val yoe = (doe - doe / 1460L + doe / 36524L - doe / 146096L) / 365L
        val y = yoe + era * 400L
        val doy = doe - (365L * yoe + yoe / 4L - yoe / 100L)
        val mp = (5L * doy + 2L) / 153L
        val d = doy - (153L * mp + 2L) / 5L + 1L
        val m = mp + (if (mp < 10L) 3L else -9L)
        val year = y + (if (m <= 2L) 1L else 0L)
        return Triple(year.toInt(), m.toInt(), d.toInt())
    }

    /** Day of week where Monday = 0 ... Sunday = 6. (1970-01-01 was Thursday = 3.) */
    fun dayOfWeekMon0(epochDay: Long): Int =
        (((epochDay + 3L) % 7L) + 7L).toInt() % 7

    /** Monday of the week containing [epochDay]. */
    fun weekStart(epochDay: Long): Long = epochDay - dayOfWeekMon0(epochDay).toLong()

    fun parseYmd(raw: String?): Long? {
        if (raw.isNullOrBlank() || raw.length < 10) return null
        val parts = raw.substring(0, 10).split('-')
        if (parts.size != 3) return null
        val y = parts[0].toIntOrNull() ?: return null
        val m = parts[1].toIntOrNull() ?: return null
        val d = parts[2].toIntOrNull() ?: return null
        if (m !in 1..12 || d !in 1..31) return null
        return fromCivil(y, m, d)
    }

    fun formatYmd(epochDay: Long): String {
        val (y, m, d) = toCivil(epochDay)
        val ys = y.toString().padStart(4, '0')
        val ms = m.toString().padStart(2, '0')
        val ds = d.toString().padStart(2, '0')
        return "$ys-$ms-$ds"
    }
}

/**
 * Pure schedule calculator for the two daily inexact refresh alarms (`00:01` and `19:00`).
 */
object WidgetRefreshSchedule {
    const val MORNING_HOUR = 0
    const val MORNING_MINUTE = 1
    const val EVENING_HOUR = 19
    const val EVENING_MINUTE = 0

    fun nextRefreshTargets(
        year: Int,
        month: Int,
        day: Int,
        hour: Int,
        minute: Int,
    ): Pair<LocalDateTimeTarget, LocalDateTimeTarget> {
        val today = EpochDay.fromCivil(year, month, day)
        val currentMinutes = hour * 60 + minute

        val morningDay = if (currentMinutes < MORNING_HOUR * 60 + MORNING_MINUTE) {
            today
        } else {
            today + 1L
        }
        val (my, mm, md) = EpochDay.toCivil(morningDay)
        val morning = LocalDateTimeTarget(my, mm, md, MORNING_HOUR, MORNING_MINUTE)

        val eveningDay = if (currentMinutes < EVENING_HOUR * 60 + EVENING_MINUTE) {
            today
        } else {
            today + 1L
        }
        val (ey, em, ed) = EpochDay.toCivil(eveningDay)
        val evening = LocalDateTimeTarget(ey, em, ed, EVENING_HOUR, EVENING_MINUTE)

        return morning to evening
    }
}

/**
 * Pure Kotlin read-only mirror of Dart's `streak_logic.processGap`,
 * `goal_logic.processWeeklyStreakGap`, `streak_logic.canRepairStreak`,
 * and Monday 00:01 week rollover.
 */
object WidgetStateProjection {
    private const val MILLIS_PER_HOUR = 3_600_000L
    private const val MILLIS_PER_DAY = 86_400_000L

    fun parseJson(raw: String?): WidgetStateV2? {
        if (raw.isNullOrBlank()) return null
        return try {
            val obj = JSONObject(raw)
            if (obj.optInt("v", 0) != 2) return null

            val completedDays = mutableSetOf<Int>()
            val daysArr = obj.optJSONArray("weeklyCompletedDays")
            if (daysArr != null) {
                for (i in 0 until daysArr.length()) {
                    val idx = daysArr.optInt(i, -1)
                    if (idx in 0..6) completedDays.add(idx)
                }
            }

            val weekCounts = mutableMapOf<String, Int>()
            val countsObj = obj.optJSONObject("weekCounts")
            if (countsObj != null) {
                val keys = countsObj.keys()
                while (keys.hasNext()) {
                    val k = keys.next()
                    weekCounts[k] = countsObj.optInt(k, 0)
                }
            }

            val lostAtMs = if (obj.isNull("streakLostAtMs")) {
                null
            } else {
                obj.optLong("streakLostAtMs")
            }

            val lastComp = if (obj.isNull("lastCompletionDate")) {
                null
            } else {
                obj.optString("lastCompletionDate").takeIf { it.isNotBlank() }
            }

            val lastGap = if (obj.isNull("lastGapProcessedDate")) {
                null
            } else {
                obj.optString("lastGapProcessedDate").takeIf { it.isNotBlank() }
            }

            val weekStart = if (obj.isNull("weekStartDate")) {
                null
            } else {
                obj.optString("weekStartDate").takeIf { it.isNotBlank() }
            }

            WidgetStateV2(
                version = 2,
                locale = if (obj.optString("locale") == "en") "en" else "ru",
                streakMode = if (obj.optString("streakMode") == "weekly") "weekly" else "daily",
                streakCount = obj.optInt("streakCount", 0).coerceAtLeast(0),
                streakFreezes = obj.optInt("streakFreezes", 0).coerceAtLeast(0),
                totalWorkoutsCompleted = obj.optInt("totalWorkoutsCompleted", 0).coerceAtLeast(0),
                lastCompletionDate = lastComp,
                lastGapProcessedDate = lastGap,
                lostStreakCount = obj.optInt("lostStreakCount", 0).coerceAtLeast(0),
                streakLostAtMs = lostAtMs,
                repairWindowHours = obj.optInt("repairWindowHours", 48).coerceAtLeast(1),
                weeklyWorkoutsTarget = obj.optInt("weeklyWorkoutsTarget", 4).coerceIn(2, 7),
                weeklyWorkoutsDone = obj.optInt("weeklyWorkoutsDone", 0).coerceAtLeast(0),
                weekStartDate = weekStart,
                weeklyCompletedDays = completedDays,
                weekCounts = weekCounts,
                weeklyXp = obj.optInt("weeklyXp", 0).coerceAtLeast(0),
                workoutLabel = obj.optString("workoutLabel", ""),
                eveningHour = obj.optInt("eveningHour", 19).coerceIn(0, 23),
                updatedAtMs = obj.optLong("updatedAtMs", 0L),
            )
        } catch (_: Exception) {
            null
        }
    }

    fun project(
        state: WidgetStateV2,
        now: LocalNow,
        epochDayToMidnightMs: (Long) -> Long = { epochDay ->
            val today = EpochDay.fromCivil(now.year, now.month, now.day)
            now.todayMidnightEpochMs - (today - epochDay) * MILLIS_PER_DAY
        },
    ): WidgetProjection {
        val today = EpochDay.fromCivil(now.year, now.month, now.day)
        val currentWeekStart = EpochDay.weekStart(today)
        val todayDayIdx = EpochDay.dayOfWeekMon0(today)

        val lastCompDay = EpochDay.parseYmd(state.lastCompletionDate)
        val lastGapDay = EpochDay.parseYmd(state.lastGapProcessedDate)
        val snapshotWeekStart = EpochDay.parseYmd(state.weekStartDate)

        val doneToday = lastCompDay != null && lastCompDay == today
        val isWeeklyMode = state.streakMode == "weekly"

        // Monday 00:01 week rollover: clear weekly counters once we cross into a new week.
        val crossedWeekBoundary = snapshotWeekStart != null && currentWeekStart > snapshotWeekStart
        val projectedWeeklyDone = if (crossedWeekBoundary) 0 else state.weeklyWorkoutsDone
        val projectedCompletedDays = if (crossedWeekBoundary) emptySet() else state.weeklyCompletedDays
        val projectedWeeklyXp = if (crossedWeekBoundary) 0 else state.weeklyXp
        val isWeeklyGoalDone = isWeeklyMode && projectedWeeklyDone >= state.weeklyWorkoutsTarget

        // Read-only gap projection (mirrors Dart `processGap` / `processWeeklyStreakGap`).
        var projectedStreak = state.streakCount
        var projectedFreezes = state.streakFreezes
        var projectedLostStreak = state.lostStreakCount
        var projectedLostAtMs = state.streakLostAtMs
        var usedFreeze = false
        var streakLostInProjection = false

        if (state.streakCount > 0 && lastCompDay != null) {
            if (isWeeklyMode) {
                val lastCompWeek = EpochDay.weekStart(lastCompDay)
                val lastProcWeek = lastGapDay?.let { EpochDay.weekStart(it) }
                var cursor = if (lastProcWeek != null && lastProcWeek > lastCompWeek) {
                    lastProcWeek
                } else {
                    lastCompWeek
                }
                if (cursor < currentWeekStart) {
                    var missedWeeks = 0
                    var burnEpochDay: Long? = null
                    var safety = 0
                    while (cursor < currentWeekStart && safety < 200) {
                        val doneInWeek = state.weekCounts[EpochDay.formatYmd(cursor)] ?: 0
                        if (doneInWeek < state.weeklyWorkoutsTarget) {
                            missedWeeks++
                            if (missedWeeks == state.streakFreezes + 1 && burnEpochDay == null) {
                                burnEpochDay = cursor + 7L
                            }
                        }
                        cursor += 7L
                        safety++
                    }
                    if (missedWeeks > 0) {
                        if (state.streakFreezes >= missedWeeks) {
                            projectedFreezes = state.streakFreezes - missedWeeks
                            usedFreeze = true
                        } else {
                            projectedLostStreak = state.streakCount
                            projectedStreak = 0
                            projectedLostAtMs = epochDayToMidnightMs(burnEpochDay ?: currentWeekStart)
                            streakLostInProjection = true
                        }
                    }
                }
            } else {
                val charged = if (lastGapDay == null) lastCompDay else lastGapDay - 1L
                val anchor = if (charged > lastCompDay) charged else lastCompDay
                val missed = (today - anchor - 1L).toInt()
                if (missed > 0) {
                    if (state.streakFreezes >= missed) {
                        projectedFreezes = state.streakFreezes - missed
                        usedFreeze = true
                    } else {
                        val burnEpochDay = anchor + state.streakFreezes.toLong() + 2L
                        projectedLostStreak = state.streakCount
                        projectedStreak = 0
                        projectedLostAtMs = epochDayToMidnightMs(burnEpochDay)
                        streakLostInProjection = true
                    }
                }
            }
        }

        // If Dart already consumed a freeze earlier today and updated lastGapProcessedDate = today,
        // keep showing the freeze mascot pose for the remainder of the day until a workout is done.
        val freezeConsumedEarlierToday = !usedFreeze &&
            !doneToday &&
            projectedStreak > 0 &&
            lastCompDay != null &&
            lastGapDay != null &&
            lastGapDay == today &&
            (today - lastCompDay) > 1L
        if (freezeConsumedEarlierToday) {
            usedFreeze = true
        }

        // Repair window check (mirrors Dart `canRepairStreak`).
        val repairWindowMs = state.repairWindowHours.toLong() * MILLIS_PER_HOUR
        val elapsedSinceLoss = projectedLostAtMs?.let { now.nowEpochMs - it }
        val hasLostState = streakLostInProjection || (projectedStreak == 0 && projectedLostStreak > 0)
        val canRepair = hasLostState &&
            projectedLostStreak > 0 &&
            elapsedSinceLoss != null &&
            elapsedSinceLoss >= 0L &&
            elapsedSinceLoss <= repairWindowMs

        val isGoalCoveredToday = if (isWeeklyMode) (doneToday || isWeeklyGoalDone) else doneToday
        val isEveningUrgent = !isGoalCoveredToday &&
            !hasLostState &&
            !usedFreeze &&
            projectedStreak > 0 &&
            now.hour >= state.eveningHour

        val isBrandNewUser = state.totalWorkoutsCompleted == 0 &&
            lastCompDay == null &&
            projectedStreak == 0 &&
            !hasLostState

        val mascotPose = when {
            isBrandNewUser -> WidgetMascotPose.WELCOME
            isGoalCoveredToday -> WidgetMascotPose.VICTORY
            hasLostState -> WidgetMascotPose.SAD
            usedFreeze -> WidgetMascotPose.FREEZE
            isEveningUrgent -> WidgetMascotPose.URGENT
            else -> WidgetMascotPose.READY
        }

        val ctaAction = when {
            isGoalCoveredToday -> WidgetCtaAction.DONE
            canRepair -> WidgetCtaAction.REPAIR
            isEveningUrgent -> WidgetCtaAction.RESCUE
            else -> WidgetCtaAction.START
        }

        return WidgetProjection(
            mascotPose = mascotPose,
            ctaAction = ctaAction,
            streakMode = state.streakMode,
            streakCount = projectedStreak,
            lostStreakCount = if (hasLostState) projectedLostStreak else 0,
            freezesRemaining = projectedFreezes,
            doneToday = doneToday,
            isWeeklyGoalDone = isWeeklyGoalDone,
            isEveningUrgent = isEveningUrgent,
            isStreakLost = hasLostState,
            canRepair = canRepair,
            usedFreeze = usedFreeze,
            weeklyWorkoutsDone = projectedWeeklyDone,
            weeklyWorkoutsTarget = state.weeklyWorkoutsTarget,
            weeklyCompletedDays = projectedCompletedDays,
            weeklyXp = projectedWeeklyXp,
            todayDayIndex = todayDayIdx,
            locale = state.locale,
            workoutLabel = state.workoutLabel,
        )
    }
}
