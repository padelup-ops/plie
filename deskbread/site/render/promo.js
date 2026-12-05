// Deskbread : rendu de la vidéo promo.  node promo.js fr|en|ja|zh [nom] [adresse] [v]  ->  out/promo-<lang>.mp4 (1200×1200, 30 i/s) ; avec « v » : out/promo-<lang>-v.mp4 (vertical 3:4, 1080×1440).
// Même préparation que render.js (modèle duo.glb, lib/ ; les fichiers du dossier courant sont servis à la page par le script, sans serveur à lancer), plus le dossier fonts/ du site,
// la musique (music6.wav, branche ci-foldboard-video-src) et, pour le japonais et le chinois, npm i @fontsource/noto-sans-jp @fontsource/noto-sans-sc.
// Le son est fabriqué par sound.py à partir des repères de promo.html ; la voix (voice.py) accompagne les versions anglaise (voice/), japonaise (voice-ja/) et chinoise (voice-zh/).
const { chromium } = require('playwright'); const fs = require('fs'); const path = require('path'); const { execFileSync } = require('child_process');
const lang = process.argv[2] || 'fr', name = process.argv[3] || 'Deskbread', url = process.argv[4] || 'deskbread.com', V = process.argv[5] === 'v', FPS = 30;
const H = V ? 1600 : 1200, tag = V ? `${lang}-v` : lang;
const VOICE = { en: 'voice', ja: 'voice-ja', zh: 'voice-zh' };
(async () => {
  const dir = `frames-${tag}`; fs.rmSync(dir, { recursive: true, force: true }); fs.mkdirSync(dir); fs.mkdirSync('out', { recursive: true });
  const b = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const p = await b.newPage({ viewport: { width: 1200, height: H } }); p.on('pageerror', e => console.log('erreur :', e.message));
  await p.route('http://localhost:8766/**', (r) => { const f = path.join(process.cwd(), decodeURIComponent(new URL(r.request().url()).pathname)); return fs.existsSync(f) && fs.statSync(f).isFile() ? r.fulfill({ path: f }) : r.fulfill({ status: 404, body: '' }); });
  await p.goto(`http://localhost:8766/promo.html?lang=${lang}${V ? '&format=v' : ''}&name=${encodeURIComponent(name)}&url=${encodeURIComponent(url)}`);
  await p.waitForFunction(() => window.ready, null, { timeout: 120000 }); await p.evaluate(() => window.ready);
  const film = await p.evaluate(() => window.FILM), dur = film.duration, n = Math.round(dur * FPS);
  fs.writeFileSync('out/cues.json', JSON.stringify(film));
  execFileSync('python3', ['sound.py', 'out/cues.json', `out/sound-${tag}.wav`, ...(VOICE[lang] ? ['--voice', VOICE[lang]] : [])], { stdio: 'inherit' });
  if (process.env.SOUND_ONLY) { await b.close(); return; }
  for (let i = 0; i < n; i++) { await p.evaluate(t => window.frame(t), i / FPS); await p.screenshot({ path: `${dir}/f_${String(i).padStart(4, '0')}.jpg`, type: 'jpeg', quality: 95 }); }
  await b.close();
  execFileSync('ffmpeg', ['-y', '-v', 'error', '-framerate', String(FPS), '-i', `${dir}/f_%04d.jpg`, '-i', `out/sound-${tag}.wav`, '-map', '0:v', '-map', '1:a', ...(V ? ['-vf', 'scale=1080:1440:flags=lanczos'] : []),
    '-af', 'volume=6dB,alimiter=limit=0.8:attack=2:release=60:level=disabled', '-t', String(dur), '-c:v', 'libx264', '-preset', 'slow', '-crf', '17', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', `out/promo-${tag}.mp4`]);
  console.log(tag, 'fini', fs.statSync(`out/promo-${tag}.mp4`).size);
})();
