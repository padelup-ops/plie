// Les affiches « iPhone Duo » de la fiche App Store : 2007 × 2853, faites à partir de captures de la vraie app
// prises aux tailles des deux écrans du Duo (fermé 466 × 678, ouvert 951 × 669 ou 669 × 951).
//   npm run store:duo        → store/fr/duo/*.png et store/en/duo/*.png
// Les captures brutes vont dans store/shots-duo/ (non gardées). L'historique est fabriqué comme pour le film
// (film/seed.mjs) ; la charnière est annoncée à la page comme le ferait l'app iPhone. Aucun prix sur les affiches.
import { createRequire } from 'node:module';
import { mkdir, readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { serve } from '../scripts/serve.mjs';
import { fakeBridge, priceFor, seedHistory } from '../film/seed.mjs';
import { liveShots } from '../film/live-shots.mjs';

const { chromium } = createRequire(import.meta.url)('playwright');
const here = p => fileURLToPath(new URL(p, import.meta.url));
const LANGS = (process.env.STORE_LANG || 'fr,en').split(',');
const LOCALE = { fr: 'fr-FR', en: 'en-GB' };
const OPEN = [951, 669], TALL = [669, 951], CLOSED = [466, 678];

const PORT = 8798;
const server = await serve(PORT);
const browser = await chromium.launch();
const problems = [];

// ---------------------------------------------------------------------------------------------------------
// 1. Les captures

async function capture(lang) {
  const out = here(`./shots-duo/${lang}/`);
  await mkdir(out, { recursive: true });
  const context = await browser.newContext({ viewport: { width: OPEN[0], height: OPEN[1] }, deviceScaleFactor: 3, locale: LOCALE[lang], colorScheme: 'light', reducedMotion: 'reduce' });
  await context.addInitScript(fakeBridge, priceFor(LOCALE[lang]));
  const page = await context.newPage();
  page.on('console', m => { if (m.type() === 'error') problems.push(`${lang} : ${m.text()}`); });
  page.on('pageerror', e => problems.push(`${lang} page : ${e.message}`));
  const tap = async (selector, nth = 0) => page.locator(selector).nth(nth).click({ timeout: 5000 }).catch(e => problems.push(`${lang} ${selector} : ${e.message.split('\n')[0]}`));
  const shot = async name => { await page.waitForTimeout(450); await page.screenshot({ path: `${out}${name}.png` }); };
  const pose = async ([w, h], hinge = null) => {
    await page.setViewportSize({ width: w, height: h });
    await page.evaluate(hinge => window.__carrure.setHinge(hinge), hinge);
    await page.waitForTimeout(200);
  };

  await page.goto(`http://localhost:${PORT}/`);
  await tap('[data-act="start"]');
  await tap('.option[data-v="muscle"]'); await tap('[data-act="next"]');
  await tap('.option[data-v="2"]'); await tap('[data-act="next"]');
  await tap('.option[data-v="gym"]'); await tap('[data-act="next"]');
  await tap('.chip[data-v="4"]'); await tap('[data-act="next"]');
  await page.waitForSelector('.onb.ready');
  await tap('[data-act="next"]');
  await page.waitForSelector('#tabs button');
  await page.evaluate(seedHistory);
  await page.reload();
  await page.waitForSelector('#tabs button');

  // Ouvert comme un livre.
  await pose(OPEN);
  await shot('book-today');
  await tap('#tabs [data-tab="progress"]');
  await shot('book-progress');
  await tap('#tabs [data-tab="library"]');
  await tap('.ex-row[data-ex="back_squat"]');
  await page.waitForSelector('#exercise', { timeout: 3000 }).catch(() => problems.push(`${lang} : fiche d'exercice introuvable`));
  await page.waitForTimeout(600);
  // Animations réduites : le dessin est fixe, au milieu du geste, avec son bouton de lecture.
  await page.waitForFunction(() => document.querySelector('#exercise .mv')?.dataset.frame > 0, null, { timeout: 5000 }).catch(() => problems.push(`${lang} : geste non dessiné`));
  await shot('book-exercise');
  await tap('#exercise [data-act="close"]');
  await tap('#tabs [data-tab="today"]');

  // La séance : deux séries validées, le repos en cours.
  await tap('[data-act="start"]');
  await page.waitForSelector('[data-act="check"]');
  await tap('[data-act="check"]', 0);
  await page.waitForSelector('#rest-dock:not([hidden])', { timeout: 3000 }).catch(() => problems.push(`${lang} : pas de repos après la première série`));
  await tap('[data-act="rest-skip"]');
  await tap('[data-act="check"]', 1);
  await page.waitForSelector('#rest-dock:not([hidden])', { timeout: 3000 }).catch(() => problems.push(`${lang} : pas de repos après la deuxième série`));
  await page.waitForTimeout(1300);
  await shot('book-workout');
  // Posé à moitié plié : le tableau d'affichage sur la moitié debout.
  await pose(TALL, { status: 'partial', angle: 100 });
  await shot('table-rest');
  await pose(OPEN);
  await liveShots(page, name => page.screenshot({ path: `${out}${name}.png` }));

  // Fermé : la séance du jour.
  await page.evaluate(async () => { const store = await import('/js/store.js'); store.update(s => { s.active = null; }); store.flush(); });
  await page.reload();
  await page.waitForSelector('#tabs button');
  await pose(CLOSED);
  await shot('closed-today');
  await context.close();
}

// ---------------------------------------------------------------------------------------------------------
// 2. Les affiches

const RED = '#d6302b', BLUE = '#1f4fd1', YELLOW = '#f5b914', GREEN = '#17804a', INK = '#141312', PAPER = '#f0ebdf', LIGHT = '#fbf8f1';
const POSTERS = [
  { name: 'today', tone: [RED, LIGHT], zero: true, fr: ['ABONNEMENT.', 'COMPTE.', 'PUB.'], en: ['SUBSCRIPTIONS.', 'ACCOUNTS.', 'ADS.'],
    stage: s => `<div class="duo open"><img src="${s('book-today')}"></div>` },
  { name: 'board', tone: [BLUE, LIGHT], fr: ['POSE-LE.', 'LE CHRONO', 'SE LIT DE LOIN.'], en: ['SET IT DOWN.', 'READ THE CLOCK', 'FROM AFAR.'],
    notes: { fr: ['DEBOUT', 'L\'exercice et le chrono, en grand.', 'À PLAT', 'Tes séries, sous les doigts.'], en: ['UPRIGHT', 'The lift and the clock, writ large.', 'FLAT', 'Your sets, under your fingers.'] },
    stage: (s, n) => `<div class="duo tall"><img src="${s('table-rest')}"></div>
      <div class="notes"><p><b>${n[0]}</b>${n[1]}</p><p><b>${n[2]}</b>${n[3]}</p></div>` },
  { name: 'live', tone: [INK, PAPER], fr: ['TA SÉRIE,', 'EN PLEIN ÉCRAN.'], en: ['YOUR SET,', 'FULL SCREEN.'],
    stage: s => `<div class="duo open"><img src="${s('live-set')}"></div>` },
  { name: 'workout', tone: [YELLOW, INK], fr: ['L\'EXERCICE À GAUCHE,', 'TES SÉRIES À DROITE.'], en: ['THE LIFT ON THE LEFT,', 'YOUR SETS ON THE RIGHT.'],
    stage: s => `<div class="duo open"><img src="${s('book-workout')}"></div>` },
  { name: 'progress', tone: [GREEN, LIGHT], fr: ['TOUT TON SUIVI,', 'SANS LIMITE.'], en: ['YOUR PROGRESS,', 'NO LIMIT.'],
    stage: s => `<div class="duo open"><img src="${s('book-progress')}"></div>` },
  { name: 'exercise', tone: [BLUE, LIGHT], fr: ['153 EXERCICES,', 'TOUS ANIMÉS.'], en: ['153 EXERCISES,', 'ALL ANIMATED.'],
    stage: s => `<div class="duo open"><img src="${s('book-exercise')}"></div>` },
  { name: 'closed', tone: [PAPER, INK], fr: ['FERMÉ DANS LA POCHE,', 'OUVERT À LA SALLE.'], en: ['CLOSED IN YOUR POCKET,', 'OPEN AT THE GYM.'],
    stage: s => `<div class="pair"><div class="duo open"><img src="${s('book-today')}"></div><div class="duo closed"><img src="${s('closed-today')}"></div></div>` }
];

const data = async file => `data:${file.endsWith('woff2') ? 'font/woff2' : 'image/png'};base64,${(await readFile(file)).toString('base64')}`;

async function compose(lang) {
  const dir = here(`./${lang}/duo/`);
  await mkdir(dir, { recursive: true });
  const font = await data(here('../public/fonts/big-shoulders-display-latin-wght-normal.woff2'));
  const shots = {};
  for (const name of ['book-today', 'book-progress', 'book-exercise', 'book-workout', 'table-rest', 'closed-today', 'live-set']) shots[name] = await data(here(`./shots-duo/${lang}/${name}.png`));
  const page = await (await browser.newContext({ viewport: { width: 669, height: 951 }, deviceScaleFactor: 3 })).newPage();
  for (const [i, p] of POSTERS.entries()) {
    const [ground, text] = p.tone;
    const dark = ground === INK;
    const lines = p[lang].map(l => `<span>${p.zero ? '<i></i>' : ''}${l}</span>`).join('');
    await page.setContent(`<!DOCTYPE html><style>
      @font-face { font-family: B; font-weight: 100 900; src: url(${font}) format('woff2-variations'); }
      * { box-sizing: border-box; margin: 0; }
      body { width: 669px; height: 951px; overflow: hidden; background: ${ground}; color: ${text}; font-family: B, sans-serif; display: flex; flex-direction: column; padding: 34px 30px 40px; }
      .mark { font: 800 21px/1 B; letter-spacing: 0.14em; }
      h1 { font: 900 88px/0.94 B; text-transform: uppercase; padding-top: 26px; display: flex; flex-direction: column; }
      h1 span { display: flex; align-items: center; gap: 16px; white-space: nowrap; }
      h1 i { width: 66px; height: 66px; border-radius: 50%; border: 18px solid ${ground === RED ? YELLOW : RED}; outline: 2.5px solid ${INK}; box-shadow: inset 0 0 0 2.5px ${INK}; flex: none; }
      .stage { flex: 1; min-height: 0; display: flex; align-items: center; justify-content: center; gap: 22px; position: relative; padding-top: 18px; }
      /* L'appareil, dessiné à plat : un cadre à l'encre et le trait de la pliure. */
      .duo { position: relative; border: 5px solid ${INK}; overflow: hidden; background: ${PAPER}; flex: none; ${dark ? 'outline: 2px solid #3d3a36;' : ''} }
      .duo img { display: block; width: 100%; }
      .duo::after { content: ''; position: absolute; background: rgba(20, 19, 18, 0.26); }
      .duo.open { width: 609px; border-radius: 30px; }
      .duo.open::after { left: calc(50% - 1px); top: 0; bottom: 0; width: 2px; }
      .duo.tall { width: 396px; border-radius: 30px; }
      .duo.tall::after { top: calc(50% - 1px); left: 0; right: 0; height: 2px; }
      .duo.closed { width: 232px; border-radius: 24px; }
      .duo.closed::after { display: none; }
      .notes { align-self: stretch; display: flex; flex-direction: column; justify-content: space-around; padding: 30px 0; width: 180px; }
      .notes p { font: 500 19px/1.3 system-ui, sans-serif; display: flex; flex-direction: column; gap: 8px; }
      .notes b { font: 900 40px/1 B; letter-spacing: 0.02em; }
      .pair { position: relative; width: 609px; height: 100%; }
      .pair .open { position: absolute; left: 0; top: 4px; }
      .pair .closed { position: absolute; right: 22px; bottom: 0; outline: 6px solid ${ground}; }
    </style><p class="mark">CARRURE</p><h1>${lines}</h1><div class="stage">${p.stage(n => shots[n], p.notes?.[lang])}</div>`);
    await page.evaluate(() => document.fonts.ready);
    // Un titre trop long pour la largeur rétrécit jusqu'à tenir.
    await page.evaluate(() => {
      const h1 = document.querySelector('h1');
      for (let size = 88; size > 48 && Math.max(...[...h1.children].map(s => s.scrollWidth)) > 609; size -= 1) h1.style.fontSize = `${size}px`;
    });
    await page.waitForTimeout(150);
    await page.screenshot({ path: `${dir}0${i + 1}-${p.name}.png` });
  }
  await page.context().close();
}

await Promise.all(LANGS.map(async lang => {
  await capture(lang);
  await compose(lang);
  console.log(`affiches iPhone Duo dans store/${lang}/duo/`);
}));
await browser.close();
server.close();
console.log(problems.length ? 'À regarder :\n' + problems.join('\n') : 'aucune erreur');
if (problems.length) process.exit(1);
