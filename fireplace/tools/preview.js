// FIREPLACE : dessine la scène dans Chromium et en garde une image, pour vérifier le rendu sans iPhone.
//
//   node fireplace/tools/preview.js sortie.png [largeur] [hauteur] [paramètres, ex. "t=12&cat=1"] [densité]
//
// Par défaut : l'écran de l'iPhone Duo ouvert et tenu debout (535 x 760 points), 2 pixels par point.
const path = require("path");
const { chromium } = require("playwright");

(async () => {
  const out = process.argv[2] || "preview.png";
  const width = parseInt(process.argv[3] || "535", 10);
  const height = parseInt(process.argv[4] || "760", 10);
  const query = process.argv[5] || "t=12";
  const density = parseFloat(process.argv[6] || "2");
  const page = path.join(__dirname, "..", "Fireplace", "Web", "index.html");
  const browser = await chromium.launch({ args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"] });
  const tab = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: density });
  const errors = [];
  tab.on("console", (m) => { if (m.type() === "error") errors.push(m.text()); });
  tab.on("pageerror", (e) => errors.push(String(e)));
  await tab.goto("file://" + page + "?still=1&scale=" + density + "&" + query);
  // L'écran extérieur charge son modèle 3D : on l'attend (ou son abandon), puis on laisse passer quelques images.
  await tab.waitForFunction(() => !window.duoCover || window.duoCover.state !== "loading", null, { timeout: 60000 });
  await tab.waitForTimeout(1500);
  const engine = await tab.evaluate(() => window.duoCover ? window.duoCover.state + (window.duoCover.how ? ", textures par " + window.duoCover.how : "") + (window.duoCover.error ? " (" + window.duoCover.error + ")" : "") : "absent");
  if (query.includes("cover")) console.log("écran extérieur :", engine);
  await tab.screenshot({ path: out });
  await browser.close();
  if (errors.length) { console.error(errors.join("\n")); process.exit(1); }
  console.log("ok", out);
})();
