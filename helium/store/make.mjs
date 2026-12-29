// Les affiches de la fiche App Store d'Hélium, faites à partir des captures de la vraie app sur le simulateur
// (flux « Helium - captures », branche ci-helium-shots), avec l'exemple fictif de l'app.
//   node helium/store/make.mjs <dossier des captures>   → store/<langue>/NN-nom.png, 1290 × 2796 (iPhone 6,7 pouces)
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

const POSTERS = [
  { name: 'sachet', shot: 'accueil', tint: ['#ffe27a', '#ffc93a'],
    fr: ['Votre journée<br>dans un sachet.', 'La prochaine prise attend dans la poche.'],
    en: ['Your day<br>in one pouch.', 'The next dose waits in the pocket.'] },
  { name: 'prise', shot: 'vol_48', tint: ['#ff8d84', '#f4564d'],
    fr: ['Maintenez,<br>elle sort.', 'La prise est notée, l’anneau avance.'],
    en: ['Hold it,<br>it pops out.', 'The dose is logged, the ring moves on.'] },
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

const files = await readdir(source);
async function shot(lang, route) {
  const file = files.find(f => f.startsWith(`iphone-${lang}-`) && f.replace(/^.*-\d\d-/, '') === `${route}.png`);
  if (!file) throw new Error(`capture absente : iphone-${lang}-NN-${route}.png`);
  return `data:image/png;base64,${(await readFile(path.join(source, file))).toString('base64')}`;
}

const W = 1290, H = 2796;
const page = (lang, p, img) => `<!doctype html><html lang="${lang}"><meta charset="utf-8"><style>
  * { box-sizing: border-box; margin: 0; }
  body { width: ${W}px; height: ${H}px; overflow: hidden; background: linear-gradient(${p.tint[0]}, ${p.tint[1]}); color: #000;
    font-family: "Inter Display", Inter, sans-serif; text-align: center; }
  h1 { margin-top: 150px; font-size: 136px; line-height: 1.04; letter-spacing: -.045em; font-weight: 700; }
  p { margin: 38px 60px 0; font-size: 50px; letter-spacing: -.02em; font-weight: 500; opacity: .72; }
  .phone { position: absolute; left: 50%; top: 660px; width: 1040px; transform: translateX(-50%); padding: 22px; border-radius: 172px; background: #0b0b0d;
    box-shadow: 0 0 0 5px #3b3c42, 0 70px 120px rgba(0,0,0,.28); }
  .phone img { display: block; width: 100%; border-radius: 150px; }
</style><h1>${p[lang][0]}</h1><p>${p[lang][1]}</p><div class="phone"><img src="${img}"></div></html>`;

const browser = await chromium.launch();
const tab = await browser.newPage({ viewport: { width: W, height: H }, deviceScaleFactor: 1 });
for (const lang of LANGS) {
  await mkdir(here(`./${lang}`), { recursive: true });
  for (const [i, p] of POSTERS.entries()) {
    await tab.setContent(page(lang, p, await shot(lang, p.shot)));
    await tab.evaluate(() => Promise.all([document.fonts.ready, ...[...document.images].map(x => x.decode())]));
    const out = here(`./${lang}/${String(i + 1).padStart(2, '0')}-${p.name}.png`);
    await tab.screenshot({ path: out });
    console.log(out);
  }
}
await browser.close();
