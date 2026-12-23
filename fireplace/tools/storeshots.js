// FIREPLACE : compose les visuels de la fiche App Store (1320 x 2868, iPhone 6,9 pouces), en français et en anglais.
//
//   node fireplace/tools/storeshots.js <dossier des images> <dossier des polices> [dossier de sortie]
//
// Les images viennent de la scène elle-même (tools/preview.js, la même page que dans l'app) :
//   full.jpg, embers.jpg, xmas.jpg   l'écran entier du Duo ouvert, 535 x 760 points : feu vif, braises, décor de Noël
//   left.jpg, right.jpg    le même écran, l'œil parti à gauche puis à droite (?tilt=-1,0.2 et ?tilt=1,0.2)
//   floor.jpg              la moitié basse seule (le sol), en plus grand
// Les polices (Fraunces et Instrument Sans, licence OFL) ne sont pas dans le dépôt : `npm install
// @fontsource-variable/fraunces @fontsource-variable/instrument-sans`, puis donner le dossier node_modules.
const fs = require("fs");
const path = require("path");
const { chromium } = require("playwright");

const images = path.resolve(process.argv[2] || ".");
const fonts = path.resolve(process.argv[3] || "node_modules");
const out = path.resolve(process.argv[4] || path.join(__dirname, "..", "store", "shots"));
const font = (pkg, file) => "file://" + path.join(fonts, "@fontsource-variable", pkg, "files", file);
const img = (name) => "file://" + path.join(images, name);

const TEXT = {
  fr: {
    kicker: "Fireplace · pour iPhone Duo",
    one: ["Un coin du feu,", "dans la <em>pliure</em>."],
    oneSub: "Ouvrez l'iPhone Duo à moitié et posez-le. Le volet debout devient le mur, le volet couché devient le sol.",
    two: ["Tournez-le.", "Le foyer se <em>creuse</em>."],
    twoSub: "Le téléphone bouge, votre regard aussi : une joue de la cheminée, puis l'autre.",
    left: "Vu de la gauche", right: "Vu de la droite",
    three: ["Il ronronne", "sous le <em>doigt</em>."],
    threeSub: "Il respire, remue une oreille, rêve d'une patte. Caressez-le : on le sent ronronner.",
    four: ["Une veille,", "et il s'endort", "avec <em>vous</em>."],
    fourSub: "Quinze minutes offertes, jusqu'à deux heures avec Fireplace+. Le feu retombe en braises, puis l'écran s'éteint.",
    five: ["À Noël,", "il se <em>décore</em>."],
    fiveSub: "Guirlande lumineuse, cadeaux, bonnet pour le chat : le décor de Noël, avec l'achat unique Fireplace+.",
    foot: "Ni compte, ni publicité, ni abonnement.",
  },
  en: {
    kicker: "Fireplace · for iPhone Duo",
    one: ["A fireside,", "in the <em>fold</em>."],
    oneSub: "Open your iPhone Duo halfway and set it down. The upright half becomes the wall, the flat half the floor.",
    two: ["Turn it.", "The hearth has <em>depth</em>."],
    twoSub: "The phone moves, and so does your eye: one cheek of the fireplace, then the other.",
    left: "Seen from the left", right: "Seen from the right",
    three: ["It purrs", "under your <em>finger</em>."],
    threeSub: "It breathes, flicks an ear, dreams with one paw. Stroke it: you can feel it purr.",
    four: ["A sleep timer,", "and it dozes off", "with <em>you</em>."],
    fourSub: "Fifteen minutes free, up to two hours with Fireplace+. The fire dies down to embers, then the screen goes dark.",
    five: ["At Christmas,", "it dresses <em>up</em>."],
    fiveSub: "Fairy lights, presents, a hat for the cat: the Christmas décor, with the one-time Fireplace+ purchase.",
    foot: "No account, no ads, no subscription.",
  },
};

const css = `
@font-face { font-family: "Fraunces"; src: url("${font("fraunces", "fraunces-latin-full-normal.woff2")}"); font-weight: 100 900; font-style: normal; }
@font-face { font-family: "Fraunces"; src: url("${font("fraunces", "fraunces-latin-full-italic.woff2")}"); font-weight: 100 900; font-style: italic; }
@font-face { font-family: "Instrument"; src: url("${font("instrument-sans", "instrument-sans-latin-wght-normal.woff2")}"); font-weight: 400 700; }
* { box-sizing: border-box; margin: 0; padding: 0; }
html, body { width: 1320px; height: 2868px; overflow: hidden; background: #0d0807; }
body { position: relative; color: #f6ecdf; font-family: "Fraunces", serif; -webkit-font-smoothing: antialiased; }
.kicker { position: absolute; left: 96px; font: 600 27px/1 "Instrument", sans-serif; letter-spacing: 0.30em; text-transform: uppercase; color: #f39a55; }
.kicker::before { content: ""; display: inline-block; width: 64px; height: 2px; background: #f39a55; vertical-align: middle; margin-right: 26px; position: relative; top: -2px; }
h1 { position: absolute; left: 90px; right: 60px; font-weight: 340; font-size: 164px; line-height: 0.99; letter-spacing: -0.012em;
     font-variation-settings: "opsz" 144, "SOFT" 40, "WONK" 0; }
h1 span { display: block; }
h1 em { font-style: italic; font-weight: 300; color: #ffb476; font-variation-settings: "opsz" 144, "SOFT" 100, "WONK" 1; }
.sub { position: absolute; left: 96px; width: 940px; font-weight: 330; font-size: 49px; line-height: 1.34; color: rgba(246, 236, 223, 0.66);
       font-variation-settings: "opsz" 30, "SOFT" 30, "WONK" 0; }
.folio { position: absolute; left: 96px; bottom: 84px; font: 500 25px/1 "Instrument", sans-serif; letter-spacing: 0.26em; color: rgba(246, 236, 223, 0.42); }
.foot { position: absolute; right: 96px; bottom: 84px; font: 500 25px/1 "Instrument", sans-serif; letter-spacing: 0.10em; color: rgba(246, 236, 223, 0.42); }
.grain { position: absolute; inset: 0; opacity: 0.10; mix-blend-mode: overlay; pointer-events: none; z-index: 50; }

/* L'iPhone Duo posé en L : le volet debout face à nous, le volet couché qui vient vers nous. */
.glow { position: absolute; left: -200px; right: -200px; height: 1500px; background: radial-gradient(closest-side, rgba(255, 118, 40, 0.30), rgba(255, 110, 40, 0.09) 55%, rgba(255, 110, 40, 0)); }
.stage { position: absolute; left: 0; width: 1320px; height: 1500px; perspective: 4200px; perspective-origin: 50% 10%; }
.duo { position: absolute; left: 155px; top: 0; width: 1010px; transform-style: preserve-3d; }
.leaf { position: relative; width: 1010px; background: #060505; box-shadow: inset 0 0 0 2px #2b2420, inset 0 0 0 5px #0c0a09; }
.leaf .screen { width: 980px; height: 696px; margin: 0 15px; background-size: 980px 1392px; background-repeat: no-repeat; }
.up { height: 711px; padding-top: 15px; border-radius: 50px 50px 0 0; }
.up .screen { background-position: 0 0; border-radius: 36px 36px 0 0; }
.down { height: 711px; border-radius: 0 0 50px 50px; transform-origin: 50% 0; transform: rotateX(63deg); }
.down .screen { background-position: 0 -696px; border-radius: 0 0 36px 36px; }
.down::after { content: ""; position: absolute; left: 0; right: 0; top: 0; height: 90px; background: linear-gradient(rgba(0, 0, 0, 0.42), rgba(0, 0, 0, 0)); }
.shadow { position: absolute; left: 60px; width: 1200px; height: 300px; background: radial-gradient(closest-side, rgba(0, 0, 0, 0.75), rgba(0, 0, 0, 0)); }

.plate { position: absolute; left: 0; width: 1320px; background-repeat: no-repeat; }
.plate .tag { position: absolute; left: 96px; bottom: 44px; font: 600 24px/1 "Instrument", sans-serif; letter-spacing: 0.26em; text-transform: uppercase; color: rgba(255, 240, 222, 0.78); text-shadow: 0 1px 10px rgba(0, 0, 0, 0.8); }
`;

const grain = `<svg class="grain" width="1320" height="2868"><filter id="n"><feTurbulence type="fractalNoise" baseFrequency="0.9" numOctaves="2" seed="7"/><feColorMatrix values="0 0 0 0 1  0 0 0 0 1  0 0 0 0 1  0 0 0 0.9 0"/></filter><rect width="1320" height="2868" filter="url(#n)"/></svg>`;
const title = (lines) => lines.map((l) => `<span>${l}</span>`).join("");
const duo = (image, top) => `
  <div class="glow" style="top:${top - 420}px"></div>
  <div class="shadow" style="top:${top + 770}px"></div>
  <div class="stage" style="top:${top}px"><div class="duo">
    <div class="leaf up"><div class="screen" style="background-image:url('${img(image)}')"></div></div>
    <div class="leaf down"><div class="screen" style="background-image:url('${img(image)}')"></div></div>
  </div></div>`;
const frame = (n, t, body) => `<!doctype html><html><head><meta charset="utf-8"><style>${css}</style></head><body>
  ${body}
  <div class="folio">0${n} — 05</div><div class="foot">${n === 5 ? t.foot : "Fireplace"}</div>${grain}</body></html>`;

function pages(t) {
  return [
    frame(1, t, `
      <div class="kicker" style="top:196px">${t.kicker}</div>
      <h1 style="top:292px">${title(t.one)}</h1>
      <div class="sub" style="top:700px">${t.oneSub}</div>
      ${duo("full.jpg", 1230)}`),
    // Le même foyer vu de deux côtés : une planche en haut, une en bas, le titre entre les deux.
    frame(2, t, `
      <div class="plate" style="top:0;height:1010px;background-image:url('${img("left.jpg")}');background-size:1605px auto;background-position:-142px -105px">
        <div class="tag">${t.left}</div></div>
      <div class="kicker" style="top:1130px">${t.kicker}</div>
      <h1 style="top:1222px;font-size:150px">${title(t.two)}</h1>
      <div class="sub" style="top:1576px">${t.twoSub}</div>
      <div class="plate" style="top:1858px;height:1010px;background-image:url('${img("right.jpg")}');background-size:1605px auto;background-position:-142px -105px">
        <div class="tag" style="bottom:150px">${t.right}</div></div>
      <div style="position:absolute;left:0;right:0;bottom:0;height:260px;background:linear-gradient(rgba(13,8,7,0),rgba(13,8,7,0.92))"></div>`),
    frame(3, t, `
      <div class="plate" style="top:1180px;height:1688px;background-image:url('${img("floor.jpg")}');background-size:2280px auto;background-position:-800px 0"></div>
      <div style="position:absolute;left:0;right:0;top:1180px;height:420px;background:linear-gradient(#0d0807,rgba(13,8,7,0))"></div>
      <div style="position:absolute;left:0;right:0;bottom:0;height:300px;background:linear-gradient(rgba(13,8,7,0),rgba(13,8,7,0.9))"></div>
      <div class="kicker" style="top:196px">${t.kicker}</div>
      <h1 style="top:292px">${title(t.three)}</h1>
      <div class="sub" style="top:700px">${t.threeSub}</div>`),
    frame(4, t, `
      ${duo("embers.jpg", 250)}
      <div class="kicker" style="top:1560px">${t.kicker}</div>
      <h1 style="top:1656px;font-size:150px">${title(t.four)}</h1>
      <div class="sub" style="top:2190px">${t.fourSub}</div>`),
    frame(5, t, `
      <div class="kicker" style="top:196px">${t.kicker}</div>
      <h1 style="top:292px">${title(t.five)}</h1>
      <div class="sub" style="top:700px">${t.fiveSub}</div>
      ${duo("xmas.jpg", 1230)}`),
  ];
}

(async () => {
  fs.mkdirSync(out, { recursive: true });
  const browser = await chromium.launch({ args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--allow-file-access-from-files"] });
  const tab = await browser.newPage({ viewport: { width: 1320, height: 2868 }, deviceScaleFactor: 1 });
  const work = path.join(out, ".page.html");
  for (const lang of Object.keys(TEXT)) {
    const list = pages(TEXT[lang]);
    for (let i = 0; i < list.length; i++) {
      fs.writeFileSync(work, list[i]);
      await tab.goto("file://" + work);
      await tab.evaluate(() => document.fonts.ready);
      await tab.waitForTimeout(400);
      const file = path.join(out, `${lang}-${i + 1}.png`);
      await tab.screenshot({ path: file });
      console.log("ok", file);
    }
  }
  fs.unlinkSync(work);
  await browser.close();
})();
