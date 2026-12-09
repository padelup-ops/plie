// Foldpad : les deux vidéos de la fiche App Store (« creative assets », iOS 27), sur le vrai modèle 3D du Duo.
//
//   node store/tools/header.cjs <duo.glb> [langues] [header,search]
//   -> store/creative/<langue de la fiche>/header.mp4   (21:9, 3840 × 1646)
//      store/creative/<langue de la fiche>/search.mp4   (3:2, 2400 × 1600)
//
// Ce qu'Apple demande : une boucle muette de 12 s, sans saut entre la dernière image et la première, dont
// n'importe quelle image peut servir d'affiche (le titre reste donc à l'écran du début à la fin). Dans l'en-tête,
// seul le centre (1646 × 661) est montré sur tous les appareils : le titre et le téléphone y tiennent.
// La boucle : un doigt amène le curseur sur le bouton, deux doigts font défiler puis reviennent, on pince puis on
// relâche, le doigt ramène le curseur à son point de départ (les gestes « hover » et « rest » de la démonstration). Rien n'est cliqué : la page finit comme elle a commencé.
// FRAMES=0,90 n'enregistre que ces images (en PNG, entières) pour vérifier.
const { spawn } = require('child_process');
const fs = require('fs'), path = require('path');
const { launch, open, COPY, ROOT } = require('./lib.cjs');
const MODEL = process.argv[2];
const LANGS = process.argv[3] ? process.argv[3].split(',') : Object.keys(COPY.langs);
const KINDS = (process.argv[4] || 'header,search').split(',');
if (!MODEL || !fs.existsSync(MODEL)) { console.error('usage : node header.cjs <duo.glb> [langues] [header,search]'); process.exit(1); }
const PROBE = process.env.FRAMES ? process.env.FRAMES.split(',').map(Number) : null;
const OUT = process.env.OUT || path.join(ROOT, 'store', 'creative');
const LOCALE = { en: 'en-US', fr: 'fr-FR', de: 'de-DE', es: 'es-ES', it: 'it', nl: 'nl-NL', pt: 'pt-BR', ja: 'ja', ko: 'ko', 'zh-Hans': 'zh-Hans', 'zh-Hant': 'zh-Hant' };
const FPS = 30, N = 12 * FPS, TAU = Math.PI * 2;
const ease = t => t * t * (3 - 2 * t);

// La mise en page de chaque format : la taille, la boîte du texte, celle de la toile 3D (le téléphone), la grille.
const LAYOUT = {
  header: { w: 3840, h: 1646, cx: 1097, cw: 900, cy: 823, ts: 176, es: 27, dot: 64, gl: [2010, 492, 733, 662], turn: -0.3, rise: 0.56 },
  search: { w: 2400, h: 1600, cx: 170, cw: 1000, cy: 800, ts: 190, es: 30, dot: 60, mask: '78% 80%', gl: [1210, 340, 1040, 920], turn: -0.3, rise: 0.56 },
};

(async () => {
  const browser = await launch();
  for (const lang of LANGS) for (const kind of KINDS) {
    const o = LAYOUT[kind], { page, L } = await open(browser, MODEL, lang, o.w, o.h);
    const view = t => ({ dist: 5.2, region: [0.01, 0.01, 0.99, 0.99], anchor: [0.5, 0.5], turn: o.turn + 0.07 * Math.sin(TAU * t / 12), rise: o.rise + 0.035 * Math.sin(TAU * t / 6 + 1) });
    const fit = await page.evaluate(([o, title, tag, view]) => window.stage.banner({ ...o, title, tag, view }), [o, L.shots[0].title, L.tag, view(0)]);
    // Avant la première image : le curseur à son point de départ, le pavé au repos.
    const playing = () => page.evaluate(() => window.stage.demo.state.playing);
    const calm = () => page.evaluate(() => window.stage.demo.look(0, 0.87));   // et pas de geste joué d'office
    await page.evaluate(() => window.stage.demo.play('rest'));
    do { await page.clock.runFor(33); } while (await playing());
    await calm(); await page.clock.runFor(1500);
    const s0 = await page.evaluate(() => window.stage.demo.state);

    const dir = path.join(OUT, LOCALE[lang]), file = path.join(dir, kind + '.mp4'), bg = path.join(dir, `.${kind}-fond.png`);
    fs.mkdirSync(dir, { recursive: true });
    let ff = null, carry = 0;
    const [gx, gy, gw, gh] = o.gl;
    for (let i = 0; i < N; i++) {
      // Le geste de cette image.
      const cue = { 14: 'hover', 70: 'scroll', 196: 'zoom', 290: 'rest' }[i];
      if (cue) await page.evaluate(name => window.stage.demo.play(name), cue);
      if (i > 300 && !(await playing())) await calm();
      await page.evaluate(v => { Object.assign(window.stage.view, v); window.stage.render(); }, view(i / FPS));
      if (process.env.TRACE && i % 10 === 0) console.log(i, JSON.stringify(await page.evaluate(() => { const s = window.stage.demo.state; return [s.playing, Math.round(s.scroll), s.zoom, s.hover, Math.round(s.cursor.x), Math.round(s.cursor.y)]; })));
      if (PROBE) { if (PROBE.includes(i)) await page.screenshot({ path: path.join(dir, `${kind}-${i}.png`) }); }
      else {
        if (i === 0) {
          await page.screenshot({ path: bg });
          ff = spawn('ffmpeg', ['-y', '-loglevel', 'error', '-loop', '1', '-framerate', String(FPS), '-i', bg, '-f', 'image2pipe', '-framerate', String(FPS), '-c:v', 'png', '-i', '-',
            '-filter_complex', `[0][1]overlay=${gx}:${gy}:shortest=1,format=yuv420p`, '-frames:v', String(N), '-an', '-c:v', 'libx264', '-preset', 'slow', '-crf', '17', '-movflags', '+faststart', file], { stdio: ['pipe', 'inherit', 'inherit'] });
        }
        if (!ff.stdin.write(await page.screenshot({ clip: { x: gx, y: gy, width: gw, height: gh } }))) await new Promise(r => ff.stdin.once('drain', r));
      }
      // L'horloge de la page avance d'un trentième de seconde.
      carry += 1000 / FPS; const ms = Math.floor(carry); carry -= ms; await page.clock.runFor(ms);
    }
    const s1 = await page.evaluate(() => window.stage.demo.state);
    if (ff) { ff.stdin.end(); await new Promise(r => ff.on('close', r)); fs.unlinkSync(bg); }
    // La boucle se referme-t-elle ? Le curseur, le défilement et le zoom doivent être revenus au départ.
    const drift = Math.hypot(s1.cursor.x - s0.cursor.x, s1.cursor.y - s0.cursor.y);
    const closed = drift < 0.6 && Math.abs(s1.scroll - s0.scroll) < 0.5 && s1.zoom === s0.zoom && !s1.playing && s1.saved === s0.saved && s1.hover === s0.hover;
    console.log(`${closed ? 'ok    ' : 'À REVOIR'} ${LOCALE[lang]}/${kind}`, JSON.stringify({ titre: Math.round(fit.titleSize), ecart: +drift.toFixed(2), scroll: s1.scroll, zoom: s1.zoom, survol: s1.hover }));
    await page.close();
  }
  await browser.close();
})();
