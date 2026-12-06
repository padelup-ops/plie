// FOLDVIEW CLOCK : monte la vidéo de présentation.
//
//   node build.mjs [fr,en]
//
// Les plans viennent de la simulation (tools/sim : `node capture.mjs promo film`, dans tools/sim/out/promo/plans.mp4,
// filmés sur le modèle 3D acheté, qui lui ne quitte pas la machine). On y ajoute le carton de fin (carton.html) et
// la bande-son (son.py). Résultat : foldview/promo/foldview-promo-<langue>.mp4, 3840 × 2160, 30 images par seconde.
import { execFileSync, spawn } from 'node:child_process';
import { createReadStream, existsSync, mkdirSync, statSync } from 'node:fs';
import { createServer } from 'node:http';
import { extname, join, normalize } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');
const here = fileURLToPath(new URL('.', import.meta.url));
const root = join(here, '..', '..');
const work = join(here, '..', 'sim', 'out', 'promo');
const out = join(root, 'promo');
mkdirSync(out, { recursive: true });
const W = 3840, H = 2160, FPS = 30, CARD = 2.0;
const plans = join(work, 'plans.mp4');
if (!existsSync(plans)) throw new Error('Il manque les plans : cd tools/sim && node capture.mjs promo film');
const seconds = Number(execFileSync('ffprobe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', plans], { encoding: 'utf8' }));

const types = { '.html': 'text/html', '.png': 'image/png', '.woff2': 'font/woff2' };
const server = createServer((request, response) => {
  const path = normalize(join(root, decodeURIComponent(new URL(request.url, 'http://x').pathname)));
  if (!path.startsWith(root) || !existsSync(path) || !statSync(path).isFile()) { response.writeHead(404).end(); return; }
  response.writeHead(200, { 'content-type': types[extname(path)] ?? 'application/octet-stream' });
  createReadStream(path).pipe(response);
});
await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
const origin = `http://127.0.0.1:${server.address().port}`;
const browser = await chromium.launch();

// La bande-son : la même pour toutes les langues.
const sound = join(work, 'son.wav');
execFileSync('python3', [join(here, 'son.py'), sound, String(seconds + CARD), String(seconds)], { stdio: 'inherit' });

for (const lang of (process.argv[2] ?? 'fr,en').split(',')) {
  // Le carton de fin, image par image.
  const page = await browser.newPage({ viewport: { width: W, height: H }, deviceScaleFactor: 1 });
  await page.goto(`${origin}/tools/promo/carton.html?lang=${lang}`);
  await page.waitForFunction('window.ready === true');
  const card = join(work, `carton-${lang}.mp4`);
  const ffmpeg = spawn('ffmpeg', ['-y', '-hide_banner', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', String(FPS), '-i', '-',
    '-c:v', 'libx264', '-preset', 'slow', '-pix_fmt', 'yuv420p', '-crf', '14', '-an', card], { stdio: ['pipe', 'inherit', 'inherit'] });
  for (let i = 0; i < CARD * FPS; i++) {
    await page.evaluate(t => window.at(t), i / FPS);
    const frame = await page.screenshot({ type: 'jpeg', quality: 97 });
    if (!ffmpeg.stdin.write(frame)) await new Promise(resolve => ffmpeg.stdin.once('drain', resolve));
  }
  ffmpeg.stdin.end();
  await new Promise(resolve => ffmpeg.on('close', resolve));
  await page.close();

  // Les plans, puis le carton, puis le son.
  const film = join(out, `foldview-promo-${lang}.mp4`);
  execFileSync('ffmpeg', ['-y', '-hide_banner', '-loglevel', 'error', '-i', plans, '-i', card, '-i', sound,
    '-filter_complex', '[0:v][1:v]concat=n=2:v=1:a=0[v]', '-map', '[v]', '-map', '2:a',
    '-c:v', 'libx264', '-preset', 'slow', '-profile:v', 'high', '-pix_fmt', 'yuv420p', '-crf', '19', '-r', String(FPS),
    '-c:a', 'aac', '-b:a', '256k', '-ar', '48000', '-movflags', '+faststart', '-shortest', film], { stdio: 'inherit' });
  console.log('vidéo :', film, (statSync(film).size / 1e6).toFixed(1), 'Mo');
}
await browser.close();
server.close();
