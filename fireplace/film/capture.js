// FIREPLACE, le film : filme la vraie scène de l'app, image par image, dans Chromium.
//
//   node fireplace/film/capture.js <plan> <dossier de sortie> [nom d'un plan seulement]
//
// La page de l'app (Fireplace/Web/index.html) tourne telle quelle. Seule son horloge est remplacée : chaque image
// avance le temps d'un soixantième de seconde exactement, quel que soit le temps qu'il faut pour la dessiner. Les
// gestes (toucher le feu, caresser l'animal, tirer le tapis) passent par de vrais événements de pointeur.
const fs = require("fs");
const path = require("path");
const { chromium } = require("playwright");

const PAGE = path.join(__dirname, "..", "Fireplace", "Web", "index.html");
const FPS = 60;

// L'horloge de la page : le temps n'avance que quand on le dit. La pendule au mur part de 22 h 09 min 36 s.
const CLOCK = `(() => {
  let now = 0; const waiting = [];
  const Real = Date, base = new Real(2026, 11, 24, 22, 9, 36).getTime();
  window.__film = {
    tick(ms) { now += ms; const list = waiting.splice(0); for (const cb of list) cb(now); return now; },
    stage: null, coverT: null, fire: null,
  };
  window.requestAnimationFrame = (cb) => { waiting.push(cb); return waiting.length; };
  performance.now = () => now;
  window.Date = class extends Real {
    constructor(...a) { if (a.length) super(...a); else super(base + now); }
    static now() { return base + now; }
  };
  // L'app fait partir son horloge d'un instant tiré au hasard : ici le hasard est toujours le même.
  let seed = 20261224;
  Math.random = () => { seed = (seed + 0x6D2B79F5) | 0; let r = Math.imul(seed ^ (seed >>> 15), 1 | seed);
                        r = (r + Math.imul(r ^ (r >>> 7), 61 | r)) ^ r; return ((r ^ (r >>> 14)) >>> 0) / 4294967296; };
  window.told = [];
  window.webkit = { messageHandlers: { fire: { postMessage: (m) => window.told.push(m) } } };
})();`;

async function open(width, height, density, query) {
  const browser = await chromium.launch({ args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"] });
  const tab = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: density });
  const errors = [];
  tab.on("console", (m) => { if (m.type() === "error") errors.push(m.text()); });
  tab.on("pageerror", (e) => errors.push(String(e)));
  await tab.addInitScript(CLOCK);
  await tab.goto("file://" + PAGE + "?scale=" + density + (query ? "&" + query : ""));
  await tab.waitForFunction(() => window.fireplace, null, { timeout: 60000 });
  const film = {
    tab, browser, errors, frame: 0,
    js: (code) => tab.evaluate(code),
    // Avance de n images sans rien garder.
    async run(n) { for (let i = 0; i < n; i++) await tab.evaluate((ms) => window.__film.tick(ms), 1000 / FPS); },
    // Avance d'une image et la garde.
    async shoot(dir) {
      await tab.evaluate((ms) => window.__film.tick(ms), 1000 / FPS);
      await tab.screenshot({ path: path.join(dir, String(film.frame).padStart(4, "0") + ".png") });
      film.frame += 1;
    },
    // Un point de l'écran, en points : x depuis le milieu, en largeurs d'écran ; z depuis la charnière vers nous.
    at(x, z) { const U = Math.min(width, height * 0.5 / 0.70); return [width / 2 + x * U, height * 0.5 + z * U]; },
  };
  return film;
}

module.exports = { open, FPS, PAGE };

if (require.main === module) {
  (async () => {
    const plan = require(path.resolve(process.argv[2]));
    const out = path.resolve(process.argv[3]);
    const only = process.argv[4];
    for (const shot of plan.shots) {
      if (only && shot.name !== only) continue;
      const dir = path.join(out, shot.name);
      fs.rmSync(dir, { recursive: true, force: true });
      fs.mkdirSync(dir, { recursive: true });
      const started = Date.now();
      const film = await open(shot.width, shot.height, shot.density, shot.query);
      await shot.play(film, dir);
      await film.browser.close();
      console.log(shot.name, film.frame, "images en", Math.round((Date.now() - started) / 1000), "s", film.errors.length ? "ERREURS " + film.errors.join(" | ") : "");
    }
  })();
}
