// Les affiches de la fiche App Store d'Hélium, faites à partir des captures de la vraie app sur le simulateur
// (flux « Helium - captures », branche ci-helium-shots), avec l'exemple fictif de l'app.
//   node helium/store/make.mjs <dossier des captures>   → store/<langue>/NN-nom.png        iPhone 6,7 pouces, 1290 × 2796
//                                                       store/<langue>/duo/NN-nom.png    iPhone Duo, 2007 × 2853
//                                                       store/<langue>/ipad/NN-nom.png   iPad 13 pouces, 2064 × 2752
// Il faut Node avec Playwright, et la police Inter installée (licence OFL).
// Aucun prix, aucune promesse de santé : un titre, une phrase, l'écran.
import { createRequire } from 'node:module';
import { mkdir, readFile, readdir } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const { chromium } = createRequire(import.meta.url)('playwright');
const here = p => fileURLToPath(new URL(p, import.meta.url));
const source = process.argv[2];
if (!source) { console.error('Indique le dossier des captures.'); process.exit(1); }
const LANGS = (process.env.STORE_LANG || 'fr,en').split(',');
const ONLY = process.env.STORE_ONLY;   // STORE_ONLY=prise : ne refait que cette affiche

const POSTERS = [
  { name: 'sachet', shot: 'accueil', tint: ['#ffe27a', '#ffc93a'],
    fr: ['Votre journée<br>dans un sachet.', 'La prochaine prise attend dans la poche.'],
    en: ['Your day<br>in one pouch.', 'The next dose waits in the pocket.'] },
  { name: 'prise', shot: 'vol_48', tint: ['#ff8d84', '#f4564d'],
    fr: ['Tirez,<br>elle s’envole.', 'La prise est notée, l’anneau avance.'],
    en: ['Pull it,<br>it pops out.', 'The dose is logged, the ring moves on.'] },
  { name: 'dedans', shot: 'ouverture_95', tint: ['#8fc0ff', '#3f86f5'],
    fr: ['Voyez ce qu’il y a<br>dedans.', 'Chaque composant remplit son sachet.'],
    en: ['See what’s<br>inside.', 'Each component fills its own pouch.'] },
  { name: 'plus-tard', shot: 'report', tint: ['#ffc37a', '#fb9a2e'],
    fr: ['Pas maintenant ?<br>Plus tard.', '30 minutes, 1 heure, 4 heures : le rappel suit.'],
    en: ['Not now?<br>Later.', '30 minutes, 1 hour, 4 hours: the reminder follows.'] },
  { name: 'semaine', shot: 'jour', tint: ['#a7e0b4', '#57bd76'],
    fr: ['La semaine,<br>anneau par anneau.', 'Une prise oubliée ? Cochez-la.'],
    en: ['Your week,<br>ring by ring.', 'Forgot to log one? Just tick it.'] },
];

// Sur l'iPhone Duo : fermé, puis ouvert, la journée à côté du sachet.
const DUO = [
  { name: 'ferme', shots: [['ferme', 'accueil']], tint: POSTERS[0].tint, fr: POSTERS[0].fr, en: POSTERS[0].en },
  { name: 'ouvert', shots: [['ouvert', 'accueil'], ['ouvert', 'report']], tint: POSTERS[1].tint,
    fr: ['Ouvert, le sachet<br>et la journée.', 'Prenez à gauche, cochez à droite.'],
    en: ['Open it: the pouch<br>and the day.', 'Take on the left, tick on the right.'] },
  { name: 'dedans', shots: [['ferme', 'ouverture_95']], tint: POSTERS[2].tint, fr: POSTERS[2].fr, en: POSTERS[2].en },
];
const IPAD = [
  { ...POSTERS[0], fr: ['Le sachet, et la journée<br>à côté.', 'La prochaine prise attend dans la poche.'], en: ['The pouch, with the day<br>beside it.', 'The next dose waits in the pocket.'] },
  POSTERS[1], POSTERS[2], POSTERS[3],
];

const files = await readdir(source);
async function shot(kind, lang, route) {
  const file = files.find(f => f.startsWith(`${kind}-${lang}-`) && f.replace(/^.*-\d\d-/, '') === `${route}.png`);
  if (!file) throw new Error(`capture absente : ${kind}-${lang}-NN-${route}.png`);
  return `data:image/png;base64,${(await readFile(path.join(source, file))).toString('base64')}`;
}

// Un appareil : ce que montre l'écran, sa largeur, sa place, ses coins (écran), l'épaisseur du bord.
const device = (img, { w, ratio, x, y, corner, edge }, extra = '') => `<div class="device" style="left:${x - edge}px;top:${y - edge}px;padding:${edge}px;border-radius:${corner + edge}px">
  <div style="width:${w}px;height:${Math.round(w * ratio)}px;border-radius:${corner}px"><img src="${img}">${extra}</div></div>`;

const FORMATS = [
  { dir: '', W: 1290, H: 2796, title: 136, text: 50, top: 150, list: POSTERS,
    stage: async (lang, p) => device(await shot('iphone', lang, p.shot), { w: 996, ratio: 2868 / 1320, x: 147, y: 682, corner: 150, edge: 22 }) },
  { dir: 'duo/', W: 2007, H: 2853, title: 176, text: 68, top: 170, list: DUO,
    stage: async (lang, p) => {
      const out = [];
      for (const [n, [pose, route]] of p.shots.entries()) {
        const img = await shot(`duo-${pose}`, lang, route);
        out.push(pose === 'ferme' ? device(img, { w: 1190, ratio: 678 / 466, x: (2007 - 1190) / 2, y: 890, corner: 104, edge: 26 })
          : device(img, { w: 1330, ratio: 669 / 951, x: (2007 - 1330) / 2, y: 780 + n * 1010, corner: 48, edge: 26 }, '<i></i>'));
      }
      return out.join('');
    } },
  { dir: 'ipad/', W: 2064, H: 2752, title: 160, text: 64, top: 150, list: IPAD,
    stage: async (lang, p) => device(await shot('ipad', lang, p.shot), { w: 1560, ratio: 2752 / 2064, x: 252, y: 790, corner: 44, edge: 44 }) },
];
const page = (lang, f, p, stage) => `<!doctype html><html lang="${lang}"><meta charset="utf-8"><style>
  * { box-sizing: border-box; margin: 0; }
  body { position: relative; width: ${f.W}px; height: ${f.H}px; overflow: hidden; background: linear-gradient(${p.tint[0]}, ${p.tint[1]}); color: #000;
    font-family: "Inter Display", Inter, sans-serif; text-align: center; }
  h1 { padding-top: ${f.top}px; font-size: ${f.title}px; line-height: 1.04; letter-spacing: -.045em; font-weight: 700; white-space: nowrap; }
  p { margin: ${f.text * 0.75}px 60px 0; font-size: ${f.text}px; letter-spacing: -.02em; font-weight: 500; opacity: .72; }
  .device { position: absolute; background: #0b0b0d; box-shadow: 0 0 0 5px #3b3c42, 0 70px 120px rgba(0,0,0,.28); }
  .device div { position: relative; overflow: hidden; background: #000; }
  .device img { display: block; width: 100%; }
  .device i { position: absolute; left: 50%; top: 0; bottom: 0; width: 110px; margin-left: -55px; background: linear-gradient(90deg, rgba(0,0,0,0), rgba(0,0,0,.05) 50%, rgba(0,0,0,0)); }
</style><h1>${p[lang][0]}</h1><p>${p[lang][1]}</p>${stage}</html>`;

const browser = await chromium.launch();
for (const f of FORMATS) {
  const tab = await browser.newPage({ viewport: { width: f.W, height: f.H }, deviceScaleFactor: 1 });
  for (const lang of LANGS) {
    await mkdir(here(`./${lang}/${f.dir}`), { recursive: true });
    for (const [i, p] of f.list.entries()) {
      if (ONLY && p.name !== ONLY) continue;
      await tab.setContent(page(lang, f, p, await f.stage(lang, p)));
      await tab.evaluate(() => Promise.all([document.fonts.ready, ...[...document.images].map(x => x.decode())]));
      const wide = await tab.evaluate(() => { const r = document.createRange(); r.selectNodeContents(document.querySelector('h1')); return r.getBoundingClientRect().width; });
      if (wide > f.W - 80) console.log(`titre trop large (${Math.round(wide)} px) : ${lang}/${f.dir}${p.name}`);
      const out = here(`./${lang}/${f.dir}${String(i + 1).padStart(2, '0')}-${p.name}.png`);
      await tab.screenshot({ path: out });
      console.log(out);
    }
  }
  await tab.close();
}
await browser.close();
