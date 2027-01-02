import * as crypto from "node:crypto";

export const MAX_WORKOUT_SECONDS = 3 * 60 * 60;
export const MAX_XP_PER_DAY = 3000;
export const STREAK_REPAIR_COST = 500;
export const STREAK_REPAIR_WINDOW_MS = 48 * 60 * 60 * 1000;
export const REWARDED_AD_CRYSTALS = 10;
export const MAX_REWARDED_ADS_PER_DAY = 2;
export const MAX_FREE_FREEZES = 2;
export const MAX_PRO_FREEZES = 4;
export const WAGER_COST = 100;
export const WAGER_REWARD = 200;
export const WAGER_DAILY_TARGET_DAYS = 7;
export const WAGER_WEEKLY_TARGET_WEEKS = 2;
export const TIMED_CHEST_BOOST_MINUTES = 15;
export const MORNING_WINDOW_START_HOUR = 6;
export const MORNING_WINDOW_END_HOUR = 12;
export const EVENING_WINDOW_START_HOUR = 18;
export const EVENING_WINDOW_END_HOUR = 24;
export const MONTHLY_CHALLENGE_TARGET_QUESTS = 20;
export const MONTHLY_CHALLENGE_REWARD_CRYSTALS = 100;
export const STREAK_SOCIETY_DAILY_THRESHOLD = 30;
export const STREAK_SOCIETY_WEEKLY_THRESHOLD = 4;
export const STREAK_SOCIETY_FRAME_ID = "frame_streak_society";
export const STREAK_SOCIETY_ICON_SKIN_ID = "streak_society";
export const STREAK_SOCIETY_COSMETIC_ICON_ID = "skin_streak_society";
export const STREAK_SOCIETY_REWARD_IDS = [
  STREAK_SOCIETY_FRAME_ID,
  STREAK_SOCIETY_COSMETIC_ICON_ID,
] as const;

export const SHOP_PRICES: Record<string, number> = {
  freeze: 250,
  xp_boost: 150,
  // v2.0 cosmetics (preserved verbatim)
  frame_ember: 600,
  frame_aurora: 1200,
  badge_iron_will: 1800,
  // Wave 1 frames
  frame_cobalt: 500,
  frame_solar_flare: 2200,
  // Wave 1 titles
  badge_first_spark: 150,
  badge_momentum: 300,
  badge_legend: 2400,
  // Wave 1 accent themes (450-900)
  emerald: 500,
  neon_indigo: 650,
  ultraviolet: 750,
  arctic_ice: 850,
  // Wave 1 profile backgrounds (150-350)
  profile_bg_graphite: 200,
  profile_bg_ember: 280,
  profile_bg_ocean: 350,
  // Wave 1 victory backgrounds (500-1000)
  victory_bg_neon_grid: 550,
  victory_bg_aurora_veil: 800,
  victory_bg_gold_horizon: 950,
  // Wave 2 purchasable icon skins (800-1200)
  skin_emerald_pulse: 850,
  skin_arctic_ice: 950,
  skin_neon_indigo: 1150,
  // Wave 2 mascot looks (1000-2000)
  mascot_fire_warrior: 1200,
  mascot_arctic_athlete: 1500,
  mascot_neon_sprinter: 1800,
};

export const ACHIEVEMENT_TIER_REWARDS = [10, 20, 35, 50, 80] as const;

export const ACHIEVEMENT_TRACKS = {
  streak: [3, 7, 14, 30, 60],
  total_xp: [500, 2000, 5000, 15000, 30000],
  workouts: [1, 10, 25, 50, 100],
  quests: [3, 15, 35, 75, 150],
  league: [1, 2, 3, 4, 5],
  time_of_day: [3, 10, 25, 50, 100],
  lessons: [1, 5, 15, 30, 60],
} as const;

export type AchievementTrackId = keyof typeof ACHIEVEMENT_TRACKS;

export const COURSE_CHEST_INTERVAL = 5;
export const COURSE_CHEST_REWARDS = [15, 20, 25] as const;

/**
 * Детерминированный каталог 5-х уроков каждого курса (синхронизирован с `courses_ru.json` / `courses_en.json`).
 */
export const COURSE_CHEST_LESSONS: Record<string, readonly string[]> = {
  starter_habit: ["starter_d5", "starter_d10"],
  personal_back_base: ["pback_w1_d5", "pback_w2_d4", "pback_w3_d3", "pback_w4_d2"],
  morning_charge: ["morning_d5", "morning_d10"],
  legs_glutes: ["legs_d5", "legs_d10"],
  upper_body: ["upper_d5", "upper_d10"],
  core_abs: ["core_d5", "core_d10"],
  healthy_back: ["back_d5", "back_d10"],
  quiet_cardio: ["cardio_d5", "cardio_d10"],
  calisthenics_pro: ["cali_d5", "cali_d10"],
  get_in_shape: [
    "shape_d5",
    "shape_d10",
    "shape_d15",
    "shape_d20",
    "shape_d25",
    "shape_d30",
    "shape_d35",
    "shape_d40",
    "shape_d45",
    "shape_d50",
    "shape_d55",
    "shape_d60",
  ],
};

export function buildCourseChestId(courseId: string, milestoneIndex: number): string {
  return `course_${courseId}_chest_${milestoneIndex}`;
}

export function courseChestRewardForMilestone(milestoneIndex: number): number {
  if (milestoneIndex < 1) return COURSE_CHEST_REWARDS[0];
  return COURSE_CHEST_REWARDS[(milestoneIndex - 1) % COURSE_CHEST_REWARDS.length];
}

export const DAILY_MILESTONES: Record<number, { xp: number; crystals: number }> = {
  3: { xp: 50, crystals: 10 },
  7: { xp: 100, crystals: 20 },
  14: { xp: 200, crystals: 50 },
  30: { xp: 500, crystals: 120 },
  60: { xp: 1000, crystals: 250 },
  100: { xp: 2000, crystals: 500 },
};

export const QUEST_REWARDS: Record<string, { xp: number; gemsMin: number; gemsMax: number }> = {
  common: { xp: 50, gemsMin: 5, gemsMax: 8 },
  rare: { xp: 75, gemsMin: 9, gemsMax: 12 },
  epic: { xp: 100, gemsMin: 14, gemsMax: 20 },
  legendary: { xp: 150, gemsMin: 25, gemsMax: 35 },
};

export const DIVISIONS = ["bronze", "silver", "gold", "sapphire", "diamond"] as const;
export const ROOM_SIZE = 30;
export const PROMOTE_COUNT = 5;
export const DEMOTE_COUNT = 5;
export const TOP_REWARDS = [100, 60, 30];

/**
 * Постоянно-временная проверка Bearer-токена вебхука (fail-closed при пустом секрете).
 */
export function verifyWebhookBearer(
  authHeader: string | undefined,
  expectedSecret: string | undefined
): { ok: boolean; status: 200 | 401 | 500 } {
  const secret = (expectedSecret ?? "").trim();
  if (!secret) {
    return { ok: false, status: 500 };
  }
  const actual = authHeader ?? "";
  const expected = `Bearer ${secret}`;
  const actualHash = crypto.createHash("sha256").update(actual).digest();
  const expectedHash = crypto.createHash("sha256").update(expected).digest();
  if (!crypto.timingSafeEqual(actualHash, expectedHash)) {
    return { ok: false, status: 401 };
  }
  return { ok: true, status: 200 };
}

const RC_ACTIVE_EVENTS = new Set([
  "INITIAL_PURCHASE",
  "RENEWAL",
  "UNCANCELLATION",
  "NON_RENEWING_PURCHASE",
  "PRODUCT_CHANGE",
]);
const RC_INACTIVE_EVENTS = new Set(["EXPIRATION", "REFUND"]);

export const ALLOWED_RUSTORE_PRODUCTS = new Set([
  "fitstreak_pro_monthly",
  "fitstreak_pro_yearly",
  "fitstreak_pro_lifetime",
]);

export function isValidRevenueCatUid(uid: string): boolean {
  const trimmed = uid.trim();
  if (!trimmed) return false;
  if (trimmed.startsWith("$RCAnonymousID:")) return false;
  if (trimmed.includes("/")) return false;
  return true;
}

export interface RevenueCatEventLike {
  id?: string;
  type?: string;
  app_user_id?: string;
  entitlement_ids?: string[];
  entitlement_id?: string;
  transferred_to?: string[];
  transferred_from?: string[];
  event_timestamp_ms?: number;
}

/**
 * Определяет изменение права `pro` по событию RevenueCat.
 * Возвращает `null`, если событие не меняет доступ (например, `CANCELLATION` до конца оплаченного периода).
 */
export function resolveRevenueCatProChange(
  event: RevenueCatEventLike | undefined
): boolean | null {
  if (!event || !event.type) return null;
  const entitlements = Array.isArray(event.entitlement_ids)
    ? event.entitlement_ids.map(String)
    : event.entitlement_id
      ? [String(event.entitlement_id)]
      : [];

  if (entitlements.length > 0 && !entitlements.includes("pro")) {
    return null;
  }

  if (RC_ACTIVE_EVENTS.has(event.type)) return true;
  if (RC_INACTIVE_EVENTS.has(event.type)) return false;
  return null;
}

export function clampTzOffsetMinutes(rawOffset: unknown): number {
  const num = Number(rawOffset ?? 0);
  if (!Number.isFinite(num)) return 0;
  return Math.max(-720, Math.min(840, Math.round(num)));
}

const TZ_CHANGE_COOLDOWN_MS = 24 * 60 * 60 * 1000;

/**
 * Защита от резкого сдвига часового пояса (>60 мин чаще раза в 24 ч) для фарма дневных наград и XP.
 */
export function resolveEffectiveTzOffset(params: {
  requestedOffset: unknown;
  savedOffset?: number | null;
  lastChangeAtIso?: string | null;
  now: Date;
}): { tzOffsetMinutes: number; changed: boolean } {
  const requested = clampTzOffsetMinutes(params.requestedOffset);
  const saved = params.savedOffset;
  if (typeof saved !== "number" || !Number.isFinite(saved)) {
    return { tzOffsetMinutes: requested, changed: true };
  }
  const diff = Math.abs(requested - saved);
  if (diff <= 60) {
    return { tzOffsetMinutes: requested, changed: requested !== saved };
  }
  const lastAt = params.lastChangeAtIso ? new Date(params.lastChangeAtIso) : null;
  if (
    lastAt &&
    !Number.isNaN(lastAt.getTime()) &&
    params.now.getTime() - lastAt.getTime() < TZ_CHANGE_COOLDOWN_MS
  ) {
    return { tzOffsetMinutes: saved, changed: false };
  }
  return { tzOffsetMinutes: requested, changed: true };
}

/**
 * Календарный ключ YYYY-MM-DD в локальном времени пользователя по смещению в минутах от UTC.
 */
export function localDateKeyWithOffset(now: Date, tzOffsetMinutes: number): string {
  const clamped = clampTzOffsetMinutes(tzOffsetMinutes);
  const shifted = new Date(now.getTime() + clamped * 60_000);
  const yyyy = shifted.getUTCFullYear();
  const mm = String(shifted.getUTCMonth() + 1).padStart(2, "0");
  const dd = String(shifted.getUTCDate()).padStart(2, "0");
  return `${yyyy}-${mm}-${dd}`;
}

export function parseDateKeyToUtcMidnightMs(key: string): number | null {
  const parts = key.split("-");
  if (parts.length !== 3) return null;
  const y = Number(parts[0]);
  const m = Number(parts[1]);
  const d = Number(parts[2]);
  if (!Number.isInteger(y) || !Number.isInteger(m) || !Number.isInteger(d)) {
    return null;
  }
  return Date.UTC(y, m - 1, d);
}

/**
 * Разница в календарных днях (toKey - fromKey), устойчивая к переходу летнего времени.
 */
export function calendarDayDiff(fromKey: string, toKey: string): number {
  const fromMs = parseDateKeyToUtcMidnightMs(fromKey);
  const toMs = parseDateKeyToUtcMidnightMs(toKey);
  if (fromMs === null || toMs === null) return 0;
  return Math.round((toMs - fromMs) / 86_400_000);
}

export function localWeekStartDate(now: Date, tzOffsetMinutes: number): Date {
  const clamped = clampTzOffsetMinutes(tzOffsetMinutes);
  const shifted = new Date(now.getTime() + clamped * 60_000);
  const day = shifted.getUTCDay();
  const diffToMonday = day === 0 ? 6 : day - 1;
  return new Date(
    Date.UTC(shifted.getUTCFullYear(), shifted.getUTCMonth(), shifted.getUTCDate() - diffToMonday)
  );
}

export function localWeekKey(now: Date, tzOffsetMinutes: number): string {
  const mon = localWeekStartDate(now, tzOffsetMinutes);
  const mm = String(mon.getUTCMonth() + 1).padStart(2, "0");
  const dd = String(mon.getUTCDate()).padStart(2, "0");
  return `${mon.getUTCFullYear()}-${mm}-${dd}`;
}

export function localMonthKey(now: Date, tzOffsetMinutes: number): string {
  const clamped = clampTzOffsetMinutes(tzOffsetMinutes);
  const shifted = new Date(now.getTime() + clamped * 60_000);
  const mm = String(shifted.getUTCMonth() + 1).padStart(2, "0");
  return `${shifted.getUTCFullYear()}-${mm}`;
}

export interface WorkoutUpdateInput {
  now: Date;
  rawSeconds: number;
  tzOffsetMinutes: number;
  prevXp: number;
  prevWeeklyXp: number;
  savedWeekIso: string;
  prevStreak: number;
  prevMaxStreak: number;
  prevFreezes: number;
  prevLostStreak: number;
  prevStreakLostAt: string | null;
  prevHasBoost: boolean;
  prevLastCompletionDate: string | null;
  dailyXpDate: string;
  dailyXpEarned: number;
  isWeeklyMode: boolean;
  weeklyTarget: number;
  savedWeekKey: string;
  prevWeekCount: number;
}

export interface WorkoutUpdateResult {
  seconds: number;
  earnedXp: number;
  xp: number;
  weeklyXp: number;
  weekStartIso: string;
  weekKey: string;
  nextWeekCount: number;
  streakCount: number;
  maxStreak: number;
  streakFreezes: number;
  lostStreakCount: number;
  streakLostAt: string | null;
  dailyXpDate: string;
  dailyXpEarned: number;
  boostApplied: boolean;
  nextHasBoost: boolean;
}

export function computeWorkoutUpdate(input: WorkoutUpdateInput): WorkoutUpdateResult {
  const seconds = Math.min(Math.floor(input.rawSeconds), MAX_WORKOUT_SECONDS);
  const todayKey = localDateKeyWithOffset(input.now, input.tzOffsetMinutes);
  const currentWeekStart = localWeekStartDate(input.now, input.tzOffsetMinutes);
  const currentWeekIso = currentWeekStart.toISOString();
  const currentWeekKey = localWeekKey(input.now, input.tzOffsetMinutes);

  const dailyXpSoFar = input.dailyXpDate === todayKey ? input.dailyXpEarned : 0;
  let earnedXp = 10 + Math.floor(seconds / 60) * 10;
  if (input.prevHasBoost) {
    earnedXp *= 2;
  }
  const allowedXp = Math.max(0, Math.min(earnedXp, MAX_XP_PER_DAY - dailyXpSoFar));

  const savedWeekDate = input.savedWeekIso ? new Date(input.savedWeekIso) : null;
  const sameWeekByIso =
    savedWeekDate !== null &&
    !Number.isNaN(savedWeekDate.getTime()) &&
    localWeekKey(savedWeekDate, input.tzOffsetMinutes) === currentWeekKey;
  const sameWeek = input.savedWeekKey === currentWeekKey || sameWeekByIso;
  const baseWeeklyXp = sameWeek ? input.prevWeeklyXp : 0;

  const normalizedWeeklyTarget = Math.min(Math.max(Math.floor(input.weeklyTarget || 4), 2), 7);
  const prevWeekCount = input.savedWeekKey === currentWeekKey ? input.prevWeekCount : 0;
  const nextWeekCount = prevWeekCount + 1;

  let newStreak = input.prevStreak;
  let newFreezes = input.prevFreezes;
  let lostStreakCount = input.prevLostStreak;
  let streakLostAt = input.prevStreakLostAt;

  if (input.isWeeklyMode) {
    if (prevWeekCount < normalizedWeeklyTarget && nextWeekCount >= normalizedWeeklyTarget) {
      newStreak = input.prevStreak + 1;
      lostStreakCount = 0;
      streakLostAt = null;
    }
  } else {
    const prevDate = input.prevLastCompletionDate
      ? new Date(input.prevLastCompletionDate)
      : null;
    if (!prevDate || Number.isNaN(prevDate.getTime())) {
      newStreak = Math.max(1, input.prevStreak + 1);
      lostStreakCount = 0;
      streakLostAt = null;
    } else {
      const prevKey = localDateKeyWithOffset(prevDate, input.tzOffsetMinutes);
      const diff = calendarDayDiff(prevKey, todayKey);
      if (diff <= 0) {
        newStreak = Math.max(input.prevStreak, 1);
      } else if (diff === 1) {
        newStreak = input.prevStreak + 1;
        lostStreakCount = 0;
        streakLostAt = null;
      } else {
        const missedDays = diff - 1;
        if (input.prevFreezes >= missedDays && input.prevStreak > 0) {
          newFreezes = input.prevFreezes - missedDays;
          newStreak = input.prevStreak + 1;
          lostStreakCount = 0;
          streakLostAt = null;
        } else {
          if (input.prevStreak > 0) {
            lostStreakCount = input.prevStreak;
            streakLostAt = input.now.toISOString();
          }
          newStreak = 1;
        }
      }
    }
  }

  const newMaxStreak = Math.max(input.prevMaxStreak, newStreak);
  const boostApplied = input.prevHasBoost && allowedXp > 0;
  const nextHasBoost = input.prevHasBoost && allowedXp === 0;
  return {
    seconds,
    earnedXp: allowedXp,
    xp: input.prevXp + allowedXp,
    weeklyXp: baseWeeklyXp + allowedXp,
    weekStartIso: currentWeekIso,
    weekKey: currentWeekKey,
    nextWeekCount,
    streakCount: newStreak,
    maxStreak: newMaxStreak,
    streakFreezes: newFreezes,
    lostStreakCount,
    streakLostAt,
    dailyXpDate: todayKey,
    dailyXpEarned: dailyXpSoFar + allowedXp,
    boostApplied,
    nextHasBoost,
  };
}

export function resolveRepairStreak(params: {
  serverLostStreak: number;
  streakLostAtIso: string | null;
  now: Date;
  crystals: number;
  currentStreak: number;
  maxStreak: number;
  repairCost?: number;
}):
  | { ok: true; restoredStreak: number; newCrystals: number; newMaxStreak: number }
  | { ok: false; code: "failed-precondition"; message: string } {
  const cost = params.repairCost ?? STREAK_REPAIR_COST;
  const restored = Math.floor(params.serverLostStreak);
  if (!Number.isFinite(restored) || restored <= 0) {
    return { ok: false, code: "failed-precondition", message: "Нет сгоревшего стрика." };
  }
  if (!params.streakLostAtIso) {
    return { ok: false, code: "failed-precondition", message: "Окно восстановления истекло." };
  }
  const lostAt = new Date(params.streakLostAtIso);
  if (
    Number.isNaN(lostAt.getTime()) ||
    params.now.getTime() - lostAt.getTime() > STREAK_REPAIR_WINDOW_MS
  ) {
    return {
      ok: false,
      code: "failed-precondition",
      message: "Восстановление возможно только в течение 48 часов.",
    };
  }
  if (params.crystals < cost) {
    return { ok: false, code: "failed-precondition", message: "Недостаточно кристаллов." };
  }
  const restoredStreak = Math.max(params.currentStreak, restored);
  return {
    ok: true,
    restoredStreak,
    newCrystals: params.crystals - cost,
    newMaxStreak: Math.max(params.maxStreak, restoredStreak),
  };
}

export type ChestRarity = "common" | "rare" | "epic" | "legendary";

export function rollServerChestRarity(rng: number): ChestRarity {
  const bounded = Math.min(0.999999, Math.max(0, rng));
  if (bounded < 0.65) return "common";
  if (bounded < 0.90) return "rare";
  if (bounded < 0.98) return "epic";
  return "legendary";
}

export function validateQuestClaim(params: {
  questId: string;
  rarity: string;
  claimedIdsToday: string[];
  dailyWorkoutsCount: number;
  rngValue: number;
  rarityRng?: number;
}):
  | { ok: true; rolledRarity: ChestRarity; gems: number; xpReward: number }
  | { ok: false; code: "already-exists" | "invalid-argument" | "failed-precondition"; message: string } {
  if (!params.questId.trim()) {
    return { ok: false, code: "invalid-argument", message: "Не указан questId." };
  }
  if (params.claimedIdsToday.includes(params.questId) || params.claimedIdsToday.length >= 3) {
    return { ok: false, code: "already-exists", message: "Награда за этот квест уже получена." };
  }
  if (params.dailyWorkoutsCount < 1) {
    return { ok: false, code: "failed-precondition", message: "Сначала завершите тренировку сегодня." };
  }
  // Редкость сундука определяется исключительно сервером (защита от подделки legendary с клиента).
  const rolledRarity = rollServerChestRarity(params.rarityRng ?? params.rngValue);
  const tier = QUEST_REWARDS[rolledRarity];
  const boundedRng = Math.min(0.999999, Math.max(0, params.rngValue));
  const gems = tier.gemsMin + Math.floor(boundedRng * (tier.gemsMax - tier.gemsMin + 1));
  return { ok: true, rolledRarity, gems, xpReward: tier.xp };
}

export function validateGoalClaim(params: {
  kind: string;
  rawKey: string;
  milestoneDays: number;
  claimedKeys: string[];
  streakCount: number;
  weeklyWorkoutsCount: number;
  weeklyTarget: number;
  monthlyWorkoutsCount: number;
  monthlyTarget: number;
  expectedWeekKey?: string;
  expectedMonthKey?: string;
  claimedDailyMilestones?: string[];
}):
  | { ok: true; claimToken: string; rewardXp: number; rewardCrystals: number }
  | {
      ok: false;
      code: "invalid-argument" | "already-exists" | "failed-precondition";
      message: string;
    } {
  const rawKey = params.rawKey.trim().slice(0, 40);
  if (!rawKey) {
    return { ok: false, code: "invalid-argument", message: "Не указан ключ награды." };
  }

  let rewardXp = 0;
  let rewardCrystals = 0;
  if (params.kind === "weekly") {
    if (params.expectedWeekKey && rawKey !== params.expectedWeekKey) {
      return { ok: false, code: "invalid-argument", message: "Некорректный ключ недели." };
    }
    if (params.weeklyWorkoutsCount < Math.max(1, params.weeklyTarget)) {
      return { ok: false, code: "failed-precondition", message: "Цель недели ещё не выполнена." };
    }
    rewardXp = 150;
    rewardCrystals = 25;
  } else if (params.kind === "monthly") {
    if (params.expectedMonthKey && rawKey !== params.expectedMonthKey) {
      return { ok: false, code: "invalid-argument", message: "Некорректный ключ месяца." };
    }
    if (params.monthlyWorkoutsCount < Math.max(1, params.monthlyTarget)) {
      return { ok: false, code: "failed-precondition", message: "Цель месяца ещё не выполнена." };
    }
    rewardXp = 500;
    rewardCrystals = 100;
  } else if (params.kind === "daily_milestone") {
    const m = DAILY_MILESTONES[params.milestoneDays];
    if (!m) {
      return { ok: false, code: "invalid-argument", message: "Неизвестная веха стрика." };
    }
    if (rawKey !== `daily_${params.milestoneDays}`) {
      return { ok: false, code: "invalid-argument", message: "Некорректный ключ вехи стрика." };
    }
    if (params.claimedDailyMilestones?.includes(rawKey)) {
      return { ok: false, code: "already-exists", message: "Награда за эту веху уже получена." };
    }
    if (params.streakCount < params.milestoneDays) {
      return { ok: false, code: "failed-precondition", message: "Веха стрика ещё не достигнута." };
    }
    rewardXp = m.xp;
    rewardCrystals = m.crystals;
  } else {
    return { ok: false, code: "invalid-argument", message: "Неизвестный тип цели." };
  }

  const claimToken = `${params.kind}:${rawKey}`;
  if (params.claimedKeys.includes(claimToken)) {
    return { ok: false, code: "already-exists", message: "Награда за эту цель уже получена." };
  }

  return { ok: true, claimToken, rewardXp, rewardCrystals };
}

export function validateAchievementTierClaim(params: {
  trackId: string;
  tier: number;
  progressValue: number;
  claimedAchievementTiers: Record<string, number>;
}):
  | { ok: true; trackId: AchievementTrackId; tier: number; rewardCrystals: number }
  | {
      ok: false;
      code: "invalid-argument" | "already-exists" | "failed-precondition";
      message: string;
    } {
  if (!Object.prototype.hasOwnProperty.call(ACHIEVEMENT_TRACKS, params.trackId)) {
    return { ok: false, code: "invalid-argument", message: "Неизвестная линейка достижений." };
  }
  const trackId = params.trackId as AchievementTrackId;
  const tier = Math.floor(params.tier);
  if (!Number.isFinite(params.tier) || tier !== params.tier || tier < 1 || tier > 5) {
    return { ok: false, code: "invalid-argument", message: "Некорректный уровень достижения." };
  }

  const maxClaimed = Math.max(
    0,
    Math.min(5, Math.floor(params.claimedAchievementTiers[trackId] ?? 0))
  );
  if (tier <= maxClaimed) {
    return { ok: false, code: "already-exists", message: "Награда за этот уровень уже получена." };
  }
  if (tier !== maxClaimed + 1) {
    return { ok: false, code: "failed-precondition", message: "Сначала заберите предыдущий уровень." };
  }

  const threshold = ACHIEVEMENT_TRACKS[trackId][tier - 1];
  if (params.progressValue < threshold) {
    return { ok: false, code: "failed-precondition", message: "Уровень достижения ещё не выполнен." };
  }

  return {
    ok: true,
    trackId,
    tier,
    rewardCrystals: ACHIEVEMENT_TIER_REWARDS[tier - 1],
  };
}

export function validateCourseChestClaim(params: {
  courseId: string;
  milestoneIndex: number;
  completedLessonIds: readonly string[];
  claimedCourseChestIds: readonly string[];
}):
  | {
      ok: true;
      chestId: string;
      courseId: string;
      milestoneIndex: number;
      requiredLessonId: string;
      rewardCrystals: number;
    }
  | {
      ok: false;
      code: "invalid-argument" | "already-exists" | "failed-precondition";
      message: string;
    } {
  if (!Object.prototype.hasOwnProperty.call(COURSE_CHEST_LESSONS, params.courseId)) {
    return { ok: false, code: "invalid-argument", message: "Неизвестный курс." };
  }
  const lessons = COURSE_CHEST_LESSONS[params.courseId];
  const milestoneIndex = Math.floor(params.milestoneIndex);
  if (
    !Number.isFinite(params.milestoneIndex) ||
    milestoneIndex !== params.milestoneIndex ||
    milestoneIndex < 1 ||
    milestoneIndex > lessons.length
  ) {
    return { ok: false, code: "invalid-argument", message: "Некорректный сундук курса." };
  }

  const chestId = buildCourseChestId(params.courseId, milestoneIndex);
  if (params.claimedCourseChestIds.includes(chestId)) {
    return { ok: false, code: "already-exists", message: "Сундук курса уже открыт." };
  }

  const requiredLessonId = lessons[milestoneIndex - 1];
  if (!params.completedLessonIds.includes(requiredLessonId)) {
    return {
      ok: false,
      code: "failed-precondition",
      message: "Сначала завершите соответствующий урок курса.",
    };
  }

  return {
    ok: true,
    chestId,
    courseId: params.courseId,
    milestoneIndex,
    requiredLessonId,
    rewardCrystals: courseChestRewardForMilestone(milestoneIndex),
  };
}

export interface LeagueMemberInput {
  uid: string;
  weeklyXp: number;
}

export interface LeagueMemberTransition {
  uid: string;
  rank: number;
  weeklyXp: number;
  previousDivision: string;
  newDivision: string;
  outcome: "promoted" | "demoted" | "stayed";
  rewardCrystals: number;
}

export function computeLeagueTransitions(
  divisionIndex: number,
  members: LeagueMemberInput[]
): LeagueMemberTransition[] {
  const division = DIVISIONS[divisionIndex];
  if (!division || members.length === 0) return [];
  const out: LeagueMemberTransition[] = [];

  for (let start = 0; start < members.length; start += ROOM_SIZE) {
    const room = members.slice(start, start + ROOM_SIZE);
    room.forEach((member, idx) => {
      let nextDivision: string = division;
      let outcome: "promoted" | "demoted" | "stayed" = "stayed";
      if (idx < PROMOTE_COUNT && member.weeklyXp > 0 && divisionIndex < DIVISIONS.length - 1) {
        nextDivision = DIVISIONS[divisionIndex + 1];
        outcome = "promoted";
      } else if (
        room.length >= 10 &&
        idx >= room.length - DEMOTE_COUNT &&
        divisionIndex > 0
      ) {
        nextDivision = DIVISIONS[divisionIndex - 1];
        outcome = "demoted";
      }
      const rewardCrystals =
        idx < TOP_REWARDS.length && member.weeklyXp > 0 ? TOP_REWARDS[idx] : 0;

      out.push({
        uid: member.uid,
        rank: idx + 1,
        weeklyXp: member.weeklyXp,
        previousDivision: division,
        newDivision: nextDivision,
        outcome,
        rewardCrystals,
      });
    });
  }

  return out;
}

export const RUSTORE_API_HOST = "public-api-m.rustore.ru";

export function buildRuStoreVerificationUrl(
  packageName: string,
  productId: string,
  purchaseToken: string
): string {
  const isLifetime = productId === "fitstreak_pro_lifetime";
  if (isLifetime) {
    return `https://${RUSTORE_API_HOST}/public/payment/app/${packageName}/product/${encodeURIComponent(productId)}/purchase/${encodeURIComponent(purchaseToken)}`;
  }
  return `https://${RUSTORE_API_HOST}/public/v4/subscription/${packageName}/${encodeURIComponent(productId)}/${encodeURIComponent(purchaseToken)}`;
}

export function evaluateStartWager(params: {
  crystals: number;
  hasActiveOrUnclaimedWager: boolean;
  mode: "daily" | "weekly";
}): { ok: boolean; nextCrystals: number; targetCount: number } {
  if (params.hasActiveOrUnclaimedWager || params.crystals < WAGER_COST) {
    return { ok: false, nextCrystals: params.crystals, targetCount: 0 };
  }
  const targetCount =
    params.mode === "weekly" ? WAGER_WEEKLY_TARGET_WEEKS : WAGER_DAILY_TARGET_DAYS;
  return {
    ok: true,
    nextCrystals: params.crystals - WAGER_COST,
    targetCount,
  };
}

export function resolveTimedChestWindow(
  now: Date,
  tzOffsetMinutes: number
): {
  kind: "early_bird" | "night_owl";
  availableFromIso: string;
  availableUntilIso: string;
} | null {
  const clamped = clampTzOffsetMinutes(tzOffsetMinutes);
  const shifted = new Date(now.getTime() + clamped * 60_000);
  const localHour = shifted.getUTCHours();

  if (localHour >= MORNING_WINDOW_START_HOUR && localHour < MORNING_WINDOW_END_HOUR) {
    const fromUtcMs =
      Date.UTC(
        shifted.getUTCFullYear(),
        shifted.getUTCMonth(),
        shifted.getUTCDate(),
        EVENING_WINDOW_START_HOUR
      ) -
      clamped * 60_000;
    const untilUtcMs =
      Date.UTC(
        shifted.getUTCFullYear(),
        shifted.getUTCMonth(),
        shifted.getUTCDate() + 1,
        0
      ) -
      clamped * 60_000;
    return {
      kind: "night_owl",
      availableFromIso: new Date(fromUtcMs).toISOString(),
      availableUntilIso: new Date(untilUtcMs).toISOString(),
    };
  }

  if (localHour >= EVENING_WINDOW_START_HOUR && localHour < EVENING_WINDOW_END_HOUR) {
    const fromUtcMs =
      Date.UTC(
        shifted.getUTCFullYear(),
        shifted.getUTCMonth(),
        shifted.getUTCDate() + 1,
        MORNING_WINDOW_START_HOUR
      ) -
      clamped * 60_000;
    const untilUtcMs =
      Date.UTC(
        shifted.getUTCFullYear(),
        shifted.getUTCMonth(),
        shifted.getUTCDate() + 1,
        MORNING_WINDOW_END_HOUR
      ) -
      clamped * 60_000;
    return {
      kind: "early_bird",
      availableFromIso: new Date(fromUtcMs).toISOString(),
      availableUntilIso: new Date(untilUtcMs).toISOString(),
    };
  }

  return null;
}

export function claimTimedChestBoost(params: {
  now: Date;
  availableFromIso: string;
  availableUntilIso: string;
  isClaimed: boolean;
  currentBoostExpiresAtIso: string | null;
}): { ok: boolean; nextBoostExpiresAtIso: string | null } {
  if (params.isClaimed) {
    return { ok: false, nextBoostExpiresAtIso: params.currentBoostExpiresAtIso };
  }
  const fromMs = Date.parse(params.availableFromIso);
  const untilMs = Date.parse(params.availableUntilIso);
  const nowMs = params.now.getTime();
  if (
    !Number.isFinite(fromMs) ||
    !Number.isFinite(untilMs) ||
    nowMs < fromMs ||
    nowMs >= untilMs
  ) {
    return { ok: false, nextBoostExpiresAtIso: params.currentBoostExpiresAtIso };
  }
  const currentExpiryMs = params.currentBoostExpiresAtIso
    ? Date.parse(params.currentBoostExpiresAtIso)
    : Number.NaN;
  const baseMs =
    Number.isFinite(currentExpiryMs) && currentExpiryMs > nowMs
      ? currentExpiryMs
      : nowMs;
  return {
    ok: true,
    nextBoostExpiresAtIso: new Date(
      baseMs + TIMED_CHEST_BOOST_MINUTES * 60_000
    ).toISOString(),
  };
}

const MONTH_KEY_PATTERN = /^\d{4}-(0[1-9]|1[0-2])$/;

/**
 * Validates a one-time Monthly Challenge claim (`20` daily quests in `YYYY-MM` ->
 * `+100` crystals + permanent collectible monthly badge).
 */
export function validateMonthlyChallengeClaim(params: {
  monthKey: string;
  currentMonthKey: string;
  completedQuests: number;
  isClaimed: boolean;
  unlockedMonthlyBadges: readonly string[];
}):
  | {
      ok: true;
      monthKey: string;
      rewardCrystals: number;
      unlockedBadgeMonthKey: string;
    }
  | {
      ok: false;
      code: "invalid-argument" | "already-exists" | "failed-precondition";
      message: string;
    } {
  if (!MONTH_KEY_PATTERN.test(params.monthKey)) {
    return {
      ok: false,
      code: "invalid-argument",
      message: "Некорректный формат месяца (YYYY-MM).",
    };
  }
  if (params.monthKey !== params.currentMonthKey) {
    return {
      ok: false,
      code: "failed-precondition",
      message: "Награду можно забрать только за текущий календарный месяц.",
    };
  }
  if (
    params.isClaimed ||
    params.unlockedMonthlyBadges.includes(params.monthKey)
  ) {
    return {
      ok: false,
      code: "already-exists",
      message: "Награда Месячного вызова за этот месяц уже получена.",
    };
  }
  if (
    !Number.isFinite(params.completedQuests) ||
    params.completedQuests < MONTHLY_CHALLENGE_TARGET_QUESTS
  ) {
    return {
      ok: false,
      code: "failed-precondition",
      message: "Цель Месячного вызова ещё не выполнена.",
    };
  }
  return {
    ok: true,
    monthKey: params.monthKey,
    rewardCrystals: MONTHLY_CHALLENGE_REWARD_CRYSTALS,
    unlockedBadgeMonthKey: params.monthKey,
  };
}

/**
 * Evaluates active Streak Society flame status and permanent cosmetic/icon unlocks.
 * Once unlocked, reward cosmetics remain forever even if the streak later resets.
 */
export function evaluateStreakSocietyStatus(params: {
  streakCount: number;
  mode: "daily" | "weekly";
  alreadyUnlocked: boolean;
}): {
  isActive: boolean;
  unlocked: boolean;
  rewardCosmeticIds: readonly string[];
  rewardIconSkinIds: readonly string[];
} {
  const threshold =
    params.mode === "weekly"
      ? STREAK_SOCIETY_WEEKLY_THRESHOLD
      : STREAK_SOCIETY_DAILY_THRESHOLD;
  const isActive =
    Number.isFinite(params.streakCount) && params.streakCount >= threshold;
  const unlocked = params.alreadyUnlocked || isActive;
  return {
    isActive,
    unlocked,
    rewardCosmeticIds: unlocked ? STREAK_SOCIETY_REWARD_IDS : [],
    rewardIconSkinIds: unlocked ? [STREAK_SOCIETY_ICON_SKIN_ID] : [],
  };
}
