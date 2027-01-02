/**
 * FitStreak v2.0 Asset Optimization Pipeline (Node.js + sharp)
 *
 * Reads high-resolution masters from `design_sources/` (outside Flutter bundle)
 * and produces all production assets:
 *  - 6 mascot poses (512x512 RGBA WebP in assets/mascot/, 256x256 in drawable-nodpi/)
 *  - bear_icon (256x256 WebP <=20 KB on #181B22)
 *  - 4 icon skins (foreground RGBA WebP mdpi..xxxhdpi, legacy mipmaps, 192x192 previews)
 *  - classic store icon (web/icons/Icon-*.png) & splash screens
 *  - 4 milestone victory backgrounds (720x1280 WebP <=70 KB)
 *  - QA contact sheets composited on #FFFFFF, #F7F8FA, #0F1115 (saved to tmp_qa/, gitignored or deleted after QA)
 */

import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import sharp from 'sharp';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(__dirname, '..', '..');

const MASCOT_POSES = ['welcome', 'ready', 'victory', 'urgent', 'freeze', 'sad'];

const MASCOT_LOOKS = ['fire_warrior', 'arctic_athlete', 'neon_sprinter'];
const MASCOT_LOOK_POSES = ['ready', 'victory'];

const WAVE2_SKINS = [
  {
    id: 'emerald_pulse',
    master: 'emerald_pulse.jpg',
    bgStops: ['#065F46', '#04120D'],
    fgDir: (d) => `android/app/src/iconSkins/res/drawable-${d}/ic_launcher_emerald_pulse_foreground.webp`,
    legacyDir: (d) => `android/app/src/iconSkins/res/mipmap-${d}/ic_launcher_emerald_pulse.webp`,
    fgScale: 0.90,
    chromaMode: 'dark_neutral',
  },
  {
    id: 'arctic_ice',
    master: 'arctic_ice.jpg',
    bgStops: ['#075985', '#06111B'],
    fgDir: (d) => `android/app/src/iconSkins/res/drawable-${d}/ic_launcher_arctic_ice_foreground.webp`,
    legacyDir: (d) => `android/app/src/iconSkins/res/mipmap-${d}/ic_launcher_arctic_ice.webp`,
    fgScale: 0.90,
    chromaMode: 'dark_neutral',
  },
  {
    id: 'neon_indigo',
    master: 'neon_indigo.jpg',
    bgStops: ['#3730A3', '#0B0B1E'],
    fgDir: (d) => `android/app/src/iconSkins/res/drawable-${d}/ic_launcher_neon_indigo_foreground.webp`,
    legacyDir: (d) => `android/app/src/iconSkins/res/mipmap-${d}/ic_launcher_neon_indigo.webp`,
    fgScale: 0.90,
    chromaMode: 'dark_neutral',
  },
  {
    id: 'streak_society',
    master: 'streak_society.jpg',
    bgStops: ['#4A320A', '#090A0E'],
    fgDir: (d) => `android/app/src/iconSkins/res/drawable-${d}/ic_launcher_streak_society_foreground.webp`,
    legacyDir: (d) => `android/app/src/iconSkins/res/mipmap-${d}/ic_launcher_streak_society.webp`,
    fgScale: 0.90,
    chromaMode: 'dark_neutral',
  },
];

const DENSITIES = [
  { name: 'mdpi', fg: 108, mipmap: 48, splash: 192, a12splash: 288 },
  { name: 'hdpi', fg: 162, mipmap: 72, splash: 288, a12splash: 432 },
  { name: 'xhdpi', fg: 216, mipmap: 96, splash: 384, a12splash: 576 },
  { name: 'xxhdpi', fg: 324, mipmap: 144, splash: 576, a12splash: 864 },
  { name: 'xxxhdpi', fg: 432, mipmap: 192, splash: 768, a12splash: 1152 },
];

const SKINS = [
  {
    id: 'classic',
    master: 'classic.jpg',
    bgStops: ['#1C2029', '#0F1115'],
    fgDir: (d) => `android/app/src/main/res/drawable-${d}/ic_launcher_foreground.webp`,
    legacyDir: (d) => `android/app/src/main/res/mipmap-${d}/ic_launcher.webp`,
    fgScale: 0.90, // Fits bear comfortably inside 66/108 dp safe zone
    chromaMode: 'dark_neutral',
  },
  {
    id: 'dark_athlete',
    master: 'dark_athlete.jpg',
    bgStops: ['#272D3A', '#090B0F'],
    fgDir: (d) => `android/app/src/iconSkins/res/drawable-${d}/ic_launcher_dark_athlete_foreground.webp`,
    legacyDir: (d) => `android/app/src/iconSkins/res/mipmap-${d}/ic_launcher_dark_athlete.webp`,
    fgScale: 0.90,
    chromaMode: 'dark_blue',
  },
  {
    id: 'fire_streak',
    master: 'fire_streak.jpg',
    bgStops: ['#7C2D12', '#1A0B07'],
    fgDir: (d) => `android/app/src/iconSkins/res/drawable-${d}/ic_launcher_fire_streak_foreground.webp`,
    legacyDir: (d) => `android/app/src/iconSkins/res/mipmap-${d}/ic_launcher_fire_streak.webp`,
    fgScale: 0.90,
    chromaMode: 'dark_neutral',
  },
  {
    id: 'gold_champion',
    master: 'gold_champion.jpg',
    bgStops: ['#452908', '#0D0904'],
    fgDir: (d) => `android/app/src/iconSkins/res/drawable-${d}/ic_launcher_gold_champion_foreground.webp`,
    legacyDir: (d) => `android/app/src/iconSkins/res/mipmap-${d}/ic_launcher_gold_champion.webp`,
    fgScale: 0.90,
    chromaMode: 'dark_neutral',
  },
];

const MILESTONES = [14, 30, 60, 100];

const QA_MODE = process.argv.includes('--qa');
const QA_DIR = path.join(ROOT, 'tools', 'assets', 'qa_out');

async function exists(p) {
  try {
    await fs.access(p);
    return true;
  } catch {
    return false;
  }
}

async function ensureDir(filePath) {
  await fs.mkdir(path.dirname(filePath), { recursive: true });
}

function colorDist(r1, g1, b1, r2, g2, b2) {
  const dr = r1 - r2;
  const dg = g1 - g2;
  const db = b1 - b2;
  return Math.sqrt(dr * dr + dg * dg + db * db);
}

/**
 * Samples average border RGB to estimate the exact studio backdrop color.
 */
function sampleCornerBackground(data, w, h) {
  const margin = Math.max(8, Math.floor(Math.min(w, h) * 0.04));
  let sr = 0, sg = 0, sb = 0, count = 0;
  const sample = (x, y) => {
    const i = (y * w + x) * 4;
    sr += data[i];
    sg += data[i + 1];
    sb += data[i + 2];
    count++;
  };
  for (let y = 0; y < margin; y++) {
    for (let x = 0; x < margin; x++) {
      sample(x, y);
      sample(w - 1 - x, y);
    }
  }
  // Also sample top edge middle strip
  for (let x = Math.floor(w * 0.25); x < Math.floor(w * 0.75); x += 4) {
    for (let y = 0; y < 8; y++) {
      sample(x, y);
    }
  }
  return [sr / count, sg / count, sb / count];
}

/**
 * Removes solid dark studio backdrop via border-seeded flood fill + soft matte
 * feathering + edge color decontamination (removes dark halo on #FFFFFF/#F7F8FA).
 *
 * Preserves warm fur, orange flames, blue scarves, ice crystals, eyes, and nose.
 */
async function removeStudioBackground(inputPath, opts = {}) {
  const {
    chromaMode = 'dark_neutral',
    lowThresh = 22,
    highThresh = 62,
    despillPasses = 3,
    keepFloatingParticles = false,
    onlyLargestComponent = false,
    darkHaloMaxLum = 0,
    darkHaloMaxSat = 22,
    haloZones = [],
    protectZones = [],
  } = opts;

  const { data: srcBuf, info } = await sharp(inputPath)
    .ensureAlpha()
    .raw()
    .toBuffer({ resolveWithObject: true });

  const w = info.width;
  const h = info.height;
  const data = Uint8Array.from(srcBuf);
  const [br, bg, bb] = sampleCornerBackground(data, w, h);

  // Per-pixel background likelihood distance
  const bgDist = new Float32Array(w * h);
  for (let i = 0; i < w * h; i++) {
    const p = i * 4;
    const r = data[p];
    const g = data[p + 1];
    const b = data[p + 2];

    if (chromaMode === 'dark_blue') {
      // Blue backdrop vs charcoal/silver/orange bear
      const blueExcess = b - Math.max(r, g);
      const d = colorDist(r, g, b, br, bg, bb);
      bgDist[i] = blueExcess > 16 ? Math.max(0, d - 16) : d + 40;
    } else {
      // Neutral very dark charcoal studio backdrop
      const d = colorDist(r, g, b, br, bg, bb);
      const lum = 0.299 * r + 0.587 * g + 0.114 * b;
      const maxC = Math.max(r, g, b);
      const minC = Math.min(r, g, b);
      const sat = maxC - minC;
      // Check pose-specific local glow zones (e.g. warm flame aura on studio backdrop)
      let inHaloZone = false;
      let inProtectZone = false;
      if (haloZones.length > 0 || protectZones.length > 0) {
        const px = (i % w) / w;
        const py = ((i - (i % w)) / w) / h;
        for (const z of haloZones) {
          if (px >= z.x0 && px <= z.x1 && py >= z.y0 && py <= z.y1 && lum < z.maxLum && sat <= z.maxSat) {
            inHaloZone = true;
            break;
          }
        }
        for (const z of protectZones) {
          if (px >= z.x0 && px <= z.x1 && py >= z.y0 && py <= z.y1) {
            inProtectZone = true;
            break;
          }
        }
      }
      // Protect warm reddish/orange fur, bright highlights, and saturated blue scarf/ice,
      // but classify connected low-luminance halo glow around flames/edges as background first.
      if (inProtectZone && d > 16) {
        bgDist[i] = d + 48;
      } else if (inHaloZone || (darkHaloMaxLum > 0 && lum < darkHaloMaxLum && sat <= darkHaloMaxSat)) {
        // Treat studio halo/glow directly connected to exterior as background
        bgDist[i] = Math.min(d, lowThresh + 6);
      } else if (sat > 24 && lum > 28) {
        bgDist[i] = d + sat * 1.3;
      } else if (lum > 76) {
        bgDist[i] = d + 48;
      } else {
        bgDist[i] = d;
      }
    }
  }

  // Border-seeded BFS flood fill for connected background region
  // Stops at strong foreground boundary so dark eyes/nostrils/mouth interior are NEVER erased!
  const visited = new Uint8Array(w * h);
  const queue = new Int32Array(w * h);
  let head = 0;
  let tail = 0;
  const seedThreshold = highThresh;

  const tryPush = (idx) => {
    if (visited[idx]) return;
    if (bgDist[idx] < seedThreshold) {
      visited[idx] = 1;
      queue[tail++] = idx;
    }
  };

  for (let x = 0; x < w; x++) {
    tryPush(x);
    tryPush((h - 1) * w + x);
  }
  for (let y = 0; y < h; y++) {
    tryPush(y * w);
    tryPush(y * w + (w - 1));
  }

  // For pose with floating flame / ice crystals, allow flood fill to walk around them cleanly.
  while (head < tail) {
    const idx = queue[head++];
    const x = idx % w;
    const y = (idx - x) / w;
    if (x > 0) tryPush(idx - 1);
    if (x < w - 1) tryPush(idx + 1);
    if (y > 0) tryPush(idx - w);
    if (y < h - 1) tryPush(idx + w);
  }

  // Compute alpha matte only within visited connected background (+ 1-3px boundary band)
  const alpha = new Float32Array(w * h);
  alpha.fill(1.0);

  for (let i = 0; i < w * h; i++) {
    if (!visited[i]) continue;
    const d = bgDist[i];
    if (d <= lowThresh) {
      alpha[i] = 0.0;
    } else if (d < highThresh) {
      // Smooth hermite S-curve ramp for anti-aliased fur edge
      const t = (d - lowThresh) / (highThresh - lowThresh);
      alpha[i] = t * t * (3 - 2 * t);
    } else {
      alpha[i] = 1.0;
    }
  }

  // Optionally drop tiny disconnected specks in outer margin (e.g. confetti noise away from bear)
  if (!keepFloatingParticles) {
    const comp = new Int32Array(w * h);
    let compId = 0;
    const compSizes = [0];
    const q2 = new Int32Array(w * h);
    for (let i = 0; i < w * h; i++) {
      if (alpha[i] < 0.08 || comp[i] !== 0) continue;
      compId++;
      let sz = 0;
      let qh = 0, qt = 0;
      comp[i] = compId;
      q2[qt++] = i;
      while (qh < qt) {
        const idx = q2[qh++];
        sz++;
        const x = idx % w;
        const y = (idx - x) / w;
        const nb = (n) => {
          if (alpha[n] >= 0.08 && comp[n] === 0) {
            comp[n] = compId;
            q2[qt++] = n;
          }
        };
        if (x > 0) nb(idx - 1);
        if (x < w - 1) nb(idx + 1);
        if (y > 0) nb(idx - w);
        if (y < h - 1) nb(idx + w);
      }
      compSizes[compId] = sz;
    }
    // Keep main bear body and (unless onlyLargestComponent) any large secondary object like flame/ice
    let maxSize = 0;
    let maxComp = 0;
    for (let c = 1; c <= compId; c++) {
      if (compSizes[c] > maxSize) {
        maxSize = compSizes[c];
        maxComp = c;
      }
    }
    const minKeep = Math.min(250, Math.floor(maxSize * 0.004));
    for (let i = 0; i < w * h; i++) {
      const c = comp[i];
      if (c > 0 && (onlyLargestComponent ? c !== maxComp : compSizes[c] < minKeep)) {
        alpha[i] = 0.0;
      }
    }
  }

  // Slight dark-fringe trim: drop semi-transparent low-saturation dark pixels touching exterior
  if (chromaMode === 'dark_neutral') {
    for (let i = 0; i < w * h; i++) {
      const a = alpha[i];
      if (a > 0 && a < 0.72) {
        const p = i * 4;
        const r = data[p];
        const g = data[p + 1];
        const b = data[p + 2];
        const lum = 0.299 * r + 0.587 * g + 0.114 * b;
        const sat = Math.max(r, g, b) - Math.min(r, g, b);
        if (lum < 58 && sat < 28) {
          alpha[i] = 0.0;
        }
      }
    }
  }

  // Slight alpha cleanup: erode ultra-faint dark halo (< 0.10 -> 0) and tighten semi-edge
  const out = new Uint8Array(w * h * 4);
  for (let i = 0; i < w * h; i++) {
    const p = i * 4;
    let a = alpha[i];
    if (a < 0.10) a = 0;
    if (a > 0.96) a = 1;

    let r = data[p];
    let g = data[p + 1];
    let b = data[p + 2];

    // Unmix studio background color from semi-transparent edge pixels
    // C_obs = a * C_fg + (1 - a) * C_bg  =>  C_fg = (C_obs - (1 - a) * C_bg) / a
    if (a > 0.05 && a < 0.98) {
      // Avoid crushing dark edge pixels to [0,0,0] on low-alpha fringe
      const safeA = Math.max(a, 0.35);
      r = (r - (1 - safeA) * br) / safeA;
      g = (g - (1 - safeA) * bg) / safeA;
      b = (b - (1 - safeA) * bb) / safeA;
    }

    out[p] = Math.max(0, Math.min(255, Math.round(r)));
    out[p + 1] = Math.max(0, Math.min(255, Math.round(g)));
    out[p + 2] = Math.max(0, Math.min(255, Math.round(b)));
    out[p + 3] = Math.round(a * 255);
  }

  // Edge decontamination / color bleed outward from opaque foreground into fringe & transparent border
  // Eliminates dark ring when composited onto #FFFFFF or #F7F8FA AND prevents bilinear dark fringe!
  const rgbScratch = new Uint8Array(out);
  for (let pass = 0; pass < despillPasses; pass++) {
    rgbScratch.set(out);
    for (let y = 1; y < h - 1; y++) {
      for (let x = 1; x < w - 1; x++) {
        const i = y * w + x;
        const p = i * 4;
        const a = rgbScratch[p + 3];
        if (a >= 245) continue; // Solid interior pixel

        let sr = 0, sg = 0, sb = 0, sw = 0;
        for (let dy = -1; dy <= 1; dy++) {
          for (let dx = -1; dx <= 1; dx++) {
            if (dx === 0 && dy === 0) continue;
            const np = ((y + dy) * w + (x + dx)) * 4;
            const na = rgbScratch[np + 3];
            if (na > 180) {
              const wt = na / 255;
              sr += rgbScratch[np] * wt;
              sg += rgbScratch[np + 1] * wt;
              sb += rgbScratch[np + 2] * wt;
              sw += wt;
            }
          }
        }
        if (sw > 0) {
          const nr = sr / sw;
          const ng = sg / sw;
          const nb = sb / sw;
          if (a === 0) {
            out[p] = Math.round(nr);
            out[p + 1] = Math.round(ng);
            out[p + 2] = Math.round(nb);
          } else {
            // Blend semi-transparent edge RGB strongly toward clean interior fur color
            // If pixel is darker than interior neighbor (dark studio halo), replace even more aggressively.
            const curLum = 0.299 * rgbScratch[p] + 0.587 * rgbScratch[p + 1] + 0.114 * rgbScratch[p + 2];
            const nbLum = 0.299 * nr + 0.587 * ng + 0.114 * nb;
            const isDarkFringe = curLum < Math.min(82, nbLum - 18);
            const blend = isDarkFringe
              ? 0.92
              : (1.0 - a / 255) * 0.84;
            out[p] = Math.round(rgbScratch[p] * (1 - blend) + nr * blend);
            out[p + 1] = Math.round(rgbScratch[p + 1] * (1 - blend) + ng * blend);
            out[p + 2] = Math.round(rgbScratch[p + 2] * (1 - blend) + nb * blend);
          }
        }
      }
    }
  }

  // Zero RGB only if far away from any opaque pixel? No, keeping bled RGB on 1-3px ring keeps WebP clean!
  return { raw: out, width: w, height: h };
}

/**
 * Encodes a sharp pipeline to WebP attempting to land within [minKB, maxKB].
 */
async function encodeWebpWithinBudget(sharpFn, maxBytes, startQuality = 88, minQuality = 52) {
  let quality = startQuality;
  let lastBuf = null;
  while (quality >= minQuality) {
    const buf = await sharpFn()
      .webp({ quality, alphaQuality: Math.min(100, quality + 6), effort: 6 })
      .toBuffer();
    lastBuf = buf;
    if (buf.length <= maxBytes) return { buf, quality };
    quality -= 4;
  }
  return { buf: lastBuf, quality: minQuality };
}

async function trimAndPlaceSquare(cutout, size, padRatio = 0.04) {
  const base = sharp(cutout.raw, {
    raw: { width: cutout.width, height: cutout.height, channels: 4 },
  });
  // Keep full 1:1 framing slightly trimmed around visible bear so poses feel consistent & balanced
  const trimmedPng = await base
    .trim({ threshold: 8 })
    .png()
    .toBuffer();

  const inner = Math.round(size * (1 - padRatio * 2));
  const resized = await sharp(trimmedPng)
    .resize(inner, inner, { fit: 'contain', background: { r: 0, g: 0, b: 0, alpha: 0 } })
    .png()
    .toBuffer();

  return sharp({
    create: { width: size, height: size, channels: 4, background: { r: 0, g: 0, b: 0, alpha: 0 } },
  })
    .composite([{ input: resized, gravity: 'south' }])
    .png()
    .toBuffer();
}

async function buildQaContactSheet(label, webpBuffers) {
  await fs.mkdir(QA_DIR, { recursive: true });
  const cell = 220;
  const cols = webpBuffers.length;
  const bgs = ['#FFFFFF', '#F7F8FA', '#0F1115'];
  const composites = [];

  for (let r = 0; r < bgs.length; r++) {
    const bgHex = bgs[r];
    for (let c = 0; c < cols; c++) {
      const thumb = await sharp(webpBuffers[c])
        .resize(cell - 16, cell - 16, { fit: 'contain', background: { r: 0, g: 0, b: 0, alpha: 0 } })
        .png()
        .toBuffer();
      const tile = await sharp({
        create: { width: cell, height: cell, channels: 4, background: bgHex },
      })
        .composite([{ input: thumb, gravity: 'center' }])
        .png()
        .toBuffer();
      composites.push({ input: tile, left: c * cell, top: r * cell });
    }
  }

  const outPath = path.join(QA_DIR, `qa_${label}.png`);
  await sharp({
    create: { width: cols * cell, height: bgs.length * cell, channels: 4, background: '#0F1115' },
  })
    .composite(composites)
    .png()
    .toFile(outPath);
  console.log(`  [QA] Saved contact sheet: ${path.relative(ROOT, outPath)}`);
}

async function processMascots() {
  console.log('\n=== 1. Mascot Poses (6 poses -> 512px Flutter + 256px Widget) ===');
  const qaBuffers = [];
  for (const pose of MASCOT_POSES) {
    const src = path.join(ROOT, 'design_sources', 'mascot', `bear_${pose}.jpg`);
    if (!(await exists(src))) {
      throw new Error(`Missing mascot master: ${src}`);
    }
    const cutout = await removeStudioBackground(src, {
      chromaMode: 'dark_neutral',
      lowThresh: pose === 'victory' ? 28 : pose === 'urgent' ? 26 : 22,
      highThresh: pose === 'victory' ? 68 : pose === 'urgent' ? 62 : 58,
      despillPasses: pose === 'urgent' ? 5 : 4,
      keepFloatingParticles: false,
      onlyLargestComponent: pose === 'victory' || pose === 'welcome' || pose === 'ready' || pose === 'sad',
      darkHaloMaxLum: pose === 'victory' ? 66 : pose === 'urgent' ? 48 : pose === 'freeze' ? 56 : 48,
      darkHaloMaxSat: pose === 'victory' ? 26 : pose === 'urgent' ? 22 : pose === 'freeze' ? 24 : 22,
      // Clear warm studio glow cast by the floating flame without eating shadowed lower-arm fur.
      haloZones: pose === 'urgent'
        ? [{ x0: 0.04, y0: 0.34, x1: 0.32, y1: 0.68, maxLum: 76, maxSat: 72 }]
        : [],
    });

    // Bottom-anchored 512x512 square matching original bust framing
    const fullPng = await sharp(cutout.raw, {
      raw: { width: cutout.width, height: cutout.height, channels: 4 },
    })
      .resize(512, 512, { fit: 'contain', background: { r: 0, g: 0, b: 0, alpha: 0 } })
      .png()
      .toBuffer();

    const { buf: buf512, quality: q512 } = await encodeWebpWithinBudget(
      () => sharp(fullPng),
      65 * 1024,
      90,
      58,
    );
    const dst512 = path.join(ROOT, 'assets', 'mascot', `bear_${pose}.webp`);
    await ensureDir(dst512);
    await fs.writeFile(dst512, buf512);

    const buf256Png = await sharp(fullPng)
      .resize(256, 256, { fit: 'contain', background: { r: 0, g: 0, b: 0, alpha: 0 } })
      .png()
      .toBuffer();
    const { buf: buf256, quality: q256 } = await encodeWebpWithinBudget(
      () => sharp(buf256Png),
      30 * 1024,
      88,
      56,
    );
    const dst256 = path.join(ROOT, 'android', 'app', 'src', 'main', 'res', 'drawable-nodpi', `bear_${pose}.webp`);
    await ensureDir(dst256);
    await fs.writeFile(dst256, buf256);

    console.log(
      `  [OK] bear_${pose}: 512=${(buf512.length / 1024).toFixed(1)}KB (q${q512}), 256=${(buf256.length / 1024).toFixed(1)}KB (q${q256})`,
    );
    qaBuffers.push(buf512);
  }

  if (QA_MODE) {
    await buildQaContactSheet('mascots', qaBuffers);
  }
}

async function processBearIcon() {
  console.log('\n=== 2. Mini Avatar bear_icon.webp (256x256, <=20 KB on #181B22) ===');
  const classicSrc = path.join(ROOT, 'design_sources', 'icons', 'classic.jpg');
  const fallbackSrc = path.join(ROOT, 'design_sources', 'mascot', 'bear_ready.jpg');
  const src = (await exists(classicSrc)) ? classicSrc : fallbackSrc;

  const cutout = await removeStudioBackground(src, {
    chromaMode: 'dark_neutral',
    lowThresh: 20,
    highThresh: 58,
    despillPasses: 3,
  });

  const fg = await sharp(cutout.raw, {
    raw: { width: cutout.width, height: cutout.height, channels: 4 },
  })
    .resize(240, 240, { fit: 'contain', background: { r: 0, g: 0, b: 0, alpha: 0 } })
    .png()
    .toBuffer();

  const composited = await sharp({
    create: { width: 256, height: 256, channels: 4, background: '#181B22' },
  })
    .composite([{ input: fg, gravity: 'center' }])
    .flatten({ background: '#181B22' })
    .png()
    .toBuffer();

  const { buf, quality } = await encodeWebpWithinBudget(
    () => sharp(composited),
    20 * 1024,
    88,
    50,
  );
  const dst = path.join(ROOT, 'assets', 'mascot', 'bear_icon.webp');
  await fs.writeFile(dst, buf);

  // Remove old flat JPG bear_icon if present
  const oldJpg = path.join(ROOT, 'assets', 'mascot', 'bear_icon.jpg');
  if (await exists(oldJpg)) await fs.unlink(oldJpg);

  console.log(`  [OK] bear_icon.webp: ${(buf.length / 1024).toFixed(1)}KB (q${quality})`);
}

function makeRadialGradientSvg(size, startHex, endHex, radiusPct = 72, centerYPct = 38) {
  return Buffer.from(
    `<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 ${size} ${size}">
      <defs>
        <radialGradient id="g" cx="50%" cy="${centerYPct}%" r="${radiusPct}%">
          <stop offset="0%" stop-color="${startHex}"/>
          <stop offset="100%" stop-color="${endHex}"/>
        </radialGradient>
      </defs>
      <rect width="${size}" height="${size}" fill="url(#g)"/>
    </svg>`,
  );
}

async function processIconSkins() {
  console.log('\n=== 3. Icon Skins (4 masters -> fg WebPs, legacy mipmaps, 192x192 previews, classic splash/store) ===');
  const qaPreviews = [];
  const qaCutouts = [];

  for (const skin of SKINS) {
    const src = path.join(ROOT, 'design_sources', 'icons', skin.master);
    if (!(await exists(src))) {
      console.warn(`  [SKIP] Missing icon master: ${src}`);
      continue;
    }

    const cutout = await removeStudioBackground(src, {
      chromaMode: skin.chromaMode,
      lowThresh: 20,
      highThresh: skin.chromaMode === 'dark_blue' ? 84 : 62,
      despillPasses: 4,
      onlyLargestComponent: true,
      darkHaloMaxLum: skin.chromaMode === 'dark_neutral' ? 48 : 0,
      darkHaloMaxSat: 24,
    });

    const masterCutout512 = await trimAndPlaceSquare(cutout, 512, 0.14);
    qaCutouts.push(masterCutout512);

    // 1. Foreground RGBA WebPs across densities (safe zone inside 66/108 dp)
    for (const d of DENSITIES) {
      const fgDst = path.join(ROOT, skin.fgDir(d.name));
      await ensureDir(fgDst);
      const fgInner = await sharp(masterCutout512)
        .resize(Math.round(d.fg * skin.fgScale), Math.round(d.fg * skin.fgScale), {
          fit: 'contain',
          background: { r: 0, g: 0, b: 0, alpha: 0 },
        })
        .toBuffer();
      const fgCanvas = await sharp({
        create: { width: d.fg, height: d.fg, channels: 4, background: { r: 0, g: 0, b: 0, alpha: 0 } },
      })
        .composite([{ input: fgInner, gravity: 'center' }])
        .png()
        .toBuffer();

      const { buf: fgWebp } = await encodeWebpWithinBudget(
        () => sharp(fgCanvas),
        d.name === 'xxxhdpi' ? 40 * 1024 : 28 * 1024,
        88,
        56,
      );
      await fs.writeFile(fgDst, fgWebp);

      // Remove old PNG foreground for classic if present
      if (skin.id === 'classic') {
        const oldFg = fgDst.replace(/\.webp$/, '.png');
        if (await exists(oldFg)) await fs.unlink(oldFg);
      }

      // 2. Legacy mipmap WebP for API 24-25 (rounded square with gradient background)
      const mipDst = path.join(ROOT, skin.legacyDir(d.name));
      await ensureDir(mipDst);
      const cornerR = Math.round(d.mipmap * 0.22);
      const maskSvg = Buffer.from(
        `<svg xmlns="http://www.w3.org/2000/svg" width="${d.mipmap}" height="${d.mipmap}">
          <rect width="${d.mipmap}" height="${d.mipmap}" rx="${cornerR}" ry="${cornerR}" fill="#FFFFFF"/>
        </svg>`,
      );
      const bgSvg = makeRadialGradientSvg(d.mipmap, skin.bgStops[0], skin.bgStops[1]);
      const fgMip = await sharp(masterCutout512)
        .resize(Math.round(d.mipmap * 0.96), Math.round(d.mipmap * 0.96), {
          fit: 'contain',
          background: { r: 0, g: 0, b: 0, alpha: 0 },
        })
        .toBuffer();

      const mipPng = await sharp(bgSvg)
        .resize(d.mipmap, d.mipmap)
        .composite([
          { input: fgMip, gravity: 'center' },
          { input: maskSvg, blend: 'dest-in' },
        ])
        .png()
        .toBuffer();
      const { buf: mipWebp } = await encodeWebpWithinBudget(
        () => sharp(mipPng),
        18 * 1024,
        88,
        56,
      );
      await fs.writeFile(mipDst, mipWebp);

      if (skin.id === 'classic') {
        const oldMip = mipDst.replace(/\.webp$/, '.png');
        if (await exists(oldMip)) await fs.unlink(oldMip);
      }
    }

    // 3. Flutter picker preview 192x192 WebP (<=12 KB)
    const prevBg = makeRadialGradientSvg(192, skin.bgStops[0], skin.bgStops[1]);
    const prevFg = await sharp(masterCutout512)
      .resize(184, 184, { fit: 'contain', background: { r: 0, g: 0, b: 0, alpha: 0 } })
      .toBuffer();
    const prevPng = await sharp(prevBg)
      .resize(192, 192)
      .composite([{ input: prevFg, gravity: 'center' }])
      .flatten({ background: skin.bgStops[1] })
      .png()
      .toBuffer();
    const { buf: prevWebp, quality: pq } = await encodeWebpWithinBudget(
      () => sharp(prevPng),
      12 * 1024,
      86,
      46,
    );
    const prevDst = path.join(ROOT, 'assets', 'icons', 'skins', `${skin.id}.webp`);
    await ensureDir(prevDst);
    await fs.writeFile(prevDst, prevWebp);
    qaPreviews.push(prevWebp);
    console.log(`  [OK] skin_${skin.id}: preview=${(prevWebp.length / 1024).toFixed(1)}KB (q${pq})`);

    // 4. Sync classic with store icon 512x512, web icons, and native splash screens
    if (skin.id === 'classic') {
      const storeBg = makeRadialGradientSvg(512, skin.bgStops[0], skin.bgStops[1]);
      const storeFg = await sharp(masterCutout512)
        .resize(476, 476, { fit: 'contain', background: { r: 0, g: 0, b: 0, alpha: 0 } })
        .toBuffer();
      const store512Png = await sharp(storeBg)
        .resize(512, 512)
        .composite([{ input: storeFg, gravity: 'center' }])
        .flatten({ background: skin.bgStops[1] })
        .png({ compressionLevel: 9, palette: false })
        .toBuffer();

      await fs.writeFile(path.join(ROOT, 'web', 'icons', 'Icon-512.png'), store512Png);
      await fs.writeFile(path.join(ROOT, 'web', 'icons', 'Icon-maskable-512.png'), store512Png);
      const store192Png = await sharp(store512Png).resize(192, 192).png({ compressionLevel: 9 }).toBuffer();
      await fs.writeFile(path.join(ROOT, 'web', 'icons', 'Icon-192.png'), store192Png);
      await fs.writeFile(path.join(ROOT, 'web', 'icons', 'Icon-maskable-192.png'), store192Png);

      // Update splash & android12splash PNGs across densities using transparent bear cutout
      for (const d of DENSITIES) {
        const spLogo = await sharp(masterCutout512)
          .resize(Math.round(d.splash * 0.80), Math.round(d.splash * 0.80), {
            fit: 'contain',
            background: { r: 0, g: 0, b: 0, alpha: 0 },
          })
          .toBuffer();
        await sharp({
          create: { width: d.splash, height: d.splash, channels: 4, background: { r: 0, g: 0, b: 0, alpha: 0 } },
        })
          .composite([{ input: spLogo, gravity: 'center' }])
          .png({ compressionLevel: 9 })
          .toFile(path.join(ROOT, 'android', 'app', 'src', 'main', 'res', `drawable-${d.name}`, 'splash.png'));

        const a12Logo = await sharp(masterCutout512)
          .resize(Math.round(d.a12splash * 0.62), Math.round(d.a12splash * 0.62), {
            fit: 'contain',
            background: { r: 0, g: 0, b: 0, alpha: 0 },
          })
          .toBuffer();
        const a12Buf = await sharp({
          create: { width: d.a12splash, height: d.a12splash, channels: 4, background: { r: 0, g: 0, b: 0, alpha: 0 } },
        })
          .composite([{ input: a12Logo, gravity: 'center' }])
          .png({ compressionLevel: 9 })
          .toBuffer();

        await fs.writeFile(
          path.join(ROOT, 'android', 'app', 'src', 'main', 'res', `drawable-${d.name}`, 'android12splash.png'),
          a12Buf,
        );
        await fs.writeFile(
          path.join(ROOT, 'android', 'app', 'src', 'main', 'res', `drawable-night-${d.name}`, 'android12splash.png'),
          a12Buf,
        );
      }
      console.log(`  [OK] Synced classic -> web/icons/Icon-512.png (${(store512Png.length / 1024).toFixed(1)}KB) & splash drawables`);
    }
  }

  if (QA_MODE && qaCutouts.length > 0) {
    await buildQaContactSheet('skin_cutouts', qaCutouts);
  }
}

async function processVictoryMilestones() {
  console.log('\n=== 4. Victory Milestone Backgrounds (720x1280 WebP, <=70 KB each) ===');
  for (const days of MILESTONES) {
    const src = path.join(ROOT, 'design_sources', 'victory', `milestone_${days}.jpg`);
    if (!(await exists(src))) {
      throw new Error(`Missing victory master: ${src}`);
    }
    const resized = await sharp(src)
      .resize(720, 1280, { fit: 'cover', position: 'center' })
      .toBuffer();
    const { buf, quality } = await encodeWebpWithinBudget(
      () => sharp(resized),
      70 * 1024,
      86,
      48,
    );
    const dst = path.join(ROOT, 'assets', 'victory', `milestone_${days}.webp`);
    await ensureDir(dst);
    await fs.writeFile(dst, buf);
    console.log(`  [OK] milestone_${days}.webp: ${(buf.length / 1024).toFixed(1)}KB (q${quality})`);
  }
}

async function processMascotLooks() {
  console.log('\n=== Wave 2.1. Mascot Looks (3 looks x ready/victory/icon -> Flutter + nodpi) ===');
  const qaReady = [];
  const qaVictory = [];
  const qaIcons = [];
  let flutterTotal = 0;
  let nodpiTotal = 0;

  for (const look of MASCOT_LOOKS) {
    for (const pose of MASCOT_LOOK_POSES) {
      const src = path.join(ROOT, 'design_sources', 'mascot', 'looks', look, `bear_${pose}.jpg`);
      if (!(await exists(src))) {
        throw new Error(`Missing mascot look master: ${src}`);
      }
      const isArctic = look === 'arctic_athlete';
      const isNeonVictory = look === 'neon_sprinter' && pose === 'victory';
      const cutout = await removeStudioBackground(src, {
        chromaMode: 'dark_neutral',
        // Wave 2 studio renders share a flat #13161C backdrop; keep darkHaloMaxSat tight
        // so neutral dark studio fringe is cleaned without eating colored headbands/wraps.
        lowThresh: isArctic ? 28 : 22,
        highThresh: isArctic ? 70 : (pose === 'victory' ? 58 : 54),
        despillPasses: (isArctic || isNeonVictory) ? 8 : 6,
        keepFloatingParticles: false,
        onlyLargestComponent: true,
        darkHaloMaxLum: isArctic ? 68 : 52,
        darkHaloMaxSat: isArctic ? 30 : 22,
        // Preserve dark navy inner shadow of neon_sprinter's raised left wrist wrap.
        protectZones: isNeonVictory
          ? [{ x0: 0.09, y0: 0.36, x1: 0.21, y1: 0.49 }]
          : [],
      });

      const fullPng = await sharp(cutout.raw, {
        raw: { width: cutout.width, height: cutout.height, channels: 4 },
      })
        .resize(512, 512, { fit: 'contain', background: { r: 0, g: 0, b: 0, alpha: 0 } })
        .png()
        .toBuffer();

      const { buf: buf512, quality: q512 } = await encodeWebpWithinBudget(
        () => sharp(fullPng),
        52 * 1024,
        84,
        54,
      );
      const dst512 = path.join(ROOT, 'assets', 'mascot', 'looks', look, `bear_${pose}.webp`);
      await ensureDir(dst512);
      await fs.writeFile(dst512, buf512);
      flutterTotal += buf512.length;

      const buf256Png = await sharp(fullPng)
        .resize(256, 256, { fit: 'contain', background: { r: 0, g: 0, b: 0, alpha: 0 } })
        .png()
        .toBuffer();
      const { buf: buf256, quality: q256 } = await encodeWebpWithinBudget(
        () => sharp(buf256Png),
        24 * 1024,
        82,
        52,
      );
      const dst256 = path.join(
        ROOT,
        'android',
        'app',
        'src',
        'main',
        'res',
        'drawable-nodpi',
        `bear_${look}_${pose}.webp`,
      );
      await ensureDir(dst256);
      await fs.writeFile(dst256, buf256);
      nodpiTotal += buf256.length;

      console.log(
        `  [OK] look ${look}/bear_${pose}: 512=${(buf512.length / 1024).toFixed(1)}KB (q${q512}), 256=${(buf256.length / 1024).toFixed(1)}KB (q${q256})`,
      );
      if (pose === 'ready') qaReady.push(buf512);
      else qaVictory.push(buf512);
    }

    // Mini avatar bear_icon.webp (256x256 flattened on #181B22)
    const iconSrc = path.join(ROOT, 'design_sources', 'mascot', 'looks', look, 'bear_icon.jpg');
    if (!(await exists(iconSrc))) {
      throw new Error(`Missing mascot look icon master: ${iconSrc}`);
    }
    const iconCutout = await removeStudioBackground(iconSrc, {
      chromaMode: 'dark_neutral',
      lowThresh: 20,
      highThresh: 58,
      despillPasses: 4,
      onlyLargestComponent: true,
      darkHaloMaxLum: 46,
      darkHaloMaxSat: 24,
    });
    const fgIcon = await sharp(iconCutout.raw, {
      raw: { width: iconCutout.width, height: iconCutout.height, channels: 4 },
    })
      .resize(240, 240, { fit: 'contain', background: { r: 0, g: 0, b: 0, alpha: 0 } })
      .png()
      .toBuffer();

    const composited = await sharp({
      create: { width: 256, height: 256, channels: 4, background: '#181B22' },
    })
      .composite([{ input: fgIcon, gravity: 'center' }])
      .flatten({ background: '#181B22' })
      .png()
      .toBuffer();

    const { buf: iconBuf, quality: iq } = await encodeWebpWithinBudget(
      () => sharp(composited),
      14 * 1024,
      86,
      50,
    );
    const iconDst = path.join(ROOT, 'assets', 'mascot', 'looks', look, 'bear_icon.webp');
    await ensureDir(iconDst);
    await fs.writeFile(iconDst, iconBuf);
    flutterTotal += iconBuf.length;
    qaIcons.push(iconBuf);
    console.log(`  [OK] look ${look}/bear_icon: ${(iconBuf.length / 1024).toFixed(1)}KB (q${iq})`);
  }

  console.log(
    `  Mascot looks subtotal: Flutter=${(flutterTotal / 1024).toFixed(1)}KB, nodpi=${(nodpiTotal / 1024).toFixed(1)}KB, sum=${((flutterTotal + nodpiTotal) / 1024).toFixed(1)}KB`,
  );

  if (QA_MODE) {
    await buildQaContactSheet('looks_ready', qaReady);
    await buildQaContactSheet('looks_victory', qaVictory);
    await buildQaContactSheet('looks_icon', qaIcons);
  }
}

async function processWave2IconSkins() {
  console.log('\n=== Wave 2.2. Purchasable Icon Skins (3 skins -> fg WebPs, legacy mipmaps, 192x192 previews) ===');
  const qaCutouts = [];
  const qaPreviews = [];
  let totalBytes = 0;

  for (const skin of WAVE2_SKINS) {
    const src = path.join(ROOT, 'design_sources', 'icons', skin.master);
    if (!(await exists(src))) {
      throw new Error(`Missing Wave 2 icon master: ${src}`);
    }

    const cutout = await removeStudioBackground(src, {
      chromaMode: skin.chromaMode,
      lowThresh: 20,
      highThresh: 62,
      despillPasses: 4,
      onlyLargestComponent: true,
      darkHaloMaxLum: 48,
      darkHaloMaxSat: 24,
    });

    const masterCutout512 = await trimAndPlaceSquare(cutout, 512, 0.14);
    qaCutouts.push(masterCutout512);

    for (const d of DENSITIES) {
      const fgDst = path.join(ROOT, skin.fgDir(d.name));
      await ensureDir(fgDst);
      const fgInner = await sharp(masterCutout512)
        .resize(Math.round(d.fg * skin.fgScale), Math.round(d.fg * skin.fgScale), {
          fit: 'contain',
          background: { r: 0, g: 0, b: 0, alpha: 0 },
        })
        .toBuffer();
      const fgCanvas = await sharp({
        create: { width: d.fg, height: d.fg, channels: 4, background: { r: 0, g: 0, b: 0, alpha: 0 } },
      })
        .composite([{ input: fgInner, gravity: 'center' }])
        .png()
        .toBuffer();

      const { buf: fgWebp } = await encodeWebpWithinBudget(
        () => sharp(fgCanvas),
        d.name === 'xxxhdpi' ? 32 * 1024 : 24 * 1024,
        84,
        52,
      );
      await fs.writeFile(fgDst, fgWebp);
      totalBytes += fgWebp.length;

      const mipDst = path.join(ROOT, skin.legacyDir(d.name));
      await ensureDir(mipDst);
      const cornerR = Math.round(d.mipmap * 0.22);
      const maskSvg = Buffer.from(
        `<svg xmlns="http://www.w3.org/2000/svg" width="${d.mipmap}" height="${d.mipmap}">
          <rect width="${d.mipmap}" height="${d.mipmap}" rx="${cornerR}" ry="${cornerR}" fill="#FFFFFF"/>
        </svg>`,
      );
      const bgSvg = makeRadialGradientSvg(d.mipmap, skin.bgStops[0], skin.bgStops[1]);
      const fgMip = await sharp(masterCutout512)
        .resize(Math.round(d.mipmap * 0.96), Math.round(d.mipmap * 0.96), {
          fit: 'contain',
          background: { r: 0, g: 0, b: 0, alpha: 0 },
        })
        .toBuffer();

      const mipPng = await sharp(bgSvg)
        .resize(d.mipmap, d.mipmap)
        .composite([
          { input: fgMip, gravity: 'center' },
          { input: maskSvg, blend: 'dest-in' },
        ])
        .png()
        .toBuffer();
      const { buf: mipWebp } = await encodeWebpWithinBudget(
        () => sharp(mipPng),
        16 * 1024,
        84,
        52,
      );
      await fs.writeFile(mipDst, mipWebp);
      totalBytes += mipWebp.length;
    }

    const prevBg = makeRadialGradientSvg(192, skin.bgStops[0], skin.bgStops[1]);
    const prevFg = await sharp(masterCutout512)
      .resize(184, 184, { fit: 'contain', background: { r: 0, g: 0, b: 0, alpha: 0 } })
      .toBuffer();
    const prevPng = await sharp(prevBg)
      .resize(192, 192)
      .composite([{ input: prevFg, gravity: 'center' }])
      .flatten({ background: skin.bgStops[1] })
      .png()
      .toBuffer();
    const { buf: prevWebp, quality: pq } = await encodeWebpWithinBudget(
      () => sharp(prevPng),
      12 * 1024,
      84,
      46,
    );
    const prevDst = path.join(ROOT, 'assets', 'icons', 'skins', `${skin.id}.webp`);
    await ensureDir(prevDst);
    await fs.writeFile(prevDst, prevWebp);
    totalBytes += prevWebp.length;
    qaPreviews.push(prevWebp);
    console.log(`  [OK] skin_${skin.id}: preview=${(prevWebp.length / 1024).toFixed(1)}KB (q${pq})`);
  }

  console.log(`  Wave 2 icon skins subtotal: ${(totalBytes / 1024).toFixed(1)}KB`);
  if (QA_MODE && qaCutouts.length > 0) {
    await buildQaContactSheet('wave2_skin_cutouts', qaCutouts);
    await buildQaContactSheet('wave2_skin_previews', qaPreviews);
  }
}

async function main() {
  console.log('FitStreak Asset Optimization Pipeline');
  const mascotsOnly = process.argv.includes('--mascots-only');
  const wave2Only = process.argv.includes('--wave2-only');
  if (wave2Only) {
    await processMascotLooks();
    await processWave2IconSkins();
    console.log('\nDone (Wave 2 only)!');
    return;
  }
  await processMascots();
  if (!mascotsOnly) {
    await processBearIcon();
    await processIconSkins();
    await processVictoryMilestones();
  }
  console.log('\nDone!');
}

main().catch((err) => {
  console.error('OPTIMIZE FAILED:', err);
  process.exit(1);
});
