// Essai de bout en bout dans un vrai navigateur (Playwright doit être installé sur la machine).
//   node tests/e2e.mjs [largeur] [hauteur] [fr|en] [dossier de captures]
import { createRequire } from 'node:module';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import assert from 'node:assert/strict';

const { chromium } = createRequire(import.meta.url)('playwright');
const [W = 390, H = 844, lang = 'fr', shots] = process.argv.slice(2);
const port = 8100 + Math.floor(Math.random() * 800);
const srv = spawn(process.execPath, [fileURLToPath(new URL('../tools/serve.mjs', import.meta.url))], { env: { ...process.env, PORT: port }, stdio: 'pipe' });
await new Promise((ok) => srv.stdout.once('data', ok));
const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--autoplay-policy=no-user-gesture-required'] });
const ctx = await b.newContext({ viewport: { width: +W, height: +H }, hasTouch: +W < 900, locale: lang === 'fr' ? 'fr-FR' : 'en-GB', acceptDownloads: true, permissions: ['clipboard-read', 'clipboard-write'] });
const p = await ctx.newPage();
const errors = [];
p.on('pageerror', (e) => errors.push(e.message));
p.on('console', (m) => m.type() === 'error' && errors.push(m.text()));
p.on('requestfailed', (r) => errors.push(`${r.url()} : ${r.failure()?.errorText}`));
p.on('response', (r) => r.status() >= 400 && errors.push(`${r.status()} ${r.url()}`));
const snap = async (n) => { if (shots) await p.screenshot({ path: `${shots}/${n}-${W}${lang}.png` }); };
const step = async (name, fn) => { try { await fn(); console.log('ok  ', name); } catch (e) { console.log('RATÉ', name, '\n    ', e.message.split('\n').slice(0, 4).join('\n     ')); process.exitCode = 1; await snap(`rate-${name.replace(/\W+/g, '-')}`); } };
const world = (x, s) => p.evaluate(([x, s]) => { const { R } = window.estran; return R.toScreen(x, R.heightAt(s)); }, [x, s]);
const state = () => p.evaluate(() => { const { G } = window.estran; return { screen: G.screen, st: G.sim?.state, t: G.sim?.t, mx: G.sim?.mx, ms: G.sim?.ms, got: G.sim?.got, aim: G.aim, id: G.level?.id, replay: !!G.replay }; });
/** Joue la partie du gardien à travers les vraies commandes du joueur, sans attendre l'horloge. */
const solve = (n = 1e9) => p.evaluate((n) => {
  const { G, advance } = window.estran;
  document.getElementById('b-retry').click(); // repartir de zéro, sans image perdue entre-temps
  const moves = G.level.sol?.moves || window.sols[G.level.id].moves;
  let k = 0; const { sim } = G; G.acc = 0;
  for (let i = 0; i < 40000 && G.sim === sim && sim.state === 'play' && sim.t < n; i++) {
    const tick = Math.floor(sim.step / 4);
    if (sim.step % 4 === 0) while (k < moves.length && moves[k][0] <= tick) { G.aim = [moves[k][1], moves[k][2]]; k++; }
    advance(1 / 120 + 1e-9);
  }
  return [sim.state, sim.t, sim.got];
}, n);

await p.goto(`http://localhost:${port}/`);
await p.waitForFunction('window.estran?.G.sim');
await p.evaluate(async () => { window.__sharp = true; window.sols = (await import('./js/solutions.js')).SOLUTIONS; });

// Sans captures, on dessine gros : la carte graphique est souvent simulée sur une machine de test.
const rough = () => (shots ? null : p.evaluate(() => { const { R } = window.estran; R.quality = 0.3; R.resize(); }));
await rough();

await step('titre', async () => { assert.equal((await state()).screen, 'title'); assert.match(await p.textContent('#b-play'), lang === 'fr' ? /Jouer/ : /Play/); await snap('titre'); });
await step('première nuit au doigt', async () => {
  await p.click('#b-play');
  assert.equal((await state()).id, 'premiere');
  const s0 = await state();
  const [x, y] = await world(s0.mx, s0.ms);
  await p.mouse.move(x, y); await p.mouse.down();
  const [x2, y2] = await world(8, 0.8);
  await p.mouse.move(x2, y2, { steps: 6 });
  const s1 = await state();
  assert.ok(Math.abs(s1.aim[0] - 8) < 0.3 && s1.aim[1] > 0.6, `visée ${s1.aim}`);
  await p.mouse.up();
  await p.waitForFunction('window.estran.G.sim.t > 0.6', null, { timeout: 9000 });
  assert.ok((await state()).mx > s0.mx, 'la lune ne suit pas');
  await snap('jeu');
});
await step('pavé tactile sous la mer', async () => {
  const a = await state();
  const y = +H * 0.93;
  await p.mouse.move(+W * 0.6, y); await p.mouse.down(); await p.mouse.move(+W * 0.4, y, { steps: 4 }); await p.mouse.up();
  const c = await state();
  assert.ok(c.aim[0] < a.aim[0] - 0.5, `${a.aim} -> ${c.aim}`);
});
await step('clavier', async () => {
  await p.click('#b-retry');
  const a = await state();
  await p.keyboard.down('ArrowRight'); await p.waitForFunction((x) => window.estran.G.aim[0] > x + 0.3, a.aim[0], { timeout: 9000 }); await p.keyboard.up('ArrowRight');
  await p.keyboard.press('r');
  assert.ok((await state()).t < 0.3);
});
await step('fin de nuit, étoiles, sauvegarde', async () => {
  const [st, , got] = await solve();
  assert.equal(st, 'won'); assert.equal(got, 3);
  await p.waitForSelector('#end:not([hidden])', { timeout: 9000 });
  await p.waitForTimeout(700);
  await snap('fin');
  const d = await p.evaluate(() => JSON.parse(localStorage.getItem('estran.v1')).done.premiere);
  assert.equal(d.s, 7);
  const box = await p.locator('#end').boundingBox();
  assert.ok(box.y >= 0 && box.y + box.height <= +H + 1, `feuille hors écran ${JSON.stringify(box)}`);
});
await step('garder l’estampe', async () => {
  const dl = p.waitForEvent('download', { timeout: 9000 });
  await p.locator('#e-more button').first().click();
  const f = await dl;
  assert.match(f.suggestedFilename(), /\.png$/);
  if (shots) await f.saveAs(`${shots}/estampe-${W}${lang}.png`);
});
await step('voir le gardien puis reprendre la main', async () => {
  await p.locator('#e-more button').nth(1).click();
  assert.equal((await state()).replay, true);
  await snap('gardien');
  await p.mouse.click(+W / 2, +H * 0.3);
  assert.equal((await state()).replay, false);
});
await step('aube : la nuit perdue', async () => {
  await p.evaluate(() => { const { G } = window.estran; G.sim.step = Math.round((G.level.night - 0.1) * 120); });
  await p.waitForSelector('#end:not([hidden])', { timeout: 9000 });
  await snap('aube');
});
await step('château mouillé', async () => {
  await p.evaluate(() => window.estran.play(7));
  await p.evaluate(() => { const { G, advance } = window.estran; for (let i = 0; i < 9000 && G.sim.state === 'play'; i++) { G.aim = [14.1, 1]; advance(1 / 120 + 1e-9); } });
  assert.equal((await state()).st, 'castle');
  await p.waitForSelector('#end:not([hidden])', { timeout: 9000 });
  await snap('chateau');
});
await step('carte', async () => {
  await p.click('#e-more button:last-child');
  assert.equal((await state()).screen, 'map');
  await p.waitForTimeout(200);
  await snap('carte');
  const wide = await p.evaluate(() => document.documentElement.scrollWidth > innerWidth || document.getElementById('map').scrollWidth > innerWidth + 1);
  assert.ok(!wide, 'la carte déborde en largeur');
  await p.locator('.node').nth(9).click();
  assert.equal((await state()).screen, 'map', 'une nuit fermée s’est ouverte');
});
await step('les trente nuits se chargent et se gagnent', async () => {
  for (let i = 0; i < 30; i++) {
    await p.evaluate((i) => window.estran.play(i), i);
    const [st, , got] = await solve();
    assert.equal(st, 'won', `nuit ${i + 1}`); assert.equal(got, 3, `nuit ${i + 1}`);
  }
  await p.waitForSelector('#end:not([hidden])', { timeout: 9000 });
  await p.waitForTimeout(500);
  await snap('fin-du-jeu');
  await p.evaluate(() => window.estran.map());
  await p.waitForTimeout(300); await snap('carte-pleine');
});
await step('marée du jour', async () => {
  await p.evaluate(() => window.estran.home());
  await p.click('#b-daily');
  await p.waitForTimeout(200); await snap('jour');
  await p.click('#d-play');
  await p.waitForTimeout(400); await snap('jour-jeu');
  const [st, , got] = await solve();
  assert.equal(st, 'won'); assert.equal(got, 3);
  await p.waitForSelector('#end:not([hidden])', { timeout: 9000 });
  await p.locator('#e-main .main').click();
  const txt = await p.evaluate(() => navigator.clipboard.readText());
  assert.match(txt, /★★★/); console.log(txt.replace(/^/gm, '       | '));
  await snap('jour-fin');
});
await step('atelier : dessiner, poser, vérifier, partager', async () => {
  await p.evaluate(() => window.estran.home());
  await p.click('#b-shop');
  await p.waitForTimeout(300); await snap('atelier');
  const at = (x, y) => p.evaluate(([x, y]) => window.estran.R.toScreen(x, y), [x, y]);
  const drag = async (...pts) => { const q = await Promise.all(pts.map(([x, y]) => at(x, y))); await p.mouse.move(...q[0]); await p.mouse.down(); for (const c of q.slice(1)) await p.mouse.move(...c, { steps: 6 }); await p.mouse.up(); };
  const before = await p.evaluate(() => window.estran.store.data.mine);
  await drag([6.5, 1], [7.3, 3.2], [8.2, 1]);
  const after = await p.evaluate(() => window.estran.store.data.mine);
  assert.notEqual(before, after, 'le relief n’a pas bougé');
  const tools = p.locator('#s-tools button');
  for (const [i, x, y] of [[3, 7.3, 4.6], [4, 10, 4.2], [5, 9, 7.5], [6, 5.5, 3]]) { await tools.nth(i).click(); const c = await at(x, y); await p.mouse.click(...c); }
  const n = await p.evaluate(() => { const l = window.estran.G.level; return [l.stars.length, l.bridges.length, l.clouds.length, l.valves.length]; });
  assert.ok(n.every((v) => v >= 1), `objets posés : ${n}`);
  await snap('atelier-plein');
  await p.click('#s-share');
  const code = await p.inputValue('#s-out');
  assert.match(code, /^ESTRAN-/);
  await snap('atelier-code');
  await p.click('#s-close');
  await p.click('#s-reset');
  await p.click('#s-share'); await p.fill('#s-in', code); await p.click('#s-open');
  assert.equal(await p.evaluate(() => window.estran.store.data.mine), code, 'le code ne rend pas le même dessin');
  await p.click('#s-ask');
  await p.waitForFunction(() => !document.getElementById('s-ask').disabled, null, { timeout: 40000 });
  console.log('       |', await p.textContent('#s-hint'));
  await p.click('#s-try');
  assert.equal((await state()).screen, 'play');
  await p.waitForTimeout(300); await snap('atelier-jeu');
  await p.click('#b-back');
  assert.equal((await state()).screen, 'shop');
});
await step('langue et réglages', async () => {
  await p.locator('#shop [data-go=title]').click();
  const a = await p.textContent('#b-map');
  await p.click('#o-lang');
  assert.notEqual(await p.textContent('#b-map'), a);
  await p.click('#o-lang'); await p.click('#o-sound'); await p.click('#o-music');
  const d = await p.evaluate(() => JSON.parse(localStorage.getItem('estran.v1')));
  assert.equal(d.sound, false); assert.equal(d.music, false);
});
await step('la partie survit à un rechargement', async () => {
  await p.reload(); await p.waitForFunction('window.estran?.G.sim'); await rough();
  assert.match(await p.textContent('#map-sub'), /90 \/ 90/);
});
await step('aucune erreur dans la page', () => { assert.deepEqual(errors.filter((e) => !/GL Driver Message/.test(e)), []); });
await b.close();
srv.kill();
