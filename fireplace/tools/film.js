// FIREPLACE : filme l'écran extérieur (le petit Duo qui s'ouvre) image par image, avec ses mots, pour le voir
// bouger sans iPhone. Les mots sont posés ici en HTML, à l'image de ceux de Cover.swift.
//
//   node fireplace/tools/film.js <dossier des images> [secondes=17] [images par seconde=15] [langue=fr] [densité=2] [police.woff2]
//   ffmpeg -framerate 15 -i <dossier>/%04d.png -pix_fmt yuv420p film.mp4
const path = require("path");
const fs = require("fs");
const { chromium } = require("playwright");

const TEXT = {
  fr: { title: "Ouvrez votre iPhone Duo",
        message: "À moitié plié, posé sur la table. Le mur s'allume, le chat s'installe, le calme revient.",
        whisper: "Touchez l'écran : le feu répond.",
        thanks: "Merci de me soutenir en achetant l'application.", price: "Fireplace+ · 0,99 €" },
  en: { title: "Open your iPhone Duo",
        message: "Half folded, resting on the table. The wall lights up, the cat settles in, the quiet comes back.",
        whisper: "Tap the screen: the fire answers.",
        thanks: "Thank you for supporting me by buying the app.", price: "Fireplace+ · $0.99" },
};

(async () => {
  const out = process.argv[2] || "film";
  const seconds = parseFloat(process.argv[3] || "17");
  const fps = parseFloat(process.argv[4] || "15");
  const t = TEXT[process.argv[5] || "fr"];
  const density = parseFloat(process.argv[6] || "2");
  const width = 402, height = 874;
  fs.mkdirSync(out, { recursive: true });
  const page = path.join(__dirname, "..", "Fireplace", "Web", "index.html");
  const browser = await chromium.launch({ args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"] });
  const tab = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: density });
  const errors = [];
  tab.on("console", (m) => { if (m.type() === "error") errors.push(m.text()); });
  tab.on("pageerror", (e) => errors.push(String(e)));
  await tab.goto("file://" + page + "?still=1&scale=" + density + "&cover=1&ct=0&t=40");
  // Les mots s'empilent comme dans Cover.swift : rien n'est posé à une hauteur fixe sous la place du petit Duo.
  const serif = process.argv[7];   // un fichier de police à empattements (.woff2), à défaut de celle du système
  const face = serif ? `@font-face { font-family: "Cover Serif"; src: url("file://${path.resolve(serif)}"); font-weight: 100 900; }` : "";
  await tab.addStyleTag({ content: face + `
    #words { position: fixed; inset: 0; pointer-events: none; color: #faf0e3; text-align: center; box-sizing: border-box;
             display: flex; flex-direction: column; align-items: center; padding: ${Math.round(height * 0.545)}px 28px 24px;
             font-family: "Cover Serif", "New York", "Iowan Old Style", "Noto Serif", "DejaVu Serif", Georgia, serif;
             background: linear-gradient(to bottom, rgba(11,7,6,0) 42%, rgba(11,7,6,0.50) 64%, rgba(11,7,6,0.82) 100%); }
    #kicker { font: 600 11px "Helvetica Neue", "DejaVu Sans", sans-serif; letter-spacing: 4.2px; color: #ff8f3d; margin-bottom: 12px; }
    #title { font-size: 30px; line-height: 36px; margin-bottom: 12px; white-space: nowrap; }
    #message { font-size: 16px; line-height: 23px; max-width: 320px; }
    #gap { flex: 1; }
    #whisper { font-size: 13px; font-style: italic; margin-bottom: 16px; }
    #thanks { font-size: 14px; font-style: italic; margin-bottom: 7px; }
    #price { font: 600 13px "Helvetica Neue", "DejaVu Sans", sans-serif; color: #ff8f3d; }` });
  await tab.evaluate((t) => {
    const words = document.createElement("div");
    words.id = "words";
    words.innerHTML = `<div id="kicker">FIREPLACE</div><div id="title">${t.title}</div><div id="message">${t.message}</div>` +
                      `<div id="gap"></div><div id="whisper">${t.whisper}</div><div id="thanks">${t.thanks}</div><div id="price">${t.price}</div>`;
    document.body.appendChild(words);
    return document.fonts.ready;
  }, t);
  await tab.waitForTimeout(500);
  await tab.waitForFunction(() => !window.duoCover || window.duoCover.state !== "loading", null, { timeout: 60000 });
  console.log("écran extérieur :", await tab.evaluate(() => window.duoCover ? window.duoCover.state + " " + (window.duoCover.error || "") : "absent"));
  const smooth = (a, b, x) => { const k = Math.min(1, Math.max(0, (x - a) / (b - a))); return k * k * (3 - 2 * k); };
  const frames = Math.round(seconds * fps);
  for (let i = 0; i < frames; i++) {
    const at = i / fps;
    await tab.evaluate(({ at, lit, rise }) => {
      window.fireplace.still(40 + at, 1, at);
      const set = (id, alpha, k) => {
        const e = document.getElementById(id);
        e.style.opacity = alpha * k;
        e.style.transform = "translateY(" + (14 * (1 - k)) + "px)";
      };
      set("kicker", 0.62 + 0.33 * lit, rise[0]);
      set("title", 0.80 + 0.20 * lit, rise[1]);
      document.getElementById("title").style.textShadow = "0 0 18px rgba(255,143,61," + (0.5 * lit) + ")";
      set("message", 0.56 + 0.16 * lit, rise[2]);
      set("whisper", 0.50, rise[3]);
      set("thanks", 0.80, rise[4]);
      set("price", 1, rise[4]);
      return new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done)));
    }, { at, lit: smooth(3.0, 5.4, at) * (1 - smooth(14.6, 17.0, at)),
         rise: [0.5, 0.9, 1.4, 2.6, 3.0].map((d) => 1 - Math.pow(1 - Math.min(1, Math.max(0, (at - d) / 1.2)), 2)) });
    await tab.screenshot({ path: path.join(out, String(i).padStart(4, "0") + ".png") });
  }
  await browser.close();
  if (errors.length) { console.error(errors.join("\n")); process.exit(1); }
  console.log("ok", frames, "images dans", out);
})();
