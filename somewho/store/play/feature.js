// Google Play feature graphic (1024 x 500): the icon, the name and the tagline on the brand yellow.  node store/play/feature.js
const fs = require('fs');
const { chromium } = require('playwright');
const root = require('path').join(__dirname, '..', '..');
const font = fs.readFileSync(root + '/app/assets/fonts/Satoshi-Bold.ttf').toString('base64');
const icon = fs.readFileSync(root + '/app/assets/icon.png').toString('base64');
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 1024, height: 500 }, deviceScaleFactor: 1 });
  await p.setContent(`<style>@font-face{font-family:S;src:url(data:font/ttf;base64,${font});font-weight:700}
  *{margin:0}body{width:1024px;height:500px;background:#f6c445;display:flex;align-items:center;justify-content:center;gap:44px;font-family:S;color:#3b2b21}
  img{width:190px;height:190px;border-radius:44px;border:7px solid #3b2b21;box-shadow:0 12px 0 rgba(59,43,33,.18)}
  h1{font-size:104px;letter-spacing:-.03em;line-height:1}p{font-size:40px;letter-spacing:-.01em;margin-top:14px}</style>
  <img src="data:image/png;base64,${icon}"><div><h1>Somewho</h1><p>Talk to the whole world.</p></div>`);
  await p.evaluate(() => document.fonts.ready);
  await p.screenshot({ path: root + '/store/play/feature.png' });
  await b.close();
})();
