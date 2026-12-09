// Rend les images fixes (duo-foldpad-<langue>) et l'image de partage (partage.jpg) à partir de la démonstration elle-même.
// Le site doit être servi sur http://localhost:8765. Usage : node tools/make-images.cjs <dossier du site> <dossier de sortie (PNG)>,
// puis convertir en WebP / JPEG dans public/assets.
const { chromium } = require('playwright');
const fs = require('fs');
const site = process.argv[2], tmp = process.argv[3];
(async () => {
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  for (const lang of ['fr', 'en']) {
    const html = fs.readFileSync(`${site}/public/${lang}/index.html`, 'utf8');
    const words = html.match(/^\s*page: (\{.*\}),$/m)[1], hints = html.match(/^\s*hints: (\{.*\}),$/m)[1], css = html.match(/@font-face[\s\S]*?(?=:root)/)[0];
    const page = await browser.newPage({ viewport: { width: 1100, height: 1031 }, deviceScaleFactor: 1 });
    await page.route('**/' + lang + '/solo.html', r => r.fulfill({ contentType: 'text/html', body: `<!doctype html><meta charset="utf-8"><style>${css} html,body{margin:0;background:#000} canvas{position:fixed;top:0;left:0;width:1100px;height:1031px}</style><canvas id="c"></canvas>
<script type="module">import { createDemo } from '../assets/demo.js';
window.solo = createDemo(document.getElementById('c'), { page: ${words}, hints: ${hints}, region: [0.045, 0.045, 0.955, 0.955], ratio: 2 }); window.solo.start();</script>` }));
    await page.goto(`http://localhost:8765/${lang}/solo.html`, { waitUntil: 'networkidle' });
    await page.waitForFunction(() => window.solo && window.solo.state.frames > 3);
    await page.evaluate(() => window.solo.look(-0.17, 0.86)); await page.waitForTimeout(500);
    // Un doigt qui glisse sur le pavé, le curseur arrêté sur le bouton.
    const at = (x, y) => page.evaluate(([x, y]) => window.solo.fromPad(x, y), [x, y]);
    {
      const s = await page.evaluate(() => window.solo.state), dx = (104 - s.cursor.x) / s.speed, dy = (334 - s.cursor.y) / s.speed;
      const a = await at(330 - dx / 2, 270 - dy / 2), b = await at(330 + dx / 2, 270 + dy / 2);
      await page.mouse.move(a.x, a.y); await page.waitForTimeout(60); await page.mouse.move(b.x, b.y, { steps: 14 });
    }
    await page.waitForTimeout(120);
    console.log(lang, JSON.stringify(await page.evaluate(() => window.solo.state.hover)));
    await page.screenshot({ path: `${tmp}/duo-foldpad-${lang}.png` });
    await page.close();
  }
  // L'image de partage : le haut de la page anglaise, 1200 × 630.
  const share = await browser.newPage({ viewport: { width: 1200, height: 678 }, deviceScaleFactor: 1 });
  await share.goto('http://localhost:8765/en/', { waitUntil: 'networkidle' });
  await share.waitForFunction(() => window.foldpadDemo && window.foldpadDemo.state.frames > 3);
  await share.addStyleTag({ content: '.fig,.read,.panel{visibility:hidden}' });
  await share.evaluate(() => window.foldpadDemo.look(-0.2, 0.84)); await share.waitForTimeout(400);
  const p0 = await share.evaluate(() => window.foldpadDemo.fromPad(250, 300)), p1 = await share.evaluate(() => window.foldpadDemo.fromPad(380, 240));
  await share.mouse.move(p0.x, p0.y); await share.waitForTimeout(60); await share.mouse.move(p1.x, p1.y, { steps: 14 }); await share.waitForTimeout(120);
  await share.screenshot({ path: `${tmp}/partage.png`, clip: { x: 0, y: 48, width: 1200, height: 630 } });
  await browser.close();
})();
