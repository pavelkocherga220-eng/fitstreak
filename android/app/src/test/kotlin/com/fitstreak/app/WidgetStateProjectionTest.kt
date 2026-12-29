package com.fitstreak.app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class WidgetStateProjectionTest {
    private val hourMs = 3_600_000L
    private val minuteMs = 60_000L
    private val dayMs = 86_400_000L

    private fun localNow(
        year: Int,
        month: Int,
        day: Int,
        hour: Int,
        minute: Int,
    ): LocalNow {
        val midnight = EpochDay.fromCivil(year, month, day) * dayMs
        val nowMs = midnight + hour * hourMs + minute * minuteMs
        return LocalNow(year, month, day, hour, minute, nowMs, midnight)
    }

    @Test
    fun brandNewUserShowsWelcomePoseAndStartAction() {
        val p = WidgetStateProjection.project(
            WidgetStateV2(streakFreezes = 0, totalWorkoutsCompleted = 0),
            localNow(2026, 12, 29, 10, 0),
        )
        assertEquals(WidgetMascotPose.WELCOME, p.mascotPose)
        assertEquals(WidgetCtaAction.START, p.ctaAction)
        assertFalse(p.doneToday)
        assertFalse(p.isEveningUrgent)
    }

    @Test
    fun eveningThresholdSwitchesFromReadyAt1859ToUrgentAt1900() {
        val state = WidgetStateV2(
            streakCount = 5,
            totalWorkoutsCompleted = 5,
            lastCompletionDate = "2026-12-28",
            eveningHour = 19,
        )

        val before = WidgetStateProjection.project(state, localNow(2026, 12, 29, 18, 59))
        assertEquals(WidgetMascotPose.READY, before.mascotPose)
        assertEquals(WidgetCtaAction.START, before.ctaAction)
        assertFalse(before.isEveningUrgent)

        val at1900 = WidgetStateProjection.project(state, localNow(2026, 12, 29, 19, 0))
        assertEquals(WidgetMascotPose.URGENT, at1900.mascotPose)
        assertEquals(WidgetCtaAction.RESCUE, at1900.ctaAction)
        assertTrue(at1900.isEveningUrgent)
    }

    @Test
    fun workoutCompletedTodayShowsVictoryPoseEvenAfter1900() {
        val state = WidgetStateV2(
            streakCount = 6,
            totalWorkoutsCompleted = 6,
            lastCompletionDate = "2026-12-29",
            weekStartDate = "2026-12-28",
            weeklyWorkoutsDone = 2,
            weeklyCompletedDays = setOf(0, 1),
        )

        val p = WidgetStateProjection.project(state, localNow(2026, 12, 29, 21, 30))
        assertEquals(WidgetMascotPose.VICTORY, p.mascotPose)
        assertEquals(WidgetCtaAction.DONE, p.ctaAction)
        assertTrue(p.doneToday)
        assertFalse(p.isEveningUrgent)
    }

    @Test
    fun dailyGapWithFreezeSavesStreakAndShowsFreezePose() {
        val state = WidgetStateV2(
            streakCount = 10,
            streakFreezes = 1,
            totalWorkoutsCompleted = 10,
            lastCompletionDate = "2026-12-26",
            lastGapProcessedDate = null,
        )

        val p = WidgetStateProjection.project(state, localNow(2026, 12, 28, 0, 1))
        assertEquals(10, p.streakCount)
        assertEquals(0, p.freezesRemaining)
        assertTrue(p.usedFreeze)
        assertFalse(p.isStreakLost)
        assertFalse(p.canRepair)
        assertEquals(WidgetMascotPose.FREEZE, p.mascotPose)
        assertEquals(WidgetCtaAction.START, p.ctaAction)
    }

    @Test
    fun dailyGapWithoutFreezeLosesStreakAndOpens48hRepairWindow() {
        val state = WidgetStateV2(
            streakCount = 10,
            streakFreezes = 0,
            totalWorkoutsCompleted = 10,
            lastCompletionDate = "2026-12-26",
            lastGapProcessedDate = null,
            repairWindowHours = 48,
        )

        // At 00:01 on 2026-12-28 -> missed 1 day, burned at 2026-12-28 00:00 (1m ago -> repairable)
        val justLost = WidgetStateProjection.project(state, localNow(2026, 12, 28, 0, 1))
        assertEquals(0, justLost.streakCount)
        assertEquals(10, justLost.lostStreakCount)
        assertTrue(justLost.isStreakLost)
        assertTrue(justLost.canRepair)
        assertEquals(WidgetMascotPose.SAD, justLost.mascotPose)
        assertEquals(WidgetCtaAction.REPAIR, justLost.ctaAction)

        // Exactly 48h after burn -> still repairable
        val atBoundary = WidgetStateProjection.project(state, localNow(2026, 12, 30, 0, 0))
        assertTrue(atBoundary.canRepair)
        assertEquals(WidgetCtaAction.REPAIR, atBoundary.ctaAction)

        // 48h 1m after burn -> window expired
        val expired = WidgetStateProjection.project(state, localNow(2026, 12, 30, 0, 1))
        assertTrue(expired.isStreakLost)
        assertFalse(expired.canRepair)
        assertEquals(WidgetMascotPose.SAD, expired.mascotPose)
        assertEquals(WidgetCtaAction.START, expired.ctaAction)
    }

    @Test
    fun monday0001RolloverResetsWeeklyProgressAndChecksWeeklyGap() {
        val state = WidgetStateV2(
            streakMode = "weekly",
            streakCount = 4,
            streakFreezes = 1,
            totalWorkoutsCompleted = 12,
            lastCompletionDate = "2026-12-23",
            weekStartDate = "2026-12-21",
            weeklyWorkoutsTarget = 3,
            weeklyWorkoutsDone = 2,
            weeklyCompletedDays = setOf(0, 2),
            weekCounts = mapOf("2026-12-21" to 2),
            weeklyXp = 180,
        )

        // Saved by 1 freeze
        val saved = WidgetStateProjection.project(state, localNow(2026, 12, 28, 0, 1))
        assertEquals(4, saved.streakCount)
        assertEquals(0, saved.freezesRemaining)
        assertTrue(saved.usedFreeze)
        assertEquals(WidgetMascotPose.FREEZE, saved.mascotPose)
        assertEquals(0, saved.weeklyWorkoutsDone)
        assertTrue(saved.weeklyCompletedDays.isEmpty())
        assertEquals(0, saved.weeklyXp)
        assertEquals(0, saved.todayDayIndex) // Monday

        // Lost with 0 freezes -> repairable at Monday 00:01
        val lost = WidgetStateProjection.project(
            state.copy(streakFreezes = 0),
            localNow(2026, 12, 28, 0, 1),
        )
        assertEquals(0, lost.streakCount)
        assertEquals(4, lost.lostStreakCount)
        assertTrue(lost.isStreakLost)
        assertTrue(lost.canRepair)
        assertEquals(WidgetMascotPose.SAD, lost.mascotPose)
        assertEquals(WidgetCtaAction.REPAIR, lost.ctaAction)
    }

    @Test
    fun parsesValidWidgetStateV2JsonAndRejectsInvalidOrOldVersion() {
        val raw = """
            {
              "v": 2,
              "locale": "en",
              "streakMode": "weekly",
              "streakCount": 3,
              "streakFreezes": 2,
              "totalWorkoutsCompleted": 15,
              "lastCompletionDate": "2026-12-28",
              "lastGapProcessedDate": null,
              "lostStreakCount": 0,
              "streakLostAtMs": null,
              "repairWindowHours": 48,
              "weeklyWorkoutsTarget": 4,
              "weeklyWorkoutsDone": 2,
              "weekStartDate": "2026-12-28",
              "weeklyCompletedDays": [0, 2],
              "weekCounts": {"2026-12-28": 2, "2026-12-21": 4},
              "weeklyXp": 300,
              "workoutLabel": "Strength",
              "eveningHour": 19,
              "updatedAtMs": 123456
            }
        """.trimIndent()

        val parsed = WidgetStateProjection.parseJson(raw)
        assertNotNull(parsed)
        assertEquals("en", parsed!!.locale)
        assertEquals("weekly", parsed.streakMode)
        assertEquals(3, parsed.streakCount)
        assertEquals(2, parsed.streakFreezes)
        assertEquals(setOf(0, 2), parsed.weeklyCompletedDays)
        assertEquals(mapOf("2026-12-28" to 2, "2026-12-21" to 4), parsed.weekCounts)
        assertEquals("Strength", parsed.workoutLabel)
        assertNull(parsed.streakLostAtMs)

        assertNull(WidgetStateProjection.parseJson("""{"v":1}"""))
        assertNull(WidgetStateProjection.parseJson("not json"))
        assertNull(WidgetStateProjection.parseJson(""))
    }

    @Test
    fun refreshScheduleComputesNext0001And1900AcrossBoundaries() {
        val (m1, e1) = WidgetRefreshSchedule.nextRefreshTargets(2026, 12, 29, 0, 0)
        assertEquals(LocalDateTimeTarget(2026, 12, 29, 0, 1), m1)
        assertEquals(LocalDateTimeTarget(2026, 12, 29, 19, 0), e1)

        val (m2, e2) = WidgetRefreshSchedule.nextRefreshTargets(2026, 12, 29, 0, 1)
        assertEquals(LocalDateTimeTarget(2026, 12, 30, 0, 1), m2)
        assertEquals(LocalDateTimeTarget(2026, 12, 29, 19, 0), e2)

        val (m3, e3) = WidgetRefreshSchedule.nextRefreshTargets(2026, 12, 29, 19, 0)
        assertEquals(LocalDateTimeTarget(2026, 12, 30, 0, 1), m3)
        assertEquals(LocalDateTimeTarget(2026, 12, 30, 19, 0), e3)
    }

    @Test
    fun epochDayMatchesKnownCalendarDatesAndWeekdays() {
        assertEquals(0L, EpochDay.fromCivil(1970, 1, 1))
        assertEquals(3, EpochDay.dayOfWeekMon0(0L)) // Thursday
        val mon = EpochDay.fromCivil(2026, 12, 28)
        assertEquals(0, EpochDay.dayOfWeekMon0(mon)) // Monday
        assertEquals(1, EpochDay.dayOfWeekMon0(EpochDay.fromCivil(2026, 12, 29))) // Tuesday
        assertEquals("2026-12-28", EpochDay.formatYmd(EpochDay.weekStart(EpochDay.fromCivil(2026, 12, 31))))
    }
}
