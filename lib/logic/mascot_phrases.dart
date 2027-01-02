import '../l10n/app_strings.dart';

/// Контексты реплик Маскота-компаньона (без системных эмодзи).
enum MascotPhraseContext {
  general,
  welcome,
  ready,
  victory,
  urgent,
  freeze,
  sad,
  shopBonuses,
  shopCosmetics,
  shopWardrobe,
  workoutHalfway,
  workoutFinal,
}

/// Ключевые отметки мини-подбадривания во время тренировки.
enum WorkoutEncouragementMilestone {
  halfway,
  finalExercise,
}

/// Определяет контекст реплик по имени позы маскота.
MascotPhraseContext mascotContextForPose(String pose) {
  switch (pose) {
    case 'bear_welcome':
      return MascotPhraseContext.welcome;
    case 'bear_ready':
      return MascotPhraseContext.ready;
    case 'bear_victory':
      return MascotPhraseContext.victory;
    case 'bear_urgent':
      return MascotPhraseContext.urgent;
    case 'bear_freeze':
      return MascotPhraseContext.freeze;
    case 'bear_sad':
      return MascotPhraseContext.sad;
    default:
      return MascotPhraseContext.general;
  }
}

/// Возвращает веху подбадривания для текущего рабочего упражнения (1-based).
/// При двух упражнениях на втором шаге показывается только финальное подбадривание,
/// чтобы не дублировать оверлеи.
WorkoutEncouragementMilestone? workoutEncouragementForStep({
  required int stepNumber,
  required int totalWorkSteps,
}) {
  if (totalWorkSteps < 2) return null;
  if (stepNumber == totalWorkSteps) {
    return WorkoutEncouragementMilestone.finalExercise;
  }
  final halfwayStep = (totalWorkSteps ~/ 2) + 1;
  if (totalWorkSteps >= 3 && stepNumber == halfwayStep) {
    return WorkoutEncouragementMilestone.halfway;
  }
  return null;
}

/// Возвращает локализованный пул коротких реплик Маскота-компаньона для контекста.
List<String> mascotPhrasesFor(MascotPhraseContext context, AppStrings s) {
  if (s.isEn) {
    return switch (context) {
      MascotPhraseContext.general => const [
          'Ready when you are!',
          'Small steps build big streaks.',
          'Tap me anytime for a boost!',
          'Consistency beats perfection.',
        ],
      MascotPhraseContext.welcome => const [
          'Glad you are here!',
          'Let us build a strong habit.',
          'Two minutes today starts the chain.',
          'Your streak journey starts now!',
        ],
      MascotPhraseContext.ready => const [
          'Shoes on? Let us move!',
          'Energy is high — let us go!',
          'One quick session keeps the spark alive.',
          'Warm up and crush it!',
        ],
      MascotPhraseContext.victory => const [
          'Boom! You owned that workout!',
          'That is how legends train.',
          'Streak flame is glowing bright!',
          'Be proud of showing up today!',
        ],
      MascotPhraseContext.urgent => const [
          'Your flame needs a quick spark!',
          'Two minutes saves the whole streak.',
          'No excuses — I have got your back!',
          'Keep that fire burning tonight!',
        ],
      MascotPhraseContext.freeze => const [
          'Chill! Your Streak Freeze is ready.',
          'Rest smart, come back stronger.',
          'Your streak is safe under the ice.',
          'One breather will not stop you!',
        ],
      MascotPhraseContext.sad => const [
          'I missed you — let us restart softly.',
          'Every comeback begins with one rep.',
          'No guilt, just your next step forward.',
          'Still cheering for you!',
        ],
      MascotPhraseContext.shopBonuses => const [
          'Stock up on freezes to stay bulletproof!',
          'Double XP makes every rep count twice.',
          'Smart athletes always keep a spare freeze.',
          'Grab a boost before your next session!',
        ],
      MascotPhraseContext.shopCosmetics => const [
          'Tap any item to try it on first!',
          'Fresh frame, fresh energy in the league.',
          'Your style, your rules, your crystals.',
          'Show off your streak flair on the podium!',
        ],
      MascotPhraseContext.shopWardrobe => const [
          'Mix and match your unlocked look!',
          'Every piece here was earned by showing up.',
          'Ready for a new accent vibe today?',
          'Looking sharp, champ!',
        ],
      MascotPhraseContext.workoutHalfway => const [
          'Halfway there! Keep your rhythm!',
          '50% done — you look unstoppable!',
          'Middle mark passed. Breathe and push!',
          'Halfway through — finish strong!',
        ],
      MascotPhraseContext.workoutFinal => const [
          'Last exercise! Give it your best!',
          'Final push — victory is right ahead!',
          'One more round to seal the streak!',
          'Finish line in sight. Let us go!',
        ],
    };
  }

  return switch (context) {
    MascotPhraseContext.general => const [
        'Я рядом — жми на старт!',
        'Малые шаги строят большой стрик.',
        'Нажми на меня за зарядом бодрости!',
        'Регулярность важнее идеала.',
      ],
    MascotPhraseContext.welcome => const [
        'Рад видеть тебя здесь!',
        'Построим сильную привычку вместе.',
        'Две минуты сегодня запускают серию.',
        'Твой путь к стрику начинается!',
      ],
    MascotPhraseContext.ready => const [
        'Форма готова? Погнали!',
        'Отличный настрой — начинаем!',
        'Короткая сессия зажжёт огонёк.',
        'Размялись и вперёд!',
      ],
    MascotPhraseContext.victory => const [
        'Мощно! Отличная тренировка!',
        'Так тренируются чемпионы.',
        'Пламя стрика горит ярко!',
        'Гордись тем, что вышел на старт!',
      ],
    MascotPhraseContext.urgent => const [
        'Огоньку нужна быстрая искра!',
        'Две минуты спасут весь стрик.',
        'Держу за тебя лапы — успеешь!',
        'Не дадим пламени погаснуть!',
      ],
    MascotPhraseContext.freeze => const [
        'Спокойно! Заморозка на страже.',
        'Отдохни с умом и вернись сильнее.',
        'Стрик под надёжной защитой льда.',
        'Одна пауза не собьёт с пути!',
      ],
    MascotPhraseContext.sad => const [
        'Я скучал — начнём мягко заново.',
        'Любой камбэк начинается с одного шага.',
        'Без вины, только вперёд!',
        'Я всё равно болею за тебя!',
      ],
    MascotPhraseContext.shopBonuses => const [
        'Запас заморозок — спокойствие на весь сезон!',
        'Двойной опыт умножает каждую тренировку.',
        'Умный атлет всегда держит заморозку про запас.',
        'Бери буст перед следующим заходом!',
      ],
    MascotPhraseContext.shopCosmetics => const [
        'Нажми на предмет, чтобы примерить заранее!',
        'Свежая рамка выделит тебя в лиге.',
        'Твой стиль — твои правила и кристаллы.',
        'Покажи характер на подиуме дивизиона!',
      ],
    MascotPhraseContext.shopWardrobe => const [
        'Собирай свой образ из открытых вещей!',
        'Каждый предмет здесь заслужен делом.',
        'Сменим акцент под сегодняшнее настроение?',
        'Выглядишь отлично, чемпион!',
      ],
    MascotPhraseContext.workoutHalfway => const [
        'Половина пути позади! Держи темп!',
        'Уже 50% — ты идёшь мощно!',
        'Экватор пройден. Ровное дыхание!',
        'Полдела сделано — не сбавляй!',
      ],
    MascotPhraseContext.workoutFinal => const [
        'Последнее упражнение! Выложись!',
        'Финальный рывок — победа рядом!',
        'Ещё один раунд, и стрик в кармане!',
        'Финиш на горизонте. Погнали!',
      ],
  };
}
