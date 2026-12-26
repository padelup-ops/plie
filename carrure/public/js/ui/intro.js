// L'ouverture de l'accueil, dirigée comme un court film graphique : le prix d'abord.
//   1. Le « 0 » du prix est un disque de fonte. Il tombe, rebondit, et se lit : « 0 € ».
//   2. Le sol sur lequel il a rebondi monte et devient la barre ; le zéro pivote et s'y glisse.
//   3. Chaque paire de disques qui se pose fait prendre du poids au mot CARRURE
//      (la police est variable : la graisse est animée) et amène une promesse à l'écran.
//   4. La barre est soulevée ; la phrase du début revient en signature.
// Tout est une fonction du temps : render(t) dessine l'image de l'instant t, sans mémoire.

import { s } from './dom.js';
import { seg, lerp, ease, hop } from './motion.js';

const CX = 180;            // la scène fait 360 × 280
const FLOOR = 150;         // le sol du premier plan, qui deviendra la barre
const BAR = 104;           // hauteur de la barre chargée
const R = 41;              // rayon du zéro : la hauteur de capitale du « € » à côté
const RING = 15;           // épaisseur du zéro, celle des fûts de la police en graisse 800
const SIZE = 100;          // corps du « € »

const DROP = 0.5;          // premier contact avec le sol
const TURN = 2.2;          // le zéro quitte la phrase
export const LAND = [2.75, 3.2, 3.65];   // les trois paires de disques se posent
const CLIP = 3.9;          // les stop-disques
const LIFT = 4.05;         // la barre décolle
export const INTRO = { duration: 4.9, cues: [DROP, ...LAND] };

// Demi-barre gauche ; la droite est son miroir. Le premier disque de gauche est le zéro du prix.
const PLATES = [
  { x: 91, w: 14, h: 116, r: 5, tone: 'red' },
  { x: 76, w: 12, h: 90, r: 4.5, tone: 'blue' },
  { x: 63, w: 10, h: 64, r: 4, tone: 'yellow' }
];
const WEIGHTS = [100, 380, 620, 860];   // graisse du mot avant, puis après chaque paire
const SHAKE = [2.4, 1.8, 1.4];

const n = v => Math.round(v * 100) / 100;

// Rectangle arrondi centré, en tracé.
function box(cx, cy, w, h, r) {
  r = Math.max(0, Math.min(r, w / 2, h / 2));
  const x = cx - w / 2, y = cy - h / 2;
  return `M${n(x + r)},${n(y)}h${n(w - 2 * r)}a${n(r)},${n(r)} 0 0 1 ${n(r)},${n(r)}v${n(h - 2 * r)}a${n(r)},${n(r)} 0 0 1 ${n(-r)},${n(r)}` +
    `h${n(-(w - 2 * r))}a${n(r)},${n(r)} 0 0 1 ${n(-r)},${n(-r)}v${n(-(h - 2 * r))}a${n(r)},${n(r)} 0 0 1 ${n(r)},${n(-r)}z`;
}

export function buildIntro({ sym = '€', symFirst = false, tail = '', sign = '', label = '', word = 'CARRURE' } = {}) {
  const svg = s('svg', { viewBox: '0 0 360 280', class: 'intro-stage', role: 'img', 'aria-label': label });

  const tailEl = s('text', { x: CX, y: 190, 'text-anchor': 'middle', class: 'i-type i-ink', 'font-size': 24, 'font-weight': 600, 'letter-spacing': '0.05em' }, tail);
  const symEl = s('text', { x: 0, y: FLOOR, class: 'i-type i-ink', 'font-size': SIZE, 'font-weight': 800 }, sym);
  const wordEl = s('text', { x: CX, y: 246, 'text-anchor': 'middle', class: 'i-type i-ink', 'font-size': 80, 'letter-spacing': '0.01em' }, word);
  const signEl = s('text', { x: CX, y: 272, 'text-anchor': 'middle', class: 'i-type i-muted', 'font-size': 17, 'font-weight': 700, 'letter-spacing': '0.07em' }, sign);

  // La barre et tout ce qu'elle porte bougent ensemble (secousses, levée).
  const rig = s('g', {});
  const bar = s('path', { class: 'i-bar' });
  const sleeves = [-1, 1].map(side => s('rect', { x: side < 0 ? 38 : 260, width: 62, height: 8, rx: 2.5, class: 'i-ink' }));
  const stops = [-1, 1].map(() => s('path', { class: 'i-ink' }));
  const plates = PLATES.flatMap((p, i) => [-1, 1].map(side => ({ p, i, side, el: s('path', { class: `i-plate i-${p.tone}`, 'fill-rule': 'evenodd' }) })));
  const clips = [-1, 1].map(side => ({ side, el: s('path', { class: 'i-ink' }) }));
  rig.append(bar, ...sleeves, ...stops, ...clips.map(c => c.el), ...plates.slice().reverse().map(q => q.el));
  svg.append(tailEl, symEl, wordEl, signEl, rig);

  // Place du zéro et du symbole : le groupe « 0 € » est centré, dans l'ordre de la langue.
  const lay = { zx: 148, sx: 199, measured: false };
  function measure() {
    let w = 0;
    try { w = symEl.getComputedTextLength(); } catch { /* pas encore affiché */ }
    lay.measured = w > 0;
    if (!w) w = 0.53 * SIZE * [...sym].length;
    const left = CX - (2 * R + 10 + w) / 2;
    if (symFirst) { lay.sx = left; lay.zx = left + w + 10 + R; } else { lay.zx = left + R; lay.sx = left + 2 * R + 10; }
  }
  measure();

  function render(t) {
    if (!lay.measured && svg.isConnected) measure();

    // -- La barre : d'abord le sol, tracé depuis le centre ; puis elle monte et s'épaissit.
    const rise = ease.inOut(seg(t, TURN, TURN + 0.36));
    const lift = ease.out4(seg(t, LIFT, LIFT + 0.42));
    const bend = 4 * Math.sin(Math.PI * seg(t, LIFT, LIFT + 0.6));     // les bouts traînent un peu à la levée
    const half = lerp(126 * ease.out(seg(t, 0.3, 0.62)), 142, rise);
    const barY = lerp(FLOOR, BAR, rise);
    bar.setAttribute('d', `M${n(CX - half)},${n(barY + bend)}Q${CX},${n(barY - bend * 0.6)} ${n(CX + half)},${n(barY + bend)}`);
    bar.setAttribute('stroke-width', n(lerp(1.5, 5, rise)));
    bar.setAttribute('stroke-opacity', n(lerp(0.4, 1, rise) * seg(t, 0.3, 0.36)));

    let shake = 0;
    LAND.forEach((at, i) => { if (t > at) shake += SHAKE[i] * Math.exp(-18 * (t - at)) * Math.sin(60 * (t - at)); });
    rig.setAttribute('transform', `translate(${n(shake)},${n(-12 * lift)})`);

    const gear = seg(t, TURN + 0.22, TURN + 0.4);
    const ends = barY + bend * 0.8;
    sleeves.forEach(el => { el.setAttribute('y', n(ends - 4)); el.setAttribute('opacity', n(gear)); });
    stops.forEach((el, i) => el.setAttribute('d', gear > 0 ? box(i ? 258 : 102, ends, 5, 22 * ease.back(gear), 2) : ''));

    // -- Le zéro : chute, deux rebonds, puis il pivote (de face : un anneau ; de côté : un disque plein).
    const squash = 0.18 * Math.sin(Math.PI * seg(t, DROP, DROP + 0.06)) + 0.08 * Math.sin(Math.PI * seg(t, 0.88, 0.92));
    const fall = lerp(-R - 12, FLOOR - R, ease.in(seg(t, 0.14, DROP)));
    const rest = fall - hop(t, DROP + 0.06, 0.88, 32) - hop(t, 0.92, 1.1, 8);
    const turn = ease.inOut(seg(t, TURN, TURN + 0.32));
    const slide = ease.in(seg(t, TURN + 0.32, LAND[0]));
    const P0 = PLATES[0];
    const zw = lerp(2 * R * (1 + 0.55 * squash), P0.w, turn);
    const zh = lerp(2 * R * (1 - squash), P0.h, turn);
    const zx = lerp(lerp(lay.zx, 20, turn), P0.x, slide);
    const zy = lerp(rest + R * squash, ends, turn);
    const zr = lerp(R, P0.r, turn);
    const holeW = Math.min(lerp(2 * (R - RING), 0, ease.out(seg(turn, 0, 0.7))), zw - 6);
    const holeH = Math.min(lerp(2 * (R - RING), 84, turn), zh - 2 * RING * (1 - 0.5 * turn));
    plates[0].el.setAttribute('d', box(zx, zy, zw, zh, zr) + (holeW > 0.6 ? box(zx, zy, holeW, holeH, Math.min(holeW, holeH) / 2) : ''));
    plates[0].el.setAttribute('opacity', t < 0.14 ? 0 : 1);

    // -- Les autres disques arrivent par le bout de la barre et accélèrent jusqu'au contact.
    for (const q of plates.slice(1)) {
      const at = LAND[q.i];
      const k = ease.in(seg(t, at - 0.24, at));
      const target = q.side < 0 ? q.p.x : 360 - q.p.x;
      const from = q.side < 0 ? -14 : 374;
      q.el.setAttribute('d', t > at - 0.24 ? box(lerp(from, target, k), ends, q.p.w, q.p.h, q.p.r) : '');
    }
    for (const c of clips) {
      const k = ease.out(seg(t, CLIP - 0.2, CLIP));
      c.el.setAttribute('d', t > CLIP - 0.2 ? box(lerp(c.side < 0 ? -10 : 370, c.side < 0 ? 53 : 307, k), ends, 6, 20, 2) : '');
    }

    // -- La phrase du prix : le symbole sursaute au contact, la suite arrive, puis tout laisse la place.
    const out = seg(t, TURN - 0.1, TURN + 0.08);
    symEl.setAttribute('x', n(lay.sx + 14 * ease.in(out)));
    symEl.setAttribute('y', n(FLOOR - hop(t, DROP, 0.84, 20)));
    symEl.setAttribute('opacity', n(seg(t, DROP, DROP + 0.07) * (1 - out)));
    tailEl.setAttribute('y', n(190 + 8 * (1 - ease.out(seg(t, 0.92, 1.2))) - 6 * out));
    tailEl.setAttribute('opacity', n(seg(t, 0.92, 1.16) * (1 - out)));

    // -- Le mot : maigre à l'arrivée, il prend du poids (et de la largeur) à chaque paire posée.
    let weight = WEIGHTS[0];
    LAND.forEach((at, i) => { weight += (WEIGHTS[i + 1] - WEIGHTS[i]) * ease.back(seg(t, at, at + 0.34)); });
    wordEl.style.fontWeight = Math.round(weight);
    wordEl.setAttribute('opacity', n(seg(t, TURN + 0.1, TURN + 0.38)));
    wordEl.setAttribute('y', n(246 + 8 * (1 - ease.out(seg(t, TURN + 0.1, TURN + 0.42)))));

    signEl.setAttribute('opacity', n(seg(t, LIFT + 0.2, LIFT + 0.6)));
  }

  return { el: svg, render, measure };
}
