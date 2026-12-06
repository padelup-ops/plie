// Images de la vidéo mème : node render.js DOSSIER LANGUE vertical|carre tout | instant…
const { chromium } = require('playwright');
const path = require('path'), fs = require('fs');
const FPS = 30, DURATION = 19;
(async () => {
  const [folder, lang, format, ...args] = process.argv.slice(2);
  const square = format === 'carre';
  const times = args[0] === 'tout' ? Array.from({ length: DURATION * FPS }, (_, i) => i / FPS) : args.map(Number);
  fs.mkdirSync(folder, { recursive: true });
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1080, height: square ? 1080 : 1920 } });
  await page.addInitScript(o => { window.MEME = o; }, { lang, square });
  await page.goto('file://' + path.join(__dirname, 'meme.html'));
  await page.waitForFunction('window.ready === true');
  for (let i = 0; i < times.length; i++) {
    await page.evaluate(t => window.seek(t), times[i]);
    await page.screenshot({ path: path.join(folder, 'f' + String(i).padStart(5, '0') + '.jpg'), type: 'jpeg', quality: 90 });
  }
  await browser.close();
})();
