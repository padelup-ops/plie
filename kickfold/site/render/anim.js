// Animation du stand : il se clipse au dos de l'iPhone Duo, la béquille s'ouvre, le téléphone se pose, la caméra passe devant.
// Préparation : dossier de travail avec scene.html, stand3d.js, lib/ (three.js) et duo.glb (modèle acheté, hors dépôt). « node anim.js »
const { chromium } = require('playwright'); const fs = require('fs'); const path = require('path'); const { execFileSync } = require('child_process');
const FPS = 30, DUR = 6.0, W = +(process.env.W || 1200), H = +(process.env.H || 800), COLOR = process.env.C || '2438E8', NAME = process.env.NAME || 'stand';
const seg = (t, a, b) => Math.min(1, Math.max(0, (t - a) / (b - a)));
const ease = (x) => x * x * (3 - 2 * x);
const out = (x) => 1 - Math.pow(1 - x, 3);   // arrive vite, ralentit, s'arrête au contact (jamais au-delà : le stand ne traverse pas le dos)
const LEAN = 22, TARGET = [0, 0.054, -0.014];
function frame(t) {
  const snap = out(seg(t, 0.25, 1.0));
  const bounce = 0.0011 * Math.sin(Math.PI * seg(t, 1.0, 1.22));   // petit rebond vers l'extérieur, au moment où il se clipse
  const unfold = ease(seg(t, 1.45, 2.75));
  const orbit = ease(seg(t, 2.9, 5.0));
  const az = (148 - 22 * unfold - 160 * orbit + 3 * seg(t, 5.0, DUR)) * Math.PI / 180;
  const r = 0.50 - 0.02 * unfold, y = 0.16 - 0.03 * orbit;
  return { cam: [r * Math.sin(az), y, r * Math.cos(az) + TARGET[2]], target: TARGET, fov: 24,
    lean: LEAN * unfold, open: Math.min(1, ease(seg(t, 1.35, 2.6))), away: 0.085 * (1 - snap) + bounce, tilt: 22 * (1 - snap) };
}
(async () => {
  fs.mkdirSync('out', { recursive: true }); fs.rmSync('frames', { recursive: true, force: true }); fs.mkdirSync('frames');
  const b = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const p = await b.newPage({ viewport: { width: W, height: H } }); p.on('pageerror', e => console.log('erreur :', e.message));
  await p.route('http://localhost:8766/**', (r) => { const f = path.join(process.cwd(), decodeURIComponent(new URL(r.request().url()).pathname)); return fs.existsSync(f) && fs.statSync(f).isFile() ? r.fulfill({ path: f }) : r.fulfill({ status: 404, body: '' }); });
  await p.goto(`http://localhost:8766/scene.html?w=${W}&h=${H}&c=${COLOR}&bg=${process.env.BG || 'ECEAE4'}`); await p.waitForFunction(() => window.ready, null, { timeout: 120000 }); await p.evaluate(() => window.ready);
  const only = process.env.ONLY ? process.env.ONLY.split(',').map(Number) : null;
  const n = Math.round(DUR * FPS);
  for (let i = 0; i < n; i++) {
    if (only && !only.includes(i)) continue;
    await p.evaluate(o => window.shot(o), frame(i / FPS));
    await p.screenshot({ path: `frames/f_${String(i).padStart(3, '0')}.png` });
  }
  await b.close();
  if (only) return;
  execFileSync('ffmpeg', ['-y', '-v', 'error', '-framerate', String(FPS), '-i', 'frames/f_%03d.png', '-c:v', 'libx264', '-preset', 'slow', '-crf', '21', '-pix_fmt', 'yuv420p', '-color_primaries', 'bt709', '-color_trc', 'bt709', '-colorspace', 'bt709', '-movflags', '+faststart', '-an', `out/${NAME}.mp4`]);
  execFileSync('ffmpeg', ['-y', '-v', 'error', '-i', `frames/f_${String(n - 1).padStart(3, '0')}.png`, '-q:v', '3', `out/${NAME}.jpg`]);
  console.log(fs.statSync(`out/${NAME}.mp4`).size);
})();
