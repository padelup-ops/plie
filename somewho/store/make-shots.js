// Makes the App Store screenshots: real screens of the app (web build), with staged chats and a staged letter on a local server.
//
//   1. server:   cd server && PORT=8787 MAX_PER_IP=200 AWAY_NOTICE_SECONDS=1 PUSH_LOG=/tmp/push.log node src/index.js
//   2. web app:  cd app && EXPO_PUBLIC_SERVER_URL=http://localhost:8787 npx expo export --platform web
//                then serve app/dist on port 8090 (python3 -m http.server 8090)
//   3. node store/make-shots.js [lang ...]        -> store/shots/<iphone|ipad>-<lang>-<1..6>.jpg
//      DEVICES=android makes the Google Play ones instead: store/shots/android-<lang>-<1..6>.jpg
//      SHOTS=3 makes only the third one (1 opening, 2 the card before a chat, 3 letter, 4 group, 5 place kept, 6 report).
//
// Needs Playwright, and fonts for every script (Noto CJK, Arabic, Devanagari) on the machine.
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { chromium } = require('playwright');
const WebSocket = require(path.join(__dirname, '..', 'server', 'node_modules', 'ws'));

const APP = process.env.APP_URL || 'http://localhost:8090';
const WS = process.env.WS_URL || 'ws://localhost:8787/ws';
const API = process.env.API_URL || 'http://localhost:8787/v1';
const ONLY = (process.env.SHOTS || '').split(',').filter(Boolean).map(Number);
const want = (...n) => !ONLY.length || n.some((x) => ONLY.includes(x));
const OUT = path.join(__dirname, 'shots');
const data = JSON.parse(fs.readFileSync(path.join(__dirname, 'shots.json'), 'utf8'));
const font = fs.readFileSync(path.join(__dirname, '..', 'app', 'assets', 'fonts', 'Satoshi-Bold.ttf')).toString('base64');
const LOCALES = { fr: 'fr-FR', en: 'en-US', es: 'es-ES', pt: 'pt-BR', de: 'de-DE', it: 'it-IT', ru: 'ru-RU', ar: 'ar-SA', hi: 'hi-IN', zh: 'zh-CN', ja: 'ja-JP', ko: 'ko-KR', id: 'id-ID', tr: 'tr-TR' };

// Canvas in points, pixel ratio, height of the drawn status bar and of the home-indicator strip, corner radius and border of the frame.
const DEVICES = {
  iphone: { w: 430, h: 932, scale: 3, bar: 54, foot: 30, radius: 54, border: 9, caption: 196, title: 35 }, // 1290 x 2796
  ipad: { w: 1024, h: 1366, scale: 2, bar: 28, foot: 22, radius: 34, border: 12, caption: 250, title: 58 }, // 2048 x 2732
  // Google Play: a phone with no notch, and a picture no taller than twice its width.
  android: { w: 430, h: 860, scale: 3, bar: 40, foot: 26, radius: 40, border: 9, caption: 178, title: 33 }, // 1290 x 2580
};
const BACKGROUNDS = ['#f6c445', '#fbdde4', '#e6ddf7', '#d9e8f6', '#f6c445', '#dcefd9'];
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

/** Someone else in the chat: a plain client of the server, with a card, seen as coming from `country`. */
const strangers = [];
function stranger({ country, name, tags }, { accepts = true } = {}) {
  const ws = new WebSocket(WS, { headers: { 'x-country-code': country } });
  const say = (o) => ws.send(JSON.stringify(o));
  const ready = new Promise((resolve, reject) => {
    ws.on('error', reject);
    ws.on('open', () => say({ t: 'hello', v: 4, device: crypto.randomUUID(), lang: 'en', card: { name, tags } }));
    ws.on('message', (raw) => {
      const msg = JSON.parse(raw);
      if (msg.t === 'ready') resolve();
      if (msg.t === 'proposal' && accepts && !msg.accepted) say({ t: 'answer', ok: true });
    });
  });
  const me = {
    ready,
    find: (size) => say({ t: 'find', size }),
    accept: () => say({ t: 'answer', ok: true }),
    send: (m) => say({ t: 'msg', m, id: Date.now() }),
    leaveApp: () => {
      say({ t: 'push', token: crypto.randomBytes(32).toString('hex') });
      say({ t: 'bg' });
    },
    close: () => {
      try {
        say({ t: 'leave' });
      } catch {}
      ws.close();
    },
  };
  strangers.push(me);
  return me;
}

function frame(device, background, caption, shot, barColor, footColor, lang) {
  const d = DEVICES[device];
  const phone = device !== 'ipad';
  const available = d.h - d.caption - (phone ? 26 : 44);
  const k = available / (d.h + 2 * d.border);
  const dark = '#3b2b21';
  return `<!doctype html><html lang="${lang}"><head><meta charset="utf-8"><style>
@font-face { font-family: Satoshi; src: url(data:font/ttf;base64,${font}); font-weight: 700; }
* { margin: 0; box-sizing: border-box; }
body { width: ${d.w}px; height: ${d.h}px; background: ${background}; overflow: hidden; position: relative;
  font-family: Satoshi, "Noto Sans CJK ${lang === 'ja' ? 'JP' : lang === 'ko' ? 'KR' : 'SC'}", "Noto Sans Arabic", "Noto Sans Devanagari", "Noto Sans", sans-serif; }
#caption { position: absolute; left: 0; right: 0; top: 0; height: ${d.caption}px; display: flex; align-items: center; justify-content: center;
  padding: ${phone ? '34px 22px 0' : '40px 60px 0'}; }
#caption div { color: ${dark}; font-weight: 700; font-size: ${d.title}px; line-height: 1.16; letter-spacing: -0.02em; text-align: center; white-space: pre; }
#phone { position: absolute; left: 50%; top: ${d.caption}px; width: ${d.w + 2 * d.border}px; height: ${d.h + 2 * d.border}px;
  transform-origin: top center; transform: translateX(-50%) scale(${k});
  border: ${d.border}px solid ${dark}; border-radius: ${d.radius + d.border}px; overflow: hidden; background: ${barColor};
  box-shadow: 0 ${phone ? 14 : 20}px 0 rgba(59,43,33,0.16); }
#bar { height: ${d.bar}px; position: relative; color: ${dark}; font-family: Satoshi, sans-serif; font-weight: 700; }
#bar .time { position: absolute; left: ${phone ? 46 : 28}px; bottom: ${phone ? 10 : 5}px; font-size: ${phone ? 17 : 14}px; }
#bar .island { position: absolute; left: 50%; background: #1d1512; display: ${phone ? 'block' : 'none'};
  ${device === 'iphone' ? 'top: 13px; width: 118px; height: 34px; margin-left: -59px; border-radius: 20px;' : 'top: 13px; width: 14px; height: 14px; margin-left: -7px; border-radius: 7px;'} }
#bar svg { position: absolute; right: ${phone ? 34 : 26}px; bottom: ${phone ? 12 : 7}px; }
img { display: block; width: ${d.w}px; }
#foot { height: ${d.foot}px; background: ${footColor}; position: relative; }
#foot i { position: absolute; left: 50%; bottom: 8px; width: ${phone ? 138 : 240}px; height: 5px; margin-left: -${phone ? 69 : 120}px; border-radius: 3px; background: ${dark}; }
</style></head><body>
<div id="caption"><div dir="auto">${caption.replace(/&/g, '&amp;').replace(/</g, '&lt;')}</div></div>
<div id="phone"><div id="bar"><span class="time">9:41</span><span class="island"></span>
<svg width="70" height="14" viewBox="0 0 70 14" fill="${dark}"><rect x="0" y="9" width="3.4" height="5" rx="1"/><rect x="5.2" y="6.5" width="3.4" height="7.5" rx="1"/><rect x="10.4" y="3.5" width="3.4" height="10.5" rx="1"/><rect x="15.6" y="0.5" width="3.4" height="13.5" rx="1"/>
<path d="M33.5 3.2c2.6 0 5 1 6.8 2.7l-1.3 1.4a7.900 7.900 0 0 0-11 0l-1.300-1.400a9.800 9.800 0 0 1 6.800-2.700zm0 3.700c1.600 0 3 .6 4.100 1.600l-1.400 1.400a3.900 3.900 0 0 0-5.400 0l-1.400-1.400a5.900 5.900 0 0 1 4.100-1.600zm0 3.700c.7 0 1.300.3 1.700.7l-1.700 1.800-1.700-1.800c.4-.4 1-.7 1.700-.7z"/>
<rect x="45.5" y="1" width="21" height="12" rx="3.6" fill="none" stroke="${dark}" stroke-opacity="0.45"/><rect x="47.2" y="2.7" width="17.6" height="8.6" rx="2.2"/><rect x="67.6" y="4.7" width="1.8" height="4.6" rx="0.9" fill-opacity="0.5"/></svg></div>
<img src="data:image/png;base64,${shot.toString('base64')}"><div id="foot"><i></i></div></div>
<script>
  // Long captions shrink until they fit the width.
  const el = document.querySelector('#caption div'); let size = ${d.title};
  const max = ${d.w} - ${phone ? 44 : 120};
  while (el.scrollWidth > max && size > 14) el.style.fontSize = (--size) + 'px';
</script></body></html>`;
}

async function run(browser, lang, device) {
  const d = DEVICES[device];
  const tid = (page, id) => page.locator(`[data-testid="${id}"]`);
  const ctx = await browser.newContext({ viewport: { width: d.w, height: d.h - d.bar - d.foot }, deviceScaleFactor: d.scale, locale: LOCALES[lang] });
  const page = await ctx.newPage();
  const errors = [];
  page.on('pageerror', (e) => errors.push(e.message));
  const shots = [];
  const snap = async (i) => (shots[i] = await page.screenshot());
  const lines = data.lines[lang];
  const say = async (text) => {
    await tid(page, 'input').fill(text);
    await tid(page, 'input').press('Enter');
    await page.getByText(text, { exact: true }).waitFor();
  };
  const hear = async (who, text) => {
    who.send(text);
    await page.getByText(text, { exact: true }).waitFor();
  };

  // 1. The opening screen, once the globe is busy.
  await page.goto(APP, { waitUntil: 'networkidle' });
  await tid(page, 'welcome-next').waitFor();
  if (want(1)) {
    await sleep(6200);
    await snap(0);
  }
  await tid(page, 'welcome-next').click();
  await tid(page, 'accept-rules').click();
  await tid(page, 'continue').click();
  // The card everyone fills in once: a name and a few interests.
  await tid(page, 'card-name').fill(data.me.name[lang]);
  for (const tag of data.me.tags) await tid(page, `tag-${tag}`).click();
  await tid(page, 'card-save').click();
  await tid(page, 'start').waitFor();

  if (want(2, 5, 6)) {
    // 2. One to one: first the other person's card, and the choice to chat or to skip.
    const plan = data.pair[lang] || data.pair.default;
    const other = stranger(plan, { accepts: false });
    await other.ready;
    other.find(2);
    await tid(page, 'start').click();
    await tid(page, 'proposal-accept').waitFor();
    await sleep(700);
    await snap(1);
    other.accept();
    await tid(page, 'proposal-accept').click();
    await tid(page, 'peer').waitFor();
    await say(lines[0]);
    await hear(other, plan.lines[0]);
    await say(lines[1]);
    await hear(other, plan.lines[1]);
    await say(lines[2]);
    await sleep(500);

    // 6. The report sheet.
    await tid(page, 'report').click();
    await tid(page, 'report-submit').waitFor();
    await tid(page, 'reason-spam').click();
    await sleep(600);
    await snap(5);
    await tid(page, 'report-cancel').click();
    await sleep(400);

    // 5. The other person leaves the app: their place is kept and they are notified.
    other.leaveApp();
    await tid(page, 'away').waitFor();
    await sleep(400);
    await snap(4);
    await tid(page, 'home').click();
    await tid(page, 'start').waitFor();
    other.close();
  }

  if (want(4)) {
    // 4. A group of four.
    const group = data.group.map((g) => ({ ...g, who: stranger(g) }));
    await Promise.all(group.map((g) => g.who.ready));
    await tid(page, 'size-4').click();
    group[0].who.find(4);
    group[1].who.find(4);
    await tid(page, 'start').click();
    await tid(page, 'queue').waitFor();
    group[2].who.find(4);
    await tid(page, 'proposal-accept').click();
    await tid(page, 'peer').waitFor();
    await hear(group[0].who, group[0].line);
    await hear(group[1].who, group[1].line);
    await say(lines[3]);
    await hear(group[2].who, group[2].line);
    await say(lines[4]);
    await sleep(500);
    await snap(3);
    await tid(page, 'home').click();
    group.forEach((g) => g.who.close());
    await tid(page, 'start').waitFor();
  }

  if (want(3)) {
    // 3. A letter from a stranger: this person writes one, so the next letter that arrives is theirs.
    await tid(page, 'letters-open').click();
    await tid(page, 'write').click();
    await tid(page, 'letter-input').fill(data.letter.mine);
    await tid(page, 'send').click();
    await tid(page, 'on-its-way').waitFor();
    const from = (data.letter[lang] || data.letter.default).country;
    const sent = await fetch(`${API}/letters`, {
      method: 'POST',
      headers: { 'x-device': crypto.randomUUID(), 'x-country-code': from, 'x-lang': lang, 'content-type': 'application/json' },
      body: JSON.stringify({ text: data.letter.text[lang], share: true }),
    }).then((r) => r.json());
    if (!sent.ok) throw new Error(`the staged letter was refused: ${JSON.stringify(sent).slice(0, 200)}`);
    // The mailbox looks again by itself; the newest letter is on top.
    await page.locator('[data-testid^="received-"]').nth(1).waitFor({ timeout: 40000 });
    await page.locator('[data-testid^="received-"]').first().click();
    await page.getByText(data.letter.text[lang], { exact: true }).waitFor();
    await sleep(500);
    await snap(2);
  }

  // Each screen goes into its frame, under its caption.
  for (let i = 0; i < 6; i++) {
    if (!shots[i]) continue;
    const sheet = await ctx.newPage();
    await sheet.setViewportSize({ width: d.w, height: d.h });
    // The colour at the top of the screen continues behind the status bar (dimmed when a sheet is open).
    const [barColor, footColor] = await page.evaluate(async (b64) => {
      const img = new Image();
      img.src = 'data:image/png;base64,' + b64;
      await img.decode();
      const c = document.createElement('canvas');
      c.width = c.height = 4;
      const g = c.getContext('2d');
      const at = (y) => {
        g.drawImage(img, 6, y, 4, 4, 0, 0, 4, 4);
        const [r, gr, b] = g.getImageData(1, 1, 1, 1).data;
        return `rgb(${r},${gr},${b})`;
      };
      return [at(6), at(img.height - 10)];
    }, shots[i].toString('base64'));
    await sheet.setContent(frame(device, BACKGROUNDS[i], data.captions[lang][i], shots[i], barColor, footColor, lang));
    await sheet.evaluate(() => document.fonts.ready);
    await sheet.screenshot({ path: path.join(OUT, `${device}-${lang}-${i + 1}.jpg`), type: 'jpeg', quality: 86 });
    await sheet.close();
  }
  await ctx.close();
  if (errors.length) throw new Error(`${lang} ${device}: ${errors.join(' | ')}`);
}

(async () => {
  fs.mkdirSync(OUT, { recursive: true });
  const langs = process.argv.slice(2).length ? process.argv.slice(2) : Object.keys(LOCALES);
  const devices = (process.env.DEVICES || 'iphone,ipad').split(',');
  const browser = await chromium.launch();
  let failed = 0;
  for (const lang of langs) {
    for (const device of devices) {
      try {
        await run(browser, lang, device);
        console.log('ok', lang, device);
      } catch (err) {
        failed++;
        strangers.splice(0).forEach((x) => x.close());
        if (process.env.DEBUG_SHOT) for (const c of browser.contexts()) for (const pg of c.pages()) await pg.screenshot({ path: process.env.DEBUG_SHOT }).catch(() => {});
        console.log('FAILED', lang, device, String(err.stack).split('\n').slice(0, 12).join('\n'));
      }
    }
  }
  await browser.close();
  process.exit(failed ? 1 : 0);
})();
