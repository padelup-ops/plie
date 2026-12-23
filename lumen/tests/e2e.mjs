// Tests de bout en bout (Chromium sans tête). Usage : node tests/e2e.mjs [filtre]
// Le serveur doit tourner (URL=http://localhost:8791 par défaut).
import { createRequire } from 'node:module';
import { mkdirSync } from 'node:fs';
import path from 'node:path';
import os from 'node:os';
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
// intro : 'seen' (défaut) = l'ouverture complète a déjà été vue aujourd'hui, donc version courte, et on attend qu'elle ait
// quitté l'écran ; 'watch' = on rend la main tout de suite pour observer l'ouverture elle-même.
async function page(viewport = IPHONE, { query = '?mock=1', locale = 'fr-FR', init, fresh = false, free = false, intro = 'seen', reducedMotion = 'no-preference' } = {}) {
  const ctx = await browser.newContext({ viewport, deviceScaleFactor: 2, locale, hasTouch: true, permissions: ['camera'], reducedMotion });
  const p = await ctx.newPage();
  p.errs = [];
  p.on('console', (m) => { if (m.type() === 'error') p.errs.push(m.text()); });
  p.on('pageerror', (e) => p.errs.push('PAGEERROR ' + e.message));
  // « fresh » : tout premier lancement, rien en mémoire (l'onboarding doit s'ouvrir)
  // (posé une seule fois : un rechargement de page garde ce que le joueur a fait entre-temps)
  if (!fresh) await p.addInitScript(() => { try { if (!localStorage.getItem('lumen.settings.v1')) localStorage.setItem('lumen.settings.v1', JSON.stringify({ safetySeen: true, zone: 'around' })); } catch {} });
  // Par défaut les scénarios jouent le jeu complet : Pass Arène simulé (le serveur de test accepte le jeton « dev »).
  if (!free) await p.addInitScript(() => { window.__LUMEN_PASS_DEV = 'dev'; window.__LUMEN_PASS_OWNED = true; });
  else await p.addInitScript(() => { window.__LUMEN_PASS_DEV = 'dev'; });
  if (init) await p.addInitScript(init);
  if (intro === 'seen') await p.addInitScript(() => { try { localStorage.setItem('lumen.boot.v1', window.__LUMEN_DAY ?? new Date().toLocaleDateString('sv')); } catch {} });
  if (intro === 'watch') { await p.addInitScript(BOOT_LOG); await p.goto(URL + '/' + query, { waitUntil: 'commit' }); return p; }
  await p.goto(URL + '/' + query);
  await p.waitForFunction(() => window.__lumen);
  await bootGone(p);
  return p;
}
const bootGone = (p, timeout = 12000) => p.waitForFunction(() => !document.getElementById('boot'), null, { timeout });
// Journal de l'ouverture, tenu image par image dans la page : version jouée, titre apparu ou non, équerres, fin.
const BOOT_LOG = () => {
  const log = window.__bootLog = { variant: null, titled: false, brackets: 0, split: false, covered: true, frames: 0, seen: false, removedAt: null };
  const tick = () => {
    const el = document.getElementById('boot');
    if (!el) { if (log.seen) { log.removedAt = performance.now(); return; } return requestAnimationFrame(tick); }
    log.seen = true; log.frames++;
    log.variant = el.dataset.variant ?? log.variant;
    const w = el.querySelector('.boot-half.top .boot-word span');
    if (w.getBoundingClientRect().top < w.parentElement.getBoundingClientRect().bottom - 4) log.titled = true;
    for (const b of el.querySelectorAll('.boot-br')) log.brackets = Math.max(log.brackets, Number(getComputedStyle(b).opacity));
    if (el.classList.contains('split')) log.split = true;
    // tant que l'écran n'est pas ouvert, rien du jeu n'est atteignable sous l'ouverture
    else if (!el.contains(document.elementFromPoint(innerWidth / 2, innerHeight * 0.8))) log.covered = false;
    requestAnimationFrame(tick);
  };
  tick();
};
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
  // une partie se lance alors sans repasser par la fiche sécurité ; la toute première demande où l'on joue
  await p.click('#btn-solo');
  await p.waitForSelector('#sheet-zone:not([hidden])');
  check(await state(p, () => window.__lumen.screen) === 'home' && await state(p, () => document.getElementById('sheet-safety').hidden), 'première partie : choix de la zone avant de lancer, sans fiche sécurité');
  check(await state(p, () => document.querySelector('.zone-pick.on')?.dataset.zone) === 'front', '« devant moi » est le choix mis en avant');
  await shot(p, 'zone-choix');
  await p.click('.zone-pick[data-zone=front]'); await waitScreen(p, 'game');
  await p.waitForFunction(() => window.__lumen.mode, null, { timeout: 8000 });
  check(await state(p, () => window.__lumen.settings.zone === 'front' && window.__lumen.mode.front === true), 'zone « devant moi » enregistrée et appliquée à la partie');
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
  await q.click('#btn-safety-go');
  await q.waitForSelector('#sheet-zone:not([hidden])');
  await q.click('.zone-pick[data-zone=around]'); await waitScreen(q, 'game');
  await q.waitForFunction(() => window.__lumen.mode, null, { timeout: 8000 });
  check(await state(q, () => window.__lumen.settings.zone === 'around' && window.__lumen.mode.front === false), 'zone « tout autour » enregistrée et appliquée');
  // et on peut le revoir depuis les réglages
  await q.reload(); await q.waitForFunction(() => window.__lumen);
  check(await state(q, () => document.getElementById('onboarding').hidden), 'pas d\'onboarding au second lancement');
  await q.click('#btn-settings'); await q.click('#st-intro');
  await q.waitForSelector('#onboarding:not([hidden])');
  noErrors([q]); await closeAll([q]);
});

await test('ouverture : première image, version complète puis courte, toucher pour passer, animations réduites', async () => {
  const today = new Date().toLocaleDateString('sv');
  const log = (p) => state(p, () => window.__bootLog);
  // 1. tout premier lancement : la première image est celle de l'écran de lancement natif (logo centré, 15 % du grand côté)
  const p = await page(IPHONE, { fresh: true, intro: 'watch' });
  await p.waitForSelector('#boot .boot-mark');
  const first = await state(p, () => { const m = document.querySelector('.boot-mark'), r = m.getBoundingClientRect(), cs = getComputedStyle(m); return { w: parseFloat(cs.width), h: parseFloat(cs.height), cx: r.left + r.width / 2, cy: r.top + r.height / 2, vw: innerWidth, vh: innerHeight, bg: getComputedStyle(document.getElementById('boot')).backgroundColor }; });
  check(Math.abs(first.w - 0.15 * Math.max(first.vw, first.vh)) < 1 && Math.abs(first.w - first.h) < 0.5, 'logo à 15 % du grand côté ' + JSON.stringify(first));
  check(Math.abs(first.cx - first.vw / 2) < 1 && Math.abs(first.cy - first.vh / 2) < 1, 'logo centré');
  check(first.bg === 'rgb(11, 13, 18)', 'fond de l\'écran de lancement : ' + first.bg);
  // version complète : le titre sort du faisceau, avec la devise dans la langue du téléphone
  await p.waitForFunction(() => window.__bootLog.titled && Number(getComputedStyle(document.querySelector('.boot-tag')).opacity) > 0.99, null, { timeout: 8000 });
  const title = await state(p, () => ({ words: [...document.querySelectorAll('.boot-word span')].map((e) => e.textContent), tag: document.querySelector('.boot-tag').textContent, variant: document.getElementById('boot').dataset.variant }));
  check(title.variant === 'full' && title.words.join(' ') === 'Lumen Clash' && title.tag === 'Laser game en réalité augmentée', 'titre et devise ' + JSON.stringify(title));
  await shot(p, 'boot-title');
  await bootGone(p);
  const l1 = await log(p);
  check(l1.split && l1.covered && l1.brackets > 0.99, 'ouverture jouée jusqu\'au bout, jeu inatteignable avant ' + JSON.stringify(l1));
  // l'écran révélé est le bon du premier coup : l'introduction, déjà utilisable
  check(await state(p, () => !document.getElementById('onboarding').hidden && document.getElementById('onboarding').contains(document.elementFromPoint(innerWidth / 2, innerHeight / 2))), 'introduction révélée et atteignable');
  check(await state(p, () => localStorage.getItem('lumen.boot.v1')) === today, 'ouverture complète notée comme vue aujourd\'hui');
  await p.click('#onb-skip');

  // 2. deuxième ouverture le même jour : version courte, sans titre
  await p.reload({ waitUntil: 'commit' });
  await p.waitForFunction(() => window.__bootLog?.seen);
  await bootGone(p);
  const l2 = await log(p);
  check(l2.variant === 'short' && !l2.titled && l2.split && l2.covered, 'version courte sans titre ' + JSON.stringify(l2));
  check(await state(p, () => window.__lumen.screen === 'home' && document.getElementById('onboarding').hidden), 'accueil après la version courte');
  // le lendemain : version complète à nouveau
  await p.evaluate(() => localStorage.setItem('lumen.boot.v1', '2026-01-01'));
  await p.reload({ waitUntil: 'commit' });
  await p.waitForFunction(() => window.__bootLog?.variant);
  check((await log(p)).variant === 'full', 'version complète à la première ouverture du jour');
  // 3. un toucher pendant le verrouillage passe tout : pas de titre, on arrive sur l'accueil
  await p.touchscreen.tap(IPHONE.width / 2, IPHONE.height * 0.3);
  await bootGone(p);
  const l3 = await log(p);
  check(!l3.titled && l3.split, 'toucher : ouverture passée sans titre ' + JSON.stringify(l3));
  await p.click('#btn-settings'); // l'accueil répond tout de suite
  await p.waitForSelector('#sheet-settings:not([hidden])');
  await p.context().close();

  // 4. « réduire les animations » : une simple fondue, ni équerres ni titre
  const r = await page(IPHONE, { intro: 'watch', reducedMotion: 'reduce', locale: 'en-US' });
  await r.waitForFunction(() => window.__bootLog?.variant);
  check(await state(r, () => document.querySelector('.boot-tag').textContent) === 'Augmented reality laser tag', 'devise en anglais');
  await bootGone(r);
  const l4 = await log(r);
  check(l4.variant === 'still' && !l4.titled && l4.brackets === 0 && !l4.split, 'fondue seule ' + JSON.stringify(l4));
  check(await state(r, () => localStorage.getItem('lumen.boot.v1')) === null, 'la version complète reste à voir');
  await r.context().close();

  // 5. lien d'invitation : version courte même à la première ouverture
  const j = await page(IPHONE, { intro: 'watch', query: '?mock=1&join=ZZZZ' });
  await j.waitForFunction(() => window.__bootLog?.variant);
  check((await log(j)).variant === 'short', 'lien d\'invitation : version courte');
  await bootGone(j);
  await j.context().close();

  // 6. page sans script (ou script en panne) : le filet de sécurité libère l'écran au bout de 6 s
  const ctx = await browser.newContext({ viewport: IPHONE, javaScriptEnabled: false });
  const n = await ctx.newPage();
  await n.goto(URL + '/');
  check(await n.locator('#boot').evaluate((e) => getComputedStyle(e).visibility) === 'visible', 'ouverture affichée sans script');
  await n.waitForTimeout(6600);
  check(await n.locator('#boot').evaluate((e) => getComputedStyle(e).visibility) === 'hidden', 'filet de sécurité : écran libéré');
  await ctx.close();
});

await test('accueil + réglages + langues', async () => {
  const p = await page(IPHONE, { query: '' });
  await shot(p, 'home-iphone');
  await p.click('#btn-settings');
  await sleep(200); await shot(p, 'settings');
  for (const lang of ['en', 'es', 'de', 'ru', 'ja', 'zh', 'ko', 'ar']) {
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
  // carrière : la partie rapporte de l'expérience, affichée sur l'écran de résultats
  const xp = await state(p, () => ({ xp: window.__lumen.career.xp, games: window.__lumen.career.state.games, shown: !document.getElementById('results-career').hidden,
    gain: document.getElementById('rc-gain').textContent, lines: document.querySelectorAll('#rc-lines li').length, kills: window.__lumen.career.records.kills }));
  check(xp.xp >= 10 && xp.games === 1 && xp.shown && xp.gain === `+${xp.xp} XP` && xp.lines >= 1 && xp.kills >= 3, 'expérience créditée et affichée ' + JSON.stringify(xp));
  await p.click('#btn-rematch');
  await waitScreen(p, 'game');
  check(await state(p, () => window.__lumen.mode.hp) === 100, 'nouvelle partie immédiate, PV pleins');
  noErrors([p]); await closeAll([p]);
});

await test('solo contre la montre : temps qui file, hors combat puis retour, fin au chrono, record, rejouer', async () => {
  const p = await page(IPHONE);
  await p.fill('#in-name', 'Nova');
  check(await p.textContent('#btn-rush b') === 'Contre la montre' && await p.textContent('#home-rush-best') === '', 'accueil : entrée « Contre la montre », pas encore de record');
  await p.click('#btn-rush');
  await waitScreen(p, 'game');
  await p.waitForFunction(() => window.__lumen.mode?.state === 'rush' && window.__lumen.mode.enemies.length > 0, null, { timeout: 8000 });
  const start = await state(p, () => ({ timed: window.__lumen.mode.timed, timer: document.getElementById('hud-timer').textContent, wave: window.__lumen.mode.wave }));
  check(start.timed === 90 && /^1:[23]\d$/.test(start.timer) && start.wave === 1, 'départ : 90 secondes au chrono ' + JSON.stringify(start));
  const box = await p.locator('#btn-fire').boundingBox();
  await p.mouse.move(box.x + box.width / 2, box.y + box.height / 2);
  await p.mouse.down();
  let kills = 0;
  for (let i = 0; i < 140 && kills < 2; i++) { await aimAtEnemy(p); await sleep(60); kills = await state(p, () => window.__lumen.mode.kills); }
  await p.mouse.up();
  check(kills >= 2, `au moins 2 éliminations (obtenu ${kills})`);
  await shot(p, 'rush-iphone');
  // le niveau monte avec le temps, sans pause entre des vagues
  await p.evaluate(() => { window.__lumen.mode.stateT = 46; });
  await p.waitForFunction(() => window.__lumen.mode.wave === 4, null, { timeout: 4000 });
  // touché à mort : pas de fin de partie, trois secondes hors combat, puis retour avec toute la vie
  await p.evaluate(() => { const m = window.__lumen.mode; m.shieldUntil = 0; m.hurt(999); });
  const down = await state(p, () => ({ alive: window.__lumen.mode.alive, ended: window.__lumen.mode.ended, shown: !document.getElementById('hud-dead').hidden, title: document.getElementById('hud-dead-title').textContent }));
  check(!down.alive && !down.ended && down.shown && down.title === 'Hors combat', 'hors combat sans fin de partie ' + JSON.stringify(down));
  await p.waitForFunction(() => window.__lumen.mode.alive && window.__lumen.mode.hp === 100 && document.getElementById('hud-dead').hidden, null, { timeout: 6000 });
  // fin au chrono
  const score = await state(p, () => { const m = window.__lumen.mode; m.score += 400; m.stateT = 89.2; return m.score; });
  await waitScreen(p, 'results', 15000);
  await shot(p, 'rush-results');
  const res = await state(p, () => ({ title: document.getElementById('results-title').textContent, sub: document.getElementById('results-sub').textContent,
    stats: [...document.querySelectorAll('#results-stats small')].map((e) => e.textContent), rush: window.__lumen.career.records.rush, solo: window.__lumen.settings.best.score, wave: window.__lumen.career.records.wave }));
  check(res.title === 'Contre la montre' && res.sub === 'Nouveau record !' && res.stats.includes('Série max') && !res.stats.includes('Vague atteinte'), 'résultats du contre la montre ' + JSON.stringify(res));
  check(res.rush === score && res.solo === 0 && res.wave === 0, 'record à part : celui de l’Invasion ne bouge pas ' + JSON.stringify(res));
  await p.click('#btn-rematch');
  await waitScreen(p, 'game');
  check(await state(p, () => window.__lumen.mode.timed) === 90, 'rejouer relance un contre la montre');
  await p.click('#btn-pause'); await p.click('#btn-quit'); await waitScreen(p, 'home');
  check((await p.textContent('#home-rush-best')).includes(String(score)), 'accueil : le record s’affiche');
  // la musique se règle à part des sons
  await p.click('#btn-settings');
  check(await p.isChecked('#st-music'), 'musique activée par défaut');
  await p.locator('label.switch:has(#st-music)').click();
  check(await state(p, () => window.__lumen.settings.music) === false && await state(p, () => window.__lumen.settings.sound) === true, 'couper la musique laisse les sons');
  noErrors([p]); await closeAll([p]);
});

// Retour d'un vrai joueur : « il faut se tordre ». En zone « devant moi », personne ne doit avoir à se retourner
// ni à lever le téléphone à hauteur des yeux : on fait défiler des vagues entières sans bouger et on mesure.
await test('zone de jeu : « devant moi » garde tout face au joueur à sa hauteur, « tout autour » encercle, Recentrer ramène tout', async () => {
  // Joue les vagues « waves » sans que le joueur ne bouge ; relève, image par image, l'écart de chaque ennemi au regard.
  const survey = (p, waves) => p.evaluate(async (waves) => {
    const o = await import('/js/orient.js');
    const m = window.__lumen.mode, kinds = ['drone', 'crawler', 'swarm', 'boss', 'bolt', 'orb'];
    const r = { n: 0, maxYaw: 0, minPitch: 9, maxPitch: -9, behind: 0, types: {} };
    const wrap = (a) => Math.atan2(Math.sin(a), Math.cos(a));
    for (const w of waves) {
      m.enemies = []; m.hp = m.maxHp; m.alive = true; m.startWave(w, 1000 + w);
      // en plus de la vague normale : plusieurs ennemis de chaque type, dont un rampant et un essaim déjà tout près
      for (let k = 0; k < 4; k++) { m.spawn('drone'); m.spawn('crawler'); const gy = m.around(2.2); for (let j = 0; j < 3; j++) m.spawn('swarm', gy); }
      m.enemies.find((e) => e.type === 'crawler').dist = 2.2; m.enemies.find((e) => e.type === 'swarm').dist = 3;
      if (w % 5 === 0) m.spawn('boss');
      for (const e of m.enemies) if (e.type === 'drone' || e.type === 'boss') e.cool = 0.2;   // ils tirent pendant l'observation
      const until = performance.now() + 2600;
      while (performance.now() < until) {
        m.hp = m.maxHp; m.shieldUntil = performance.now() + 500;   // on observe, on ne meurt pas
        const v = o.viewAngles();
        for (const e of m.enemies) {
          if (!kinds.includes(e.type)) continue;
          const dy = Math.abs(wrap(e.yaw - v.yaw)), dp = e.pitch - v.pitch;
          r.n++; r.types[e.type] = 1;
          r.maxYaw = Math.max(r.maxYaw, dy); r.minPitch = Math.min(r.minPitch, dp); r.maxPitch = Math.max(r.maxPitch, dp);
          if (dy > Math.PI / 2) r.behind++;
        }
        await new Promise((ok) => requestAnimationFrame(ok));
      }
    }
    r.types = Object.keys(r.types).sort().join(',');
    return r;
  }, waves);
  const start = async (zone, pitch = 0) => {
    const p = await page(IPHONE, { init: `localStorage.setItem('lumen.settings.v1', JSON.stringify({ safetySeen: true, zone: '${zone}' }))` });
    await p.click('#btn-solo'); await waitScreen(p, 'game');
    check(await state(p, () => document.getElementById('sheet-zone').hidden), 'zone déjà choisie : pas de question au lancement');
    if (pitch) await p.evaluate(async (d) => { (await import('/js/orient.js')).dragView(0, d); }, pitch);
    await p.waitForFunction(() => window.__lumen.mode?.state === 'fight', null, { timeout: 8000 });
    return p;
  };
  const WAVES = [1, 3, 6, 9, 10, 14];   // la 10 a un boss ; à partir de la 9, « tout autour » couvre 360°

  // 1. Devant moi, téléphone tenu droit : tout reste dans un secteur de ±0,5 rad (29°) et près de la ligne de visée.
  const p = await start('front');
  const f = await survey(p, WAVES);
  check(f.n > 400 && ['bolt', 'boss', 'crawler', 'drone', 'swarm'].every((k) => f.types.split(',').includes(k)), 'tous les types d’ennemis et leurs tirs observés ' + JSON.stringify(f));
  check(f.maxYaw <= 0.56 && f.behind === 0, `devant moi : aucun ennemi à plus de 32° du regard (max ${(f.maxYaw * 57.3).toFixed(0)}°)`);
  check(f.minPitch >= -0.36 && f.maxPitch <= 0.34, `devant moi : hauteur contenue (de ${(f.minPitch * 57.3).toFixed(0)}° à ${(f.maxPitch * 57.3).toFixed(0)}°)`);
  await shot(p, 'zone-devant');

  // 2. Recentrer : le joueur se tourne d'un quart de tour (il change de place) ; tout revient devant lui.
  await p.evaluate(async () => { const o = await import('/js/orient.js'); const m = window.__lumen.mode; m.enemies = []; m.startWave(6, 77); o.dragView(1.5, 0); });
  await sleep(1500);
  const wrapYaw = () => state(p, async () => { const o = await import('/js/orient.js'); const v = o.viewAngles(), m = window.__lumen.mode;
    const l = m.enemies.filter((e) => ['drone', 'crawler', 'swarm'].includes(e.type)).map((e) => Math.abs(Math.atan2(Math.sin(e.yaw - v.yaw), Math.cos(e.yaw - v.yaw))));
    return { n: l.length, max: Math.max(0, ...l), min: Math.min(9, ...l) }; });
  const away = await wrapYaw();
  check(away.n > 0 && away.min > 0.6, 'après un quart de tour, les ennemis sont restés là où ils étaient ' + JSON.stringify(away));
  await p.click('#btn-pause'); await p.click('#btn-recenter'); await sleep(200);
  const back = await wrapYaw();
  check(back.n > 0 && back.max <= 0.56, 'Recentrer ramène tous les ennemis devant le joueur ' + JSON.stringify(back));
  noErrors([p]); await closeAll([p]);

  // 3. Joueur assis, téléphone incliné vers le bas (-0,4 rad) : les ennemis viennent à CETTE hauteur, pas à l'horizon.
  const low = await start('front', -0.4);
  const g = await survey(low, [1, 3, 6]);
  check(g.maxYaw <= 0.56 && g.minPitch >= -0.36 && g.maxPitch <= 0.34, 'téléphone incliné : les ennemis suivent la hauteur du téléphone ' + JSON.stringify(g));
  const lift = await state(low, () => window.__lumen.mode.zone.pitch);
  check(Math.abs(lift + 0.4) < 0.03, `la zone s'est calée sur l'inclinaison du téléphone (${lift.toFixed(2)} rad)`);
  // réglage changé en pleine partie (Pause › Réglages) : pris en compte tout de suite, et gardé
  await low.click('#btn-pause'); await low.click('#btn-pause-settings');
  await low.click('#st-zone [data-v=around]');
  check(await state(low, () => window.__lumen.mode.front === false && window.__lumen.settings.zone === 'around'), 'Réglages : passage à « tout autour » en cours de partie');
  check((await low.textContent('#st-zone-desc')).length > 20, 'Réglages : la zone choisie est expliquée');
  await shot(low, 'zone-reglages');
  noErrors([low]); await closeAll([low]);

  // 4. Tout autour (comportement d'origine) : dès les vagues hautes, il y a du monde derrière le joueur.
  const q = await start('around');
  const a = await survey(q, WAVES);
  check(a.behind > 0 && a.maxYaw > 2, `tout autour : des ennemis arrivent dans le dos (max ${(a.maxYaw * 57.3).toFixed(0)}°)`);
  noErrors([q]); await closeAll([q]);
});

// Retour d'un joueur : « quand tu vises bien la tête ça change rien ». La tête doit éliminer d'un coup, et la zone
// de tête doit être celle du modèle 3D que l'on voit : on la compare à la vraie position de la tête dans la scène.
await test('point faible : la tête de la créature et l’œil du drone éliminent d’un coup, pas le corps ni les pieds', async () => {
  const p = await page(IPHONE);
  await p.click('#btn-solo'); await waitScreen(p, 'game');
  await p.waitForFunction(() => window.__lumen.mode?.state === 'fight', null, { timeout: 8000 });
  check(await state(p, () => window.__lumen.stage.gfx?.ok === true), 'rendu 3D actif dans le navigateur de test');
  // on fige la partie : plus de vagues, plus de déplacements, un seul ennemi à la fois, placé à la main
  await p.evaluate(() => { const m = window.__lumen.mode; m.queue = []; m.enemies = []; m.behave = () => {}; m.state = 'essai'; });
  const put = (type, dist, pitch, lunge = 0) => p.evaluate(async ([type, dist, pitch, lunge]) => {
    const m = window.__lumen.mode; m.enemies = []; m.combo = 0; m.comboT = 0; m.hp = m.maxHp;
    m.spawn(type); const e = m.enemies[m.enemies.length - 1];
    Object.assign(e, { dist, yaw: 0, baseYaw: 0, pitch, basePitch: pitch, lunge, charge: 0, cool: 99 });
    await new Promise((ok) => setTimeout(ok, 700));   // le temps qu'il finisse d'apparaître
    return { hp: e.hp, score: e.score };
  }, [type, dist, pitch, lunge]);
  // Où est VRAIMENT la tête du modèle 3D à l'écran (lue dans la scène three.js), et où le jeu place-t-il la zone ?
  const head = () => p.evaluate(() => {
    const L = window.__lumen, m = L.mode, st = L.stage, e = m.enemies[0], g = st.gfx.enemies.get(e);
    g.g.updateMatrixWorld(true);
    let h = null;
    g.inner.traverse((o) => { if (!h && o.isGroup && Math.abs(o.position.y - 0.72) < 1e-6 && Math.abs(o.position.z - 0.2) < 1e-6) h = o; });
    const v = h.localToWorld(h.position.clone().set(0, 0.07, 0));
    const seen = st.project([v.x, v.y, v.z]), zone = m.weakSpot(e);
    return { seen: { x: seen.x, y: seen.y }, zone, rs: e.rs, cx: e.p.x, cy: e.p.y };
  });
  // Amène le viseur sur un point de l'écran donné par « pick(e, zone) » (quelques corrections successives), puis tire une fois.
  const shootAt = async (pick) => {
    for (let i = 0; i < 6; i++) {
      await p.evaluate(async (src) => {
        const o = await import('/js/orient.js'); const L = window.__lumen, m = L.mode, st = L.stage, e = m.enemies[0];
        const t = (0, eval)('(' + src + ')')(e, m.weakSpot(e));
        o.dragView(Math.atan((t.x - st.reticle.x) / st.focal), -Math.atan((t.y - st.reticle.y) / st.focal));
        await new Promise((ok) => requestAnimationFrame(() => requestAnimationFrame(ok)));
      }, pick.toString());
    }
    return p.evaluate((src) => {
      const L = window.__lumen, m = L.mode, st = L.stage, e = m.enemies[0];
      const t = (0, eval)('(' + src + ')')(e, m.weakSpot(e));
      const off = Math.hypot(t.x - st.reticle.x, t.y - st.reticle.y), weak = m.onWeakSpot(e, m.gun.w.spread * st.longSide);
      const before = { hp: e.hp, score: m.score, kills: m.kills, crits: m.crits };
      m.fire(m.gun.w);
      return { off, weak, dead: !!e.dead, lost: before.hp - Math.max(0, e.hp), gain: m.score - before.score, kills: m.kills - before.kills, crits: m.crits - before.crits, mark: st.hitmarkKind };
    }, pick.toString());
  };

  // 1. La zone de tête colle à la tête visible, de loin, de près, et quand la créature se jette en avant.
  for (const [dist, pitch, lunge, label] of [[9, -0.12, 0, 'loin'], [4, -0.2, 0, 'à 4 m'], [1.6, -0.3, 1, 'au contact, en pleine attaque']]) {
    await put('crawler', dist, pitch, lunge);
    const h = await head();
    const gap = Math.hypot(h.seen.x - h.zone.x, h.seen.y - h.zone.y);
    check(gap <= h.zone.r * 0.35, `${label} : la zone de tête est centrée sur la tête visible (écart ${gap.toFixed(1)} px pour un rayon de ${h.zone.r.toFixed(1)} px)`);
    check(h.zone.y < h.cy - h.rs * 0.35, `${label} : la tête est bien au-dessus du torse`);
  }

  // 2. Créature (45 PV) avec le blaster de départ (12 dégâts) : tête = éliminée d'un coup, +50 % de score.
  const c = await put('crawler', 5, -0.15);
  let r = await shootAt((e, z) => ({ x: z.x, y: z.y }));
  check(r.off < 3 && r.weak, 'viseur posé sur la tête ' + JSON.stringify(r));
  check(r.dead && r.kills === 1 && r.crits === 1 && r.mark === 'headkill', 'tir à la tête : éliminée d’un seul coup ' + JSON.stringify(r));
  check(r.gain === Math.round(c.score * 1.5), `tir à la tête : score majoré de 50 % (${r.gain} pour ${c.score})`);
  await shot(p, 'tete-elimination');
  // torse, puis pieds : dégâts normaux, elle reste debout
  await put('crawler', 5, -0.15);
  r = await shootAt((e) => ({ x: e.p.x, y: e.p.y }));
  check(!r.weak && !r.dead && r.lost === 12 && r.crits === 0 && r.mark === 'hit', 'tir au torse : dégâts normaux, pas d’élimination ' + JSON.stringify(r));
  r = await shootAt((e) => ({ x: e.p.x, y: e.p.y + e.rs * 0.8 }));
  check(!r.weak && !r.dead && r.lost === 12, 'tir aux pieds : dégâts normaux ' + JSON.stringify(r));
  // juste au-dessus de l'épaule, à côté de la tête : ce n'est pas la tête
  r = await shootAt((e, z) => ({ x: z.x + z.r + 0.02 * window.__lumen.stage.longSide, y: z.y }));
  check(!r.weak && r.crits === 0, 'à côté de la tête : pas de tir à la tête ' + JSON.stringify(r));

  // 3. Drone (30 PV) : l'œil élimine d'un coup, la coque non.
  await put('drone', 6, 0.1);
  r = await shootAt((e) => ({ x: e.p.x + e.rs * 0.7, y: e.p.y }));
  check(!r.weak && !r.dead && r.lost === 12, 'drone touché sur la coque : dégâts normaux ' + JSON.stringify(r));
  r = await shootAt((e) => ({ x: e.p.x, y: e.p.y }));
  check(r.weak && r.dead && r.mark === 'headkill', 'drone touché dans l’œil : éliminé d’un coup ' + JSON.stringify(r));

  // 4. Boss : l'œil fait plus mal (×1,5 avec ce blaster) mais ne l'élimine pas.
  await put('boss', 8.5, 0.2);
  r = await shootAt((e) => ({ x: e.p.x, y: e.p.y }));
  check(r.weak && !r.dead && r.lost === 18 && r.mark === 'head', 'boss : dégâts renforcés, pas d’élimination directe ' + JSON.stringify(r));
  noErrors([p]); await closeAll([p]);
});

await test('Apple Watch : le radar part vers la montre pendant la partie, les coups aussi, et tout s’arrête au menu', async () => {
  const p = await page(IPHONE);
  await p.fill('#in-name', 'Nova');
  check(await state(p, () => document.getElementById('row-watch').hidden), 'sans montre, les réglages n’en parlent pas');
  // une montre jumelée, l'app ouverte au poignet : on écoute ce que le jeu lui envoie
  await p.evaluate(async () => {
    window.__sent = [];
    window.Capacitor = { nativePromise: (plugin, method, opts) => { window.__sent.push({ plugin, method, opts, at: performance.now() }); return Promise.resolve({}); } };
    const w = await import('/js/watch.js');
    Object.assign(w.watch, { supported: true, paired: true, installed: true, reachable: true }); w.watch.onChange(w.watch);
  });
  check(await state(p, () => !document.getElementById('row-watch').hidden && document.getElementById('st-watch').textContent) === 'Radar actif au poignet', 'réglages : radar actif');
  await p.click('#btn-solo');
  await waitScreen(p, 'game');
  await p.waitForFunction(() => window.__lumen.mode?.enemies.length > 0 && window.__sent.some((m) => m.method === 'update' && JSON.parse(m.opts.p).b.length > 0), null, { timeout: 10000 });
  await sleep(1200);
  const seen = await state(p, () => {
    const m = window.__lumen.mode, ups = window.__sent.filter((x) => x.method === 'update');
    const last = JSON.parse(ups[ups.length - 1].opts.p), gaps = ups.slice(1).map((x, i) => x.at - ups[i].at);
    return { n: ups.length, minGap: Math.min(...gaps), last, enemies: m.enemies.filter((e) => ['drone', 'crawler', 'swarm', 'boss', 'bolt', 'orb'].includes(e.type)).length, hp: m.hp, wave: m.wave,
      all: window.__sent.every((x) => x.plugin === 'LumenWatch'), waves: window.__sent.filter((x) => x.method === 'event' && x.opts.name === 'wave').length };
  });
  check(seen.all && seen.n >= 4 && seen.minGap >= 190, 'cinq envois par seconde au plus ' + JSON.stringify({ n: seen.n, minGap: seen.minGap }));
  check(seen.last.s === 'game' && seen.last.m === 'solo' && seen.last.hp === 100 && seen.last.l === String(seen.wave) && seen.last.a === 1, 'paquet de partie ' + JSON.stringify(seen.last));
  check(seen.last.b.length > 0 && seen.last.b.length <= seen.enemies + 2 && seen.last.b.every((b) => b.length === 4 && Math.abs(b[0]) <= 180 && b[1] >= 0 && b[1] <= 100), 'points du radar ' + JSON.stringify(seen.last.b));
  check(seen.waves === 1, 'début de vague annoncé au poignet');
  // touché : un coup au poignet, et la vie suit
  await p.evaluate(() => { const m = window.__lumen.mode; m.shieldUntil = 0; m.hurt(30); });
  await p.waitForFunction(() => window.__sent.some((x) => x.method === 'event' && x.opts.name === 'hit') && window.__sent.filter((x) => x.method === 'update').some((x) => JSON.parse(x.opts.p).hp === 70), null, { timeout: 4000 });
  // montre baissée : plus rien ne part
  const before = await state(p, async () => { const w = await import('/js/watch.js'); w.watch.reachable = false; return window.__sent.length; });
  await sleep(700);
  check(await state(p, () => window.__sent.length) === before, 'montre au repos : aucun envoi');
  await p.evaluate(async () => { const w = await import('/js/watch.js'); w.watch.reachable = true; });
  // retour au menu : la montre repasse en attente
  await p.click('#btn-pause'); await p.click('#btn-quit'); await waitScreen(p, 'home');
  check(await state(p, () => window.__sent[window.__sent.length - 1].method) === 'idle', 'au menu, la montre repasse en attente');
  noErrors([p]); await closeAll([p]);
});

await test('palier gratuit : blasters verrouillés, aperçu, achat du Pass Arène, restauration', async () => {
  const p = await page(IPHONE, { free: true });
  await p.fill('#in-name', 'Nova');
  const tabs = () => p.evaluate(() => [...document.querySelectorAll('#home-weapons .wp-tab')].map((b) => ({ id: b.dataset.w, locked: b.classList.contains('locked'), tag: b.querySelector('.lk')?.textContent ?? '' })));
  const t0 = await tabs();
  check(t0.length === 8, '8 blasters au catalogue');
  check(t0.filter((x) => !x.locked).map((x) => x.id).join() === 'pulse,scatter', 'gratuits : Pulse et Gerbe (' + t0.filter((x) => !x.locked).map((x) => x.id) + ')');
  check(t0.find((x) => x.id === 'needle').tag === 'Rang 3' && t0.find((x) => x.id === 'nova').tag === 'Pass', 'étiquettes de verrou');
  // un blaster verrouillé se regarde, mais ne devient pas le blaster choisi
  await p.click('[data-w=nova]');
  const pv = await state(p, () => ({ w: window.__lumen.settings.weapon, name: document.getElementById('wp-name').textContent, lock: !document.getElementById('wp-lock').hidden, lockText: document.getElementById('wp-lock').textContent }));
  check(pv.w === 'pulse' && pv.name === 'Nova' && pv.lock, 'aperçu de Nova sans le sélectionner ' + JSON.stringify(pv));
  await shot(p, 'pass-preview');
  await p.click('[data-w=needle]');
  check(/rang 3/i.test(await p.textContent('#wp-lock')), 'Aiguille : rang demandé affiché');
  await p.click('#wp-lock'); await sleep(200);
  check(!(await p.isHidden('#sheet-career')), 'le verrou de rang ouvre la carrière');
  await shot(p, 'career-sheet');
  await p.click('#sheet-career [data-close]');
  // le solo part avec un blaster gratuit, même si un blaster verrouillé est à l'écran
  await p.click('[data-w=nova]'); await p.click('#btn-solo'); await waitScreen(p, 'game');
  await p.waitForFunction(() => window.__lumen.mode?.gun);
  check(await state(p, () => window.__lumen.mode.gun.w.id) === 'pulse', 'solo gratuit joué au Pulse');
  await p.click('#btn-pause'); await p.click('#btn-quit'); await waitScreen(p, 'home');
  // achat
  await p.click('[data-w=nova]'); await p.click('#wp-lock'); await sleep(200);
  const sheet = await state(p, () => ({ open: !document.getElementById('sheet-pass').hidden, buy: document.getElementById('btn-pass-buy').textContent, guns: document.querySelectorAll('#pass-guns figure').length, restore: !document.getElementById('btn-pass-restore').hidden }));
  check(sheet.open && /4,99/.test(sheet.buy) && sheet.guns === 5 && sheet.restore, 'feuille du Pass : prix, 5 blasters, restauration ' + JSON.stringify(sheet));
  await shot(p, 'pass-sheet');
  await p.click('#btn-pass-restore'); await sleep(200);
  check(/Aucun achat/.test(await p.textContent('#pass-msg')), 'restauration sans achat : message clair');
  await p.click('#btn-pass-buy');
  await p.waitForFunction(() => window.__lumen.pass.owned);
  const after = await state(p, () => ({ msg: document.getElementById('pass-msg').textContent, buyHidden: document.getElementById('btn-pass-buy').hidden, w: window.__lumen.settings.weapon, token: window.__lumen.settings.passToken }));
  check(/actif/.test(after.msg) && after.buyHidden && after.w === 'nova' && after.token === 'dev', 'achat : Pass actif, Nova sélectionné ' + JSON.stringify(after));
  await p.click('#sheet-pass [data-close]');
  check((await tabs()).every((x) => !x.locked), 'tous les blasters débloqués, Aiguille comprise');
  // le Pass survit à un rechargement (jeton gardé sur l'appareil) et à « Réinitialiser »
  await p.click('#btn-settings'); await p.click('#st-reset'); await p.click('#sheet-settings [data-close]');
  await p.reload(); await p.waitForFunction(() => window.__lumen?.pass);
  check(await state(p, () => window.__lumen.pass.owned), 'Pass conservé après rechargement et réinitialisation des réglages');
  noErrors([p]); await closeAll([p]);
});

await test('palier gratuit en ligne : duel à 2, 3e joueur refusé, l’hôte achète et tout s’ouvre pour ses invités', async () => {
  const mk = async (name) => { const p = await page(IPHONE, { free: true }); await p.fill('#in-name', name); return p; };
  const a = await mk('Alice'); await a.click('#btn-create'); await waitScreen(a, 'lobby');
  const code = await state(a, () => window.__lumen.net.room.code);
  const lob = await state(a, () => ({ pass: window.__lumen.net.room.pass, note: document.getElementById('lobby-pass-text').textContent, btn: !document.getElementById('btn-lobby-pass').hidden,
    locked: [...document.querySelectorAll('#set-mode button.locked')].map((b) => b.dataset.v).join(), guns: [...document.querySelectorAll('#weapon-list .weapon.locked')].length }));
  check(lob.pass === false && /duel à 2/.test(lob.note) && lob.btn && lob.locked === 'teams,coop' && lob.guns === 6, 'salon gratuit ' + JSON.stringify(lob));
  await shot(a, 'lobby-free');
  await a.click('#set-mode [data-v=teams]'); await sleep(200);
  check(!(await a.isHidden('#sheet-pass')) && await state(a, () => window.__lumen.net.room.settings.mode) === 'ffa', 'mode Équipes : la feuille du Pass s’ouvre, le mode ne change pas');
  await a.click('#sheet-pass [data-close]');
  const b = await mk('Bob'); await b.fill('#in-code', code); await b.click('#join-form button[type=submit]'); await waitScreen(b, 'lobby');
  // un 3e joueur : refusé, avec la raison ; l'hôte est prévenu
  const c = await mk('Chloe'); await c.fill('#in-code', code); await c.click('#join-form button[type=submit]');
  await c.waitForFunction(() => !document.getElementById('home-error').hidden);
  check(/limitée à 2 joueurs/.test(await c.textContent('#home-error')), '3e joueur : message « limitée à 2 joueurs »');
  await a.waitForFunction(() => /Chloe/.test(document.getElementById('app-toast').textContent));
  check(/12 joueurs/.test(await a.textContent('#app-toast')), 'hôte prévenu que Chloe veut entrer');
  // Bob (invité, sans Pass) ne peut pas prendre un blaster du Pass
  await b.click('#weapon-list [data-w=lance]'); await sleep(200);
  check(!(await b.isHidden('#sheet-pass')) && await state(b, () => window.__lumen.net.room.players.find((p) => p.name === 'Bob').weapon) !== 'lance', 'invité : Lance verrouillée');
  await b.click('#sheet-pass [data-close]');
  // l'hôte achète : la partie s'ouvre pour tout le monde
  await a.click('#btn-lobby-pass'); await a.click('#btn-pass-buy');
  await a.waitForFunction(() => window.__lumen.net.room.pass === true);
  await a.click('#sheet-pass [data-close]');
  await b.waitForFunction(() => window.__lumen.net.room.pass === true);
  const open = await state(b, () => ({ note: document.getElementById('lobby-pass-text').textContent, guns: document.querySelectorAll('#weapon-list .weapon.locked').length, mine: window.__lumen.pass.owned }));
  check(/L’hôte a le Pass/.test(open.note) && open.guns === 0 && !open.mine, 'invité : tout est débloqué sans payer ' + JSON.stringify(open));
  await b.click('#weapon-list [data-w=lance]');
  await b.waitForFunction(() => window.__lumen.net.room.players.find((p) => p.name === 'Bob').weapon === 'lance');
  check(await state(b, () => window.__lumen.settings.weapon) !== 'lance', 'le prêt de l’hôte ne devient pas le blaster par défaut de l’invité');
  await c.click('#join-form button[type=submit]'); await waitScreen(c, 'lobby');
  await a.click('#set-mode [data-v=teams]');
  await a.waitForFunction(() => window.__lumen.net.room.settings.mode === 'teams');
  check(await state(a, () => window.__lumen.net.room.players.length) === 3, '3 joueurs dans la partie après l’achat');
  await shot(a, 'lobby-pass');
  noErrors([a, b, c]); await closeAll([a, b, c]);
});

await test('carrière : contrat du jour, rang 3 qui débloque l’Aiguille, série de jours', async () => {
  // joueur à 380 XP (rang 2), qui a joué hier : la prochaine partie le fait passer rang 3
  const seed = () => {
    window.__LUMEN_DAY = window.__LUMEN_DAY || '2026-12-21';
    if (!localStorage.getItem('lumen.career.v1')) localStorage.setItem('lumen.career.v1', JSON.stringify({ xp: 380, games: 3, streak: 1, lastDay: '2026-12-20', rec: { score: 900, wave: 3, chain: 4, kills: 60, walked: 0, wins: 0 } }));
  };
  const p = await page(IPHONE, { free: true, init: seed });
  await p.fill('#in-name', 'Nova');
  const home = await state(p, () => ({ rank: document.getElementById('cs-rank').textContent, xp: document.getElementById('cs-xp').textContent, goals: document.querySelectorAll('#contract-goals li').length,
    pips: document.querySelectorAll('#cs-pips i').length, needle: document.querySelector('[data-w=needle]').classList.contains('locked'), lock: null }));
  check(home.rank === 'Recrue II' && home.xp === '230 / 250 XP' && home.goals === 3 && home.pips === 3 && home.needle, 'accueil : rang, barre, contrat à 3 objectifs ' + JSON.stringify(home));
  await p.click('[data-w=needle]');
  check(/encore 20 XP/.test(await p.textContent('#wp-lock')), 'Aiguille : « encore 20 XP »');
  await shot(p, 'career-home');
  await p.click('[data-w=pulse]');
  await p.click('#btn-solo'); await waitScreen(p, 'game');
  await p.waitForFunction(() => window.__lumen.mode?.enemies.length > 0, null, { timeout: 8000 });
  const box = await p.locator('#btn-fire').boundingBox();
  await p.mouse.move(box.x + box.width / 2, box.y + box.height / 2); await p.mouse.down();
  let kills = 0, combo = '';
  for (let i = 0; i < 160 && kills < 5; i++) {
    await aimAtEnemy(p); await sleep(60); kills = await state(p, () => window.__lumen.mode.kills);
    const c = await state(p, () => (document.getElementById('hud-sub').classList.contains('combo') ? document.getElementById('hud-sub').textContent : ''));
    if (c) combo = c;
  }
  await p.mouse.up();
  check(/^×\d · \d+$/.test(combo), `série affichée en jeu (${combo})`);
  await p.evaluate(() => { window.__lumen.mode.hp = 5; window.__lumen.mode.shieldUntil = 0; });
  await waitScreen(p, 'results', 60000); await sleep(1200);
  const res = await state(p, () => ({ rank: window.__lumen.career.rank.rank, streak: window.__lumen.career.streak, title: document.getElementById('rc-rank').textContent,
    ups: [...document.querySelectorAll('#rc-lines li.up')].map((x) => x.textContent), streakLine: [...document.querySelectorAll('#rc-lines li.p-streak')].map((x) => x.textContent).join(),
    next: document.getElementById('rc-next').textContent, fill: document.getElementById('rc-fill').style.width }));
  check(res.rank === 3 && res.title === 'Recrue III', 'rang 3 atteint ' + JSON.stringify(res));
  check(res.ups.some((x) => /Nouveau rang : Recrue III/.test(x)) && res.ups.some((x) => /Nouveau blaster : Aiguille/.test(x)), 'annonce du rang et du blaster ' + JSON.stringify(res.ups));
  check(res.streak === 2 && /Série de 2 jours/.test(res.streakLine), 'série de 2 jours et son bonus ' + res.streakLine);
  check(/avant Éclaireur I$/.test(res.next), 'prochain palier annoncé : ' + res.next);
  await shot(p, 'career-results');
  await p.click('#btn-to-home'); await waitScreen(p, 'home');
  check(!(await state(p, () => document.querySelector('[data-w=needle]').classList.contains('locked'))), 'Aiguille débloquée sans Pass');
  await p.click('[data-w=needle]');
  check(await state(p, () => window.__lumen.settings.weapon) === 'needle', 'Aiguille sélectionnable');
  check(await state(p, () => document.querySelector('[data-w=lance]').classList.contains('locked')), 'les blasters du Pass restent verrouillés');
  // deux jours plus tard (un jour sauté) : la série tient encore
  await p.evaluate(() => { window.__LUMEN_DAY = '2026-12-23'; });
  check(await state(p, () => window.__lumen.career.streak) === 2, 'un jour sauté : la série est toujours là');
  check(await state(p, () => window.__lumen.career.contract().day) === '2026-12-23', 'nouveau contrat du jour');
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

// Module natif « LumenAR » simulé : mêmes messages que le plugin iOS (voir public/js/ar.js).
// Le test déplace la « caméra » en modifiant window.__ar.pose ; la pose est émise à 60 images/s.
const AR_MOCK = () => {
  window.LUMEN_APP = true;
  const ls = { pose: [], state: [] };
  const ar = window.__ar = { calls: [], pose: { t: [0, 0, 0], r: [1, 0, 0, 0, 1, 0, 0, 0, -1], f: 700, w: 390, h: 844, ok: true, light: 900 }, timer: 0 };
  window.Capacitor = {
    nativePromise: async (plugin, method, opts) => {
      if (plugin !== 'LumenAR') return {};
      ar.calls.push([method, opts]);
      if (method === 'supported') return { supported: !window.__arNone };
      if (method === 'start') {
        if (window.__arFail) return { started: false };
        if (!window.__arMute) ar.timer = setInterval(() => { const p = ar.pose; for (const fn of ls.pose) fn({ ...p, t: p.t.slice(), r: p.r.slice() }); }, 16);
        return { started: true };
      }
      if (method === 'stop') clearInterval(ar.timer);
      return {};
    },
    Plugins: { LumenAR: { addListener: async (evt, fn) => { ls[evt].push(fn); return { remove() { ls[evt] = ls[evt].filter((x) => x !== fn); } }; } } },
  };
};

await test('suivi de la marche (ARKit simulé) : avancer rapproche, pas de côté décale, repli sans ARKit', async () => {
  const p = await page(IPHONE, { init: AR_MOCK });
  await p.fill('#in-name', 'Nova');
  await p.click('#btn-solo'); await waitScreen(p, 'game');
  await p.waitForFunction(() => window.__lumen.mode?.enemies.some((e) => e.type === 'drone' && e.age > 0.4), null, { timeout: 12000 });
  const on = await p.evaluate(async () => {
    const { orient } = await import('/js/orient.js'); const st = window.__lumen.stage, r = st.el.getBoundingClientRect();
    const start = window.__ar.calls.find((c) => c[0] === 'start')[1];
    return { cls: document.documentElement.classList.contains('ar-native'), walk: orient.walk, focal: st.focal, camHidden: document.getElementById('cam').hidden,
      rect: Math.abs(start.width - r.width) < 1 && Math.abs(start.height - r.height) < 1, bg: getComputedStyle(st.el).backgroundColor, webCam: !!document.getElementById('cam').srcObject };
  });
  check(on.cls && on.walk, 'mode suivi de la marche actif');
  check(Math.abs(on.focal - 700) < 1, `focale donnée par l'appareil (${on.focal})`);
  check(on.rect, 'zone de la caméra native = zone de la scène');
  check(on.camHidden && !on.webCam, 'caméra de la page libérée pour ARKit');
  check(/rgba\(0, 0, 0, 0\)|transparent/.test(on.bg), `scène transparente au-dessus de la caméra native (${on.bg})`);

  // se déplace de « metres » dans la direction (gx, gy) du repère du jeu, en petits pas comme une vraie marche
  const walk = (gx, gy, metres) => p.evaluate(async ([gx, gy, metres]) => {
    const steps = Math.round(metres / 0.02), t = window.__ar.pose.t;
    for (let i = 0; i < steps; i++) { t[0] += gx * 0.02; t[2] -= gy * 0.02; await new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r))); }
    await new Promise((r) => setTimeout(r, 120));
  }, [gx, gy, metres]);
  const drone = () => p.evaluate(async () => {
    const { dirFrom } = await import('/js/orient.js');
    const m = window.__lumen.mode, e = m.enemies.find((x) => x.type === 'drone'), d = dirFrom(e.baseYaw, e.basePitch);
    return { dist: e.dist, yaw: e.baseYaw, rs: e.rs, dir: d, walked: m.walked, n: m.enemies.length };
  });

  const d0 = await drone();
  const h = Math.hypot(d0.dir[0], d0.dir[1]), ux = d0.dir[0] / h, uy = d0.dir[1] / h;
  await walk(ux, uy, 1.5);
  const d1 = await drone();
  check(d0.dist - d1.dist > 1.2 && d0.dist - d1.dist < 1.55, `1,5 m vers le drone : distance ${d0.dist.toFixed(2)} -> ${d1.dist.toFixed(2)} m`);
  check(d1.rs > d0.rs * 1.1, `le drone grossit à l'écran (${d0.rs.toFixed(0)} -> ${d1.rs.toFixed(0)} px)`);
  check(Math.abs(d1.walked - 1.5) < 0.12, `distance parcourue comptée (${d1.walked.toFixed(2)} m)`);

  // pas de côté d'un mètre vers la droite du drone : il doit glisser vers la gauche (cap qui diminue)
  await walk(uy, -ux, 1);
  const d2 = await drone();
  const turn = d2.yaw - d1.yaw, expected = -Math.atan2(1, d1.dist * h);
  check(Math.abs(turn - expected) < 0.06, `pas de côté : cap décalé de ${turn.toFixed(3)} rad (attendu ${expected.toFixed(3)})`);

  // suivi perdu puis téléportation (recalage d'ARKit) : les ennemis ne doivent pas sauter
  await p.evaluate(() => { window.__ar.pose.ok = false; }); await sleep(150);
  await p.evaluate(() => { window.__ar.pose.t[0] += 3; }); await sleep(150);
  await p.evaluate(() => { window.__ar.pose.ok = true; }); await sleep(250);
  const d3 = await drone();
  check(Math.abs(d3.dist - d2.dist) < 0.05 && Math.abs(d3.yaw - d2.yaw) < 0.02, `saut de position ignoré (${d2.dist.toFixed(2)} -> ${d3.dist.toFixed(2)} m)`);
  // esquive : un tir ennemi part, le joueur fait un pas de côté de 80 cm -> le tir passe à côté ; sans bouger, il touche
  const boltTest = async (sidestep) => {
    await p.evaluate(() => { const m = window.__lumen.mode; m.shieldUntil = 0; m.hp = m.maxHp; m.enemies = m.enemies.filter((e) => e.type !== 'bolt');
      m.enemies.push({ type: 'bolt', yaw: 0, pitch: 0, dist: 6, speed: 1.5, dmg: 7, r: 0.16, hp: 1, maxHp: 1, hpFrac: 1, seed: 0, age: 0, flash: 0, charge: 0, test: true }); });
    const before = await state(p, () => ({ hp: window.__lumen.mode.hp, dodges: window.__lumen.mode.dodges }));
    if (sidestep) await walk(1, 0, 0.8);
    await p.waitForFunction(() => !window.__lumen.mode.enemies.some((e) => e.test), null, { timeout: 12000 });
    const after = await state(p, () => ({ hp: window.__lumen.mode.hp, dodges: window.__lumen.mode.dodges }));
    return { lost: before.hp - after.hp, dodged: after.dodges - before.dodges };
  };
  const hitMe = await boltTest(false);
  check(hitMe.dodged === 0 && hitMe.lost >= 7, 'sans bouger : le tir touche ' + JSON.stringify(hitMe));
  const dodge = await boltTest(true);
  check(dodge.dodged === 1, 'pas de côté de 80 cm : tir esquivé ' + JSON.stringify(dodge));
  await shot(p, 'walk-ar');

  // fin de partie : la caméra native est rendue
  await p.click('#btn-pause'); await p.click('#btn-quit'); await waitScreen(p, 'home');
  const off = await p.evaluate(async () => { const { orient } = await import('/js/orient.js'); return { cls: document.documentElement.classList.contains('ar-native'), walk: orient.walk, stop: window.__ar.calls.some((c) => c[0] === 'stop') }; });
  check(!off.cls && !off.walk && off.stop, 'ARKit arrêté en quittant la partie');

  // replis : ARKit refuse de démarrer, puis ARKit muet -> le jeu repasse sur la caméra de la page, en rotation seule
  for (const flag of ['__arFail', '__arMute']) {
    await p.evaluate((f) => { window.__arFail = window.__arMute = false; window[f] = true; }, flag);
    await p.click('#btn-solo'); await waitScreen(p, 'game');
    await p.waitForFunction(() => window.__lumen.mode?.enemies.length > 0, null, { timeout: 15000 });
    const fb = await p.evaluate(async () => { const { orient } = await import('/js/orient.js'); return { cls: document.documentElement.classList.contains('ar-native'), walk: orient.walk, cam: !!document.getElementById('cam').srcObject }; });
    check(!fb.cls && !fb.walk && fb.cam, `repli ${flag} : caméra de la page, sans suivi de la marche ${JSON.stringify(fb)}`);
    await p.click('#btn-pause'); await p.click('#btn-quit'); await waitScreen(p, 'home');
  }
  noErrors([p]); await closeAll([p]);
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

// Pénombre : la même photo avec 5 % de sa lumière. Sans mode nuit le détecteur ne voit personne ;
// avec, la personne est retrouvée, verrouillée et touchée.
{
  const { darkenY4m } = await import('./darken.mjs');
  const dark = darkenY4m(path.join(HERE, 'assets/pose.y4m'), path.join(os.tmpdir(), 'lumen-pose-dark.y4m'), 0.05);
  browser = await chromium.launch({ args: ['--use-fake-ui-for-media-stream', '--use-fake-device-for-media-stream', `--use-file-for-fake-video-capture=${dark}`, '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  await test('pénombre : le mode nuit retrouve une personne que la détection normale ne voit plus', async () => {
    const probe = async (query) => {
      const p = await page(DUO_OPEN_L, { query });
      const r = await p.evaluate(async () => {
        const { startCamera } = await import('/js/camera.js'); const { createVision } = await import('/js/vision.js');
        const v = document.createElement('video'); document.body.append(v); await startCamera(v);
        const vis = await createVision({}); let n = 0;
        for (let i = 0; i < 4; i++) { n = Math.max(n, vis.detect(v).length); await new Promise((r) => setTimeout(r, 300)); }
        return { n, night: vis.night, luma: Math.round(vis.luma) };
      });
      await closeAll([p]); return r;
    };
    const off = await probe('?night=off');
    check(off.luma < 20 && off.n === 0, `témoin sans mode nuit : personne détectée = ${off.n} (luminosité ${off.luma}/255)`);
    const mk = async (name) => { const p = await page(DUO_OPEN_L, { query: '' }); await p.fill('#in-name', name); return p; };
    const a = await mk('Alice'); await a.click('#btn-create'); await waitScreen(a, 'lobby');
    const code = await state(a, () => window.__lumen.net.room.code);
    const b = await mk('Bob'); await b.fill('#in-code', code); await b.click('#join-form button[type=submit]'); await waitScreen(b, 'lobby');
    await a.click('#btn-start'); await waitScreen(a, 'game');
    await a.waitForFunction(() => window.__lumen.mode?.persons?.length > 0, null, { timeout: 60000 });
    const info = await state(a, () => { const m = window.__lumen.mode, st = window.__lumen.stage, p = m.persons[0]; const c = st.toScreen((p.torso.x0 + p.torso.x1) / 2, (p.torso.y0 + p.torso.y1) / 2); return { c, night: m.vision.night, gamma: +m.vision.gamma.toFixed(2), filter: st.video.style.filter, legs: !!p.legs }; });
    check(info.night && info.gamma < 0.5, `mode nuit actif (gamma ${info.gamma})`);
    check(/brightness/.test(info.filter), `affichage éclairci (${info.filter})`);
    await a.evaluate((c) => { const st = window.__lumen.stage; window.__lumen.settings.aim = 'touch'; st.aimOff.x = c.x - st.w / 2; st.aimOff.y = c.y - st.h * window.__lumen.settings.reticleY; }, info.c);
    await a.waitForFunction(() => window.__lumen.mode.lock);
    await sleep(1200); await shot(a, 'night-mode');
    await a.keyboard.down('Space');
    await a.waitForFunction(() => window.__lumen.net.room.players.find((p) => p.name === 'Bob').hp < 100, null, { timeout: 15000 }).catch(() => {});
    await a.keyboard.up('Space'); await sleep(300);
    const hp = await state(a, () => window.__lumen.net.room.players.find((p) => p.name === 'Bob').hp);
    check(hp < 100, `Bob touché dans la pénombre (PV ${hp})`);
    console.log('   pénombre :', JSON.stringify({ temoin: off, nuit: info }));
    noErrors([a, b]); await closeAll([a, b]);
  });
  await browser.close();
}

const failed = results.filter((r) => r[1] !== 'ok');
console.log(`\n${results.length - failed.length}/${results.length} scénarios réussis`);
process.exit(failed.length ? 1 : 0);
