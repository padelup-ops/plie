// Captures de la vraie app pour le film : mêmes écrans, mêmes données qu'un utilisateur après huit semaines.
//   node film/capture.mjs                          → film/shots/*.png et film/shots/meta.json (390 × 844, pour le film et le site)
//   SIZE=430x932 OUT=store/shots node film/capture.mjs   → captures 1290 × 2796 pour la fiche App Store
// L'historique est fabriqué ici (charges qui montent un peu chaque semaine) ; tout le reste est l'app telle quelle.

import { createRequire } from 'node:module';
import { mkdir, writeFile, rm } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { serve } from '../scripts/serve.mjs';

const { chromium } = createRequire(import.meta.url)('playwright');
const [VW, VH] = (process.env.SIZE || '390x844').split('x').map(Number);
const out = process.env.OUT ? fileURLToPath(new URL(`../${process.env.OUT}/`, import.meta.url)) : fileURLToPath(new URL('./shots/', import.meta.url));
await rm(out, { recursive: true, force: true });
await mkdir(out, { recursive: true });

const PORT = 8797;
const server = await serve(PORT);
const browser = await chromium.launch();
const context = await browser.newContext({
  viewport: { width: VW, height: VH }, deviceScaleFactor: 3, locale: process.env.LOCALE || 'fr-FR', colorScheme: 'light', reducedMotion: 'reduce'
});
// Le film montre l'app iPhone : on lui présente le pont natif, avec la réponse que donnera l'App Store
// (Pass disponible, 4,99 €). C'est la seule chose mise en scène ; aucun achat n'est simulé.
await context.addInitScript(price => {
  window.CARRURE_APP = true;
  const replies = { entitlement: { owned: false }, product: { available: true, price } };
  window.Capacitor = {
    Plugins: { CarrureStore: { addListener() {} } },
    nativePromise: async (plugin, method) => (plugin === 'CarrureStore' && replies[method]) || {}
  };
}, (process.env.LOCALE || 'fr-FR').startsWith('fr') ? '4,99 €' : '€4.99');
const page = await context.newPage();
const problems = [];
page.on('console', m => { if (m.type() === 'error') problems.push(m.text()); });
page.on('pageerror', e => problems.push('page : ' + e.message));

const meta = { css: { width: VW, height: VH }, scale: 3, boxes: {} };
const shot = async name => { await page.waitForTimeout(500); await page.screenshot({ path: `${out}${name}.png` }); };
const box = async (name, selector, nth = 0) => {
  const b = await page.locator(selector).nth(nth).boundingBox();
  if (b) meta.boxes[name] = [b.x, b.y, b.width, b.height].map(v => Math.round(v * 10) / 10);
  else problems.push('introuvable : ' + selector);
};
const tap = async (selector, nth = 0) => page.locator(selector).nth(nth).click({ timeout: 5000 }).catch(e => problems.push(`${selector} : ${e.message.split('\n')[0]}`));

await page.goto(`http://localhost:${PORT}/`);
// Les quatre questions : prendre du muscle, intermédiaire, en salle, quatre séances d'une heure.
await tap('[data-act="start"]');
await tap('.option[data-v="muscle"]'); await tap('[data-act="next"]');
await tap('.option[data-v="2"]'); await tap('[data-act="next"]');
await tap('.option[data-v="gym"]'); await tap('[data-act="next"]');
await tap('.chip[data-v="4"]'); await tap('[data-act="next"]');
await page.waitForSelector('.onb.ready');
await tap('[data-act="next"]');
await page.waitForSelector('#tabs');

// Huit semaines d'entraînement, quatre séances par semaine, jusqu'à hier.
const seeded = await page.evaluate(async () => {
  const store = await import('/js/store.js');
  const { EXERCISES } = await import('/js/data/exercises.js');
  const EX = new Map(EXERCISES.map(e => [e.id, e]));
  const KNOWN = { bench_press: 60, barbell_row: 50, overhead_press: 37.5, back_squat: 80, deadlift: 100, romanian_deadlift: 70, barbell_curl: 25, hip_thrust: 80, leg_press: 120 };
  const start = ex => {
    if (ex.unit !== 'weight') return null;
    if (KNOWN[ex.id]) return KNOWN[ex.id];
    const has = k => ex.equipment.includes(k);
    if (has('barbell')) return ex.kind === 'compound' ? 50 : 25;
    if (has('dumbbell')) return ex.kind === 'compound' ? 18 : 8;
    if (has('kettlebell')) return 16;
    return ex.kind === 'compound' ? 45 : 25;
  };
  const step = ex => (ex.equipment.includes('barbell') ? 2.5 : ex.equipment.includes('dumbbell') ? 1 : 2.5);
  const sessions = store.state.program.sessions;
  const now = new Date();
  const monday = new Date(now.getFullYear(), now.getMonth(), now.getDate() - ((now.getDay() + 6) % 7));
  const history = [];
  let n = 0;
  for (let week = 7; week >= 0; week--) {
    for (const day of [0, 1, 3, 4]) {
      const date = new Date(monday.getFullYear(), monday.getMonth(), monday.getDate() - week * 7 + day, 18, 30);
      if (date > now) continue;
      const session = sessions[n % sessions.length];
      const age = 7 - week;                        // 0 = première semaine
      history.push({
        id: 'film' + n, sessionId: session.id, name: session.name,
        start: date.toISOString(), end: new Date(date.getTime() + (52 + (n * 7) % 12) * 60000).toISOString(), light: false,
        items: session.items.map(it => {
          const ex = EX.get(it.exId);
          const base = start(ex);
          const w = base === null ? null : Math.round(base * (1 + 0.026 * age) / step(ex)) * step(ex);
          const span = it.repMax - it.repMin;
          return { exId: it.exId, sets: Array.from({ length: it.sets }, (_, i) => ({
            w, r: Math.max(it.repMin, Math.min(it.repMax, it.repMin + Math.round(span * ((age % 3) / 2)) - i)), done: true })) };
        })
      });
      n++;
    }
  }
  store.update(s => { s.history = history; s.next = n % sessions.length; s.active = null; });
  store.flush();
  return { sessions: history.length, next: n % sessions.length };
});
meta.seeded = seeded;
await page.reload();
await page.waitForSelector('#tabs');

await shot('today');
await box('today.start', '[data-act="start"]');

// D'autres écrans, pour le site et la fiche : la récupération, le programme, les exercices.
await page.locator('.recovery').scrollIntoViewIfNeeded().catch(() => problems.push('carte de récupération introuvable'));
await page.evaluate(() => { const v = document.querySelector('#view'), c = document.querySelector('.recovery'); v.scrollTop += c.getBoundingClientRect().top - 150; });
await shot('recovery');
await tap('#tabs [data-tab="plan"]');
await shot('plan');
await tap('#tabs [data-tab="library"]');
await shot('library');
// La fiche d'un exercice : muscles, étapes, conseil et ta courbe.
await tap('.ex-row[data-ex="bench_press"]');
await page.waitForSelector('#exercise', { timeout: 3000 }).catch(() => problems.push('fiche d\'exercice introuvable'));
await page.waitForTimeout(700);
await shot('exercise');
await tap('#exercise [data-act="close"]');
await page.waitForTimeout(400);
await tap('#tabs [data-tab="today"]');

// La séance : trois séries validées l'une après l'autre.
await tap('[data-act="start"]');
await page.waitForSelector('[data-act="check"]');
await shot('w0');
for (let i = 0; i < 3; i++) await box(`w.check${i}`, '[data-act="check"]', i);
for (let i = 0; i < 3; i++) {
  await tap('[data-act="check"]', i);
  await page.waitForSelector('#rest-dock:not([hidden])', { timeout: 3000 }).catch(() => problems.push('pas de repos après la série ' + (i + 1)));
  await page.waitForTimeout(250);
  await page.screenshot({ path: `${out}w${i + 1}.png` });
  if (i === 0) await box('w.rest', '#rest-dock');
  if (i < 2) await tap('[data-act="rest-skip"]');
}
await page.waitForTimeout(1100);                      // le chrono de repos a tourné : 1:59
await page.screenshot({ path: `${out}w4.png` });
await page.evaluate(async () => { const store = await import('/js/store.js'); store.update(s => { s.active = null; }); store.flush(); });
await page.reload();
await page.waitForSelector('#tabs');

// Les progrès, puis le Pass ouvert depuis un extra verrouillé et refermé par sa croix.
await tap('#tabs [data-tab="progress"]');
await shot('progress');
// La page entière d'un seul tenant, pour la faire défiler dans le film ; la barre d'onglets est prise à part.
const sizes = await page.evaluate(() => {
  const v = document.querySelector('#view'), tabs = document.querySelector('#tabs').getBoundingClientRect();
  return { extra: v.scrollHeight - v.clientHeight, tabsTop: tabs.top };
});
await page.setViewportSize({ width: VW, height: VH + sizes.extra });
await page.waitForTimeout(400);
await page.screenshot({ path: `${out}progress-long.png` });
meta.long = { height: VH + sizes.extra, view: sizes.tabsTop, tabsTop: sizes.tabsTop };
await box('long.balance', '[data-act="balance"]');
await page.setViewportSize({ width: VW, height: VH });
await page.waitForTimeout(300);
await tap('[data-act="balance"]');
await page.waitForSelector('#pass');
await page.waitForTimeout(700);
await page.screenshot({ path: `${out}pass-full.png` });
await box('pass.sheet', '#pass');
await box('pass.close', '#pass [data-act="close"]');
await page.locator('#pass').screenshot({ path: `${out}pass.png` });
await tap('#pass [data-act="close"]');
meta.sheetsAfterClose = await page.evaluate(() => window.__carrure.sheetCount());

await writeFile(`${out}meta.json`, JSON.stringify(meta, null, 2));
await browser.close();
server.close();
console.log(JSON.stringify(meta));
console.log(problems.length ? 'À regarder :\n' + problems.join('\n') : 'captures faites, aucune erreur');
