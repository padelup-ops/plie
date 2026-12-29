// Le film de Carrure : 40 secondes, 1920 × 1080, 60 images par seconde.
// Il part du ras-le-bol des abonnements : les étiquettes « par mois » s'empilent, une question les arrête,
// et le zéro du prix tombe dessus. Une seule règle visuelle : tout tombe comme de la fonte. Le zéro est un
// disque ; il compte ce qui manque (abonnement, compte, pub), se charge sur la barre, et les couleurs des
// disques deviennent les fonds des écrans. Puis l'app : les athlètes dessinés, un par temps, et le mur des 153 ;
// la série en plein écran, dont la couleur déborde du téléphone et remplit l'image ; le Pass, facultatif.
// Chaque image est une fonction de son numéro : draw(f) ne dépend d'aucune image précédente.
// Les écrans du téléphone sont des captures de la vraie app (film/capture.mjs, film/live-frames.mjs), et les
// athlètes les dessins de l'app (public/anim), peints par le même code qu'elle (public/js/move-file.js).
//
// Le même film existe en portrait 4:5 pour les fils X et Reddit, en français et en anglais (film/social.sh) :
// la page le dit avec <html lang="en" data-format="portrait">. Mêmes instants, même son ; seule la mise en page change.

import { readMove, paintMove } from './assets/move-file.js';

const PORTRAIT = document.documentElement.dataset.format === 'portrait';
const EN = document.documentElement.lang === 'en';
const pick = (wide, tall) => (PORTRAIT ? tall : wide);
const say = (fr, en) => (EN ? en : fr);

const W = pick(1920, 1080), H = pick(1080, 1350);
export const FPS = pick(60, 30);
export const PRE = 4;               // le prologue : les quatre secondes avant que le zéro tombe
export const DURATION = PRE + 36;
export const FRAMES = DURATION * FPS;

const C = { paper: '#f0ebdf', ink: '#141312', red: '#d6302b', blue: '#1f4fd1', yellow: '#f5b914', green: '#17804a', orange: '#e8742c', on: '#fbf8f1', muted: '#5b564c', slate: '#3d3a36' };
const FACE = '"Big Shoulders Display"';

// ——— Le temps (secondes), compté à partir de la fin du prologue. Pulsation à 120 : un temps = 0,5 s. ———
export const T = {
  drop: 0.5,                       // le zéro touche le sol
  tail: 1.5, tail2: 2.0,           // « pour t'entraîner. » puis « pour de bon. »
  swaps: [3, 4, 5],                // 0 abonnement, 0 compte, 0 pub
  turn: 6,                         // le sol devient la barre
  land: [7, 7.5, 8],               // les trois paires de disques
  clip: 8.5, lift: 9,
  fields: [10, 12, 17, 27, 30.5],  // rouge, bleu, encre (la série), encre (le Pass), puis retour au papier
  steps: [12, 12.5, 13, 13.5, 14], // un athlète par temps
  wall: 14.5, full: 15.6, all: 16, // la plaque du compteur tombe, le mur est complet, « tous animés »
  live: 17,                        // la série en plein écran : l'instant 0 de film/live-frames.mjs
  go: 18, reps: [19, 19.5, 20, 20.5, 21, 21.5],
  record: 22, progress: 24,        // le record inonde l'image ; puis les progrès, sur le même jaune
  zero: 25.5,                      // « 0 € » retombe
  open: 27.5, close: 29,           // le Pass s'ouvre à la demande, se ferme d'un geste
  bar: 31, sign: 31.5,             // la barre se pose, la signature
  store: 33.5                      // la plaque « Disponible sur l'App Store » tombe
};
// Premières images de plans : aucune coupe franche, tout est raccordé par un volet.
export const CUTS = [];

const clamp01 = x => (x < 0 ? 0 : x > 1 ? 1 : x);
const lerp = (a, b, k) => a + (b - a) * k;
const seg = (t, a, b) => clamp01((t - a) / (b - a));
const hop = (t, a, b, height) => { const u = seg(t, a, b); return height * 4 * u * (1 - u); };
const ease = {
  in: k => k * k,
  out: k => 1 - (1 - k) ** 3,
  out4: k => 1 - (1 - k) ** 4,
  inOut: k => (k < 0.5 ? 4 * k ** 3 : 1 - ((-2 * k + 2) ** 3) / 2),
  back: k => { const c = 1.70158; return 1 + (c + 1) * (k - 1) ** 3 + c * (k - 1) ** 2; }
};

export const canvas = document.getElementById('film');
canvas.width = W; canvas.height = H;
const g = canvas.getContext('2d', { alpha: false });

// ——— Images et repères des captures ———
const SHOTS = say('shots/', 'shots-en/');
const shots = {};
let meta = null;
const NAMES = ['today', 'progress-long', 'progress', 'pass'];
let live = null;                    // la série filmée : photos, et couleur qui monte
const moves = [];                   // les 153 exercices animés, dans l'ordre du mur
export const ready = (async () => {
  meta = await (await fetch(SHOTS + 'meta.json')).json();
  live = await (await fetch(SHOTS + 'live/live.json')).json();
  live.shots = Array.from({ length: live.images }, () => new Image());
  const ids = await (await fetch('assets/anim/index.json')).json();
  await Promise.all([
    ...NAMES.map(async name => { const img = new Image(); img.src = `${SHOTS}${name}.png`; await img.decode(); shots[name] = img; }),
    ...live.shots.map((img, i) => new Promise((ok, no) => { img.onload = ok; img.onerror = no; img.src = `${SHOTS}live/${String(i).padStart(4, '0')}.jpg`; })),
    ...ids.map(async (id, i) => { moves[i] = Object.assign(readMove(await (await fetch(`assets/anim/${id}.bin`)).arrayBuffer()), { id }); }),
    ...[100, 380, 600, 620, 700, 800, 860, 900].map(w => document.fonts.load(`${w} 100px ${FACE}`, 'CARRURE 0 €$ÉÎÀ'))
  ]);
})();

// ——— Outils de dessin ———
function type(str, x, y, { size, weight = 800, color = C.ink, align = 'left', track = 0, alpha = 1 }) {
  if (alpha <= 0) return 0;
  g.font = `${Math.round(weight)} ${size}px ${FACE}`;
  g.letterSpacing = `${track * size}px`;
  g.textAlign = align; g.textBaseline = 'alphabetic';
  g.globalAlpha = alpha; g.fillStyle = color;
  g.fillText(str, x, y);
  g.globalAlpha = 1;
  return g.measureText(str).width;
}
function widthOf(str, size, weight = 800, track = 0) {
  g.font = `${Math.round(weight)} ${size}px ${FACE}`;
  g.letterSpacing = `${track * size}px`;
  return g.measureText(str).width;
}
// Rectangle arrondi centré, ajouté au tracé courant.
function box(cx, cy, w, h, r) {
  r = Math.max(0, Math.min(r, w / 2, h / 2));
  g.roundRect(cx - w / 2, cy - h / 2, w, h, r);
}
// Un disque (ou sa tranche) : aplat cerné d'un trait, avec ou sans trou.
function plate(cx, cy, w, h, r, color, hole = null, line = 5) {
  g.beginPath();
  box(cx, cy, w, h, r);
  if (hole && hole.w > 1) box(cx, cy, hole.w, hole.h, Math.min(hole.w, hole.h) / 2);
  g.fillStyle = color; g.fill('evenodd');
  g.lineWidth = line; g.strokeStyle = C.ink; g.lineJoin = 'round'; g.stroke();
}
// Une ligne qui monte de derrière sa ligne de base.
function rise(str, x, base, size, k, opts = {}) {
  if (k <= 0) return;
  g.save();
  g.beginPath(); g.rect(x - 20, base - size * 0.98, W, size * 1.2); g.clip();
  type(str, x, base + size * 1.05 * (1 - k), { size, ...opts });
  g.restore();
}

// ——— Actes 1 à 3 : le prix, ce qui manque, la barre ———
const F1 = pick(288, say(170, 154));   // corps de la grande ligne
const R = 0.4 * F1;                // rayon du zéro : la hauteur de capitale
const RING = 0.366 * R;
const FLOOR = pick(610, 720);
const GAP = pick(34, 22);
const WORDS = say(['€', 'ABONNEMENT', 'COMPTE', 'PUB'], ['BUCKS', 'SUBSCRIPTIONS', 'ACCOUNTS', 'ADS']);
const TAIL = say(['POUR T\'ENTRAÎNER.', 'POUR DE BON.'], ['TO TRAIN.', 'FOR GOOD.']);
const WAIT = pick(560, 512);        // où le zéro, devenu disque, attend au bout de la barre

const BY = pick(400, 480);                    // hauteur de la barre chargée
const HALF = 483;
const PLATES = [
  { x: 303, w: 48, h: 394, r: 17, color: C.red },
  { x: 354, w: 41, h: 306, r: 15, color: C.blue },
  { x: 398, w: 34, h: 218, r: 14, color: C.yellow }
];
const WEIGHTS = [100, 380, 620, 860];
const SHAKE = [9, 7, 5];
const WORD = pick({ size: 272, base: 883 }, { size: 290, base: 980 });
const SIGN = say('0 € POUR T\'ENTRAÎNER. SANS ABONNEMENT.', '$0 TO TRAIN. NO SUBSCRIPTION.');
const STORE = pick(
  { lines: [say('DISPONIBLE SUR L\'APP STORE', 'NOW ON THE APP STORE')], y: 893, w: 1580, h: 204, size: 126 },
  { lines: say(['DISPONIBLE SUR', 'L\'APP STORE'], ['NOW ON THE', 'APP STORE']), y: 1062, w: 980, h: 346, size: 136 }
);
// À la fin, le nom se range au-dessus de la plaque : décalage et échelle.
const TUCK = pick({ y: -78, s: 0.78 }, { y: -140, s: 0.86 });

let lay = null;
function layout() {
  // Où se tient le zéro pour chaque mot : la ligne « 0 mot » reste centrée.
  lay = WORDS.map(word => {
    const w = widthOf(word, F1, 800);
    const left = W / 2 - (2 * R + GAP + w) / 2;
    // En portrait, le cadre se rapproche des mots courts : la ligne remplit toujours la largeur.
    return { zx: left + R, tx: left + 2 * R + GAP, w, zoom: pick(1, Math.min(2.2, 960 / (2 * R + GAP + w))) };
  });
}

// L'état de la ligne à l'instant t : quel mot, et où roule le zéro.
function lineAt(t) {
  let i = 0;
  T.swaps.forEach((at, k) => { if (t >= at) i = k + 1; });
  const at = i ? T.swaps[i - 1] : -1;
  const k = i ? ease.inOut(seg(t, at, at + 0.34)) : 1;
  const zx = i ? lerp(lay[i - 1].zx, lay[i].zx, k) : lay[0].zx;
  const zoom = lerp(lerp(lay[Math.max(0, i - 1)].zoom, lay[i].zoom, k), 1, ease.inOut(seg(t, T.turn, T.turn + 0.4)));
  return { i, at, zx, zoom };
}

// La barre et tout ce qu'elle porte. `load` : combien de paires sont posées (pour la fin du film).
function barbell(t, { y = BY, dx = 0, bend = 0, gear = 1, lands = T.land, clip = T.clip, skipZero = false }) {
  const ends = y + bend * 0.8;
  g.lineCap = 'round';
  g.strokeStyle = C.ink; g.lineWidth = 17;
  g.beginPath(); g.moveTo(W / 2 - HALF + dx, y + bend); g.quadraticCurveTo(W / 2 + dx, y - bend * 0.6, W / 2 + HALF + dx, y + bend); g.stroke();
  if (gear > 0) {
    g.globalAlpha = gear; g.fillStyle = C.ink;
    for (const side of [-1, 1]) {
      g.beginPath(); g.roundRect(W / 2 + dx + (side < 0 ? -HALF : 272), ends - 13.5, 211, 27, 8); g.fill();
      g.beginPath(); box(W / 2 + dx + side * 265, ends, 17, 75 * ease.back(gear), 6); g.fill();
    }
    g.globalAlpha = 1;
  }
  // Les disques : du plus petit (au bout) au plus grand, pour que le grand passe devant.
  for (let i = PLATES.length - 1; i >= 0; i--) {
    const p = PLATES[i], at = lands[i];
    for (const side of [-1, 1]) {
      if (i === 0 && side < 0 && skipZero) continue;
      if (t < at - 0.3) continue;
      const k = ease.in(seg(t, at - 0.3, at));
      const x = lerp(side < 0 ? -90 : W + 90, W / 2 + side * p.x, k) + dx;
      plate(x, ends, p.w, p.h, p.r, p.color);
    }
  }
  if (t > clip - 0.22) {
    const k = ease.out(seg(t, clip - 0.22, clip));
    g.fillStyle = C.ink;
    for (const side of [-1, 1]) { g.beginPath(); box(lerp(side < 0 ? -60 : W + 60, W / 2 + side * 432, k) + dx, ends, 20, 68, 6); g.fill(); }
  }
}

// ——— Prologue : les abonnements s'empilent, jusqu'au ras-le-bol ———
// Des étiquettes comme on en voit dans toutes les apps, sans marque. Elles claquent de plus en plus vite ;
// la question se pose par-dessus ; le zéro tombe et les balaie. Instants comptés depuis le début du film.
// l et p : position et corps en paysage et en portrait.
const TICKETS = [
  // En portrait, l'image d'attente du fil est la première du film : une étiquette y est déjà posée.
  { at: -1, fr: 'ABONNEMENT REQUIS', en: 'SUBSCRIPTION REQUIRED', p: [540, 600, say(112, 98)], rot: -4, fill: C.ink, ink: C.paper },
  { at: 0.25, fr: '9,99 € / MOIS', en: '$9.99 / MONTH', l: [640, 372, 190], p: [500, 340, 150], rot: -6, fill: C.on, ink: C.ink },
  { at: 0.80, fr: 'ESSAI GRATUIT*', en: 'FREE TRIAL*', sub: say('*PUIS 12,99 € / MOIS', '*THEN $12.99 / MONTH'), l: [1260, 668, 150], p: [620, 905, 130], rot: 4, fill: C.yellow, ink: C.ink },
  { at: 1.25, fr: 'PASSE À PREMIUM', en: 'GO PREMIUM', l: [1190, 236, 128], p: [600, 160, say(108, 130)], rot: -3, fill: C.ink, ink: C.paper, badge: '1' },
  { at: 1.60, fr: '59,99 € / AN', en: '$59.99 / YEAR', l: [560, 800, 160], p: [430, 1120, 136], rot: 7, fill: C.blue, ink: C.on },
  { at: 1.88, fr: 'DÉBLOQUE TA SÉANCE', en: 'UNLOCK YOUR WORKOUT', l: [990, 505, 118], p: [560, 735, say(98, 88)], rot: -9, fill: C.on, ink: C.ink, badge: '3' },
  { at: 2.10, fr: '-50 % AUJOURD\'HUI SEULEMENT', en: '50% OFF TODAY ONLY', l: [1010, 925, 92], p: [570, 1262, say(72, 96)], rot: -4, fill: C.red, ink: C.on },
  { at: 2.28, fr: 'TU ES SÛR ? -30 %', en: 'ARE YOU SURE? -30%', l: [430, 160, 108], p: [330, 72, 88], rot: 5, fill: C.yellow, ink: C.ink },
  { at: 2.42, fr: 'RENOUVELLEMENT AUTO', en: 'AUTO-RENEWS', l: [1440, 440, 92], p: [770, 470, say(76, 104)], rot: 8, fill: C.on, ink: C.ink },
  { at: 2.54, fr: '7,99 € / SEMAINE', en: '$7.99 / WEEK', l: [340, 565, 108], p: [280, 800, 92], rot: -11, fill: C.ink, ink: C.paper, badge: '9' },
  { at: 2.64, fr: 'DERNIÈRE CHANCE', en: 'LAST CHANCE', l: [1560, 830, 108], p: [790, 1040, 94], rot: -7, fill: C.red, ink: C.on },
  { at: 2.72, fr: 'S\'ABONNER', en: 'SUBSCRIBE', l: [1590, 120, 118], p: [850, 292, 104], rot: 6, fill: C.blue, ink: C.on },
  { at: 2.79, fr: 'S\'ABONNER', en: 'SUBSCRIBE', l: [900, 705, 136], p: [300, 985, 112], rot: 3, fill: C.on, ink: C.ink },
  // la question, posée sur le tas
  { at: 2.95, ask: say(['MARRE DES', 'ABONNEMENTS ?'], ['SICK OF', 'SUBSCRIPTIONS?']), l: [W / 2, H / 2 + 6, 236], p: [W / 2, H / 2, 142], rot: -2.5 },
  // pendant qu'on la lit, ça continue sur les bords
  { at: 3.35, fr: 'S\'ABONNER', en: 'SUBSCRIBE', l: [236, 968, 104], p: [220, 1290, 92], rot: -5, fill: C.yellow, ink: C.ink, edge: true },
  { at: 3.65, fr: 'OFFRE LIMITÉE', en: 'LIMITED OFFER', l: [1668, 1004, 96], p: [820, 1170, 90], rot: 4, fill: C.on, ink: C.ink, edge: true },
  { at: 3.90, fr: 'PREMIUM+', en: 'PREMIUM+', l: [170, 76, 100], p: [890, 66, 92], rot: -8, fill: C.red, ink: C.on, edge: true }
].filter(k => pick(k.l, k.p)).map(k => {
  const [x, y, size] = pick(k.l, k.p);
  return { ...k, text: say(k.fr, k.en), x, y, size };
});
export const ASK_AT = TICKETS.find(k => k.ask).at;

function prologue(t) {
  const p = t + PRE;
  if (p < TICKETS[0].at || t > T.drop + 0.6) return;
  const blast = ease.out(seg(t, T.drop, T.drop + 0.55));
  const ix = W / 2 + (lay[0].zx - W / 2) * lay[0].zoom, iy = FLOOR - R * lay[0].zoom;
  // La question reste devant les étiquettes des bords : on la dessine en dernier.
  const order = [...TICKETS.filter(k => !k.ask), ...TICKETS.filter(k => k.ask)];
  for (const k of order) {
    if (p < k.at) continue;
    const i = TICKETS.indexOf(k);
    const land = ease.out(seg(p, k.at, k.at + (k.ask ? 0.12 : 0.1)));
    // Chaque nouvelle étiquette bouscule celles d'avant ; elles insistent ensuite, chacune à son rythme.
    let jx = 0, jy = 0;
    for (const later of TICKETS) {
      if (later.at <= k.at || p < later.at) continue;
      const d = p - later.at, a = (later.ask ? 9 : 5) * Math.exp(-22 * d);
      jx += a * Math.sin(80 * d + i); jy += a * Math.cos(70 * d + 2 * i);
    }
    const nag = k.ask ? 1 : 1 + 0.022 * Math.sin(2 * Math.PI * 2.6 * (p - k.at) + i * 1.7);
    // Le zéro tombe : tout part d'un coup, loin du point de chute.
    let dx = k.x - ix, dy = k.y - iy;
    const far = Math.hypot(dx, dy) || 1;
    dx /= far; dy /= far;
    const reach = (2300 + 90 * (i % 5)) * blast;
    const x = k.x + jx + dx * reach, y = k.y + jy + dy * reach + 520 * blast * blast;
    const rot = (k.rot + (i % 2 ? 1 : -1) * (110 + 12 * (i % 4)) * blast) * Math.PI / 180;
    const s = lerp(k.ask ? 1.5 : 1.7, 1, land) * nag;
    g.save();
    g.translate(x, y); g.rotate(rot); g.scale(s, s);
    if (k.ask) {
      const size = k.size, wide = Math.max(...k.ask.map(l => widthOf(l, size, 900)));
      const w = wide + pick(190, 96), h = 0.8 * size + 0.94 * size + 150;
      g.beginPath(); g.roundRect(-w / 2, -h / 2, w, h, 18);
      g.fillStyle = C.ink; g.fill();
      g.lineWidth = 8; g.strokeStyle = C.paper; g.stroke();
      const first = -h / 2 + 75 + 0.8 * size;
      type(k.ask[0], 0, first, { size, weight: 900, color: C.paper, align: 'center' });
      type(k.ask[1], 0, first + 0.94 * size, { size, weight: 900, color: C.yellow, align: 'center' });
    } else {
      const size = k.size, w = widthOf(k.text, size, 900) + 0.7 * size, h = size * 1.1 + (k.sub ? 0.46 * size : 0);
      g.beginPath(); g.roundRect(-w / 2, -h / 2, w, h, 14);
      g.fillStyle = k.fill; g.fill();
      g.lineWidth = 5; g.strokeStyle = C.ink; g.lineJoin = 'round'; g.stroke();
      const base = -h / 2 + 0.15 * size + 0.8 * size;
      type(k.text, 0, base, { size, weight: 900, color: k.ink, align: 'center' });
      if (k.sub) type(k.sub, 0, base + 0.44 * size, { size: 0.3 * size, weight: 700, color: k.ink, align: 'center', track: 0.05 });
      if (k.badge) {
        // La pastille des notifications : un rappel de plus.
        const bx = w / 2 - 8, by = -h / 2 + 8;
        g.beginPath(); g.arc(bx, by, 40, 0, 7);
        g.fillStyle = C.red; g.fill(); g.lineWidth = 5; g.strokeStyle = C.ink; g.stroke();
        type(k.badge, bx, by + 21, { size: 58, weight: 900, color: C.on, align: 'center' });
      }
    }
    g.restore();
  }
}

function opening(t) {
  g.fillStyle = C.paper; g.fillRect(-60, -60, W + 120, H + 120);
  const line = lineAt(t);

  // Le sol, tracé depuis le centre ; à T.turn il monte, s'épaissit et devient la barre.
  const up = ease.inOut(seg(t, T.turn, T.turn + 0.4));
  const lift = ease.out4(seg(t, T.lift, T.lift + 0.42));
  const bend = 14 * Math.sin(Math.PI * seg(t, T.lift, T.lift + 0.6));
  let shake = 0;
  T.land.forEach((at, i) => { if (t > at) shake += SHAKE[i] * Math.exp(-18 * (t - at)) * Math.sin(60 * (t - at)); });
  const barY = lerp(FLOOR, BY, up) - 44 * lift;

  // En portrait, le sol, le zéro et les mots sont vus de plus près quand le mot est court.
  const z = line.zoom;
  g.save();
  g.translate(W / 2, FLOOR); g.scale(z, z); g.translate(-W / 2, -FLOOR);
  if (up < 1) {
    const half = lerp(860 * ease.out(seg(t, T.drop - 0.02, T.drop + 0.32)), HALF, up);
    g.strokeStyle = C.ink; g.lineCap = 'round'; g.lineWidth = lerp(5, 17, up) / z;
    g.beginPath(); g.moveTo(W / 2 - half, barY); g.lineTo(W / 2 + half, barY); g.stroke();
  } else {
    barbell(t, { y: barY, dx: shake, bend, gear: seg(t, T.turn + 0.4, T.turn + 0.6), skipZero: true });
  }

  // Le mot à droite du zéro : il saute au premier contact, puis chaque mot chasse le précédent dans le sol.
  g.save();
  g.beginPath(); g.rect(0, 0, W, FLOOR - 3); g.clip();
  WORDS.forEach((word, i) => {
    const born = i ? T.swaps[i - 1] : T.drop;
    const dies = i < WORDS.length - 1 ? T.swaps[i] : T.turn - 0.08;
    if (t < born || t > dies + 0.2) return;
    const sink = ease.in(seg(t, dies, dies + 0.18));
    const y = FLOOR - (i ? 70 * (1 - ease.out(seg(t, born, born + 0.2))) + hop(t, born + 0.2, born + 0.36, 14) : hop(t, T.drop, T.drop + 0.36, 70)) + F1 * sink;
    const x = lay[i].tx + (line.i === i ? line.zx - lay[i].zx : 0);
    type(word, x, y, { size: F1, alpha: seg(t, born + (i ? 0.1 : 0), born + (i ? 0.18 : 0.08)) });   // le mot d'avant a le temps de s'enfoncer
  });
  g.restore();
  g.restore();

  // La phrase sous le sol, en deux temps ; elle s'efface quand le zéro se met à compter.
  const tailOut = seg(t, T.swaps[0] + 0.25, T.swaps[0] + 0.5);
  if (t > T.tail && tailOut < 1) {
    const size = pick(84, 108), track = pick(0.05, 0.03);
    // Une ligne en paysage, deux en portrait.
    const w0 = widthOf(TAIL[0] + pick(' ', ''), size, 600, track), w1 = widthOf(TAIL[1], size, 800, track);
    const x0 = pick(W / 2 - (w0 + w1) / 2, W / 2 - w0 / 2), x1 = pick(x0 + w0, W / 2 - w1 / 2);
    const base = FLOOR + pick(128, 156), base1 = base + pick(0, 116);
    rise(TAIL[0], x0, base, size, ease.out4(seg(t, T.tail, T.tail + 0.3)), { weight: 600, track, alpha: 1 - tailOut });
    const k = seg(t, T.tail2, T.tail2 + 0.12);
    if (k > 0) {
      // Un coup de tampon : le mot arrive trop grand et se pose.
      const s = lerp(1.35, 1, ease.out(k));
      g.save(); g.translate(x1 + w1 / 2, base1 - size * 0.4); g.scale(s, s);
      type(TAIL[1], -w1 / 2, size * 0.4, { size, weight: 800, track, alpha: k * (1 - tailOut) });
      g.restore();
    }
  }

  // Le mot CARRURE : maigre à l'arrivée, il prend du poids à chaque paire posée.
  if (t > T.turn + 0.1) {
    let weight = WEIGHTS[0];
    T.land.forEach((at, i) => { weight += (WEIGHTS[i + 1] - WEIGHTS[i]) * ease.back(seg(t, at, at + 0.34)); });
    const k = seg(t, T.turn + 0.1, T.turn + 0.45);
    type('CARRURE', W / 2, WORD.base + 26 * (1 - ease.out(k)), { size: WORD.size, weight, align: 'center', track: 0.01, alpha: k });
  }

  prologue(t);

  // Le zéro : chute, deux rebonds, il roule d'un mot à l'autre, puis pivote et se glisse sur la barre.
  if (t > 0.12) {
    g.save();
    g.translate(W / 2, FLOOR); g.scale(z, z); g.translate(-W / 2, -FLOOR);
    const squash = 0.18 * Math.sin(Math.PI * seg(t, T.drop, T.drop + 0.06)) + 0.08 * Math.sin(Math.PI * seg(t, 0.88, 0.92));
    const fall = lerp(-R - 30, FLOOR - R, ease.in(seg(t, 0.12, T.drop)));
    const rest = fall - hop(t, T.drop + 0.06, 0.88, 110) - hop(t, 0.92, 1.1, 26);
    const turn = ease.inOut(seg(t, T.turn, T.turn + 0.4));
    const slide = ease.in(seg(t, T.turn + 0.4, T.land[0]));
    const P0 = PLATES[0];
    const zw = lerp(2 * R * (1 + 0.55 * squash), P0.w, turn);
    const zh = lerp(2 * R * (1 - squash), P0.h, turn);
    const zx = lerp(lerp(line.zx, W / 2 - WAIT, turn), W / 2 - P0.x, slide) + (turn >= 1 ? shake : 0);
    const zy = lerp(rest + R * squash, barY + bend * 0.8, turn);
    const holeW = Math.min(lerp(2 * (R - RING), 0, ease.out(seg(turn, 0, 0.7))), zw - 14);
    const holeH = Math.min(lerp(2 * (R - RING), 290, turn), zh - 2 * RING * (1 - 0.5 * turn));
    plate(zx, zy, zw, zh, lerp(R, P0.r, turn), C.red, { w: holeW, h: holeH }, 5 / z);
    // Deux repères sur le flanc : on voit le disque rouler.
    if (turn < 0.2 && squash < 0.02) {
      const a = (zx - lay[0].zx) / R;
      g.fillStyle = C.ink; g.globalAlpha = 1 - turn * 5;
      for (const b of [a, a + Math.PI]) { g.beginPath(); g.arc(zx + (R - RING / 2) * Math.cos(b), zy + (R - RING / 2) * Math.sin(b), 6, 0, 7); g.fill(); }
      g.globalAlpha = 1;
    }
    g.restore();
  }
}

// ——— L'app. Cinq fonds ; un téléphone qui vient deux fois ; une idée par fond. ———
const FIELDS = [
  { color: C.red, text: C.on },
  { color: C.blue, text: C.on },
  { color: C.ink, text: C.paper },
  { color: C.ink, text: C.paper },
  { color: C.paper, text: C.ink }
];
const BIG = pick(1500, 1700);                  // rayon du disque qui sert de volet
const FALL = 0.4;

// Le téléphone : à son arrivée, puis pendant la série (entier : « plein écran » se montre en entier), puis pour la suite.
const BEZEL = 12;
const POSE = { first: pick({ x: 1175, y: 64, k: 1.36 }, { x: (W - 390 * 1.55) / 2, y: 456, k: 1.55 }),
  live: pick({ x: 1236, y: 34, k: 1.2 }, { x: 600, y: 410, k: 1.08 }),
  last: pick({ x: 1236, y: 34, k: 1.2 }, { x: (W - 390 * 1.4) / 2, y: 440, k: 1.4 }) };
function phoneAt(t) {
  const second = t > T.fields[1] + 1;
  const from = second ? T.fields[2] : T.fields[0], to = second ? T.fields[4] : T.fields[1];
  const enter = ease.out4(seg(t, from - 0.12, from + 0.42)), leave = ease.in(seg(t, to - 0.46, to - 0.06));
  const m = ease.inOut(seg(t, T.progress - 0.1, T.progress + 0.36));
  const [a, b, k] = second ? [POSE.live, POSE.last, m] : [POSE.first, POSE.first, 0];
  return { shown: enter > 0 && leave < 1, x: lerp(a.x, b.x, k), k: lerp(a.k, b.k, k),
    y: lerp(a.y, b.y, k) + (H + 40) * (1 - enter) + (H + 200) * leave };
}
const LINE_X = pick(120, 60), LINE_W = pick(950, 960);

// Des lignes centrées en hauteur, au corps qui tient dans la colonne.
function block(lines, max = pick(164, 160), mid = pick(560, 268), wide = LINE_W) {
  const size = Math.min(max, ...lines.map(l => Math.floor(wide / (widthOf(l.fit || l.text, 100) / 100))));
  const top = mid - (0.8 * size + 0.94 * size * (lines.length - 1)) / 2;
  return { size, bases: lines.map((_, i) => top + 0.8 * size + 0.94 * size * i) };
}
function lines(t, at, list, color, { out = 1e9, max, mid } = {}) {
  const b = block(list, max, mid);
  list.forEach((l, i) => {
    const k = ease.out4(seg(t, at + 0.1 + 0.09 * i, at + 0.44 + 0.09 * i)) - ease.in(seg(t, out + 0.05 * i, out + 0.2 + 0.05 * i));
    rise(typeof l.text === 'function' ? l.text(t) : l.text, LINE_X, b.bases[i], b.size, k, { color });
  });
  return b;
}
const two = (fr, en) => say(fr, en).map(text => ({ text }));
const label = (color, alpha = 1) => type('CARRURE', LINE_X, pick(126, 84), { size: pick(46, 42), color, track: 0.1, alpha });

function tap(t, at, x, y, color) {
  const down = seg(t, at - 0.2, at), ring = seg(t, at, at + 0.32);
  if (down <= 0 || ring >= 1) return;
  g.save();
  g.globalAlpha = 0.3 * (1 - ring); g.fillStyle = color;
  g.beginPath(); g.arc(x, y, 22 * ease.out(down), 0, 7); g.fill();
  if (ring > 0) { g.globalAlpha = 1 - ring; g.strokeStyle = color; g.lineWidth = 3; g.beginPath(); g.arc(x, y, lerp(22, 52, ease.out(ring)), 0, 7); g.stroke(); }
  g.restore();
}

// ——— Les exercices animés ———
// Comment un athlète se dessine sur chaque couleur : ton sur ton, seuls les muscles travaillés ressortent.
const LOOKS = {
  paper: { back: C.paper, body: '#d8cfbd', dark: '#a49a89', deep: '#5f594f', side: C.yellow, main: C.red },
  yellow: { back: C.yellow, body: '#fbf3dc', dark: '#cfa83f', deep: '#7d5f10', side: '#fbf3dc', main: C.red },
  blue: { back: C.blue, body: '#6f93f2', dark: '#3a62d6', deep: '#15358f', side: '#6f93f2', main: C.yellow },
  green: { back: C.green, body: '#6cc497', dark: '#2f9561', deep: '#0c5230', side: '#6cc497', main: C.yellow },
  red: { back: C.red, body: '#f2a29d', dark: '#dd5f59', deep: '#8f1d1a', side: '#f2a29d', main: C.yellow },
  hero: { body: '#e6decd', dark: '#a49a89', deep: '#5f594f', side: C.yellow, main: C.red }
};
function athlete(m, look, { x, floor, k, frame, line }) {
  const [x0, , x1, y1] = m.box;
  g.save();
  g.translate(x - ((x0 + x1) / 2) * k, floor - y1 * k); g.scale(k, k);
  paintMove(g, m, ((Math.floor(frame) % m.frames.length) + m.frames.length) % m.frames.length,
    layer => (layer === 'ground' ? 'transparent' : layer === 'ink' ? C.ink : look[layer]), line / k);
  g.restore();
}

// Un athlète par temps, devant un disque qui tourne d'un cran et change de couleur ; son nom à côté.
const STEPS = [
  { id: 'back_squat', name: two(['SQUAT', 'À LA BARRE'], ['BACK', 'SQUAT']), plate: C.yellow, k: 0.86, pose: 14 },
  { id: 'kettlebell_swing', name: two(['SWING AU', 'KETTLEBELL'], ['KETTLEBELL', 'SWING']), plate: C.paper, k: 0.86, pose: 8 },
  { id: 'pull_up', name: two(['TRACTIONS'], ['PULL-UPS']), plate: C.green, k: 0.86, pose: 8, up: 24 },
  { id: 'deadlift', name: two(['SOULEVÉ', 'DE TERRE'], ['DEADLIFT']), plate: C.yellow, k: 0.9, pose: 8 },
  { id: 'jump_squat', name: two(['SQUAT', 'SAUTÉ'], ['JUMP', 'SQUAT']), plate: C.paper, k: 0.82, pose: 10 }
];
const RACK = pick({ x: 1400, y: 640, r: 460, floor: 972, size: 236, wide: 780, mid: 500, count: 972 }, { x: 540, y: 890, r: 440, floor: 1210, size: 176, wide: 960, mid: 262, count: 1300 });
function cast(t) {
  let now = 0;
  T.steps.forEach((at, i) => { if (t >= at) now = i; });
  const { x, y, r, floor } = RACK;
  const spin = T.steps.reduce((a, at, i) => a + (i ? 0.72 * ease.out4(seg(t, at, at + 0.4)) : 0), -0.3);
  const enter = ease.out4(seg(t, T.fields[1] - 0.05, T.fields[1] + 0.3));
  g.save();
  g.beginPath(); g.rect(-60, -60, W + 120, floor + 60); g.clip();
  // Le disque : la nouvelle couleur s'ouvre depuis le centre.
  const at = T.steps[now], open = now ? ease.out(seg(t, at, at + 0.2)) : 1;
  const disc = (color, k) => { if (k <= 0) return; g.beginPath(); g.arc(x, y, r * k, 0, 7); g.fillStyle = color; g.fill(); g.lineWidth = 7; g.strokeStyle = C.ink; g.stroke(); };
  if (open < 1) disc(STEPS[now - 1].plate, 1);
  disc(STEPS[now].plate, open * enter);
  g.save(); g.translate(x, y); g.beginPath(); g.arc(0, 0, r * enter, 0, 7); g.clip();
  const size = r * 0.2, rr = r * 0.8, gap = size * 0.07;
  g.font = `800 ${size}px ${FACE}`; g.letterSpacing = '0px'; g.fillStyle = C.ink; g.textAlign = 'center'; g.textBaseline = 'alphabetic';
  for (const turn of [0, 2.094, 4.189]) {
    const w = [...'CARRURE'].map(ch => g.measureText(ch).width + gap), all = w.reduce((a, b) => a + b, 0);
    let px = -all / 2;
    [...'CARRURE'].forEach((ch, i) => { g.save(); g.rotate(spin + turn + (px + w[i] / 2) / rr); g.fillText(ch, 0, -rr + size * 0.36); g.restore(); px += w[i]; });
  }
  g.restore();
  // Celui d'avant s'enfonce dans le sol, le suivant en sort.
  STEPS.forEach((a, i) => {
    const born = T.steps[i], dies = T.steps[i + 1] ?? 99;
    if (t < born || t > dies + 0.14) return;
    const m = moves.find(m => m.id === a.id);
    const k = ease.out4(seg(t, born, born + 0.26)), sink = ease.in(seg(t, dies, dies + 0.14));
    athlete(m, LOOKS.hero, { x, floor: floor - (a.up || 0) + 900 * (1 - k + sink), k: a.k * pick(1, 0.92), frame: a.pose + (t - born) * m.fps * 1.35, line: 6 });
  });
  g.restore();
  g.strokeStyle = C.ink; g.lineWidth = 8; g.lineCap = 'butt';
  const half = pick(560, 600) * enter;
  g.beginPath(); g.moveTo(x - half, floor); g.lineTo(x + half, floor); g.stroke();
  // Le nom, et le compte des exercices.
  const b = block(STEPS[now].name, RACK.size, RACK.mid, RACK.wide);
  STEPS[now].name.forEach((l, i) => rise(l.text, LINE_X, b.bases[i], b.size, ease.out4(seg(t, at + 0.05 * i, at + 0.22 + 0.05 * i)), { color: C.on }));
  const cs = pick(84, 72);
  const n = type(String(now + 1), LINE_X, RACK.count, { size: cs, color: C.yellow });
  type(' / 153', LINE_X + n, RACK.count, { size: cs, weight: 600, color: C.on, alpha: enter });
  label(C.on, seg(t, T.fields[1] + 0.1, T.fields[1] + 0.4));
}

// Le mur : les 153 tombent un par un, du bas vers le haut, et ne s'arrêtent plus de bouger.
const GRID = pick({ cols: 17, rows: 9 }, { cols: 11, rows: 14 });      // 153 pile en paysage ; en portrait, une case de plus
const TINTS = ['paper', 'blue', 'yellow', 'green', 'red'];
const drop = (() => {                                                  // l'ordre de chute, dans chaque rangée
  const order = [];
  for (let row = GRID.rows - 1; row >= 0; row--) {
    const cols = Array.from({ length: GRID.cols }, (_, c) => c).sort((a, b) => ((a * 7 + row * 5) % GRID.cols) - ((b * 7 + row * 5) % GRID.cols));
    for (const c of cols) order.push(row * GRID.cols + c);
  }
  const at = [];
  order.forEach((cell, i) => { at[cell] = T.wall + 0.14 + (T.full - T.wall - 0.14) * (i / (order.length - 1)); });
  return at;
})();
function wall(t) {
  const cw = W / GRID.cols, ch = H / GRID.rows;
  let landed = 0;
  // Un pas en avant, très lent : le mur respire.
  const zoom = 1 + 0.05 * ease.inOut(seg(t, T.full, T.fields[2] + 0.4));
  g.save();
  g.translate(W / 2, H / 2); g.scale(zoom, zoom); g.translate(-W / 2, -H / 2);
  for (let i = GRID.cols * GRID.rows - 1; i >= 0; i--) {
    const at = drop[i], col = i % GRID.cols, row = Math.floor(i / GRID.cols);
    if (t >= at) landed++;
    const k = ease.in(seg(t, at - 0.2, at));
    if (k <= 0) continue;
    const y = row * ch - 620 * (1 - k) - hop(t, at, at + 0.12, 9), x = col * cw;
    const look = LOOKS[TINTS[(col * 2 + row * 3 + (col * row) % 2) % 5]];
    g.save();
    g.beginPath(); g.rect(x, y, cw + 0.6, ch + 0.6); g.clip();
    g.fillStyle = look.back; g.fillRect(x, y, cw + 1, ch + 1);
    const m = i < moves.length ? moves[(i * 62) % moves.length] : null;      // les variantes d'un même geste ne se suivent pas
    if (m) {
      const [x0, y0, x1, y1] = m.box, s = Math.min((cw - 12) / (x1 - x0), (ch - 14) / (y1 - y0));
      athlete(m, look, { x: x + cw / 2, floor: y + ch / 2 + (y1 - y0) * s / 2, k: s, frame: (t - T.wall) * m.fps + i * 5, line: 1.7 });
    } else {                                                           // la case de trop : un disque
      g.beginPath(); g.arc(x + cw / 2, y + ch / 2, ch * 0.36, 0, 7); g.arc(x + cw / 2, y + ch / 2, ch * 0.13, 0, 7);
      g.fillStyle = C.ink; g.fill('evenodd');
    }
    g.strokeStyle = C.ink; g.lineWidth = 3; g.strokeRect(x, y, cw, ch);
    g.restore();
  }
  g.restore();
  // La plaque du compteur : elle tombe la première, compte, puis s'agrandit pour la suite.
  const size = pick(196, 142), grow = ease.back(seg(t, T.all - 0.06, T.all + 0.16));
  const w = widthOf(say('153 EXERCICES', '153 EXERCISES'), size, 860) + pick(150, 96), h = size * 0.8 + pick(120, 100) + (0.94 * size + pick(84, 72)) * grow;
  const y = lerp(-300, H / 2, ease.in(seg(t, T.wall - 0.3, T.wall))) - hop(t, T.wall + 0.01, T.wall + 0.22, 26);
  g.beginPath(); g.roundRect(W / 2 - w / 2, y - h / 2, w, h, 22);
  g.fillStyle = C.ink; g.fill(); g.lineWidth = 9; g.strokeStyle = C.paper; g.stroke();
  const n = Math.round(lerp(5, 153, Math.min(1, landed / (GRID.cols * GRID.rows)))), base = y - h / 2 + pick(60, 50) + 0.8 * size;
  type(`${n} ${say('EXERCICES', 'EXERCISES')}`, W / 2, base, { size, weight: 860, color: C.paper, align: 'center' });
  if (t >= T.all) type(say('TOUS ANIMÉS.', 'ALL ANIMATED.'), W / 2, base + 0.94 * size, { size, weight: 860, color: C.yellow, align: 'center', alpha: seg(t, T.all, T.all + 0.08) });
  // Ce qui est gratuit et ce qui ne l'est pas, dit au même endroit.
  const small = say('GRATUIT DANS TON PROGRAMME. TOUT LE CATALOGUE AVEC LE PASS.', 'FREE IN YOUR PROGRAM. THE WHOLE CATALOGUE WITH THE PASS.');
  const fit = Math.min(pick(50, 42), 100 * (w - pick(110, 70)) / widthOf(small, 100, 700, 0.03));
  type(small, W / 2, base + 0.94 * size + pick(82, 70), { size: fit, weight: 700, track: 0.03, color: C.paper, align: 'center', alpha: seg(t, T.all + 0.12, T.all + 0.3) });
}

// ——— La série en plein écran : la couleur déborde du téléphone ———
const liveAt = t => live.frames[Math.max(0, Math.min(live.frames.length - 1, Math.floor((t - T.live - live.from) * live.fps + 1e-6)))];
const INKS = { blue: ['#1f4fd1', '#163a9b', C.on], green: ['#17804a', '#0f5a34', C.on], yellow: ['#f5b914', '#b98a0b', C.ink], orange: ['#e8742c', '#ab5019', C.ink], red: ['#d6302b', '#9c1f1b', C.on] };
// La même vague que dans l'app (surface(), public/js/ui/scene.js), prolongée de part et d'autre de l'écran.
function waves(t, words) {
  const f = liveAt(t), P = phoneAt(t), top = POSE.live.y;
  const path = (level, seed, lift) => {
    // Au-dessus de l'écran du téléphone, la couleur finit de remplir l'image.
    const over = Math.max(0, level - 1) / 0.12;
    const base = top + 844 * P.k * (1 - Math.min(1, level)) - over * (top + 160);
    g.beginPath(); g.moveTo(-60, H + 60);
    for (let x = -60; x <= W + 60; x += 10) {
      const u = (x - P.x) / P.k, swing = 5 + Math.min(9, Math.abs(f.vel) * 9), d = (u - f.x) / Math.max(60, f.r * 1.15);
      const wave = Math.sin(u * 0.013 + f.t * 1.25 + seed) * swing + Math.sin(u * 0.027 - f.t * 1.9 + seed * 2) * swing * 0.45 - f.vel * 26 * Math.exp(-d * d);
      g.lineTo(x, base + (wave - lift) * P.k);
    }
    g.lineTo(W + 60, H + 60); g.closePath();
  };
  words(C.paper);
  for (const [color, level, seed] of f.layers) {
    const [main, dark, on] = INKS[color];
    for (const [s, lift, ink] of [[seed + 1.1, 9, dark], [seed, 0, main]]) {
      path(level, s, lift); g.fillStyle = ink; g.fill();
      g.save(); g.clip(); words(on); g.restore();
    }
  }
}
// Ce qui s'écrit à gauche : la promesse, le compte géant, le record. Écrit deux fois, au sec et sous la couleur.
function setWords(t, color) {
  label(color, seg(t, T.live + 0.1, T.live + 0.4));
  const promise = two(['TA SÉRIE,', 'EN PLEIN ÉCRAN.'], ['YOUR SET,', 'FULL SCREEN.']);
  lines(t, T.live, promise, color, { out: pick(T.reps[0] - 0.22, T.record - 0.05), max: pick(164, 146), mid: pick(560, 238) });
  let n = 0;
  T.reps.forEach((at, i) => { if (t >= at) n = i + 1; });
  const out = ease.in(seg(t, T.record - 0.08, T.record + 0.1));
  if (n && out < 1) {
    const at = T.reps[n - 1], size = pick(1010, 640), pop = 1 + 0.16 * (1 - ease.out(seg(t, at, at + 0.2)));
    const x = pick(LINE_X + 400, 306), base = pick(960, 1150);
    g.save(); g.translate(x, base - 0.4 * size); g.scale(pop * (1 - 0.5 * out), pop * (1 - 0.5 * out));
    type(String(n), 0, 0.4 * size, { size, weight: 860, color, align: 'center', alpha: 1 - out });
    g.restore();
  }
  if (t > T.record) lines(t, T.record - 0.02, two(['NOUVEAU', 'RECORD.'], ['NEW', 'RECORD.']), color, { out: T.progress - 0.16, max: pick(250, 146), mid: pick(560, 238) });
}
// Les progrès, sur le jaune du record : 32 séances, et le zéro du début retombe.
function progress(t) {
  const at = T.progress, color = C.ink;
  const n = t => Math.round(32 * ease.out(seg(t, at + 0.3, at + 1.0)));
  const b = lines(t, at, [{ text: t => `${n(t)} ${say('SÉANCES.', 'WORKOUTS.')}`, fit: say('32 SÉANCES.', '32 WORKOUTS.') }, { text: '' }], color, { max: pick(190, 156) });
  const size = b.size, r = 0.4 * size, base = b.bases[1] + 0.1 * size;
  if (t <= T.zero - 0.34) return;
  const squash = 0.18 * Math.sin(Math.PI * seg(t, T.zero, T.zero + 0.06));
  const cy = lerp(-r - 20, base - r, ease.in(seg(t, T.zero - 0.34, T.zero))) - hop(t, T.zero + 0.06, T.zero + 0.4, 70) - hop(t, T.zero + 0.44, T.zero + 0.6, 16);
  plate(LINE_X + r, cy + r * squash, 2 * r * (1 + 0.55 * squash), 2 * r * (1 - squash), r, C.red, { w: 2 * (r - 0.366 * r), h: 2 * (r - 0.366 * r) * (1 - squash) }, 5);
  type(say('€.', 'BUCKS.'), LINE_X + 2 * r + 0.12 * size, base - hop(t, T.zero, T.zero + 0.34, 46), { size, color, alpha: seg(t, T.zero, T.zero + 0.08) });
}

// Ce que montre l'écran, en points de l'app (390 × 844).
function screen(t) {
  const b = meta.boxes, f3 = T.fields[3];
  if (t < T.fields[1] + 1) { g.drawImage(shots.today, 0, 0, 390, 844); return; }
  const set = () => g.drawImage(live.shots[liveAt(t).img], 0, 0, 390, 844);
  const push = ease.out4(seg(t, T.progress - 0.2, T.progress + 0.14));
  if (push <= 0) {
    set();
    tap(t, T.go, 195, 803, C.ink);
    return;
  }
  // Les progrès : la page défile jusqu'aux extras du Pass ; un appui l'ouvre, la croix le ferme.
  const long = meta.long, target = Math.min(b['long.balance'][1] - 470, long.height - (844 - long.tabsTop) - long.view);   // sans aller jusqu'aux onglets de la capture
  const scroll = target * ease.inOut(seg(t, T.progress + 1.7, f3 + 0.3));
  if (push < 1) { g.save(); g.translate(-390 * push, 0); set(); g.restore(); }
  g.save();
  g.translate(390 * (1 - push), 0);
  g.save(); g.beginPath(); g.rect(0, 0, 390, long.view); g.clip();
  g.drawImage(shots['progress-long'], 0, -scroll, 390, long.height);
  const card = b['long.balance'];
  tap(t, T.open, card[0] + card[2] / 2, card[1] + card[3] / 2 - scroll, C.ink);
  g.restore();
  g.drawImage(shots.progress, 0, long.tabsTop * 3, 1170, (844 - long.tabsTop) * 3, 0, long.tabsTop, 390, 844 - long.tabsTop);
  const open = ease.out4(seg(t, T.open + 0.05, T.open + 0.42)) - ease.in(seg(t, T.close + 0.05, T.close + 0.38));
  if (open > 0) {
    const sh = b['pass.sheet'];
    g.fillStyle = `rgba(20, 19, 18, ${0.5 * open})`; g.fillRect(0, 0, 390, 844);
    g.save();
    g.translate(0, sh[1] + (sh[3] + 10) * (1 - open));
    g.beginPath(); g.roundRect(0, 0, 390, sh[3] + 40, 14); g.clip();
    g.drawImage(shots.pass, 0, 0, 390, sh[3]);
    g.restore();
    const x = b['pass.close'];
    tap(t, T.close, x[0] + x[2] / 2, x[1] + x[3] / 2, C.ink);
  }
  g.restore();
}

function phone(t) {
  if (t < T.fields[0] - 0.2 || t > T.fields[4]) return;
  const P = phoneAt(t);
  if (!P.shown) return;
  const w = 390 * P.k, h = 844 * P.k, r = 44 * P.k;
  g.fillStyle = C.ink;
  g.beginPath(); g.roundRect(P.x - BEZEL, P.y - BEZEL, w + 2 * BEZEL, h + 2 * BEZEL, r + BEZEL); g.fill();
  if (t > T.fields[2] - FALL) { g.strokeStyle = C.slate; g.lineWidth = 3; g.stroke(); }
  g.save();
  g.beginPath(); g.roundRect(P.x, P.y, w, h, r); g.clip();
  g.translate(P.x, P.y); g.scale(P.k, P.k);
  g.fillStyle = C.paper; g.fillRect(0, 0, 390, 844);
  screen(t);
  g.restore();
}

function copy(i, t) {
  const at = T.fields[i], color = FIELDS[i].text;
  if (i === 0) {
    label(color, seg(t, at + 0.1, at + 0.4));
    lines(t, at, two(['UN PROGRAMME', 'À TA MESURE.'], ['A PLAN BUILT', 'AROUND YOU.']), color);
  }
  if (i === 1) {
    if (t < T.wall + 1.2) cast(t);
    if (t > T.wall - 0.3) wall(t);
  }
  if (i === 2) {
    if (t < T.progress + 0.2) waves(t, ink => setWords(t, ink));
    else { g.fillStyle = C.yellow; g.fillRect(-60, -60, W + 120, H + 120); label(C.ink); }
    if (t > T.progress) progress(t);
  }
  if (i === 3) {
    label(color, seg(t, at + 0.1, at + 0.4));
    lines(t, at, two(['UN PASS FACULTATIF.', '0,99 €, UNE FOIS.'], ['ONE OPTIONAL PASS.', '$0.99, ONCE.']), color, { out: T.close - 0.05 });
    lines(t, T.close + 0.1, two(['PAS D\'ABONNEMENT.', 'IL NE REVIENT PAS.'], ['NO SUBSCRIPTION.', 'NO RENEWAL.']), color);
  }
}

// La fin : le papier revient, la barre chargée se pose sur le nom, la phrase du début signe. Puis une plaque
// rouge tombe comme un dernier disque : l'app est là. Le nom se range au-dessus et saute sous le choc.
function ending(t) {
  const at = T.fields[4];
  const room = ease.inOut(seg(t, T.store - 0.44, T.store - 0.04));
  const jolt = hop(t, T.store + 0.01, T.store + 0.27, 26) + hop(t, T.store + 0.29, T.store + 0.43, 7);
  g.save();
  g.translate(W / 2, lerp(0, TUCK.y, room) - jolt);
  g.scale(lerp(1, TUCK.s, room), lerp(1, TUCK.s, room));
  g.translate(-W / 2, 0);
  const fall = ease.in(seg(t, T.bar - 0.36, T.bar));
  const y = lerp(-420, BY, fall) - hop(t, T.bar + 0.02, T.bar + 0.3, 40) - hop(t, T.bar + 0.32, T.bar + 0.46, 10);
  const weight = lerp(620, 860, ease.back(seg(t, T.bar, T.bar + 0.34)));
  const k = ease.out4(seg(t, at + 0.06, at + 0.45));
  type('CARRURE', W / 2, WORD.base + 60 * (1 - k), { size: WORD.size, weight, align: 'center', track: 0.01, alpha: seg(t, at + 0.06, at + 0.2) });
  if (t > T.bar - 0.36) barbell(1e3, { y, lands: [0, 0, 0], clip: 0 });
  const s = ease.out4(seg(t, T.sign, T.sign + 0.4));
  if (s > 0) {
    g.save(); g.beginPath(); g.rect(0, WORD.base + 42, W, 80); g.clip();
    type(SIGN, W / 2, WORD.base + 102 + 70 * (1 - s), { size: pick(58, say(54, 62)), weight: 700, color: C.muted, align: 'center', track: 0.07 });
    g.restore();
  }
  g.restore();
  if (t > T.store - 0.36) {
    const y = lerp(-STORE.h, STORE.y, ease.in(seg(t, T.store - 0.36, T.store))) - hop(t, T.store + 0.02, T.store + 0.26, 30) - hop(t, T.store + 0.28, T.store + 0.4, 8);
    plate(W / 2, y, STORE.w, STORE.h, 34, C.red, null, 7);
    const top = y - 0.04 * STORE.size - (0.8 + 0.94 * (STORE.lines.length - 1)) * STORE.size / 2;
    STORE.lines.forEach((text, i) => type(text, W / 2, top + (0.8 + 0.94 * i) * STORE.size, { size: STORE.size, weight: 860, color: C.on, align: 'center', track: 0.02 }));
  }
}

// ——— L'image f ———
export function draw(f) {
  const t = f / FPS - PRE;          // T compte à partir de la fin du prologue
  if (!lay) layout();
  g.setTransform(1, 0, 0, 1, 0, 0);
  g.globalAlpha = 1;
  g.fillStyle = C.ink; g.fillRect(0, 0, W, H);

  // Quel fond est posé, lequel est en train de tomber.
  let cur = -1;
  T.fields.forEach((at, i) => { if (t >= at) cur = i; });
  const next = cur + 1 < T.fields.length && t >= T.fields[cur + 1] - FALL ? cur + 1 : -1;

  // Chaque fond qui se pose secoue un peu l'image.
  let shake = 0;
  [...T.fields, T.wall, T.all, T.record, T.store].forEach(at => { if (t >= at) shake += 12 * Math.exp(-14 * (t - at)) * Math.sin(52 * (t - at)); });
  // Les étiquettes du prologue cognent de plus en plus fort ; la chute du zéro secoue tout.
  if (t < T.drop) TICKETS.forEach((k, i) => { const d = t + PRE - k.at; if (d >= 0) shake += (k.ask ? 16 : 3 + 0.5 * i) * Math.exp(-20 * d) * Math.sin(70 * d); });
  if (t >= T.drop && t < T.drop + 1) shake += 20 * Math.exp(-12 * (t - T.drop)) * Math.sin(50 * (t - T.drop));
  g.translate(0, shake);

  if (cur < 0) opening(t);
  else {
    g.fillStyle = FIELDS[cur].color; g.fillRect(-60, -60, W + 120, H + 120);
    if (cur < 4) copy(cur, t); else ending(t);
  }
  if (next >= 0) {
    const cy = lerp(-BIG - 20, -60, ease.in(seg(t, T.fields[next] - FALL, T.fields[next])));
    g.beginPath(); g.arc(W / 2, cy, BIG, 0, 7);
    g.fillStyle = FIELDS[next].color; g.fill();
    g.strokeStyle = C.ink; g.lineWidth = 6; g.stroke();
  }
  phone(t);
}
