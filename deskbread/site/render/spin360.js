// Vue 360° du site : chaque patin, seul, sous 36 angles (tous les 10°), assemblés en une planche 6 × 6 par couleur.
// Même préparation que render.js ; « node spin360.js » écrit out/spin-<couleur>.webp (ONLY=noel pour une seule couleur).
const { chromium } = require('playwright'); const fs = require('fs'); const path = require('path'); const { execFileSync } = require('child_process');
const N = 36, SIZE = 360, OUT = 480, VIEW = { cam: [0, 0.034, 0.078], target: [0, 0.0026, 0], fov: 10.5, pose: 'none' };
(async () => {
  fs.mkdirSync('out', { recursive: true }); fs.mkdirSync('frames', { recursive: true });
  const b = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const p = await b.newPage({ viewport: { width: SIZE, height: SIZE } }); p.on('pageerror', e => console.log('erreur :', e.message));
  await p.route('http://localhost:8766/**', (r) => { const f = path.join(process.cwd(), decodeURIComponent(new URL(r.request().url()).pathname)); return fs.existsSync(f) && fs.statSync(f).isFile() ? r.fulfill({ path: f }) : r.fulfill({ status: 404, body: '' }); });
  await p.goto(`http://localhost:8766/scene.html?w=${SIZE}&h=${SIZE}&dpr=2`); await p.waitForFunction(() => window.ready, null, { timeout: 120000 }); await p.evaluate(() => window.ready);
  const NAMES = process.env.ONLY ? process.env.ONLY.split(',') : ['noel', 'black', 'chalk', 'cobalt', 'citron', 'coral', 'forest'];
  const one = process.env.TEST;   // TEST=1 : quatre vues seulement, pour régler le cadrage
  for (const c of NAMES) {
    const angles = one ? [180, 135, 90, 0] : Array.from({ length: N }, (_, i) => 180 - i * (360 / N));   // vue 0 : le visage de face
    for (const [i, a] of angles.entries()) {
      await p.evaluate(o => window.shot(o), { ...VIEW, loose: [{ color: c, x: 0, z: 0, spin: a }] });
      await p.screenshot({ path: `frames/spin-${c}_${String(i).padStart(2, '0')}.png` });
    }
    const cols = one ? 4 : 6;
    execFileSync('ffmpeg', ['-y', '-v', 'error', '-i', `frames/spin-${c}_%02d.png`, '-vf', `scale=${OUT}:${OUT}:flags=lanczos,tile=${cols}x${one ? 1 : N / cols}`, '-frames:v', '1', '-q:v', '80', '-compression_level', '6', `out/spin-${c}.webp`]);
    console.log(c, fs.statSync(`out/spin-${c}.webp`).size);
  }
  await b.close();
})();
