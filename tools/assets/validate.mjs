/**
 * FitStreak v2.0 CI Asset Validator
 *
 * Verifies:
 *  - Completeness of all required v2.0 assets (mascot, icon skins, shields, icons, victory milestones)
 *  - Image dimensions, WebP/PNG format, alpha channel & transparent corners on cutouts
 *  - Per-file byte limits matching ADR-0011 & Ticket #38
 *  - Total v2.0 asset pack APK growth budget <= 1.5 MB (1,536 KB)
 *  - No hi-res `design_sources/` leaked into `assets/` or `pubspec.yaml`
 *  - Clean SVG markup (no embedded raster images or scripts) for flutter_svg compatibility
 *  - Zero legacy unused victory_{cardio,mobility,strength,general} assets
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
const DENSITIES = [
  { name: 'mdpi', fg: 108, mipmap: 48 },
  { name: 'hdpi', fg: 162, mipmap: 72 },
  { name: 'xhdpi', fg: 216, mipmap: 96 },
  { name: 'xxhdpi', fg: 324, mipmap: 144 },
  { name: 'xxxhdpi', fg: 432, mipmap: 192 },
];
const SKINS = ['classic', 'dark_athlete', 'fire_streak', 'gold_champion'];
const WAVE2_SKINS = ['emerald_pulse', 'arctic_ice', 'neon_indigo', 'streak_society'];
const MONTHLY_BADGES = ['01', '02', '03', '04', '05', '06', '07', '08', '09', '10', '11', '12'];
const DIVISIONS = ['bronze', 'silver', 'gold', 'sapphire', 'diamond'];
const MILESTONES = [14, 30, 60, 100];
const MILESTONE_BADGES = [3, 7, 14, 30, 60, 100];
const REQUIRED_ICONS = [
  'flame',
  'snowflake',
  'gem',
  'bolt',
  'crown',
  'trophy',
  'shield',
  'sparkles',
  'dumbbell',
  'target',
  'chest',
  'medal',
  'clock',
  'check_circle',
  'star',
  'flag',
  'calendar_check',
  'chart',
];

const BUDGET_TOTAL_BYTES = 1.5 * 1024 * 1024; // 1.5 MB hard budget for v2.0 APK asset growth
const BUDGET_WAVE2_BYTES = 1024 * 1024; // 1.0 MB hard budget for Wave 2 APK asset growth (#54)
const BUDGET_ASSETS_MASCOT_BYTES = 420 * 1024;
const BUDGET_NODPI_MASCOT_BYTES = 180 * 1024;

const errors = [];
const warnings = [];
const countedBytes = new Map(); // relPath -> bytes (v2.0 unique set included in APK)
const wave2CountedBytes = new Map(); // relPath -> bytes (Wave 2 unique set included in APK)

async function statFile(relPath) {
  const full = path.join(ROOT, relPath);
  try {
    const st = await fs.stat(full);
    return { full, bytes: st.size };
  } catch {
    return null;
  }
}

function recordError(msg) {
  errors.push(msg);
  console.error(`  [FAIL] ${msg}`);
}

function recordWarn(msg) {
  warnings.push(msg);
  console.warn(`  [WARN] ${msg}`);
}

function kb(bytes) {
  return `${(bytes / 1024).toFixed(1)} KB`;
}

async function checkImage(relPath, spec) {
  const info = await statFile(relPath);
  if (!info) {
    recordError(`Missing file: ${relPath}`);
    return 0;
  }
  if (spec.countInBudget !== false) {
    if (spec.wave === 2) {
      wave2CountedBytes.set(relPath, info.bytes);
    } else {
      countedBytes.set(relPath, info.bytes);
    }
  }
  if (spec.maxBytes && info.bytes > spec.maxBytes) {
    recordError(`${relPath}: size ${kb(info.bytes)} exceeds max ${kb(spec.maxBytes)}`);
  }
  if (spec.minBytes && info.bytes < spec.minBytes) {
    recordWarn(`${relPath}: size ${kb(info.bytes)} is below target min ${kb(spec.minBytes)}`);
  }

  const meta = await sharp(info.full).metadata();
  if (spec.format && meta.format !== spec.format) {
    recordError(`${relPath}: format ${meta.format} != expected ${spec.format}`);
  }
  if (spec.width && meta.width !== spec.width) {
    recordError(`${relPath}: width ${meta.width} != expected ${spec.width}`);
  }
  if (spec.height && meta.height !== spec.height) {
    recordError(`${relPath}: height ${meta.height} != expected ${spec.height}`);
  }
  if (spec.requireAlpha) {
    if (!meta.hasAlpha) {
      recordError(`${relPath}: missing alpha channel`);
    } else {
      // Verify at least the top-left & top-right corners are transparent
      const { data, info: rawInfo } = await sharp(info.full)
        .ensureAlpha()
        .raw()
        .toBuffer({ resolveWithObject: true });
      const tlA = data[3];
      const trA = data[(rawInfo.width - 1) * 4 + 3];
      if (tlA > 12 || trA > 12) {
        recordError(`${relPath}: top corners are not transparent (tlA=${tlA}, trA=${trA})`);
      }
      // Ensure subject is not accidentally completely transparent
      let opaquePixels = 0;
      for (let i = 3; i < data.length; i += 4) {
        if (data[i] > 200) opaquePixels++;
      }
      const opaqueRatio = opaquePixels / (rawInfo.width * rawInfo.height);
      if (opaqueRatio < 0.08) {
        recordError(`${relPath}: image appears empty (opaqueRatio=${(opaqueRatio * 100).toFixed(1)}%)`);
      }

      if (spec.checkAlphaHalo) {
        let semiCount = 0;
        let darkDesatCount = 0;
        let veryDarkDesatCount = 0;
        for (let i = 0; i < data.length; i += 4) {
          const a = data[i + 3];
          if (a < 24 || a > 220) continue;
          semiCount++;
          const r = data[i];
          const g = data[i + 1];
          const b = data[i + 2];
          const lum = 0.299 * r + 0.587 * g + 0.114 * b;
          const sat = Math.max(r, g, b) - Math.min(r, g, b);
          if (lum < 58 && sat < 24) darkDesatCount++;
          if (lum < 40 && sat < 24) veryDarkDesatCount++;
        }
        if (semiCount > 0) {
          const darkRatio = darkDesatCount / semiCount;
          const veryDarkRatio = veryDarkDesatCount / semiCount;
          if (darkRatio > 0.12) {
            recordError(
              `${relPath}: dark desaturated alpha halo detected (${darkDesatCount}/${semiCount} = ${(darkRatio * 100).toFixed(2)}% > 12.0%)`,
            );
          }
          if (veryDarkRatio > 0.04) {
            recordError(
              `${relPath}: very dark desaturated alpha halo detected (${veryDarkDesatCount}/${semiCount} = ${(veryDarkRatio * 100).toFixed(2)}% > 4.0%)`,
            );
          }
        }
        if (spec.flameHaloZone) {
          const { x0, y0, x1, y1, maxLum, maxSat, maxPixels } = spec.flameHaloZone;
          const sx = Math.floor(rawInfo.width * x0);
          const ex = Math.floor(rawInfo.width * x1);
          const sy = Math.floor(rawInfo.height * y0);
          const ey = Math.floor(rawInfo.height * y1);
          let blobPixels = 0;
          for (let y = sy; y < ey; y++) {
            for (let x = sx; x < ex; x++) {
              const p = (y * rawInfo.width + x) * 4;
              if (data[p + 3] <= 200) continue;
              const r = data[p];
              const g = data[p + 1];
              const b = data[p + 2];
              const lum = 0.299 * r + 0.587 * g + 0.114 * b;
              const sat = Math.max(r, g, b) - Math.min(r, g, b);
              if (lum < maxLum && sat < maxSat) blobPixels++;
            }
          }
          if (blobPixels > maxPixels) {
            recordError(
              `${relPath}: opaque dark halo around prop detected (${blobPixels} px > ${maxPixels} px)`,
            );
          }
        }
      }
    }
  }
  return info.bytes;
}

async function checkSvg(relPath, maxBytes, { wave = 1 } = {}) {
  const info = await statFile(relPath);
  if (!info) {
    recordError(`Missing SVG: ${relPath}`);
    return 0;
  }
  if (wave === 2) {
    wave2CountedBytes.set(relPath, info.bytes);
  } else {
    countedBytes.set(relPath, info.bytes);
  }
  if (info.bytes > maxBytes) {
    recordError(`${relPath}: SVG size ${kb(info.bytes)} exceeds max ${kb(maxBytes)}`);
  }
  const content = await fs.readFile(info.full, 'utf8');
  if (!content.includes('<svg') || !content.includes('viewBox=')) {
    recordError(`${relPath}: invalid SVG (missing <svg> or viewBox)`);
  }
  if (/<script|<image|data:image|var\(--/i.test(content)) {
    recordError(`${relPath}: SVG contains unsupported tag/CSS var for flutter_svg`);
  }
  return info.bytes;
}

async function checkXml(relPath, { wave = 1 } = {}) {
  const info = await statFile(relPath);
  if (!info) {
    recordError(`Missing XML: ${relPath}`);
    return 0;
  }
  if (wave === 2) {
    wave2CountedBytes.set(relPath, info.bytes);
  } else {
    countedBytes.set(relPath, info.bytes);
  }
  const content = await fs.readFile(info.full, 'utf8');
  if (!content.trim().startsWith('<?xml')) {
    recordError(`${relPath}: missing XML declaration`);
  }
  return info.bytes;
}

async function checkPubspecAndSources() {
  console.log('\n[1/7] Checking pubspec.yaml & design_sources isolation...');
  const pubspec = await fs.readFile(path.join(ROOT, 'pubspec.yaml'), 'utf8');
  if (/design_sources/i.test(pubspec)) {
    recordError('pubspec.yaml must NOT declare design_sources/!');
  }
  for (const dir of [
    'assets/mascot/',
    ...MASCOT_LOOKS.map((look) => `assets/mascot/looks/${look}/`),
    'assets/victory/',
    'assets/badges/',
    'assets/icons/',
    'assets/icons/skins/',
  ]) {
    if (!pubspec.includes(dir)) {
      recordError(`pubspec.yaml is missing asset directory: ${dir}`);
    }
  }
  // Ensure no hi-res JPG leaked into assets/mascot or look subdirectories
  const mascotDir = await fs.readdir(path.join(ROOT, 'assets', 'mascot'));
  for (const f of mascotDir) {
    if (/\.(jpe?g|png)$/i.test(f)) {
      recordError(`assets/mascot/${f}: only optimized .webp files allowed in assets/mascot/`);
    }
  }
  for (const look of MASCOT_LOOKS) {
    const lookDirPath = path.join(ROOT, 'assets', 'mascot', 'looks', look);
    try {
      const lookFiles = await fs.readdir(lookDirPath);
      for (const f of lookFiles) {
        if (/\.(jpe?g|png)$/i.test(f)) {
          recordError(`assets/mascot/looks/${look}/${f}: only optimized .webp files allowed`);
        }
      }
    } catch {
      recordError(`Missing mascot look directory: assets/mascot/looks/${look}/`);
    }
  }
  const victoryDir = await fs.readdir(path.join(ROOT, 'assets', 'victory'));
  for (const f of victoryDir) {
    if (/victory_(cardio|mobility|strength|general)/i.test(f)) {
      recordError(`assets/victory/${f}: legacy workout-type victory slot must be removed`);
    }
  }
}

async function checkMascots() {
  console.log('[2/7] Checking 6 mascot poses + bear_icon...');
  let mascot512Total = 0;
  let mascot256Total = 0;
  for (const pose of MASCOT_POSES) {
    const flameHalo512 = pose === 'urgent'
      ? { x0: 0.04, y0: 0.35, x1: 0.31, y1: 0.68, maxLum: 72, maxSat: 68, maxPixels: 30 }
      : undefined;
    const flameHalo256 = pose === 'urgent'
      ? { x0: 0.04, y0: 0.35, x1: 0.31, y1: 0.68, maxLum: 72, maxSat: 68, maxPixels: 12 }
      : undefined;
    mascot512Total += await checkImage(`assets/mascot/bear_${pose}.webp`, {
      format: 'webp',
      width: 512,
      height: 512,
      requireAlpha: true,
      checkAlphaHalo: true,
      flameHaloZone: flameHalo512,
      minBytes: 20 * 1024,
      maxBytes: 65 * 1024,
    });
    mascot256Total += await checkImage(`android/app/src/main/res/drawable-nodpi/bear_${pose}.webp`, {
      format: 'webp',
      width: 256,
      height: 256,
      requireAlpha: true,
      checkAlphaHalo: true,
      flameHaloZone: flameHalo256,
      minBytes: 8 * 1024,
      maxBytes: 30 * 1024,
    });
  }
  mascot512Total += await checkImage('assets/mascot/bear_icon.webp', {
    format: 'webp',
    width: 256,
    height: 256,
    maxBytes: 20 * 1024,
  });

  console.log(`  assets/mascot/ total: ${kb(mascot512Total)} (budget ${kb(BUDGET_ASSETS_MASCOT_BYTES)})`);
  console.log(`  drawable-nodpi/ bear_*.webp total: ${kb(mascot256Total)} (budget ${kb(BUDGET_NODPI_MASCOT_BYTES)})`);
  if (mascot512Total > BUDGET_ASSETS_MASCOT_BYTES) {
    recordError(`assets/mascot/ exceeds ${kb(BUDGET_ASSETS_MASCOT_BYTES)}: ${kb(mascot512Total)}`);
  }
  if (mascot256Total > BUDGET_NODPI_MASCOT_BYTES) {
    recordError(`drawable-nodpi/ mascot budget exceeds ${kb(BUDGET_NODPI_MASCOT_BYTES)}: ${kb(mascot256Total)}`);
  }
}

async function checkIconSkins() {
  console.log('[3/7] Checking 4 icon skins, monochrome, legacy mipmaps, previews & store icon...');
  await checkXml('android/app/src/main/res/drawable/ic_launcher_monochrome.xml');
  await checkXml('android/app/src/main/res/drawable/ic_launcher_background.xml');
  await checkXml('android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml');

  const monoXml = await fs.readFile(path.join(ROOT, 'android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml'), 'utf8');
  if (!monoXml.includes('<monochrome')) {
    recordError('ic_launcher.xml is missing <monochrome> layer');
  }

  for (const skin of SKINS) {
    const isClassic = skin === 'classic';
    if (!isClassic) {
      await checkXml(`android/app/src/iconSkins/res/drawable/ic_launcher_${skin}_background.xml`);
      const adaptivePath = `android/app/src/iconSkins/res/mipmap-anydpi-v26/ic_launcher_${skin}.xml`;
      await checkXml(adaptivePath);
      const xml = await fs.readFile(path.join(ROOT, adaptivePath), 'utf8');
      if (!xml.includes('ic_launcher_monochrome')) {
        recordError(`${adaptivePath}: must reuse shared @drawable/ic_launcher_monochrome`);
      }
    }

    for (const d of DENSITIES) {
      const fgPath = isClassic
        ? `android/app/src/main/res/drawable-${d.name}/ic_launcher_foreground.webp`
        : `android/app/src/iconSkins/res/drawable-${d.name}/ic_launcher_${skin}_foreground.webp`;
      await checkImage(fgPath, {
        format: 'webp',
        width: d.fg,
        height: d.fg,
        requireAlpha: true,
        maxBytes: 40 * 1024,
      });

      const mipPath = isClassic
        ? `android/app/src/main/res/mipmap-${d.name}/ic_launcher.webp`
        : `android/app/src/iconSkins/res/mipmap-${d.name}/ic_launcher_${skin}.webp`;
      await checkImage(mipPath, {
        format: 'webp',
        width: d.mipmap,
        height: d.mipmap,
        maxBytes: 18 * 1024,
      });
    }

    await checkImage(`assets/icons/skins/${skin}.webp`, {
      format: 'webp',
      width: 192,
      height: 192,
      maxBytes: 12 * 1024,
    });
  }

  // Store icon 512x512 (outside APK, not counted in APK budget)
  await checkImage('web/icons/Icon-512.png', {
    format: 'png',
    width: 512,
    height: 512,
    maxBytes: 350 * 1024,
    countInBudget: false,
  });
}

async function checkSvgPacks() {
  console.log('[4/7] Checking 5 league division shields, 6 milestone badges & 24x24 SVG icons...');
  for (const div of DIVISIONS) {
    await checkSvg(`assets/badges/league_${div}.svg`, 5 * 1024);
  }
  for (const ms of MILESTONE_BADGES) {
    await checkSvg(`assets/badges/milestone_${ms}.svg`, 5 * 1024);
  }
  for (const name of REQUIRED_ICONS) {
    await checkSvg(`assets/icons/${name}.svg`, 4 * 1024);
  }
}

async function checkVictoryMilestones() {
  console.log('[5/7] Checking 4 milestone victory WebP backgrounds...');
  for (const days of MILESTONES) {
    await checkImage(`assets/victory/milestone_${days}.webp`, {
      format: 'webp',
      width: 720,
      height: 1280,
      maxBytes: 70 * 1024,
    });
  }
}

async function checkWave2Assets() {
  console.log('[6/8] Checking Wave 2 mascot looks (3x3 Showcase Kit), 4 Wave 2 icon skins & 12 monthly SVG badges...');
  let looksFlutterTotal = 0;
  let looksNodpiTotal = 0;
  for (const look of MASCOT_LOOKS) {
    for (const pose of MASCOT_LOOK_POSES) {
      looksFlutterTotal += await checkImage(`assets/mascot/looks/${look}/bear_${pose}.webp`, {
        format: 'webp',
        width: 512,
        height: 512,
        requireAlpha: true,
        checkAlphaHalo: true,
        minBytes: 12 * 1024,
        maxBytes: 52 * 1024,
        wave: 2,
      });
      looksNodpiTotal += await checkImage(
        `android/app/src/main/res/drawable-nodpi/bear_${look}_${pose}.webp`,
        {
          format: 'webp',
          width: 256,
          height: 256,
          requireAlpha: true,
          checkAlphaHalo: true,
          minBytes: 5 * 1024,
          maxBytes: 24 * 1024,
          wave: 2,
        },
      );
    }
    looksFlutterTotal += await checkImage(`assets/mascot/looks/${look}/bear_icon.webp`, {
      format: 'webp',
      width: 256,
      height: 256,
      maxBytes: 14 * 1024,
      wave: 2,
    });
  }
  console.log(
    `  Wave 2 mascot looks: Flutter=${kb(looksFlutterTotal)}, drawable-nodpi=${kb(looksNodpiTotal)}`,
  );

  for (const skin of WAVE2_SKINS) {
    await checkXml(`android/app/src/iconSkins/res/drawable/ic_launcher_${skin}_background.xml`, {
      wave: 2,
    });
    const adaptivePath = `android/app/src/iconSkins/res/mipmap-anydpi-v26/ic_launcher_${skin}.xml`;
    await checkXml(adaptivePath, { wave: 2 });
    const xml = await fs.readFile(path.join(ROOT, adaptivePath), 'utf8').catch(() => '');
    if (xml && !xml.includes('ic_launcher_monochrome')) {
      recordError(`${adaptivePath}: must reuse shared @drawable/ic_launcher_monochrome`);
    }

    for (const d of DENSITIES) {
      await checkImage(`android/app/src/iconSkins/res/drawable-${d.name}/ic_launcher_${skin}_foreground.webp`, {
        format: 'webp',
        width: d.fg,
        height: d.fg,
        requireAlpha: true,
        maxBytes: 40 * 1024,
        wave: 2,
      });
      await checkImage(`android/app/src/iconSkins/res/mipmap-${d.name}/ic_launcher_${skin}.webp`, {
        format: 'webp',
        width: d.mipmap,
        height: d.mipmap,
        maxBytes: 18 * 1024,
        wave: 2,
      });
    }

    await checkImage(`assets/icons/skins/${skin}.webp`, {
      format: 'webp',
      width: 192,
      height: 192,
      maxBytes: 12 * 1024,
      wave: 2,
    });
  }

  let monthlyBadgesTotal = 0;
  for (const mm of MONTHLY_BADGES) {
    monthlyBadgesTotal += await checkSvg(`assets/badges/monthly_${mm}.svg`, 5 * 1024, {
      wave: 2,
    });
  }
  console.log(`  Wave 2 monthly SVG badges (12): ${kb(monthlyBadgesTotal)}`);
}

async function checkDesignSources() {
  console.log('[7/8] Checking design_sources/ hi-res masters exist outside bundle...');
  for (const pose of MASCOT_POSES) {
    if (!(await statFile(`design_sources/mascot/bear_${pose}.jpg`))) {
      recordError(`Missing hi-res mascot source: design_sources/mascot/bear_${pose}.jpg`);
    }
  }
  for (const look of MASCOT_LOOKS) {
    for (const pose of [...MASCOT_LOOK_POSES, 'icon']) {
      if (!(await statFile(`design_sources/mascot/looks/${look}/bear_${pose}.jpg`))) {
        recordError(`Missing hi-res mascot look source: design_sources/mascot/looks/${look}/bear_${pose}.jpg`);
      }
    }
  }
  for (const skin of [...SKINS, ...WAVE2_SKINS]) {
    if (!(await statFile(`design_sources/icons/${skin}.jpg`))) {
      recordError(`Missing hi-res skin source: design_sources/icons/${skin}.jpg`);
    }
  }
  for (const days of MILESTONES) {
    if (!(await statFile(`design_sources/victory/milestone_${days}.jpg`))) {
      recordError(`Missing hi-res victory source: design_sources/victory/milestone_${days}.jpg`);
    }
  }
}

async function checkTotalBudget() {
  console.log('[8/8] Checking v2.0 (<= 1.5 MB) and Wave 2 (<= 1.0 MB) APK asset growth budgets...');
  let totalV2 = 0;
  for (const bytes of countedBytes.values()) totalV2 += bytes;
  console.log(`  Counted unique v2.0 APK pack files: ${countedBytes.size}`);
  console.log(`  Total v2.0 asset pack size: ${kb(totalV2)} (${(totalV2 / (1024 * 1024)).toFixed(2)} MB) / budget 1.50 MB`);
  if (totalV2 > BUDGET_TOTAL_BYTES) {
    recordError(`Total v2.0 asset pack ${kb(totalV2)} exceeds 1.5 MB budget!`);
  }

  let totalWave2 = 0;
  for (const bytes of wave2CountedBytes.values()) totalWave2 += bytes;
  console.log(`  Counted unique Wave 2 APK pack files: ${wave2CountedBytes.size}`);
  console.log(`  Total Wave 2 asset growth: ${kb(totalWave2)} (${(totalWave2 / (1024 * 1024)).toFixed(2)} MB) / budget 1.00 MB`);
  if (totalWave2 > BUDGET_WAVE2_BYTES) {
    recordError(`Total Wave 2 asset growth ${kb(totalWave2)} exceeds 1.0 MB (1,024 KB) budget!`);
  }
}

async function main() {
  console.log('=== FitStreak v2.0 + Wave 2 CI Asset Validator ===');
  await checkPubspecAndSources();
  await checkMascots();
  await checkIconSkins();
  await checkSvgPacks();
  await checkVictoryMilestones();
  await checkWave2Assets();
  await checkDesignSources();
  await checkTotalBudget();

  console.log(`\nSummary: ${errors.length} error(s), ${warnings.length} warning(s).`);
  if (errors.length > 0) {
    process.exit(1);
  }
}

main().catch((err) => {
  console.error('VALIDATOR CRASHED:', err);
  process.exit(1);
});
