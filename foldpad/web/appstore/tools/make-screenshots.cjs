// Generates App Store screenshots (iPhone 6.9": 1320x2868) in French and English.
// 1) captures Foldpad in action on a neutral showcase page with real touch events,
// 2) composes marketing images (caption + framed capture).
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const OUT = path.join(ROOT, 'appstore', 'screenshots');
const W = 440, H = 956, DSF = 3; // 1320 x 2868

const CAPTIONS = {
  fr: [
    ['Votre téléphone plié', 'devient un mini-portable'],
    ['Défilement à deux doigts', 'avec inertie, comme un portable'],
    ['Double-clic, clic droit,', 'glisser-déposer, zoom…'],
  ],
  en: [
    ['Half-fold your phone', 'into a tiny laptop'],
    ['Two-finger scrolling', 'with momentum, like a laptop'],
    ['Double-click, right-click,', 'drag and drop, zoom…'],
  ],
};

const sleep = ms => new Promise(r => setTimeout(r, ms));

async function capture(browser, lang) {
  const ctx = await browser.newContext({ viewport: { width: W, height: H }, deviceScaleFactor: DSF, hasTouch: true, isMobile: true, locale: lang === 'fr' ? 'fr-FR' : 'en-US' });
  const page = await ctx.newPage();
  await page.addInitScript(() => {
    const orig = Element.prototype.attachShadow;
    Element.prototype.attachShadow = function (o) { const r = orig.call(this, { ...o, mode: 'open' }); if (this.localName === 'foldpad-host') window.__dpShadow = r; return r; };
  });
  // Serve the showcase under a neutral reserved domain so the URL pill shows a host
  const URL = 'https://news.example.com/';
  await page.route(URL + '**', r => r.fulfill({ contentType: 'text/html; charset=utf-8', body: fs.readFileSync(path.join(__dirname, 'showcase.html')) }));
  await page.goto(URL);
  await page.addScriptTag({ path: path.join(ROOT, 'src', 'foldpad.js') });
  await page.evaluate(() => window.__foldpad.enable());
  await sleep(900);
  const cdp = await ctx.newCDPSession(page);
  const touch = (type, pts) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: pts.map((p, i) => ({ x: p[0], y: p[1], id: i })) });
  const pad = await page.evaluate(() => { const r = window.__dpShadow.getElementById('trackpad').getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2]; });
  const cursor = () => page.evaluate(() => { const r = window.__dpShadow.getElementById('cursor').getBoundingClientRect(); return { x: r.left, y: r.top }; });
  async function moveCursorTo(tx, ty) {
    for (let i = 0; i < 40; i++) {
      const c = await cursor(); const dx = tx - c.x, dy = ty - c.y;
      if (Math.abs(dx) < 3 && Math.abs(dy) < 3) return;
      let x = pad[0], y = pad[1];
      await touch('touchStart', [[x, y]]);
      for (let k = 0; k < 10; k++) { x += Math.max(-6, Math.min(6, dx / 15)); y += Math.max(-6, Math.min(6, dy / 15)); await touch('touchMove', [[x, y]]); await sleep(16); }
      await touch('touchEnd', []); await sleep(380);
    }
  }
  const shots = [];
  const shot = async name => { const f = path.join(OUT, `raw-${lang}-${name}.png`); await page.screenshot({ path: f }); shots.push(f); };

  // 1. One finger moving the cursor over an article card (hover state)
  const card = await page.evaluate(() => { const r = document.querySelectorAll('.card')[0].getBoundingClientRect(); return [r.left + r.width * 0.55, r.top + r.height * 0.45]; });
  await moveCursorTo(card[0] - 30, card[1] - 12);
  let x = pad[0] - 70, y = pad[1] + 30;
  await touch('touchStart', [[x, y]]);
  for (let k = 0; k < 6; k++) { x += 4; y -= 1.5; await touch('touchMove', [[x, y]]); await sleep(30); }
  await sleep(40);
  await shot('1-cursor');
  await touch('touchEnd', []); await sleep(700);

  // 2. Two-finger scroll in progress
  let yy = pad[1] + 70;
  await touch('touchStart', [[pad[0] - 40, yy], [pad[0] + 40, yy]]);
  for (let k = 0; k < 14; k++) { yy -= 7; await touch('touchMove', [[pad[0] - 40, yy], [pad[0] + 40, yy]]); await sleep(18); }
  await shot('2-scroll');
  await touch('touchEnd', []); await sleep(1500);

  // 3. Double tap on the headline: word selection + hint
  await page.evaluate(() => window.scrollTo(0, 0)); await sleep(200);
  const word = await page.evaluate(() => { const r = document.getElementById('headline').getBoundingClientRect(); return [r.left + 60, r.top + 14]; });
  await moveCursorTo(word[0], word[1]);
  await sleep(500);
  for (let n = 0; n < 2; n++) { await touch('touchStart', [[pad[0], pad[1]]]); await sleep(50); await touch('touchEnd', []); await sleep(90); }
  await sleep(120);
  await shot('3-doubleclick');
  await ctx.close();
  return shots;
}

async function compose(browser, lang, raws) {
  const page = await browser.newPage({ viewport: { width: W, height: H }, deviceScaleFactor: DSF });
  for (let i = 0; i < raws.length; i++) {
    const [l1, l2] = CAPTIONS[lang][i];
    const img = 'data:image/png;base64,' + fs.readFileSync(raws[i]).toString('base64');
    await page.setContent(`<html><body style="margin:0;width:${W}px;height:${H}px;overflow:hidden;
      background:radial-gradient(circle at 30% 0%, #2c4a8a 0%, transparent 60%), linear-gradient(180deg,#14213d,#070b16);
      font-family:-apple-system,BlinkMacSystemFont,'SF Pro Display',system-ui,sans-serif;color:#fff;text-align:center">
      <div style="padding-top:58px;font-size:31px;font-weight:700;line-height:1.18;letter-spacing:-.3px">${l1}<br><span style="color:#8ec5ff">${l2}</span></div>
      <img src="${img}" style="position:absolute;left:50%;top:180px;width:${Math.round(W * 0.8)}px;transform:translateX(-50%);
        border-radius:38px;border:6px solid #1d1f24;box-shadow:0 30px 80px rgba(0,0,0,.55)"></body></html>`);
    await page.waitForLoadState('load');
    await page.screenshot({ path: path.join(OUT, `${lang}-${i + 1}.png`) });
  }
  await page.close();
}

(async () => {
  fs.mkdirSync(OUT, { recursive: true });
  const browser = await chromium.launch();
  for (const lang of ['fr', 'en']) {
    const raws = await capture(browser, lang);
    await compose(browser, lang, raws);
  }
  await browser.close();
  console.log('screenshots written to', OUT);
})();
