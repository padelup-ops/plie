// Foldpad : les captures iPad de l'App Store (iPad 13 pouces), sur un iPad dessiné de face (ipad.html).
//
//   node store/tools/ipad.cjs [langues, séparées par des virgules] [dossier de sortie]
//
// Sorties : store/ipad-<langue>-N.png (2048 × 2732), qu'asc_release.py envoie comme captures iPad 13".
// Les mêmes gestes, aux mêmes instants, que les captures de l'iPhone (shots.cjs) ; seule la première change de
// titre (copy.json, langs.<langue>.ipad) : sur iPad il n'y a rien à plier.
const path = require('path'), fs = require('fs');
const { launch, open, COPY, ROOT } = require('./lib.cjs');
const LANGS = process.argv[2] ? process.argv[2].split(',') : Object.keys(COPY.langs);
const OUT = process.argv[3] || path.join(ROOT, 'store');
const ONLY = process.env.SHOTS ? process.env.SHOTS.split(',').map(Number) : null;
const W = 2048, H = 2732;
const SHOTS = [
  { play: 'click', at: 990 },
  { play: null, at: 380 },
  { play: 'scroll', at: 700 },
  { play: 'zoom', at: 1090 },
  { play: 'double', at: 2060 },
];

(async () => {
  fs.mkdirSync(OUT, { recursive: true });
  const browser = await launch();
  for (const lang of LANGS) {
    const { page, L } = await open(browser, null, lang, W, H, 'ipad.html');
    for (let i = 0; i < SHOTS.length; i++) {
      const s = SHOTS[i];
      if (s.play) await page.evaluate(n => { window.stage.demo.look(0, 0.87); window.stage.demo.play(n); }, s.play);
      for (let t = 0; t < s.at; t += 16) await page.clock.runFor(16);
      if (ONLY && !ONLY.includes(i + 1)) continue;
      const shot = i === 0 ? L.ipad.first : L.shots[i];
      await page.evaluate(c => { window.stage.copy(c); window.stage.render(); },
        { eyebrow: 'Foldpad', count: `${i + 1} / ${SHOTS.length}`, title: shot.title, sub: shot.sub, tag: L.ipad.tag, size: L.size || 0.118 });
      const fit = await page.evaluate(() => { const p = document.getElementById('s1'), t = document.getElementById('title'); return { lines: Math.round(p.scrollHeight / parseFloat(getComputedStyle(p).lineHeight)), shrunk: !!t.style.fontSize }; });
      if (fit.lines > 2 || fit.shrunk) console.warn(`à revoir : ipad-${lang}-${i + 1}`, JSON.stringify(fit));
      const file = path.join(OUT, `ipad-${lang}-${i + 1}.png`);
      await page.screenshot({ path: file, clip: { x: 0, y: 0, width: W, height: H } });
      console.log(file, JSON.stringify(await page.evaluate(() => { const s = window.stage.demo.state; return { hover: s.hover, saved: s.saved, scroll: Math.round(s.scroll), zoom: +s.zoom.toFixed(2), sel: s.selected, hint: s.hint }; })));
    }
    await page.close();
  }
  await browser.close();
})();
