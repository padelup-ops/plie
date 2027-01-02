// Les affiches de la fiche App Store de FoldNavy, et la capture du Pass pour la vérification de l'achat.
//   node foldnavy/store/make.mjs   → store/<langue>/NN-nom.jpg        iPhone 6,7 pouces, 1290 × 2796
//                                    store/<langue>/duo/NN-nom.jpg    iPhone Duo, 2007 × 2853
//                                    store/<langue>/ipad/NN-nom.jpg   iPad 13 pouces, 2064 × 2752
//                                    store/iap-review.png             l'écran du Pass, 1290 × 2796
// Rien n'est imité : chaque affiche est une image du film (../film), c'est-à-dire la page du jeu qui joue une vraie
// partie, montrée sur le modèle 3D de l'iPhone Duo (Web/models/duo.glb, pris par tools/model.py). La capture du
// Pass est la page du jeu elle-même, à la taille d'un iPhone.
// Le haut de chaque affiche est un bac du jeu (rouge, puis bleu, en alternance) qui porte le titre en Barlow Condensed
// (Web/fonts) ; la phrase est en Inter. Il faut Node avec Playwright, python3 (film/page.py) et Inter installée (licence OFL).
// STORE_ONLY=duo:2 ne refait qu'une affiche (format:numéro, ou « pass »), STORE_LANG=fr une seule langue.
// Aucun prix sur les affiches : un titre, une phrase, le jeu.
import { execFileSync } from 'node:child_process';
import { existsSync, statSync } from 'node:fs';
import { mkdir, mkdtemp, writeFile } from 'node:fs/promises';
import { createRequire } from 'node:module';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const { chromium } = createRequire(import.meta.url)('playwright');
const here = (p) => fileURLToPath(new URL(p, import.meta.url));
const LANGS = (process.env.STORE_LANG || 'fr,en').split(',');
const ONLY = process.env.STORE_ONLY || '';

// Les instants sont ceux du film (film/film.js, T) ; az, el : d'où la caméra regarde ; mid : où le téléphone se tient
// dans la hauteur de l'affiche ; wide : de biais, le téléphone prend plus de place, on recule d'autant. « duo » : la
// phrase de la série iPhone Duo, quand elle parle de plier.
const POSTERS = [
  { name: 'hologramme', at: 5.3, az: -0.16, el: 0.5,
    fr: [['La bataille navale', 'sort de l’écran.'], 'Navires, missiles et explosions en relief.'],
    en: [['Sea battle,', 'out of the screen.'], 'Ships, missiles and explosions in 3D.'],
    duo: { fr: 'Pliez votre iPhone Duo à moitié et posez-le.', en: 'Fold your iPhone Duo halfway and set it down.' } },
  { name: 'missiles', at: 12.15, az: 0.24, el: 0.5, wide: 0.88,
    fr: [['Les missiles', 'survolent la pliure.'], 'Touchez une case, relâchez pour tirer.'],
    en: [['Missiles arc', 'over the fold.'], 'Touch a square, let go to fire.'] },
  { name: 'coule', at: 18.5, az: 0.06, el: 0.44,
    fr: [['Touché, coulé.'], 'Le navire s’élève, puis explose.'],
    en: [['Hit. Sunk.'], 'The ship rises, then blows up.'] },
  { name: 'en-ligne', at: 23.95, az: -0.16, el: 0.52, wide: 0.94,
    fr: [['Seul, à deux', 'ou en ligne.'], 'Face à face sur un seul iPhone, ou classé en ligne.'],
    en: [['Solo, face to face', 'or online.'], 'Two players on one iPhone, or ranked online.'] },
];
// fill : la part de la largeur que le téléphone occupe ; title, text, top : le texte, en pixels (le titre est dessiné
// 1,62 fois plus grand que `title`, en capitales étroites) ; mid : le milieu du téléphone, sous le bac.
const FORMATS = [
  { key: 'iphone', dir: '', W: 1290, H: 2796, fill: 0.88, mid: 0.64, title: 112, text: 50, top: 230 },
  { key: 'duo', dir: 'duo/', W: 2007, H: 2853, fill: 0.7, mid: 0.66, title: 164, text: 68, top: 200 },
  { key: 'ipad', dir: 'ipad/', W: 2064, H: 2752, fill: 0.68, mid: 0.66, title: 164, text: 68, top: 190 },
];
const WIDTH = 12.8, TAN = Math.tan(15 * Math.PI / 180);     // la largeur du téléphone dans la scène ; la caméra du film ouvre à 30°
function camera(f, p) {
  const dist = WIDTH / (2 * f.fill * (p.wide || 1) * TAN * (f.W / f.H));
  return { az: p.az, el: p.el, dist, ty: 4.2 + (f.mid - 0.5) * 2 * TAN * dist / Math.cos(p.el), tz: 0.8 };
}

const GL = ['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'];     // le même rendu partout, avec ou sans carte graphique
const serve = (dir) => (route) => {                       // les fichiers d'un dossier, sans serveur
  const file = path.join(dir, decodeURIComponent(new URL(route.request().url()).pathname));
  return file.startsWith(dir) && existsSync(file) && statSync(file).isFile() ? route.fulfill({ path: file }) : route.abort();
};
const wanted = (key, n) => !ONLY || ONLY === key || ONLY === `${key}:${n}`;

if (!existsSync(here('../Web/models/duo.glb'))) execFileSync('python3', [here('../tools/model.py')], { stdio: 'inherit' });
const film = await mkdtemp(path.join(os.tmpdir(), 'foldnavy-store-'));
execFileSync('python3', [here('../film/page.py'), film], { stdio: 'inherit' });

const browser = await chromium.launch({ args: GL });
for (const f of FORMATS) {
  const list = POSTERS.map((p, i) => ({ p, n: i + 1 })).filter(({ n }) => wanted(f.key, n));
  if (!list.length) continue;
  const tab = await browser.newPage({ viewport: { width: f.W, height: f.H }, deviceScaleFactor: 1 });
  tab.on('pageerror', (e) => { console.error(String(e)); process.exitCode = 1; });
  await tab.route('**/*', serve(film));
  await tab.goto(`https://foldnavy.invalid/index.html?poster=1&w=${f.W}&h=${f.H}`);
  await tab.evaluate(() => window.cinetic.ready);
  for (const { p, n } of list) {                           // dans l'ordre du film : la partie ne se rejoue pas
    const texts = LANGS.map((lang) => ({ top: f.top, title: f.title, text: f.text, tone: n % 2 ? 'red' : 'blue', lines: p[lang][0], all: POSTERS.flatMap((q) => q[lang][0]),
      sub: (f.key === 'duo' && p.duo && p.duo[lang]) || p[lang][1] }));
    const out = await tab.evaluate(([at, cam, t]) => window.filmPoster(at, cam, t), [p.at, camera(f, p), texts]);
    for (const [k, lang] of LANGS.entries()) {
      const file = here(`./${lang}/${f.dir}${String(n).padStart(2, '0')}-${p.name}.jpg`);
      await mkdir(path.dirname(file), { recursive: true });
      await writeFile(file, Buffer.from(out[k].image.split(',')[1], 'base64'));
      if (out[k].wide > Math.round(f.W * 0.86)) { console.error(`texte trop large (${out[k].wide} px) : ${lang}/${f.dir}${p.name}`); process.exitCode = 1; }
      console.log(file);
    }
  }
  await tab.close();
}

// L'écran du Pass, tel que l'app le montre sur un iPhone quand les batailles offertes sont jouées (en anglais, pour Apple).
if (wanted('pass', 0)) {
  const tab = await browser.newPage({ viewport: { width: 430, height: 932 }, deviceScaleFactor: 3, locale: 'en-US' });
  await tab.route('**/*', serve(here('../Web/')));
  await tab.goto('https://foldnavy.invalid/index.html?shot=pass&seed=47&still=5');
  await tab.waitForFunction(() => window.__dn && window.__dn.still, null, { timeout: 300000 });
  await tab.screenshot({ path: here('./iap-review.png') });
  console.log(here('./iap-review.png'));
  await tab.close();
}
await browser.close();
