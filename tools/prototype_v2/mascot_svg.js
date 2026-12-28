/**
 * FitStreak v2.0 THROWAWAY UI PROTOTYPE — Commercial Asset & Icon Library
 * ZERO emojis: crisp SF Symbols / Lucide-style 24×24 SVG icons, faceted
 * metallic league shields, studio 3D mascot renders, and app icon skins.
 */
(function () {
  const ICON_PATHS = {
    // Bottom Navigation
    navPath: `<path d="M5 18c2-2 3-5 5-6s4 1 6-1 3-5 3-5"/><circle cx="5" cy="18" r="2.2"/><circle cx="19" cy="6" r="2.2"/><circle cx="12" cy="12" r="1.4" fill="currentColor" stroke="none"/>`,
    navPathActive: `<path d="M5 18c2.2-2.2 3.2-5 5-6s4 1 6-1 3-5 3-5" stroke-width="2.4"/><circle cx="5" cy="18" r="2.6" fill="currentColor"/><circle cx="19" cy="6" r="2.6" fill="currentColor"/><circle cx="12" cy="12" r="2" fill="currentColor"/>`,
    navTimer: `<line x1="10" y1="2" x2="14" y2="2"/><line x1="12" y1="14" x2="15.5" y2="10.5"/><circle cx="12" cy="14" r="8"/>`,
    navGoals: `<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="5"/><circle cx="12" cy="12" r="1.6" fill="currentColor" stroke="none"/>`,
    navLeague: `<path d="M6 9H4.5a2.5 2.5 0 0 1 0-5H6"/><path d="M18 9h1.5a2.5 2.5 0 0 0 0-5H18"/><path d="M4 22h16"/><path d="M10 14.66V17c0 .55-.47.98-.97 1.21C7.85 18.75 7 20.24 7 22"/><path d="M14 14.66V17c0 .55.47.98.97 1.21C16.15 18.75 17 20.24 17 22"/><path d="M18 2H6v7a6 6 0 0 0 12 0V2Z"/>`,
    navProfile: `<circle cx="12" cy="8" r="4"/><path d="M4 20c1.4-4 4.5-6 8-6s6.6 2 8 6"/>`,

    // Core Metrics & Economy
    flame: `<path d="M12 2.5c.8 3.2 4.5 5 5.6 8.9A6 6 0 1 1 6 12.2c0-2.6 1.5-4.7 3-6.1-.1 1.6.7 2.8 1.9 3.1-.4-2.1-.1-4.8 1.1-6.7Z" fill="currentColor" stroke="none"/>`,
    flameOutline: `<path d="M12 2.5c.8 3.2 4.5 5 5.6 8.9A6 6 0 1 1 6 12.2c0-2.6 1.5-4.7 3-6.1-.1 1.6.7 2.8 1.9 3.1-.4-2.1-.1-4.8 1.1-6.7Z"/>`,
    snowflake: `<line x1="12" y1="2" x2="12" y2="22"/><line x1="2" y1="12" x2="22" y2="12"/><path d="m20 16-4-4 4-4"/><path d="m4 8 4 4-4 4"/><path d="m16 4-4 4-4-4"/><path d="m8 20 4-4 4 4"/>`,
    gem: `<path d="M6 3h12l4 6-10 12L2 9Z" fill="currentColor" fill-opacity="0.18"/><path d="M6 3h12l4 6-10 12L2 9Z"/><path d="M2 9h20"/><path d="m12 21-4-12 4-6 4 6-4 12Z"/>`,
    bolt: `<path d="M13 2 4 14h7l-1 8 10-12h-7l0-8Z" fill="currentColor" stroke="none"/>`,
    clock: `<circle cx="12" cy="12" r="9"/><polyline points="12 7 12 12 15.5 14"/>`,
    trophy: `<path d="M6 9H4.5a2.5 2.5 0 0 1 0-5H6"/><path d="M18 9h1.5a2.5 2.5 0 0 0 0-5H18"/><path d="M4 22h16"/><path d="M10 14.66V17c0 .55-.47.98-.97 1.21C7.85 18.75 7 20.24 7 22"/><path d="M14 14.66V17c0 .55.47.98.97 1.21C16.15 18.75 17 20.24 17 22"/><path d="M18 2H6v7a6 6 0 0 0 12 0V2Z"/>`,
    crown: `<path d="m3 18 2-10 4.5 4.2L12 6l2.5 6.2L19 8l2 10H3Z" fill="currentColor" fill-opacity="0.24"/><path d="m3 18 2-10 4.5 4.2L12 6l2.5 6.2L19 8l2 10H3Z"/><line x1="4" y1="21" x2="20" y2="21"/>`,
    shield: `<path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10Z" fill="currentColor" fill-opacity="0.16"/><path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10Z"/>`,
    eye: `<path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12Z"/><circle cx="12" cy="12" r="3"/>`,
    eyeOff: `<path d="M9.9 4.2A10.9 10.9 0 0 1 12 4c6.5 0 10 8 10 8a17 17 0 0 1-3.2 4.3"/><path d="M6.6 6.6A17 17 0 0 0 2 12s3.5 8 10 8a10 10 0 0 0 5.4-1.6"/><line x1="2" y1="2" x2="22" y2="22"/>`,
    check: `<polyline points="20 6 9 17 4 12" stroke-width="2.6"/>`,
    checkCircle: `<circle cx="12" cy="12" r="9"/><polyline points="8.5 12.2 11 14.8 15.8 9.6"/>`,
    chevronRight: `<polyline points="9 18 15 12 9 6"/>`,
    chevronDown: `<polyline points="6 9 12 15 18 9"/>`,
    moreHorizontal: `<circle cx="5" cy="12" r="1.6" fill="currentColor" stroke="none"/><circle cx="12" cy="12" r="1.6" fill="currentColor" stroke="none"/><circle cx="19" cy="12" r="1.6" fill="currentColor" stroke="none"/>`,
    lock: `<rect x="4" y="11" width="16" height="10" rx="2.5"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/>`,
    camera: `<path d="M14.5 4h-5L7 7H4a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2V9a2 2 0 0 0-2-2h-3l-2.5-3Z"/><circle cx="12" cy="13" r="3.5"/>`,
    sparkles: `<path d="m12 3 1.7 5.3L19 10l-5.3 1.7L12 17l-1.7-5.3L5 10l5.3-1.7L12 3Z" fill="currentColor" fill-opacity="0.2"/><path d="m12 3 1.7 5.3L19 10l-5.3 1.7L12 17l-1.7-5.3L5 10l5.3-1.7L12 3Z"/><path d="m19 3 .7 2.3L22 6l-2.3.7L19 9l-.7-2.3L16 6l2.3-.7L19 3Z"/>`,
    sliders: `<line x1="4" y1="6" x2="20" y2="6"/><line x1="4" y1="12" x2="20" y2="12"/><line x1="4" y1="18" x2="20" y2="18"/><circle cx="9" cy="6" r="2.2" fill="var(--surface, #181B22)"/><circle cx="15" cy="12" r="2.2" fill="var(--surface, #181B22)"/><circle cx="10" cy="18" r="2.2" fill="var(--surface, #181B22)"/>`,
    chart: `<path d="M3 3v18h18"/><path d="m7 15 4-4 4 3 5-6"/>`,
    banAds: `<circle cx="12" cy="12" r="9"/><line x1="5.6" y1="5.6" x2="18.4" y2="18.4"/>`,
    sun: `<circle cx="12" cy="12" r="4"/><path d="M12 2v2m0 16v2M4.93 4.93l1.41 1.41m11.32 11.32 1.41 1.41M2 12h2m16 0h2M6.34 17.66l-1.41 1.41M19.07 4.93l-1.41 1.41"/>`,
    moon: `<path d="M12 3a6.5 6.5 0 0 0 9 9 9 9 0 1 1-9-9Z"/>`,
    smartphone: `<rect x="6" y="2" width="12" height="20" rx="3"/><line x1="10.5" y1="18" x2="13.5" y2="18"/>`,
    arrowUp: `<polyline points="18 15 12 9 6 15" stroke-width="2.4"/>`,
    arrowDown: `<polyline points="6 9 12 15 18 9" stroke-width="2.4"/>`,
    play: `<polygon points="7 4 20 12 7 20 7 4" fill="currentColor" stroke="none"/>`,
    mail: `<rect x="3" y="5" width="18" height="14" rx="2.5"/><path d="m3 7 9 6 9-6"/>`,
    flag: `<path d="M4 22V4a1 1 0 0 1 1-1h10l-1.8 4L15 11H4"/>`,
    layers: `<polygon points="12 2 2 7 12 12 22 7 12 2"/><polyline points="2 12 12 17 22 12"/><polyline points="2 17 12 22 22 17"/>`,
    bell: `<path d="M18 8a6 6 0 0 0-12 0c0 7-3 9-3 9h18s-3-2-3-9"/><path d="M13.73 21a2 2 0 0 1-3.46 0"/>`,
    award: `<circle cx="12" cy="9" r="6"/><path d="M8.5 14 7 22l5-2.8L17 22l-1.5-8"/>`,
    grid: `<rect x="3" y="3" width="7" height="7" rx="2"/><rect x="14" y="3" width="7" height="7" rx="2"/><rect x="3" y="14" width="7" height="7" rx="2"/><rect x="14" y="14" width="7" height="7" rx="2"/>`,
    dumbbell: `<path d="M6.5 6.5v11M17.5 6.5v11M3 9.5v5M21 9.5v5M6.5 12h11" stroke-width="2.2"/>`,
    signal: `<path d="M4 18h2M9 15h2M14 11h2M19 7h2" stroke-width="2.4"/>`,
    battery: `<rect x="2" y="7" width="18" height="10" rx="2.5"/><path d="M22 10.5v3"/><rect x="4.5" y="9.5" width="12" height="5" rx="1" fill="currentColor" stroke="none"/>`,
  };

  function icon(name, size = 16, opts = {}) {
    const { color = 'currentColor', strokeWidth = 2, className = '' } = opts;
    const body = ICON_PATHS[name] || '';
    return `<svg class="fs-icon ${className}" width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="${color}" stroke-width="${strokeWidth}" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${body}</svg>`;
  }

  /**
   * Faceted metallic league division shields (Duolingo / Strava aesthetic).
   */
  function divisionBadge(id, size = 26) {
    const themes = {
      bronze: { top: '#E8A56E', mid: '#B86B35', bot: '#6E3815', rim: '#F3C79E' },
      silver: { top: '#F1F5F9', mid: '#94A3B8', bot: '#475569', rim: '#FFFFFF' },
      gold: { top: '#FDE68A', mid: '#F5B731', bot: '#B45309', rim: '#FEF3C7' },
      sapphire: { top: '#7DD3FC', mid: '#0284C7', bot: '#0C4A6E', rim: '#BAE6FD' },
      diamond: { top: '#CFFAFE', mid: '#22D3EE', bot: '#155E75', rim: '#ECFEFF' },
    };
    const t = themes[id] || themes.gold;
    const gid = `div-${id}-${size}`;
    return `
      <svg width="${size}" height="${size}" viewBox="0 0 32 32" fill="none" aria-hidden="true" style="flex-shrink:0;display:block">
        <defs>
          <linearGradient id="${gid}" x1="4" y1="3" x2="28" y2="29" gradientUnits="userSpaceOnUse">
            <stop offset="0%" stop-color="${t.top}"/>
            <stop offset="52%" stop-color="${t.mid}"/>
            <stop offset="100%" stop-color="${t.bot}"/>
          </linearGradient>
        </defs>
        <path d="M16 2.5 27.5 7v9.2c0 6.8-4.7 11.4-11.5 13.5C9.2 27.6 4.5 23 4.5 16.2V7L16 2.5Z" fill="url(#${gid})" stroke="${t.rim}" stroke-width="1.4" stroke-linejoin="round"/>
        <path d="M16 2.5v27.2C9.2 27.6 4.5 23 4.5 16.2V7L16 2.5Z" fill="#FFFFFF" fill-opacity="0.16"/>
        <path d="M16 9.2 18.2 13.7l4.9.7-3.5 3.4.8 4.9-4.4-2.3-4.4 2.3.8-4.9-3.5-3.4 4.9-.7L16 9.2Z" fill="#FFFFFF" fill-opacity="0.92"/>
      </svg>
    `;
  }

  /**
   * Studio 3D Mascot-Companion render (seamless dark backdrop blend).
   * If bear_sad.jpg is unavailable, falls back gracefully to a cool-toned render.
   */
  const MASCOT_HAS_SAD = false;

  function mascotSvg(pose) {
    const allowed = ['welcome', 'ready', 'victory', 'urgent', 'freeze', 'sad'];
    const safePose = allowed.includes(pose) ? pose : 'ready';
    if (safePose === 'sad' && !MASCOT_HAS_SAD) {
      return `<img class="mascot-img pose-sad" src="/tools/prototype_v2/assets/bear_welcome.jpg" alt="Маскот FitStreak (sad)" style="filter:saturate(0.42) brightness(0.84) contrast(1.06) hue-rotate(-14deg);object-position:center 28%" draggable="false">`;
    }
    return `<img class="mascot-img pose-${safePose}" src="/tools/prototype_v2/assets/bear_${safePose}.jpg" alt="Маскот FitStreak (${safePose})" draggable="false">`;
  }

  /**
   * Studio 3D App Icon Skins built from the generated 3D bear renders
   * with cohesive silhouette and distinct studio color-grading (no 404s).
   */
  function appIconSvg(skinId, variant = 'A') {
    const zoom = variant === 'C' ? 1.54 : variant === 'B' ? 1.40 : 1.38;
    const skins = {
      classic: {
        src: '/tools/prototype_v2/assets/bear_ready.jpg',
        pos: '50% 28%',
        filter: 'saturate(1.08) contrast(1.05)',
        bg: 'radial-gradient(circle at 50% 38%, #341913 0%, #111319 78%)',
        overlay: 'radial-gradient(circle at 50% 22%, rgba(255,90,54,0.22), transparent 58%)',
        ring: '#FF5A36',
      },
      dark_athlete: {
        src: '/tools/prototype_v2/assets/bear_ready.jpg',
        pos: '50% 28%',
        filter: 'grayscale(0.92) contrast(1.22) brightness(0.86)',
        bg: 'radial-gradient(circle at 50% 38%, #272D3A 0%, #090B0F 80%)',
        overlay: 'linear-gradient(180deg, rgba(255,90,54,0.20) 0%, transparent 44%)',
        ring: '#94A3B8',
      },
      fire_streak: {
        src: '/tools/prototype_v2/assets/bear_urgent.jpg',
        pos: '48% 30%',
        filter: 'saturate(1.48) contrast(1.10) hue-rotate(-6deg) brightness(1.03)',
        bg: 'radial-gradient(circle at 50% 42%, #7C2D12 0%, #1A0B07 82%)',
        overlay: 'radial-gradient(circle at 50% 78%, rgba(249,115,22,0.34), transparent 62%)',
        ring: '#FB923C',
      },
      gold_champion: {
        src: '/tools/prototype_v2/assets/bear_victory.jpg',
        pos: '50% 30%',
        filter: 'sepia(0.88) saturate(2.35) hue-rotate(-10deg) contrast(1.12) brightness(1.06)',
        bg: 'radial-gradient(circle at 50% 36%, #452908 0%, #0D0904 82%)',
        overlay: 'radial-gradient(circle at 50% 24%, rgba(252,211,77,0.30), transparent 60%)',
        ring: '#F5B731',
      },
    };
    const sk = skins[skinId] || skins.classic;
    const ring = variant === 'B'
      ? `<span class="icon-variant-ring" style="border-color:${sk.ring}"></span>`
      : '';
    return `
      <span style="position:relative;display:block;width:100%;height:100%;background:${sk.bg};overflow:hidden">
        <img src="${sk.src}" alt="${skinId}" style="width:100%;height:100%;object-fit:cover;object-position:${sk.pos};transform:scale(${zoom});filter:${sk.filter};display:block" draggable="false">
        <span style="position:absolute;inset:0;background:${sk.overlay};pointer-events:none"></span>
        ${ring}
      </span>
    `;
  }

  /**
   * Android 13–16 Material You <monochrome> adaptive icon layer.
   */
  function monochromeIconSvg(bg = '#2A332D', fg = '#CDE8D4', variant = 'A') {
    const inset = variant === 'C' ? 'scale(1.06)' : 'scale(0.92)';
    return `
      <svg viewBox="0 0 200 200" xmlns="http://www.w3.org/2000/svg" role="img" aria-hidden="true">
        <rect width="200" height="200" fill="${bg}"/>
        <g transform="translate(100,104) ${inset}" fill="${fg}">
          <circle cx="-36" cy="-38" r="16"/>
          <circle cx="36" cy="-38" r="16"/>
          <ellipse cx="0" cy="0" rx="46" ry="42"/>
          <path d="M-47 -17 C-27 -27 27 -27 47 -17 L45 -5 C25 -15 -25 -15 -45 -5 Z" fill="${bg}"/>
          <ellipse cx="0" cy="20" rx="20" ry="15" fill="${bg}"/>
          <path d="M-8 14 C-8 10 8 10 8 14 C8 19 3 21 0 21 C-3 21 -8 19 -8 14 Z" fill="${fg}"/>
          <circle cx="-17" cy="4" r="5.5" fill="${bg}"/>
          <circle cx="17" cy="4" r="5.5" fill="${bg}"/>
          <path d="M-8 25 C-3 30 3 30 8 25" fill="none" stroke="${fg}" stroke-width="3" stroke-linecap="round"/>
        </g>
      </svg>
    `;
  }

  /**
   * Refined editorial athlete avatars representing user profile photos.
   */
  function avatarPhotoSvg(seed) {
    const configs = {
      you: { bg1: '#FF704E', bg2: '#7C2D12', shirt: '#1E293B', skin: '#E9BA9A', skinShade: '#D29B79', hair: '#271A14', beard: true },
      anna: { bg1: '#38BDF8', bg2: '#0F2544', shirt: '#0F766E', skin: '#F2CBB2', skinShade: '#DDA88A', hair: '#5A2D12', longHair: true },
      max: { bg1: '#8B5CF6', bg2: '#1E1B4B', shirt: '#273142', skin: '#DEAD89', skinShade: '#C18B68', hair: '#19171A', glasses: true },
      olga: { bg1: '#F59E0B', bg2: '#4B2107', shirt: '#18181B', skin: '#F0C5AA', skinShade: '#D8A385', hair: '#8C3F10', longHair: true },
      dima: { bg1: '#10B981', bg2: '#064E3B', shirt: '#1E2530', skin: '#E5B694', skinShade: '#C99573', hair: '#3B281B' },
      elena: { bg1: '#EC4899', bg2: '#4A0D37', shirt: '#1E293B', skin: '#F2C9B0', skinShade: '#D8A688', hair: '#211511', longHair: true },
    };
    const cfg = configs[seed] || configs.you;
    const id = `av-${seed}`;
    return `
      <svg viewBox="0 0 100 100" xmlns="http://www.w3.org/2000/svg" role="img" aria-hidden="true">
        <defs>
          <radialGradient id="${id}" cx="30%" cy="22%" r="85%">
            <stop offset="0%" stop-color="${cfg.bg1}"/>
            <stop offset="100%" stop-color="${cfg.bg2}"/>
          </radialGradient>
          <linearGradient id="${id}-skin" x1="0" y1="0" x2="1" y2="1">
            <stop offset="0%" stop-color="${cfg.skin}"/>
            <stop offset="100%" stop-color="${cfg.skinShade}"/>
          </linearGradient>
        </defs>
        <rect width="100" height="100" fill="url(#${id})"/>
        <circle cx="80" cy="18" r="28" fill="#FFFFFF" opacity="0.10"/>
        ${cfg.longHair ? `<ellipse cx="50" cy="48" rx="26" ry="30" fill="${cfg.hair}"/>` : ''}
        <path d="M10 104 C16 74 34 67 50 67 C66 67 84 74 90 104 Z" fill="${cfg.shirt}"/>
        <path d="M40 67 L50 79 L60 67" fill="url(#${id}-skin)"/>
        <rect x="42.5" y="54" width="15" height="16" rx="5.5" fill="url(#${id}-skin)"/>
        <ellipse cx="50" cy="42.5" rx="18" ry="21.5" fill="url(#${id}-skin)"/>
        <path d="M32 39 C32 19 68 19 68 39 C63 29 38 29 32 39 Z" fill="${cfg.hair}"/>
        ${cfg.beard ? `<path d="M35 49 C37 61 63 61 65 49 C61 55 39 55 35 49 Z" fill="${cfg.hair}" opacity="0.48"/>` : ''}
        <circle cx="43.5" cy="42.5" r="1.9" fill="#1E293B"/>
        <circle cx="56.5" cy="42.5" r="1.9" fill="#1E293B"/>
        ${cfg.glasses ? `<rect x="37" y="39" width="11.5" height="7" rx="2.5" fill="none" stroke="#0F172A" stroke-width="1.8"/><rect x="51.5" y="39" width="11.5" height="7" rx="2.5" fill="none" stroke="#0F172A" stroke-width="1.8"/><line x1="48.5" y1="42.5" x2="51.5" y2="42.5" stroke="#0F172A" stroke-width="1.8"/>` : ''}
        <path d="M43.5 51.5 C47.5 54.8 52.5 54.8 56.5 51.5" fill="none" stroke="#7C2D12" stroke-width="1.9" stroke-linecap="round" opacity="0.72"/>
      </svg>
    `;
  }

  window.FitStreakAssets = {
    icon,
    divisionBadge,
    mascotSvg,
    appIconSvg,
    monochromeIconSvg,
    avatarPhotoSvg,
  };
})();
