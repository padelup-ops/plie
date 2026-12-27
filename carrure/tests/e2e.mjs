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

// L'iPhone Duo : mêmes écrans, autres formes. La page reconnaît l'écran à la taille de la fenêtre ; la charnière
// et les marges sûres (connues de la seule app iPhone) sont données ici comme l'app les donnerait.
//   fermé 466 × 678 · ouvert comme un livre 951 × 669 · ouvert en hauteur 669 × 951 · fermé en largeur 678 × 466
async function duo() {
  const ctx = await browser.newContext({ viewport: { width: 951, height: 669 }, locale: 'fr-FR', colorScheme: 'light', deviceScaleFactor: keep ? 2 : 1 });
  const page = await ctx.newPage();
  const errors = [];
  page.on('console', m => { if (m.type() === 'error') errors.push(m.text()); });
  page.on('pageerror', e => errors.push(e.message));
  const step = async (name, fn) => { await fn(); assert.deepEqual(errors, [], `erreurs console pendant « ${name} »`); steps.push(`duo ${name}`); };
  const shot = async name => { if (keep) { await page.waitForTimeout(250); await page.screenshot({ path: `${shotsDir}duo-${name}.png` }); } };
  const tap = sel => page.click(sel, { timeout: 4000 });
  const layout = () => page.evaluate(() => ({ ...window.__carrure.display() }));
  // Met l'appareil dans une position : taille de fenêtre, marges sûres, charnière.
  const pose = async (w, h, { safe = [0, 0, 0, 0], hinge = null } = {}) => {
    await page.setViewportSize({ width: w, height: h });
    await page.evaluate(([safe, hinge]) => {
      let tag = document.getElementById('test-safe');
      if (!tag) { tag = document.createElement('style'); tag.id = 'test-safe'; document.head.append(tag); }
      tag.textContent = `:root{--safe-t:${safe[0]}px!important;--safe-r:${safe[1]}px!important;--safe-b:${safe[2]}px!important;--safe-l:${safe[3]}px!important}`;
      window.__carrure.setHinge(hinge);
    }, [safe, hinge]);
    await page.waitForTimeout(150);
    return layout();
  };
  // Ce qui se touche, et où : chaque bouton, champ ou lien visible, avec sa boîte.
  const controls = scope => page.evaluate(scope => {
    const inside = document.querySelector(scope);
    return [...inside.querySelectorAll('button, input, a[href], [role="button"]')].map(el => {
      const r = el.getBoundingClientRect();
      const cs = getComputedStyle(el);
      // Ce qui a défilé hors de sa page ne se touche pas : on ne garde que ce qui est réellement à l'écran.
      let clip = { left: 0, top: 0, right: innerWidth, bottom: innerHeight };
      for (let p = el.parentElement; p; p = p.parentElement) {
        const o = getComputedStyle(p);
        if (o.display !== 'contents' && /(auto|scroll|hidden)/.test(o.overflowX + o.overflowY)) {
          const b = p.getBoundingClientRect();
          clip = { left: Math.max(clip.left, b.left), top: Math.max(clip.top, b.top), right: Math.min(clip.right, b.right), bottom: Math.min(clip.bottom, b.bottom) };
        }
      }
      const box = { left: Math.max(r.left, clip.left), top: Math.max(r.top, clip.top), right: Math.min(r.right, clip.right), bottom: Math.min(r.bottom, clip.bottom) };
      const shown = r.width > 0 && r.height > 0 && cs.visibility !== 'hidden' && box.right - box.left > 1 && box.bottom - box.top > 1;
      return { name: el.dataset.act || el.dataset.tab || el.id || el.className || el.tagName, shown, ...box };
    }).filter(c => c.shown);
  }, scope);
  // Rien de ce qui se touche n'est posé sur la pliure.
  const offTheFold = async (scope, axis, where) => {
    const fold = await page.evaluate(axis => (axis === 'x' ? innerWidth : innerHeight) / 2, axis);
    const [lo, hi] = axis === 'x' ? ['left', 'right'] : ['top', 'bottom'];
    const across = (await controls(scope)).filter(c => c[lo] < fold - 0.5 && c[hi] > fold + 0.5);
    assert.deepEqual(across.map(c => c.name), [], `${where} : posé sur la pliure`);
    return fold;
  };
  const box = sel => page.evaluate(sel => { const r = document.querySelector(sel).getBoundingClientRect(); return { left: r.left, right: r.right, top: r.top, bottom: r.bottom, width: r.width, height: r.height }; }, sel);
  const shownStyle = sel => page.evaluate(sel => getComputedStyle(document.querySelector(sel)).display, sel);

  await page.goto(`http://localhost:${PORT}/`);
  await page.waitForSelector('[data-act="start"]');

  await step('ouvert comme un livre : l\'accueil et les questions en deux pages', async () => {
    assert.deepEqual(await pose(951, 669), { display: 'inner', fold: 'v', posture: 'flat', layout: 'book', rail: null });
    await tap('.intro-stage');
    const fold = await offTheFold('#view', 'x', 'accueil');
    assert.ok((await box('.intro-stage')).right <= fold, 'la scène d\'ouverture à gauche de la pliure');
    const start = await box('[data-act="start"]');
    assert.ok(start.left >= fold && start.bottom <= 669, 'le bouton de départ à droite, visible sans faire défiler');
    assert.match(await page.innerText('.welcome'), /4[.,]99/, 'le prix du Pass reste écrit sur le premier écran');
    await shot('01-livre-accueil');
    await tap('[data-act="start"]');
    await offTheFold('#view', 'x', 'première question');
    assert.ok((await box('.onb-live')).right <= fold && (await box('.options')).left >= fold, 'la réponse à gauche, les choix à droite');
    await shot('02-livre-question');
    for (let i = 0; i < 4; i++) await tap('[data-act="next"]');
    await page.waitForSelector('.onb.ready');
    await offTheFold('#view', 'x', 'programme prêt');
    await tap('[data-act="next"]');
    await page.waitForSelector('#tabs [data-tab="today"]');
  });

  await step('ouvert comme un livre : chaque onglet en deux pages, la gouttière sur la pliure', async () => {
    for (const id of ['today', 'plan', 'library', 'progress', 'food']) {
      await tap(`#tabs [data-tab="${id}"]`);
      const fold = await offTheFold('#app', 'x', `onglet ${id}`);
      const a = await box('#view > .page.a'), b = await box('#view > .page.b');
      assert.ok(a.right <= fold - 9 && b.left >= fold + 9, `onglet ${id} : une page de chaque côté (${a.right} | ${b.left})`);
      assert.ok(a.width > 300 && b.width > 300, `onglet ${id} : deux vraies pages`);
      assert.ok((await box('#tabs')).left >= fold, `onglet ${id} : les onglets sous la page de droite`);
      if (id === 'today') await shot('03-livre-aujourdhui');
    }
    // La carte du corps de la page de gauche filtre comme les pastilles.
    await tap('#tabs [data-tab="library"]');
    assert.equal(await shownStyle('.lib-map'), 'flex');
    const all = await page.locator('.ex-row').count();
    // Le centre d'un muscle double (gauche et droite) tombe entre ses deux moitiés : on touche l'une d'elles.
    const muscle = '.lib-map .figure.front .muscle[data-m="chest"] > :not(title)';
    await page.locator(muscle).first().click();
    const chest = await page.locator('.ex-row').count();
    assert.ok(chest > 0 && chest < all, `la carte filtre la liste (${chest} / ${all})`);
    assert.equal(await page.getAttribute('.chip[data-v="chest"]', 'aria-pressed'), 'true', 'la pastille suit la carte');
    await page.locator(muscle).first().click();
    assert.equal(await page.locator('.ex-row').count(), all);
    // Un panneau monte sur la page de droite.
    await tap('.ex-row');
    const fold = 951 / 2;
    assert.ok((await box('.sheet')).left >= fold, 'la fiche d\'un exercice s\'ouvre sur la page de droite');
    await shot('04-livre-fiche');
    await tap('.sheet [data-act="close"]');
    await tap('#tabs [data-tab="today"]');
    await tap('[data-act="settings"]');
    await offTheFold('#sheets', 'x', 'réglages');
    await tap('.sheet [data-act="close"]');
    assert.equal(await page.evaluate(() => window.__carrure.sheetCount()), 0);
  });

  // Les boutons d'une séance : les mêmes dans toutes les positions (affichés, quitte à faire défiler pour les atteindre).
  const workoutActs = () => page.evaluate(() => [...new Set([...document.querySelectorAll('#workout [data-act]')]
    .filter(el => { const r = el.getBoundingClientRect(); return r.width > 0 && r.height > 0 && getComputedStyle(el).visibility !== 'hidden'; })
    .map(el => el.dataset.act))].filter(n => !n.startsWith('rest-')).sort());
  let acts = null;

  await step('ouvert comme un livre : la séance, l\'exercice à gauche et les séries à droite', async () => {
    await tap('[data-act="start"]');
    await page.waitForSelector('[data-act="check"]');
    const fold = await offTheFold('#workout', 'x', 'séance');
    assert.ok((await box('.w-ex-head')).right <= fold && (await box('.sets')).left >= fold);
    assert.equal(await shownStyle('.w-board'), 'none', 'pas de tableau d\'affichage : l\'en-tête dit déjà tout');
    acts = await workoutActs();
    assert.deepEqual(acts, ['add-exercise', 'add-set', 'check', 'end', 'how', 'minimize', 'next', 'prev', 'remove', 'remove-set', 'swap']);
    // Compte neuf : aucune charge connue. On en saisit une, comme au premier jour.
    const load = page.locator('#w-0-0');
    if (await load.count() && !(await load.inputValue())) { await load.fill('20'); await load.press('Tab'); }
    await page.click('[data-act="check"]');
    await page.waitForSelector('#rest-dock:not([hidden])');
    assert.ok((await box('#rest-dock')).left >= fold, 'le repos sur la page de droite');
    await offTheFold('#workout', 'x', 'séance au repos');
    await shot('05-livre-seance');
  });

  await step('posé à moitié plié : le tableau d\'affichage debout, les commandes à plat', async () => {
    assert.equal((await pose(669, 951, { safe: [82, 0, 34, 0] })).layout, 'one', 'ouvert à plat en hauteur : une colonne');
    assert.equal(await shownStyle('.w-board'), 'none');
    assert.deepEqual(await workoutActs(), acts, 'mêmes boutons à plat');
    const at = await pose(669, 951, { safe: [82, 0, 34, 0], hinge: { status: 'partial', angle: 100 } });
    assert.deepEqual(at, { display: 'inner', fold: 'h', posture: 'half', layout: 'table', rail: null });
    const fold = await offTheFold('#workout', 'y', 'séance posée');
    const board = await box('.w-board');
    assert.ok(board.top === 0 && board.bottom <= fold && board.height > 400, 'le tableau occupe la moitié debout');
    const above = (await controls('#workout')).filter(c => c.top < fold);
    assert.deepEqual(above.map(c => c.name), [], 'aucun bouton sur la moitié debout');
    assert.deepEqual(await workoutActs(), acts, 'mêmes boutons posé à moitié plié');
    // Le tableau : l'exercice, le repos en cours, puis la série à faire.
    assert.ok((await page.innerText('.b-name')).length > 3);
    assert.ok(await page.evaluate(() => document.getElementById('w-board').classList.contains('resting')), 'le repos lancé avant de plier s\'affiche sur le tableau');
    assert.match(await page.innerText('.b-clock'), /^\d:\d\d$/);
    assert.equal(await shownStyle('.b-now'), 'none');
    await shot('06-table-repos');
    await page.click('[data-act="rest-skip"]');
    await page.waitForFunction(() => !document.getElementById('w-board').classList.contains('resting'));
    assert.match(await page.innerText('.b-big'), /S[ÉE]RIE 2 SUR \d/i);
    assert.match(await page.innerText('.b-now .b-sub'), /\d/);
    assert.match(await page.innerText('#b-elapsed'), /^\d+:\d\d$/);
    await shot('07-table-serie');
    // Presque à plat ou presque fermé : ce n'est plus « posé ».
    assert.equal((await pose(669, 951, { safe: [82, 0, 34, 0], hinge: { status: 'partial', angle: 170 } })).layout, 'one');
    assert.equal((await pose(669, 951, { safe: [82, 0, 34, 0], hinge: { status: 'open', angle: 180 } })).layout, 'one');
  });

  await step('fermé, en largeur : le tableau à gauche, les onglets dans la colonne du système', async () => {
    const at = await pose(678, 466, { safe: [0, 84, 34, 0] });
    assert.deepEqual(at, { display: 'outer', fold: null, posture: 'flat', layout: 'low', rail: 'right' });
    const board = await box('.w-board');
    assert.ok(board.left === 0 && board.width > 200 && board.height > 400, 'le tableau sur toute la hauteur, à gauche');
    assert.deepEqual(await workoutActs(), acts, 'mêmes boutons en largeur');
    const under = (await controls('#workout')).filter(c => c.right > 678 - 84 + 0.5);
    assert.deepEqual(under.map(c => c.name), [], 'aucun bouton sous la colonne du système');
    await shot('08-bas-seance');
    await tap('[data-act="minimize"]');
    const tabs = await box('#tabs');
    assert.ok(tabs.left >= 678 - 84 && tabs.right <= 678, 'les onglets dans la colonne');
    const stray = (await controls('#view')).filter(c => c.right > 678 - 84 + 0.5);
    assert.deepEqual(stray.map(c => c.name), [], 'le contenu ne passe pas sous la colonne');
    for (const id of ['plan', 'library', 'progress', 'food', 'today']) await tap(`#tabs [data-tab="${id}"]`);
    await shot('09-bas-aujourdhui');
  });

  await step('fermé : une colonne, le bouton de départ visible, la séance reprise où elle en était', async () => {
    const at = await pose(466, 678, { safe: [54, 0, 34, 0] });
    assert.deepEqual(at, { display: 'outer', fold: null, posture: 'flat', layout: 'one', rail: null });
    assert.equal(await shownStyle('#view > .page.a'), 'contents', 'les deux pages se suivent dans une seule colonne');
    const tabs = await box('#tabs');
    assert.ok(tabs.left === 0 && tabs.right === 466 && tabs.bottom === 678, 'les onglets en bas, sur toute la largeur');
    await shot('10-ferme-aujourdhui');
    await tap('[data-act="resume"]');
    await page.waitForSelector('[data-act="check"]');
    assert.equal(await shownStyle('.w-board'), 'none');
    assert.deepEqual(await workoutActs(), acts, 'mêmes boutons fermé');
    const rows = (await controls('#workout')).filter(c => c.name === 'check' && c.bottom - c.top > 40).length;
    assert.ok(rows >= 3, `au moins trois séries visibles sans faire défiler (${rows})`);
    await shot('11-ferme-seance');
    await tap('[data-act="minimize"]');
  });

  await step('iPhone classique : rien ne change', async () => {
    const at = await pose(390, 844, { safe: [59, 0, 34, 0], hinge: { status: 'none' } });
    assert.deepEqual(at, { display: 'phone', fold: null, posture: 'flat', layout: 'one', rail: null });
    assert.equal(await shownStyle('#view > .page.a'), 'contents');
    const app = await box('#app'), tabs = await box('#tabs');
    assert.ok(app.width === 390 && tabs.width === 390 && tabs.bottom === 844);
    await tap('#tabs [data-tab="library"]');
    assert.equal(await shownStyle('.lib-map'), 'none', 'la carte du corps de la page de gauche n\'existe que sur le Duo ouvert');
    await tap('#tabs [data-tab="today"]');
    await tap('[data-act="resume"]');
    await page.waitForSelector('[data-act="check"]');
    assert.equal(await shownStyle('.w-board'), 'none');
    assert.equal(await shownStyle('.w-page.a'), 'contents');
    assert.deepEqual(await workoutActs(), acts);
    const head = await box('.w-ex-head'), sets = await box('.sets');
    assert.ok(head.bottom <= sets.top && head.width > 340 && sets.width > 340, 'l\'exercice au-dessus de ses séries, sur toute la largeur');
  });

  await ctx.close();
}

try {
  await run('fr', 'light');
  await run('en', 'dark');
  await duo();
} catch (e) { failed = e; }

await browser.close();
server.close();
for (const s of steps) console.log(`ok  ${s}`);
if (failed) { console.error(`\nÉCHEC : ${failed.message}`); process.exit(1); }
console.log(`\n${steps.length} étapes réussies`);
