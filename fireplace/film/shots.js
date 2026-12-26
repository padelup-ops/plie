// FIREPLACE, le film : ce que chaque plan fait devant la caméra, d'après timeline.json.
//
//   node fireplace/film/shots.js <dossier de sortie> [app|open|end] [densité ou -] [première image] [dernière image]
//
// `app` filme le grand écran de l'app (le mur en haut, le sol en bas) pendant tout le film : les gestes sont de
// vrais événements de pointeur, le reste passe par l'interface que l'app elle-même utilise. `open` et `end` filment
// le petit Duo en trois dimensions de l'écran extérieur.
const fs = require("fs");
const path = require("path");
const { open, FPS } = require("./capture.js");
const T = require("./timeline.json");

const smooth = (u) => u * u * (3 - 2 * u);
function along(keys, t) {
  if (t <= keys[0][0]) return keys[0].slice(1);
  for (let i = 1; i < keys.length; i++) {
    if (t <= keys[i][0]) {
      const a = keys[i - 1], b = keys[i], u = smooth((t - a[0]) / (b[0] - a[0]));
      return a.slice(1).map((v, k) => v + (b[k + 1] - v) * u);
    }
  }
  return keys[keys.length - 1].slice(1);
}

// `first` et `last`, quand ils sont donnés, ne refont que ces images-là : tout ce qui précède est rejoué sans être
// gardé, et comme l'horloge part toujours du même instant, les images refaites se raccordent aux autres.
async function app(out, density, first, last) {
  const S = T.screen, dir = path.join(out, "app");
  if (first === undefined) fs.rmSync(dir, { recursive: true, force: true });
  fs.mkdirSync(dir, { recursive: true });
  const film = await open(S.width, S.height, density || S.density, "");
  const lean = along(T.tilt, T.app.from);
  await film.js(`window.fireplace.setFold(0.5, 0.18); window.fireplace.setLevel(${T.app.start.level});
                 window.fireplace.setPet("${T.app.start.pet}"); window.fireplace.setTilt(${lean[0]}, ${lean[1]});`);
  // Le feu a déjà pris quand le film arrive sur lui.
  for (let i = 0; i < 40; i++) await film.tab.evaluate(() => window.__film.tick(100));
  const frames = Math.round((T.app.to - T.app.from) * FPS);
  const calls = T.calls.map((c) => ({ frame: Math.round((c[0] - T.app.from) * FPS), name: c[1], value: c[2] }));
  const fingers = T.fingers.map((f) => ({ ...f, a: Math.round((f.path[0][0] - T.app.from) * FPS),
                                          b: Math.round((f.path[f.path.length - 1][0] - T.app.from) * FPS) }));
  for (let k = 0; k < frames; k++) {
    const t = T.app.from + k / FPS;
    const tilt = along(T.tilt, t);
    await film.js(`window.fireplace.setTilt(${tilt[0].toFixed(4)}, ${tilt[1].toFixed(4)})`);
    for (const c of calls) if (c.frame === k) await film.js(`window.fireplace.${c.name}(${JSON.stringify(c.value)})`);
    for (const f of fingers) {
      if (k < f.a || k > f.b) continue;
      const [x, y] = along(f.path, t);
      if (k === f.a) { await film.tab.mouse.move(x, y); await film.tab.mouse.down(); }
      else if (k === f.b) { await film.tab.mouse.move(x, y); await film.tab.mouse.up(); }
      else await film.tab.mouse.move(x, y);
    }
    await film.tab.evaluate((ms) => window.__film.tick(ms), 1000 / FPS);
    if (first === undefined || (k >= first && k <= last)) {
      await film.tab.screenshot({ path: path.join(dir, String(k).padStart(4, "0") + ".jpg"), type: "jpeg", quality: 96 });
    }
    if (k % 120 === 0) console.log("app", k, "/", frames);
    if (last !== undefined && k >= last) break;
  }
  const told = await film.js(`JSON.stringify(window.told)`);
  fs.writeFileSync(path.join(dir, "told.json"), told);
  console.log("app", frames, "images ;", told.length < 600 ? told : told.slice(0, 600) + "…", film.errors.join(" | "));
  await film.browser.close();
}

async function duo(out, name, scale) {
  const D = T.duo[name], dir = path.join(out, name);
  fs.rmSync(dir, { recursive: true, force: true });
  fs.mkdirSync(dir, { recursive: true });
  const k = scale || 1;
  const film = await open(1920 * k, 1080 * k, 1, "stage=" + D.stage.join(",") + (D.query ? "&" + D.query : ""));
  // Le téléphone se ferme : l'écran extérieur commence ses dix-sept secondes à cet instant précis.
  await film.js(`window.fireplace.setFold(0.5, 0.18); window.fireplace.setCover(true)`);
  for (let i = 0; i < 150; i++) {
    await film.tab.evaluate(() => window.__film.tick(0));
    if (await film.js(`!!document.querySelector("canvas.under")`)) break;
    await new Promise((r) => setTimeout(r, 200));
  }
  const lead = Math.round(D.cover * 10);
  for (let i = 0; i < lead; i++) await film.tab.evaluate(() => window.__film.tick(100));
  const frames = Math.round((D.to - D.from) * FPS);
  for (let i = 0; i < frames; i++) {
    await film.tab.evaluate((ms) => window.__film.tick(ms), 1000 / FPS);
    await film.tab.screenshot({ path: path.join(dir, String(i).padStart(4, "0") + ".jpg"), type: "jpeg", quality: 96 });
    if (i % 120 === 0) console.log(name, i, "/", frames);
  }
  console.log(name, frames, "images", film.errors.join(" | "));
  await film.browser.close();
}

(async () => {
  const out = path.resolve(process.argv[2]);
  const which = process.argv[3] || "all";
  const size = process.argv[4] && process.argv[4] !== "-" ? parseFloat(process.argv[4]) : null;
  const first = process.argv[5] ? parseInt(process.argv[5], 10) : undefined;
  const last = process.argv[6] ? parseInt(process.argv[6], 10) : undefined;
  if (which === "app" || which === "all") await app(out, size, first, last);
  if (which === "open" || which === "all") await duo(out, "open", size);
  if (which === "end" || which === "all") await duo(out, "end", size);
})();
