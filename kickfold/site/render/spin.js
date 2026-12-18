// Vue à 360° du site : le téléphone debout sur son stand, sous 36 angles (tous les 10°), une image par angle et par couleur.
// « node spin.js » dans le dossier de travail (scene.html, stand3d.js, lib/, duo.glb) écrit out/spin/<couleur>-<00..35>.webp. TEST=1 : quatre vues, pour régler le cadrage.
const { chromium } = require('playwright'); const fs = require('fs'); const path = require('path'); const { execFileSync } = require('child_process');
const N = 36, W = 1080, H = 810, T = [0, 0.047, -0.020], R = 0.60, Y = 0.15, FOV = 15.8, START = 35;
const COLORS = { slate: '535D61', taupe: 'B4A087' };
(async () => {
  fs.mkdirSync('out', { recursive: true }); fs.mkdirSync('spin', { recursive: true });
  const b = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const one = process.env.TEST;
  for (const [cn, c] of Object.entries(COLORS)) {
    if (process.env.ONLY && process.env.ONLY !== cn) continue;
    const p = await b.newPage({ viewport: { width: W, height: H }, deviceScaleFactor: 1 }); p.on('pageerror', e => console.log('erreur :', e.message));
    await p.route('http://localhost:8766/**', (r) => { const f = path.join(process.cwd(), decodeURIComponent(new URL(r.request().url()).pathname)); return fs.existsSync(f) && fs.statSync(f).isFile() ? r.fulfill({ path: f }) : r.fulfill({ status: 404, body: '' }); });
    await p.goto(`http://localhost:8766/scene.html?w=${W}&h=${H}&dpr=2&c=${c}&bg=ECEAE4`); await p.waitForFunction(() => window.ready, null, { timeout: 120000 }); await p.evaluate(() => window.ready);
    const angles = one ? [0, 6, 14, 23] : Array.from({ length: N }, (_, i) => i);
    for (const [k, i] of angles.entries()) {
      const a = (START + i * 360 / N) * Math.PI / 180;
      await p.evaluate(o => window.shot(o), { cam: [R * Math.sin(a) + T[0], Y, R * Math.cos(a) + T[2]], target: T, fov: FOV, lean: 22, open: 1 });
      await p.screenshot({ path: `spin/${cn}_${String(k).padStart(2, '0')}.png` });
    }
    await p.close();
    fs.mkdirSync('out/spin', { recursive: true });
    if (one) { execFileSync('ffmpeg', ['-y', '-v', 'error', '-i', `spin/${cn}_%02d.png`, '-vf', 'scale=540:-1,tile=4x1', '-frames:v', '1', `out/spin-${cn}-test.png`]); continue; }
    let total = 0;
    for (let i = 0; i < N; i++) { const f = `out/spin/${cn}-${String(i).padStart(2, '0')}.webp`;
      execFileSync('ffmpeg', ['-y', '-v', 'error', '-i', `spin/${cn}_${String(i).padStart(2, '0')}.png`, '-q:v', '84', '-compression_level', '6', f]); total += fs.statSync(f).size; }
    console.log(cn, total);
  }
  await b.close();
})();
