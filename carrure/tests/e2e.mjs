// Parcours complet dans un vrai navigateur : accueil, questions, séance, onglets, écran du Pass.
// Ce test garde surtout les promesses faites aux gens : le prix est dit sur le premier écran,
// rien n'empêche d'avancer, et l'écran du Pass ne s'ouvre jamais tout seul et se ferme d'un geste.
//
//   npm run e2e            (SHOTS=1 pour garder des captures dans tests/shots/)

import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { mkdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { serve } from '../scripts/serve.mjs';

const { chromium } = createRequire(import.meta.url)('playwright');
const shotsDir = fileURLToPath(new URL('./shots/', import.meta.url));
const keep = !!process.env.SHOTS;
if (keep) mkdirSync(shotsDir, { recursive: true });

const PORT = 8797;
const server = await serve(PORT);
const browser = await chromium.launch();
const steps = [];
let failed = null;

async function run(lang, scheme) {
  const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, locale: lang === 'fr' ? 'fr-FR' : 'en-US', colorScheme: scheme, deviceScaleFactor: keep ? 2 : 1 });
  const page = await ctx.newPage();
  const errors = [];
  page.on('console', m => { if (m.type() === 'error') errors.push(m.text()); });
  page.on('pageerror', e => errors.push(`${e.message}\n${(e.stack || '').split('\n').slice(0, 3).join('\n')}`));
  const sheets = () => page.evaluate(() => window.__carrure.sheetCount());
  const noSheet = async where => assert.equal(await sheets(), 0, `un panneau s'est ouvert tout seul : ${where}`);
  const shot = async name => { if (keep) await page.screenshot({ path: `${shotsDir}${lang}-${scheme}-${name}.png` }); };
  const step = async (name, fn) => { await fn(); assert.deepEqual(errors, [], `erreurs console pendant « ${name} »`); steps.push(`${lang}/${scheme} ${name}`); };
  const tap = sel => page.click(sel, { timeout: 4000 });

  await page.goto(`http://localhost:${PORT}/`);

  await step('accueil : boutons actifs dès la première image, prix annoncé', async () => {
    // L'animation vient de commencer : on peut déjà partir ou tout passer.
    assert.ok(await page.isEnabled('[data-act="start"]'));
    assert.ok(await page.isEnabled('[data-act="skip-all"]'));
    assert.ok(await page.evaluate(() => !window.__carrure.intro.done), "l'ouverture devrait être en cours");
    await noSheet('accueil');
    // Un appui sur la scène termine l'animation.
    await tap('.intro-stage');
    assert.ok(await page.evaluate(() => window.__carrure.intro.done));
    const text = await page.innerText('.welcome');
    assert.match(text, /4[.,]99/, 'le prix du Pass doit être écrit sur le premier écran');
    assert.equal(await page.evaluate(() => getComputedStyle(document.querySelector('.promises .p2')).opacity), '1');
    await shot('01-accueil');
  });

  await step('le détail gratuit / payant s\'ouvre et se ferme', async () => {
    await tap('[data-act="pricing"]');
    assert.equal(await sheets(), 1);
    await shot('02-tarifs');
    await tap('.sheet [data-act="close"]');
    await noSheet('après fermeture des tarifs');
  });

  await step('quatre questions puis le programme', async () => {
    await tap('[data-act="start"]');
    await tap('.option[data-v="muscle"]');
    assert.match(await page.getAttribute('.onb-live .roll', 'aria-label'), /\d × \d+–\d+/);
    await shot('03-objectif');
    await tap('[data-act="next"]');
    await tap('.option[data-v="2"]');
    await tap('[data-act="next"]');
    const gym = Number(await page.getAttribute('.onb-live .roll', 'aria-label'));
    await tap('.option[data-v="home"]');
    const home = Number(await page.getAttribute('.onb-live .roll', 'aria-label'));
    assert.ok(home > 0 && home < gym, `moins d'exercices à la maison qu'en salle (${home} / ${gym})`);
    await tap('.option[data-v="gym"]');
    await shot('04-lieu');
    await tap('[data-act="next"]');
    await tap('.chip[data-v="4"]');
    await shot('05-rythme');
    await tap('[data-act="next"]');
    await page.waitForSelector('.onb.ready');
    assert.equal(await page.locator('.ready-week li').count(), 4);
    await page.waitForTimeout(keep ? 1600 : 0);
    await shot('06-programme-pret');
    await noSheet('programme prêt');
    await tap('[data-act="next"]');
    await page.waitForSelector('#tabs [data-tab="today"]');
    assert.ok(await page.evaluate(() => window.__carrure.state.onboarded));
    await noSheet("arrivée dans l'app");
    await shot('07-aujourdhui');
  });

  await step('une séance entière, sans rien payer', async () => {
    await tap('[data-act="start"]');
    await page.waitForSelector('body.in-workout');
    await shot('08-seance');
    for (let guard = 0; guard < 20; guard++) {
      // Première fois sur un exercice chargé : l'app demande la charge, on la saisit une fois.
      const load = page.locator('input[id^="w-"][id$="-0"]');
      if (await load.count() && !(await load.inputValue())) { await load.fill('20'); await load.press('Tab'); }
      for (const check of await page.locator('[data-act="check"]').all()) {
        if ((await check.getAttribute('aria-pressed')) !== 'true') await check.click();
      }
      assert.equal(await page.locator('[data-act="check"][aria-pressed="false"]').count(), 0, 'toutes les séries se valident');
      if (guard === 0) await shot('09-repos');
      if (await page.locator('[data-act="rest-skip"]').isVisible().catch(() => false)) await tap('[data-act="rest-skip"]');
      await noSheet('pendant la séance');
      if (await page.locator('[data-act="finish"]').count()) break;
      await tap('[data-act="next"]');
    }
    await tap('[data-act="finish"]');
    await page.waitForSelector('#summary');
    await shot('10-bilan');
    assert.equal(await sheets(), 1, 'seul le bilan de séance est ouvert');
    assert.equal(await page.locator('#pass').count(), 0, 'pas d\'offre à la fin de la séance');
    await tap('#summary [data-act="ok"]');
    await noSheet('après le bilan');
    assert.equal(await page.evaluate(() => window.__carrure.state.history.length), 1);
  });

  await step('tous les onglets, sans offre', async () => {
    for (const tab of ['plan', 'library', 'progress', 'food', 'today']) {
      await tap(`#tabs [data-tab="${tab}"]`);
      await page.waitForTimeout(keep ? 350 : 60);
      await noSheet(`onglet ${tab}`);
      await shot(`11-${tab}`);
    }
  });

  await step('le Pass : ouvert à la demande, fermé d\'un geste, jamais rouvert', async () => {
    const open = async () => {
      await tap('[data-act="settings"]');
      await tap('#settings [data-act="pass"]');
      await page.waitForSelector('#pass');
    };
    // 1. La croix, active tout de suite.
    await open();
    await shot('12-pass');
    assert.ok(await page.isEnabled('#pass [data-act="close"]'));
    assert.ok(await page.isVisible('#pass [data-act="no-thanks"]'));
    await tap('#pass [data-act="close"]');
    assert.equal(await page.locator('#pass').count(), 0);
    // 2. « Non merci » : un seul appui, pas de contre-offre.
    await tap('#settings [data-act="pass"]');
    await tap('#pass [data-act="no-thanks"]');
    assert.equal(await page.locator('#pass').count(), 0, '« Non merci » ferme, sans autre écran');
    // 3. La touche Échap.
    await tap('#settings [data-act="pass"]');
    await page.keyboard.press('Escape');
    assert.equal(await page.locator('#pass').count(), 0);
    await page.keyboard.press('Escape');
    await noSheet('après Échap');
    // 4. Rien ne revient : on attend, on change d'onglet, on recharge.
    await page.waitForTimeout(1200);
    await tap('#tabs [data-tab="progress"]');
    await noSheet('après refus');
    await page.reload();
    await page.waitForSelector('#tabs [data-tab="today"]');
    await page.waitForTimeout(600);
    await noSheet('après rechargement');
    assert.equal(await page.evaluate(() => window.__carrure.state.pass.owned), false);
  });

  await ctx.close();
}

try {
  await run('fr', 'light');
  await run('en', 'dark');
} catch (e) { failed = e; }

await browser.close();
server.close();
for (const s of steps) console.log(`ok  ${s}`);
if (failed) { console.error(`\nÉCHEC : ${failed.message}`); process.exit(1); }
console.log(`\n${steps.length} étapes réussies`);
