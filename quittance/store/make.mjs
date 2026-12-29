// QUITTANCE : les captures de la fiche App Store, 1290 × 2796 (iPhone 6,9 pouces), faites avec les vrais écrans de l'app.
//
//   node quittance/store/make.mjs <dossier des captures>     → quittance/store/fr/*.png et quittance/store/abonnement.png
//
// Le dossier contient les images « fiche-*.png » du flux « Quittance - écrans ». Le bail montré est inventé (Shot.swift).
// Titre : Roboto Condensed (licence libre SIL OFL 1.1), la plus proche des chiffres d'une plaque de rue.
import { createRequire } from 'node:module';
import { copyFile, mkdir, readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const { chromium } = createRequire(import.meta.url)('playwright');
const here = p => fileURLToPath(new URL(p, import.meta.url));
const source = process.argv[2];
if (!source) {
  console.error('Indique le dossier des captures.');
  process.exit(1);
}
const data = async (file, type) => `data:${type};base64,${(await readFile(file)).toString('base64')}`;
const font = await data(here('./polices/roboto-condensed-latin-700-normal.woff2'), 'font/woff2');

// Les couleurs de l'app : la plaque émaillée, le zinc, le papier jaune des reçus. Ni prix ni « tu » ni « vous » dans les titres.
const ENAMEL = { back: '#1a3f8f', ink: '#ffffff', soft: '#c9d6f3' };
const ZINC = { back: '#d3dade', ink: '#12181d', soft: '#4a565f' };
const YELLOW = { back: '#ffe68a', ink: '#12181d', soft: '#5d5430' };
const POSTERS = [
  { shot: 'paye', tone: ENAMEL, title: ['Loyer reçu ?', 'Quittance prête.'], line: 'Un geste, et le PDF est signé.' },
  { shot: 'document', tone: ZINC, title: ['Loyer et charges', 'bien séparés.'], line: 'Le total en chiffres et en lettres.' },
  { shot: 'versement', tone: YELLOW, title: ['Payé en partie ?', 'Ce sera un reçu.'], line: 'Avec ce qui reste dû.' },
  { shot: 'revision', tone: ENAMEL, title: ['Nouvel IRL,', 'nouveau loyer.'], line: 'Calcul et lettre, avec Quittance Pro.' },
  { shot: 'accueil', tone: ZINC, title: ['Tous les mois,', 'dans un carnet.'], line: 'Sans compte, sur l’iPhone seulement.' }
];

await mkdir(here('./fr/'), { recursive: true });
const browser = await chromium.launch();
const page = await (await browser.newContext({ viewport: { width: 430, height: 932 }, deviceScaleFactor: 3 })).newPage();
for (const [i, { shot, tone, title, line }] of POSTERS.entries()) {
  const image = await data(path.join(source, `fiche-${shot}.png`), 'image/png');
  await page.setContent(`<!DOCTYPE html><style>
    @font-face { font-family: Plaque; src: url(${font}); font-weight: 700; }
    * { box-sizing: border-box; margin: 0; }
    body { width: 430px; height: 932px; overflow: hidden; background: ${tone.back}; color: ${tone.ink}; }
    h1 { position: absolute; top: 58px; left: 32px; right: 20px; font: 700 57px/1.02 Plaque; letter-spacing: -.012em; }
    h1 span { display: block; white-space: nowrap; }
    p { position: absolute; top: 186px; left: 33px; right: 20px; font: 500 20px/1.3 "Inter", sans-serif; color: ${tone.soft}; }
    .phone { position: absolute; left: 41px; top: 246px; width: 348px; border: 8px solid #0d1115; border-radius: 56px; overflow: hidden;
             background: #0d1115; box-shadow: 0 26px 54px rgba(8, 16, 32, .3); }
    .phone img { display: block; width: 100%; border-radius: 48px; }
  </style><h1>${title.map(t => `<span>${t}</span>`).join('')}</h1><p>${line}</p><div class="phone"><img src="${image}"></div>`);
  await page.evaluate(() => document.fonts.ready);
  await page.waitForTimeout(150);
  await page.screenshot({ path: here(`./fr/0${i + 1}-${shot}.png`) });
}
await browser.close();
// Ce que l'équipe d'Apple voit pour vérifier les abonnements : l'écran d'achat, tel quel.
await copyFile(path.join(source, 'fiche-paywall.png'), here('./abonnement.png'));
console.log(`${POSTERS.length} captures dans store/fr/`);
