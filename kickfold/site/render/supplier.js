// Images de la fiche technique fournisseur (fond blanc, 1000 × 700) : « node supplier.js » dans le dossier de travail, puis copier supplier-img/*.jpg dans kickfold/supplier/img/.
const { chromium } = require('playwright'); const fs = require('fs'); const path = require('path'); const { execFileSync } = require('child_process');
const back = { cam: [0.26, 0.15, -0.43], target: [0, 0.054, -0.014], fov: 21, lean: 22 };
const SHOTS = {
  closed: ['535D61', { cam: [0.29, 0.13, -0.47], target: [0.01, 0.056, -0.004], fov: 21, lean: 0, open: 0 }],
  open: ['535D61', { ...back, open: 1 }],
  half: ['535D61', { ...back, open: 0.5 }],
  side: ['535D61', { cam: [0.5, 0.06, -0.02], target: [0.04, 0.052, -0.02], fov: 17, lean: 22, open: 1 }],
  front: ['535D61', { cam: [0.42, 0.11, 0.32], target: [0.008, 0.050, -0.02], fov: 21, lean: 22, open: 1 }],
  'open-taupe': ['B4A087', { ...back, open: 1 }],
};
(async () => {
  fs.mkdirSync('supplier-img', { recursive: true });
  const b = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const pages = {};
  for (const [n, [c, o]] of Object.entries(SHOTS)) {
    if (!pages[c]) {
      const p = pages[c] = await b.newPage({ viewport: { width: 1000, height: 700 } }); p.on('pageerror', e => console.log('erreur :', e.message));
      await p.route('http://localhost:8766/**', (r) => { const f = path.join(process.cwd(), decodeURIComponent(new URL(r.request().url()).pathname)); return fs.existsSync(f) && fs.statSync(f).isFile() ? r.fulfill({ path: f }) : r.fulfill({ status: 404, body: '' }); });
      await p.goto(`http://localhost:8766/scene.html?w=1000&h=700&c=${c}&bg=FFFFFF`); await p.waitForFunction(() => window.ready, null, { timeout: 120000 }); await p.evaluate(() => window.ready);
    }
    await pages[c].evaluate(o => window.shot(o), o); await pages[c].screenshot({ path: `supplier-img/${n}.png` });
    execFileSync('ffmpeg', ['-y', '-v', 'error', '-i', `supplier-img/${n}.png`, '-q:v', '3', `supplier-img/${n}.jpg`]);
  }
  await b.close();
})();
