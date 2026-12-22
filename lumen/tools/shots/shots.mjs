// Captures d'écran de la fiche App Store : le vrai jeu, piloté dans Chromium, devant une pièce dessinée (room.html)
// qui tient lieu d'image de caméra. Aucune photo, aucune personne.
//
//   node tools/shots/shots.mjs            (serveur du jeu lancé avec PASS_DEV_TOKEN=dev ; URL=… pour une autre adresse)
//   LANGS=fr,en DEVICES=iphone node tools/shots/shots.mjs
//
// Écrit store/shots/<langue>-<n>.jpg (iPhone 6,7", 1290 × 2796) et ipad-<langue>-<n>.jpg (iPad 13", 2048 × 2732).
import { createRequire } from 'node:module';
import { execFileSync } from 'node:child_process';
import { mkdirSync, existsSync, readFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const { chromium } = createRequire(import.meta.url)('playwright');
const HERE = path.dirname(fileURLToPath(import.meta.url));
const OUT = path.join(HERE, '../../store/shots');
const TMP = path.join(os.tmpdir(), 'lumen-shots'); mkdirSync(TMP, { recursive: true }); mkdirSync(OUT, { recursive: true });
const URL = process.env.URL || 'http://localhost:8791';
const LOCALE = { fr: 'fr-FR', en: 'en-US', es: 'es-ES', de: 'de-DE', ru: 'ru-RU', ar: 'ar-SA', ja: 'ja-JP', zh: 'zh-CN', ko: 'ko-KR' };
const LANGS = (process.env.LANGS || 'fr,en,es,de,ru,ar').split(',');
const DEVICES = { iphone: { width: 430, height: 932, dsf: 3, prefix: '' }, ipad: { width: 1024, height: 1366, dsf: 2, prefix: 'ipad-' } };
const WANTED = (process.env.DEVICES || 'iphone,ipad').split(',');
const RAW_ONLY = process.env.RAW === '1';
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const TEXTS = JSON.parse(readFileSync(path.join(HERE, 'titres.json'), 'utf8'));

const GL = ['--use-gl=angle', '--use-angle=swiftshader', '--ignore-gpu-blocklist', '--enable-unsafe-swiftshader'];

// 1. Le décor : la pièce dessinée, rendue une fois, adoucie comme une image de caméra, puis servie comme caméra.
async function room() {
  const png = path.join(TMP, 'room.png'), soft = path.join(TMP, 'room-soft.png'), y4m = path.join(TMP, 'room.y4m');
  if (existsSync(y4m)) return y4m;
  const b = await chromium.launch({ args: GL });
  const p = await b.newPage({ viewport: { width: 1080, height: 1920 }, deviceScaleFactor: 1 });
  // La page est servie à l'adresse du jeu, pour charger le même moteur 3D que lui.
  await p.route('**/__shots/room.html*', (route) => route.fulfill({ contentType: 'text/html; charset=utf-8', body: readFileSync(path.join(HERE, 'room.html')) }));
  p.on('pageerror', (e) => console.log('  [décor]', e.message));
  await p.goto(URL + '/__shots/room.html?w=1080&h=1920');
  await p.waitForFunction(() => window.__ready, null, { timeout: 90000 });
  await p.screenshot({ path: png }); await b.close();
  execFileSync('ffmpeg', ['-loglevel', 'error', '-y', '-i', png, '-vf', 'gblur=sigma=1.6,noise=alls=5:allf=t', soft]);
  execFileSync('ffmpeg', ['-loglevel', 'error', '-y', '-loop', '1', '-i', soft, '-frames:v', '3', '-r', '15', '-pix_fmt', 'yuv420p', y4m]);
  return y4m;
}

// Un joueur de démonstration : pseudo inventé, carrière entamée, contrat du jour en cours.
const seed = ({ weapon, xp, free, name = 'Nova' }) => {
  window.__LUMEN_DAY = '2026-12-21';
  localStorage.setItem('lumen.settings.v1', JSON.stringify({ safetySeen: true, zone: 'around', name, weapon }));
  // Un téléphone tenu debout donne une image de caméra debout : on prend l'image telle que la caméra la fournit.
  const gum = navigator.mediaDevices?.getUserMedia?.bind(navigator.mediaDevices);
  if (gum) navigator.mediaDevices.getUserMedia = () => gum({ video: true, audio: false });
  localStorage.setItem('lumen.boot.v1', '2026-12-21');
  localStorage.setItem('lumen.career.v1', JSON.stringify({ xp, games: 14, streak: 3, lastDay: '2026-12-20', rec: { score: 2480, wave: 6, chain: 9, kills: 212, walked: 38, wins: 5 } }));
  window.__LUMEN_PASS_DEV = 'dev'; if (!free) window.__LUMEN_PASS_OWNED = true;
};

async function open(browser, dev, lang, opts) {
  const ctx = await browser.newContext({ viewport: { width: dev.width, height: dev.height }, deviceScaleFactor: dev.dsf, locale: LOCALE[lang], hasTouch: true, permissions: ['camera'] });
  const p = await ctx.newPage();
  p.on('pageerror', (e) => console.log('  [pageerror]', lang, e.message));
  await p.addInitScript(seed, opts);
  if (lang === 'ar') await p.addInitScript(() => addEventListener('DOMContentLoaded', () => { const st = document.createElement('style'); st.textContent = ':root { --display: "Oswald", "Noto Sans Arabic", sans-serif !important; } body, button, input, select { font-family: "Noto Sans Arabic", system-ui, sans-serif; }'; document.head.append(st); }));
  await p.goto(URL + '/?mock=1');
  await p.waitForFunction(() => window.__lumen);
  await p.waitForFunction(() => !document.getElementById('boot'), null, { timeout: 15000 });
  await sleep(900);
  return p;
}
const waitScreen = (p, name, timeout = 20000) => p.waitForFunction((n) => window.__lumen.screen === n, name, { timeout });

// Place les drones dans le champ pour la photo (sinon ils tournent autour du joueur).
const pose = (p) => p.evaluate(async () => {
  const o = await import('/js/orient.js'); const m = window.__lumen.mode; m.hp = 100;
  const v = o.viewAngles(), k = Math.min(1, window.__lumen.stage.w / window.__lumen.stage.h * 1.6);
  for (const x of m.enemies) if (x.type === 'bolt' || x.type === 'orb') { x.dist = 60; x.basePitch = -1.2; }
  const list = m.enemies.filter((x) => x.type !== 'bolt' && x.type !== 'orb');
  const dr = list.filter((e) => e.type !== 'crawler'), cr = list.filter((e) => e.type === 'crawler');
  dr.forEach((e, i) => { const s = [[-0.17, 0.16, 4.4], [0.15, 0.27, 6.2], [0.02, 0.05, 5.2]][i] || [2.6 + i, 0.3, 9]; e.baseYaw += v.yaw + s[0] * k - e.yaw; e.basePitch += v.pitch + s[1] - e.pitch; e.dist = s[2]; e.cool = 9; e.charge = 0; });
  cr.forEach((e, i) => { e.baseYaw += v.yaw + (i ? 3 : 0.2 * k) - e.yaw; e.dist = 4.2; e.cool = 9; });
});

// 2. Le visuel : un titre dans la signalétique du jeu, et la capture entière dans un cadre.
const FONT = { ar: '"Noto Sans Arabic"', ja: '"Noto Sans JP"', zh: '"Noto Sans SC"', ko: '"Noto Sans KR"' };
async function compose(browser, dev, lang, name, raw, out) {
  const [kicker, l1, l2] = TEXTS[lang][name];
  const pad = dev === DEVICES.ipad;
  const W = dev.width, H = dev.height;
  const head = pad ? 336 : 232, foot = pad ? 44 : 26;
  const sh = H - head - foot, sw = Math.round(sh * W / H);
  const own = FONT[lang];
  const html = `<!doctype html><html lang="${lang}" dir="${lang === 'ar' ? 'rtl' : 'ltr'}"><meta charset="utf-8"><style>
    @font-face { font-family: "Oswald"; src: url(${URL}/vendor/fonts/oswald-latin-wght-normal.woff2) format("woff2"); font-weight: 200 700; unicode-range: U+0000-00FF,U+0131,U+0152-0153,U+02BB-02BC,U+02C6,U+02DA,U+02DC,U+2000-206F,U+20AC,U+2122,U+2212,U+2215,U+FEFF,U+FFFD; }
    @font-face { font-family: "Oswald"; src: url(${URL}/vendor/fonts/oswald-latin-ext-wght-normal.woff2) format("woff2"); font-weight: 200 700; unicode-range: U+0100-02BA,U+1E00-1E9F; }
    @font-face { font-family: "Oswald"; src: url(${URL}/vendor/fonts/oswald-cyrillic-wght-normal.woff2) format("woff2"); font-weight: 200 700; unicode-range: U+0301,U+0400-045F,U+0490-0491,U+04B0-04B1,U+2116; }
    * { box-sizing: border-box; margin: 0; }
    html, body { width: ${W}px; height: ${H}px; background: #0b0d12; overflow: hidden; }
    body { position: relative; color: #eef1f6; font-family: ${own ? own + ', ' : ''}"Oswald", sans-serif;
      background: radial-gradient(120% 60% at 50% 0%, #1a1f2b 0%, #0b0d12 62%); }
    .grid { position: absolute; inset: 0; background-image: linear-gradient(#ffffff09 1px, transparent 1px), linear-gradient(90deg, #ffffff09 1px, transparent 1px); background-size: ${pad ? 64 : 43}px ${pad ? 64 : 43}px; mask-image: linear-gradient(#000, transparent 46%); }
    .head { position: absolute; inset: 0 0 auto 0; height: ${head}px; padding: ${pad ? 70 : 58}px ${pad ? 72 : 30}px 0; text-align: center; }
    .kick { display: inline-block; font: 600 ${pad ? 19 : 11}px/1 ${own || 'ui-monospace, "DejaVu Sans Mono", monospace'}; letter-spacing: ${own ? '.04em' : '.2em'}; text-transform: uppercase; color: #ffd23f; padding: ${pad ? 9 : 6}px ${pad ? 16 : 10}px; border: 1.5px solid #ffd23f66; }
    h1 { white-space: nowrap; overflow: hidden; padding: 0 .16em; margin-top: ${pad ? 26 : 17}px; font-weight: 700; font-style: ${own ? 'normal' : 'italic'}; font-size: ${own ? (pad ? 64 : 35) : (pad ? 78 : 45)}px; line-height: ${own ? 1.22 : 1.04}; letter-spacing: ${own ? 0 : '.005em'}; text-transform: uppercase; }
    h1 b { display: block; font-weight: inherit; color: #ffd23f; }
    .frame { position: absolute; left: ${(W - sw) / 2}px; top: ${head}px; width: ${sw}px; height: ${sh}px; border-radius: ${pad ? 34 : 38}px; padding: ${pad ? 9 : 7}px; background: #05060a; box-shadow: 0 0 0 1.5px #3a4252, 0 30px 80px #000c, 0 0 ${pad ? 160 : 90}px #ffd23f14; }
    .frame img { display: block; width: 100%; height: 100%; object-fit: cover; border-radius: ${pad ? 26 : 32}px; }
    .mark { position: absolute; width: ${pad ? 34 : 20}px; height: ${pad ? 34 : 20}px; border: 2.5px solid #ffd23f; }
    .tl { left: ${pad ? 40 : 18}px; top: ${pad ? 40 : 18}px; border-right: 0; border-bottom: 0; } .tr { right: ${pad ? 40 : 18}px; top: ${pad ? 40 : 18}px; border-left: 0; border-bottom: 0; }
  </style><body><div class="grid"></div><i class="mark tl"></i><i class="mark tr"></i>
  <div class="head"><span class="kick">${kicker}</span><h1>${l1}<b>${l2}</b></h1></div>
  <div class="frame"><img src="data:image/png;base64,${readFileSync(raw).toString('base64')}"></div></body></html>`;
  const ctx = await browser.newContext({ viewport: { width: W, height: H }, deviceScaleFactor: dev.dsf });
  const p = await ctx.newPage();
  // Servie à l'adresse du jeu : ses polices ne se chargent pas depuis une autre origine.
  await p.route('**/__shots/visuel.html', (route) => route.fulfill({ contentType: 'text/html; charset=utf-8', body: html }));
  await p.goto(URL + '/__shots/visuel.html');
  await p.evaluate(() => document.fonts.ready); await sleep(250);
  // Deux lignes, jamais coupées : le titre rétrécit jusqu'à tenir dans la largeur.
  await p.evaluate(() => { const h = document.querySelector('h1'); let size = parseFloat(getComputedStyle(h).fontSize);
    while (h.scrollWidth > h.clientWidth && size > 14) { size -= 1; h.style.fontSize = size + 'px'; } });
  const loaded = await p.evaluate(() => [...document.fonts].filter((f) => f.status === 'loaded').length);
  if (!loaded && !own) console.log('  [visuel] police des titres non chargée', lang, name);
  await p.screenshot({ path: out, type: 'jpeg', quality: 90 });
  await ctx.close();
}

const SCREENS = {
  // 1. le solo : des drones dans la pièce, le blaster qui tire
  async solo(browser, dev, lang, file) {
    const p = await open(browser, dev, lang, { weapon: 'pulse', xp: 1460 });
    await p.click('#btn-solo'); await waitScreen(p, 'game');
    await p.waitForFunction(() => window.__lumen.mode?.enemies.length > 0, null, { timeout: 20000 });
    await p.evaluate(() => { const m = window.__lumen.mode; m.spawn('crawler'); while (m.enemies.filter((e) => e.type === 'drone').length < 3) m.spawn('drone'); m.score = 1240; m.kills = 17; });
    for (let i = 0; i < 44; i++) { await pose(p); await sleep(80); }
    await p.keyboard.down('Space'); await sleep(40); await pose(p); await sleep(60);
    await p.screenshot({ path: file }); await p.keyboard.up('Space'); await p.context().close();
  },
  // 2. l'accueil : la carrière, le contrat du jour, le blaster choisi
  async home(browser, dev, lang, file) {
    const p = await open(browser, dev, lang, { weapon: 'lance', xp: 1460 });
    await sleep(1600);
    await p.screenshot({ path: file }); await p.context().close();
  },
  // 3. le salon : un code, des amis, les règles
  async lobby(browser, dev, lang, file) {
    const p = await open(browser, dev, lang, { weapon: 'arc', xp: 1460 });
    await p.click('#btn-create'); await waitScreen(p, 'lobby');
    const code = (await p.textContent('.invite-code b')).replace(/\s/g, '');
    const guests = [];
    for (const name of ['Alice', 'Bob', 'Chloé']) {
      const g = await open(browser, DEVICES.iphone, lang, { weapon: 'pulse', xp: 300, name });
      await g.fill('#in-code', code); await g.click('#join-form button[type=submit]'); await waitScreen(g, 'lobby');
      guests.push(g);
    }
    for (const g of guests.slice(0, 2)) await g.click('#btn-ready').catch(() => {});
    await sleep(1200);
    await p.screenshot({ path: file });
    for (const g of guests) await g.context().close();
    await p.context().close();
  },
  // 4. la fin de partie : le rang qui monte, le blaster gagné
  async results(browser, dev, lang, file) {
    const p = await open(browser, dev, lang, { weapon: 'pulse', xp: 380, free: true });
    await p.click('#btn-solo'); await waitScreen(p, 'game');
    await p.waitForFunction(() => window.__lumen.mode?.enemies.length > 0, null, { timeout: 20000 });
    await p.evaluate(() => { const m = window.__lumen.mode; m.score = 1840; m.kills = 23; m.wave = 4; m.shots = 96; m.hits = 61; m.hp = 1; m.shieldUntil = 0; });
    await p.evaluate(() => { const m = window.__lumen.mode; (m.hurt || m.damage || (() => {})).call(m, 50); });
    await waitScreen(p, 'results', 90000); await sleep(1800);
    await p.screenshot({ path: file }); await p.context().close();
  },
};

const cam = await room();
const browser = await chromium.launch({ args: [...GL, '--use-fake-ui-for-media-stream', '--use-fake-device-for-media-stream', `--use-file-for-fake-video-capture=${cam}`] });
const ONLY = (process.env.SCREENS || Object.keys(SCREENS).join(',')).split(',');
for (const lang of LANGS) for (const d of WANTED) {
  const dev = DEVICES[d];
  let n = 0;
  for (const [name, fn] of Object.entries(SCREENS)) {
    n++;
    if (!ONLY.includes(name)) continue;
    const raw = path.join(TMP, `${dev.prefix}${lang}-${name}.png`);
    if (!(process.env.REUSE === '1' && existsSync(raw))) await fn(browser, dev, lang, raw); // REUSE=1 : refaire les visuels sans rejouer les captures
    if (RAW_ONLY) { console.log('capture', path.basename(raw)); continue; }
    const out = path.join(OUT, `${dev.prefix}${lang}-${n}.jpg`);
    await compose(browser, dev, lang, name, raw, out);
    console.log('visuel', path.basename(out));
  }
}

// 3. La capture demandée par la vérification de l'achat intégré : la feuille du Pass Arène, en anglais, à une taille d'iPhone.
if (process.env.IAP !== '0') {
  const p = await open(browser, { width: 414, height: 896, dsf: 3 }, 'en', { weapon: 'pulse', xp: 380, free: true });
  await p.click('#home-weapons .wp-tab[data-w=nova]'); await sleep(500);
  await p.click('#wp-lock');
  await p.waitForFunction(() => { const e = document.getElementById('sheet-pass'); return e && !e.hidden && getComputedStyle(e).display !== 'none'; }, null, { timeout: 10000 });
  await sleep(900);
  await p.screenshot({ path: path.join(OUT, '../iap-review.png') });
  console.log('capture iap-review.png');
  await p.context().close();
}
await browser.close();
