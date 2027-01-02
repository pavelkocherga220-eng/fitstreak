import 'package:flutter/foundation.dart' show immutable;

import '../l10n/app_strings.dart';

/// Характер текстов локальных уведомлений от Маскота-компаньона.
enum NotificationTone {
  calm('calm'),
  energetic('energetic'),
  owl('owl');

  final String id;
  const NotificationTone(this.id);

  static NotificationTone fromId(String? id) {
    switch (id) {
      case 'calm':
        return NotificationTone.calm;
      case 'owl':
        return NotificationTone.owl;
      case 'energetic':
      default:
        return NotificationTone.energetic;
    }
  }

  String localizedLabel(AppStrings s) => s.isEn ? labelEn : labelRu;

  String get labelRu => switch (this) {
    NotificationTone.calm => 'Спокойный',
    NotificationTone.energetic => 'Бодрый',
    NotificationTone.owl => 'Режим Совы',
  };

  String get labelEn => switch (this) {
    NotificationTone.calm => 'Calm',
    NotificationTone.energetic => 'Energetic',
    NotificationTone.owl => 'Owl Mode',
  };

  String localizedDescription(AppStrings s) => s.isEn
      ? switch (this) {
          NotificationTone.calm => 'Gentle, steady reminders with zero pressure',
          NotificationTone.energetic => 'Upbeat athletic push to keep your fire going',
          NotificationTone.owl => 'Witty mascot nudges with playful attitude',
        }
      : switch (this) {
          NotificationTone.calm => 'Мягкие и спокойные напоминания без давления',
          NotificationTone.energetic => 'Спортивный заряд энергии для поддержания огня',
          NotificationTone.owl => 'Ироничные реплики маскота с характером',
        };
}

/// Сценарии локальных уведомлений для ротации фраз.
enum NotificationScenario {
  dailyReminder,
  chestReminder,
  streakRescue,
  streakRescueStart,
  streakRescueLate,
  leagueFinale,
  winBackDay3,
  winBackDay7,
  freezeTriggered,
  leaguePromotion,
  timedChestEarlyBird,
  timedChestNightOwl,
}

@immutable
class NotificationCopy {
  final String title;
  final String body;
  final String bigText;

  const NotificationCopy({
    required this.title,
    required this.body,
    String? bigText,
  }) : bigText = bigText ?? body;
}

int _utcDayEpoch(DateTime date) {
  final utc = DateTime.utc(date.year, date.month, date.day);
  return utc.difference(DateTime.utc(2026, 1, 1)).inDays;
}

/// Выбирает детерминированную фразу для [scenario], [tone] и календарного дня [day].
/// На соседних днях индекс сдвигается на 1, чтобы формулировки не повторялись подряд.
NotificationCopy pickNotificationCopy({
  required NotificationScenario scenario,
  required NotificationTone tone,
  required bool isEn,
  required DateTime day,
  int streakCount = 0,
  int xpToPromotion = 0,
  int? daySeed,
}) {
  final bank = notificationPhraseBank(
    scenario: scenario,
    tone: tone,
    isEn: isEn,
    streakCount: streakCount,
    xpToPromotion: xpToPromotion,
  );
  final seed = daySeed ?? _utcDayEpoch(day);
  final rawIdx = (seed + scenario.index * 2 + tone.index) % bank.length;
  final index = rawIdx < 0 ? rawIdx + bank.length : rawIdx;
  return bank[index];
}

/// Возвращает банк из 6 локализованных фраз для пары [scenario] × [tone].
List<NotificationCopy> notificationPhraseBank({
  required NotificationScenario scenario,
  required NotificationTone tone,
  required bool isEn,
  int streakCount = 0,
  int xpToPromotion = 0,
}) {
  final templates = _templatesFor(scenario: scenario, tone: tone, isEn: isEn);
  return templates
      .map(
        (pair) => NotificationCopy(
          title: _interpolate(pair.$1, streakCount, xpToPromotion),
          body: _interpolate(pair.$2, streakCount, xpToPromotion),
          bigText: _interpolate(pair.$3 ?? pair.$2, streakCount, xpToPromotion),
        ),
      )
      .toList(growable: false);
}

String _interpolate(String raw, int streakCount, int xpToPromotion) => raw
    .replaceAll('{streak}', '$streakCount')
    .replaceAll('{xp}', '$xpToPromotion');

typedef _PhraseTuple = (String title, String body, String? bigText);

List<_PhraseTuple> _templatesFor({
  required NotificationScenario scenario,
  required NotificationTone tone,
  required bool isEn,
}) {
  if (isEn) {
    return switch (scenario) {
      NotificationScenario.dailyReminder => switch (tone) {
        NotificationTone.calm => const [
          ('FitStreak', 'A calm 5-minute session is waiting when you are ready.', null),
          ('FitStreak', 'Your mat and daily routine are ready whenever you have a moment.', null),
          ('FitStreak', 'One steady workout today keeps your rhythm comfortable.', null),
          ('FitStreak', 'Take a quiet breath and move at your own pace today.', null),
          ('FitStreak', 'Your daily movement window is open — short and gentle works.', null),
          ('FitStreak', 'Keep your habit effortless with one mindful workout today.', null),
        ],
        NotificationTone.energetic => const [
          ('FitStreak', "Time to fire up today's workout — your streak is waiting!", null),
          ('FitStreak', 'Lace up and hit start! One crisp session locks in today.', null),
          ('FitStreak', 'Your Bear is warmed up and ready to move with you!', null),
          ('FitStreak', 'Keep the momentum rolling — claim today with a quick set!', null),
          ('FitStreak', 'Energy check: 5 focused minutes will feel amazing!', null),
          ('FitStreak', 'Tap in and stack another strong day onto your streak!', null),
        ],
        NotificationTone.owl => const [
          ('FitStreak', 'Your sneakers are staring at you. Just saying.', null),
          ('FitStreak', 'Today is not going to work out itself. Two minutes counts.', null),
          ('FitStreak', 'Friendly reminder from your Bear: gravity still works, let us move.', null),
          ('FitStreak', 'The couch is comfy, sure, but your streak has standards.', null),
          ('FitStreak', 'Skipping today? Bold strategy. Let us do a quick set instead.', null),
          ('FitStreak', 'Your Bear is tapping a paw on the clock. Ready when you are.', null),
        ],
      },
      NotificationScenario.chestReminder => switch (tone) {
        NotificationTone.calm => const [
          ('Unclaimed chest waiting', "Open today's quest chest to collect your crystals and XP.", null),
          ('Quest chest ready', 'Your daily quest reward is ready whenever you stop by.', null),
          ('Reward chest unlocked', 'Take a moment to open your earned quest chest.', null),
          ('Crystals ready to claim', 'Your completed quest left a reward chest waiting for you.', null),
          ('Daily chest available', 'Drop in and claim the crystals and XP from your chest.', null),
          ('Your chest is open', 'Quiet reminder: your quest chest reward has not been collected yet.', null),
        ],
        NotificationTone.energetic => const [
          ('Unclaimed chest waiting!', "Crack open today's quest chest for bonus crystals and XP!", null),
          ('Loot drop ready!', 'Your quest chest is packed with crystals — grab it now!', null),
          ('Chest unlocked!', 'Do not leave free XP and crystals sitting on the table!', null),
          ('Bonus chest waiting!', 'Tap in and collect the reward you crushed today!', null),
          ('Crystals on deck!', "Your daily quest chest is glowing — claim it before midnight!", null),
          ('Claim your chest!', 'Fast tap, instant crystals and XP — your chest is ready!', null),
        ],
        NotificationTone.owl => const [
          ('Unclaimed chest sitting there', 'You did the work and left the crystals behind? Open your chest.', null),
          ('Shiny chest ignored', 'Your Bear is guarding that quest chest, and honestly it wants to go home.', null),
          ('Free crystals, zero takers', 'Odd flex leaving an unlocked chest unopened. Go grab it.', null),
          ('Chest reminder', 'That quest chest will not open itself by telepathy. One tap.', null),
          ('Crystals in waiting', 'Your Bear counted the crystals twice. Come collect your chest.', null),
          ('Loot unattended', 'You earned the chest, now claim the spoils before day-end.', null),
        ],
      },
      NotificationScenario.streakRescue => switch (tone) {
        NotificationTone.calm => const [
          ('Protect your {streak}-day streak', 'A gentle 2-minute warmup is enough to keep your streak safe.', 'Your {streak}-day streak can still be saved calmly tonight. Just 2 minutes of easy movement keeps your chain intact.'),
          ('Keep your {streak}-day streak', 'Two unhurried minutes today will preserve your {streak}-day progress.', 'No need for a long session — a 2-minute warmup protects your {streak}-day streak cleanly.'),
          ('Your {streak}-day streak awaits', 'Finish a light 2-minute routine before midnight to stay on track.', 'Take two calm minutes before bed to close today and protect your {streak}-day streak.'),
          ('Save your {streak}-day rhythm', 'A quick 2-minute stretch counts toward your {streak}-day streak.', 'Even a quiet 2-minute session preserves your {streak}-day habit tonight.'),
          ('{streak}-day streak check-in', 'Spend 2 easy minutes moving today to carry your streak forward.', 'Tonight still has room for a short 2-minute session to keep your {streak}-day streak.'),
          ('Gentle nudge: {streak}-day streak', 'Two minutes of movement keeps your {streak}-day streak unbroken.', 'Open a 2-minute warmup when ready and safeguard your {streak}-day streak.'),
        ],
        NotificationTone.energetic => const [
          ('Save your {streak}-day streak!', 'Only a short window left today — do a quick 2-min warmup!', 'Your {streak}-day streak is about to break! Take just 2 minutes right now to protect your progress and close today.'),
          ('Rescue your {streak}-day streak!', 'Two explosive minutes keep your {streak}-day fire burning!', 'Do not let {streak} days slip away — tap 2-min Warmup and lock it in tonight!'),
          ('{streak}-day streak on the line!', 'One quick 2-min routine saves the whole chain!', 'Your Bear knows you have 2 minutes in the tank — keep your {streak}-day streak alive!'),
          ('Protect {streak} days right now!', 'Hit a 2-min warmup before midnight and keep climbing!', 'Every day counts! Two fast minutes keep your {streak}-day streak blazing.'),
          ('Keep {streak} days alive!', 'Fast 2-minute rescue warmup ready — let us go!', 'You built {streak} days of momentum. Lock in 2 minutes now and stay unstoppable!'),
          ('Do not drop {streak} days!', 'Tap 2-min Warmup and seal today in two minutes flat!', 'Your {streak}-day streak is one quick routine away from safe. Move now!'),
        ],
        NotificationTone.owl => const [
          ('{streak}-day streak looking nervous', 'Midnight is approaching and your Bear brought a 2-minute warmup.', 'Really going to risk a {streak}-day streak over 120 seconds? Tap 2-min Warmup.'),
          ('{streak} days at risk tonight', 'Two minutes. Less time than scrolling the feed.', 'Your {streak}-day streak is staring at the clock. Two quick minutes fixes everything.'),
          ('Save those {streak} days?', 'Your Bear refuses to watch a {streak}-day streak vanish without a fight.', 'Be honest: you have 2 minutes. Run the quick warmup and keep your {streak} days.'),
          ('{streak}-day streak alert', 'Plot twist: 2 minutes of movement saves {streak} days of work.', 'Your Bear already laid out the mat for your {streak}-day streak. Two minutes, go.'),
          ('Clock check: {streak}-day streak', 'Before midnight turns your streak into a memory — try 2 minutes.', 'One tiny 2-minute warmup stands between you and starting over from zero.'),
          ('{streak} days hanging on', 'Your Bear is side-eyeing the sofa. Two minutes saves the streak.', 'Protect your {streak}-day streak in two minutes before tonight wraps up.'),
        ],
      },
      NotificationScenario.streakRescueStart => switch (tone) {
        NotificationTone.calm => const [
          ('Start your streak today', 'Two quiet minutes tonight begin Day 1 at your own pace.', "Midnight isn't here yet — a gentle 2-minute warmup starts Day 1 cleanly."),
          ('Start your streak tonight', 'A simple 2-minute routine is enough to launch Day 1.', 'Take two calm minutes before bed and start your streak gently tonight.'),
          ('Start your streak with 2 min', 'No pressure: 2 minutes of light movement opens Day 1.', 'Pick any 2-minute quick routine and start your streak comfortably today.'),
          ('Start your streak gently', 'Two minutes today turns intention into Day 1.', 'Still time tonight for an easy 2-minute session to start your streak.'),
          ('Start your streak now', 'A calm 2-minute warmup locks in your very first day.', 'Whenever you are ready, 2 minutes will start your streak tonight.'),
          ('Start your streak cleanly', 'One short 2-minute routine sets Day 1 in motion.', 'End today on a positive note with a 2-minute warmup to start your streak.'),
        ],
        NotificationTone.energetic => const [
          ('Start your streak today!', 'Just 2 minutes to kick off Day 1 — you still have time!', "Midnight isn't here yet! Pick a 2-minute warmup and lock in Day 1 of your streak tonight."),
          ('Start your streak right now!', 'Two minutes is all it takes to light Day 1!', 'Fire up a quick 2-min warmup tonight and launch your new streak!'),
          ('Start your streak tonight!', 'Turn tonight into Day 1 with one 2-minute burst!', 'No waiting for tomorrow — start your streak in 2 minutes right now!'),
          ('Start your streak strong!', 'One 2-min warmup tonight sparks your winning chain!', 'Your Bear is ready to celebrate Day 1. Tap 2-min Warmup and go!'),
          ('Start your streak before midnight!', 'Lock in Day 1 in just 120 seconds!', 'Get that first flame glowing tonight with a fast 2-minute routine!'),
          ('Start your streak in 2 min!', 'Day 1 starts the second you tap 2-min Warmup!', 'Do not wait for Monday — ignite Day 1 tonight in two short minutes!'),
        ],
        NotificationTone.owl => const [
          ('Start your streak tonight?', 'Tomorrow-you will thank today-you for 2 minutes of effort.', 'Starting tomorrow is a classic myth. Tap 2-min Warmup and own Day 1 tonight.'),
          ('Start your streak already', 'Your Bear has been waiting all day for a 2-minute Day 1.', '120 seconds before midnight is plenty of time to start your streak.'),
          ('Start your streak — 2 min', 'Even your Bear can spare two minutes before bed.', 'One quick 2-minute warmup turns "someday" into Day 1 tonight.'),
          ('Start your streak before 00:00', 'Shorter than boiling water, infinitely better for Day 1.', 'Tap 2-min Warmup and give your Bear a Day 1 to cheer for.'),
          ('Start your streak, no excuses', 'Two minutes tonight beats another "I will start tomorrow".', 'Just 2 minutes of movement gets Day 1 on the board tonight.'),
          ('Start your streak right here', 'Day 1 is literally 120 seconds away.', 'Your Bear cleared its schedule. Two minutes to start your streak tonight!'),
        ],
      },
      NotificationScenario.streakRescueLate => switch (tone) {
        NotificationTone.calm => const [
          ('Final window: {streak}-day streak', 'Still time for a calm 2-minute warmup before midnight.', 'Before the day ends, 2 gentle minutes keep your {streak}-day streak safe.'),
          ('Late reminder: {streak}-day streak', 'A quiet 2-minute session right now saves your {streak} days.', 'Two minutes before sleep is all you need for your {streak}-day streak.'),
          ('Closing hour: {streak}-day streak', 'Protect your {streak}-day progress with 2 easy minutes.', 'Midnight is near — one short 2-minute warmup preserves your {streak}-day streak.'),
          ('Before midnight: {streak}-day streak', 'Two light minutes keep your {streak}-day habit intact.', 'Take 2 quiet minutes tonight to hold onto your {streak}-day streak.'),
          ('Last calm call: {streak}-day streak', 'A brief 2-minute stretch saves your {streak}-day chain.', 'End the evening gently with a 2-minute warmup for your {streak}-day streak.'),
          ('Final check: {streak}-day streak', 'Two minutes left to keep your {streak}-day streak unbroken.', 'Tap 2-min Warmup if you have two minutes before turning in.'),
        ],
        NotificationTone.energetic => const [
          ('Last chance: {streak}-day streak!', 'Midnight is almost here — hit a 2-min warmup right now!', 'Final buzzer! Two quick minutes save your {streak}-day streak tonight!'),
          ('Final bell for {streak} days!', 'Do not let {streak} days end at 23:59 — 2 minutes, go!', 'Sprint finish! Tap 2-min Warmup and save your {streak}-day streak now!'),
          ('Save {streak} days before 00:00!', 'Two minutes on the clock — finish strong!', 'Your {streak}-day streak needs one fast 2-minute rescue right now!'),
          ('Urgent: {streak}-day streak!', 'Only minutes left — fire up the 2-min warmup!', 'Keep your {streak}-day fire alive! Two minutes and you are safe!'),
          ('Midnight alert: {streak}-day streak!', 'One last 2-minute push protects {streak} days!', 'Do not lose {streak} hard-earned days — 2-min Warmup is one tap away!'),
          ('Clutch time: {streak}-day streak!', 'Finish the night undefeated in just 2 minutes!', 'Lock in your {streak}-day streak before the clock hits midnight!'),
        ],
        NotificationTone.owl => const [
          ('Last chance for {streak} days!', 'Midnight approaches like a boss battle. Two minutes wins.', 'Your Bear is holding the streak flame with oven mitts. Rescue {streak} days in 2 minutes!'),
          ('22:00 check: {streak}-day streak', 'Still awake? Perfect — use 2 minutes to save {streak} days.', 'Watching your {streak}-day streak expire at midnight is painful. Tap 2-min Warmup.'),
          ('Midnight vs {streak}-day streak', 'Two minutes now, zero regrets tomorrow morning.', 'Your Bear refuses to write a eulogy for {streak} days. Do the 2-minute warmup!'),
          ('Final call: {streak}-day streak', '120 seconds between hero status and starting over.', 'Save your {streak}-day streak now so tomorrow feels effortless.'),
          ('Almost 00:00 ({streak}-day streak)', 'Your Bear already started the timer in its head. Let us move!', 'Two quick minutes before midnight keeps {streak} days alive.'),
          ('Late owl alert: {streak} days', 'Night owls train best at 22:00 — save your {streak}-day streak!', 'Quick 2-min warmup now and keep your {streak}-day streak intact.'),
        ],
      },
      NotificationScenario.leagueFinale => switch (tone) {
        NotificationTone.calm => const [
          ('League season ends in ~4 hours', 'Check your division standing before Sunday closes in UTC.', null),
          ('Sunday league closing soon', 'A short workout tonight can secure your league spot.', null),
          ('Final hours of the league week', 'Review your division rank before the weekly reset.', null),
          ('League week wraps up tonight', 'One calm session can lock in your weekly position.', null),
          ('League standings close soon', 'About 4 hours left to finish the week comfortably.', null),
          ('Weekly league finale', 'Check where you stand in your division before midnight UTC.', null),
        ],
        NotificationTone.energetic => const [
          ('League season ends in ~4 hours!', 'Hold your rank and earn bonus crystals before Sunday closes!', null),
          ('Final league sprint!', 'Under 4 hours left — climb the podium before weekly reset!', null),
          ('League finale tonight!', 'Stack a few more XP and lock in your division prize!', null),
          ('Last push in your division!', 'Only ~4 hours until league rewards drop — move up now!', null),
          ('Sunday league showdown!', 'Defend your rank and chase Top 3 crystals tonight!', null),
          ('Clock ticking on the league!', 'Finish Sunday strong before the UTC season bell rings!', null),
        ],
        NotificationTone.owl => const [
          ('League ends in ~4 hours', 'Your rivals are peeking at the standings. One session keeps you ahead.', null),
          ('Sunday league plot twist', 'Four hours left — do not get sniped out of your rank at 23:55.', null),
          ('Final league hours', 'Your Bear is watching the leaderboard like a hawk. Stay sharp.', null),
          ('Leaderboard closing soon', 'About 4 hours before everyone claims their weekly bragging rights.', null),
          ('Late Sunday league check', 'One quick workout could ruin a rival bot’s evening. Just saying.', null),
          ('League reset incoming', 'Four hours left to make sure your division ranking looks good.', null),
        ],
      },
      NotificationScenario.winBackDay3 => switch (tone) {
        NotificationTone.calm => const [
          ('Bear misses your workouts', 'Just 2 minutes for a gentle comeback — ready when you are.', null),
          ('Ready for a gentle return?', 'A short 2-minute session is an easy way back into rhythm.', null),
          ('Your mat is still here', 'No rush — start fresh with 2 quiet minutes today.', null),
          ('Soft restart awaits', 'Two calm minutes bring back that good movement feeling.', null),
          ('Checking in gently', 'Whenever you have 2 spare minutes, your Bear is here.', null),
          ('Easy comeback today', 'A brief 2-minute stretch helps rebuild momentum smoothly.', null),
        ],
        NotificationTone.energetic => const [
          ('Bear misses your workouts!', 'Just 2 minutes for a fierce comeback — let us roll!', null),
          ('Time for a comeback spark!', 'Two minutes today restarts your winning rhythm!', null),
          ('Your Bear is ready to rally!', 'Shake off the break with a quick 2-min warmup!', null),
          ('Back in action!', 'One short 2-minute session brings your energy right back!', null),
          ('Restart the fire today!', 'Two fast minutes is all you need to bounce back strong!', null),
          ('Do not stay on the sidelines!', 'Jump back in with a 2-minute warmup right now!', null),
        ],
        NotificationTone.owl => const [
          ('Bear misses your workouts', 'Day 3 without training. Your Bear started writing poetry.', null),
          ('Still friends?', 'Three days off — your sneakers asked if they said something wrong.', null),
          ('Your Bear is checking the door', 'Just 2 minutes today and we pretend the last 3 days were a rest week.', null),
          ('Friendly nudge from Day 3', 'The couch had a good run. Give your Bear 2 minutes today.', null),
          ('Comeback ticket inside', 'Zero lectures, one 2-minute warmup. Deal?', null),
          ('Bear status: waiting', 'Three days quiet! Tap in for 2 minutes before your Bear naps too.', null),
        ],
      },
      NotificationScenario.winBackDay7 => switch (tone) {
        NotificationTone.calm => const [
          ('Start a fresh streak gently', 'Zero pressure: one 2-minute session brings your rhythm back.', null),
          ('A fresh start is waiting', 'Whenever it fits your week, 2 easy minutes restart the habit.', null),
          ('Clean slate today', 'Begin again softly with a 2-minute routine at your pace.', null),
          ('New week, gentle pace', 'Two calm minutes today are enough to reopen your routine.', null),
          ('Welcome back anytime', 'No guilt — one brief 2-minute session restarts smoothly.', null),
          ('Your Bear welcomes you back', 'Take 2 quiet minutes today and build from Day 1 again.', null),
        ],
        NotificationTone.energetic => const [
          ('Start a fresh streak today!', 'Zero pressure: one 2-minute session brings your rhythm back!', null),
          ('Fresh streak, fresh energy!', 'Hit a quick 2-minute warmup and launch your comeback!', null),
          ('Ready for Day 1 again?', 'Every champion restarts — lock in 2 minutes right now!', null),
          ('Ignite a brand-new streak!', 'Two minutes today turns the page and starts climbing!', null),
          ('Your comeback starts now!', 'Show up for 2 quick minutes and build an even bigger chain!', null),
          ('Back stronger today!', 'One short warmup puts Day 1 back on the board!', null),
        ],
        NotificationTone.owl => const [
          ('Week-later check-in', 'Seven days off! Your Bear learned knitting, now it wants to train.', null),
          ('Fresh streak, zero drama', 'No guilt trips here — just 2 minutes to restart the streak.', null),
          ('Your Bear forgives you', 'A whole week away, and all it asks is 2 quick minutes today.', null),
          ('Plot twist: Day 1 again', 'Two minutes right now and you are officially back in business.', null),
          ('The mat called', 'It says 2 minutes today will fix everything between you two.', null),
          ('Comeback season', 'Leave last week behind — 2 minutes restarts your streak cleanly.', null),
        ],
      },
      NotificationScenario.freezeTriggered => switch (tone) {
        NotificationTone.calm => const [
          ('Streak Freeze protected you', 'A freeze saved your streak yesterday. One calm session today keeps it going.', null),
          ('Your streak stayed safe', 'Yesterday was covered by a Streak Freeze. Resume gently today.', null),
          ('Streak Freeze did its job', 'Streak Freeze held your chain yesterday — ready for today?', null),
          ('Protected yesterday', 'Your Streak Freeze stepped in yesterday. Keep your steady pace today.', null),
          ('Streak saved overnight', 'A Streak Freeze protected your progress yesterday. Move comfortably today.', null),
          ('Back on solid ground', 'Your freeze kept your streak alive yesterday — one easy workout today.', null),
        ],
        NotificationTone.energetic => const [
          ('Streak Freeze saved your streak!', 'Your Streak Freeze stepped in yesterday — lock in a workout today!', null),
          ('Freeze clutch yesterday!', 'Your streak survived thanks to a Streak Freeze! Keep the fire going today!', null),
          ('Freeze held strong!', 'Yesterday’s freeze kept your streak intact — come crush today!', null),
          ('Saved by the freeze!', 'Your streak is still alive! Follow it up with a strong session today!', null),
          ('Backup freeze worked!', 'Streak Freeze protected you yesterday — now add another real day!', null),
          ('Streak still blazing!', 'Your freeze covered yesterday. Step up and train today!', null),
        ],
        NotificationTone.owl => const [
          ('Freeze worked overtime yesterday', 'Your Streak Freeze saved the day. Do not make it work two days in a row.', null),
          ('Streak Freeze to the rescue', 'Yesterday got frozen safely. Today is all yours — no excuses!', null),
          ('Close call yesterday!', 'Your Streak Freeze earned its crystals. Go reward it with a workout today.', null),
          ('Saved by the ice cube', 'Yesterday’s freeze kept your streak alive. Your Bear noticed.', null),
          ('Freeze report: mission passed', 'You owe that Streak Freeze a thank-you workout today.', null),
          ('Streak survived!', 'Yesterday was on ice. Melt the rust with a quick workout today!', null),
        ],
      },
      NotificationScenario.leaguePromotion => switch (tone) {
        NotificationTone.calm => const [
          ('Close to league promotion', 'Only {xp} XP left to enter the Top 5 promotion zone.', null),
          ('Promotion zone is near', 'You are just {xp} XP away from advancing to the next division.', null),
          ('Within reach in your league', 'Earn {xp} XP to step into the promotion zone this week.', null),
          ('Almost in the Top 5', 'Just {xp} XP separates you from the league promotion line.', null),
          ('Steady climb in the league', 'One workout ({xp} XP needed) puts you in the promotion zone.', null),
          ('Division upgrade nearby', 'You need only {xp} XP to reach the Top 5 promotion zone.', null),
        ],
        NotificationTone.energetic => const [
          ('Only {xp} XP to promotion!', 'One strong workout blasts you into the Top 5 promotion zone!', null),
          ('Knock on the Top 5 door!', 'Just {xp} XP left to level up your league division!', null),
          ('Promotion zone in sight!', 'Grab {xp} XP now and claim your spot in the next league!', null),
          ('So close to moving up!', 'You are {xp} XP away from league promotion — go take it!', null),
          ('Climb into the Top 5!', 'Only {xp} XP stands between you and promotion!', null),
          ('Level up your division!', 'Score {xp} XP today and jump into the promotion zone!', null),
        ],
        NotificationTone.owl => const [
          ('{xp} XP from promotion', 'You are {xp} XP behind 5th place. That is practically one warmup away.', null),
          ('Top 5 is {xp} XP away', 'Someone in 5th place thinks they are safe. {xp} XP changes that.', null),
          ('So close to promotion!', 'Only {xp} XP needed — your Bear already picked out a new shield.', null),
          ('League math check', '{xp} XP now equals one shiny division promotion later.', null),
          ('Snipe the Top 5?', 'Just {xp} XP to cross the promotion line. Easy pickings.', null),
          ('Almost promoted ({xp} XP)', 'Do not leave {xp} XP on the table when the next division is right there.', null),
        ],
      },
      NotificationScenario.timedChestEarlyBird => switch (tone) {
        NotificationTone.calm => const [
          ('Morning Chest is open', 'Claim your Early Bird chest before 12:00 for 15 min of 2x XP.', null),
          ('Early Bird window open', 'Your morning 2x XP chest is ready until noon.', null),
          ('Morning reward ready', 'Open your Early Bird chest for 15 minutes of double XP.', null),
          ('Good morning chest', 'Collect your morning 2x XP chest before 12:00.', null),
          ('Morning 2x XP waiting', 'Your Early Bird chest unlocked cleanly for this morning.', null),
          ('Before noon: 2x XP chest', 'Tap into Goals anytime before 12:00 to open your morning chest.', null),
        ],
        NotificationTone.energetic => const [
          ('Morning Chest unlocked!', 'Open it before 12:00 for 15 minutes of 2x XP!', null),
          ('Early Bird 2x XP is live!', 'Grab your morning chest now and double your workout XP!', null),
          ('Rise and shine — 2x XP!', 'Your Early Bird chest is open until noon — claim it!', null),
          ('Morning bonus window open!', 'Pop your Early Bird chest for 15 min of turbo XP!', null),
          ('Catch the Early Bird chest!', 'Double XP for 15 minutes is waiting until 12:00!', null),
          ('Morning boost ready!', 'Open your Early Bird chest and stack 2x XP!', null),
        ],
        NotificationTone.owl => const [
          ('Morning Chest is wide open', 'Yesterday’s evening workout paid off: 15 min of 2x XP until 12:00.', null),
          ('Early Bird loot ready', 'Look at you being productive before noon. Go claim your 2x XP chest.', null),
          ('Morning chest waiting', 'Before 12:00 turns it into a pumpkin — grab your 15m 2x XP!', null),
          ('2x XP before lunch', 'Your Early Bird chest is unlocked. Your Bear expects double XP reps.', null),
          ('Morning bonus unlocked', 'Yes, mornings can be good: 15 minutes of 2x XP is open now.', null),
          ('Claim before 12:00!', 'Free 2x XP chest sitting in Goals while the sun is up.', null),
        ],
      },
      NotificationScenario.timedChestNightOwl => switch (tone) {
        NotificationTone.calm => const [
          ('Evening Chest is open', 'Claim your Night Owl chest before midnight for 15 min of 2x XP.', null),
          ('Night Owl window open', 'Your evening 2x XP chest is ready until 23:59.', null),
          ('Evening reward ready', 'Open your Night Owl chest for 15 minutes of double XP.', null),
          ('Evening 2x XP waiting', 'Your morning workout unlocked this evening’s 2x XP chest.', null),
          ('Quiet evening bonus', 'Collect your Night Owl chest anytime before midnight.', null),
          ('Night Owl chest ready', 'Drop by Goals tonight to activate 15 minutes of 2x XP.', null),
        ],
        NotificationTone.energetic => const [
          ('Evening Chest unlocked!', 'Open it before 23:59 for 15 minutes of 2x XP!', null),
          ('Night Owl 2x XP is live!', 'Grab your evening chest now and double your XP!', null),
          ('Evening boost window open!', 'Pop your Night Owl chest for 15 min of 2x XP tonight!', null),
          ('Catch the Night Owl chest!', 'Your morning effort paid off — claim 2x XP before midnight!', null),
          ('Double XP tonight!', 'Your Night Owl chest is glowing in Goals — open it now!', null),
          ('Evening turbo XP ready!', 'Claim 15 minutes of 2x XP from your Night Owl chest!', null),
        ],
        NotificationTone.owl => const [
          ('Night Owl Chest is open!', 'Now we are talking — 15 minutes of 2x XP until midnight.', null),
          ('Evening loot unlocked', 'Morning-you sent evening-you a 2x XP chest. Pretty thoughtful.', null),
          ('Night Owl window active', 'Grab your 15m 2x XP chest before 23:59 wraps up.', null),
          ('Owl approved: 2x XP', 'Your Night Owl chest is open in Goals. Go double some XP.', null),
          ('Evening chest waiting', 'Do not leave 15 minutes of 2x XP unclaimed tonight!', null),
          ('Night Owl bonus live', 'Open your evening chest before midnight strikes.', null),
        ],
      },
    };
  }

  return switch (scenario) {
    NotificationScenario.dailyReminder => switch (tone) {
      NotificationTone.calm => const [
        ('FitStreak', 'Спокойная 5-минутная разминка ждёт, когда будешь готов.', null),
        ('FitStreak', 'Коврик и дневная тренировка готовы — двигайся в своём темпе.', null),
        ('FitStreak', 'Одна ровная сессия сегодня поддержит привычку без напряжения.', null),
        ('FitStreak', 'Выдохни и удели пару минут движению в удобный момент.', null),
        ('FitStreak', 'Окно ежедневной тренировки открыто — подойдёт даже короткий сет.', null),
        ('FitStreak', 'Поддержи свой ритм одной спокойной тренировкой сегодня.', null),
      ],
      NotificationTone.energetic => const [
        ('FitStreak', 'Время зажечь тренировку! Твой стрик уже ждёт на старте.', null),
        ('FitStreak', 'Погнали двигаться! Одна чёткая сессия — и день закрыт.', null),
        ('FitStreak', 'Твой медведь уже размялся и ждёт тебя на тренировке!', null),
        ('FitStreak', 'Не сбавляй темп — забери сегодняшний день быстрым сетом!', null),
        ('FitStreak', 'Заряд бодрости: 5 минут фокуса дадут отличный тонус!', null),
        ('FitStreak', 'Добавь ещё один сильный день в свой стрик прямо сейчас!', null),
      ],
      NotificationTone.owl => const [
        ('FitStreak', 'Кроссовки смотрят на тебя с укором. Просто напоминаем.', null),
        ('FitStreak', 'Тренировка сама себя не сделает. Даже 2 минуты засчитаются.', null),
        ('FitStreak', 'Медведь напоминает: гравитация всё ещё работает, пора подвигаться.', null),
        ('FitStreak', 'Диван удобный, спору нет, но у твоего стрика есть репутация.', null),
        ('FitStreak', 'Пропустить сегодня? Смелый ход. Но лучше сделаем быстрый сет.', null),
        ('FitStreak', 'Медведь постукивает лапой по часам. Начинаем, когда скажешь.', null),
      ],
    },
    NotificationScenario.chestReminder => switch (tone) {
      NotificationTone.calm => const [
        ('Ждёт неоткрытый сундук', 'Открой сундук квеста дня, чтобы забрать кристаллы и XP.', null),
        ('Сундук квеста готов', 'Награда за дневной квест уже ждёт тебя во вкладке «Цели».', null),
        ('Награда открыта', 'Загляни забрать кристаллы и опыт из сундука дня.', null),
        ('Кристаллы ждут получения', 'Выполненный квест оставил для тебя сундук с наградой.', null),
        ('Открыт сундук дня', 'Спокойное напоминание: забери кристаллы и XP из сундука.', null),
        ('Твой сундук готов', 'Награда за сегодняшний квест всё ещё не открыта.', null),
      ],
      NotificationTone.energetic => const [
        ('Ждёт неоткрытый сундук!', 'Открой сундук квеста дня и забери кристаллы с XP!', null),
        ('Добыча готова!', 'Внутри сундука ждут кристаллы — открывай прямо сейчас!', null),
        ('Сундук разблокирован!', 'Не оставляй заработанный опыт и кристаллы без дела!', null),
        ('Бонус ждёт тебя!', 'Загляни в «Цели» и забери заслуженный сундук дня!', null),
        ('Кристаллы наготове!', 'Твой сундук квеста светится — открой его до полуночи!', null),
        ('Забирай свой сундук!', 'Один тап — и кристаллы с XP уже на твоём балансе!', null),
      ],
      NotificationTone.owl => const [
        ('Сундук скучает без дела', 'Сделал квест и оставил кристаллы лежать? Открой сундук.', null),
        ('Блестящий сундук ждёт', 'Медведь охраняет твой сундук и уже хочет отдохнуть.', null),
        ('Бесплатные кристаллы лежат', 'Странная привычка — не забирать готовый сундук. Один тап!', null),
        ('Напоминание про сундук', 'Силой мысли сундук не откроется. Зайди и нажми на него.', null),
        ('Кристаллы в ожидании', 'Медведь дважды пересчитал добычу. Пора забирать сундук.', null),
        ('Награда без присмотра', 'Ты честно заработал сундук — осталось только открыть.', null),
      ],
    },
    NotificationScenario.streakRescue => switch (tone) {
      NotificationTone.calm => const [
        ('Сохрани стрик ({streak} дн.)', 'Спокойной 2-минутной разминки хватит, чтобы удержать серию.', 'Твой стрик {streak} дн. можно бережно сохранить сегодня. Всего 2 минуты лёгкой разминки закроют цель дня.'),
        ('Поддержи стрик ({streak} дн.)', 'Две неспешные минуты сегодня сохранят твой прогресс ({streak} дн.).', 'Не обязательно делать длинную тренировку — 2-минутная разминка защитит стрик {streak} дн.'),
        ('Твой стрик {streak} дн. ждёт', 'Сделай короткую 2-минутную зарядку до полуночи.', 'Удели 2 спокойные минуты перед сном, чтобы сохранить серию {streak} дн.'),
        ('Береги ритм: {streak} дн.', 'Лёгкая 2-минутная растяжка засчитается в стрик {streak} дн.', 'Даже тихая 2-минутная сессия сегодня сохранит твой стрик {streak} дн.'),
        ('Вечерний чек: стрик {streak} дн.', 'Две минуты движения перенесут серию в завтрашний день.', 'До конца дня ещё есть время на короткую 2-минутную разминку для стрика {streak} дн.'),
        ('Мягкий знак: стрик {streak} дн.', 'Две минуты активности сохранят стрик {streak} дн. без обрыва.', 'Открой 2-минутную разминку в удобный момент и сохрани стрик {streak} дн.'),
      ],
      NotificationTone.energetic => const [
        ('Спаси стрик ({streak} дн.)!', 'До конца дня мало времени — сделай 2-минутную разминку!', 'Твой стрик {streak} дн. под угрозой! Удели всего 2 минуты разминке прямо сейчас, чтобы сохранить серию.'),
        ('Выручай стрик ({streak} дн.)!', 'Две бодрые минуты удержат огонь стрика {streak} дн.!', 'Не отдавай {streak} дн. просто так — жми «Разминка 2 мин» и закрывай день!'),
        ('Стрик {streak} дн. на кону!', 'Одна быстрая разминка на 2 минуты спасёт всю серию!', 'Медведь верит в тебя: 2 минуты прямо сейчас спасут твой стрик {streak} дн.!'),
        ('Защити {streak} дн. прямо сейчас!', 'Залетай в 2-минутную разминку до полуночи!', 'Каждый день на счету! Две минуты сохранят твой стрик {streak} дн. горящим.'),
        ('Не дай стрику {streak} дн. погаснуть!', 'Быстрая 2-минутная разминка уже ждёт — погнали!', 'За плечами {streak} дн. прогресса. Закрепи день за 2 минуты прямо сейчас!'),
        ('Удержи серию {streak} дн.!', 'Тапни «Разминка 2 мин» и закрой день за две минуты!', 'Твой стрик {streak} дн. в одном шаге от спасения. Двигаемся!'),
      ],
      NotificationTone.owl => const [
        ('Стрик {streak} дн. нервничает', 'Полночь близко, а медведь уже приготовил разминку на 2 минуты.', 'Серьёзно рискнёшь стриком {streak} дн. из-за 120 секунд? Жми «Разминка 2 мин».'),
        ('{streak} дн. под вопросом', 'Две минуты. Это быстрее, чем пролистать ленту.', 'Твой стрик {streak} дн. поглядывает на часы. Две минуты всё решат.'),
        ('Спасём эти {streak} дн.?', 'Медведь не готов молча смотреть, как сгорает стрик {streak} дн.', 'Честно: 2 минуты точно найдутся. Запускай короткую разминку и спи спокойно.'),
        ('Тревога по стрику {streak} дн.', 'Сюжетный поворот: 2 минуты движения спасают {streak} дн. труда.', 'Медведь уже расстелил коврик ради твоего стрика {streak} дн. Погнали!'),
        ('Сверка часов: стрик {streak} дн.', 'Пока полночь не обнулила серию — есть 2-минутный выход.', 'Всего одна 2-минутная разминка отделяет тебя от старта с нуля.'),
        ('{streak} дн. на честном слове', 'Медведь косится на диван. Две минуты спасут стрик!', 'Сохрани стрик {streak} дн. за две минуты, пока день не закончился.'),
      ],
    },
    NotificationScenario.streakRescueStart => switch (tone) {
      NotificationTone.calm => const [
        ('Начни серию сегодня', 'Две спокойные минуты вечером откроют первый день стрика.', 'До полуночи ещё есть время — лёгкая 2-минутная разминка запустит День 1.'),
        ('Открой стрик без спешки', 'Короткой 2-минутной зарядки хватит для старта серии.', 'Удели 2 спокойные минуты перед сном и начни стрик сегодня.'),
        ('Первый день за 2 минуты', 'Без давления: 2 минуты лёгкого движения запустят привычку.', 'Выбери любую 2-минутную разминку и спокойно начни серию.'),
        ('Мягкий старт серии', 'Две минуты сегодня превратят намерение в первый день стрика.', 'Вечером ещё есть окно для короткой 2-минутной сессии.'),
        ('Запусти стрик сегодня', 'Спокойная 2-минутная разминка зафиксирует первый день.', 'Когда будешь готов, 2 минуты откроют твой первый день серии.'),
        ('День 1 ждёт тебя', 'Одна короткая 2-минутная зарядка задаст ритм на неделю.', 'Заверши день приятно с 2-минутной разминкой для старта стрика.'),
      ],
      NotificationTone.energetic => const [
        ('Начни серию сегодня!', 'Всего 2 минуты до первого дня стрика — ещё успеваешь!', 'До полуночи ещё есть время! Открой любую разминку на 2 минуты и запусти стрик сегодня.'),
        ('Зажги День 1 прямо сейчас!', 'Две минуты — и твой новый стрик официально запущен!', 'Включай «Разминку 2 мин» сегодня вечером и открой победную серию!'),
        ('Стартуй в стрике сегодня!', 'Преврати этот вечер в День 1 за две быстрые минуты!', 'Не откладывай на завтра — начни стрик за 2 минуты прямо сейчас!'),
        ('Мощный старт за 2 минуты!', 'Одна короткая разминка разожжёт первый огонёк серии!', 'Медведь уже готов праздновать День 1. Жми «Разминка 2 мин»!'),
        ('Успей до полуночи!', 'Зафиксируй первый день стрика всего за 120 секунд!', 'Запусти пламя уже сегодня быстрой 2-минутной зарядкой!'),
        ('Открываем серию!', 'Первый день стрика начнётся сразу после 2-минутной разминки!', 'Не жди понедельника — забери День 1 уже сегодня вечером!'),
      ],
      NotificationTone.owl => const [
        ('Начнём серию сегодня?', 'Завтрашний ты скажет спасибо за 2 минуты усилия сегодня.', 'Начать завтра — вечный миф. Жми «Разминка 2 мин» и забери День 1 сегодня.'),
        ('Пора открыть День 1', 'Медведь весь день ждал 2-минутного старта твоей серии.', 'До полуночи 120 секунд найдутся даже у самого занятого совы.'),
        ('Старт за 2 минуты', 'Даже медведь находит две минуты перед сном.', 'Одна быстрая разминка превратит «потом» в День 1 прямо сегодня.'),
        ('Успеем до 00:00?', 'Быстрее, чем закипит чайник, и полезнее для первого дня.', 'Тапни «Разминка 2 мин» и дай медведю повод гордиться Днём 1.'),
        ('Без отговорок: 2 минуты', 'Две минуты сегодня лучше очередного «начну с завтра».', 'Всего пара минут движения — и День 1 уже в копилке.'),
        ('День 1 на расстоянии тапа', 'До старта твоего нового стрика ровно 120 секунд.', 'Медведь освободил вечер. Две минуты — и серия пошла!'),
      ],
    },
    NotificationScenario.streakRescueLate => switch (tone) {
      NotificationTone.calm => const [
        ('Поздний шанс: стрик {streak} дн.', 'До полуночи ещё есть 2 спокойные минуты для разминки.', 'Пока день не закончился, 2 лёгкие минуты сохранят стрик {streak} дн.'),
        ('Финальное окно: {streak} дн.', 'Тихая 2-минутная сессия прямо сейчас защитит {streak} дн.', 'Две минуты перед сном — и твой стрик {streak} дн. в безопасности.'),
        ('Перед сном: стрик {streak} дн.', 'Сохрани прогресс {streak} дн. короткой 2-минутной разминкой.', 'Полночь близко — одна спокойная 2-минутная зарядка удержит серию {streak} дн.'),
        ('Последний час: стрик {streak} дн.', 'Две лёгкие минуты сохранят твою привычку {streak} дн.', 'Удели 2 тихие минуты вечером, чтобы не прерывать стрик {streak} дн.'),
        ('Вечерний ориентир: {streak} дн.', 'Короткая растяжка на 2 минуты бережно спасёт серию.', 'Закрой вечер спокойно с 2-минутной разминкой для стрика {streak} дн.'),
        ('Проверка перед 00:00: {streak} дн.', 'Ещё можно успеть удержать стрик {streak} дн. за 2 минуты.', 'Если есть 2 минуты до сна — нажми «Разминка 2 мин».'),
      ],
      NotificationTone.energetic => const [
        ('Последний шанс: стрик {streak} дн.!', 'Полночь на пороге — жми 2-минутную разминку прямо сейчас!', 'Финальный свисток! Две быстрые минуты спасут твой стрик {streak} дн. сегодня!'),
        ('Решающая минута для {streak} дн.!', 'Не дай серии {streak} дн. сгореть в 23:59 — 2 минуты, вперёд!', 'Финишный рывок! Тапни «Разминка 2 мин» и защити стрик {streak} дн.!'),
        ('Спасай {streak} дн. до 00:00!', 'На таймере всего 2 минуты — закрой день победой!', 'Твоему стрику {streak} дн. нужна быстрая 2-минутная помощь прямо сейчас!'),
        ('Срочно: стрик {streak} дн.!', 'Остались считанные минуты — включай разминку 2 мин!', 'Не гаси огонь {streak} дн.! Две минуты — и серия спасена!'),
        ('Тревога до полуночи: {streak} дн.!', 'Один последний 2-минутный подход сохранит {streak} дн.!', 'Не теряй {streak} заработанных дней — кнопка «Разминка 2 мин» под рукой!'),
        ('Клатч-тайм: стрик {streak} дн.!', 'Заверши вечер без поражений всего за 2 минуты!', 'Удержи стрик {streak} дн. до боя курантов!'),
      ],
      NotificationTone.owl => const [
        ('Последний шанс для {streak} дн.!', 'Полночь наступает как финальный босс. Победа за 2 минуты.', 'Медведь держит огонь стрика в прихватках. Спаси {streak} дн. за 2 минуты!'),
        ('Сводка 22:00: стрик {streak} дн.', 'Не спишь? Отлично — потрать 2 минуты и спаси {streak} дн.', 'Смотреть, как сгорают {streak} дн. в полночь, обидно. Жми «Разминка 2 мин».'),
        ('Полночь против {streak} дн.', 'Две минуты сейчас — ноль сожалений завтра утром.', 'Медведь отказывается прощаться с серией {streak} дн. Запускай 2 минуты!'),
        ('Финальный звонок: {streak} дн.', '120 секунд между статусом героя и откатом к нулю.', 'Спаси стрик {streak} дн. сейчас, чтобы завтра продолжить с лёгкостью.'),
        ('Почти 00:00 (стрик {streak} дн.)', 'Медведь уже включил воображаемый секундомер. Двигаемся!', 'Две короткие минуты до полуночи оставят {streak} дн. в строю.'),
        ('Ночной дозор: {streak} дн.', 'Совы тренируются в 22:00 — удержи свой стрик {streak} дн.!', 'Быстрая 2-минутная разминка сохранит {streak} дн. без потерь.'),
      ],
    },
    NotificationScenario.leagueFinale => switch (tone) {
      NotificationTone.calm => const [
        ('Финал сезона лиги через ~4 часа', 'Проверь место в дивизионе до закрытия воскресенья по UTC.', null),
        ('Скоро завершение недели лиги', 'Короткая тренировка сегодня вечером укрепит твою позицию.', null),
        ('Финальные часы недели лиги', 'Загляни в таблицу дивизиона перед ночным обновлением.', null),
        ('Сезон лиги завершается вечером', 'Одна спокойная сессия поможет удержать место в таблице.', null),
        ('Итоги дивизиона уже скоро', 'Осталось около 4 часов до подведения результатов недели.', null),
        ('Воскресный финал лиги', 'Посмотри расклад сил в своей комнате до конца суток UTC.', null),
      ],
      NotificationTone.energetic => const [
        ('Финал сезона лиги через ~4 часа!', 'Удержи место в таблице и забери призовые кристаллы до конца недели!', null),
        ('Финальный спринт в лиге!', 'Меньше 4 часов до финиша — ворвись в призы до сброса недели!', null),
        ('Решающий вечер в лиге!', 'Набери ещё немного XP и закрепись в зоне наград!', null),
        ('Последний рывок в дивизионе!', 'До раздачи призов ~4 часа — поднимись выше прямо сейчас!', null),
        ('Воскресная битва лиги!', 'Защити свой ранг и поборись за Топ-3 кристаллы сегодня!', null),
        ('Время лиги на исходе!', 'Закрой воскресенье мощно до финального гонга UTC!', null),
      ],
      NotificationTone.owl => const [
        ('Лига закроется через ~4 часа', 'Соперники уже обновляют таблицу. Одна тренировка остудит их пыл.', null),
        ('Воскресный поворот в лиге', 'Четыре часа до конца — не дай обойти себя на последних минутах.', null),
        ('Финальные часы дивизиона', 'Медведь следит за таблицей как ястреб. Удержи позицию!', null),
        ('Скоро закрытие недели лиги', 'Осталось ~4 часа до распределения недельных трофеев.', null),
        ('Поздний взгляд на лигу', 'Одна короткая тренировка способна испортить вечер боту-конкуренту.', null),
        ('Сброс сезона близко', 'Четыре часа на то, чтобы таблица выглядела красиво.', null),
      ],
    },
    NotificationScenario.winBackDay3 => switch (tone) {
      NotificationTone.calm => const [
        ('Медведь скучает по тренировкам', 'Всего 2 минуты на мягкое возвращение — когда будешь готов.', null),
        ('Готов к спокойному возвращению?', 'Короткая 2-минутная сессия легко вернёт привычный ритм.', null),
        ('Коврик всё ещё ждёт', 'Без спешки: начни с 2 тихих минут сегодня.', null),
        ('Мягкий перезапуск рядом', 'Две спокойные минуты вернут приятное чувство движения.', null),
        ('Тихое напоминание', 'Когда появится пара минут, медведь с радостью поддержит.', null),
        ('Лёгкий камбэк сегодня', 'Небольшая 2-минутная растяжка поможет плавно вернуться.', null),
      ],
      NotificationTone.energetic => const [
        ('Медведь скучает по тренировкам!', 'Всего 2 минуты на яркое возвращение — погнали!', null),
        ('Время вернуться в строй!', 'Две минуты сегодня заново запустят твой победный ритм!', null),
        ('Твой медведь готов к камбэку!', 'Стряхни паузу быстрой 2-минутной разминкой!', null),
        ('Снова в игре!', 'Одна короткая 2-минутная тренировка вернёт драйв!', null),
        ('Разжигаем огонь заново!', 'Две бодрые минуты — и ты снова на волне!', null),
        ('Не засиживайся в запасе!', 'Возвращайся на площадку с 2-минутной разминкой прямо сейчас!', null),
      ],
      NotificationTone.owl => const [
        ('Медведь скучает по тренировкам', 'День 3 без занятий. Медведь уже начал писать грустные стихи.', null),
        ('Мы всё ещё команда?', 'Три дня тишины — кроссовки спрашивают, не обиделся ли ты на них.', null),
        ('Медведь выглядывает в окно', 'Всего 2 минуты сегодня, и сделаем вид, что это была плановая пауза.', null),
        ('Привет с 3-го дня паузы', 'Диван и так победил в прошлые дни. Подари медведю 2 минуты.', null),
        ('Билет на возвращение', 'Ноль нотаций, одна 2-минутная разминка. Договорились?', null),
        ('Статус медведя: ждёт', 'Три дня отдыха! Загляни на 2 минуты, пока медведь не уснул.', null),
      ],
    },
    NotificationScenario.winBackDay7 => switch (tone) {
      NotificationTone.calm => const [
        ('Собери новую серию мягко', 'Без давления: одна 2-минутная зарядка вернёт ритм.', null),
        ('Чистый лист ждёт тебя', 'Когда будет удобно, 2 лёгкие минуты откроют новую серию.', null),
        ('Спокойный старт заново', 'Начни с 2-минутной разминки в комфортном темпе.', null),
        ('Новая неделя — ровный шаг', 'Двух спокойных минут сегодня достаточно для возвращения.', null),
        ('Рады тебе в любой день', 'Без чувства вины — просто 2 минуты движения сегодня.', null),
        ('Медведь ждёт на старте', 'Удели 2 тихие минуты и открой День 1 заново.', null),
      ],
      NotificationTone.energetic => const [
        ('Собери новую серию сегодня!', 'Без давления: одна 2-минутная зарядка вернёт ритм!', null),
        ('Новый стрик — новая энергия!', 'Жми 2-минутную разминку и запускай мощный камбэк!', null),
        ('Готов ко Дню 1 снова?', 'Каждый чемпион перезапускается — сделай 2 минуты прямо сейчас!', null),
        ('Зажги свежий стрик!', 'Две минуты сегодня откроют ещё более длинную серию!', null),
        ('Твой камбэк начинается сейчас!', 'Выйди на 2 минуты и собери новый рекорд!', null),
        ('Возвращайся сильнее!', 'Короткая разминка вернёт День 1 на счётчик!', null),
      ],
      NotificationTone.owl => const [
        ('Проверка связи через неделю', 'Семь дней паузы! Медведь уже научился вязать, но хочет тренироваться.', null),
        ('Свежий стрик без драмы', 'Никаких упрёков — просто 2 минуты, чтобы зажечь День 1.', null),
        ('Медведь всё простил', 'Целая неделя отдыха позади, а просит он всего 2 минуты сегодня.', null),
        ('Сюжетный поворот: снова День 1', 'Две минуты прямо сейчас — и ты снова в строю.', null),
        ('Коврик передаёт привет', 'Говорит, 2 минуты сегодня полностью восстановят ваши отношения.', null),
        ('Сезон камбэка открыт', 'Оставим прошлую неделю в архиве — 2 минуты запустят новый стрик.', null),
      ],
    },
    NotificationScenario.freezeTriggered => switch (tone) {
      NotificationTone.calm => const [
        ('Заморозка защитила стрик', 'Вчера сработала Заморозка стрика. Одна спокойная тренировка сегодня сохранит ход.', null),
        ('Серия осталась целой', 'Вчерашний пропуск закрыла Заморозка стрика. Продолжай в своём темпе.', null),
        ('Заморозка стрика сработала', 'Заморозка спасла стрик вчера — готов вернуться к движению сегодня?', null),
        ('Стрик под защитой', 'Вчера включилась Заморозка стрика. Поддержи серию сегодня.', null),
        ('Серия сохранена вчера', 'Заморозка стрика уберегла прогресс. Лёгкая тренировка закрепит результат.', null),
        ('Возвращаемся в ритм', 'Заморозка выручила вчера — сегодня хватит одного комфортного занятия.', null),
      ],
      NotificationTone.energetic => const [
        ('Заморозка спасла твой стрик!', 'Вчера сработал лёд — закрепи серию тренировкой сегодня!', null),
        ('Мощная заморозка вчера!', 'Заморозка удержала твой стрик живым! Продолжай жать сегодня!', null),
        ('Заморозка сработала на отлично!', 'Вчера заморозка прикрыла серию — выходи на тренировку сегодня!', null),
        ('Стрик спасён заморозкой!', 'Твоя серия в строю! Добавь новый тренировочный день прямо сейчас!', null),
        ('Запасная заморозка выручила!', 'Заморозка спасла стрик вчера — теперь зажги сегодняшний день!', null),
        ('Огонь всё ещё горит!', 'Вчерашняя заморозка сработала, пора пополнить серию живой тренировкой!', null),
      ],
      NotificationTone.owl => const [
        ('Заморозка отработала смену', 'Вчера заморозка спасла твой стрик. Не заставляй её дежурить два дня подряд.', null),
        ('Лёд спас серию вчера', 'Заморозка честно отработала свои кристаллы. Сегодня очередь за тобой!', null),
        ('Опасный момент позади', 'Заморозка вчера выручила — отблагодари её тренировкой сегодня.', null),
        ('Спасение заморозкой', 'Вчера стрик выжил благодаря заморозке. Медведь всё видел.', null),
        ('Отчёт по заморозке: успех', 'Вчера лёд устоял. Разомнись сегодня, чтобы не тратить ещё одну заморозку!', null),
        ('Стрик уцелел вчера!', 'Пора растопить лёд одной хорошей тренировкой сегодня.', null),
      ],
    },
    NotificationScenario.leaguePromotion => switch (tone) {
      NotificationTone.calm => const [
        ('Близко к повышению в лиге', 'До зоны повышения в Топ-5 осталось всего {xp} XP.', null),
        ('Повышение уже рядом', 'Тебя отделяют {xp} XP от перехода в следующий дивизион.', null),
        ('Шаг до зоны повышения', 'Набери {xp} XP, чтобы войти в Топ-5 на этой неделе.', null),
        ('Почти в Топ-5 лиги', 'До границы повышения остаётся всего {xp} XP.', null),
        ('Спокойный подъём в лиге', 'Одна тренировка ({xp} XP) выведет тебя в зону повышения.', null),
        ('Следующий дивизион близко', 'Не хватает лишь {xp} XP до места в зоне повышения.', null),
      ],
      NotificationTone.energetic => const [
        ('Всего {xp} XP до повышения!', 'Одна бодрая тренировка ворвёт тебя в Топ-5 дивизиона!', null),
        ('Постучись в Топ-5 лиги!', 'Осталось {xp} XP до перехода в следующий дивизион!', null),
        ('Зона повышения на горизонте!', 'Забери {xp} XP сейчас и подними свой ранг в лиге!', null),
        ('Совсем рядом с апом!', 'Тебе нужно всего {xp} XP до зоны повышения — вперёд!', null),
        ('Врывайся в Топ-5!', 'Между тобой и повышением в лиге только {xp} XP!', null),
        ('Прокачай дивизион!', 'Заработай {xp} XP сегодня и займи место в зоне повышения!', null),
      ],
      NotificationTone.owl => const [
        ('{xp} XP до повышения', 'До 5-го места всего {xp} XP. Это буквально одна разминка.', null),
        ('Топ-5 в {xp} XP от тебя', 'Кто-то на 5-м месте думает, что в безопасности. {xp} XP всё меняют.', null),
        ('Почти в новом дивизионе!', 'Осталось {xp} XP — медведь уже присматривает новый щит.', null),
        ('Математика лиги', '{xp} XP сегодня равняются красивому повышению в конце недели.', null),
        ('Обойдём Топ-5?', 'Всего {xp} XP до заветной черты. Проще простого.', null),
        ('Рядом с повышением ({xp} XP)', 'Не оставляй {xp} XP без дела, когда следующий дивизион так близко.', null),
      ],
    },
    NotificationScenario.timedChestEarlyBird => switch (tone) {
      NotificationTone.calm => const [
        ('Открылся Утренний сундук', 'Забери Утренний сундук до 12:00 и получи 2x XP на 15 мин.', null),
        ('Утреннее окно открыто', 'Твой сундук на 15 мин двойного опыта ждёт до полудня.', null),
        ('Утренний бонус готов', 'Открой Утренний сундук для 15 минут 2x XP.', null),
        ('Доброе утро с сундуком', 'Не забудь открыть Утренний сундук до 12:00.', null),
        ('Двойной опыт утром', 'В разделе «Цели» открыт Утренний сундук на 15 мин 2x XP.', null),
        ('Утренний сундук ждёт', 'Зайди до 12:00, чтобы активировать 2x XP на 15 минут.', null),
      ],
      NotificationTone.energetic => const [
        ('Утренний сундук открыт!', 'Забирай до 12:00 и включай 2x XP на 15 минут!', null),
        ('Утренний 2x XP уже активен!', 'Открывай сундук до полудня и удваивай опыт с тренировки!', null),
        ('Лови Утренний сундук!', '15 минут двойного опыта ждут тебя в «Целях» до 12:00!', null),
        ('Мощное утро с 2x XP!', 'Распакуй Утренний сундук прямо сейчас и зарядись бустом!', null),
        ('Утренний буст на 15 мин!', 'Вчерашний вечер подарил тебе Утренний сундук — открывай!', null),
        ('Время утреннего рывка!', 'Хватай 2x XP на 15 минут из Утреннего сундука!', null),
      ],
      NotificationTone.owl => const [
        ('Утренний сундук открылся', 'Вчерашняя вечерняя тренировка прислала 15 мин 2x XP до 12:00.', null),
        ('Утренний лут на месте', 'Кто рано встаёт — тот забирает 2x XP до полудня.', null),
        ('Сундук до 12:00', 'Успей открыть Утренний сундук, пока он не превратился в тыкву.', null),
        ('2x XP до обеда', 'Утренний сундук открыт. Медведь ждёт двойных очков опыта.', null),
        ('Редкий случай: доброе утро', '15 минут двойного опыта уже ждут тебя во вкладке «Цели».', null),
        ('Утренний подарок ждёт', 'Не оставляй 2x XP буст лежать до полудня без дела.', null),
      ],
    },
    NotificationScenario.timedChestNightOwl => switch (tone) {
      NotificationTone.calm => const [
        ('Открылся Вечерний сундук', 'Забери Вечерний сундук до 23:59 и получи 2x XP на 15 мин.', null),
        ('Вечернее окно открыто', 'Твой сундук на 15 мин двойного опыта ждёт до полуночи.', null),
        ('Вечерний бонус готов', 'Открой Вечерний сундук для 15 минут 2x XP.', null),
        ('Двойной опыт вечером', 'Утренняя тренировка открыла Вечерний сундук на 15 мин 2x XP.', null),
        ('Спокойный вечерний буст', 'Забери Вечерний сундук в «Целях» в любое время до 23:59.', null),
        ('Вечерний сундук ждёт', 'Открой сундук до конца дня, чтобы активировать 2x XP на 15 мин.', null),
      ],
      NotificationTone.energetic => const [
        ('Вечерний сундук открыт!', 'Забирай до 23:59 и включай 2x XP на 15 минут!', null),
        ('Вечерний 2x XP уже активен!', 'Открывай сундук до полуночи и удваивай опыт!', null),
        ('Лови Вечерний сундук!', 'Утренний труд окупился — 15 мин двойного опыта ждут в «Целях»!', null),
        ('Двойной XP на вечер!', 'Распакуй Вечерний сундук прямо сейчас и прокачай серию!', null),
        ('Вечерний буст на 15 мин!', 'Твой Вечерний сундук светится в «Целях» — забери до 23:59!', null),
        ('Турбо-вечер с 2x XP!', 'Хватай 15 минут 2x XP из Вечернего сундука прямо сейчас!', null),
      ],
      NotificationTone.owl => const [
        ('Вечерний сундук открылся!', 'Вот это по-нашему: 15 минут 2x XP ждут до полуночи.', null),
        ('Вечерняя добыча готова', 'Утренний ты прислал вечернему тебе сундук с 2x XP. Красиво.', null),
        ('Окно Совы открыто', 'Успей забрать 15 мин 2x XP из Вечернего сундука до 23:59.', null),
        ('Одобрено Совой: 2x XP', 'Вечерний сундук открыт в «Целях». Пора удвоить опыт.', null),
        ('Вечерний сундук скучает', 'Не оставляй 15 минут двойного опыта без внимания сегодня!', null),
        ('Ночной бонус на месте', 'Забери Вечерний сундук до боя курантов.', null),
      ],
    },
  };
}
