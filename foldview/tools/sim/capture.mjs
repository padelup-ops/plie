// FOLDVIEW CLOCK : captures et film de la simulation, avec Chromium.
//
//   node capture.mjs stills              quelques positions de l'œil, dans out/
//   node capture.mjs check               compare la projection hors axe à la vraie pièce (doit être quasi identique)
//   node capture.mjs shot "requête" nom  une capture libre (paramètres de l'adresse : voir main.js)
//   node capture.mjs inspect fichier.fbx  ce que contient un modèle 3D (maillages, os, animations)
//   node capture.mjs film [secondes]     le mouvement de tête de démonstration, out/film.mp4 (30 images par seconde)
//   node capture.mjs site [essai|film|images]   ce que montre le site (film du début, regard, tour complet)
//   node capture.mjs header [essai]      l'appareil détouré, en boucle, pour l'en-tête de la fiche App Store (out/header)
//   node capture.mjs promo [essai|film] [largeur]  la vidéo de présentation, gros plans sur fond noir (out/promo)
//
// Le modèle 3D acheté est utilisé s'il est dans models/iphone_duo_static_opened.fbx ; sinon, le Duo dessiné.
import { execFileSync, spawn } from 'node:child_process';
import { createReadStream, existsSync, mkdirSync, statSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { extname, join, normalize } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');
const here = fileURLToPath(new URL('.', import.meta.url));
const out = join(here, 'out');
mkdirSync(out, { recursive: true });

const types = { '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json',
  '.png': 'image/png', '.jpg': 'image/jpeg', '.fbx': 'application/octet-stream' };
const server = createServer((request, response) => {
  const path = normalize(join(here, decodeURIComponent(new URL(request.url, 'http://x').pathname)));
  if (!path.startsWith(here) || !existsSync(path) || !statSync(path).isFile()) { response.writeHead(404).end(); return; }
  response.writeHead(200, { 'content-type': types[extname(path)] ?? 'application/octet-stream' });
  if (request.method === 'HEAD') response.end(); else createReadStream(path).pipe(response);
});
await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
const origin = `http://127.0.0.1:${server.address().port}`;

const browser = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
async function open(query, width = 1600, height = 1000, scale = 1, file = 'index.html') {
  const page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: 1 });
  page.on('console', m => { if (m.type() === 'error' || m.type() === 'warning') console.log('  [page]', m.text().slice(0, 300)); });
  page.on('pageerror', e => console.log('  [erreur]', String(e).slice(0, 400)));
  await page.goto(`${origin}/${file}?scale=${scale}&${query}`);
  await page.waitForFunction('window.ready === true', null, { timeout: 120000 });
  return page;
}

const command = process.argv[2] ?? 'stills';
if (command === 'stills') {
  const shots = [['face', '0,31,53'], ['gauche', '-22,30,48'], ['droite', '22,30,48'], ['haut', '0,48,38'], ['pres', '8,26,30']];
  for (const [name, eye] of shots) {
    for (const mode of ['window', 'flat']) {
      const page = await open(`t=0&eye=${eye}&mode=${mode}&hud=0`, 1600, 1000, 2);
      await page.screenshot({ path: join(out, `${name}-${mode}.png`) });
      await page.close();
    }
  }
  const side = await open('t=1.2&view=side&hud=0', 1600, 1000, 2);
  await side.screenshot({ path: join(out, 'cote.png') });
  await side.close();
  console.log('captures dans', out);
} else if (command === 'shot') {
  // node capture.mjs shot "eye=0,31,53&mode=window" nom : une capture libre, pour regarder un cas précis.
  const page = await open(process.argv[3] ?? 't=0', 1600, 1000, 1);
  await page.screenshot({ path: join(out, `${process.argv[4] ?? 'shot'}.png`) });
  await page.close();
} else if (command === 'inspect') {
  const page = await browser.newPage();
  page.on('pageerror', e => console.log('  [erreur]', String(e).slice(0, 400)));
  await page.goto(`${origin}/inspect.html?file=${encodeURIComponent(process.argv[3] ?? 'models/iphone_duo_static_opened.fbx')}`);
  await page.waitForFunction('window.ready === true', null, { timeout: 120000 });
  console.log(JSON.stringify(await page.evaluate('window.report')));
  await page.close();
} else if (command === 'check') {
  // La projection hors axe affichée sur l'écran doit donner la même image que la vraie pièce vue par un trou.
  let worst = 0;
  for (const eye of ['0,31,53', '-22,30,48', '22,30,48', '0,48,38', '12,22,34']) {
    const images = [];
    for (const mode of ['window', 'truth']) {
      const page = await open(`t=0&eye=${eye}&mode=${mode}&hud=0`, 1200, 800, 1);
      const path = join(out, `check-${eye.replaceAll(',', '_')}-${mode}.png`);
      await page.screenshot({ path });
      images.push(path);
      await page.close();
    }
    // L'écart entre les deux images, mesuré par ffmpeg (PSNR : plus c'est haut, plus elles se ressemblent).
    const psnr = execFileSync('sh', ['-c', `ffmpeg -hide_banner -i "${images[0]}" -i "${images[1]}" -lavfi psnr -f null - 2>&1 | grep -o 'average:[0-9.inf]*' | tail -1`], { encoding: 'utf8' }).trim();
    console.log(`yeux ${eye} cm : ${psnr} dB`);
    const value = psnr.includes('inf') ? 99 : Number(psnr.split(':')[1]);
    worst = worst === 0 ? value : Math.min(worst, value);
  }
  console.log(worst >= 28 ? `OK : au pire ${worst} dB, les deux rendus se superposent.` : `ÉCART : ${worst} dB seulement.`);
  process.exitCode = worst >= 28 ? 0 : 1;
} else if (command === 'site') {
  // node capture.mjs site [essai|film|images] : ce que montre le site (dans ../../site/assets), filmé sur le modèle 3D.
  // « essai » : quelques images seulement, dans out/site, pour juger le cadrage.
  const what = process.argv[3] ?? 'tout', trial = what === 'essai';
  const assets = join(here, '..', '..', 'site', 'assets');
  const dir = trial ? join(out, 'site') : join(assets, 'seq');
  mkdirSync(dir, { recursive: true });
  const pad = n => String(n).padStart(3, '0');
  const LOOK_X = 31, LOOK_Y = 5, TURN = 90, FPS = 60;
  const bytes = url => Buffer.from(url.split(',')[1], 'base64');
  if (trial) {
    const page = await open('shot=look', 1200, 750, 1, 'site.html');
    const save = async (name, spec) => writeFileSync(join(dir, name), bytes(await page.evaluate(s => window.render(s), { ...spec, type: 'image/png' })));
    for (const t of [0, 1.5, 3, 4.2, 5.5, 9.5]) await save(`film-${t}.png`, { shot: 'film', t, opaque: true });
    for (const [x, y] of [[-1, 0], [1, 0], [0, 1], [0, -1], [0, 0]]) await save(`look-${x}-${y}.png`, { shot: 'look', x, y });
    for (const az of [0, 60, 120, 180, 240, 300]) await save(`turn-${az}.png`, { shot: 'turn', az, el: 24 });
    await page.close();
  }
  if (what === 'tout' || what === 'film') {
    // Le film du début : une boucle, à 60 images par seconde, sur le fond de la planche.
    const page = await open('shot=film&t=0', 1440, 900, 1, 'site.html');
    const seconds = await page.evaluate('window.FILM');
    const ffmpeg = spawn('ffmpeg', ['-y', '-hide_banner', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', String(FPS), '-i', '-',
      '-c:v', 'libx264', '-preset', 'slow', '-pix_fmt', 'yuv420p', '-crf', '21', '-movflags', '+faststart', '-an', join(assets, 'film.mp4')], { stdio: ['pipe', 'inherit', 'inherit'] });
    const total = Math.round(seconds * FPS);
    for (let i = 0; i < total; i++) {
      const frame = bytes(await page.evaluate(s => window.render(s), { shot: 'film', t: i / FPS, opaque: true, type: 'image/jpeg', quality: 0.96 }));
      if (!ffmpeg.stdin.write(frame)) await new Promise(resolve => ffmpeg.stdin.once('drain', resolve));
      if (i % 120 === 0) console.log('film', i, '/', total);
    }
    ffmpeg.stdin.end();
    await new Promise(resolve => ffmpeg.on('close', resolve));
    writeFileSync(join(assets, 'film.jpg'), bytes(await page.evaluate(s => window.render(s), { shot: 'film', t: 5.2, opaque: true, type: 'image/jpeg', quality: 0.9 })));
    await page.close();
  }
  if (what === 'tout' || what === 'images') {
    const page = await open('shot=look', 1200, 750, 1, 'site.html');
    const save = async (name, spec) => writeFileSync(join(dir, name), bytes(await page.evaluate(s => window.render(s), { quality: 0.8, ...spec })));
    for (let j = 0; j < LOOK_Y; j++) for (let i = 0; i < LOOK_X; i++) {
      await save(`look-${j}-${pad(i)}.webp`, { shot: 'look', x: i / (LOOK_X - 1) * 2 - 1, y: 1 - j / (LOOK_Y - 1) * 2 });
    }
    console.log('look', LOOK_X * LOOK_Y);
    for (let i = 0; i < TURN; i++) await save(`turn-${pad(i)}.webp`, { shot: 'turn', az: i * 360 / TURN, el: 24 });
    console.log('turn', TURN);
    await save(join('..', 'pose-laptop.webp'), { shot: 'look', x: -0.75, y: 0.1, quality: 0.9 });
    await page.close();
  }
  if (trial || what === 'tout' || what === 'images') {
    // L'appareil debout, grand ouvert : une page à part (la pose déplace le modèle une fois pour toutes).
    const standing = await open('shot=stand', 1200, 750, 1, 'site.html');
    const url = await standing.evaluate(s => window.render(s), { shot: 'stand', type: trial ? 'image/png' : 'image/webp', quality: 0.9 });
    writeFileSync(trial ? join(dir, 'stand.png') : join(assets, 'pose-open.webp'), bytes(url));
    await standing.close();
  }
  console.log('images du site dans', trial ? dir : assets);
} else if (command === 'header') {
  // node capture.mjs header [essai] : l'appareil détouré pour l'en-tête de la fiche App Store (tools/creative/header.py).
  // Deux vues, de trois quarts gauche et droite ; la tête décrit une boucle de 12 s (360 images chacune, fond transparent).
  const trial = process.argv[3] === 'essai', dir = join(out, 'header');
  mkdirSync(dir, { recursive: true });
  const bytes = url => Buffer.from(url.split(',')[1], 'base64');
  const page = await open('studio=dark&shot=look', 1700, 1500, 1, 'site.html');
  const N = 360, pad = n => String(n).padStart(3, '0');
  for (const [name, az0, phase] of [['gauche', 27, 0], ['droite', -27, 2.1]]) {
    for (let i = 0; i < N; i += trial ? 90 : 1) {
      const a = 2 * Math.PI * i / N + phase;
      const spec = { shot: 'turn', az: az0 + 13 * Math.sin(a), el: 27 + 5 * Math.sin(2 * a), type: 'image/png' };
      writeFileSync(join(dir, `${name}-${pad(i)}.png`), bytes(await page.evaluate(s => window.render(s), spec)));
      if (i % 60 === 0) console.log(name, i, '/', N);
    }
  }
  await page.close();
} else if (command === 'promo') {
  // node capture.mjs promo [essai|film] [largeur] : la vidéo de présentation (gros plans sur fond noir), sans le
  // carton de fin ni le son, ajoutés ensuite (tools/promo.py). « essai » : le début, le milieu et la fin de chaque plan.
  const what = process.argv[3] ?? 'essai', width = Number(process.argv[4] ?? (what === 'essai' ? 1920 : 3840));
  const height = Math.round(width * 9 / 16), fps = 30, dir = join(out, 'promo');
  mkdirSync(dir, { recursive: true });
  const bytes = url => Buffer.from(url.split(',')[1], 'base64');
  const page = await open('studio=dark&shot=promo&t=1', width, height, 1, 'site.html');
  const seconds = await page.evaluate('window.PROMO');
  if (what === 'essai') {
    const times = (process.argv[5] ?? '').split(',').filter(Boolean).map(Number);
    const list = times.length ? times : [0.6, 2.4, 2.6, 4.5, 4.7, 6.8, 7.0, 9.1, 9.4, 10.4, 11.6, 11.9, 12.5];
    for (const t of list) {
      writeFileSync(join(dir, `essai-${t.toFixed(1)}.jpg`), bytes(await page.evaluate(s => window.render(s), { shot: 'promo', t, opaque: true, type: 'image/jpeg', quality: 0.92 })));
    }
  } else {
    const ffmpeg = spawn('ffmpeg', ['-y', '-hide_banner', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', String(fps), '-i', '-',
      '-c:v', 'libx264', '-preset', 'slow', '-pix_fmt', 'yuv420p', '-crf', '14', '-an', join(dir, 'plans.mp4')], { stdio: ['pipe', 'inherit', 'inherit'] });
    const total = Math.round(seconds * fps), began = Date.now();
    for (let i = 0; i < total; i++) {
      const frame = bytes(await page.evaluate(s => window.render(s), { shot: 'promo', t: i / fps, opaque: true, type: 'image/jpeg', quality: 0.97 }));
      if (!ffmpeg.stdin.write(frame)) await new Promise(resolve => ffmpeg.stdin.once('drain', resolve));
      if (i % 15 === 0) console.log('promo', i, '/', total, Math.round((Date.now() - began) / 1000), 's');
    }
    ffmpeg.stdin.end();
    await new Promise(resolve => ffmpeg.on('close', resolve));
  }
  await page.close();
  console.log('vidéo de présentation dans', dir, ':', seconds, 's');
} else if (command === 'film') {
  const seconds = Number(process.argv[3] ?? 8), fps = 30;
  for (const mode of ['window', 'flat']) {
    const page = await open(`t=0&mode=${mode}&hud=0`, 1280, 800, 1);
    const ffmpeg = spawn('ffmpeg', ['-y', '-hide_banner', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', String(fps), '-i', '-',
      '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '20', join(out, `film-${mode}.mp4`)], { stdio: ['pipe', 'inherit', 'inherit'] });
    for (let i = 0; i < seconds * fps; i++) {
      await page.evaluate(t => window.frame(t), i / fps);
      ffmpeg.stdin.write(await page.screenshot({ type: 'jpeg', quality: 92 }));
    }
    ffmpeg.stdin.end();
    await new Promise(resolve => ffmpeg.on('close', resolve));
    await page.close();
    console.log('film :', join(out, `film-${mode}.mp4`));
  }
}
await browser.close();
server.close();
