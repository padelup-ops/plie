// Les affiches de la fiche App Store, faites avec les vraies captures de l'appli (branches ci-tacot et ci-tacot-duo-langues) :
//   node tacot/store/make.mjs <dossier des captures iPhone> <dossier des captures Duo>   → store/affiches/<langue>/{iphone,duo}/*.png
// iPhone : 1290 × 2796. iPhone Duo : 2007 × 2853. Aucun prix de l'appli dans les titres : Apple n'en veut pas ici.
import { createRequire } from 'node:module';
import { existsSync } from 'node:fs';
import { mkdir, readFile, rm } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
const { chromium } = createRequire(import.meta.url)('playwright');
const [phones, duos] = process.argv.slice(2), here = p => fileURLToPath(new URL(p, import.meta.url));
const b64 = async (f, t) => `data:${t};base64,${(await readFile(f)).toString('base64')}`;
const font = await b64(here('./police/barlow-condensed-latin-800-normal.woff2'), 'font/woff2');

const PHONE = [
  ['annonce', { fr: 'Cette annonce est-elle fiable ?', en: 'Is this car ad reliable?', de: 'Ist diese Autoanzeige verlässlich?', nl: 'Is deze auto­advertentie betrouwbaar?' }],
  ['analyse-2', { fr: "Une capture d'écran suffit", en: 'One screenshot is enough', de: 'Ein Screenshot genügt', nl: 'Eén schermafbeelding volstaat' }],
  ['paiement', { fr: 'Vérifiez le compte avant de payer', en: 'Check the account before you pay', de: 'Erst das Konto prüfen, dann zahlen', nl: 'Check de rekening voor je betaalt' }],
  ['fiabilite', { fr: 'Ses points faibles, avec les sources', en: 'Its weak points, with the sources', de: 'Die Schwachstellen, mit Quellen', nl: 'De zwakke punten, met bronnen' }],
  ['comparer', { fr: 'Laquelle choisir ? Ou aucune', en: 'Which one? Or none of them', de: 'Welches Auto? Oder keines', nl: 'Welke kies je? Of geen enkele' }],
  ['visite', { fr: "Devant la voiture, rien d'oublié", en: 'At the car, nothing forgotten', de: 'Am Auto nichts vergessen', nl: 'Bij de auto niets vergeten' }],
];
const DUO = [
  ['annonce', { fr: "Ouvert : la liste d'un côté, la voiture de l'autre", en: 'Open: your list on one side, the car on the other', de: 'Aufgeklappt: links die Liste, rechts das Auto', nl: 'Open: links je lijst, rechts de auto' }],
  ['analyse-2', { fr: "L'annonce à gauche, ce qui cloche à droite", en: "The ad on the left, what doesn't add up on the right", de: 'Links die Anzeige, rechts, was nicht stimmig ist', nl: 'Links de advertentie, rechts wat niet klopt' }],
  ['comparer', { fr: 'Vos voitures côte à côte', en: 'Your cars side by side', de: 'Ihre Autos nebeneinander', nl: "Je auto's naast elkaar" }],
  ['paiement', { fr: 'Le compte vérifié avant de payer', en: 'The account, checked before you pay', de: 'Das Konto geprüft, bevor Sie zahlen', nl: 'De rekening gecheckt voor je betaalt' }],
];
// Un « ? » ou un « : » ne passe jamais seul à la ligne.
const say = t => t.replace(/ ([?!:;])/g, '\u00a0$1');
// Les captures de l'iPhone : en français elles portent un numéro (12-annonce.png), ailleurs la langue (en-annonce.png).
const NUM = { annonce: 12, 'analyse-2': 9, paiement: 22, fiabilite: 15, comparer: 19, visite: 18 };
const shot = (lang, name) => `${phones}/${lang === 'fr' ? String(NUM[name]).padStart(2, '0') : lang}-${name}.png`;

/// Un seul paysage qui se prolonge d'une affiche à l'autre.
const land = (w, h, i, n) => {
  const W = w * n, y = h * 0.8, wave = (base, amp, k, p) => { let d = `M0 ${h}`; for (let x = 0; x <= W; x += 20) d += `L${x} ${(base + amp * Math.sin((x / w) * k + p) + amp * 0.5 * Math.sin((x / w) * k * 2.3 + p * 2)).toFixed(1)}`; return d + `L${W} ${h}Z`; };
  let s = `<path d="${wave(y - h * 0.075, h * 0.018, 3.1, 0.4)}" fill="#9dbfe6"/><path d="${wave(y - h * 0.035, h * 0.012, 4.3, 2)}" fill="#7fb58e"/><path d="${wave(y, h * 0.006, 2.2, 1)}" fill="#67a577"/>`;
  for (let k = 0; k < n * 5; k++) { const x = (k + 0.5 + 0.28 * Math.sin(k * 7)) * w / 5, r = h * (0.011 + 0.005 * Math.abs(Math.sin(k * 3))); s += `<rect x="${x - r * 0.12}" y="${y - r}" width="${r * 0.24}" height="${r * 2}" fill="#4b6b4f"/><ellipse cx="${x}" cy="${y - r * 1.8}" rx="${k % 3 ? r * 0.55 : r}" ry="${k % 3 ? r * 1.9 : r}" fill="#57a06a"/>`; }
  const road = y + h * 0.022;
  s += `<rect x="0" y="${road}" width="${W}" height="${h * 0.062}" fill="#3c4250"/><rect x="0" y="${road}" width="${W}" height="${h * 0.002}" fill="#dfe3e8"/><rect x="0" y="${road + h * 0.062}" width="${W}" height="${h}" fill="#4f9a5e"/>`;
  for (let x = w * 0.02; x < W; x += w / 6) s += `<rect x="${x}" y="${road + h * 0.03}" width="${w / 11}" height="${h * 0.0032}" fill="#f2f4f6"/>`;
  return `<svg width="${w}" height="${h}" viewBox="${w * i} 0 ${w} ${h}" style="position:absolute;inset:0">${s}</svg>`;
};
const css = (w, h, k) => `@font-face{font-family:B;src:url(${font}) format('woff2');font-weight:800}*{box-sizing:border-box;margin:0}
body{width:${w}px;height:${h}px;overflow:hidden;position:relative;background:linear-gradient(#3d82da,#a9cdf3 78%)}
.sign{position:absolute;left:50%;transform:translateX(-50%);background:#1c4f9c;border-radius:${30 * k}px;padding:${11 * k}px;box-shadow:0 ${10 * k}px ${26 * k}px #0c254a59}
.sign p{border:${5 * k}px solid #fff;border-radius:${20 * k}px;color:#fff;font:800 ${100 * k}px/1.02 B;text-align:center;text-wrap:balance;hyphens:manual;display:flex;align-items:center;justify-content:center;padding:0 ${34 * k}px}
.pole{position:absolute;width:${20 * k}px;background:linear-gradient(90deg,#8b96a3,#d5dbe2 45%,#8b96a3)}
.dev{position:absolute;background:#0d1014;box-shadow:0 ${24 * k}px ${60 * k}px #0c254a66,inset 0 0 0 ${3 * k}px #49515c}.dev img{display:block;width:100%}`;

const browser = await chromium.launch();
async function render(w, h, html, file) {
  const page = await browser.newPage({ viewport: { width: w, height: h } });
  await page.setContent(html); await page.evaluate(() => document.fonts.ready);
  // Le titre prend la plus grande taille qui tient dans le panneau, sur deux lignes au plus.
  const size = await page.evaluate(() => { const p = document.querySelector('.sign p'); let s = parseFloat(getComputedStyle(p).fontSize) * 1.5; const t = p.firstElementChild;
    for (; s > 40; s -= 2) { p.style.fontSize = s + 'px'; const c = getComputedStyle(p); if (t.scrollWidth <= p.clientWidth - 2 * parseFloat(c.paddingLeft) + 1 && t.offsetHeight <= Math.min(p.clientHeight * 0.86, s * 2.1)) break; } return s; });
  await page.screenshot({ path: file }); await page.close(); return size;
}
const jobs = [];
for (const lang of ['fr', 'en', 'de', 'nl']) {
  for (const d of ['iphone', 'duo']) { await rm(here(`./affiches/${lang}/${d}`), { recursive: true, force: true }); await mkdir(here(`./affiches/${lang}/${d}`), { recursive: true }); }
  PHONE.forEach(([name, t], i) => jobs.push(async () => {
    const w = 1290, h = 2796, pw = 1000, x = (w - pw) / 2, top = 560;
    await render(w, h, `<!doctype html><html lang="${lang}"><style>${css(w, h, 1)}</style>${land(w, h, i, PHONE.length)}
      <div class="pole" style="left:330px;top:380px;height:300px"></div><div class="pole" style="left:940px;top:380px;height:300px"></div>
      <div class="sign" style="top:120px;width:1130px"><p style="height:330px"><span>${say(t[lang])}</span></p></div>
      <div class="dev" style="left:${x}px;top:${top}px;width:${pw}px;border-radius:150px;padding:24px"><div style="position:relative;border-radius:128px;overflow:hidden"><img src="${await b64(shot(lang, name), 'image/png')}"><i style="position:absolute;left:50%;top:30px;width:268px;height:78px;margin-left:-134px;border-radius:40px;background:#000"></i></div></div>`,
      here(`./affiches/${lang}/iphone/0${i + 1}-${name}.png`));
  }));
  DUO.forEach(([name, t], i) => jobs.push(async () => {
    const open = `${duos}/${lang}-ouvert-${name}.png`, shut = `${duos}/${lang}-ferme-${name}.png`;
    if (!existsSync(open) || !existsSync(shut)) { console.log('capture absente :', open); return; }
    const w = 2007, h = 2853;
    await render(w, h, `<!doctype html><html lang="${lang}"><style>${css(w, h, 1.3)}</style>${land(w, h, i, DUO.length)}
      <div class="pole" style="left:600px;top:400px;height:260px"></div><div class="pole" style="left:1380px;top:400px;height:260px"></div>
      <div class="sign" style="top:110px;width:1680px"><p style="height:390px"><span>${say(t[lang])}</span></p></div>
      <div class="dev" style="left:74px;top:600px;width:1859px;border-radius:150px;padding:22px"><img style="border-radius:128px" src="${await b64(open, 'image/png')}"></div>
      <div class="dev" style="left:588px;top:2010px;width:830px;border-radius:40px 150px 150px 40px;padding:18px"><img style="border-radius:24px 132px 132px 24px" src="${await b64(shut, 'image/png')}"></div>`,
      here(`./affiches/${lang}/duo/0${i + 1}-${name}.png`));
  }));
}
let k = 0; await Promise.all(Array.from({ length: 4 }, async () => { while (k < jobs.length) await jobs[k++](); }));
await browser.close();
