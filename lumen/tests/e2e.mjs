// Tests de bout en bout (Chromium sans tête). Usage : node tests/e2e.mjs [filtre]
// Le serveur doit tourner (URL=http://localhost:8791 par défaut).
import { createRequire } from 'node:module';
import { mkdirSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const { chromium } = createRequire(import.meta.url)('playwright');

const URL = process.env.URL || 'http://localhost:8791';
const OUT = process.env.OUT || path.join(path.dirname(fileURLToPath(import.meta.url)), 'shots');
const HERE = path.dirname(fileURLToPath(import.meta.url));
mkdirSync(OUT, { recursive: true });
const filter = process.argv[2];
const results = [];
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

const IPHONE = { width: 393, height: 852 };
const DUO_OPEN_L = { width: 890, height: 626 };   // Duo déplié, pliure verticale
const DUO_OPEN_P = { width: 626, height: 890 };   // Duo déplié, pliure horizontale
const DUO_COVER = { width: 466, height: 678 };    // écran externe

let browser;
async function page(viewport = IPHONE, { query = '?mock=1', locale = 'fr-FR', init, fresh = false } = {}) {
  const ctx = await browser.newContext({ viewport, deviceScaleFactor: 2, locale, hasTouch: true, permissions: ['camera'] });
  const p = await ctx.newPage();
  p.errs = [];
  p.on('console', (m) => { if (m.type() === 'error') p.errs.push(m.text()); });
  p.on('pageerror', (e) => p.errs.push('PAGEERROR ' + e.message));
  // « fresh » : tout premier lancement, rien en mémoire (l'onboarding doit s'ouvrir)
  if (!fresh) await p.addInitScript(() => { try { localStorage.setItem('lumen.settings.v1', JSON.stringify({ safetySeen: true })); } catch {} });
  if (init) await p.addInitScript(init);
  await p.goto(URL + '/' + query);
  await p.waitForFunction(() => window.__lumen);
  return p;
}
const shot = (p, name) => p.screenshot({ path: path.join(OUT, name + '.png') });
const state = (p, fn) => p.evaluate(fn);
function check(cond, msg) { if (!cond) throw new Error('ÉCHEC : ' + msg); }
async function waitScreen(p, name, timeout = 15000) { await p.waitForFunction((n) => window.__lumen.screen === n, name, { timeout }); }

async function test(name, fn) {
  if (filter && !name.includes(filter)) return;
  const t0 = Date.now();
  try { await fn(); results.push([name, 'ok', Date.now() - t0]); console.log(`✓ ${name} (${Date.now() - t0} ms)`); }
  catch (e) { results.push([name, 'FAIL', e.message]); console.log(`✗ ${name}\n   ${e.message}`); }
}

// Oriente la vue (mode sans capteurs) vers le premier ennemi vivant.
async function aimAtEnemy(p) {
  return p.evaluate(async () => {
    const o = await import('/js/orient.js');
    const m = window.__lumen.mode;
    const e = m.enemies.find((x) => ['drone', 'crawler', 'swarm', 'boss'].includes(x.type));
    if (!e) return false;
    const v = o.viewAngles();
    let dy = e.yaw - v.yaw; dy = Math.atan2(Math.sin(dy), Math.cos(dy));
    // le viseur est à reticleY (0,45) : on compense l'écart vertical
    const st = window.__lumen.stage;
    const off = Math.atan2((st.h / 2 - st.reticle.y), st.focal);
    o.dragView(dy, (e.pitch - off) - v.pitch);
    return true;
  });
}

async function createAndJoin(viewports, { sentinelLast = false } = {}) {
  const pages = [];
  const host = await page(viewports[0]);
  await host.fill('#in-name', 'Alice');
  await host.click('#btn-create');
  await waitScreen(host, 'lobby');
  const code = await state(host, () => window.__lumen.net.room.code);
  pages.push(host);
  const names = ['Bob', 'Chloé', 'Dany'];
  for (let i = 1; i < viewports.length; i++) {
    const p = await page(viewports[i]);
    await p.fill('#in-name', names[i - 1]);
    await p.fill('#in-code', code);
    if (sentinelLast && i === viewports.length - 1) await p.check('#in-sentinel');
    await p.click('#join-form button[type=submit]');
    await waitScreen(p, 'lobby');
    pages.push(p);
  }
  return { pages, code };
}
const closeAll = async (pages) => { for (const p of pages) await p.context().close(); };
const noErrors = (pages) => { for (const p of pages) check(p.errs.length === 0, 'erreurs console : ' + p.errs.join(' | ')); };

// ---------------------------------------------------------------------------
browser = await chromium.launch({ args: ['--use-fake-ui-for-media-stream', '--use-fake-device-for-media-stream'] });

await test('premier lancement : onboarding complet, puis « Passer »', async () => {
  const p = await page(IPHONE, { fresh: true });
  await p.waitForSelector('#onboarding:not([hidden])');
  check(await state(p, () => document.querySelector('.onb-step:not([hidden])').dataset.step) === '0', 'étape 1 affichée');
  await p.click('#onb-next'); await p.click('#onb-next');
  await p.click('#onb-back');
  check(await state(p, () => document.querySelector('.onb-step:not([hidden])').dataset.step) === '1', 'retour à l\'étape 2');
  await p.click('#onb-next'); await p.click('#onb-next');
  await shot(p, 'onb-4');
  await p.fill('#onb-name', 'Nova');
  await p.click('#onb-next');
  await p.waitForSelector('#onboarding', { state: 'hidden' });
  let s = await state(p, () => ({ ...window.__lumen.settings, field: document.getElementById('in-name').value }));
  check(s.onboarded && s.safetySeen && s.name === 'Nova' && s.field === 'Nova', 'onboarding terminé : pseudo et sécurité enregistrés ' + JSON.stringify(s));
  // une partie se lance alors sans repasser par la fiche sécurité
  await p.click('#btn-solo'); await waitScreen(p, 'game');
  noErrors([p]); await closeAll([p]);

  // « Passer » : pas d'onboarding au retour, mais la fiche sécurité reste obligatoire avant de jouer
  const q = await page(DUO_OPEN_L, { fresh: true });
  await q.waitForSelector('#onboarding:not([hidden])');
  await q.click('#onb-skip');
  await q.waitForSelector('#onboarding', { state: 'hidden' });
  s = await state(q, () => window.__lumen.settings);
  check(s.onboarded && !s.safetySeen, 'passer : onboarded sans safetySeen');
  await q.click('#btn-solo');
  await q.waitForSelector('#sheet-safety:not([hidden])');
  await q.click('#btn-safety-go'); await waitScreen(q, 'game');
  // et on peut le revoir depuis les réglages
  await q.reload(); await q.waitForFunction(() => window.__lumen);
  check(await state(q, () => document.getElementById('onboarding').hidden), 'pas d\'onboarding au second lancement');
  await q.click('#btn-settings'); await q.click('#st-intro');
  await q.waitForSelector('#onboarding:not([hidden])');
  noErrors([q]); await closeAll([q]);
});

await test('accueil + réglages + langues', async () => {
  const p = await page(IPHONE, { query: '' });
  await shot(p, 'home-iphone');
  await p.click('#btn-settings');
  await sleep(200); await shot(p, 'settings');
  for (const lang of ['en', 'es', 'de', 'ru', 'ar']) {
    await p.selectOption('#st-lang', lang);
    await p.waitForFunction((l) => document.documentElement.lang === l, lang);
    const missing = await p.evaluate(() => [...document.querySelectorAll('[data-i18n]')].filter((e) => e.textContent === e.dataset.i18n || !e.textContent.trim()).map((e) => e.dataset.i18n));
    check(missing.length === 0, `${lang} : clés non traduites ${missing.join(',')}`);
  }
  check(await p.evaluate(() => document.documentElement.dir) === 'rtl', 'arabe en RTL');
  await p.click('#sheet-settings [data-close]');
  await shot(p, 'home-arabic');
  noErrors([p]); await closeAll([p]);
});

await test('solo : viser, tirer, éliminer, mourir, résultats, rejouer', async () => {
  const p = await page(IPHONE);
  await p.fill('#in-name', 'Nova');
  await p.click('#btn-solo');
  await waitScreen(p, 'game');
  await p.waitForFunction(() => window.__lumen.mode?.enemies.length > 0, null, { timeout: 8000 });
  const box = await p.locator('#btn-fire').boundingBox();
  await p.mouse.move(box.x + box.width / 2, box.y + box.height / 2);
  await p.mouse.down();
  let kills = 0;
  for (let i = 0; i < 140 && kills < 3; i++) {
    await aimAtEnemy(p); await sleep(60);
    kills = await state(p, () => window.__lumen.mode.kills);
    if (i === 12) await shot(p, 'solo-iphone');
  }
  await p.mouse.up();
  const s = await state(p, () => { const m = window.__lumen.mode; return { kills: m.kills, score: m.score, shots: m.shots, hits: m.hits, wave: m.wave, hp: m.hp }; });
  check(s.kills >= 3, `au moins 3 éliminations (obtenu ${s.kills})`);
  check(s.score > 0 && s.hits > 0 && s.shots >= s.hits, 'score et précision cohérents ' + JSON.stringify(s));
  // gadgets + pause
  await p.click('#gadget-shield');
  check(await state(p, () => window.__lumen.mode.shieldUntil > performance.now()), 'bouclier actif');
  await p.click('#btn-pause'); await sleep(150);
  const t1 = await state(p, () => window.__lumen.stage.time); await sleep(400);
  check(await state(p, () => window.__lumen.stage.time) === t1, 'la pause arrête vraiment le Solo');
  await shot(p, 'solo-pause');
  await p.click('#btn-resume');
  // on laisse les ennemis gagner
  await p.evaluate(() => { window.__lumen.mode.hp = 5; window.__lumen.mode.shieldUntil = 0; });
  await waitScreen(p, 'results', 60000);
  await shot(p, 'solo-results');
  check(await state(p, () => window.__lumen.settings.best.score) > 0, 'record enregistré');
  await p.click('#btn-rematch');
  await waitScreen(p, 'game');
  check(await state(p, () => window.__lumen.mode.hp) === 100, 'nouvelle partie immédiate, PV pleins');
  noErrors([p]); await closeAll([p]);
});

await test('capteurs : orientation et projection, toutes rotations d\'écran', async () => {
  const p = await page(IPHONE);
  const r = await p.evaluate(async () => {
    const o = await import('/js/orient.js');
    const { settings } = await import('/js/settings.js');
    const fire = (a, b, g) => { dispatchEvent(new DeviceOrientationEvent('deviceorientation', { alpha: a, beta: b, gamma: g })); o.updateOrient(); };
    const out = {};
    // comme sur iOS : l'accès aux capteurs passe par une demande d'autorisation
    DeviceOrientationEvent.requestPermission = async () => 'granted';
    const p0 = o.startOrient(); await new Promise((r) => setTimeout(r, 60)); fire(0, 90, 0); await p0; fire(0, 90, 0);
    out.source = o.orient.source;
    out.upright = { f: o.orient.fwd, r: o.orient.right, u: o.orient.up };
    o.recenter();
    const ahead = o.dirFrom(0, 0);
    fire(20, 90, 0); // le joueur tourne à gauche de 20° : la cible doit passer à droite
    out.turnLeftX = o.dot(ahead, o.orient.right); out.turnLeftZ = o.dot(ahead, o.orient.fwd);
    fire(0, 110, 0); // le téléphone bascule vers le haut : la cible descend
    out.tiltUpY = o.dot(ahead, o.orient.up);
    out.ortho = [];
    for (const rot of [0, 90, 180, 270]) {
      settings.viewRot = rot; fire(37, 80, 12);
      const { fwd: f, right: R, up: U } = o.orient;
      const cross = [R[1] * U[2] - R[2] * U[1], R[2] * U[0] - R[0] * U[2], R[0] * U[1] - R[1] * U[0]];
      // repère direct : right x up = -fwd (la caméra regarde vers -Z de l'écran)
      out.ortho.push({ rot, rf: o.dot(R, f), uf: o.dot(U, f), ru: o.dot(R, U), hand: o.dot(cross, f) });
    }
    settings.viewRot = 0;
    return out;
  });
  const near = (a, b, e = 1e-6) => Math.abs(a - b) < e;
  check(r.source === 'sensor', 'source capteur');
  check(near(r.upright.f[1], 1) && near(r.upright.u[2], 1) && near(r.upright.r[0], 1), 'téléphone droit : avant=nord, haut=haut ' + JSON.stringify(r.upright));
  check(r.turnLeftX > 0.3 && r.turnLeftZ > 0, 'tourner à gauche déplace la cible vers la droite');
  check(r.tiltUpY < -0.3, 'basculer vers le haut déplace la cible vers le bas');
  for (const o of r.ortho) check(near(o.rf, 0) && near(o.uf, 0) && near(o.ru, 0) && near(o.hand, -1), 'repère orthonormé direct à ' + o.rot + '° ' + JSON.stringify(o));
  noErrors([p]); await closeAll([p]);
});

await test('duel à 2 : salon, règles, tirs, élimination, résultats, revanche immédiate', async () => {
  const { pages: [a, b], code } = await createAndJoin([IPHONE, IPHONE]);
  check(/^[A-Z]{4}$/.test(code), 'code à 4 lettres');
  await a.selectOption('#set-lives', '1');
  await a.selectOption('#set-hp', '50');
  await b.waitForFunction(() => window.__lumen.net.room.settings.lives === 1 && window.__lumen.net.room.settings.hp === 50);
  check(await b.locator('#set-hp').isDisabled(), 'seul l\'hôte modifie les règles');
  await b.click('#weapon-list [data-w=lance]');
  await b.click('#btn-ready');
  await a.waitForFunction(() => window.__lumen.net.room.players.every((p) => p.ready || p.id === window.__lumen.net.id));
  await shot(a, 'lobby-host'); await shot(b, 'lobby-guest');
  await a.click('#btn-start');
  await Promise.all([waitScreen(a, 'game'), waitScreen(b, 'game')]);
  await a.waitForFunction(() => window.__lumen.net.room.phase === 'playing' && window.__lumen.mode?.gun, null, { timeout: 10000 });
  await sleep(2300); // protection de réapparition
  const box = await a.locator('#btn-fire').boundingBox();
  await a.mouse.move(box.x + box.width / 2, box.y + box.height / 2);
  await a.mouse.down();
  await sleep(350); await shot(a, 'versus-firing'); await shot(b, 'versus-hit');
  await Promise.all([waitScreen(a, 'results', 20000), waitScreen(b, 'results', 20000)]);
  await a.mouse.up();
  await sleep(300);
  await shot(a, 'results-winner'); await shot(b, 'results-loser');
  const last = await state(a, () => window.__lumen.net.room.last);
  check(last.why === 'eliminated' && last.winner === await state(a, () => window.__lumen.net.id), 'Alice gagne par élimination ' + JSON.stringify(last));
  check((await a.textContent('#results-title')).includes('Victoire') && (await b.textContent('#results-title')).includes('Défaite'), 'titres victoire/défaite');
  check(await b.locator('#btn-rematch').isHidden(), 'l\'invité attend l\'hôte');
  // revanche sans minuteur
  const t0 = Date.now();
  await a.click('#btn-rematch');
  await Promise.all([waitScreen(a, 'game'), waitScreen(b, 'game')]);
  check(Date.now() - t0 < 3000, 'revanche lancée en moins de 3 s');
  await a.waitForFunction(() => window.__lumen.net.room.phase === 'playing');
  check(await state(b, () => window.__lumen.net.room.players.every((p) => p.hp === 50 && p.kills === 0)), 'stats remises à zéro');
  // l'hôte arrête la partie puis retourne au salon
  await a.click('#btn-pause'); await a.click('#btn-endgame');
  await Promise.all([waitScreen(a, 'results'), waitScreen(b, 'results')]);
  await a.click('#btn-to-lobby');
  await Promise.all([waitScreen(a, 'lobby'), waitScreen(b, 'lobby')]);
  noErrors([a, b]); await closeAll([a, b]);
});

await test('reprise de siège après rechargement de la page', async () => {
  const { pages: [a, b], code } = await createAndJoin([IPHONE, IPHONE]);
  const idB = await state(b, () => window.__lumen.net.id);
  await b.reload();
  await b.waitForFunction(() => window.__lumen);
  await a.waitForFunction((id) => window.__lumen.net.room.players.find((p) => p.id === id)?.connected === false, idB);
  check(await b.locator('#btn-resume-room').isVisible(), 'bouton « Reprendre la partie »');
  check((await b.textContent('#btn-resume-room')).includes(code), 'le bouton affiche le code');
  await b.click('#btn-resume-room');
  await waitScreen(b, 'lobby');
  check(await state(b, () => window.__lumen.net.id) === idB, 'même joueur retrouvé');
  check(await state(a, () => window.__lumen.net.room.players.length) === 2, 'pas de doublon');
  // l'hôte part : passation
  await a.click('#btn-leave');
  await b.waitForFunction((id) => window.__lumen.net.room.hostId === id, idB);
  check(await b.locator('#btn-start').isVisible(), 'le nouvel hôte peut lancer');
  noErrors([a, b]); await closeAll([a, b]);
});

await test('3 joueurs : scan des tenues et attribution des tirs', async () => {
  const { pages: [a, b, c] } = await createAndJoin([IPHONE, IPHONE, IPHONE]);
  const red = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], blue = [0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0];
  const ids = await state(a, () => window.__lumen.net.room.players.map((p) => p.id));
  // Alice scanne Bob (rouge) puis Chloé (bleu) via l'interface
  for (const [idx, sig] of [[1, red], [2, blue]]) {
    await a.evaluate((s) => { window.__mockPersons = [{ x: 0.5, y: 0.5, h: 0.5, sig: s }]; }, sig);
    await a.click('#btn-scan');
    await a.waitForSelector(`#scan-players [data-id="${ids[idx]}"]`);
    await a.click(`#scan-players [data-id="${ids[idx]}"]`);
    await a.waitForFunction(() => document.getElementById('scan-fx')._persons?.length > 0);
    if (idx === 1) await shot(a, 'scan');
    await a.click('#btn-scan-capture');
    await a.waitForFunction((id) => window.__lumen.net.room.players.find((p) => p.id === id).scanned, ids[idx]);
    await a.click('#sheet-scan [data-close]');
  }
  await a.click('#btn-start');
  await a.waitForFunction(() => window.__lumen.net.room.phase === 'playing' && window.__lumen.mode?.gun, null, { timeout: 10000 });
  await sleep(2300);
  // Alice vise quelqu'un en bleu foncé (éclairage différent) : ce doit être Chloé
  await a.evaluate(() => { window.__mockPersons = [{ x: 0.5, y: 0.5, h: 0.5, sig: [0, 0, 0, 0, 0.2, 0.6, 0.05, 0, 0.15, 0, 0] }]; });
  await sleep(300);
  await a.keyboard.down('Space'); await sleep(500); await a.keyboard.up('Space');
  await sleep(300);
  const hp = await state(a, () => window.__lumen.net.room.players.map((p) => p.hp));
  check(hp[1] === 100 && hp[2] < 100, 'Chloé (bleu) touchée, Bob (rouge) intact : ' + hp.join(','));
  noErrors([a, b, c]); await closeAll([a, b, c]);
});

await test('équipes + Balise sur Duo déplié', async () => {
  const { pages: [a, b, s] } = await createAndJoin([DUO_OPEN_L, IPHONE, DUO_OPEN_P], { sentinelLast: true });
  check(await state(a, () => document.body.dataset.layout) === 'dual-h', 'Duo paysage = deux panneaux côte à côte');
  check(await state(s, () => document.body.dataset.layout) === 'dual-v', 'Duo portrait = deux panneaux empilés');
  await a.click('#set-mode [data-v=teams]');
  await s.waitForFunction(() => window.__lumen.net.room.settings.mode === 'teams');
  await s.click('#sentinel-team [data-v=A]'); // la Balise protège l'équipe d'Alice
  await a.waitForFunction(() => window.__lumen.net.room.players.find((p) => p.role === 'sentinel')?.team === 'A');
  await shot(a, 'duo-lobby-landscape'); await shot(s, 'duo-lobby-sentinel');
  await a.click('#btn-start');
  await Promise.all([waitScreen(a, 'game'), waitScreen(b, 'game'), waitScreen(s, 'game')]);
  await a.waitForFunction(() => window.__lumen.net.room.phase === 'playing');
  await s.waitForFunction(() => window.__lumen.mode);
  await sleep(4200);
  await shot(a, 'duo-versus-landscape'); await shot(s, 'duo-sentinel-portrait'); await shot(b, 'versus-iphone');
  const r = await state(a, () => window.__lumen.net.room.players.map((p) => ({ n: p.name, role: p.role, team: p.team, hp: p.hp })));
  const bob = r.find((p) => p.n === 'Bob'), alice = r.find((p) => p.n === 'Alice');
  check(bob.team === 'B' && bob.hp < 100, 'la Balise touche l\'adversaire (Bob) ' + JSON.stringify(r));
  check(alice.hp === 100, 'la Balise épargne son équipe (Alice)');
  check(await a.locator('#tactical').isVisible() && await b.locator('#tactical').isHidden(), 'panneau tactique seulement sur écran déplié');
  noErrors([a, b, s]); await closeAll([a, b, s]);
});

await test('Duo : solo déplié (2 orientations) + écran externe', async () => {
  for (const [vp, name, layout] of [[DUO_OPEN_L, 'duo-solo-landscape', 'dual-h'], [DUO_OPEN_P, 'duo-solo-portrait', 'dual-v'], [DUO_COVER, 'duo-solo-cover', 'single']]) {
    const p = await page(vp);
    check(await state(p, () => document.body.dataset.layout) === layout, `${name} : mise en page ${layout}`);
    await shot(p, name.replace('solo', 'home'));
    await p.click('#btn-solo');
    await waitScreen(p, 'game');
    await p.waitForFunction(() => window.__lumen.mode?.enemies.length > 0, null, { timeout: 8000 });
    for (let i = 0; i < 8; i++) { await aimAtEnemy(p); await sleep(50); }
    await shot(p, name);
    // dépliage / rotation en cours de partie : la scène se recale sans se déformer
    await p.setViewportSize({ width: vp.height, height: vp.width });
    await sleep(400);
    const ok = await state(p, () => { const st = window.__lumen.stage, r = st.el.getBoundingClientRect(); return Math.abs(st.w - r.width) < 1 && Math.abs(st.h - r.height) < 1 && st.reticle.x > 0 && st.reticle.x < st.w; });
    check(ok, `${name} : scène recalée après rotation`);
    await shot(p, name + '-rotated');
    noErrors([p]); await closeAll([p]);
  }
});

await test('invasion coop à 2', async () => {
  const { pages: [a, b] } = await createAndJoin([IPHONE, IPHONE]);
  await a.click('#set-mode [data-v=coop]');
  await b.waitForFunction(() => window.__lumen.net.room.settings.mode === 'coop');
  await a.click('#btn-start');
  await Promise.all([waitScreen(a, 'game'), waitScreen(b, 'game')]);
  check(await state(a, () => window.__lumen.mode?.enemies?.length ?? 0) === 0, 'aucun ennemi pendant le compte à rebours');
  await a.waitForFunction(() => window.__lumen.mode?.enemies?.length > 0, null, { timeout: 12000 });
  check(await state(a, () => window.__lumen.net.room.phase) === 'playing', 'la vague démarre après le compte à rebours');
  await a.keyboard.down('Space');
  for (let i = 0; i < 80; i++) { await aimAtEnemy(a); await sleep(60); if (await state(a, () => window.__lumen.mode.kills) >= 2) break; }
  await a.keyboard.up('Space');
  await sleep(1200);
  const coop = await state(b, () => window.__lumen.net.room.coop);
  check(coop.score > 0, 'score commun partagé avec le coéquipier ' + JSON.stringify(coop));
  await shot(a, 'coop');
  noErrors([a, b]); await closeAll([a, b]);
});

await browser.close();

// Détection réelle (MediaPipe) sur une photo servie comme caméra factice.
browser = await chromium.launch({ args: ['--use-fake-ui-for-media-stream', '--use-fake-device-for-media-stream', `--use-file-for-fake-video-capture=${path.join(HERE, 'assets/pose.y4m')}`, '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
await test('détection réelle : une personne filmée est verrouillée et touchée', async () => {
  const mk = async (name) => { const p = await page(DUO_OPEN_L, { query: '' }); await p.fill('#in-name', name); return p; };
  const a = await mk('Alice'); await a.click('#btn-create'); await waitScreen(a, 'lobby');
  const code = await state(a, () => window.__lumen.net.room.code);
  const b = await mk('Bob'); await b.fill('#in-code', code); await b.click('#join-form button[type=submit]'); await waitScreen(b, 'lobby');
  await a.click('#btn-start');
  await waitScreen(a, 'game');
  await a.waitForFunction(() => window.__lumen.mode?.persons?.length > 0, null, { timeout: 60000 });
  const info = await state(a, () => { const m = window.__lumen.mode, st = window.__lumen.stage, p = m.persons[0]; const c = st.toScreen((p.torso.x0 + p.torso.x1) / 2, (p.torso.y0 + p.torso.y1) / 2); return { n: m.persons.length, mock: m.vision.mock, cost: Math.round(m.vision.cost), c, size: p.size }; });
  check(!info.mock, 'vrai détecteur chargé');
  // visée tactile : on amène le viseur sur le torse détecté
  await a.evaluate((c) => { const st = window.__lumen.stage; window.__lumen.settings.aim = 'touch'; st.aimOff.x = c.x - st.w / 2; st.aimOff.y = c.y - st.h * window.__lumen.settings.reticleY; }, info.c);
  await a.waitForFunction(() => window.__lumen.mode.lock);
  await sleep(1800);
  await shot(a, 'real-detection');
  // Sans carte graphique, une détection prend plus d'une seconde et fige la page :
  // on garde la gâchette enfoncée jusqu'à ce qu'un tir soit compté (15 s au plus).
  await a.keyboard.down('Space');
  await a.waitForFunction(() => window.__lumen.net.room.players.find((p) => p.name === 'Bob').hp < 100, null, { timeout: 15000 }).catch(() => {});
  await a.keyboard.up('Space'); await sleep(300);
  const hp = await state(a, () => window.__lumen.net.room.players.find((p) => p.name === 'Bob').hp);
  check(hp < 100, `Bob touché via la détection réelle (PV ${hp}) ; coût détection ${info.cost} ms`);
  console.log('   détection :', JSON.stringify(info));
  noErrors([a, b]); await closeAll([a, b]);
});
await browser.close();

const failed = results.filter((r) => r[1] !== 'ok');
console.log(`\n${results.length - failed.length}/${results.length} scénarios réussis`);
process.exit(failed.length ? 1 : 0);
