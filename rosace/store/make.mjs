// Les affiches de la fiche App Store de Rosace, faites à partir de captures de la vraie app sur le simulateur
// (flux « Rosace - captures », branche ci-rosace-tour), avec les données d'exemple.
//   node rosace/store/make.mjs <dossier des captures>
//     → store/<langue>/NN-nom.png        iPhone 6,7 pouces, 1290 × 2796 (cinq affiches)
//     → store/<langue>/duo/NN-nom.png    iPhone Duo, 2007 × 2853 (quatre affiches)
//     → store/<langue>/ipad/NN-nom.png   iPad 13 pouces, 2064 × 2752 (quatre affiches)
//   STORE_SET=ipad (ou phone, duo) ne refait que ces affiches : les captures des autres appareils peuvent manquer.
// Il faut Node avec Playwright, et les polices Inter Display et Noto Sans JP installées (licence OFL).
// L'affiche « depuis la liste » agrandit la rangée d'un rendez-vous : sa place dans la capture est celle
// mesurée par film/prepare.py (film/shots/geo.js), à lancer d'abord sur le même dossier de captures.
// Aucun prix, aucune promesse chiffrée : un titre, une phrase, l'écran.
import { createRequire } from 'node:module';
import { mkdir, readFile, readdir } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import GEO from '../film/shots/geo.js';

const { chromium } = createRequire(import.meta.url)('playwright');
const here = p => fileURLToPath(new URL(p, import.meta.url));
const source = process.argv[2];
if (!source) { console.error('Indique le dossier des captures.'); process.exit(1); }
const LANGS = (process.env.STORE_LANG || 'fr,en,de,ja').split(',');
const SETS = (process.env.STORE_SET || 'phone,duo,ipad').split(',');

const INK = '#17204a', SUB = '#5c6480', BLUE = '#3661e3';
const GROUND = `radial-gradient(60% 34% at 12% 6%, #ffffff 0%, rgba(255,255,255,0) 100%),
  radial-gradient(70% 40% at 92% 100%, #cdd3f6 0%, rgba(205,211,246,0) 100%), linear-gradient(#f3f4fc, #e1e5f8)`;

// ——— Les textes : [titre sur deux lignes, phrase] ———
const PHONE = [
  { name: 'accueil', shot: 'accueil',
    fr: [['Votre journée,', 'd’un coup d’œil.'], 'Rendez-vous, tâches et notes au même endroit.'],
    en: [['Your day', 'at a glance.'], 'Events, to-dos and notes in one place.'],
    de: [['Dein Tag', 'auf einen Blick.'], 'Termine, Aufgaben und Notizen an einem Ort.'],
    ja: [['今日の予定が、', 'ひと目で。'], '予定・ToDo・メモをひとつに。'] },
  { name: 'rosace', shot: 'roue',
    fr: [['Tout part', 'du bouton rond.'], 'Créer, changer d’écran : une rosace, une main.'],
    en: [['It all starts', 'with the round button.'], 'Create and switch screens with one thumb.'],
    de: [['Alles beginnt', 'beim runden Button.'], 'Anlegen und wechseln, mit einem Daumen.'],
    ja: [['すべては', '丸ボタンから。'], 'ホイールで作成も画面切り替えも、片手で。'] },
  { name: 'mois', shot: 'mois',
    fr: [['Le mois entier,', 'bien lisible.'], 'Une couleur par tag.'],
    en: [['The whole month,', 'easy to read.'], 'One colour per tag.'],
    de: [['Der ganze Monat,', 'gut lesbar.'], 'Eine Farbe pro Label.'],
    ja: [['ひと月まるごと、', '見やすく。'], 'タグごとに色分け。'] },
  { name: 'liste', shot: 'liste',
    fr: [['Itinéraire, lien, billet :', 'un seul geste.'], 'Sans ouvrir le rendez-vous.'],
    en: [['Route, link, ticket:', 'one tap.'], 'Without opening the event.'],
    de: [['Route, Link, Ticket:', 'ein Tipp genügt.'], 'Ohne den Termin zu öffnen.'],
    ja: [['経路もチケットも、', 'ワンタップ。'], '予定を開かずに。'] },
  { name: 'detail', shot: 'detail',
    fr: [['Tout le rendez-vous', 'sur une page.'], 'Lieu, trajet, rappel, répétition, images.'],
    en: [['The whole event', 'on one page.'], 'Place, travel time, reminder, repeat, images.'],
    de: [['Der ganze Termin', 'auf einer Seite.'], 'Ort, Anreise, Erinnerung, Wiederholung, Bilder.'],
    ja: [['予定のすべてを、', '1ページに。'], '場所、移動時間、通知、繰り返し、画像。'] }
];
const DUO = [
  { name: 'ferme',
    fr: [['Plein écran,', 'même fermé.'], 'Le calendrier va jusqu’au bord de l’appareil photo.'],
    en: [['Full screen,', 'even when closed.'], 'The calendar runs right up to the camera.'],
    de: [['Vollbild,', 'auch zugeklappt.'], 'Der Kalender reicht bis an den Rand der Kamera.'],
    ja: [['閉じたままでも、', '全画面。'], 'カレンダーがカメラのきわまで広がります。'] },
  { name: 'pouce',
    fr: [['Tout l’écran,', 'd’un seul pouce.'], 'Le bouton rond ouvre la rosace, puis le pavé virtuel.'],
    en: [['The whole screen,', 'with one thumb.'], 'The round button opens the wheel, then the virtual pad.'],
    de: [['Der ganze Bildschirm,', 'mit einem Daumen.'], 'Der runde Button öffnet das Rad, dann das Trackpad.'],
    ja: [['上のほうも、', '親指だけで。'], '丸ボタンからホイール、そして仮想パッド。'],
    notes: { fr: [['La rosace', 'Créer, changer d’écran.'], ['Le pavé virtuel', 'Le pointeur va où le pouce ne va pas.']],
             en: [['The wheel', 'Create, switch screens.'], ['The virtual pad', 'The pointer goes where your thumb can’t.']],
             de: [['Das Rad', 'Anlegen, Bildschirm wechseln.'], ['Das virtuelle Trackpad', 'Der Zeiger kommt hin, wo der Daumen nicht hinkommt.']],
             ja: [['ホイール', '作成も、画面の切り替えも。'], ['仮想パッド', '親指が届かない場所へポインタが。']] } },
  { name: 'ouvert',
    fr: [['Ouvert : la liste', 'et le détail côte à côte.'], 'Touchez un rendez-vous, il s’ouvre à droite.'],
    en: [['Open: list and details,', 'side by side.'], 'Tap an event, it opens on the right.'],
    de: [['Aufgeklappt: Liste', 'und Details im Blick.'], 'Termin antippen, rechts geht er auf.'],
    ja: [['開いたら、', '一覧と詳細を並べて。'], '予定をタップすると、右に開きます。'] },
  { name: 'liste',
    fr: [['Itinéraire, lien, billet :', 'un geste depuis la liste.'], 'Chaque rendez-vous garde ce qu’il faut à portée de doigt.'],
    en: [['Route, link, ticket:', 'one tap from the list.'], 'Every event keeps what you need within reach.'],
    de: [['Route, Link, Ticket:', 'ein Tipp in der Liste.'], 'Jeder Termin hält bereit, was du brauchst.'],
    ja: [['経路もチケットも、', '一覧からワンタップ。'], '必要なものは、いつも指の届くところに。'] }
];
const IPAD = [
  { name: 'detail', shot: 'detail',
    fr: [['La journée à gauche,', 'le détail à droite.'], 'Touchez un rendez-vous, il s’ouvre à côté.'],
    en: [['Your day on the left,', 'details on the right.'], 'Tap an event, it opens alongside.'],
    de: [['Links dein Tag,', 'rechts die Details.'], 'Termin antippen, daneben geht er auf.'],
    ja: [['左に一日、', '右に詳細。'], '予定をタップすると、となりに開きます。'] },
  { name: 'mois', shot: 'jour',
    fr: [['Le mois entier,', 'bien lisible.'], 'Touchez un jour pour voir tout ce qu’il contient.'],
    en: [['The whole month,', 'easy to read.'], 'Tap a day to see everything in it.'],
    de: [['Der ganze Monat,', 'gut lesbar.'], 'Tag antippen und alles sehen, was ansteht.'],
    ja: [['ひと月まるごと、', '見やすく。'], '日付をタップすると、その日の予定がすべて見えます。'] },
  { name: 'rosace', shot: 'roue',
    fr: [['Tout part', 'du bouton rond.'], 'Créer, changer d’écran : tout est dans la rosace.'],
    en: [['It all starts', 'with the round button.'], 'Create and switch screens from one wheel.'],
    de: [['Alles beginnt', 'beim runden Button.'], 'Anlegen und wechseln: alles steckt im Rad.'],
    ja: [['すべては', '丸ボタンから。'], '作成も画面の切り替えも、ホイールひとつで。'] },
  { name: 'liste', shot: 'liste',
    fr: [['Itinéraire, lien, billet :', 'un seul geste.'], 'Sans ouvrir le rendez-vous.'],
    en: [['Route, link, ticket:', 'one tap.'], 'Without opening the event.'],
    de: [['Route, Link, Ticket:', 'ein Tipp genügt.'], 'Ohne den Termin zu öffnen.'],
    ja: [['経路もチケットも、', 'ワンタップ。'], '予定を開かずに。'] }
];

const files = await readdir(source);
async function shot(kind, lang, route) {
  const file = files.find(f => f.startsWith(`${kind}-${lang}-`) && f.replace(/^.*-\d\d-/, '') === `${route}.png`);
  if (!file) throw new Error(`capture absente : ${kind}-${lang}-NN-${route}.png`);
  return `data:image/png;base64,${(await readFile(path.join(source, file))).toString('base64')}`;
}

const base = (w, h, lang) => `
  * { box-sizing: border-box; margin: 0; }
  body { width: ${w}px; height: ${h}px; overflow: hidden; position: relative; background: ${GROUND}; color: ${INK};
         font-family: ${lang === 'ja' ? '"Noto Sans JP", "Inter Display"' : '"Inter Display", Inter'}, system-ui, sans-serif; }
  h1 { position: absolute; font-weight: 800; display: flex; flex-direction: column;
       letter-spacing: ${lang === 'ja' ? '0' : '-0.032em'}; line-height: ${lang === 'ja' ? 1.24 : 1.07}; }
  h1 span { white-space: nowrap; }
  .sub { position: absolute; font-weight: 500; color: ${SUB}; letter-spacing: ${lang === 'ja' ? '0' : '-0.012em'}; line-height: 1.25; }
  .dev { position: absolute; background: #0b0b0e; box-shadow: 0 60px 140px rgba(34, 44, 110, 0.30), inset 0 0 0 3px #2b2d36; }
  .dev img { display: block; width: 100%; }
  .dev .scr { position: relative; overflow: hidden; background: #000; }`;
// Le titre rétrécit jusqu'à tenir dans la largeur, puis la phrase se place sous lui.
const settle = (page, size, room, gap) => page.evaluate(([size, room, gap]) => {
  const h1 = document.querySelector('h1'), sub = document.querySelector('.sub');
  for (let s = size; s > size * 0.55 && Math.max(...[...h1.children].map(x => x.scrollWidth)) > room; s -= 2) h1.style.fontSize = `${s}px`;
  sub.style.top = `${h1.offsetTop + h1.offsetHeight + gap}px`;
  sub.style.width = `${room}px`;
}, [size, room, gap]);

const browser = await chromium.launch();
for (const lang of LANGS) {
  const dir = here(`./${lang}/`);
  await mkdir(`${dir}duo/`, { recursive: true });
  await mkdir(`${dir}ipad/`, { recursive: true });

  // ——— iPhone 6,7 pouces ———
  let page = await browser.newPage({ viewport: { width: 1290, height: 2796 }, deviceScaleFactor: 1 });
  for (const [i, p] of (SETS.includes('phone') ? PHONE : []).entries()) {
    const [lines, sub] = p[lang];
    const w = 900, h = Math.round(w * 2868 / 1320), bezel = 24;
    await page.setContent(`<!DOCTYPE html><style>${base(1290, 2796, lang)}
      h1 { top: 170px; left: 104px; font-size: 128px; }
      .sub { left: 108px; font-size: 52px; }
      .dev { left: ${(1290 - w) / 2 - bezel}px; top: ${2796 - h - bezel * 2 - 112}px; padding: ${bezel}px; border-radius: 142px; }
      .dev .scr { width: ${w}px; height: ${h}px; border-radius: 118px; }
      .island { position: absolute; left: 50%; top: 30px; width: 252px; height: 74px; margin-left: -126px; border-radius: 37px; background: #000; }
    </style><h1>${lines.map(l => `<span>${l}</span>`).join('')}</h1><p class="sub">${sub}</p>
    <div class="dev"><div class="scr"><img src="${await shot('iphone', lang, p.shot)}"><i class="island"></i></div></div>`);
    await page.evaluate(() => document.fonts.ready);
    await settle(page, 128, 1290 - 104 - 70, 30);
    await page.waitForTimeout(120);
    await page.screenshot({ path: `${dir}0${i + 1}-${p.name}.png` });
  }
  await page.close();

  // ——— iPhone Duo ———
  page = await browser.newPage({ viewport: { width: 2007, height: 2853 }, deviceScaleFactor: 1 });
  const closed = (name, w, x, y) => `<div class="dev" style="left:${x - 26}px;top:${y - 26}px;padding:26px;border-radius:${w * 0.105 + 26}px">
    <div class="scr" style="width:${w}px;height:${Math.round(w * 678 / 466)}px;border-radius:${w * 0.086}px"><img src="${name}"></div></div>`;
  const open = (name, w, x, y) => `<div class="dev" style="left:${x - 26}px;top:${y - 26}px;padding:26px;border-radius:${w * 0.04 + 26}px">
    <div class="scr" style="width:${w}px;height:${Math.round(w * 669 / 951)}px;border-radius:${w * 0.034}px"><img src="${name}"><i class="fold"></i></div></div>`;
  const G = GEO[lang];
  for (const [i, p] of (SETS.includes('duo') ? DUO : []).entries()) {
    const [lines, sub] = p[lang];
    let stage = '';
    if (p.name === 'ferme') {
      stage = closed(await shot('duo-ferme', lang, 'mois'), 1150, (2007 - 1150) / 2, 2853 - 1673 - 26 - 150);
    } else if (p.name === 'pouce') {
      const [a, b] = p.notes[lang];
      stage = closed(await shot('duo-ferme', lang, 'roue'), 800, 150, 900) + closed(await shot('duo-ferme', lang, 'pave'), 800, 2007 - 150 - 800, 1330)
        + `<p class="note" style="left:1060px;top:1000px"><b>${b[0]}</b>${b[1]}</p><p class="note" style="left:150px;top:2230px"><b>${a[0]}</b>${a[1]}</p>`;
    } else if (p.name === 'ouvert') {
      stage = open(await shot('duo-ouvert', lang, 'detail'), 1640, (2007 - 1640) / 2, 880) + open(await shot('duo-ouvert', lang, 'jour'), 1640, (2007 - 1640) / 2, 2230);
    } else {
      // La liste, et la rangée du rendez-vous agrandie : ses deux boutons et sa vignette, puis le billet ouvert.
      const list = await shot('duo-ferme', lang, 'liste'), ticket = await shot('duo-ferme', lang, 'image');
      const w = 1000, k = w / 466, x = 150, y = 900;
      const x0 = Math.min(G.route[0], G.link[0]) - 14, x1 = G.thumb[0] + G.thumb[2] + 12, y0 = G.thumb[1] - 12, y1 = G.thumb[1] + G.thumb[3] + 12;
      const zoom = 4.3, cw = (x1 - x0) * zoom, ch = (y1 - y0) * zoom, cx = 2007 - 110 - cw, cy = y + G.thumb[1] * k - 120;
      stage = closed(list, w, x, y)
        + `<i class="lead" style="left:${x + (G.thumb[0] + G.thumb[2]) * k}px;top:${y + (G.thumb[1] + G.thumb[3] / 2) * k - 3}px;width:${cx - x - (G.thumb[0] + G.thumb[2]) * k + 40}px"></i>`
        + `<div class="card" style="left:${cx}px;top:${cy}px;width:${cw}px;height:${ch}px;background-image:url(${list});background-size:${466 * zoom}px auto;background-position:${-x0 * zoom}px ${-y0 * zoom}px"></div>`
        + `<div class="card ticket" style="left:${2007 - 124 - 500}px;top:${cy + ch + 90}px;width:500px;height:${Math.round(500 * 678 / 466)}px;background-image:url(${ticket});background-size:500px auto"></div>`;
    }
    await page.setContent(`<!DOCTYPE html><style>${base(2007, 2853, lang)}
      h1 { top: 190px; left: 150px; font-size: 172px; }
      .sub { left: 154px; font-size: 68px; }
      .fold { position: absolute; left: 50%; top: 0; bottom: 0; width: 120px; margin-left: -60px;
              background: linear-gradient(90deg, rgba(10,14,40,0), rgba(10,14,40,0.06) 50%, rgba(10,14,40,0)); }
      .note { position: absolute; width: 800px; font-weight: 500; font-size: 50px; line-height: 1.3; color: ${SUB}; display: flex; flex-direction: column; gap: 10px; }
      .note b { font-weight: 800; font-size: 66px; color: ${INK}; letter-spacing: ${lang === 'ja' ? '0' : '-0.025em'}; }
      .card { position: absolute; border-radius: 46px; background-color: #fafafa; background-repeat: no-repeat;
              box-shadow: 0 40px 110px rgba(34, 44, 110, 0.32), 0 0 0 5px #ffffff; }
      .card.ticket { border-radius: 52px; box-shadow: 0 40px 110px rgba(34, 44, 110, 0.32), 0 0 0 14px #0b0b0e; }
      .lead { position: absolute; height: 6px; border-radius: 3px; background: ${BLUE}; }
    </style><h1>${lines.map(l => `<span>${l}</span>`).join('')}</h1><p class="sub">${sub}</p>${stage}`);
    await page.evaluate(() => document.fonts.ready);
    await settle(page, 172, 2007 - 150 - 110, 40);
    await page.waitForTimeout(150);
    await page.screenshot({ path: `${dir}duo/0${i + 1}-${p.name}.png` });
  }
  await page.close();

  // ——— iPad 13 pouces ———
  page = await browser.newPage({ viewport: { width: 2064, height: 2752 }, deviceScaleFactor: 1 });
  for (const [i, p] of (SETS.includes('ipad') ? IPAD : []).entries()) {
    const [lines, sub] = p[lang];
    const w = 1500, h = Math.round(w * 2752 / 2064), bezel = 38;
    await page.setContent(`<!DOCTYPE html><style>${base(2064, 2752, lang)}
      h1 { top: ${lang === 'ja' ? 88 : 118}px; left: 244px; font-size: ${lang === 'ja' ? 136 : 148}px; }
      .sub { left: 248px; font-size: 58px; }
      .dev { left: ${(2064 - w) / 2 - bezel}px; top: ${2752 - h - bezel * 2 - 70}px; padding: ${bezel}px; border-radius: 82px; }
      .dev .scr { width: ${w}px; height: ${h}px; border-radius: 44px; }
    </style><h1>${lines.map(l => `<span>${l}</span>`).join('')}</h1><p class="sub">${sub}</p>
    <div class="dev"><div class="scr"><img src="${await shot('ipad', lang, p.shot)}"></div></div>`);
    await page.evaluate(() => document.fonts.ready);
    await settle(page, lang === 'ja' ? 136 : 148, 2064 - 244 - 200, 26);
    await page.waitForTimeout(150);
    await page.screenshot({ path: `${dir}ipad/0${i + 1}-${p.name}.png` });
  }
  await page.close();
  console.log(`affiches dans store/${lang}/ (${SETS.join(', ')})`);
}
await browser.close();

// Les mêmes images, ré-encodées sans perte : environ 40 % de place en moins dans le dépôt.
// Sans Python ou sans Pillow, on garde les fichiers tels quels.
const { spawnSync } = await import('node:child_process');
const squeeze = `
import glob, sys
from PIL import Image
for lang in sys.argv[2].split(','):
    for f in glob.glob(f"{sys.argv[1]}/{lang}/*.png") + glob.glob(f"{sys.argv[1]}/{lang}/duo/*.png") + glob.glob(f"{sys.argv[1]}/{lang}/ipad/*.png"):
        im = Image.open(f); im.load(); im.convert('RGB').save(f, 'PNG', optimize=True)
`;
const done = spawnSync('python3', ['-c', squeeze, here('.').replace(/\/$/, ''), LANGS.join(',')], { encoding: 'utf8' });
if (done.status !== 0) console.log('affiches non compressées (python3 avec Pillow absent) : elles restent valables.');
