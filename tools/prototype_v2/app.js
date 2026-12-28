/**
 * FitStreak v2.0 THROWAWAY UI PROTOTYPE (Issue #25)
 * Commercial-grade redesign: studio 3D mascot renders, zero Unicode emojis,
 * custom SF-style SVG icons, real course cover photography, clean user-facing copy.
 * Technical deep-link/flag overlays are OFF by default (toggle in simulator panel).
 */
(function () {
  const { icon, divisionBadge, mascotSvg, appIconSvg, monochromeIconSvg, avatarPhotoSvg } = window.FitStreakAssets;

  const VARIANTS = [
    {
      id: 'A',
      name: 'Editorial Bento',
      desc: 'Nike Training Club / Ladder: фото-обложки, живой маскот и чистая воронка',
    },
    {
      id: 'B',
      name: 'Companion-First',
      desc: 'Duolingo / Gentler Streak: маскот в центре, подиум Топ-3 и таблица Pro',
    },
    {
      id: 'C',
      name: 'Tactile Cockpit',
      desc: 'WHOOP / Hevy: верхняя телеметрия, сплит-док и HUD-виджеты',
    },
  ];

  const SURFACES = [
    { id: 'path', label: 'Путь' },
    { id: 'league', label: 'Лига' },
    { id: 'profile', label: 'Профиль' },
    { id: 'paywall', label: 'Пейволл Pro' },
    { id: 'widgets', label: 'Виджеты 2×2 / 4×2' },
    { id: 'icons', label: 'Скины иконки' },
  ];

  const MOODS = {
    welcome: {
      id: 'welcome',
      file: 'bear_welcome',
      label: 'Привет',
      title: 'Начни свой стрик',
      sub: '2 минуты сегодня — и мы запустим привычку',
      widgetStatus: 'Начни стрик',
      cta: 'Открыть',
      ctaStyle: 'primary',
      deepLink: 'fitstreak://home_widget',
      accent: 'var(--fs-primary)',
      pillClass: 'primary',
      pillText: 'ПЕРВЫЙ СТАРТ',
      streak: 0,
      freezes: 0,
      coach: 'Базовый темп: 1 круг · 6 мин',
      week: ['idle', 'idle', 'idle', 'idle', 'idle', 'idle', 'today'],
    },
    ready: {
      id: 'ready',
      file: 'bear_ready',
      label: 'Готов',
      title: 'День 8 · Спина и База',
      sub: 'Неделя 2 · 12 мин · +65 XP',
      widgetStatus: '12 дн. · отличный ритм',
      cta: 'Начать тренировку',
      ctaShort: 'Старт',
      ctaStyle: 'primary',
      deepLink: 'fitstreak://workout',
      accent: 'var(--fs-primary)',
      pillClass: 'primary',
      pillText: 'СЕГОДНЯ',
      streak: 12,
      freezes: 1,
      coach: 'Темп в норме · можно добавить круг',
      week: ['done', 'done', 'done', 'frozen', 'done', 'today', 'idle'],
    },
    victory: {
      id: 'victory',
      file: 'bear_victory',
      label: 'Победа',
      title: 'Тренировка закрыта!',
      sub: '+65 XP и редкий сундук: +18 кристаллов',
      widgetStatus: 'Цель дня закрыта',
      cta: 'Готово',
      ctaShort: 'Готово',
      ctaStyle: 'success',
      deepLink: 'fitstreak://home_widget',
      accent: 'var(--fs-success)',
      pillClass: 'success',
      pillText: 'ВЫПОЛНЕНО',
      streak: 13,
      freezes: 1,
      coach: 'Завтра лёгкое восстановление спины',
      week: ['done', 'done', 'done', 'frozen', 'done', 'done', 'idle'],
    },
    urgent: {
      id: 'urgent',
      file: 'bear_urgent',
      label: 'Вечер 19:00',
      title: 'Успей сохранить 12 дн.',
      sub: 'До конца дня хватит лёгкой 2-минутки',
      widgetStatus: 'Спаси стрик до 00:00',
      cta: 'Спасти · 2 мин',
      ctaShort: 'Спасти · 2м',
      ctaStyle: 'warning',
      deepLink: 'fitstreak://rescue',
      accent: 'var(--fs-warning)',
      pillClass: 'warning',
      pillText: 'ДО 00:00',
      streak: 12,
      freezes: 0,
      coach: 'Заморозок нет — поддержим 2-минуткой',
      week: ['done', 'done', 'done', 'frozen', 'done', 'today', 'idle'],
    },
    freeze: {
      id: 'freeze',
      file: 'bear_freeze',
      label: 'Заморозка',
      title: 'Заморозка спасла стрик',
      sub: 'Вчера сработал щит — закрепи результат',
      widgetStatus: 'Закрепи после щита',
      cta: 'Закрепить сегодня',
      ctaShort: 'Закрепить',
      ctaStyle: 'sky',
      deepLink: 'fitstreak://workout',
      accent: 'var(--fs-sky)',
      pillClass: 'sky',
      pillText: 'ЩИТ АКТИВЕН',
      streak: 12,
      freezes: 0,
      coach: 'В запасе 0/2 заморозок',
      week: ['done', 'done', 'done', 'done', 'frozen', 'today', 'idle'],
    },
    sad: {
      id: 'sad',
      file: 'bear_sad',
      label: 'Потеря (48ч)',
      title: 'Стрик на паузе',
      sub: 'Ещё 31 час, чтобы вернуть серию из 12 дн.',
      widgetStatus: 'Восстановить · 31 ч',
      cta: 'Вернуть стрик',
      ctaShort: 'Вернуть',
      ctaStyle: 'neutral',
      deepLink: 'fitstreak://repair',
      accent: '#64748B',
      pillClass: 'warning',
      pillText: 'ОСТАЛОСЬ 31 Ч',
      streak: 0,
      freezes: 0,
      coach: 'Восстановление доступно за 500 кристаллов',
      week: ['done', 'done', 'done', 'idle', 'idle', 'today', 'idle'],
    },
  };

  const ICON_SKINS = [
    { id: 'classic', name: 'Классика', tag: 'Основной', lockedInCommercial: false },
    { id: 'dark_athlete', name: 'Атлет', tag: 'Открыт', lockedInCommercial: false },
    { id: 'fire_streak', name: 'Огонь', tag: 'Стрик 7 дн.', lockedInCommercial: false },
    { id: 'gold_champion', name: 'Золото', tag: 'Pro', lockedInCommercial: true },
  ];

  const MATERIAL_PALETTES = [
    { id: 'sage', label: 'Sage', bg: '#26332A', fg: '#C8E6CE' },
    { id: 'ocean', label: 'Ocean', bg: '#1D2F3D', fg: '#BAE6FD' },
    { id: 'terracotta', label: 'Terra', bg: '#382521', fg: '#FECACA' },
    { id: 'lavender', label: 'Lavender', bg: '#2C263B', fg: '#DDD6FE' },
  ];

  const ICON_SHAPES = [
    { id: 'squircle', label: 'Squircle' },
    { id: 'circle', label: 'Circle' },
    { id: 'rounded', label: 'Rounded' },
  ];

  const LEAGUE_DIVISIONS = ['bronze', 'silver', 'gold', 'sapphire', 'diamond'];

  const LEAGUE_USERS = [
    { rank: 1, name: 'Анна Ковалёва', seed: 'anna', xp: 840, streak: 21, zone: 'promo', frame: 'gold', prize: 100 },
    { rank: 2, name: 'Максим Волков', seed: 'max', xp: 765, streak: 14, zone: 'promo', frame: 'crystal', prize: 60 },
    { rank: 3, name: 'Ольга Смирнова', seed: 'olga', xp: 690, streak: 9, zone: 'promo', frame: 'none', prize: 30 },
    { rank: 4, name: 'Дмитрий Романов', seed: 'dima', xp: 620, streak: 7, zone: 'promo', frame: 'none' },
    { rank: 5, name: 'Елена Морозова', seed: 'elena', xp: 580, streak: 11, zone: 'promo', frame: 'none' },
    { rank: 6, name: 'Павел (Вы)', seed: 'you', xp: 535, streak: 12, zone: 'safe', frame: 'gold', isMe: true },
    { rank: 26, name: 'Игорь Петров', seed: 'dima', xp: 45, streak: 1, zone: 'demo', frame: 'none' },
  ];

  const DAYS = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

  const params = new URLSearchParams(window.location.search);
  const state = {
    variant: VARIANTS.some((v) => v.id === params.get('variant')) ? params.get('variant') : 'A',
    surface: SURFACES.some((s) => s.id === params.get('surface')) ? params.get('surface') : 'path',
    mood: 'ready',
    flavor: 'rustore',
    billing: 'dormant',
    theme: document.querySelector('meta[name="color-scheme"]').content === 'light' ? 'light' : 'dark',
    showPodium: true,
    usePhoto: true,
    isGuest: true,
    showTechNotes: false,
    selectedPlan: 'yearly',
    selectedSkin: 'classic',
    profileSubTab: 'design',
    palette: 'sage',
    shape: 'squircle',
    crystals: 310,
    hiddenPhotos: {},
    modal: null,
    toast: null,
  };

  let toastTimer = null;

  function showToast(msg) {
    state.toast = msg;
    renderPhone();
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => {
      state.toast = null;
      renderPhone();
    }, 2400);
  }

  function syncUrl() {
    const url = new URL(window.location.href);
    url.searchParams.set('variant', state.variant);
    url.searchParams.set('surface', state.surface);
    window.history.replaceState({}, '', url);
  }

  function applyTheme(theme) {
    state.theme = theme;
    const meta = document.querySelector('meta[name="color-scheme"]');
    if (meta) meta.content = theme;
    try { localStorage.setItem('fitstreak-proto-scheme', theme); } catch {}
  }

  function getBillingFlags() {
    const billingEnabled = state.billing !== 'dormant';
    const offersLoaded = state.billing !== 'offers_error';
    const subscriptionIsPro = false;
    const hasProAccess = !billingEnabled || subscriptionIsPro;
    const adsSupported = state.flavor === 'googlePlay';
    const iconSkinsAllowed = state.flavor !== 'appGallery';
    return { billingEnabled, offersLoaded, subscriptionIsPro, hasProAccess, adsSupported, iconSkinsAllowed };
  }

  function getPrices() {
    if (state.flavor === 'googlePlay') {
      return { yearly: '$34.99', yearlySub: '$2.92/мес · выгода 63%', monthly: '$7.99', lifetime: '$69.99', currency: 'USD' };
    }
    return { yearly: '1 690 ₽', yearlySub: '141 ₽/мес · выгода 53%', monthly: '299 ₽', lifetime: '3 490 ₽', currency: 'RUB' };
  }

  function getPaywallPerks() {
    const { adsSupported } = getBillingFlags();
    const list = [
      { iconName: 'trophy', bg: 'rgba(245, 183, 49, 0.16)', fg: '#F5B731', title: 'Все 10 курсов и 60-дневная программа', sub: 'День 1 каждого курса доступен бесплатно' },
      { iconName: 'chart', bg: 'rgba(56, 189, 248, 0.16)', fg: '#38BDF8', title: 'Умный коуч и расширенная аналитика', sub: 'Автоподстройка нагрузки, тренды и прогноз стрика' },
      { iconName: 'layers', bg: 'rgba(167, 139, 250, 0.16)', fg: '#A78BFA', title: 'Конструктор кругов без ограничений', sub: 'До 20 упражнений из 83 и до 10 своих пресетов' },
      { iconName: 'shield', bg: 'rgba(16, 185, 129, 0.16)', fg: '#10B981', title: 'Защита стрика и золотой стиль', sub: '+2 заморозки и 1 починка в месяц, скин и рамка' },
    ];
    if (adsSupported) {
      list.push({ iconName: 'banAds', bg: 'rgba(255, 90, 54, 0.16)', fg: '#FF5A36', title: 'Никакой рекламы', sub: 'Чистый опыт без баннеров и видео-пауз' });
    }
    return list;
  }

  function avatarMarkup(user, size = 36, showFrame = true) {
    const isHidden = Boolean(state.hiddenPhotos[user.name]);
    const usePhoto = user.isMe ? state.usePhoto : !isHidden;
    const frameClass = showFrame
      ? (user.frame === 'gold' ? 'avatar-frame-gold' : user.frame === 'crystal' ? 'avatar-frame-crystal' : '')
      : '';
    if (usePhoto) {
      return `<div class="avatar-circle ${frameClass}" style="width:${size}px;height:${size}px">${avatarPhotoSvg(user.seed)}</div>`;
    }
    const initials = user.name.split(/\s+/).map((p) => p[0]).join('').slice(0, 2).toUpperCase();
    return `<div class="avatar-circle ${frameClass}" style="width:${size}px;height:${size}px;background:#334155;font-size:${Math.round(size * 0.36)}px">${initials}</div>`;
  }

  function weekStripHtml(moodObj, compact = false) {
    const iconSize = compact ? 10 : 13;
    return `
      <div class="week-strip ${compact ? 'compact' : ''}">
        ${moodObj.week.map((st, idx) => `
          <div class="week-day ${st}">
            <span>${DAYS[idx]}</span>
            <div class="week-dot">
              ${st === 'done' ? icon('check', iconSize, { color: '#FFFFFF', strokeWidth: 3 }) : st === 'frozen' ? icon('snowflake', iconSize, { color: 'currentColor', strokeWidth: 2.2 }) : st === 'today' ? '<span class="today-pip"></span>' : ''}
            </div>
          </div>
        `).join('')}
      </div>
    `;
  }

  function btnClassForMood(moodObj) {
    if (moodObj.ctaStyle === 'success') return 'success';
    if (moodObj.ctaStyle === 'warning') return 'warning';
    if (moodObj.ctaStyle === 'sky') return 'sky';
    if (moodObj.ctaStyle === 'neutral') return 'neutral';
    return '';
  }

  function statPillsRow(m) {
    return `
      <div class="row" style="gap:6px">
        <span class="pill primary">${icon('flame', 13, { color: 'var(--fs-primary)' })} ${m.streak}</span>
        <span class="pill sky">${icon('snowflake', 12, { color: 'var(--fs-sky)' })} ${m.freezes}/2</span>
        <span class="pill gold">${icon('gem', 12, { color: 'var(--pro-gold-text)' })} ${state.crystals}</span>
      </div>
    `;
  }

  function renderIconSkinCard(skin, variant, compact = false) {
    const { hasProAccess } = getBillingFlags();
    const isLocked = skin.lockedInCommercial && !hasProAccess;
    const isSelected = state.selectedSkin === skin.id;
    const sz = compact ? 52 : 60;
    return `
      <button type="button" class="app-icon-tile ${isSelected ? 'selected' : ''}" data-action="pick-skin" data-skin="${skin.id}" style="width:${compact ? '68px' : '74px'}">
        <span class="app-icon-shape ${state.shape}" style="width:${sz}px;height:${sz}px;${isLocked ? 'opacity:0.62' : ''}">
          ${appIconSvg(skin.id, variant)}
        </span>
        <span style="font-size:10.5px;font-weight:800;line-height:1.15;text-align:center">${skin.name}</span>
        <span class="tiny" style="font-size:9.5px;display:inline-flex;align-items:center;gap:2px;color:${isLocked ? 'var(--pro-gold-text)' : isSelected ? 'var(--fs-success)' : 'inherit'};opacity:${isSelected || isLocked ? 1 : 0.65}">
          ${isSelected ? `${icon('check', 10, { color: 'var(--fs-success)', strokeWidth: 3 })} Активен` : isLocked ? `${icon('lock', 9, { color: 'var(--pro-gold-text)' })} Pro` : skin.tag}
        </span>
      </button>
    `;
  }

  /* ───────────── PATH (A, B, C) ───────────── */
  function renderPathA() {
    const m = MOODS[state.mood];
    const milestones = [
      { d: 3, hit: m.streak >= 3 },
      { d: 7, hit: m.streak >= 7 },
      { d: 14, hit: m.streak >= 14, next: m.streak >= 7 && m.streak < 14 },
      { d: 30, hit: m.streak >= 30 },
      { d: 60, hit: m.streak >= 60 },
      { d: 100, hit: m.streak >= 100 },
    ];
    return `
      <div class="row between">
        <div>
          <div class="eyebrow">Понедельник · Неделя 2</div>
          <div style="font-size:22px;font-weight:900;letter-spacing:-0.03em">Сегодня</div>
        </div>
        ${statPillsRow(m)}
      </div>
      ${weekStripHtml(m)}
      <div class="photo-hero">
        <img class="photo-hero-bg" src="/assets/covers/personal_back_base.jpg" alt="Спина и База">
        <div class="photo-hero-scrim"></div>
        <div class="photo-hero-inner">
          <div class="row between">
            <span class="pill glass" style="border-color:color-mix(in srgb,${m.accent} 55%,transparent)">${m.pillText}</span>
            <button type="button" class="pill glass" style="cursor:pointer" data-toast="Выбор курса">Спина + База ${icon('chevronDown', 12, { color: '#F8FAFC' })}</button>
          </div>
          <div class="row" style="gap:10px;align-items:flex-end">
            <div class="col" style="flex:1;gap:4px">
              <div style="font-size:22px;font-weight:900;letter-spacing:-0.03em;line-height:1.12;color:#FFFFFF">${m.title}</div>
              <div style="font-size:12px;color:rgba(248,250,252,0.82)">${m.sub}</div>
              <div style="font-size:11px;color:rgba(248,250,252,0.68);margin-top:2px;font-weight:600">${m.coach}</div>
            </div>
            <div class="mascot-portrait-ring" style="width:86px;height:86px">${mascotSvg(m.id)}</div>
          </div>
          <div class="row" style="gap:8px">
            <button type="button" class="tactile-btn ${btnClassForMood(m)}" data-toast="Открываем тренировку">${icon('play', 14, { color: 'currentColor' })} ${m.cta}</button>
            <button type="button" class="tactile-btn neutral" style="width:52px;flex-shrink:0;--btn-bg:rgba(255,255,255,0.12);--btn-lip:rgba(0,0,0,0.45);--btn-fg:#FFFFFF;border-color:rgba(255,255,255,0.18)" data-toast="Предпросмотр упражнений" aria-label="Предпросмотр урока">${icon('eye', 18, { color: '#FFFFFF' })}</button>
          </div>
        </div>
      </div>
      <div class="bento row between">
        <div class="row" style="gap:10px">
          <div class="icon-tile" style="background:color-mix(in srgb,var(--fs-warning) 16%,transparent);color:var(--fs-warning)">${icon('bolt', 18)}</div>
          <div class="col" style="gap:1px">
            <strong style="font-size:13px">Быстрая 2-минутка</strong>
            <span class="tiny">Сохранит стрик без инвентаря</span>
          </div>
        </div>
        <button type="button" class="tactile-btn warning sm" style="width:auto" data-toast="Открыта 2-минутная тренировка">2 мин</button>
      </div>
      <div class="bento">
        <div class="row between" style="margin-bottom:4px;gap:6px">
          <span class="eyebrow" style="white-space:nowrap">Вехи стрика</span>
          <span class="tiny" style="white-space:nowrap;display:inline-flex;align-items:center;gap:4px">10–500 ${icon('gem', 11, { color: 'var(--pro-gold-text)' })}</span>
        </div>
        <div class="milestone-row">
          ${milestones.map((ms) => `<div class="milestone-node ${ms.hit ? 'hit' : ms.next ? 'next' : ''}"><span>${ms.d}</span>${ms.d} д</div>`).join('')}
        </div>
      </div>
    `;
  }

  function renderPathB() {
    const m = MOODS[state.mood];
    return `
      <div class="row between">
        <span style="font-size:17px;font-weight:900;letter-spacing:-0.02em">FitStreak</span>
        ${statPillsRow(m)}
      </div>
      <div class="bento hero" style="--hero-accent:${m.accent};text-align:center;padding:12px 14px 14px;background:linear-gradient(180deg,#1B1E27 0%,#151820 100%);border-color:color-mix(in srgb,${m.accent} 34%,rgba(255,255,255,0.09));color:#F8FAFC">
        <div style="display:inline-flex;align-items:center;gap:6px;background:rgba(255,255,255,0.08);border:1px solid rgba(255,255,255,0.12);border-radius:14px;padding:6px 12px;font-size:11.5px;font-weight:700;margin-bottom:6px;color:#F8FAFC">
          ${m.title}
        </div>
        <div class="mascot-box" style="width:176px;height:166px;margin:0 auto">${mascotSvg(m.id)}</div>
        <div style="font-size:11.5px;font-weight:600;color:rgba(248,250,252,0.72);margin-top:2px">${m.coach}</div>
      </div>
      <div style="display:grid;grid-template-columns:1.25fr 1fr;gap:10px">
        <div class="photo-hero" style="min-height:132px;padding:12px;border-radius:18px">
          <img class="photo-hero-bg" src="/assets/covers/personal_back_base.jpg" alt="Спина и База">
          <div class="photo-hero-scrim" style="background:linear-gradient(180deg,rgba(11,13,17,0.35),rgba(11,13,17,0.92))"></div>
          <div class="photo-hero-inner" style="justify-content:space-between;height:100%">
            <div>
              <div style="font-size:9.5px;font-weight:800;letter-spacing:0.06em;color:rgba(248,250,252,0.75)">ДЕНЬ 8 ИЗ 24</div>
              <div style="font-size:15.5px;font-weight:900;margin-top:2px;color:#FFF">Спина + База</div>
            </div>
            <button type="button" class="tactile-btn sm ${btnClassForMood(m)}" data-toast="Запуск тренировки">${m.ctaShort || m.cta}</button>
          </div>
        </div>
        <div class="col" style="gap:9px">
          <div class="bento" style="padding:10px">
            <div class="eyebrow" style="margin-bottom:6px">Неделя</div>
            <div style="display:flex;gap:3px;justify-content:space-between">${m.week.map((st, i) => `<span style="width:18px;height:18px;border-radius:6px;display:grid;place-items:center;font-size:9px;font-weight:800;background:${st === 'done' ? 'var(--fs-success)' : st === 'frozen' ? 'var(--fs-sky)' : st === 'today' ? 'var(--fs-primary)' : 'var(--surface-2)'};color:${st === 'idle' ? 'var(--text-3)' : '#FFF'}">${DAYS[i][0]}</span>`).join('')}</div>
          </div>
          <button type="button" class="tactile-btn warning sm" style="height:44px" data-toast="Открыта 2-минутная тренировка">${icon('bolt', 13, { color: 'currentColor' })}<span>Спасти · 2м</span></button>
        </div>
      </div>
      <div class="row between" style="margin-top:2px">
        <span class="eyebrow">Программы</span>
        <span class="tiny" style="font-weight:700;color:var(--fs-primary)">Все 10</span>
      </div>
      <div class="row" style="overflow-x:auto;gap:8px;padding-bottom:4px;scrollbar-width:none">
        <div class="course-cover-card"><img src="/assets/covers/get_in_shape.jpg" alt="60 дней Форма"><div><strong style="font-size:12.5px">60 дней · Форма</strong><div style="font-size:10px;color:rgba(248,250,252,0.78)">День 1 бесплатно</div></div></div>
        <div class="course-cover-card"><img src="/assets/covers/morning_charge.jpg" alt="Утренняя зарядка"><div><strong style="font-size:12.5px">Утренняя зарядка</strong><div style="font-size:10px;color:rgba(248,250,252,0.78)">7 мин · бодрость</div></div></div>
        <div class="course-cover-card"><img src="/assets/covers/calisthenics_pro.jpg" alt="Калистеника"><div><strong style="font-size:12.5px">Калистеника</strong><div style="font-size:10px;color:rgba(248,250,252,0.78)">Сила со своим весом</div></div></div>
      </div>
    `;
  }

  function renderPathC() {
    const m = MOODS[state.mood];
    return `
      <div class="bento hero" style="--hero-accent:${m.accent};padding:13px;background:linear-gradient(155deg,#1C202A 0%,#151820 100%);color:#F8FAFC;border-color:rgba(255,255,255,0.1)">
        <div class="row between" style="gap:10px;margin-bottom:10px">
          <div class="row" style="gap:10px">
            <div class="mascot-portrait-ring" style="width:62px;height:62px">${mascotSvg(m.id)}</div>
            <div>
              <div style="font-size:9.5px;font-weight:800;letter-spacing:0.08em;color:rgba(248,250,252,0.56)">ТЕКУЩИЙ РИТМ</div>
              <div style="font-size:21px;font-weight:900;letter-spacing:-0.03em;display:flex;align-items:center;gap:5px">${icon('flame', 19, { color: 'var(--fs-primary)' })} ${m.streak} <span style="font-size:12px;color:rgba(248,250,252,0.68);font-weight:700">дн.</span></div>
              <div style="font-size:10.5px;color:rgba(248,250,252,0.72);font-weight:600">${m.pillText}</div>
            </div>
          </div>
          <div class="col" style="align-items:flex-end;gap:5px">
            <span class="pill glass" style="color:var(--fs-gold)">${icon('gem', 12, { color: 'var(--fs-gold)' })} ${state.crystals}</span>
            <span class="pill glass" style="color:var(--fs-sky)">${icon('snowflake', 12, { color: 'var(--fs-sky)' })} ${m.freezes}/2</span>
          </div>
        </div>
        ${weekStripHtml(m)}
      </div>
      <div style="display:grid;grid-template-columns:1.85fr 1fr;gap:8px">
        <button type="button" class="tactile-btn ${btnClassForMood(m)}" style="height:88px;flex-direction:column;gap:4px;text-align:center" data-toast="Старт тренировки">
          <span style="font-size:15.5px;font-weight:900;display:inline-flex;align-items:center;gap:6px">${icon('play', 14, { color: 'currentColor' })}${m.ctaShort || m.cta}</span>
          <span style="font-size:10.5px;opacity:0.9;font-weight:600">Спина + База · День 8 · 12 мин</span>
        </button>
        <button type="button" class="tactile-btn warning" style="height:88px;flex-direction:column;gap:3px;padding:0 8px" data-toast="Открыта 2-минутная тренировка">
          <span style="font-size:15px;display:inline-flex;align-items:center;gap:4px">${icon('bolt', 14, { color: 'currentColor' })}<span>2 мин</span></span>
          <span style="font-size:10px;font-weight:700">Спасение</span>
        </button>
      </div>
      <div class="grid-2">
        <div class="bento" style="padding:12px">
          <div class="eyebrow">Сундук дня</div>
          <div style="font-size:16px;font-weight:900;margin-top:4px">2 / 3 квеста</div>
          <div class="tiny" style="display:inline-flex;align-items:center;gap:3px">Ещё 1 до награды ${icon('gem', 10, { color: 'var(--pro-gold-text)' })}</div>
          <div class="bar-track" style="margin-top:8px"><div class="bar-fill" style="width:66%;--bar-color:var(--fs-gold)"></div></div>
        </div>
        <div class="bento" style="padding:12px">
          <div class="eyebrow">Умный коуч</div>
          <div style="font-size:14px;font-weight:800;margin-top:4px">Комфортный темп</div>
          <div class="tiny" style="margin-top:2px">${m.coach}</div>
        </div>
      </div>
      <div class="course-cover-card" style="height:98px;min-width:100%">
        <img src="/assets/covers/personal_back_base.jpg" alt="Спина и База">
        <div style="display:flex;justify-content:space-between;align-items:flex-end;width:100%">
          <div>
            <div style="font-size:10px;font-weight:800;color:rgba(248,250,252,0.72);letter-spacing:0.06em">АКТИВНЫЙ КУРС</div>
            <strong style="font-size:14.5px">Спина + База · 8 / 24</strong>
          </div>
          <span class="pill glass" style="font-size:10px">33%</span>
        </div>
      </div>
    `;
  }

  /* ───────────── LEAGUE (A, B, C) ───────────── */
  function podiumBlock() {
    const [u1, u2, u3] = LEAGUE_USERS;
    return `
      <div class="bento hero" style="--hero-accent:var(--fs-gold);padding:13px">
        <div class="row between">
          <span class="eyebrow" style="color:var(--pro-gold-text);display:inline-flex;align-items:center;gap:4px">${icon('trophy', 12, { color: 'var(--pro-gold-text)' })} Итоги недели</span>
          <span class="pill gold" style="font-size:10px">100 / 60 / 30 ${icon('gem', 10, { color: 'var(--pro-gold-text)' })}</span>
        </div>
        <div class="podium">
          <div class="podium-step">
            ${avatarMarkup(u2, 42)}
            <span style="font-size:10.5px;font-weight:800">${u2.name.split(' ')[0]}</span>
            <div class="podium-plinth" style="background:color-mix(in srgb,#94A3B8 18%,var(--surface))">
              <span style="display:inline-flex;align-items:center;gap:3px">2 · 60 ${icon('gem', 10, { color: 'var(--text-2)' })}</span>
              <span class="tiny">${u2.xp} XP</span>
            </div>
          </div>
          <div class="podium-step">
            <span style="color:var(--pro-gold-text)">${icon('crown', 18, { color: 'var(--pro-gold-text)' })}</span>
            ${avatarMarkup(u1, 52)}
            <span style="font-size:11px;font-weight:900">${u1.name.split(' ')[0]}</span>
            <div class="podium-plinth" style="background:color-mix(in srgb,var(--fs-gold) 22%,var(--surface));padding:13px 4px">
              <span style="display:inline-flex;align-items:center;gap:3px;color:var(--pro-gold-text)">1 · 100 ${icon('gem', 10, { color: 'var(--pro-gold-text)' })}</span>
              <span class="tiny">${u1.xp} XP</span>
            </div>
          </div>
          <div class="podium-step">
            ${avatarMarkup(u3, 40)}
            <span style="font-size:10.5px;font-weight:800">${u3.name.split(' ')[0]}</span>
            <div class="podium-plinth" style="background:color-mix(in srgb,#CD7F32 20%,var(--surface))">
              <span style="display:inline-flex;align-items:center;gap:3px">3 · 30 ${icon('gem', 10, { color: '#D98A4E' })}</span>
              <span class="tiny">${u3.xp} XP</span>
            </div>
          </div>
        </div>
      </div>
    `;
  }

  function leagueListRows(showGapBar = false) {
    return LEAGUE_USERS.map((u) => `
      <div class="league-row ${u.isMe ? 'me' : ''} ${u.zone === 'promo' ? 'promo' : u.zone === 'demo' ? 'demo' : ''}">
        <span style="width:20px;font-weight:900;color:${u.rank <= 3 ? 'var(--pro-gold-text)' : 'var(--text-3)'}">${u.rank}</span>
        ${avatarMarkup(u, 36)}
        <div class="col" style="flex:1;gap:2px;min-width:0">
          <div class="row between">
            <strong style="font-size:12.5px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${u.name}</strong>
            <span style="font-weight:900;font-size:12px;flex-shrink:0">${u.xp} XP</span>
          </div>
          <div class="row between">
            <span class="tiny" style="display:inline-flex;align-items:center;gap:4px">
              ${icon('flame', 10, { color: 'var(--fs-primary)' })} ${u.streak} дн.
              ·
              ${u.zone === 'promo' ? `<span style="color:var(--fs-success);display:inline-flex;align-items:center;gap:2px">${icon('arrowUp', 10, { color: 'var(--fs-success)' })} Топ-5</span>` : u.zone === 'demo' ? `<span style="color:var(--fs-danger);display:inline-flex;align-items:center;gap:2px">${icon('arrowDown', 10, { color: 'var(--fs-danger)' })} Вылет</span>` : 'В зоне сохранения'}
            </span>
            ${!u.isMe ? `<button type="button" style="border:0;background:transparent;color:var(--text-3);cursor:pointer;padding:2px;display:grid;place-items:center" data-action="ugc-menu" data-user="${u.name}" aria-label="Действия для ${u.name}">${icon('moreHorizontal', 14)}</button>` : ''}
          </div>
          ${showGapBar ? `<div class="bar-track" style="height:4px;margin-top:2px"><div class="bar-fill" style="width:${Math.round((u.xp / 840) * 100)}%;--bar-color:${u.isMe ? 'var(--fs-primary)' : u.zone === 'promo' ? 'var(--fs-success)' : 'var(--text-3)'}"></div></div>` : ''}
        </div>
      </div>
    `).join('');
  }

  function renderLeague(variant) {
    const header = `
      <div class="row between">
        <div class="row" style="gap:10px">
          ${divisionBadge('gold', 34)}
          <div>
            <div class="eyebrow">30 участников</div>
            <div style="font-size:19px;font-weight:900;letter-spacing:-0.02em">Золотая лига</div>
          </div>
        </div>
        <span class="pill warning">${icon('clock', 12, { color: 'currentColor' })} 2 д 14 ч</span>
      </div>
    `;

    if (variant === 'A') {
      return `
        ${header}
        <div class="bento" style="padding:11px 12px">
          <div class="row between" style="margin-bottom:8px">
            ${LEAGUE_DIVISIONS.map((d) => `<span style="opacity:${d === 'gold' ? 1 : 0.42};transform:${d === 'gold' ? 'scale(1.16)' : 'scale(0.94)'}">${divisionBadge(d, 22)}</span>`).join('')}
          </div>
          <div class="bar-track"><div class="bar-fill" style="width:60%;--bar-color:var(--fs-gold)"></div></div>
        </div>
        ${state.showPodium ? podiumBlock() : ''}
        <div class="col" style="gap:6px">${leagueListRows(false)}</div>
      `;
    }

    if (variant === 'B') {
      return `
        ${header}
        ${podiumBlock()}
        <div class="bento row" style="padding:9px 12px;gap:10px;background:linear-gradient(90deg,#1A1E27,var(--surface))">
          <div class="mascot-portrait-ring" style="width:46px;height:46px">${mascotSvg(state.mood === 'sad' ? 'urgent' : 'victory')}</div>
          <div class="col" style="flex:1;gap:1px">
            <strong style="font-size:12.5px">Ещё 45 XP до зоны повышения</strong>
            <span class="tiny">Одна тренировка выведет вас в Топ-5</span>
          </div>
        </div>
        <div class="col" style="gap:6px">${leagueListRows(true)}</div>
      `;
    }

    return `
      ${header}
      <div class="bento" style="padding:11px 12px">
        <div class="row between" style="margin-bottom:7px"><span class="eyebrow">Зоны дивизиона</span><span class="tiny">Топ-5 повышение · 5 вылет</span></div>
        <div style="display:grid;grid-template-columns:1fr 2fr 1fr;gap:3px;height:8px;border-radius:999px;overflow:hidden">
          <div style="background:var(--fs-success)"></div>
          <div style="background:var(--surface-2);border:1px solid var(--border)"></div>
          <div style="background:var(--fs-danger)"></div>
        </div>
        <div class="row between" style="margin-top:7px"><span class="tiny">Ваше место: #6 · 535 XP</span><span class="pill primary" style="font-size:9.5px">−45 XP до Топ-5</span></div>
      </div>
      ${state.showPodium ? podiumBlock() : ''}
      <div class="col" style="gap:5px">${leagueListRows(true)}</div>
    `;
  }

  /* ───────────── PROFILE (A, B, C) ───────────── */
  function avatarWithXpRing(me, size = 72) {
    const r = (size / 2) + 4;
    const dim = (r + 3) * 2;
    const circ = 2 * Math.PI * r;
    const offset = circ * (1 - 0.68);
    return `
      <div style="position:relative;width:${dim}px;height:${dim}px;display:grid;place-items:center;flex-shrink:0">
        <svg width="${dim}" height="${dim}" viewBox="0 0 ${dim} ${dim}" style="position:absolute;inset:0;transform:rotate(-90deg)" aria-hidden="true">
          <circle cx="${dim / 2}" cy="${dim / 2}" r="${r}" fill="none" stroke="var(--surface-2)" stroke-width="4"/>
          <circle cx="${dim / 2}" cy="${dim / 2}" r="${r}" fill="none" stroke="var(--fs-primary)" stroke-width="4" stroke-linecap="round" stroke-dasharray="${circ.toFixed(1)}" stroke-dashoffset="${offset.toFixed(1)}"/>
        </svg>
        ${avatarMarkup(me, size, false)}
        <span style="position:absolute;bottom:-3px;background:var(--surface);border:1.5px solid var(--fs-primary);border-radius:999px;font-size:9.5px;padding:1px 6px;font-weight:900;color:var(--text)">Ур. 9</span>
      </div>
    `;
  }

  function renderProfile(variant) {
    const { iconSkinsAllowed, hasProAccess } = getBillingFlags();
    const me = LEAGUE_USERS.find((u) => u.isMe);

    const skinsBlock = iconSkinsAllowed
      ? `
        <div class="bento">
          <div class="row between" style="margin-bottom:10px">
            <strong style="font-size:13px">Иконка приложения</strong>
            <button type="button" style="border:0;background:transparent;color:var(--fs-primary);font-size:11.5px;font-weight:800;cursor:pointer;display:inline-flex;align-items:center;gap:2px" data-surface-jump="icons">Все 4 ${icon('chevronRight', 13, { color: 'var(--fs-primary)' })}</button>
          </div>
          <div class="row between" style="overflow-x:auto;gap:6px;scrollbar-width:none">
            ${ICON_SKINS.map((sk) => renderIconSkinCard(sk, variant, true)).join('')}
          </div>
        </div>
      `
      : '';

    const settingsList = `
      <div class="settings-group">
        <button type="button" class="settings-row" data-surface-jump="widgets">
          <div class="icon-tile" style="background:rgba(255,90,54,0.14);color:var(--fs-primary)">${icon('grid', 17)}</div>
          <div class="col" style="flex:1;gap:1px">
            <strong style="font-size:13px">Виджеты рабочего стола</strong>
            <span class="tiny">Форматы 2×2 и 4×2 с маскотом</span>
          </div>
          ${icon('chevronRight', 16, { color: 'var(--text-3)' })}
        </button>
        <button type="button" class="settings-row" data-action="toggle-photo">
          <div class="icon-tile" style="background:rgba(56,189,248,0.14);color:var(--fs-sky)">${icon('camera', 17)}</div>
          <div class="col" style="flex:1;gap:1px">
            <strong style="font-size:13px">Фото профиля</strong>
            <span class="tiny">${state.usePhoto ? 'Загружено своё фото' : 'Показаны инициалы'}</span>
          </div>
          ${icon('chevronRight', 16, { color: 'var(--text-3)' })}
        </button>
        <button type="button" class="settings-row" data-surface-jump="paywall">
          <div class="icon-tile" style="background:rgba(245,183,49,0.16);color:var(--pro-gold-text)">${icon('crown', 17)}</div>
          <div class="col" style="flex:1;gap:1px">
            <strong style="font-size:13px">FitStreak Pro</strong>
            <span class="tiny">${hasProAccess ? 'Все функции открыты бесплатно' : '10 курсов, коуч и защита стрика'}</span>
          </div>
          ${icon('chevronRight', 16, { color: 'var(--text-3)' })}
        </button>
      </div>
    `;

    const guestBanner = state.isGuest
      ? `
        <div class="bento" style="border-color:color-mix(in srgb,var(--fs-sky) 40%,var(--border));background:color-mix(in srgb,var(--fs-sky) 9%,var(--surface))">
          <div class="row between" style="gap:10px">
            <div class="row" style="gap:9px">
              <div class="icon-tile" style="background:rgba(56,189,248,0.18);color:var(--fs-sky)">${icon('mail', 16)}</div>
              <div class="col" style="gap:1px">
                <strong style="font-size:12.5px">Сохраните прогресс</strong>
                <span class="tiny">Привяжите Email, чтобы не потерять стрик</span>
              </div>
            </div>
            <button type="button" class="tactile-btn sky sm" style="width:auto" data-toast="Открыто окно привязки Email">Войти</button>
          </div>
        </div>
      `
      : `<div class="pill success" style="align-self:flex-start">${icon('checkCircle', 12, { color: 'currentColor' })} Email привязан</div>`;

    if (variant === 'A') {
      return `
        <div class="bento hero" style="--hero-accent:var(--fs-primary)">
          <div class="row" style="gap:14px">
            ${avatarWithXpRing(me, 68)}
            <div class="col" style="flex:1;gap:5px">
              <strong style="font-size:19px;letter-spacing:-0.02em">Павел Кочерга</strong>
              <div class="row wrap" style="gap:5px">
                <span class="pill gold">${hasProAccess ? 'Все функции' : 'Базовый'}</span>
                <span class="pill" style="gap:4px">${divisionBadge('gold', 14)} Золото</span>
              </div>
              <div class="bar-track" style="margin-top:3px"><div class="bar-fill" style="width:68%"></div></div>
              <span class="tiny">340 / 500 XP до уровня 10</span>
            </div>
          </div>
        </div>
        ${guestBanner}
        <div class="grid-2">
          <div class="bento"><div class="eyebrow">Стрик</div><div style="font-size:20px;font-weight:900;display:flex;align-items:center;gap:5px;margin-top:2px">${icon('flame', 18, { color: 'var(--fs-primary)' })} 12 дн.</div></div>
          <div class="bento"><div class="eyebrow">Кристаллы</div><div style="font-size:20px;font-weight:900;display:flex;align-items:center;gap:5px;margin-top:2px">${icon('gem', 17, { color: 'var(--pro-gold-text)' })} ${state.crystals}</div></div>
        </div>
        ${settingsList}
        ${skinsBlock}
      `;
    }

    if (variant === 'B') {
      return `
        <div class="bento hero" style="--hero-accent:var(--fs-gold);text-align:center;display:flex;flex-direction:column;align-items:center;gap:8px">
          ${avatarWithXpRing(me, 84)}
          <strong style="font-size:19px;letter-spacing:-0.02em">Павел Кочерга</strong>
          <div class="row" style="gap:6px"><span class="pill gold">${icon('crown', 11, { color: 'var(--pro-gold-text)' })} Золотая рамка</span><span class="pill">${divisionBadge('gold', 14)} Золото</span></div>
          <div class="row" style="gap:6px;width:100%;margin-top:4px">
            <button type="button" class="ctrl-chip" style="flex:1;justify-content:center" aria-pressed="${state.profileSubTab === 'stats'}" data-profile-subtab="stats">Сводка</button>
            <button type="button" class="ctrl-chip" style="flex:1;justify-content:center" aria-pressed="${state.profileSubTab === 'design'}" data-profile-subtab="design">Стиль</button>
            <button type="button" class="ctrl-chip" style="flex:1;justify-content:center" aria-pressed="${state.profileSubTab === 'settings'}" data-profile-subtab="settings">Аккаунт</button>
          </div>
        </div>
        ${state.profileSubTab === 'design' ? `
          ${skinsBlock}
          ${settingsList}
        ` : state.profileSubTab === 'stats' ? `
          <div class="grid-3">
            <div class="bento" style="text-align:center;padding:11px"><strong style="font-size:18px">12</strong><div class="tiny">стрик</div></div>
            <div class="bento" style="text-align:center;padding:11px"><strong style="font-size:18px">42</strong><div class="tiny">трен.</div></div>
            <div class="bento" style="text-align:center;padding:11px"><strong style="font-size:18px">${state.crystals}</strong><div class="tiny">крист.</div></div>
          </div>
          <div class="bento"><div class="eyebrow">Ощущение нагрузки</div><div class="muted" style="margin-top:4px">Последние 10 тренировок: 3 легко · 6 в норме · 1 тяжело</div></div>
        ` : `
          ${guestBanner}
          <div class="settings-group">
            <div class="settings-row"><span class="muted" style="flex:1">Оформление</span><strong style="font-size:12.5px">${state.theme === 'dark' ? 'Тёмная тема' : 'Светлая тема'}</strong></div>
            <div class="settings-row"><span class="muted" style="flex:1">Защита данных</span><span class="pill success">${icon('shield', 11, { color: 'currentColor' })} Зашифровано</span></div>
          </div>
        `}
      `;
    }

    return `
      <div class="bento row between" style="padding:12px">
        <div class="row" style="gap:11px">
          ${avatarMarkup(me, 48)}
          <div>
            <strong style="font-size:15.5px">Павел Кочерга</strong>
            <div class="tiny">${state.isGuest ? 'Гостевой доступ' : 'Email подтверждён'} · Уровень 9</div>
          </div>
        </div>
        <button type="button" class="tactile-btn neutral sm" style="width:auto" data-action="toggle-photo">${icon('camera', 13)} Фото</button>
      </div>
      ${guestBanner}
      <div class="grid-3">
        <div class="bento" style="padding:10px"><div class="eyebrow">Стрик</div><strong style="font-size:16px">12 дн.</strong></div>
        <div class="bento" style="padding:10px"><div class="eyebrow">Баланс</div><strong style="font-size:16px">${state.crystals}</strong></div>
        <div class="bento" style="padding:10px"><div class="eyebrow">Щиты</div><strong style="font-size:16px">${MOODS[state.mood].freezes}/2</strong></div>
      </div>
      ${skinsBlock}
      ${settingsList}
    `;
  }

  /* ───────────── PAYWALL (A, B, C) ───────────── */
  function renderPaywall(variant) {
    const flags = getBillingFlags();
    const prices = getPrices();
    const perks = getPaywallPerks();

    const statusBanner = state.showTechNotes && !flags.billingEnabled
      ? `<div class="pill success" style="width:100%;justify-content:center">BILLING_ENABLED=false · hasProAccess=true</div>`
      : !flags.offersLoaded
        ? `<div class="pill warning" style="width:100%;justify-content:center">Не удалось загрузить цены из магазина</div>`
        : '';

    const ctaDisabled = flags.billingEnabled && !flags.offersLoaded;
    const ctaText = !flags.billingEnabled
      ? 'Открыто бесплатно в этой версии'
      : !flags.offersLoaded
        ? 'Повторить загрузку цен'
        : state.selectedPlan === 'yearly'
          ? `Попробовать 7 дней за 0`
          : state.selectedPlan === 'monthly'
            ? `Оформить за ${prices.monthly}/мес`
            : `Получить навсегда за ${prices.lifetime}`;

    const planCards = [
      { id: 'yearly', title: 'Год · 7 дней бесплатно', price: flags.offersLoaded ? prices.yearly : '—', sub: flags.offersLoaded ? prices.yearlySub : 'Ожидание ответа магазина', badge: 'ВЫГОДНО' },
      { id: 'monthly', title: 'Месяц', price: flags.offersLoaded ? prices.monthly : '—', sub: 'Отмена в любой момент' },
      { id: 'lifetime', title: 'Навсегда', price: flags.offersLoaded ? prices.lifetime : '—', sub: 'Разовый платёж без продлений' },
    ];

    const trialTimeline = `
      <div class="bento elevated" style="padding:12px 13px">
        <div class="timeline">
          <div class="tl-item"><span class="tl-dot active">${icon('lock', 11)}</span><div><strong style="font-size:12px">Сегодня — 0 ${prices.currency === 'USD' ? '$' : '₽'}</strong><div class="tiny">Полный доступ ко всем 10 курсам и коучу</div></div></div>
          <div class="tl-item"><span class="tl-dot">${icon('bell', 11)}</span><div><strong style="font-size:12px">День 5 — напомним заранее</strong><div class="tiny">Уведомление за 2 дня до окончания триала</div></div></div>
          <div class="tl-item"><span class="tl-dot">${icon('check', 11)}</span><div><strong style="font-size:12px">День 7 — старт подписки</strong><div class="tiny">Отмена в один клик в магазине приложений</div></div></div>
        </div>
      </div>
    `;

    if (variant === 'A') {
      return `
        ${statusBanner}
        <div class="bento hero" style="--hero-accent:var(--fs-gold);text-align:center;padding:16px 14px;background:radial-gradient(circle at 50% 0%,rgba(245,183,49,0.22),transparent 62%),#161922;color:#F8FAFC">
          <div class="mascot-portrait-ring" style="width:82px;height:82px;margin:0 auto 10px;border-color:rgba(245,183,49,0.65);box-shadow:0 0 28px rgba(245,183,49,0.28)">${mascotSvg('victory')}</div>
          <div style="font-size:21px;font-weight:900;letter-spacing:-0.03em">FitStreak <span style="color:var(--fs-gold)">Pro</span></div>
          <div style="font-size:12px;color:rgba(248,250,252,0.75);margin-top:3px">Больше прогресса без ограничений по привычкам</div>
        </div>
        <div class="bento col" style="gap:10px">
          ${perks.map((p) => `
            <div class="row" style="align-items:flex-start;gap:10px">
              <div class="icon-tile" style="width:32px;height:32px;background:${p.bg};color:${p.fg}">${icon(p.iconName, 16)}</div>
              <div><strong style="font-size:12.5px">${p.title}</strong><div class="tiny">${p.sub}</div></div>
            </div>
          `).join('')}
        </div>
        <div class="col" style="gap:7px">
          ${planCards.map((pl) => `
            <div class="plan-card ${state.selectedPlan === pl.id ? 'selected' : ''}" data-action="pick-plan" data-plan="${pl.id}">
              <div class="row between" style="gap:8px">
                <div class="row" style="gap:9px">
                  <span class="radio-dot"></span>
                  <div>
                    <div class="row" style="gap:6px"><strong style="font-size:12.5px">${pl.title}</strong>${pl.badge ? `<span class="pill gold" style="font-size:9px;padding:1px 6px">${pl.badge}</span>` : ''}</div>
                    <div class="tiny">${pl.sub}</div>
                  </div>
                </div>
                <strong style="font-size:14.5px;flex-shrink:0">${pl.price}</strong>
              </div>
            </div>
          `).join('')}
        </div>
        <button type="button" class="tactile-btn gold" ${ctaDisabled ? 'disabled' : ''} data-toast="Оформление: ${state.selectedPlan}">${ctaText}</button>
        <div class="tiny" style="text-align:center">Восстановить покупки · Условия · Конфиденциальность</div>
      `;
    }

    if (variant === 'B') {
      return `
        ${statusBanner}
        <div class="row between">
          <div><div class="eyebrow">Сравнение тарифов</div><div style="font-size:20px;font-weight:900">Free и <span style="color:var(--pro-gold-text)">Pro</span></div></div>
          <div class="mascot-portrait-ring" style="width:52px;height:52px;border-color:rgba(245,183,49,0.55)">${mascotSvg('victory')}</div>
        </div>
        <div class="bento" style="padding:10px 12px">
          <table class="cmp-table">
            <thead><tr><th>Возможность</th><th>Free</th><th>Pro</th></tr></thead>
            <tbody>
              <tr><td>Курсы (10 шт.)</td><td>4 + День 1</td><td>Все 10 полностью</td></tr>
              <tr><td>Умный коуч</td><td>Базовый</td><td>Авто-план</td></tr>
              <tr><td>Свои круги</td><td>1 · до 3 упр.</td><td>10 · до 20 упр.</td></tr>
              <tr><td>Лиги и база</td><td>Доступно</td><td>Доступно</td></tr>
              <tr><td>Защита стрика</td><td>Кристаллы</td><td>+2 щита и 1 починка</td></tr>
              <tr><td>Золотой скин</td><td>—</td><td>Включён</td></tr>
              ${flags.adsSupported ? '<tr><td>Реклама</td><td>Есть</td><td>Нет</td></tr>' : ''}
            </tbody>
          </table>
        </div>
        ${trialTimeline}
        <div class="grid-3">
          ${planCards.map((pl) => `
            <div class="plan-card ${state.selectedPlan === pl.id ? 'selected' : ''}" style="text-align:center;padding:9px 6px" data-action="pick-plan" data-plan="${pl.id}">
              <div class="eyebrow" style="font-size:9px;color:${pl.id === 'yearly' ? 'var(--pro-gold-text)' : 'var(--text-3)'}">${pl.id === 'yearly' ? 'ГОД' : pl.id === 'monthly' ? 'МЕСЯЦ' : 'НАВСЕГДА'}</div>
              <div style="font-size:14.5px;font-weight:900;margin:4px 0">${pl.price}</div>
              <div class="tiny" style="font-size:9px">${pl.id === 'yearly' ? '7 дн. бесплатно' : 'без привязки'}</div>
            </div>
          `).join('')}
        </div>
        <button type="button" class="tactile-btn gold" ${ctaDisabled ? 'disabled' : ''} data-toast="Оформление: ${state.selectedPlan}">${ctaText}</button>
      `;
    }

    return `
      ${statusBanner}
      <div class="row between">
        <div>
          <div class="eyebrow">FitStreak Pro</div>
          <div style="font-size:21px;font-weight:900;letter-spacing:-0.03em">Ускорьте прогресс</div>
        </div>
        <div class="mascot-portrait-ring" style="width:56px;height:56px;border-color:rgba(245,183,49,0.55)">${mascotSvg('victory')}</div>
      </div>
      <div class="row wrap" style="gap:6px">
        ${perks.map((p) => `<span class="pill" style="font-size:10.5px">${icon(p.iconName, 12, { color: p.fg })} ${p.title.split(' и ')[0]}</span>`).join('')}
      </div>
      ${trialTimeline}
      <div class="bento hero" style="--hero-accent:var(--fs-gold)" data-action="pick-plan" data-plan="yearly">
        <div class="row between">
          <span class="pill gold">ГОД · 7 ДН. ТРИАЛ</span>
          <strong style="font-size:20px">${flags.offersLoaded ? prices.yearly : '—'}</strong>
        </div>
        <div class="muted" style="margin-top:6px">${flags.offersLoaded ? prices.yearlySub : 'Ожидание ответа магазина'}</div>
        <button type="button" class="tactile-btn gold" style="margin-top:12px" ${ctaDisabled ? 'disabled' : ''} data-toast="Оформление: yearly">${ctaText}</button>
      </div>
      <div class="grid-2">
        <div class="plan-card ${state.selectedPlan === 'monthly' ? 'selected' : ''}" data-action="pick-plan" data-plan="monthly">
          <div class="eyebrow">Месяц</div>
          <strong style="font-size:17px">${flags.offersLoaded ? prices.monthly : '—'}</strong>
          <div class="tiny">Без обязательств</div>
        </div>
        <div class="plan-card ${state.selectedPlan === 'lifetime' ? 'selected' : ''}" data-action="pick-plan" data-plan="lifetime">
          <div class="eyebrow">Навсегда</div>
          <strong style="font-size:17px">${flags.offersLoaded ? prices.lifetime : '—'}</strong>
          <div class="tiny">Один раз</div>
        </div>
      </div>
    `;
  }

  /* ───────────── LIVE WIDGETS (2×2 / 4×2) ───────────── */
  function renderWidgetsSurface(variant) {
    const m = MOODS[state.mood];
    const doneCount = m.week.filter((x) => x === 'done').length;

    let w2x2 = '';
    let w4x2 = '';

    if (variant === 'A') {
      w2x2 = `
        <div class="widget-card widget-2x2" style="background:linear-gradient(160deg,color-mix(in srgb,${m.accent} 18%,#181B22),#13161C);color:#F8FAFC;border-color:rgba(255,255,255,0.12)">
          <div class="row between" style="align-items:flex-start">
            <div class="mascot-portrait-ring" style="width:62px;height:62px">${mascotSvg(m.id)}</div>
            <span class="pill glass" style="font-size:10px;padding:3px 7px">${icon('flame', 11, { color: 'var(--fs-primary)' })} ${m.streak}</span>
          </div>
          <div>
            <div style="font-size:27px;font-weight:900;line-height:1;letter-spacing:-0.03em">${m.streak} <span style="font-size:12px;color:rgba(248,250,252,0.7);font-weight:700">дн.</span></div>
            <div style="font-size:11px;margin-top:3px;font-weight:600;color:rgba(248,250,252,0.78)">${m.widgetStatus}</div>
          </div>
          <div class="tactile-btn sm ${btnClassForMood(m)}" style="height:30px;font-size:11px">${m.ctaShort || m.cta}</div>
        </div>
      `;
      w4x2 = `
        <div class="widget-card widget-4x2" style="background:linear-gradient(155deg,color-mix(in srgb,${m.accent} 18%,#181B22),#13161C);color:#F8FAFC;border-color:rgba(255,255,255,0.12)">
          <div class="row between" style="align-items:center;gap:8px">
            <div class="row" style="gap:10px;min-width:0">
              <div class="mascot-portrait-ring" style="width:56px;height:56px">${mascotSvg(m.id)}</div>
              <div style="min-width:0">
                <div class="row" style="gap:6px">
                  <span style="font-size:22px;font-weight:900;letter-spacing:-0.03em;display:inline-flex;align-items:center;gap:4px">${icon('flame', 17, { color: 'var(--fs-primary)' })} ${m.streak}</span>
                  <span class="pill glass" style="font-size:9.5px;padding:2px 6px;color:var(--fs-gold)">${icon('bolt', 10, { color: 'var(--fs-gold)' })} 340 XP</span>
                </div>
                <div style="font-size:11px;font-weight:600;color:rgba(248,250,252,0.74)">${m.widgetStatus}</div>
              </div>
            </div>
            <button type="button" class="tactile-btn sm ${btnClassForMood(m)}" style="width:auto;min-width:86px;flex-shrink:0" data-toast="Открываем экран из виджета">${m.ctaShort || m.cta}</button>
          </div>
          ${weekStripHtml(m, true)}
        </div>
      `;
    } else if (variant === 'B') {
      w2x2 = `
        <div class="widget-card widget-2x2" style="padding:12px 12px 10px;background:radial-gradient(circle at 86% 14%,color-mix(in srgb,${m.accent} 32%,transparent),transparent 62%),#161922;color:#F8FAFC;border-color:rgba(255,255,255,0.12)">
          <div style="font-size:9.5px;font-weight:800;letter-spacing:0.06em;color:rgba(248,250,252,0.6)">FITSTREAK</div>
          <div class="row between" style="align-items:center;margin:2px 0">
            <div style="font-size:42px;font-weight:900;line-height:0.95;letter-spacing:-0.04em">${m.streak}</div>
            <div class="mascot-portrait-ring" style="width:74px;height:74px">${mascotSvg(m.id)}</div>
          </div>
          <div class="pill ${m.pillClass}" style="width:100%;justify-content:center;font-size:10.5px;padding:5px 8px">${m.ctaShort || m.cta}</div>
        </div>
      `;
      w4x2 = `
        <div class="widget-card widget-4x2" style="background:radial-gradient(circle at 8% 50%,color-mix(in srgb,${m.accent} 24%,transparent),transparent 54%),#161922;color:#F8FAFC;border-color:rgba(255,255,255,0.12);padding:11px 12px">
          <div class="row" style="gap:10px;align-items:center">
            <div class="mascot-portrait-ring" style="width:68px;height:68px">${mascotSvg(m.id)}</div>
            <div class="col" style="flex:1;gap:6px;min-width:0">
              <div class="row between">
                <div style="font-size:17px;font-weight:900">${m.streak} дн. · <span style="color:var(--fs-gold)">340 XP</span></div>
                <span class="pill glass" style="font-size:9.5px">${doneCount}/5 нед.</span>
              </div>
              <div style="font-size:11px;color:rgba(248,250,252,0.72)">${m.widgetStatus}</div>
              <div class="row between" style="gap:6px">
                <div style="display:flex;gap:3px">${m.week.map((st) => `<span style="width:15px;height:15px;border-radius:5px;display:grid;place-items:center;background:${st === 'done' ? 'var(--fs-success)' : st === 'frozen' ? 'var(--fs-sky)' : st === 'today' ? 'var(--fs-primary)' : 'rgba(255,255,255,0.12)'};color:#FFF">${st === 'frozen' ? icon('snowflake', 9, { color: '#FFF', strokeWidth: 2.4 }) : st === 'done' ? icon('check', 9, { color: '#FFF', strokeWidth: 3 }) : ''}</span>`).join('')}</div>
                <button type="button" class="tactile-btn sm ${btnClassForMood(m)}" style="width:auto;height:30px;font-size:10.5px;flex-shrink:0" data-toast="Открываем экран из виджета">${m.ctaShort || m.cta}</button>
              </div>
            </div>
          </div>
        </div>
      `;
    } else {
      w2x2 = `
        <div class="widget-card widget-2x2" style="padding:0;gap:0;background:#14171F;color:#F8FAFC;border-color:rgba(255,255,255,0.12)">
          <div class="row between" style="padding:8px 11px;background:color-mix(in srgb,${m.accent} 22%,#1E222D);border-bottom:1px solid rgba(255,255,255,0.08)">
            <span style="font-size:9.5px;font-weight:800;letter-spacing:0.06em">СТРИК</span>
            <span style="font-size:11px;font-weight:800;display:inline-flex;align-items:center;gap:3px">${icon('flame', 11, { color: 'var(--fs-primary)' })} ${m.streak}</span>
          </div>
          <div style="flex:1;display:flex;align-items:center;justify-content:center;padding:8px">
            <div class="mascot-portrait-ring" style="width:74px;height:74px">${mascotSvg(m.id)}</div>
          </div>
          <div style="padding:0 9px 9px">
            <div class="tactile-btn sm ${btnClassForMood(m)}" style="height:29px;font-size:10.5px">${m.ctaShort || m.cta}</div>
          </div>
        </div>
      `;
      w4x2 = `
        <div class="widget-card widget-4x2" style="padding:0;gap:0;background:#14171F;color:#F8FAFC;border-color:rgba(255,255,255,0.12)">
          <div class="row between" style="padding:7px 12px;background:color-mix(in srgb,${m.accent} 22%,#1E222D);border-bottom:1px solid rgba(255,255,255,0.08)">
            <span style="font-size:10px;font-weight:800;letter-spacing:0.06em">FITSTREAK · ${m.pillText}</span>
            <span style="font-size:10px;font-weight:700;color:rgba(248,250,252,0.8)">340 XP · ${doneCount}/5</span>
          </div>
          <div style="display:grid;grid-template-columns:82px minmax(0,1fr);gap:8px;padding:10px;align-items:center">
            <div class="col" style="align-items:center;gap:3px;min-width:0">
              <div class="mascot-portrait-ring" style="width:48px;height:48px">${mascotSvg(m.id)}</div>
              <div style="font-size:17px;font-weight:900;line-height:1">${m.streak} <span style="font-size:9px;color:rgba(248,250,252,0.65);font-weight:700">дн.</span></div>
            </div>
            <div class="col" style="gap:6px;min-width:0">
              ${weekStripHtml(m, true)}
              <button type="button" class="tactile-btn sm ${btnClassForMood(m)}" style="height:30px;font-size:10.5px" data-toast="Открываем экран из виджета">${m.ctaShort || m.cta}</button>
            </div>
          </div>
        </div>
      `;
    }

    return `
      <div class="row between">
        <div>
          <div class="eyebrow">Рабочий стол Android</div>
          <div style="font-size:18px;font-weight:900">Живые виджеты</div>
        </div>
        <span class="pill ${m.pillClass}">${m.pillText}</span>
      </div>
      <div class="android-desktop">
        <div class="launcher-clock">
          <div class="clock-num">${state.mood === 'urgent' ? '19:40' : '11:24'}</div>
          <div class="clock-date">Понедельник, 28 дек</div>
        </div>
        <div style="display:flex;flex-direction:column;align-items:center;gap:6px">
          <span style="align-self:flex-start;font-size:10px;color:rgba(248,250,252,0.65);font-weight:600">Виджет 2×2 · Стрик</span>
          ${w2x2}
        </div>
        <div style="display:flex;flex-direction:column;gap:6px">
          <span style="font-size:10px;color:rgba(248,250,252,0.65);font-weight:600">Виджет 4×2 · Неделя</span>
          ${w4x2}
        </div>
        ${state.showTechNotes ? `
          <div class="row wrap" style="gap:6px">
            <span class="deeplink-tag">body → fitstreak://home_widget</span>
            <span class="deeplink-tag">cta → ${m.deepLink}</span>
          </div>
        ` : ''}
      </div>
      <button type="button" class="tactile-btn neutral sm" data-toast="Открыт запрос закрепления виджета">Добавить на рабочий стол</button>
    `;
  }

  /* ───────────── ICON SKINS ───────────── */
  function renderIconsSurface(variant) {
    const pal = MATERIAL_PALETTES.find((p) => p.id === state.palette) || MATERIAL_PALETTES[0];
    const { iconSkinsAllowed, hasProAccess } = getBillingFlags();

    if (!iconSkinsAllowed) {
      return `
        <div class="bento hero" style="--hero-accent:var(--fs-warning)">
          <div class="eyebrow">Huawei AppGallery</div>
          <div style="font-size:18px;font-weight:900;margin:4px 0 8px">Выбор иконки недоступен</div>
          <div class="muted">В версии для AppGallery используется стандартная фирменная иконка, чтобы гарантировать стабильный запуск на оболочке EMUI.</div>
          <div style="margin-top:14px" class="row">
            <div class="app-icon-shape ${state.shape}">${appIconSvg('classic', variant)}</div>
            <div class="col" style="gap:2px">
              <strong style="font-size:13.5px">Классическая</strong>
              <span class="tiny">Основной фирменный стиль</span>
            </div>
          </div>
        </div>
      `;
    }

    return `
      <div class="row between">
        <div>
          <div class="eyebrow">Внешний вид</div>
          <div style="font-size:18px;font-weight:900">Иконка приложения</div>
        </div>
        <span class="pill ${hasProAccess ? 'success' : 'gold'}">${hasProAccess ? 'Все открыты' : 'Pro: Золото'}</span>
      </div>
      <div class="android-desktop">
        <div class="row between">
          <span style="font-size:10px;font-weight:800;letter-spacing:0.06em;color:rgba(248,250,252,0.68)">4 ВАРИАНТА · ${state.shape.toUpperCase()}</span>
          <span style="font-size:10px;color:rgba(248,250,252,0.58)">Нажмите, чтобы выбрать</span>
        </div>
        <div class="launcher-grid">
          ${ICON_SKINS.map((sk) => renderIconSkinCard(sk, variant)).join('')}
        </div>
        <div style="border-top:1px solid rgba(255,255,255,0.1);padding-top:12px">
          <div class="row between" style="margin-bottom:9px">
            <span style="font-size:10px;font-weight:800;letter-spacing:0.06em;color:rgba(248,250,252,0.68)">МОНОХРОМ · ${pal.label.toUpperCase()}</span>
            <span style="font-size:10px;color:rgba(248,250,252,0.58)">Темы обоев</span>
          </div>
          <div class="row" style="gap:14px;justify-content:center">
            ${ICON_SKINS.map((sk) => `
              <div class="col" style="align-items:center;gap:4px">
                <span class="app-icon-shape ${state.shape}" style="width:48px;height:48px">${monochromeIconSvg(pal.bg, pal.fg, variant)}</span>
                <span style="font-size:9px;color:rgba(248,250,252,0.65)">${sk.name}</span>
              </div>
            `).join('')}
          </div>
        </div>
      </div>
      <button type="button" class="tactile-btn" data-action="apply-skin-dialog">Применить «${ICON_SKINS.find((s) => s.id === state.selectedSkin)?.name}»</button>
    `;
  }

  function renderModal() {
    if (!state.modal) return '';
    if (state.modal.type === 'icon_confirm') {
      const skin = ICON_SKINS.find((s) => s.id === state.modal.skinId) || ICON_SKINS[0];
      return `
        <div class="phone-modal-backdrop">
          <div class="phone-modal">
            <div class="row" style="gap:12px">
              <span class="app-icon-shape ${state.shape}" style="width:54px;height:54px">${appIconSvg(skin.id, state.variant)}</span>
              <div>
                <strong style="font-size:15px">Сменить иконку на «${skin.name}»?</strong>
                <div class="tiny">Можно вернуть обратно в любой момент</div>
              </div>
            </div>
            <div class="muted">На некоторых телефонах (Samsung, Xiaomi) приложение может на секунду закрыться, а иконка обновится на главном экране.</div>
            <div class="row" style="gap:8px">
              <button type="button" class="tactile-btn neutral sm" data-action="close-modal">Отмена</button>
              <button type="button" class="tactile-btn sm" data-action="confirm-skin" data-skin="${skin.id}">Применить</button>
            </div>
          </div>
        </div>
      `;
    }
    if (state.modal.type === 'ugc_report') {
      return `
        <div class="phone-modal-backdrop">
          <div class="phone-modal">
            <strong style="font-size:15px">${state.modal.userName}</strong>
            <div class="muted">Если фото кажется неуместным, вы можете скрыть его у себя или отправить жалобу.</div>
            <button type="button" class="tactile-btn neutral sm" data-action="hide-photo" data-user="${state.modal.userName}">${icon('eyeOff', 14)} Скрыть фото</button>
            <button type="button" class="tactile-btn warning sm" data-action="report-photo" data-user="${state.modal.userName}">${icon('flag', 14)} Пожаловаться</button>
            <button type="button" class="tactile-btn neutral sm" data-action="close-modal">Закрыть</button>
          </div>
        </div>
      `;
    }
    return '';
  }

  function renderPhone() {
    const phone = document.getElementById('phone-frame');
    phone.setAttribute('aria-labelledby', `tab-${state.surface}`);

    let bodyHtml = '';
    if (state.surface === 'path') {
      bodyHtml = state.variant === 'A' ? renderPathA() : state.variant === 'B' ? renderPathB() : renderPathC();
    } else if (state.surface === 'league') {
      bodyHtml = renderLeague(state.variant);
    } else if (state.surface === 'profile') {
      bodyHtml = renderProfile(state.variant);
    } else if (state.surface === 'paywall') {
      bodyHtml = renderPaywall(state.variant);
    } else if (state.surface === 'widgets') {
      bodyHtml = renderWidgetsSurface(state.variant);
    } else {
      bodyHtml = renderIconsSurface(state.variant);
    }

    const activeNav = state.surface === 'league'
      ? 'league'
      : (state.surface === 'profile' || state.surface === 'icons' || state.surface === 'widgets')
        ? 'profile'
        : 'path';

    phone.innerHTML = `
      <div class="phone-statusbar">
        <span>${state.mood === 'urgent' ? '19:40' : '11:24'}</span>
        <div class="phone-notch" aria-hidden="true"></div>
        <span class="status-icons">${icon('signal', 13)} ${icon('battery', 16)}</span>
      </div>
      <div class="phone-content">${bodyHtml}</div>
      ${state.toast ? `<div class="phone-toast">${state.toast}</div>` : ''}
      ${renderModal()}
      <nav class="phone-navbar" aria-label="Нижняя навигация">
        <button type="button" class="nav-item ${activeNav === 'path' ? 'active' : ''}" data-surface-jump="path">
          <span class="nav-icon-wrap">${icon(activeNav === 'path' ? 'navPathActive' : 'navPath', 19)}</span>
          <span>Путь</span>
        </button>
        <button type="button" class="nav-item" data-toast="Вкладка «Таймер» — без изменений в этом прототипе">
          <span class="nav-icon-wrap">${icon('navTimer', 19)}</span>
          <span>Таймер</span>
        </button>
        <button type="button" class="nav-item" data-toast="Вкладка «Цели» — единый хаб квестов и расписания">
          <span class="nav-icon-wrap">${icon('navGoals', 19)}</span>
          <span>Цели</span>
        </button>
        <button type="button" class="nav-item ${activeNav === 'league' ? 'active' : ''}" data-surface-jump="league">
          <span class="nav-icon-wrap">${icon('navLeague', 19)}</span>
          <span>Лига</span>
        </button>
        <button type="button" class="nav-item ${activeNav === 'profile' ? 'active' : ''}" data-surface-jump="profile">
          <span class="nav-icon-wrap">${icon('navProfile', 19)}</span>
          <span>Профиль</span>
        </button>
      </nav>
    `;

    phone.querySelectorAll('[data-surface-jump]').forEach((el) => {
      el.addEventListener('click', () => setSurface(el.dataset.surfaceJump));
    });
    phone.querySelectorAll('[data-toast]').forEach((el) => {
      el.addEventListener('click', () => showToast(el.dataset.toast));
    });
    phone.querySelectorAll('[data-action="pick-plan"]').forEach((el) => {
      el.addEventListener('click', () => { state.selectedPlan = el.dataset.plan; renderAll(); });
    });
    phone.querySelectorAll('[data-action="pick-skin"]').forEach((el) => {
      el.addEventListener('click', () => {
        const skinId = el.dataset.skin;
        const skin = ICON_SKINS.find((s) => s.id === skinId);
        const { hasProAccess } = getBillingFlags();
        if (skin.lockedInCommercial && !hasProAccess) {
          showToast('Золотая иконка доступна в FitStreak Pro');
          setSurface('paywall');
          return;
        }
        state.modal = { type: 'icon_confirm', skinId };
        renderPhone();
      });
    });
    phone.querySelectorAll('[data-action="apply-skin-dialog"]').forEach((el) => {
      el.addEventListener('click', () => { state.modal = { type: 'icon_confirm', skinId: state.selectedSkin }; renderPhone(); });
    });
    phone.querySelectorAll('[data-action="confirm-skin"]').forEach((el) => {
      el.addEventListener('click', () => {
        state.selectedSkin = el.dataset.skin;
        state.modal = null;
        showToast(`Установлена иконка «${ICON_SKINS.find((s) => s.id === state.selectedSkin)?.name}»`);
        renderAll();
      });
    });
    phone.querySelectorAll('[data-action="close-modal"]').forEach((el) => {
      el.addEventListener('click', () => { state.modal = null; renderPhone(); });
    });
    phone.querySelectorAll('[data-action="ugc-menu"]').forEach((el) => {
      el.addEventListener('click', () => { state.modal = { type: 'ugc_report', userName: el.dataset.user }; renderPhone(); });
    });
    phone.querySelectorAll('[data-action="hide-photo"]').forEach((el) => {
      el.addEventListener('click', () => {
        state.hiddenPhotos[el.dataset.user] = true;
        state.modal = null;
        showToast(`Фото скрыто`);
        renderAll();
      });
    });
    phone.querySelectorAll('[data-action="report-photo"]').forEach((el) => {
      el.addEventListener('click', () => { state.modal = null; showToast('Жалоба подготовлена к отправке'); });
    });
    phone.querySelectorAll('[data-action="toggle-photo"]').forEach((el) => {
      el.addEventListener('click', () => { state.usePhoto = !state.usePhoto; renderAll(); });
    });
    phone.querySelectorAll('[data-profile-subtab]').forEach((el) => {
      el.addEventListener('click', () => { state.profileSubTab = el.dataset.profileSubtab; renderAll(); });
    });
  }

  function renderControls() {
    const moodEl = document.getElementById('ctrl-mood');
    moodEl.innerHTML = Object.values(MOODS).map((m) =>
      `<button type="button" class="ctrl-chip" aria-pressed="${state.mood === m.id}" data-mood="${m.id}">${m.label}</button>`
    ).join('');
    moodEl.querySelectorAll('button').forEach((b) => b.addEventListener('click', () => { state.mood = b.dataset.mood; renderAll(); }));

    const flavorEl = document.getElementById('ctrl-flavor');
    flavorEl.innerHTML = ['rustore', 'appGallery', 'googlePlay'].map((f) =>
      `<button type="button" class="ctrl-chip" aria-pressed="${state.flavor === f}" data-flavor="${f}">${f}</button>`
    ).join('');
    flavorEl.querySelectorAll('button').forEach((b) => b.addEventListener('click', () => { state.flavor = b.dataset.flavor; renderAll(); }));

    const billEl = document.getElementById('ctrl-billing');
    const billOpts = [
      { id: 'dormant', label: 'Спящий v2.0' },
      { id: 'commercial', label: 'Коммерческий Pro' },
      { id: 'offers_error', label: 'Нет оферт' },
    ];
    billEl.innerHTML = billOpts.map((o) =>
      `<button type="button" class="ctrl-chip" aria-pressed="${state.billing === o.id}" data-billing="${o.id}">${o.label}</button>`
    ).join('');
    billEl.querySelectorAll('button').forEach((b) => b.addEventListener('click', () => { state.billing = b.dataset.billing; renderAll(); }));

    const themeEl = document.getElementById('ctrl-theme');
    themeEl.innerHTML = [
      { id: 'dark', label: `${icon('moon', 12)} Dark` },
      { id: 'light', label: `${icon('sun', 12)} Light` },
    ].map((t) =>
      `<button type="button" class="ctrl-chip" aria-pressed="${state.theme === t.id}" data-theme="${t.id}">${t.label}</button>`
    ).join('');
    themeEl.querySelectorAll('button').forEach((b) => b.addEventListener('click', () => { applyTheme(b.dataset.theme); renderAll(); }));

    const ctxEl = document.getElementById('ctrl-context');
    ctxEl.innerHTML = `
      <button type="button" class="ctrl-chip" aria-pressed="${state.showPodium}" id="tg-podium">Подиум лиги</button>
      <button type="button" class="ctrl-chip" aria-pressed="${state.usePhoto}" id="tg-photo">Фото профиля</button>
      <button type="button" class="ctrl-chip" aria-pressed="${state.isGuest}" id="tg-guest">Гостевой режим</button>
      <button type="button" class="ctrl-chip" aria-pressed="${state.showTechNotes}" id="tg-tech">Тех. аннотации</button>
    `;
    document.getElementById('tg-podium').addEventListener('click', () => { state.showPodium = !state.showPodium; renderAll(); });
    document.getElementById('tg-photo').addEventListener('click', () => { state.usePhoto = !state.usePhoto; renderAll(); });
    document.getElementById('tg-guest').addEventListener('click', () => { state.isGuest = !state.isGuest; renderAll(); });
    document.getElementById('tg-tech').addEventListener('click', () => { state.showTechNotes = !state.showTechNotes; renderAll(); });

    const palEl = document.getElementById('ctrl-palette');
    palEl.innerHTML = MATERIAL_PALETTES.map((p) =>
      `<button type="button" class="ctrl-chip" aria-pressed="${state.palette === p.id}" data-pal="${p.id}">${p.label}</button>`
    ).join('');
    palEl.querySelectorAll('button').forEach((b) => b.addEventListener('click', () => { state.palette = b.dataset.pal; renderAll(); }));

    const shapeEl = document.getElementById('ctrl-shape');
    shapeEl.innerHTML = ICON_SHAPES.map((sh) =>
      `<button type="button" class="ctrl-chip" aria-pressed="${state.shape === sh.id}" data-shape="${sh.id}">${sh.label}</button>`
    ).join('');
    shapeEl.querySelectorAll('button').forEach((b) => b.addEventListener('click', () => { state.shape = b.dataset.shape; renderAll(); }));

    const flags = getBillingFlags();
    const m = MOODS[state.mood];
    document.getElementById('header-store-chip').innerHTML = `Флавор: <strong>${state.flavor}</strong>`;

    document.getElementById('state-dump').textContent = JSON.stringify({
      variant: state.variant,
      surface: state.surface,
      mascotPose: m.file,
      streak: m.streak,
      freezes: `${m.freezes}/2`,
      crystals: state.crystals,
      flavor: state.flavor,
      iconSkinsAllowed: flags.iconSkinsAllowed,
      selectedSkin: state.selectedSkin,
      billingEnabled: flags.billingEnabled,
      hasProAccess: flags.hasProAccess,
      offersLoaded: flags.offersLoaded,
      adsSupported: flags.adsSupported,
      theme: state.theme,
      deepLink: m.deepLink,
    }, null, 2);
  }

  function renderChrome() {
    const v = VARIANTS.find((x) => x.id === state.variant) || VARIANTS[0];
    document.getElementById('variant-banner').innerHTML = `
      <div><strong>Вариант ${v.id}</strong> — ${v.name}</div>
      <div class="tiny" style="text-align:right">${v.desc}</div>
    `;
    document.getElementById('switcher-label').innerHTML = `<span class="switcher-key">${v.id}</span>${v.name}`;

    document.querySelectorAll('.surface-tab').forEach((tab) => {
      const selected = tab.dataset.surface === state.surface;
      tab.setAttribute('aria-selected', String(selected));
      tab.tabIndex = selected ? 0 : -1;
    });
  }

  function renderAll() {
    syncUrl();
    renderChrome();
    renderPhone();
    renderControls();
  }

  function cycleVariant(delta) {
    const idx = VARIANTS.findIndex((v) => v.id === state.variant);
    const next = (idx + delta + VARIANTS.length) % VARIANTS.length;
    state.variant = VARIANTS[next].id;
    state.modal = null;
    renderAll();
  }

  function setSurface(surfaceId) {
    if (!SURFACES.some((s) => s.id === surfaceId)) return;
    state.surface = surfaceId;
    state.modal = null;
    renderAll();
    document.getElementById(`tab-${surfaceId}`)?.scrollIntoView({ block: 'nearest', inline: 'nearest' });
  }

  document.getElementById('btn-prev-variant').addEventListener('click', () => cycleVariant(-1));
  document.getElementById('btn-next-variant').addEventListener('click', () => cycleVariant(1));
  document.querySelectorAll('.surface-tab').forEach((tab) => {
    tab.addEventListener('click', () => setSurface(tab.dataset.surface));
  });

  document.addEventListener('keydown', (e) => {
    const tag = (e.target && e.target.tagName) || '';
    if (tag === 'INPUT' || tag === 'TEXTAREA' || (e.target && e.target.isContentEditable)) return;
    if (e.key === 'ArrowLeft') { e.preventDefault(); cycleVariant(-1); }
    else if (e.key === 'ArrowRight') { e.preventDefault(); cycleVariant(1); }
    else if (e.key === 'Escape' && state.modal) { state.modal = null; renderPhone(); }
  });

  renderAll();
})();
