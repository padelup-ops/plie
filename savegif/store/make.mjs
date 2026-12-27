// SAVEGIF : les affiches de la fiche App Store, 1290 × 2796 (iPhone 6,7 pouces), faites à partir des captures de
// la vraie app sur le simulateur.
//
//   node savegif/store/make.mjs <dossier des captures>     → savegif/store/fr/*.png et savegif/store/en/*.png,
//                                                            plus fr/imessage/ et en/imessage/ (extension iMessage)
//
// Le dossier des captures contient fr/ et en/, tels que le flux « SaveGIF - captures » les publie quand il est
// lancé avec store=1 (branche ci-savegif-shots, dossier store/). Ces captures ne montrent que les GIFs de
// démonstration de l'app : le GIF d'un tiers n'a rien à faire sur une fiche App Store.
// Police : Inter Display si elle est installée, sinon la police du système.
import { createRequire } from 'node:module';
import { mkdir, readFile, readdir } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const { chromium } = createRequire(import.meta.url)('playwright');
const here = p => fileURLToPath(new URL(p, import.meta.url));
const source = process.argv[2];
if (!source) {
  console.error('Indique le dossier des captures (il contient fr/ et en/).');
  process.exit(1);
}

const LIME = '#9fe870', FOREST = '#163300', MIST = '#f2f2f2';
// Aucun prix sur les affiches (Apple n'en veut pas dans les captures), et ni X ni Twitter dans les titres.
// Deux écrans capturés restent de côté : l'accueil, dont le grand titre cite X, et l'écran des stickers, où le
// simulateur ne sait pas détourer un sujet.
const POSTERS = [
  { shot: 'library', tone: [LIME, FOREST], fr: ['Tes GIFs préférés,', 'enregistrés.'], en: ['Your favorite GIFs,', 'saved.'] },
  { shot: 'keyboard', tone: [FOREST, LIME], fr: ['Un clavier GIF', 'rien qu’à toi.'], en: ['A GIF keyboard', 'of your own.'] },
  { shot: 'detail', tone: [MIST, FOREST], fr: ['La bonne taille,', 'du premier coup.'], en: ['The right size,', 'first time.'] },
  { shot: 'editor', tone: [LIME, FOREST], fr: ['Coupe, recadre,', 'accélère.'], en: ['Trim, crop,', 'speed up.'] },
  { shot: 'search', tone: [FOREST, LIME], fr: ['Retrouve-les', 'en un mot.'], en: ['Find them', 'with one word.'] }
];

const browser = await chromium.launch();
const page = await (await browser.newContext({ viewport: { width: 430, height: 932 }, deviceScaleFactor: 3 })).newPage();
for (const lang of ['fr', 'en']) {
  const dir = here(`./${lang}/`);
  await mkdir(dir, { recursive: true });
  const files = await readdir(path.join(source, lang));
  let n = 0;
  for (const p of POSTERS) {
    // Les captures portent un rang devant leur nom : « 03-keyboard.png ».
    const file = files.find(f => f.replace(/^\d+-/, '') === `${p.shot}.png`);
    if (!file) {
      console.error(`capture absente : ${lang}/${p.shot}.png`);
      process.exit(1);
    }
    const shot = `data:image/png;base64,${(await readFile(path.join(source, lang, file))).toString('base64')}`;
    const [back, ink] = p.tone;
    const onDark = back === FOREST;
    await page.setContent(`<!DOCTYPE html><style>
      * { box-sizing: border-box; margin: 0; }
      body { width: 430px; height: 932px; overflow: hidden; background: ${back}; color: ${ink};
             font-family: "Inter Display", Inter, system-ui, -apple-system, sans-serif; }
      .mark { position: absolute; top: 40px; left: 34px; display: flex; align-items: center; gap: 5px;
              font-weight: 800; font-size: 21px; letter-spacing: -0.02em; color: ${onDark ? '#fff' : FOREST}; }
      .mark b { background: ${back === LIME ? FOREST : LIME}; color: ${back === LIME ? LIME : FOREST}; border-radius: 9px; padding: 2px 8px 3px; }
      h1 { position: absolute; top: 92px; left: 34px; right: 20px; font-weight: 800; font-size: 44px; line-height: 1.04;
           letter-spacing: -0.035em; display: flex; flex-direction: column; }
      h1 span { white-space: nowrap; }
      .phone { position: absolute; left: 56px; top: 236px; width: 318px; border: 6px solid ${onDark ? '#0c1f00' : FOREST};
               border-radius: 40px; overflow: hidden; background: #fff;
               box-shadow: 0 24px 60px rgba(22, 51, 0, ${onDark ? 0.6 : 0.22}); }
      .phone img { display: block; width: 100%; }
    </style><p class="mark">Save<b>GIF</b></p><h1>${p[lang].map(l => `<span>${l}</span>`).join('')}</h1>
    <div class="phone"><img src="${shot}"></div>`);
    await page.evaluate(() => document.fonts.ready);
    // Un titre trop long pour la largeur rétrécit jusqu'à tenir.
    await page.evaluate(() => {
      const h1 = document.querySelector('h1');
      for (let size = 44; size > 30 && Math.max(...[...h1.children].map(s => s.scrollWidth)) > 376; size -= 1) h1.style.fontSize = `${size}px`;
    });
    await page.waitForTimeout(150);
    n += 1;
    await page.screenshot({ path: `${dir}0${n}-${p.shot}.png` });
  }
  console.log(`${n} affiches dans store/${lang}/`);

  // L'affiche de l'extension iMessage (Apple en demande une dès que l'app embarque un tiroir de stickers).
  // Messages ne se pilote pas sur le simulateur : la scène est composée ici, comme l'aperçu du clavier dans l'app,
  // avec les GIFs de démonstration découpés dans les captures de la bibliothèque et du détail (1242 × 2688).
  const load = async name => {
    const file = files.find(f => f.replace(/^\d+-/, '') === `${name}.png`);
    return `data:image/png;base64,${(await readFile(path.join(source, lang, file))).toString('base64')}`;
  };
  const library = await load('library'), detail = await load('detail');
  // Où découper : [capture, x, y, côté]. Le « Bravo » vient de l'écran de détail, où il est entier et sans
  // la pastille de favori (le cadre s'arrête au-dessus des points de pagination) ; les trois autres sont les vignettes de la bibliothèque.
  const art = { bravo: [detail, 78, 358, 1086], lol: [library, 436, 797, 370], smile: [library, 830, 797, 370], yes: [library, 42, 1191, 370] };
  const sticker = (name, size) => {
    const [image, x, y, side] = art[name], k = size / side;
    return `<i class="st" style="width:${size}px;height:${size}px;background-image:url(${image});background-size:${1242 * k}px ${2688 * k}px;background-position:${-x * k}px ${-y * k}px"></i>`;
  };
  const t = lang === 'fr'
    ? { head: ['Tes stickers', 'dans Messages.'], ask: 'T’as vu le match hier soir ?', field: 'Message', drawer: 'Mes stickers' }
    : { head: ['Your stickers', 'in Messages.'], ask: 'Did you see the match last night?', field: 'Message', drawer: 'My stickers' };
  await mkdir(`${dir}imessage/`, { recursive: true });
  await page.setContent(`<!DOCTYPE html><style>
    * { box-sizing: border-box; margin: 0; }
    body { width: 430px; height: 932px; overflow: hidden; background: ${LIME}; color: ${FOREST};
           font-family: "Inter Display", Inter, system-ui, -apple-system, sans-serif; }
    .mark { position: absolute; top: 40px; left: 34px; display: flex; align-items: center; gap: 5px;
            font-weight: 800; font-size: 21px; letter-spacing: -0.02em; }
    .mark b { background: ${FOREST}; color: ${LIME}; border-radius: 9px; padding: 2px 8px 3px; }
    h1 { position: absolute; top: 92px; left: 34px; right: 20px; font-weight: 800; font-size: 44px; line-height: 1.04;
         letter-spacing: -0.035em; display: flex; flex-direction: column; }
    .phone { position: absolute; left: 56px; top: 236px; width: 318px; height: 674px; border: 6px solid ${FOREST};
             border-radius: 40px; overflow: hidden; background: #fff; box-shadow: 0 24px 60px rgba(22, 51, 0, 0.22); }
    /* L'intérieur est dessiné à la taille de l'écran (414 points de large), puis réduit à celle du cadre. */
    .screen { width: 414px; height: 896px; transform: scale(${306 / 414}); transform-origin: 0 0; display: flex; flex-direction: column;
              font-family: Inter, system-ui, sans-serif; }
    .bar { height: 48px; background: url(${library}) 0 0 / 414px auto no-repeat; }
    .chat { flex: 1; display: flex; flex-direction: column; justify-content: flex-end; gap: 12px; padding: 0 14px 12px; }
    .ask { align-self: flex-start; background: ${MIST}; border-radius: 18px; padding: 9px 14px; font-size: 16px; }
    .sent { align-self: flex-end; }
    .field { display: flex; align-items: center; gap: 8px; }
    .field span { flex: 1; height: 38px; border: 2px solid ${MIST}; border-radius: 19px; padding: 0 14px; line-height: 34px;
                  font-size: 16px; color: #a3a3a3; }
    .field em { width: 32px; height: 32px; border-radius: 50%; background: #a3a3a3; }
    .drawer { height: 372px; background: ${MIST}; padding: 14px 16px 0; }
    .drawer p { font-weight: 700; font-size: 15px; margin-bottom: 12px; display: flex; align-items: center; gap: 8px; }
    .drawer p b { background: ${LIME}; border-radius: 7px; padding: 1px 6px 2px; font-size: 13px; }
    .grid { display: grid; grid-template-columns: repeat(3, 118px); gap: 14px; }
    .st { display: block; border-radius: 9%; background-repeat: no-repeat; }
  </style><p class="mark">Save<b>GIF</b></p><h1>${t.head.map(l => `<span>${l}</span>`).join('')}</h1>
  <div class="phone"><div class="screen">
    <div class="bar"></div>
    <div class="chat"><div class="ask">${t.ask}</div><div class="sent">${sticker('bravo', 150)}</div>
      <div class="field"><span>${t.field}</span><em></em></div></div>
    <div class="drawer"><p><b>GIF</b>${t.drawer}</p>
      <div class="grid">${['smile', 'bravo', 'yes', 'lol'].map(x => sticker(x, 118)).join('')}</div></div>
  </div></div>`);
  await page.evaluate(() => document.fonts.ready);
  await page.waitForTimeout(150);
  await page.screenshot({ path: `${dir}imessage/01-stickers.png` });
  console.log(`1 affiche iMessage dans store/${lang}/imessage/`);
}
await browser.close();
