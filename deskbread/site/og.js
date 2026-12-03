// Fabrique les images de partage (public/og-<langue>.png) à partir des pages construites : node og.js, après python3 build.py
// (build.py conserve ensuite les images existantes).
// Pour le japonais, le chinois et le coréen, indiquer un dossier @fontsource contenant noto-sans-jp, -sc et -kr :
//   CJK_FONTS=/chemin/node_modules/@fontsource node og.js   (sinon les polices du système sont utilisées)
const { chromium } = require('playwright');
const path = require('path');
const fs = require('fs');
const NAME = 'Deskbread';
const PUB = path.join(__dirname, 'public');
const CJK = { ja: ['noto-sans-jp', 'Noto Sans JP'], 'zh-Hans': ['noto-sans-sc', 'Noto Sans SC'], ko: ['noto-sans-kr', 'Noto Sans KR'] };
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 1200, height: 630 } });
  const langs = fs.readdirSync(PUB).filter((d) => fs.existsSync(path.join(PUB, d, 'index.html')) && /^[a-z]{2}$/.test(d));
  for (const lang of langs) {
    const html = fs.readFileSync(path.join(PUB, lang, 'index.html'), 'utf8');
    const htmlLang = html.match(/<html lang="([^"]+)"/)[1];
    const eyebrow = html.match(/<p class="eyebrow">(.*?)<\/p>/)[1].split(' · ')[0];
    const h1 = html.match(/<h1>(.*?)<\/h1>/)[1].replace('<wbr>', '').replace(/([,、，]) ?/, '$1<br>');
    let fonts = '', family = '';
    if (CJK[htmlLang] && process.env.CJK_FONTS) {
      const [pkg, name] = CJK[htmlLang];
      fonts = ['700', '800'].map((w) => `<link rel="stylesheet" href="file://${path.join(process.env.CJK_FONTS, pkg, w + '.css')}">`).join('');
      family = `:root{--display:"Bricolage Grotesque","${name}",sans-serif!important;--text:"Instrument Sans","${name}",sans-serif!important}`;
    }
    // Page temporaire dans public/ : une page vide ne peut pas charger la feuille de style locale.
    const tmp = path.join(PUB, '_og.html');
    fs.writeFileSync(tmp, `<!doctype html><html lang="${htmlLang}"><meta charset="utf-8"><link rel="stylesheet" href="assets/site.css">${fonts}<style>${family}
      body{width:1200px;height:630px;overflow:hidden;padding:64px 72px;position:relative;line-height:1.5!important}
      h1{font:800 132px/.92 var(--display);letter-spacing:-.045em;margin-top:26px;white-space:nowrap;position:relative;z-index:1} h1 i{font-style:normal;color:var(--cobalt)}
      :is(:lang(ja),:lang(zh),:lang(ko)) h1{letter-spacing:0;line-height:1.08}
      .brand{position:absolute;right:72px;top:60px;font-size:40px} .brand svg{width:44px;height:44px}
      .eyebrow{font-size:24px} img.s{position:absolute;left:0;bottom:-70px;width:1200px} body{background:#E8E2D4!important}
    </style><p class="eyebrow">${eyebrow}</p><h1>${h1}</h1>
    <span class="brand"><svg viewBox="0 0 32 32"><rect width="32" height="32" rx="9" fill="#14161B"/><path d="M6 23v-2.5C6 14.7 10.5 10 16 10s10 4.7 10 10.5V23z" fill="#DDF247"/></svg>${NAME}</span>
    <img class="s" src="../render/og-base.png"></html>`);
    await p.goto('file://' + tmp, { waitUntil: 'load' });
    await p.evaluate(() => document.fonts.ready);
    // Le titre rétrécit jusqu'à tenir dans la largeur de l'image.
    await p.evaluate(async () => {
      const h = document.querySelector('h1');
      for (let s = 132; s > 60 && h.scrollWidth > 1056; s -= 4) h.style.fontSize = s + 'px';
      await document.fonts.ready;
    });
    await p.waitForTimeout(300);
    await p.screenshot({ path: path.join(PUB, `og-${lang}.png`) });
    fs.unlinkSync(tmp);
  }
  await b.close();
  console.log('images de partage :', langs.join(', '));
})();
