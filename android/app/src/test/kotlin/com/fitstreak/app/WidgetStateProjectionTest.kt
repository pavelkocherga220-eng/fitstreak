package com.fitstreak.app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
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
        // Legacy v2 snapshot must default new v3 fields safely without crashing.
        assertEquals("coral", parsed.accentThemeId)
        assertNull(parsed.mascotLookId)
        assertEquals(0, parsed.dailyQuestsDone)
        assertEquals(0, parsed.dailyQuestsTotal)

        assertNull(WidgetStateProjection.parseJson("""{"v":1}"""))
        assertNull(WidgetStateProjection.parseJson("not json"))
        assertNull(WidgetStateProjection.parseJson(""))
    }

    @Test
    fun parsesV3SnapshotWithCosmeticsQuestsAndPhrase() {
        val raw = """
            {
              "v": 3,
              "locale": "ru",
              "streakMode": "daily",
              "streakCount": 8,
              "streakFreezes": 1,
              "totalWorkoutsCompleted": 20,
              "lastCompletionDate": "2026-12-28",
              "lastGapProcessedDate": null,
              "lostStreakCount": 0,
              "streakLostAtMs": null,
              "repairWindowHours": 48,
              "weeklyWorkoutsTarget": 4,
              "weeklyWorkoutsDone": 1,
              "weekStartDate": "2026-12-28",
              "weeklyCompletedDays": [0],
              "weekCounts": {"2026-12-28": 1},
              "weeklyXp": 120,
              "workoutLabel": "Силовая",
              "eveningHour": 19,
              "accentThemeId": "emerald",
              "mascotLookId": "mascot_fire_warrior",
              "dailyQuestsDone": 2,
              "dailyQuestsTotal": 3,
              "questDate": "2026-12-29",
              "mascotPhraseKey": "ready_1",
              "mascotPhrase": "Огонёк ждёт твой старт",
              "updatedAtMs": 999999
            }
        """.trimIndent()

        val parsed = WidgetStateProjection.parseJson(raw)
        assertNotNull(parsed)
        assertEquals(3, parsed!!.version)
        assertEquals("emerald", parsed.accentThemeId)
        assertEquals("fire_warrior", parsed.mascotLookId)
        assertEquals(2, parsed.dailyQuestsDone)
        assertEquals(3, parsed.dailyQuestsTotal)
        assertEquals("2026-12-29", parsed.questDate)
        assertEquals("ready_1", parsed.mascotPhraseKey)
        assertEquals("Огонёк ждёт твой старт", parsed.mascotPhrase)

        // Unknown cosmetics fall back safely.
        val unknown = WidgetStateProjection.parseJson(
            """{"v":3,"accentThemeId":"bogus","mascotLookId":"mascot_bogus"}""",
        )
        assertNotNull(unknown)
        assertEquals("coral", unknown!!.accentThemeId)
        assertNull(unknown.mascotLookId)
    }

    @Test
    fun selectsDynamicBackgroundForHotStreakFreezeUrgentAndAllAccentThemes() {
        // Hot streak (trained today)
        val hot = WidgetStateProjection.project(
            WidgetStateV2(
                streakCount = 6,
                totalWorkoutsCompleted = 6,
                lastCompletionDate = "2026-12-29",
                accentThemeId = "emerald",
            ),
            localNow(2026, 12, 29, 15, 0),
        )
        assertEquals(WidgetBackgroundStyle.HOT_STREAK, hot.backgroundStyle)

        // Freeze active
        val freeze = WidgetStateProjection.project(
            WidgetStateV2(
                streakCount = 10,
                streakFreezes = 1,
                totalWorkoutsCompleted = 10,
                lastCompletionDate = "2026-12-26",
                accentThemeId = "ultraviolet",
            ),
            localNow(2026, 12, 28, 9, 0),
        )
        assertEquals(WidgetBackgroundStyle.FREEZE, freeze.backgroundStyle)

        // Evening urgency (>= 19:00)
        val urgent = WidgetStateProjection.project(
            WidgetStateV2(
                streakCount = 5,
                totalWorkoutsCompleted = 5,
                lastCompletionDate = "2026-12-28",
                eveningHour = 19,
                accentThemeId = "arctic_ice",
            ),
            localNow(2026, 12, 29, 19, 0),
        )
        assertEquals(WidgetBackgroundStyle.EVENING_URGENT, urgent.backgroundStyle)

        // Normal state mirrors every supported Accent Theme ID
        val expectedByTheme = mapOf(
            "coral" to WidgetBackgroundStyle.ACCENT_CORAL,
            "emerald" to WidgetBackgroundStyle.ACCENT_EMERALD,
            "neon_indigo" to WidgetBackgroundStyle.ACCENT_NEON_INDIGO,
            "ultraviolet" to WidgetBackgroundStyle.ACCENT_ULTRAVIOLET,
            "arctic_ice" to WidgetBackgroundStyle.ACCENT_ARCTIC_ICE,
            "gold_champion" to WidgetBackgroundStyle.ACCENT_GOLD_CHAMPION,
            "unknown_theme" to WidgetBackgroundStyle.ACCENT_CORAL,
        )
        for ((themeId, expectedStyle) in expectedByTheme) {
            val normal = WidgetStateProjection.project(
                WidgetStateV2(
                    streakCount = 3,
                    totalWorkoutsCompleted = 3,
                    lastCompletionDate = "2026-12-28",
                    accentThemeId = themeId,
                ),
                localNow(2026, 12, 29, 12, 0),
            )
            assertEquals("Accent theme $themeId", expectedStyle, normal.backgroundStyle)
        }
    }

    @Test
    fun resolvesMascotLookForShowcasePosesAndFallsBackSafelyForRarePoses() {
        val looks = listOf("fire_warrior", "arctic_athlete", "neon_sprinter")
        for (look in looks) {
            // READY -> bear_<look>_ready
            val ready = WidgetStateProjection.project(
                WidgetStateV2(
                    streakCount = 4,
                    totalWorkoutsCompleted = 4,
                    lastCompletionDate = "2026-12-28",
                    mascotLookId = look,
                ),
                localNow(2026, 12, 29, 11, 0),
            )
            assertEquals("bear_${look}_ready", ready.mascotDrawableName)

            // VICTORY -> bear_<look>_victory
            val victory = WidgetStateProjection.project(
                WidgetStateV2(
                    streakCount = 5,
                    totalWorkoutsCompleted = 5,
                    lastCompletionDate = "2026-12-29",
                    mascotLookId = look,
                ),
                localNow(2026, 12, 29, 11, 0),
            )
            assertEquals("bear_${look}_victory", victory.mascotDrawableName)

            // URGENT (rare pose) -> safe fallback to bear_urgent
            val urgent = WidgetStateProjection.project(
                WidgetStateV2(
                    streakCount = 4,
                    totalWorkoutsCompleted = 4,
                    lastCompletionDate = "2026-12-28",
                    mascotLookId = look,
                ),
                localNow(2026, 12, 29, 19, 30),
            )
            assertEquals("bear_urgent", urgent.mascotDrawableName)

            // FREEZE (rare pose) -> safe fallback to bear_freeze
            val freeze = WidgetStateProjection.project(
                WidgetStateV2(
                    streakCount = 4,
                    streakFreezes = 1,
                    totalWorkoutsCompleted = 4,
                    lastCompletionDate = "2026-12-26",
                    mascotLookId = look,
                ),
                localNow(2026, 12, 28, 10, 0),
            )
            assertEquals("bear_freeze", freeze.mascotDrawableName)

            // SAD (rare pose) -> safe fallback to bear_sad
            val sad = WidgetStateProjection.project(
                WidgetStateV2(
                    streakCount = 4,
                    streakFreezes = 0,
                    totalWorkoutsCompleted = 4,
                    lastCompletionDate = "2026-12-26",
                    mascotLookId = look,
                ),
                localNow(2026, 12, 28, 10, 0),
            )
            assertEquals("bear_sad", sad.mascotDrawableName)

            // WELCOME (rare pose) -> safe fallback to bear_welcome
            val welcome = WidgetStateProjection.project(
                WidgetStateV2(
                    streakCount = 0,
                    totalWorkoutsCompleted = 0,
                    mascotLookId = look,
                ),
                localNow(2026, 12, 29, 10, 0),
            )
            assertEquals("bear_welcome", welcome.mascotDrawableName)
        }

        // Null / unknown look falls back to base ready & victory
        val classic = WidgetStateProjection.project(
            WidgetStateV2(
                streakCount = 4,
                totalWorkoutsCompleted = 4,
                lastCompletionDate = "2026-12-28",
                mascotLookId = null,
            ),
            localNow(2026, 12, 29, 11, 0),
        )
        assertEquals("bear_ready", classic.mascotDrawableName)
    }

    @Test
    fun projectsMascotPhraseAutonomouslyAndResetsDailyQuestsAtMidnight() {
        val snapshot = WidgetStateV2(
            locale = "ru",
            streakCount = 5,
            totalWorkoutsCompleted = 5,
            lastCompletionDate = "2026-12-28",
            dailyQuestsDone = 2,
            dailyQuestsTotal = 3,
            questDate = "2026-12-29",
            mascotPhraseKey = "ready_0",
            mascotPhrase = "Пора размяться!",
        )

        // Same day before 19:00: keeps Dart phrase and 2/3 quests.
        val daytime = WidgetStateProjection.project(snapshot, localNow(2026, 12, 29, 14, 0))
        assertEquals("ready_0", daytime.mascotPhraseKey)
        assertEquals("Пора размяться!", daytime.mascotPhrase)
        assertEquals(2, daytime.dailyQuestsDone)
        assertEquals(3, daytime.dailyQuestsTotal)

        // Same day at 19:00: transitions autonomously to urgent phrase while keeping today's quests.
        val evening = WidgetStateProjection.project(snapshot, localNow(2026, 12, 29, 19, 0))
        assertTrue(evening.mascotPhraseKey.startsWith("urgent_"))
        assertTrue(evening.mascotPhrase.isNotBlank())
        assertEquals(2, evening.dailyQuestsDone)
        assertEquals(3, evening.dailyQuestsTotal)

        // Next day 00:01: dailyQuestsDone rolls over to 0 while total stays 3.
        val nextDay = WidgetStateProjection.project(snapshot, localNow(2026, 12, 30, 0, 1))
        assertEquals(0, nextDay.dailyQuestsDone)
        assertEquals(3, nextDay.dailyQuestsTotal)
        assertTrue(nextDay.mascotPhrase.isNotBlank())

        // Legacy v2 snapshot without mascotPhrase still produces deterministic non-blank EN phrase.
        val legacyEn = WidgetStateProjection.project(
            WidgetStateV2(
                locale = "en",
                streakCount = 3,
                totalWorkoutsCompleted = 3,
                lastCompletionDate = "2026-12-29",
            ),
            localNow(2026, 12, 29, 12, 0),
        )
        assertTrue(legacyEn.mascotPhraseKey.startsWith("victory_"))
        assertTrue(legacyEn.mascotPhrase.isNotBlank())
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
    fun rotatesMascotPhraseAcrossMidnightWhenQuestDateIsNull() {
        val day1Morning = localNow(2026, 12, 29, 10, 0)
        val day1Afternoon = localNow(2026, 12, 29, 15, 0)
        val day2Midnight = localNow(2026, 12, 30, 0, 1)

        val day1Epoch = EpochDay.fromCivil(2026, 12, 29)
        val day2Epoch = EpochDay.fromCivil(2026, 12, 30)
        val (day1Key, day1Text) = WidgetMascotPhraseTable.select(
            pose = WidgetMascotPose.WELCOME,
            locale = "ru",
            epochDay = day1Epoch,
        )
        val (day2Key, day2Text) = WidgetMascotPhraseTable.select(
            pose = WidgetMascotPose.WELCOME,
            locale = "ru",
            epochDay = day2Epoch,
        )
        assertNotEquals(day1Key, day2Key)

        val snapshot = WidgetStateV2(
            locale = "ru",
            streakCount = 0,
            totalWorkoutsCompleted = 0,
            dailyQuestsDone = 0,
            dailyQuestsTotal = 0,
            questDate = null,
            mascotPhraseKey = day1Key,
            mascotPhrase = day1Text,
            updatedAtMs = day1Morning.nowEpochMs,
        )

        // Same day with questDate == null: keeps cached phrase.
        val sameDay = WidgetStateProjection.project(snapshot, day1Afternoon)
        assertEquals(day1Key, sameDay.mascotPhraseKey)
        assertEquals(day1Text, sameDay.mascotPhrase)

        // After midnight with questDate == null: updatedAtMs triggers day rollover rotation.
        val nextDay = WidgetStateProjection.project(snapshot, day2Midnight)
        assertEquals(day2Key, nextDay.mascotPhraseKey)
        assertEquals(day2Text, nextDay.mascotPhrase)
    }

    @Test
    fun freezePhrasesUseGlossaryApprovedTermsWithoutShield() {
        val forbidden = Regex("(?iu)(?<![\\p{L}])(shields?|щит[а-яё]*)")
        for (locale in listOf("ru", "en")) {
            for (day in 0L..7L) {
                val (_, text) = WidgetMascotPhraseTable.select(
                    pose = WidgetMascotPose.FREEZE,
                    locale = locale,
                    epochDay = day,
                )
                assertFalse(
                    "Forbidden freeze term in $locale: $text",
                    forbidden.containsMatchIn(text),
                )
            }
        }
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
