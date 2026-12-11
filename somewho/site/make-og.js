// Makes og.jpg, the picture shown when a link to the landing page is shared (1200 x 630).   node site/make-og.js
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');
const b64 = (...p) => fs.readFileSync(path.join(__dirname, '..', ...p)).toString('base64');
const html = `<!doctype html><meta charset="utf-8"><style>
@font-face { font-family: Satoshi; src: url(data:font/ttf;base64,${b64('app', 'assets', 'fonts', 'Satoshi-Bold.ttf')}); font-weight: 700; }
@font-face { font-family: Satoshi; src: url(data:font/ttf;base64,${b64('app', 'assets', 'fonts', 'Satoshi-Medium.ttf')}); font-weight: 500; }
* { margin: 0; box-sizing: border-box; }
body { width: 1200px; height: 630px; background: #fdf6e6; color: #3b2b21; font-family: Satoshi, sans-serif; position: relative; overflow: hidden; }
.air { height: 14px; background: repeating-linear-gradient(135deg, #e2604c 0 24px, transparent 24px 40px, #4f7ec4 40px 64px, transparent 64px 80px); }
.brand { position: absolute; left: 80px; top: 92px; display: flex; align-items: center; gap: 20px; font-weight: 700; font-size: 40px; letter-spacing: -0.02em; }
.brand img { width: 76px; height: 76px; border-radius: 18px; border: 3px solid #3b2b21; }
h1 { position: absolute; left: 80px; top: 214px; width: 640px; font-size: 92px; line-height: 1.02; letter-spacing: -0.04em; }
p { position: absolute; left: 80px; top: 452px; width: 600px; font-weight: 500; font-size: 31px; line-height: 1.35; color: #7b6a5b; }
.shot { position: absolute; top: 70px; width: 300px; border-radius: 30px; border: 3px solid #3b2b21; box-shadow: 8px 10px 0 rgba(59,43,33,.18); }
</style><div class="air"></div>
<div class="brand"><img src="data:image/png;base64,${b64('app', 'assets', 'icon.png')}">Somewho</div>
<h1>Talk to the whole world.</h1>
<p>Chat with a stranger, or write them one letter. No account, no name.</p>
<img class="shot" style="left: 770px; transform: rotate(-4deg)" src="data:image/jpeg;base64,${b64('store', 'shots', 'iphone-en-2.jpg')}">
<img class="shot" style="left: 960px; top: 150px; transform: rotate(5deg)" src="data:image/jpeg;base64,${b64('store', 'shots', 'iphone-en-3.jpg')}">`;
(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1200, height: 630 } });
  await page.setContent(html);
  await page.evaluate(() => document.fonts.ready);
  await page.screenshot({ path: path.join(__dirname, 'og.jpg'), type: 'jpeg', quality: 88 });
  await browser.close();
})();
