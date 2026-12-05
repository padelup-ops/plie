// Rendus 3D de Deskbread : les clips du testeur (sans patin, puis avec, dans chaque couleur), les loupes et les vues fixes.
//
// Préparation (le modèle acheté n'est pas dans ce dossier, pour ne pas le rendre téléchargeable) :
//   1. dans un dossier de travail, copier scene.html, scene3d.js, ce script, le dossier clapet/tools/video/render/lib
//      et le fichier duo.glb de la branche ci-foldboard-video-src ;
//   2. y lancer « node render.js » (Playwright et ffmpeg requis ; le script sert lui-même les fichiers à la page) ;
//      ONLY=noel node render.js ne refait que les clips et la loupe des couleurs nommées, sans les vues fixes ;
//   3. copier le contenu de out/ dans deskbread/site/src/media/ (og-base.png va dans deskbread/site/render/).
const { chromium } = require('playwright'); const fs = require('fs'); const path = require('path'); const { execFileSync } = require('child_process');
const FPS = 30, FRAMES = 42;
const DEMO = { cam: [0.19, 0.05, 0.20], target: [0.004, 0.003, -0.047], fov: 20.5 };
const ease = (x) => x * x * (3 - 2 * x);
const seg = (t, a, b) => Math.min(1, Math.max(0, (t - a) / (b - a)));
// Le coin descend, rebondit, tient, puis le téléphone retombe sur son appui.
function rock(t) {
  if (t < 0.26) return seg(t, 0.10, 0.26) ** 2;
  if (t < 0.34) return 1 - 0.14 * Math.sin(Math.PI * seg(t, 0.26, 0.42));
  if (t < 0.42) return 1 - 0.14 * Math.sin(Math.PI * seg(t, 0.26, 0.42));
  if (t < 0.62) return 1;
  if (t < 0.94) return 1 - seg(t, 0.62, 0.94) ** 2;
  if (t < 1.12) return 0.10 * Math.sin(Math.PI * seg(t, 0.94, 1.12));
  return 0;
}
const ring = (t) => (t < 0.04 || t > 0.6 ? null : ease(seg(t, 0.04, 0.6)));
(async () => {
  fs.mkdirSync('out', { recursive: true }); fs.mkdirSync('frames', { recursive: true });
  const b = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const open = async (w, h, dpr = 1) => { const p = await b.newPage({ viewport: { width: w, height: h } }); p.on('pageerror', e => console.log('erreur :', e.message));
    await p.route('http://localhost:8766/**', (r) => { const f = path.join(process.cwd(), decodeURIComponent(new URL(r.request().url()).pathname)); return fs.existsSync(f) && fs.statSync(f).isFile() ? r.fulfill({ path: f }) : r.fulfill({ status: 404, body: '' }); });
    await p.goto(`http://localhost:8766/scene.html?w=${w}&h=${h}&dpr=${dpr}`); await p.waitForFunction(() => window.ready, null, { timeout: 120000 }); await p.evaluate(() => window.ready); return p; };
  const ONLY = process.env.ONLY ? process.env.ONLY.split(',') : null;
  const NAMES = ONLY || ['black', 'chalk', 'cobalt', 'citron', 'coral', 'forest', 'noel'];
  let p = await open(1200, 640);
  for (const clip of [...(ONLY ? [] : ['rock']), ...NAMES.map(c => 'steady-' + c)]) {
    for (let i = 0; i < FRAMES; i++) {
      const t = i / FPS;
      const o = clip === 'rock' ? { ...DEMO, pose: 'rest', rock: rock(t), ring: ring(t) } : { ...DEMO, pose: 'foot', foot: { color: clip.slice(7), spin: -50 }, ring: ring(t) };
      await p.evaluate(o => window.shot(o), o);
      await p.screenshot({ path: `frames/${clip}_${String(i).padStart(3, '0')}.png` });
    }
    execFileSync('ffmpeg', ['-y', '-v', 'error', '-framerate', String(FPS), '-i', `frames/${clip}_%03d.png`, '-c:v', 'libx264', '-preset', 'slow', '-crf', '20', '-pix_fmt', 'yuv420p', '-color_primaries', 'bt709', '-color_trc', 'bt709', '-colorspace', 'bt709', '-movflags', '+faststart', '-an', `out/${clip}.mp4`]);
    execFileSync('ffmpeg', ['-y', '-v', 'error', '-i', `out/${clip}.mp4`, '-frames:v', '1', '-q:v', '3', `out/${clip}.jpg`]);
    console.log(clip, 'ok');
  }
  await p.close();
  if (!ONLY) {
  p = await open(800, 600, 1.5);
  const stills = {
    bump: { cam: [0.17, 0.05, -0.19], target: [0.035, 0.092, 0.0], fov: 19, pose: 'stand', ground: false },
    back: { cam: [0.10, 0.10, -0.30], target: [0.012, 0.056, 0], fov: 25, pose: 'stand', foot: { color: 'cobalt', spin: 0 }, ground: false },
    detail: { cam: [0.20, 0.03, 0.115], target: [0.06, 0.002, -0.02], fov: 15, pose: 'foot', foot: { color: 'coral', spin: -50 } },
  };
  for (const [n, o] of Object.entries(stills)) { await p.evaluate(o => window.shot(o), o); await p.screenshot({ path: `out/${n}.jpg`, type: 'jpeg', quality: 84 }); }
  await p.close();
  }
  // La loupe du testeur : le patin en gros plan sous le coin du téléphone, dans chaque couleur.
  p = await open(480, 480);
  for (const c of NAMES) { await p.evaluate(o => window.shot(o), { cam: [0.165, 0.02, 0.085], target: [0.0665, 0.0022, -0.0155], fov: 8.5, pose: 'foot', foot: { color: c, spin: -50 } }); await p.screenshot({ path: `out/loupe-${c}.jpg`, type: 'jpeg', quality: 84 }); }
  await p.close();
  if (!ONLY) {
  p = await open(1200, 420);
  await p.evaluate(o => window.shot(o), { cam: [0, 0.022, 0.13], target: [0, 0.0036, 0], fov: 12.5, pose: 'none', loose: NAMES.filter(c => c !== 'noel').map((c, i) => ({ color: c, x: -0.035 + i * 0.014, z: 0, spin: 180 })) });
  await p.screenshot({ path: 'out/colors.jpg', type: 'jpeg', quality: 86 });
  await p.evaluate(o => window.shot(o), { cam: [0.19, 0.05, 0.20], target: [0.004, 0.012, -0.047], fov: 15.5, pose: 'foot', foot: { color: 'citron', spin: -50 } });
  await p.screenshot({ path: 'out/og-base.png' });
  }
  await b.close();
  console.log(fs.readdirSync('out').map(f => f + ' ' + fs.statSync('out/' + f).size).join('\n'));
})();
