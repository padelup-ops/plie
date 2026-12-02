// LUCARNE : rend la vidéo de présentation image par image (Chromium sans écran, Three.js).
//
// Le dossier de travail (servi en http sur le port 8766) contient :
//   lucarne.html, lib/ (three.js : copie de clapet/tools/video/render/lib), fonts/Fredoka-Bold.woff (pince/tools/fonts),
//   tex/ (stand.png, icon.png, skin-*.png du jeu), clips/ et edl-<langue>.json (faits par ../promo_edit.py).
// node render.js "lucarne.html?lang=fr" <dossier des images> 30 0 960
// puis : ffmpeg -framerate 30 -i f%05d.jpg -i mix-fr.wav (../promo_music.py) -c:v libx264 -crf 18 -pix_fmt yuv420p -c:a aac -shortest
const { chromium } = require('playwright');
(async () => {
  const [,, page, out, fps, from, to, only] = process.argv;
  const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const p = await b.newPage({ viewport: { width: 1080, height: 1920 }, deviceScaleFactor: 1 });
  p.on('pageerror', e => { console.log('err', e.message); process.exit(1); });
  await p.goto(`http://127.0.0.1:8766/${page}`);
  await p.waitForFunction(() => window.__ready, null, { timeout: 240000 });
  const frames = only ? only.split(',').map(Number) : [...Array(+to - +from).keys()].map(i => i + +from);
  for (const i of frames) {
    await p.evaluate(t => window.frame(t), i / +fps);
    await p.screenshot({ path: `${out}/f${String(i).padStart(5, '0')}.jpg`, type: 'jpeg', quality: 93 });
    if (i % 30 === 0) console.log(page, i);
  }
  await b.close();
})();
