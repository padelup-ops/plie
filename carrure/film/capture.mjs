// Captures de la vraie app pour le film : mêmes écrans, mêmes données qu'un utilisateur après huit semaines.
//   node film/capture.mjs                          → film/shots/*.png et film/shots/meta.json (390 × 844, pour le film et le site)
//   LOCALE=en-US CLOCK=2026-12-26T10:00 OUT=film/shots-en node film/capture.mjs   → les mêmes en anglais (film portrait)
//   SIZE=430x932 OUT=store/shots node film/capture.mjs   → captures 1290 × 2796 pour la fiche App Store
// L'historique est fabriqué ici (charges qui montent un peu chaque semaine) ; tout le reste est l'app telle quelle.

import { createRequire } from 'node:module';
import { mkdir, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { serve } from '../scripts/serve.mjs';
import { fakeBridge, priceFor, seedHistory } from './seed.mjs';
import { liveShots } from './live-shots.mjs';
import { liveFrames } from './live-frames.mjs';

const { chromium } = createRequire(import.meta.url)('playwright');
const [VW, VH] = (process.env.SIZE || '390x844').split('x').map(Number);
const out = process.env.OUT ? fileURLToPath(new URL(`../${process.env.OUT}/`, import.meta.url)) : fileURLToPath(new URL('./shots/', import.meta.url));
await mkdir(out, { recursive: true });

const PORT = +(process.env.PORT || 8797);
const server = await serve(PORT);
const browser = await chromium.launch();
const context = await browser.newContext({
  viewport: { width: VW, height: VH }, deviceScaleFactor: 3, locale: process.env.LOCALE || 'fr-FR', colorScheme: 'light', reducedMotion: 'reduce'
});
// Le film montre l'app iPhone : on lui présente le pont natif, avec la réponse que donnera l'App Store
// (Pass disponible, 0,99 €). C'est la seule chose mise en scène ; aucun achat n'est simulé.
await context.addInitScript(fakeBridge, priceFor(process.env.LOCALE));
const page = await context.newPage();
// Le film compte 32 séances : c'est l'historique d'un samedi. CLOCK=2026-12-26T10:00 rejoue ce jour-là.
if (process.env.CLOCK) await page.clock.install({ time: new Date(process.env.CLOCK) });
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
const seeded = await page.evaluate(seedHistory);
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
// La fiche d'un exercice : le geste dessiné, muscles, étapes, conseil et ta courbe.
await tap('.ex-row[data-ex="back_squat"]');
await page.waitForSelector('#exercise', { timeout: 3000 }).catch(() => problems.push('fiche d\'exercice introuvable'));
await page.waitForTimeout(700);
// Animations réduites : le dessin est fixe, au milieu du geste, avec son bouton de lecture.
await page.waitForFunction(() => document.querySelector('#exercise .mv')?.dataset.frame > 0, null, { timeout: 5000 }).catch(() => problems.push('geste non dessiné'));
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
await liveShots(page, name => page.screenshot({ path: `${out}${name}.png` }));
// Pour le film seulement : la même série, image par image.
if (/[\\/]film[\\/]/.test(out)) meta.live = await liveFrames(page, out, problems);
if (/[\\/]film[\\/]/.test(out)) await page.clock.resume();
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
