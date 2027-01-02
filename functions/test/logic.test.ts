import test from "node:test";
import assert from "node:assert/strict";
import {
  buildRuStoreVerificationUrl,
  calendarDayDiff,
  computeLeagueTransitions,
  computeWorkoutUpdate,
  isValidRevenueCatUid,
  localDateKeyWithOffset,
  MAX_XP_PER_DAY,
  resolveEffectiveTzOffset,
  resolveRepairStreak,
  resolveRevenueCatProChange,
  rollServerChestRarity,
  SHOP_PRICES,
  TIMED_CHEST_BOOST_MINUTES,
  WAGER_COST,
  WAGER_DAILY_TARGET_DAYS,
  WAGER_REWARD,
  WAGER_WEEKLY_TARGET_WEEKS,
  claimTimedChestBoost,
  evaluateStartWager,
  resolveTimedChestWindow,
  ACHIEVEMENT_TIER_REWARDS,
  ACHIEVEMENT_TRACKS,
  buildCourseChestId,
  COURSE_CHEST_INTERVAL,
  COURSE_CHEST_LESSONS,
  COURSE_CHEST_REWARDS,
  courseChestRewardForMilestone,
  evaluateStreakSocietyStatus,
  MONTHLY_CHALLENGE_REWARD_CRYSTALS,
  MONTHLY_CHALLENGE_TARGET_QUESTS,
  STREAK_SOCIETY_COSMETIC_ICON_ID,
  STREAK_SOCIETY_DAILY_THRESHOLD,
  STREAK_SOCIETY_FRAME_ID,
  STREAK_SOCIETY_ICON_SKIN_ID,
  STREAK_SOCIETY_REWARD_IDS,
  STREAK_SOCIETY_WEEKLY_THRESHOLD,
  validateAchievementTierClaim,
  validateCourseChestClaim,
  validateGoalClaim,
  validateMonthlyChallengeClaim,
  validateQuestClaim,
  verifyWebhookBearer,
} from "../src/logic";

test("verifyWebhookBearer is fail-closed when secret is missing", () => {
  assert.deepEqual(verifyWebhookBearer("Bearer anything", undefined), {
    ok: false,
    status: 500,
  });
  assert.deepEqual(verifyWebhookBearer("Bearer anything", "   "), {
    ok: false,
    status: 500,
  });
});

test("verifyWebhookBearer validates exact Bearer token", () => {
  assert.deepEqual(verifyWebhookBearer("Bearer wrong", "topsecret"), {
    ok: false,
    status: 401,
  });
  assert.deepEqual(verifyWebhookBearer(undefined, "topsecret"), {
    ok: false,
    status: 401,
  });
  assert.deepEqual(verifyWebhookBearer("Bearer topsecret", "topsecret"), {
    ok: true,
    status: 200,
  });
});

test("resolveRevenueCatProChange respects pro entitlement and keeps access until expiration", () => {
  assert.equal(
    resolveRevenueCatProChange({ type: "INITIAL_PURCHASE", entitlement_ids: ["pro"] }),
    true
  );
  assert.equal(
    resolveRevenueCatProChange({ type: "INITIAL_PURCHASE", entitlement_ids: ["other"] }),
    null
  );
  assert.equal(
    resolveRevenueCatProChange({ type: "CANCELLATION", entitlement_ids: ["pro"] }),
    null
  );
  assert.equal(
    resolveRevenueCatProChange({ type: "EXPIRATION", entitlement_ids: ["pro"] }),
    false
  );
  assert.equal(
    resolveRevenueCatProChange({ type: "REFUND", entitlement_id: "pro" }),
    false
  );
});

test("localDateKeyWithOffset handles UTC+3 midnight boundaries accurately", () => {
  // 2026-12-10 21:30 UTC == 2026-12-11 00:30 MSK (+180)
  const dateUtc = new Date("2026-12-10T21:30:00.000Z");
  assert.equal(localDateKeyWithOffset(dateUtc, 0), "2026-12-10");
  assert.equal(localDateKeyWithOffset(dateUtc, 180), "2026-12-11");
  assert.equal(calendarDayDiff("2026-12-10", "2026-12-11"), 1);
  assert.equal(calendarDayDiff("2026-12-10", "2026-12-13"), 3);
});

test("computeWorkoutUpdate enforces daily XP cap, freezes, and streak loss", () => {
  // Same-day repeat keeps streak invariant
  const resSameDay = computeWorkoutUpdate({
    now: new Date("2026-12-11T10:00:00.000Z"),
    rawSeconds: 600,
    tzOffsetMinutes: 180,
    prevXp: 100,
    prevWeeklyXp: 100,
    savedWeekIso: "2026-12-07T00:00:00.000Z",
    prevStreak: 5,
    prevMaxStreak: 5,
    prevFreezes: 1,
    prevLostStreak: 0,
    prevStreakLostAt: null,
    prevHasBoost: false,
    prevLastCompletionDate: "2026-12-11T05:00:00.000Z",
    dailyXpDate: "2026-12-11",
    dailyXpEarned: MAX_XP_PER_DAY - 20,
    isWeeklyMode: false,
    weeklyTarget: 4,
    savedWeekKey: "2026-12-07",
    prevWeekCount: 1,
  });
  assert.equal(resSameDay.earnedXp, 20);
  assert.equal(resSameDay.streakCount, 5);

  // Missed 1 day with 1 freeze consumes freeze and increments streak
  const resFreeze = computeWorkoutUpdate({
    now: new Date("2026-12-12T10:00:00.000Z"),
    rawSeconds: 120,
    tzOffsetMinutes: 0,
    prevXp: 100,
    prevWeeklyXp: 100,
    savedWeekIso: "2026-12-07T00:00:00.000Z",
    prevStreak: 5,
    prevMaxStreak: 5,
    prevFreezes: 1,
    prevLostStreak: 0,
    prevStreakLostAt: null,
    prevHasBoost: true,
    prevLastCompletionDate: "2026-12-10T10:00:00.000Z",
    dailyXpDate: "2026-12-10",
    dailyXpEarned: 50,
    isWeeklyMode: false,
    weeklyTarget: 4,
    savedWeekKey: "2026-12-07",
    prevWeekCount: 1,
  });
  assert.equal(resFreeze.earnedXp, 60); // (10 + 2*10) * 2
  assert.equal(resFreeze.streakCount, 6);
  assert.equal(resFreeze.streakFreezes, 0);

  // Missed 2 days with 0 freezes resets streak and records lostStreakCount
  const resLost = computeWorkoutUpdate({
    now: new Date("2026-12-13T10:00:00.000Z"),
    rawSeconds: 120,
    tzOffsetMinutes: 0,
    prevXp: 100,
    prevWeeklyXp: 100,
    savedWeekIso: "2026-12-07T00:00:00.000Z",
    prevStreak: 12,
    prevMaxStreak: 12,
    prevFreezes: 0,
    prevLostStreak: 0,
    prevStreakLostAt: null,
    prevHasBoost: false,
    prevLastCompletionDate: "2026-12-10T10:00:00.000Z",
    dailyXpDate: "2026-12-10",
    dailyXpEarned: 50,
    isWeeklyMode: false,
    weeklyTarget: 4,
    savedWeekKey: "2026-12-07",
    prevWeekCount: 1,
  });
  assert.equal(resLost.streakCount, 1);
  assert.equal(resLost.lostStreakCount, 12);
  assert.equal(resLost.streakLostAt, "2026-12-13T10:00:00.000Z");
});

test("resolveRepairStreak blocks forged streaks and expired 48h windows", () => {
  const now = new Date("2026-12-15T12:00:00.000Z");

  const noServerLost = resolveRepairStreak({
    serverLostStreak: 0,
    streakLostAtIso: "2026-12-15T10:00:00.000Z",
    now,
    crystals: 500,
    currentStreak: 1,
    maxStreak: 20,
  });
  assert.equal(noServerLost.ok, false);

  const expired = resolveRepairStreak({
    serverLostStreak: 15,
    streakLostAtIso: "2026-12-12T10:00:00.000Z",
    now,
    crystals: 500,
    currentStreak: 1,
    maxStreak: 15,
  });
  assert.equal(expired.ok, false);

  const valid = resolveRepairStreak({
    serverLostStreak: 15,
    streakLostAtIso: "2026-12-14T15:00:00.000Z",
    now,
    crystals: 650,
    currentStreak: 1,
    maxStreak: 15,
  });
  assert.deepEqual(valid, {
    ok: true,
    restoredStreak: 15,
    newCrystals: 150,
    newMaxStreak: 15,
  });
});

test("validateQuestClaim & validateGoalClaim reject unachieved claims", () => {
  const questDenied = validateQuestClaim({
    questId: "q1",
    rarity: "legendary",
    claimedIdsToday: [],
    dailyWorkoutsCount: 0,
    rngValue: 0.5,
  });
  assert.equal(questDenied.ok, false);

  const questOk = validateQuestClaim({
    questId: "q1",
    rarity: "epic",
    claimedIdsToday: [],
    dailyWorkoutsCount: 1,
    rngValue: 0.5,
  });
  assert.equal(questOk.ok, true);

  const goalDenied = validateGoalClaim({
    kind: "weekly",
    rawKey: "2026-W50",
    milestoneDays: 0,
    claimedKeys: [],
    streakCount: 1,
    weeklyWorkoutsCount: 2,
    weeklyTarget: 4,
    monthlyWorkoutsCount: 2,
    monthlyTarget: 16,
  });
  assert.equal(goalDenied.ok, false);
});

test("computeLeagueTransitions promotes top-5 and demotes bottom-5 cleanly", () => {
  const members = Array.from({ length: 12 }, (_, idx) => ({
    uid: `u${idx + 1}`,
    weeklyXp: idx === 11 ? 0 : 1200 - idx * 50,
  }));

  const transitions = computeLeagueTransitions(1, members); // silver
  assert.equal(transitions[0].outcome, "promoted");
  assert.equal(transitions[0].newDivision, "gold");
  assert.equal(transitions[0].rewardCrystals, 100);
  assert.equal(transitions[1].rewardCrystals, 60);
  assert.equal(transitions[2].rewardCrystals, 30);
  assert.equal(transitions[4].outcome, "promoted");
  assert.equal(transitions[5].outcome, "stayed");
  assert.equal(transitions[7].outcome, "demoted");
  assert.equal(transitions[7].newDivision, "bronze");
});

test("computeWorkoutUpdate preserves hasXpBoost when daily cap yields 0 XP", () => {
  const capped = computeWorkoutUpdate({
    now: new Date("2026-12-11T10:00:00.000Z"),
    rawSeconds: 600,
    tzOffsetMinutes: 0,
    prevXp: 500,
    prevWeeklyXp: 100,
    savedWeekIso: "2026-12-07T00:00:00.000Z",
    prevStreak: 3,
    prevMaxStreak: 3,
    prevFreezes: 1,
    prevLostStreak: 0,
    prevStreakLostAt: null,
    prevHasBoost: true,
    prevLastCompletionDate: "2026-12-10T10:00:00.000Z",
    dailyXpDate: "2026-12-11",
    dailyXpEarned: MAX_XP_PER_DAY,
    isWeeklyMode: false,
    weeklyTarget: 4,
    savedWeekKey: "2026-12-07",
    prevWeekCount: 1,
  });
  assert.equal(capped.earnedXp, 0);
  assert.equal(capped.boostApplied, false);
  assert.equal(capped.nextHasBoost, true);
});

test("validateQuestClaim ignores forged legendary rarity and rolls server-side", () => {
  const res = validateQuestClaim({
    questId: "q1",
    rarity: "legendary",
    claimedIdsToday: [],
    dailyWorkoutsCount: 1,
    rngValue: 0.1,
    rarityRng: 0.1,
  });
  assert.equal(res.ok, true);
  if (res.ok) {
    assert.equal(res.rolledRarity, "common");
    assert.equal(res.xpReward, 50);
  }
  assert.equal(rollServerChestRarity(0.98), "legendary");
});

test("validateGoalClaim enforces exact week/month keys and daily milestone keys", () => {
  const wrongWeek = validateGoalClaim({
    kind: "weekly",
    rawKey: "2026-01-01",
    milestoneDays: 0,
    claimedKeys: [],
    streakCount: 10,
    weeklyWorkoutsCount: 5,
    weeklyTarget: 4,
    monthlyWorkoutsCount: 20,
    monthlyTarget: 16,
    expectedWeekKey: "2026-12-14",
  });
  assert.equal(wrongWeek.ok, false);

  const wrongDailyKey = validateGoalClaim({
    kind: "daily_milestone",
    rawKey: "daily_7_forged",
    milestoneDays: 7,
    claimedKeys: [],
    streakCount: 10,
    weeklyWorkoutsCount: 0,
    weeklyTarget: 4,
    monthlyWorkoutsCount: 0,
    monthlyTarget: 16,
  });
  assert.equal(wrongDailyKey.ok, false);

  const validDaily = validateGoalClaim({
    kind: "daily_milestone",
    rawKey: "daily_7",
    milestoneDays: 7,
    claimedKeys: [],
    streakCount: 7,
    weeklyWorkoutsCount: 0,
    weeklyTarget: 4,
    monthlyWorkoutsCount: 0,
    monthlyTarget: 16,
    claimedDailyMilestones: [],
  });
  assert.equal(validDaily.ok, true);

  const dupDaily = validateGoalClaim({
    kind: "daily_milestone",
    rawKey: "daily_7",
    milestoneDays: 7,
    claimedKeys: [],
    streakCount: 7,
    weeklyWorkoutsCount: 0,
    weeklyTarget: 4,
    monthlyWorkoutsCount: 0,
    monthlyTarget: 16,
    claimedDailyMilestones: ["daily_7"],
  });
  assert.equal(dupDaily.ok, false);
});

test("resolveEffectiveTzOffset blocks >60m jumps within 24h and isValidRevenueCatUid rejects anon", () => {
  const now = new Date("2026-12-15T12:00:00.000Z");
  const blocked = resolveEffectiveTzOffset({
    requestedOffset: -480,
    savedOffset: 180,
    lastChangeAtIso: "2026-12-15T06:00:00.000Z",
    now,
  });
  assert.equal(blocked.tzOffsetMinutes, 180);
  assert.equal(blocked.changed, false);

  const allowedAfter24h = resolveEffectiveTzOffset({
    requestedOffset: -480,
    savedOffset: 180,
    lastChangeAtIso: "2026-12-14T10:00:00.000Z",
    now,
  });
  assert.equal(allowedAfter24h.tzOffsetMinutes, -480);
  assert.equal(allowedAfter24h.changed, true);

  assert.equal(isValidRevenueCatUid("$RCAnonymousID:abc"), false);
  assert.equal(isValidRevenueCatUid("bad/uid"), false);
  assert.equal(isValidRevenueCatUid("firebase_uid_123"), true);
});

test("buildRuStoreVerificationUrl uses public-api-m.rustore.ru host for v4 and lifetime", () => {
  assert.equal(
    buildRuStoreVerificationUrl(
      "com.fitstreak.app",
      "fitstreak_pro_yearly",
      "tok/123"
    ),
    "https://public-api-m.rustore.ru/public/v4/subscription/com.fitstreak.app/fitstreak_pro_yearly/tok%2F123"
  );
  assert.equal(
    buildRuStoreVerificationUrl(
      "com.fitstreak.app",
      "fitstreak_pro_lifetime",
      "life tok"
    ),
    "https://public-api-m.rustore.ru/public/payment/app/com.fitstreak.app/product/fitstreak_pro_lifetime/purchase/life%20tok"
  );
});

test("SHOP_PRICES includes permanent crystal cosmetics matching ADR 0006 & ADR 0013 Wave 1", () => {
  assert.equal(SHOP_PRICES.freeze, 250);
  assert.equal(SHOP_PRICES.xp_boost, 150);
  // v2.0 preserved IDs/prices
  assert.equal(SHOP_PRICES.frame_ember, 600);
  assert.equal(SHOP_PRICES.frame_aurora, 1200);
  assert.equal(SHOP_PRICES.badge_iron_will, 1800);
  // Wave 1 frames
  assert.equal(SHOP_PRICES.frame_cobalt, 500);
  assert.equal(SHOP_PRICES.frame_solar_flare, 2200);
  // Wave 1 titles
  assert.equal(SHOP_PRICES.badge_first_spark, 150);
  assert.equal(SHOP_PRICES.badge_momentum, 300);
  assert.equal(SHOP_PRICES.badge_legend, 2400);
  // Wave 1 accent themes (free coral and Pro gold_champion are NOT purchasable)
  assert.equal(SHOP_PRICES.coral, undefined);
  assert.equal(SHOP_PRICES.gold_champion, undefined);
  assert.equal(SHOP_PRICES.emerald, 500);
  assert.equal(SHOP_PRICES.neon_indigo, 650);
  assert.equal(SHOP_PRICES.ultraviolet, 750);
  assert.equal(SHOP_PRICES.arctic_ice, 850);
  // Wave 1 profile backgrounds (150-350)
  assert.equal(SHOP_PRICES.profile_bg_graphite, 200);
  assert.equal(SHOP_PRICES.profile_bg_ember, 280);
  assert.equal(SHOP_PRICES.profile_bg_ocean, 350);
  // Wave 1 victory backgrounds (500-1000)
  assert.equal(SHOP_PRICES.victory_bg_neon_grid, 550);
  assert.equal(SHOP_PRICES.victory_bg_aurora_veil, 800);
  assert.equal(SHOP_PRICES.victory_bg_gold_horizon, 950);
  // Wave 2 purchasable icon skins (800-1200)
  assert.equal(SHOP_PRICES.skin_emerald_pulse, 850);
  assert.equal(SHOP_PRICES.skin_arctic_ice, 950);
  assert.equal(SHOP_PRICES.skin_neon_indigo, 1150);
  // Wave 2 mascot looks (1000-2000)
  assert.equal(SHOP_PRICES.mascot_fire_warrior, 1200);
  assert.equal(SHOP_PRICES.mascot_arctic_athlete, 1500);
  assert.equal(SHOP_PRICES.mascot_neon_sprinter, 1800);
});

test("ACHIEVEMENT_TRACKS & validateAchievementTierClaim enforce 7x5 tiers and 10/20/35/50/80 once-only rewards", () => {
  assert.deepEqual([...ACHIEVEMENT_TIER_REWARDS], [10, 20, 35, 50, 80]);
  assert.deepEqual(Object.keys(ACHIEVEMENT_TRACKS), [
    "streak",
    "total_xp",
    "workouts",
    "quests",
    "league",
    "time_of_day",
    "lessons",
  ]);
  assert.deepEqual([...ACHIEVEMENT_TRACKS.streak], [3, 7, 14, 30, 60]);
  assert.deepEqual([...ACHIEVEMENT_TRACKS.total_xp], [500, 2000, 5000, 15000, 30000]);
  assert.deepEqual([...ACHIEVEMENT_TRACKS.workouts], [1, 10, 25, 50, 100]);
  assert.deepEqual([...ACHIEVEMENT_TRACKS.quests], [3, 15, 35, 75, 150]);
  assert.deepEqual([...ACHIEVEMENT_TRACKS.league], [1, 2, 3, 4, 5]);
  assert.deepEqual([...ACHIEVEMENT_TRACKS.time_of_day], [3, 10, 25, 50, 100]);
  assert.deepEqual([...ACHIEVEMENT_TRACKS.lessons], [1, 5, 15, 30, 60]);

  const ok1 = validateAchievementTierClaim({
    trackId: "streak",
    tier: 1,
    progressValue: 7,
    claimedAchievementTiers: {},
  });
  assert.deepEqual(ok1, {
    ok: true,
    trackId: "streak",
    tier: 1,
    rewardCrystals: 10,
  });

  const dup1 = validateAchievementTierClaim({
    trackId: "streak",
    tier: 1,
    progressValue: 7,
    claimedAchievementTiers: { streak: 1 },
  });
  assert.equal(dup1.ok, false);
  if (!dup1.ok) assert.equal(dup1.code, "already-exists");

  const skipTier = validateAchievementTierClaim({
    trackId: "streak",
    tier: 3,
    progressValue: 30,
    claimedAchievementTiers: { streak: 1 },
  });
  assert.equal(skipTier.ok, false);
  if (!skipTier.ok) assert.equal(skipTier.code, "failed-precondition");

  const notReached = validateAchievementTierClaim({
    trackId: "streak",
    tier: 2,
    progressValue: 5,
    claimedAchievementTiers: { streak: 1 },
  });
  assert.equal(notReached.ok, false);
  if (!notReached.ok) assert.equal(notReached.code, "failed-precondition");

  const unknown = validateAchievementTierClaim({
    trackId: "unknown_track",
    tier: 1,
    progressValue: 100,
    claimedAchievementTiers: {},
  });
  assert.equal(unknown.ok, false);
  if (!unknown.ok) assert.equal(unknown.code, "invalid-argument");
});

test("COURSE_CHEST_LESSONS & validateCourseChestClaim enforce deterministic 5-lesson milestones and 15/20/25 once-only rewards", () => {
  assert.equal(COURSE_CHEST_INTERVAL, 5);
  assert.deepEqual([...COURSE_CHEST_REWARDS], [15, 20, 25]);
  assert.equal(buildCourseChestId("starter_habit", 1), "course_starter_habit_chest_1");
  assert.equal(courseChestRewardForMilestone(1), 15);
  assert.equal(courseChestRewardForMilestone(2), 20);
  assert.equal(courseChestRewardForMilestone(3), 25);
  assert.equal(courseChestRewardForMilestone(4), 15);

  assert.deepEqual([...COURSE_CHEST_LESSONS.starter_habit], [
    "starter_d5",
    "starter_d10",
  ]);
  assert.deepEqual([...COURSE_CHEST_LESSONS.personal_back_base], [
    "pback_w1_d5",
    "pback_w2_d4",
    "pback_w3_d3",
    "pback_w4_d2",
  ]);
  assert.equal(COURSE_CHEST_LESSONS.get_in_shape.length, 12);

  const ok = validateCourseChestClaim({
    courseId: "personal_back_base",
    milestoneIndex: 2,
    completedLessonIds: ["pback_w2_d4"],
    claimedCourseChestIds: [],
  });
  assert.deepEqual(ok, {
    ok: true,
    chestId: "course_personal_back_base_chest_2",
    courseId: "personal_back_base",
    milestoneIndex: 2,
    requiredLessonId: "pback_w2_d4",
    rewardCrystals: 20,
  });

  const locked = validateCourseChestClaim({
    courseId: "starter_habit",
    milestoneIndex: 1,
    completedLessonIds: ["starter_d4"],
    claimedCourseChestIds: [],
  });
  assert.equal(locked.ok, false);
  if (!locked.ok) assert.equal(locked.code, "failed-precondition");

  const dup = validateCourseChestClaim({
    courseId: "starter_habit",
    milestoneIndex: 1,
    completedLessonIds: ["starter_d5"],
    claimedCourseChestIds: ["course_starter_habit_chest_1"],
  });
  assert.equal(dup.ok, false);
  if (!dup.ok) assert.equal(dup.code, "already-exists");

  const invalidCourse = validateCourseChestClaim({
    courseId: "unknown_course",
    milestoneIndex: 1,
    completedLessonIds: ["starter_d5"],
    claimedCourseChestIds: [],
  });
  assert.equal(invalidCourse.ok, false);
  if (!invalidCourse.ok) assert.equal(invalidCourse.code, "invalid-argument");

  const invalidMilestone = validateCourseChestClaim({
    courseId: "starter_habit",
    milestoneIndex: 3,
    completedLessonIds: ["starter_d5", "starter_d10"],
    claimedCourseChestIds: [],
  });
  assert.equal(invalidMilestone.ok, false);
  if (!invalidMilestone.ok) assert.equal(invalidMilestone.code, "invalid-argument");
});

test("Streak wager & timed chest constants and rules match client economy", () => {
  assert.equal(WAGER_COST, 100);
  assert.equal(WAGER_REWARD, 200);
  assert.equal(WAGER_DAILY_TARGET_DAYS, 7);
  assert.equal(WAGER_WEEKLY_TARGET_WEEKS, 2);
  assert.equal(TIMED_CHEST_BOOST_MINUTES, 15);

  const deniedSecond = evaluateStartWager({
    crystals: 500,
    hasActiveOrUnclaimedWager: true,
    mode: "daily",
  });
  assert.equal(deniedSecond.ok, false);

  const started = evaluateStartWager({
    crystals: 250,
    hasActiveOrUnclaimedWager: false,
    mode: "weekly",
  });
  assert.equal(started.ok, true);
  assert.equal(started.nextCrystals, 150);
  assert.equal(started.targetCount, 2);

  // Morning workout (08:30 local = 05:30 UTC at +180 offset) unlocks evening chest 18:00-23:59 same day
  const morningWin = resolveTimedChestWindow(
    new Date("2026-04-01T05:30:00.000Z"),
    180
  );
  assert.equal(morningWin?.kind, "night_owl");

  // Evening workout (20:00 local = 17:00 UTC at +180 offset) unlocks morning chest 06:00-12:00 next day
  const eveningWin = resolveTimedChestWindow(
    new Date("2026-04-01T17:00:00.000Z"),
    180
  );
  assert.equal(eveningWin?.kind, "early_bird");

  // Claiming inside window extends active boost by 15 min
  const boostRes = claimTimedChestBoost({
    now: new Date("2026-04-01T16:00:00.000Z"),
    availableFromIso: "2026-04-01T15:00:00.000Z",
    availableUntilIso: "2026-04-01T21:00:00.000Z",
    isClaimed: false,
    currentBoostExpiresAtIso: "2026-04-01T16:20:00.000Z",
  });
  assert.equal(boostRes.ok, true);
  assert.equal(boostRes.nextBoostExpiresAtIso, "2026-04-01T16:35:00.000Z");

  // Expired window fails safely
  const expiredRes = claimTimedChestBoost({
    now: new Date("2026-04-01T21:01:00.000Z"),
    availableFromIso: "2026-04-01T15:00:00.000Z",
    availableUntilIso: "2026-04-01T21:00:00.000Z",
    isClaimed: false,
    currentBoostExpiresAtIso: null,
  });
  assert.equal(expiredRes.ok, false);
});

test("Monthly Challenge & Streak Society constants, rewards, and server validators match client economy (#56)", () => {
  assert.equal(MONTHLY_CHALLENGE_TARGET_QUESTS, 20);
  assert.equal(MONTHLY_CHALLENGE_REWARD_CRYSTALS, 100);
  assert.equal(STREAK_SOCIETY_DAILY_THRESHOLD, 30);
  assert.equal(STREAK_SOCIETY_WEEKLY_THRESHOLD, 4);
  assert.equal(STREAK_SOCIETY_FRAME_ID, "frame_streak_society");
  assert.equal(STREAK_SOCIETY_ICON_SKIN_ID, "streak_society");
  assert.equal(STREAK_SOCIETY_COSMETIC_ICON_ID, "skin_streak_society");
  assert.deepEqual([...STREAK_SOCIETY_REWARD_IDS], [
    "frame_streak_society",
    "skin_streak_society",
  ]);
  // Reward-only Streak Society items must NOT be purchasable in SHOP_PRICES
  assert.equal(SHOP_PRICES[STREAK_SOCIETY_FRAME_ID], undefined);
  assert.equal(SHOP_PRICES[STREAK_SOCIETY_COSMETIC_ICON_ID], undefined);

  const okClaim = validateMonthlyChallengeClaim({
    monthKey: "2026-12",
    currentMonthKey: "2026-12",
    completedQuests: 20,
    isClaimed: false,
    unlockedMonthlyBadges: ["2026-11"],
  });
  assert.deepEqual(okClaim, {
    ok: true,
    monthKey: "2026-12",
    rewardCrystals: 100,
    unlockedBadgeMonthKey: "2026-12",
  });

  const dupClaim = validateMonthlyChallengeClaim({
    monthKey: "2026-12",
    currentMonthKey: "2026-12",
    completedQuests: 22,
    isClaimed: false,
    unlockedMonthlyBadges: ["2026-12"],
  });
  assert.equal(dupClaim.ok, false);
  if (!dupClaim.ok) assert.equal(dupClaim.code, "already-exists");

  const staleMonth = validateMonthlyChallengeClaim({
    monthKey: "2026-11",
    currentMonthKey: "2026-12",
    completedQuests: 20,
    isClaimed: false,
    unlockedMonthlyBadges: [],
  });
  assert.equal(staleMonth.ok, false);
  if (!staleMonth.ok) assert.equal(staleMonth.code, "failed-precondition");

  const notEnough = validateMonthlyChallengeClaim({
    monthKey: "2026-12",
    currentMonthKey: "2026-12",
    completedQuests: 19,
    isClaimed: false,
    unlockedMonthlyBadges: [],
  });
  assert.equal(notEnough.ok, false);
  if (!notEnough.ok) assert.equal(notEnough.code, "failed-precondition");

  const invalidKey = validateMonthlyChallengeClaim({
    monthKey: "2026-13",
    currentMonthKey: "2026-12",
    completedQuests: 20,
    isClaimed: false,
    unlockedMonthlyBadges: [],
  });
  assert.equal(invalidKey.ok, false);
  if (!invalidKey.ok) assert.equal(invalidKey.code, "invalid-argument");

  // Streak Society: daily 29 vs 30, weekly 3 vs 4, lost streak keeps rewards forever
  assert.deepEqual(
    evaluateStreakSocietyStatus({ streakCount: 29, mode: "daily", alreadyUnlocked: false }),
    { isActive: false, unlocked: false, rewardCosmeticIds: [], rewardIconSkinIds: [] }
  );
  assert.deepEqual(
    evaluateStreakSocietyStatus({ streakCount: 30, mode: "daily", alreadyUnlocked: false }),
    {
      isActive: true,
      unlocked: true,
      rewardCosmeticIds: ["frame_streak_society", "skin_streak_society"],
      rewardIconSkinIds: ["streak_society"],
    }
  );
  assert.deepEqual(
    evaluateStreakSocietyStatus({ streakCount: 3, mode: "weekly", alreadyUnlocked: false }),
    { isActive: false, unlocked: false, rewardCosmeticIds: [], rewardIconSkinIds: [] }
  );
  assert.deepEqual(
    evaluateStreakSocietyStatus({ streakCount: 4, mode: "weekly", alreadyUnlocked: false }),
    {
      isActive: true,
      unlocked: true,
      rewardCosmeticIds: ["frame_streak_society", "skin_streak_society"],
      rewardIconSkinIds: ["streak_society"],
    }
  );
  // Lost streak: flame extinguishes (isActive=false), rewards remain permanently (unlocked=true)
  assert.deepEqual(
    evaluateStreakSocietyStatus({ streakCount: 0, mode: "daily", alreadyUnlocked: true }),
    {
      isActive: false,
      unlocked: true,
      rewardCosmeticIds: ["frame_streak_society", "skin_streak_society"],
      rewardIconSkinIds: ["streak_society"],
    }
  );
});
