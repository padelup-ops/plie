// Foldpad : les captures de l'App Store, sur le vrai modèle 3D de l'iPhone Duo plié en équerre.
//
//   node store/tools/shots.cjs <duo.glb> [langues, séparées par des virgules] [dossier de sortie]
//
// Le modèle (duo.glb) a été acheté : il n'est pas dans ce dépôt et ne doit pas être publié. On le passe en argument.
// Sorties : store/duo-<langue>-N.png (2007 × 2853, iPhone Duo) et store/<langue>-N.png (1290 × 2796, iPhone 6,7").
// L'écran du téléphone est la démonstration du site (site/public/assets/demo.js), qui joue ses gestes sur une
// horloge tenue par ce script : chaque capture tombe au même instant du geste, à chaque fois.
const fs = require('fs'), path = require('path');
const { launch, open, COPY, ROOT } = require('./lib.cjs');
const MODEL = process.argv[2], OUT = process.argv[4] || path.join(ROOT, 'store');
const LANGS = process.argv[3] ? process.argv[3].split(',') : Object.keys(COPY.langs);
const ONLY = process.env.SHOTS ? process.env.SHOTS.split(',').map(Number) : null;
const SIZES = (process.env.SIZES || 'duo,phone').split(',').map(k => ({ duo: ['duo-', 2007, 2853], phone: ['', 1290, 2796] })[k]);
if (!MODEL || !fs.existsSync(MODEL)) { console.error('usage : node shots.cjs <duo.glb> [langues] [sortie]'); process.exit(1); }

// Les cinq captures : le geste joué, l'instant (en millisecondes depuis le début du geste), et le point de vue.
const SHOTS = [
  { play: 'click', at: 990, view: { turn: -0.34, rise: 0.52, dist: 5.2 } },   // sur l'iPhone 6,7", plus haut que large, on regarde d'un peu plus haut (TALL)
  { play: null, at: 380, view: { turn: 0.3, rise: 0.6, dist: 5.2 } },                 // la suite du même geste : le tap
  { play: 'scroll', at: 700, view: { turn: -0.12, rise: 0.82, dist: 5.4 } },
  { play: 'zoom', at: 1090, view: { turn: 0.36, rise: 0.5, dist: 5.2 } },
  { play: 'double', at: 2060, view: { turn: -0.26, rise: 0.66, dist: 5.2 } },
];
const REGION = { 2007: [0.05, 0.305, 0.95, 0.875], 1290: [0.045, 0.27, 0.955, 0.85] }, TALL = { rise: 0.3, dist: -1.2 };

(async () => {
  fs.mkdirSync(OUT, { recursive: true });
  const browser = await launch();
  for (const lang of LANGS) {
    const { page, L } = await open(browser, MODEL, lang, 2007, 2853);
    for (let i = 0; i < SHOTS.length; i++) {
      const s = SHOTS[i];
      if (s.play) { await page.evaluate(n => { window.stage.demo.look(0, 0.87); window.stage.demo.play(n); }, s.play); }
      for (let t = 0; t < s.at; t += 16) await page.clock.runFor(16);
      if (ONLY && !ONLY.includes(i + 1)) continue;
      for (const [prefix, w, h] of SIZES) {
        await page.setViewportSize({ width: w, height: h });
        await page.evaluate(([w, h, view, region, c]) => { const st = window.stage; st.resize(w, h); Object.assign(st.view, view, { region }); st.copy(c); st.render(); },
          [w, h, w === 1290 ? { ...s.view, rise: s.view.rise + TALL.rise, dist: s.view.dist + TALL.dist } : s.view, REGION[w], { lang, eyebrow: 'Foldpad', count: `${i + 1} / ${SHOTS.length}`, title: L.shots[i].title, sub: L.shots[i].sub, tag: L.tag, size: w === 1290 ? L.sizePhone || 0.15 : L.size || 0.118 }]);
        // Une légende qui déborde (plus de deux lignes sur le Duo, de trois sur l'iPhone) ou un titre réduit : on le dit.
        const fit = await page.evaluate(() => { const p = document.getElementById('s1'), t = document.getElementById('title'); return { lines: Math.round(p.scrollHeight / parseFloat(getComputedStyle(p).lineHeight)), shrunk: !!t.style.fontSize }; });
        if (fit.lines > (w === 1290 ? 3 : 2) || fit.shrunk) console.warn(`à revoir : ${prefix}${lang}-${i + 1}`, JSON.stringify(fit));
        const file = path.join(OUT, `${prefix}${lang}-${i + 1}.png`);
        await page.screenshot({ path: file, clip: { x: 0, y: 0, width: w, height: h } });
        console.log(file, JSON.stringify(await page.evaluate(() => { const s = window.stage.demo.state; return { hover: s.hover, saved: s.saved, scroll: Math.round(s.scroll), zoom: +s.zoom.toFixed(2), sel: s.selected, hint: s.hint }; })));
      }
    }
    await page.close();
  }
  await browser.close();
})();
