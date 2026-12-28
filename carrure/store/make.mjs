// Les affiches de la fiche App Store : 1290 × 2796 (iPhone 6,7 pouces), faites à partir des captures de la vraie app.
//   npm run store:shots      → store/fr/*.png et store/en/*.png
// Les captures françaises sont celles du film (film/shots/) ; les anglaises vont dans store/shots-en/.
import { createRequire } from 'node:module';
import { mkdir, readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';

const { chromium } = createRequire(import.meta.url)('playwright');
const here = p => fileURLToPath(new URL(p, import.meta.url));
const lang = process.env.STORE_LANG || 'fr';
const dir = here(`./${lang}/`);
const shots = lang === 'fr' ? '../film/shots/' : `./shots-${lang}/`;
await mkdir(dir, { recursive: true });

const POSTERS = [
  // Aucun prix sur les affiches : Apple n'en veut pas dans les captures. Les trois zéros disent la même chose.
  { shot: 'today', tone: ['#d6302b', '#fbf8f1'], zero: true, fr: ['ABONNEMENT.', 'COMPTE.', 'PUB.'], en: ['SUBSCRIPTIONS.', 'ACCOUNTS.', 'ADS.'] },
  { shot: 'live-set', tone: ['#1f4fd1', '#fbf8f1'], fr: ['TA SÉRIE,', 'EN PLEIN ÉCRAN.'], en: ['YOUR SET,', 'FULL SCREEN.'] },
  { shot: 'live-record', tone: ['#141312', '#f0ebdf'], fr: ['TON RECORD,', 'IMPOSSIBLE À RATER.'], en: ['A NEW RECORD?', 'YOU WILL KNOW.'] },
  { shot: 'w3', tone: ['#f5b914', '#141312'], fr: ['CHAQUE SÉRIE', 'GUIDÉE.'], en: ['EVERY SET,', 'GUIDED.'] },
  { shot: 'progress', tone: ['#1f4fd1', '#fbf8f1'], fr: ['TOUT TON SUIVI,', 'SANS LIMITE.'], en: ['YOUR PROGRESS,', 'NO LIMIT.'] },
  { shot: 'recovery', tone: ['#17804a', '#fbf8f1'], fr: ['TON CORPS A', 'SON MOT À DIRE.'], en: ['YOUR BODY', 'GETS A SAY.'] },
  { shot: 'exercise', tone: ['#141312', '#f0ebdf'], fr: ['153 EXERCICES,', 'FICHE PAR FICHE.'], en: ['153 EXERCISES,', 'STEP BY STEP.'] },
  { shot: 'plan', tone: ['#f0ebdf', '#141312'], fr: ['UN PROGRAMME', 'À TA MESURE.'], en: ['A PROGRAM', 'THAT FITS YOU.'] }
];
const data = async file => `data:${file.endsWith('woff2') ? 'font/woff2' : 'image/png'};base64,${(await readFile(file)).toString('base64')}`;
const font = await data(here('../public/fonts/big-shoulders-display-latin-wght-normal.woff2'));

const browser = await chromium.launch();
const page = await (await browser.newContext({ viewport: { width: 430, height: 932 }, deviceScaleFactor: 3 })).newPage();
for (const [i, p] of POSTERS.entries()) {
  const lines = p[lang].map(l => `<span>${p.zero ? '<i></i>' : ''}${l}</span>`).join('');
  await page.setContent(`<!DOCTYPE html><style>
    @font-face { font-family: B; font-weight: 100 900; src: url(${font}) format('woff2-variations'); }
    * { box-sizing: border-box; margin: 0; }
    body { width: 430px; height: 932px; overflow: hidden; background: ${p.tone[0]}; color: ${p.tone[1]}; font-family: B, sans-serif; }
    h1 { font: 900 62px/0.94 B; text-transform: uppercase; padding: 62px 30px 0; display: flex; flex-direction: column; }
    h1 span { display: flex; align-items: center; gap: 12px; white-space: nowrap; }
    h1 i { width: 0.77em; height: 0.77em; border-radius: 50%; border: 0.21em solid ${p.tone[0] === '#d6302b' ? '#f5b914' : '#d6302b'}; outline: 2px solid #141312; box-shadow: inset 0 0 0 2px #141312; flex: none; }
    .mark { position: absolute; top: 26px; left: 30px; font: 800 17px/1 B; letter-spacing: 0.14em; }
    .phone { position: absolute; left: 39px; top: ${p.fr.length > 2 ? 292 : 236}px; width: 352px; border: 5px solid #141312; border-radius: 44px; overflow: hidden; background: #f0ebdf; ${p.tone[0] === '#141312' ? 'outline: 2px solid #3d3a36;' : ''} }
    .phone img { display: block; width: 100%; }
  </style><p class="mark">CARRURE</p><h1>${lines}</h1><div class="phone"><img src="${await data(here(`${shots}${p.shot}.png`))}"></div>`);
  await page.evaluate(() => document.fonts.ready);
  // Un titre trop long pour la largeur rétrécit jusqu'à tenir.
  await page.evaluate(() => {
    const h1 = document.querySelector('h1');
    for (let size = 62; size > 40 && Math.max(...[...h1.children].map(s => s.scrollWidth)) > 370; size -= 1) h1.style.fontSize = `${size}px`;
  });
  await page.waitForTimeout(150);
  await page.screenshot({ path: `${dir}0${i + 1}-${p.shot}.png` });
}
await browser.close();
console.log(`affiches dans store/${lang}/`);
