// Vidéo promo, étape 3 : le montage. La page promo.html est photographiée image par image (30 par seconde)
// et envoyée à ffmpeg ; le son vient de mix.py.
//
//   node tools/promo/render.mjs DOSSIER LANGUE FORMAT [plan]     FORMAT : v (1080×1920) ou h (1920×1080)
//
// DOSSIER contient clips/ (capture.mjs) et voix/ (voix.py). Avec « plan », écrit seulement plan-<langue>.json
// (les scènes et leurs instants, calés sur les temps de la musique) : mix.py en a besoin avant le montage.
import { createRequire } from 'node:module';
import { existsSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { spawn, spawnSync } from 'node:child_process';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
const { chromium } = createRequire(import.meta.url)('playwright');
const HERE = path.dirname(fileURLToPath(import.meta.url));
const URL = process.env.URL || 'http://localhost:8791';
const [OUT, LANG, FORMAT = 'v', ONLY] = process.argv.slice(2);
const FPS = 30, BEAT = 60 / 108;
const SIZE = { v: [1080, 1920], h: [1920, 1080] }[FORMAT];
const NAME = { v: 'vertical', h: 'paysage' }[FORMAT];

// Les scènes : durée minimale en temps de musique, et instant où la voix démarre dans la scène.
const SCENES = [['hook', 3, 0.2], ['no', 5, 0.2], ['phone', 3, 0.25], ['logo', 4, 0.45], ['solo', 10, 0.35], ['watch', 7, 0.35], ['lobby', 7, 0.35], ['blasters', 6, 0.35], ['rush', 7, 0.35], ['end', 8, 0.4]];
const texts = JSON.parse(readFileSync(path.join(HERE, 'textes.json'), 'utf8'))[LANG];
const voice = JSON.parse(readFileSync(path.join(OUT, 'voix', LANG, 'durees.json'), 'utf8'));
let at = 0;
const scenes = SCENES.map(([id, min, voiceAt]) => {
  const beats = Math.max(min, Math.ceil((voiceAt + voice[id] + 0.2) / BEAT));
  const s = { id, start: +at.toFixed(4), dur: +(beats * BEAT).toFixed(4), voiceAt, voice: voice[id] };
  at += beats * BEAT;
  return s;
});
const total = +at.toFixed(4);
const clips = Object.fromEntries(['solo', 'rush', 'wrist', 'home', 'lobby'].map((c) => [c, readdirSync(path.join(OUT, 'clips', LANG, c)).filter((f) => f.endsWith('.jpg')).length]));
writeFileSync(path.join(OUT, `plan-${LANG}.json`), JSON.stringify({ lang: LANG, fps: FPS, beat: BEAT, total, scenes, clips }, null, 1));
console.log(`${LANG} : ${total.toFixed(1)} s, ${scenes.map((s) => `${s.id} ${s.dur.toFixed(1)}`).join(' | ')}`);
if (ONLY === 'plan') process.exit(0);

const browser = await chromium.launch();
const p = await browser.newPage({ viewport: { width: SIZE[0], height: SIZE[1] }, deviceScaleFactor: 1 });
p.on('pageerror', (e) => console.log('[page]', e.message));
await p.route('**/__promo/promo.html', (r) => r.fulfill({ contentType: 'text/html; charset=utf-8', body: readFileSync(path.join(HERE, 'promo.html')) }));
await p.route('**/__promo/clips/**', (r) => r.fulfill({ contentType: 'image/jpeg', body: readFileSync(path.join(OUT, 'clips', decodeURIComponent(new globalThis.URL(r.request().url()).pathname.split('/__promo/clips/')[1]))) }));
await p.goto(URL + '/__promo/promo.html');
// ce que la montre recevrait pendant le clip : un paquet par image (capture.mjs)
const wrist = JSON.parse(readFileSync(path.join(OUT, 'clips', LANG, 'wrist.json'), 'utf8')).map((e) => e.w);
await p.evaluate((conf) => window.__setup(conf), { lang: LANG, format: FORMAT, texts, scenes, clips, total, wrist });

// Quelques images seulement, pour regarder (STILLS=1.2,4.5,…) : pas de vidéo.
if (process.env.STILLS) {
  for (const t of process.env.STILLS.split(',').map(Number)) {
    await p.evaluate((x) => window.__seek(x), t);
    await p.screenshot({ path: path.join(OUT, `image-${LANG}-${FORMAT}-${t.toFixed(2)}.jpg`), type: 'jpeg', quality: 88 });
  }
  await browser.close(); process.exit(0);
}

const silent = path.join(OUT, `muet-${LANG}-${FORMAT}.mp4`), final = path.join(OUT, `lumen-clash-promo-${LANG}-${NAME}.mp4`);
const ff = spawn('ffmpeg', ['-y', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', String(FPS), '-c:v', 'mjpeg', '-i', '-',
  '-c:v', 'libx264', '-preset', 'slow', '-crf', '17', '-pix_fmt', 'yuv420p', '-color_primaries', 'bt709', '-color_trc', 'bt709', '-colorspace', 'bt709', '-movflags', '+faststart', silent], { stdio: ['pipe', 'inherit', 'inherit'] });
const frames = Math.round(total * FPS), t0 = Date.now();
for (let i = 0; i < frames; i++) {
  await p.evaluate((x) => window.__seek(x), i / FPS);
  const buf = await p.screenshot({ type: 'jpeg', quality: 96 });
  if (!ff.stdin.write(buf)) await new Promise((r) => ff.stdin.once('drain', r));
}
ff.stdin.end();
await new Promise((r) => ff.on('close', r));
await browser.close();
const audio = path.join(OUT, `son-${LANG}.wav`);
if (existsSync(audio)) {
  const r = spawnSync('ffmpeg', ['-y', '-loglevel', 'error', '-i', silent, '-i', audio, '-c:v', 'copy', '-c:a', 'aac', '-b:a', '192k', '-ar', '48000', '-shortest', '-movflags', '+faststart', final], { stdio: 'inherit' });
  console.log(r.status === 0 ? `${final} (${frames} images, ${((Date.now() - t0) / 1000).toFixed(0)} s de rendu)` : 'échec du mixage final');
} else console.log(`${silent} (sans son : ${audio} absent)`);
