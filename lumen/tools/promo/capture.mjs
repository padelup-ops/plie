// Vidéo promo, étape 1 : les images du jeu. Le vrai jeu tourne dans un navigateur ; un joueur simulé vise et tire ;
// la pièce dessinée (tools/shots/room.html) remplace la caméra et suit le regard. Le temps du jeu est avancé à la
// main, image par image : la vidéo est fluide même si le rendu est lent.
//
//   node tools/promo/capture.mjs DOSSIER [langues] [clips]     (serveur lancé avec PASS_DEV_TOKEN=dev)
//
// Écrit DOSSIER/<langue>/<clip>/0001.jpg … et <clip>.json (ce qui se passe à chaque image : tirs, éliminations, score).
import { createRequire } from 'node:module';
import { mkdirSync, readFileSync, writeFileSync, rmSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const { chromium } = createRequire(import.meta.url)('playwright');
const HERE = path.dirname(fileURLToPath(import.meta.url));
const URL = process.env.URL || 'http://localhost:8791';
const OUT = process.argv[2];
const LANGS = (process.argv[3] || 'en,ja,zh').split(',');
const CLIPS = (process.argv[4] || 'solo,rush,wrist,home,lobby').split(',');
const LOCALE = { en: 'en-US', ja: 'ja-JP', zh: 'zh-CN', fr: 'fr-FR' };
const W = 430, H = 932, DPR = 2, FPS = 30;
const GL = ['--use-fake-ui-for-media-stream', '--use-fake-device-for-media-stream', '--use-gl=angle', '--use-angle=swiftshader', '--ignore-gpu-blocklist', '--enable-unsafe-swiftshader'];
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const pad = (n) => String(n).padStart(4, '0');

const seed = ({ weapon, name, xp, rush }) => {
  window.__LUMEN_DAY = '2026-12-21';
  localStorage.setItem('lumen.settings.v1', JSON.stringify({ safetySeen: true, zone: 'around', onboarded: true, name, weapon, music: false, sound: false }));
  localStorage.setItem('lumen.boot.v1', '2026-12-21');
  localStorage.setItem('lumen.career.v1', JSON.stringify({ xp, games: 14, streak: 3, lastDay: '2026-12-20', rec: { score: 2480, wave: 6, rush, chain: 9, kills: 212, walked: 38, wins: 5 } }));
  window.__LUMEN_PASS_DEV = 'dev'; window.__LUMEN_PASS_OWNED = true;
};

async function open(browser, lang, opts, clock = false) {
  const ctx = await browser.newContext({ viewport: { width: W, height: H }, deviceScaleFactor: DPR, locale: LOCALE[lang], hasTouch: true });
  const p = await ctx.newPage();
  p.on('pageerror', (e) => console.log('  [page]', lang, e.message));
  await p.route('**/__shots/room.html*', (route) => route.fulfill({ contentType: 'text/html; charset=utf-8', body: readFileSync(path.join(HERE, '../shots/room.html')) }));
  if (clock) await p.clock.install({ time: new Date('2026-12-21T18:00:00Z') });
  await p.addInitScript(seed, { weapon: 'pulse', name: 'Nova', xp: 1460, rush: 4350, ...opts });
  await p.goto(URL + '/?mock=1');
  await p.waitForFunction(() => window.__lumen && !document.getElementById('boot'), null, { timeout: 20000 });
  return p;
}
const waitScreen = (p, name) => p.waitForFunction((n) => window.__lumen.screen === n, name, { timeout: 20000 });

// Dans la page : la pièce derrière le jeu, et le joueur simulé.
const install = async ({ W, H, DPR }) => {
  const o = await import('/js/orient.js'), wrist = await import('/js/watch.js');
  const frame = document.createElement('iframe');
  frame.src = `/__shots/room.html?live=1&w=${W}&h=${H}&dpr=${DPR}`;
  Object.assign(frame.style, { position: 'absolute', inset: '0', width: '100%', height: '100%', border: '0' });
  const cam = document.getElementById('cam'); cam.style.visibility = 'hidden'; cam.after(frame);
  await new Promise((r) => { const t = setInterval(() => { if (frame.contentWindow?.__ready) { clearInterval(t); r(); } }, 50); });
  const REAL = ['drone', 'crawler', 'swarm', 'boss'];
  const wrap = (a) => Math.atan2(Math.sin(a), Math.cos(a));
  let T = 0, N = 0, target = null, last = { shots: 0, kills: 0, hits: 0, hp: 100 };
  window.__bot = {
    // un pas du joueur : il suit sa cible d'un mouvement souple, avec le léger tremblement d'une main, et tire quand il est dessus
    step(dt) {
      const m = window.__lumen.mode, st = window.__lumen.stage; if (!m || !st) return;
      T += dt;
      const v = o.viewAngles(), off = Math.atan2(st.h / 2 - st.reticle.y, st.focal);
      const live = m.enemies.filter((e) => REAL.includes(e.type) && !e.dead && e.age > 0.3);
      if (!target || target.dead || !live.includes(target)) {
        // la plus proche du regard, de préférence pas trop haut : on garde le décor à l'image
        const cost = (e) => Math.abs(wrap(e.yaw - v.yaw)) + 1.2 * Math.max(0, e.pitch - 0.2);
        target = live.sort((a, b) => cost(a) - cost(b))[0] || null;
      }
      let dx = (0 - v.yaw) * 0.6 * dt, dy = (0.04 - v.pitch) * 0.6 * dt, on = false;
      if (target) {
        const ty = wrap(target.yaw - v.yaw), tp = target.pitch - off - v.pitch;
        const k = 1 - Math.exp(-dt * 6.5), max = 2.4 * dt;
        dx = Math.max(-max, Math.min(max, ty * k)); dy = Math.max(-max, Math.min(max, tp * k));
        on = Math.hypot(ty, tp) < Math.max(0.03, (target.r / Math.max(1, target.dist)) * 0.8);
      }
      dx += (Math.sin(T * 5.1) * 0.05 + Math.sin(T * 2.3) * 0.08) * dt; dy += Math.cos(T * 4.3) * 0.05 * dt;
      o.dragView(dx, dy);
      if (m.alive) m.gun.trigger(on && N++ % 9 < 7);   // la détente est relâchée par moments : les blasters à rafales en ont besoin
    },
    // la pièce se cale sur le regard (seulement quand on filme) ; on note ce qui vient de se passer
    sync(draw) {
      const m = window.__lumen.mode, st = window.__lumen.stage, v = o.viewAngles();
      if (draw) frame.contentWindow.__look(v.yaw, v.pitch, 2 * Math.atan(st.h / 2 / st.focal) * 180 / Math.PI);
      const now = { shots: m.shots, kills: m.kills, hits: m.hits, hp: m.hp };
      const ev = { shot: now.shots > last.shots, kill: now.kills > last.kills, hit: now.hits > last.hits, hurt: now.hp < last.hp, score: m.score, weapon: m.gun.w.id };
      // ce que la montre recevrait à cet instant : le même paquet que dans l'app (public/js/watch.js)
      if (draw) ev.w = wrist.packet({ mode: m.timed ? 'rush' : 'solo', things: m.enemies, viewYaw: v.yaw, hp: m.hp, hpMax: m.maxHp, score: m.score, left: m.timed ? m.left : -1, label: m.timed ? '' : String(m.wave), alive: m.alive });
      last = now;
      return ev;
    },
  };
};

// Avance le temps du jeu d'une image, puis photographie.
async function film(p, dir, frames, each) {
  rmSync(dir, { recursive: true, force: true }); mkdirSync(dir, { recursive: true });
  const log = [];
  for (let i = 1; i <= frames; i++) {
    const ev = await each(i);
    if (ev) log.push(ev);
    await p.screenshot({ path: path.join(dir, pad(i) + '.jpg'), type: 'jpeg', quality: 92 });
  }
  return log;
}

async function game(browser, lang, dir, { weapon, button, seconds, warm, jump, wave, idle = 0 }) {
  const p = await open(browser, lang, { weapon }, true);
  await p.click(button); await waitScreen(p, 'game');
  await p.evaluate(install, { W, H, DPR });
  await p.waitForFunction(() => window.__lumen.mode?.enemies.length > 0, null, { timeout: 20000 });
  await p.clock.pauseAt(new Date((await p.evaluate(() => Date.now())) + 1500));   // marge : une machine chargée dépasse vite 100 ms
  const tick = async (draw = true) => { await p.evaluate((dt) => window.__bot.step(dt), 1 / FPS); await p.clock.runFor(1000 / FPS); return p.evaluate((d) => window.__bot.sync(d), draw); };
  for (let i = 0; i < warm * FPS; i++) await tick(false);   // on laisse l'action s'installer avant de filmer
  if (wave) {   // invasion : une vague plus fournie que la première
    await p.evaluate(([n, seed]) => window.__lumen.mode.startWave(n, seed), [wave, process.env.SEED ? Number(process.env.SEED) : undefined]);   // SEED=… : rejouer une vague précise
    // le joueur reste un instant sans bouger ni tirer : la vague a le temps de l'entourer
    for (let i = 0; i < idle * FPS; i++) await p.clock.runFor(1000 / FPS);
    for (let i = 0; i < (idle ? 0.6 : 2.2) * FPS; i++) await tick(false);
  }
  if (jump) {   // contre la montre : on saute aux dernières secondes, puis on laisse les ennemis arriver
    await p.evaluate((s) => { window.__lumen.mode.stateT = s; }, jump);
    for (let i = 0; i < 2 * FPS; i++) await tick(false);
  }
  const log = await film(p, dir, seconds * FPS, () => tick(true));
  writeFileSync(dir + '.json', JSON.stringify(log));
  await p.context().close();
}

const CLIP = {
  solo: (b, lang, dir) => game(b, lang, dir, { weapon: 'pulse', button: '#btn-solo', seconds: 6, warm: 1.2, wave: 4 }),
  rush: (b, lang, dir) => game(b, lang, dir, { weapon: 'arc', button: '#btn-rush', seconds: 5, warm: 3, jump: 73.5 }),
  // pour la scène Apple Watch : une vague fournie, des ennemis tout autour
  wrist: (b, lang, dir) => game(b, lang, dir, { weapon: 'needle', button: '#btn-solo', seconds: 5, warm: 1.2, wave: 12, idle: 5 }),
  // l'accueil : les huit blasters défilent
  async home(browser, lang, dir) {
    const p = await open(browser, lang, { weapon: 'pulse' }, true);
    await sleep(1200);
    await p.clock.pauseAt(new Date((await p.evaluate(() => Date.now())) + 1500));   // marge : une machine chargée dépasse vite 100 ms
    const order = ['scatter', 'needle', 'lance', 'arc', 'echo', 'vortex', 'nova'];
    await film(p, dir, 4 * FPS, async (i) => {
      if (i % 15 === 0 && order.length) await p.evaluate((w) => document.querySelector(`#home-weapons .wp-tab[data-w=${w}]`).click(), order.shift());
      await p.clock.runFor(1000 / FPS);
    });
    await p.context().close();
  },
  // le salon : onze invités rejoignent l'un après l'autre
  async lobby(browser, lang, dir) {
    rmSync(dir, { recursive: true, force: true }); mkdirSync(dir, { recursive: true });
    const p = await open(browser, lang, { weapon: 'pulse' });
    await p.click('#btn-create'); await waitScreen(p, 'lobby');
    const code = await p.evaluate(() => window.__lumen.net.room.code);
    await sleep(500); await p.screenshot({ path: path.join(dir, pad(1) + '.jpg'), type: 'jpeg', quality: 92 });
    const names = ['Alice', 'Bob', 'Chloé', 'Max', 'Yuki', 'Sam', 'Lina', 'Theo', 'Mia', 'Noah', 'Zoé'];
    const guests = [];
    for (const [i, name] of names.entries()) {
      const g = await open(browser, lang, { weapon: 'pulse', name, xp: 200 + i * 310 });
      await g.fill('#in-code', code); await g.click('#join-form button[type=submit]'); await waitScreen(g, 'lobby');
      if (i % 3 !== 2) await g.click('#btn-ready').catch(() => {});
      guests.push(g);
      await p.waitForFunction((n) => document.querySelectorAll('#lobby-players li').length === n, i + 2, { timeout: 10000 });
      await sleep(250); await p.screenshot({ path: path.join(dir, pad(i + 2) + '.jpg'), type: 'jpeg', quality: 92 });
    }
    writeFileSync(dir + '.json', JSON.stringify(['Nova', ...names]));
    for (const g of guests) await g.context().close();
    await p.context().close();
  },
};

const browser = await chromium.launch({ args: GL });
for (const lang of LANGS) for (const clip of CLIPS) {
  const t0 = Date.now();
  await CLIP[clip](browser, lang, path.join(OUT, lang, clip));
  console.log(`${lang} ${clip} : ${((Date.now() - t0) / 1000).toFixed(0)} s`);
}
await browser.close();
