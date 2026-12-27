#!/usr/bin/env node
/* Subflip — enregistre la vidéo de présentation (promo/) dans un fichier MP4.
 *
 *   node tools/promo.js [--format wide|square] [--out fichier.mp4] [--date 2026-12-17]
 *                       [--cta "Coming soon on …"] [--fps 60] [--silent]
 *                       [--still 12.9 image.png] [--sound bande.wav]
 *
 * La page promo/index.html dessine chaque image à partir du temps et fabrique la bande-son (promo/sound.js) ;
 * elle est ouverte dans Chromium (Playwright), servie par un petit serveur local, et chaque image passe à
 * ffmpeg avec le son : H.264 à 60 images par seconde, AAC, les réglages que X et les autres réseaux acceptent
 * tels quels. Il faut donc Node, Playwright et ffmpeg.
 *
 *   --format le cadre : wide (16:9, 1920 × 1080, par défaut) ou square (1080 × 1080)
 *   --out    le fichier écrit (par défaut promo/out/subflip-promo.mp4, ou …-square.mp4)
 *   --date   le jour montré par le calendrier (par défaut le 17 décembre 2026, celui des captures)
 *   --cta    la dernière ligne du carton de fin (par défaut « Coming soon on iPhone and Android »)
 *   --silent enregistre la vidéo sans le son
 *   --still  n'enregistre pas la vidéo : écrit l'image d'un instant (en secondes) dans un fichier PNG
 *   --sound  n'enregistre pas la vidéo : écrit la bande-son seule dans un fichier WAV
 */
'use strict';

const fs = require('fs');
const http = require('http');
const os = require('os');
const path = require('path');
const { spawn } = require('child_process');

const root = path.resolve(__dirname, '..');
const args = process.argv.slice(2);
const option = (name, fallback) => {
  const i = args.indexOf('--' + name);
  return i >= 0 && args[i + 1] !== undefined ? args[i + 1] : fallback;
};
const format = option('format', 'wide');
const out = path.resolve(option('out', path.join(root, 'promo', 'out', format === 'wide' ? 'subflip-promo.mp4' : 'subflip-promo-' + format + '.mp4')));
const date = option('date', '2026-12-17');
const cta = option('cta', '');
const fps = Number(option('fps', '60'));
const still = args.indexOf('--still') >= 0 ? [Number(args[args.indexOf('--still') + 1]), args[args.indexOf('--still') + 2]] : null;
const silent = args.indexOf('--silent') >= 0;
const soundOnly = option('sound', '');

const TYPES = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8',
  '.json': 'application/json', '.png': 'image/png', '.woff2': 'font/woff2', '.svg': 'image/svg+xml',
};

/** La bande-son rendue par la page (PCM 16 bits en base64), en fichier WAV. */
function wav(track) {
  const pcm = Buffer.from(track.pcm, 'base64');
  const head = Buffer.alloc(44);
  head.write('RIFF', 0);
  head.writeUInt32LE(36 + pcm.length, 4);
  head.write('WAVEfmt ', 8);
  head.writeUInt32LE(16, 16);
  head.writeUInt16LE(1, 20);
  head.writeUInt16LE(track.channels, 22);
  head.writeUInt32LE(track.rate, 24);
  head.writeUInt32LE(track.rate * track.channels * 2, 28);
  head.writeUInt16LE(track.channels * 2, 32);
  head.writeUInt16LE(16, 34);
  head.write('data', 36);
  head.writeUInt32LE(pcm.length, 40);
  return Buffer.concat([head, pcm]);
}

/** Sert le dossier de l'app, à cette machine seulement : la page lit ses polices et l'icône par là. */
function serve() {
  const server = http.createServer((request, response) => {
    const name = decodeURIComponent(new URL(request.url, 'http://localhost').pathname);
    const file = path.join(root, path.normalize(name));
    if (!file.startsWith(root + path.sep) || !fs.existsSync(file) || !fs.statSync(file).isFile()) {
      response.writeHead(404).end();
      return;
    }
    response.writeHead(200, { 'Content-Type': TYPES[path.extname(file)] || 'application/octet-stream' });
    fs.createReadStream(file).pipe(response);
  });
  return new Promise((resolve) => server.listen(0, '127.0.0.1', () => resolve(server)));
}

async function main() {
  let chromium, scratch = null;
  try {
    ({ chromium } = require('playwright'));
  } catch (error) {
    throw new Error('Playwright manque : npm install playwright, puis npx playwright install chromium.');
  }
  const server = await serve();
  const browser = await chromium.launch();
  try {
    const page = await browser.newPage({ viewport: { width: 1920, height: 1080 } });
    const problems = [];
    page.on('pageerror', (error) => problems.push(String(error)));
    page.on('requestfailed', (request) => problems.push('introuvable : ' + request.url()));
    const query = new URLSearchParams({ capture: '1', date, format });
    if (cta) query.set('cta', cta);
    await page.goto('http://127.0.0.1:' + server.address().port + '/promo/index.html?' + query, { waitUntil: 'load' });
    await page.evaluate(() => window.promo.ready);
    if (problems.length) throw new Error(problems.join('\n'));
    const { width, height, duration } = await page.evaluate(() => window.promo);
    const image = async (t) => {
      const url = await page.evaluate((time) => window.promo.frame(time), t);
      return Buffer.from(url.slice(url.indexOf(',') + 1), 'base64');
    };

    if (still) {
      fs.writeFileSync(path.resolve(still[1]), await image(still[0]));
      console.log('image écrite : ' + path.resolve(still[1]));
      return;
    }
    const track = silent ? null : wav(await page.evaluate(() => window.promo.wav()));
    if (problems.length) throw new Error(problems.join('\n'));
    if (soundOnly) {
      if (!track) throw new Error('--sound et --silent ne vont pas ensemble.');
      fs.writeFileSync(path.resolve(soundOnly), track);
      console.log('bande-son écrite : ' + path.resolve(soundOnly));
      return;
    }

    fs.mkdirSync(path.dirname(out), { recursive: true });
    let sound = ['-an'];
    if (track) {
      scratch = fs.mkdtempSync(path.join(os.tmpdir(), 'subflip-promo-'));
      fs.writeFileSync(path.join(scratch, 'son.wav'), track);
      // AAC « LC », stéréo : ce que X demande. La vidéo et le son finissent ensemble.
      sound = ['-c:a', 'aac', '-b:a', '192k', '-ar', '48000', '-ac', '2', '-t', String(duration)];
    }
    // Les couleurs sont dites à l'encodeur (BT.709, comme toute vidéo HD) : sans cela elles dérivent un peu.
    const ffmpeg = spawn('ffmpeg', [
      '-hide_banner', '-loglevel', 'error', '-y',
      '-f', 'image2pipe', '-framerate', String(fps), '-c:v', 'png', '-i', '-',
      ...(track ? ['-i', path.join(scratch, 'son.wav'), '-map', '0:v', '-map', '1:a'] : []),
      '-vf', 'scale=in_range=pc:out_range=tv:out_color_matrix=bt709:flags=accurate_rnd+full_chroma_int,format=yuv420p',
      '-c:v', 'libx264', '-profile:v', 'high', '-preset', 'slow', '-crf', '15', '-g', String(fps * 2),
      '-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709', '-color_range', 'tv',
      '-movflags', '+faststart', ...sound, out,
    ], { stdio: ['pipe', 'inherit', 'inherit'] });
    const done = new Promise((resolve, reject) => {
      ffmpeg.on('error', () => reject(new Error('ffmpeg manque : il faut l’installer pour écrire la vidéo.')));
      ffmpeg.on('close', (code) => (code === 0 ? resolve() : reject(new Error('ffmpeg a échoué (code ' + code + ').'))));
    });
    ffmpeg.stdin.on('error', () => {});
    const frames = Math.round(duration * fps);
    for (let i = 0; i < frames; i++) {
      const png = await image(i / fps);
      if (!ffmpeg.stdin.write(png)) await new Promise((resolve) => ffmpeg.stdin.once('drain', resolve));
      if (i % fps === 0) process.stdout.write('\r' + Math.round((100 * i) / frames) + ' %');
    }
    ffmpeg.stdin.end();
    await done;
    if (problems.length) throw new Error(problems.join('\n'));
    const size = (fs.statSync(out).size / 1e6).toFixed(1).replace('.', ',');
    console.log('\rvidéo écrite : ' + out + ' — ' + width + ' × ' + height + ', ' + fps + ' images par seconde, ' +
      String(duration).replace('.', ',') + ' s, ' + (track ? 'avec le son' : 'sans le son') + ', ' + size + ' Mo');
  } finally {
    await browser.close();
    server.close();
    if (scratch) fs.rmSync(scratch, { recursive: true, force: true });
  }
}

main().catch((error) => {
  console.error('ÉCHEC ' + error.message);
  process.exit(1);
});
