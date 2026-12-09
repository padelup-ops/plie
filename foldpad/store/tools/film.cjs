// Foldpad : la vidéo. Le vrai modèle 3D de l'iPhone Duo se plie en équerre, puis joue les gestes de la démonstration
// du site, dans le même ordre, le point de vue se balançant doucement comme sur le site.
//
//   node store/tools/film.cjs <duo.glb> [langue] [sortie.mp4]        (1080 × 1350, 30 images par seconde)
//
// Rien ne tourne en temps réel : ce script avance l'horloge de la page d'une image, photographie, recommence.
// FRAMES=120,300 n'enregistre que ces images-là (en PNG, à côté de la sortie) pour vérifier un instant.
const { spawn } = require('child_process');
const fs = require('fs'), path = require('path');
const { launch, open, ROOT } = require('./lib.cjs');
const MODEL = process.argv[2], LANG = process.argv[3] || 'en', OUT = process.argv[4] || path.join(ROOT, 'store', 'video', `foldpad-${LANG}.mp4`);
if (!MODEL || !fs.existsSync(MODEL)) { console.error('usage : node film.cjs <duo.glb> [langue] [sortie.mp4]'); process.exit(1); }
const W = 1080, H = 1350, FPS = 30, PROBE = process.env.FRAMES ? process.env.FRAMES.split(',').map(Number) : null;
const ease = t => t * t * (3 - 2 * t), clamp01 = t => Math.max(0, Math.min(1, t));

(async () => {
  fs.mkdirSync(path.dirname(OUT), { recursive: true });
  const browser = await launch(), { page, L } = await open(browser, MODEL, LANG, W, H);
  const line = i => ({ caption: L.shots[i].title.join(' '), sub: L.shots[i].sub });
  // Le déroulé : le pli, puis chaque geste avec sa légende.
  const ACTS = [{ fold: true, ...line(0) }, { play: 'click', ...line(1) }, { play: 'scroll', ...line(2) }, { play: 'zoom', ...line(3) }, { play: 'double', ...line(4) }, { play: 'right' }, { end: true }];
  const ff = PROBE ? null : spawn('ffmpeg', ['-y', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', String(FPS), '-c:v', 'mjpeg', '-i', '-', '-c:v', 'libx264', '-preset', 'slow', '-crf', '19', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', OUT], { stdio: ['pipe', 'inherit', 'inherit'] });
  let n = 0, clock = 0, carry = 0;
  const state = { fold: 180, captionAlpha: 0, headAlpha: 0, phoneAlpha: 1, endAlpha: 0 };
  await page.evaluate(([tag]) => window.stage.film({ tag, icon: '/icon/icon-1024.png', fold: 180, view: { dist: 5.2, region: [0.06, 0.15, 0.94, 0.76], anchor: [0.5, 0.5] } }), [L.tag]);
  async function frame(extra = {}) {
    // L'horloge de la page avance d'un trentième de seconde (en millisecondes entières, le reste est reporté).
    carry += 1000 / FPS; const ms = Math.floor(carry); carry -= ms; await page.clock.runFor(ms); clock += 1 / FPS;
    const view = { turn: 0.3 * Math.sin(clock * 0.42 - 0.9), rise: 0.58 + 0.07 * Math.sin(clock * 0.31 + 0.85) };
    await page.evaluate(f => window.stage.film(f), { ...state, ...extra, view });
    if (PROBE) { if (PROBE.includes(n)) await page.screenshot({ path: OUT.replace(/\.mp4$/, `-${n}.png`) }); }
    else if (!ff.stdin.write(await page.screenshot({ type: 'jpeg', quality: 96 }))) await new Promise(r => ff.stdin.once('drain', r));
    n++;
  }
  const playing = () => page.evaluate(() => window.stage.demo.state.playing);
  let shown = null;
  async function caption(act) {                     // l'ancienne légende s'efface, la nouvelle arrive
    if (!act.caption || act.caption === shown) return;
    if (shown) for (let i = 1; i <= 7; i++) { state.captionAlpha = 1 - ease(i / 7); await frame(); }
    shown = act.caption;
    for (let i = 1; i <= 9; i++) { state.captionAlpha = ease(i / 9); await frame(i === 1 ? { caption: act.caption, sub: act.sub } : {}); }
  }
  for (const act of ACTS) {
    if (act.fold) {
      for (let i = 0; i < 12; i++) await frame();
      for (let i = 1; i <= 42; i++) { state.fold = 180 - 85 * ease(i / 42); state.headAlpha = clamp01((i - 14) / 16); await frame(); }
      await caption(act);
      for (let i = 0; i < 52; i++) await frame();
    } else if (act.play) {
      await caption(act);
      await page.evaluate(name => window.stage.demo.play(name), act.play);
      let guard = 0; do { await frame(); } while (await playing() && ++guard < 400);
      for (let i = 0; i < 10; i++) await frame();
    } else if (act.end) {
      for (let i = 1; i <= 12; i++) { state.captionAlpha = 1 - ease(i / 12); state.headAlpha = state.captionAlpha; state.phoneAlpha = 1 - ease(i / 12); await frame(); }
      for (let i = 1; i <= 14; i++) { state.endAlpha = ease(i / 14); await frame(); }
      for (let i = 0; i < 56; i++) await frame();
    }
    console.log(act.play || (act.fold ? 'fold' : 'end'), n);
  }
  if (ff) { ff.stdin.end(); await new Promise(r => ff.on('close', r)); }
  await browser.close();
  console.log(OUT, n, 'images,', (n / FPS).toFixed(1), 's');
})();
