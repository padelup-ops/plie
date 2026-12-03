// Rendu de la vidéo promo : node promo.js fr|en [nom] [adresse]  ->  out/promo-<lang>.mp4 (1200×1200, 30 i/s, avec la musique).
// Même préparation que render.js, plus le dossier fonts/ du site et la musique (music6.wav, branche ci-foldboard-video-src).
const { chromium } = require('playwright'); const fs = require('fs'); const { execFileSync } = require('child_process');
const lang = process.argv[2] || 'fr', name = process.argv[3] || 'Deskbread', url = process.argv[4] || 'deskbread.netlify.app', FPS = 30;
(async () => {
  const dir = `frames-${lang}`; fs.rmSync(dir, { recursive: true, force: true }); fs.mkdirSync(dir); fs.mkdirSync('out', { recursive: true });
  const b = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const p = await b.newPage({ viewport: { width: 1200, height: 1200 } }); p.on('pageerror', e => console.log('erreur :', e.message));
  await p.goto(`http://localhost:8766/promo.html?lang=${lang}&name=${encodeURIComponent(name)}&url=${encodeURIComponent(url)}`);
  await p.waitForFunction(() => window.ready, null, { timeout: 120000 }); await p.evaluate(() => window.ready);
  const dur = await p.evaluate(() => window.FILM.duration), n = Math.round(dur * FPS);
  for (let i = 0; i < n; i++) { await p.evaluate(t => window.frame(t), i / FPS); await p.screenshot({ path: `${dir}/f_${String(i).padStart(4, '0')}.jpg`, type: 'jpeg', quality: 95 }); }
  await b.close();
  execFileSync('ffmpeg', ['-y', '-v', 'error', '-framerate', String(FPS), '-i', `${dir}/f_%04d.jpg`, '-i', 'music6.wav', '-map', '0:v', '-map', '1:a',
    '-af', `afade=t=in:d=0.3,afade=t=out:st=${dur - 1.6}:d=1.6,volume=0.9`, '-t', String(dur), '-c:v', 'libx264', '-preset', 'slow', '-crf', '17', '-pix_fmt', 'yuv420p',
    '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', `out/promo-${lang}.mp4`]);
  console.log(lang, 'fini', fs.statSync(`out/promo-${lang}.mp4`).size);
})();
