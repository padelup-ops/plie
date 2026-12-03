// Fabrique les images de partage (public/og-fr.png et public/og-en.png) : node og.js, après python3 build.py.
const { chromium } = require('playwright');
const path = require('path');
const fs = require('fs');
const NAME = 'Deskbread';
const TEXT = { fr: ['Pour iPhone Duo', 'Votre Duo,<br>enfin calé<i>.</i>'], en: ['For iPhone Duo', 'Your Duo,<br>finally steady<i>.</i>'] };
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 1200, height: 630 } });
  for (const lang of ['fr', 'en']) {
    // Page temporaire dans public/ : une page vide ne peut pas charger la feuille de style locale.
    const tmp = path.join(__dirname, 'public/_og.html');
    fs.writeFileSync(tmp, `<!doctype html><meta charset="utf-8"><link rel="stylesheet" href="assets/site.css"><style>
      body{width:1200px;height:630px;overflow:hidden;padding:64px 72px;position:relative}
      h1{font:800 132px/.92 var(--display);letter-spacing:-.045em;margin-top:26px} h1 i{font-style:normal;color:var(--cobalt)}
      .brand{position:absolute;right:72px;top:60px;font-size:40px} .brand svg{width:44px;height:44px}
      .eyebrow{font-size:24px} img.s{position:absolute;left:0;bottom:-70px;width:1200px} body{background:#E8E2D4!important}
    </style><p class="eyebrow">${TEXT[lang][0]}</p><h1>${TEXT[lang][1]}</h1>
    <span class="brand"><svg viewBox="0 0 32 32"><rect width="32" height="32" rx="9" fill="#14161B"/><path d="M6 23v-2.5C6 14.7 10.5 10 16 10s10 4.7 10 10.5V23z" fill="#DDF247"/></svg>${NAME}</span>
    <img class="s" src="../render/og-base.png">`);
    await p.goto('file://' + tmp, { waitUntil: 'load' });
    await p.evaluate(() => document.fonts.ready);
    await p.screenshot({ path: path.join(__dirname, `public/og-${lang}.png`) });
    fs.unlinkSync(tmp);
  }
  await b.close();
})();
