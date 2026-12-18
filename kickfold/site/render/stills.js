// Images fixes du site : stand replié, déplié (de dos) et téléphone debout (de face), dans chaque couleur.
const { chromium } = require('playwright'); const fs = require('fs'); const path = require('path'); const { execFileSync } = require('child_process');
const S = +(process.env.S || 900), T = [0, 0.054, -0.014];
const cam = (az, r, y) => { const a = az * Math.PI / 180; return [r * Math.sin(a), y, r * Math.cos(a) + T[2]]; };
const SHOTS = {
  closed: { cam: cam(150, 0.56, 0.13).map((v, i) => v + [0.010, 0, 0][i]), target: [0.010, 0.056, -0.004], fov: 21, lean: 0, open: 0 },
  open: { cam: cam(128, 0.54, 0.15), target: T, fov: 21, lean: 22, open: 1 },
  front: { cam: [0.42, 0.11, 0.32], target: [0.008, 0.050, -0.02], fov: 21, lean: 22, open: 1 },
};
const COLORS = { slate: '535D61', taupe: 'B4A087' };
(async () => {
  fs.mkdirSync('stills', { recursive: true });
  const b = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  for (const [cn, c] of Object.entries(COLORS)) {
    const p = await b.newPage({ viewport: { width: S, height: S }, deviceScaleFactor: 1 }); p.on('pageerror', e => console.log('erreur :', e.message));
    await p.route('http://localhost:8766/**', (r) => { const f = path.join(process.cwd(), decodeURIComponent(new URL(r.request().url()).pathname)); return fs.existsSync(f) && fs.statSync(f).isFile() ? r.fulfill({ path: f }) : r.fulfill({ status: 404, body: '' }); });
    await p.goto(`http://localhost:8766/scene.html?w=${S}&h=${S}&c=${c}&bg=ECEAE4`); await p.waitForFunction(() => window.ready, null, { timeout: 120000 }); await p.evaluate(() => window.ready);
    for (const [n, o] of Object.entries(SHOTS)) {
      await p.evaluate(o => window.shot(o), o); await p.screenshot({ path: `stills/${n}-${cn}.png` });
      execFileSync('ffmpeg', ['-y', '-v', 'error', '-i', `stills/${n}-${cn}.png`, '-q:v', '3', `stills/${n}-${cn}.jpg`]);
    }
    await p.close();
  }
  await b.close();
})();
