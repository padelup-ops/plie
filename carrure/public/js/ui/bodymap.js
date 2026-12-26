// La carte du corps : un mannequin stylisé, face et dos, dont chaque groupe musculaire se colore.
// Dessin original de l'app, fait de formes simples. Chaque muscle porte data-m="identifiant".

import { s, h } from './dom.js';
import { MUSCLES } from '../data/schema.js';
import { L } from '../i18n.js';

const W = 200, H = 420;

// Formes d'un seul côté (gauche à l'écran) ; l'autre côté est le miroir autour de x = 100.
// e = ellipse [cx, cy, rx, ry, rotation], p = tracé.
const FRONT = {
  shoulders: [{ e: [61, 92, 16, 15, -18] }],
  chest:     [{ p: 'M98 78 C88 76 76 79 71 88 C68 98 71 110 80 114 C88 117 96 115 98 110 Z' }],
  biceps:    [{ e: [51, 128, 10.5, 23, 8] }],
  forearms:  [{ e: [41, 178, 8.5, 25, 10] }],
  abs:       [{ r: [85.5, 118, 13, 17, 5] }, { r: [85.5, 138, 13, 17, 5] }, { r: [86, 158, 12.5, 19, 5] }],
  obliques:  [{ p: 'M82 118 C76 119 72 120 71 124 C70 140 71 158 75 174 C77 178 80 180 82 180 Z' }],
  quads:     [{ p: 'M73 194 C66 214 65 250 70 286 C72 296 86 298 90 288 C95 262 96 224 94 196 C90 190 78 190 73 194 Z' }],
  adductors: [{ p: 'M96 198 C97 216 97 240 94 262 C98 256 100 236 100 204 Z' }]
};
const BACK = {
  upper_back: [{ p: 'M100 62 C94 66 84 72 74 78 C80 86 90 100 100 122 Z' }],
  shoulders:  [{ e: [61, 92, 16, 15, -18] }],
  lats:       [{ p: 'M97 126 C90 108 82 96 73 90 C69 104 70 126 76 146 C82 156 92 160 97 160 Z' }],
  triceps:    [{ e: [51, 128, 10.5, 23, 8] }],
  forearms:   [{ e: [41, 178, 8.5, 25, 10] }],
  lower_back: [{ p: 'M98 164 C92 164 84 162 79 156 C78 166 80 178 84 186 C90 188 96 188 98 186 Z' }],
  glutes:     [{ p: 'M98 192 C88 188 76 190 72 200 C69 212 74 226 84 228 C92 229 98 224 98 216 Z' }],
  hamstrings: [{ p: 'M72 234 C67 252 68 276 72 292 C76 300 88 300 91 292 C95 274 96 252 94 234 C88 230 78 230 72 234 Z' }],
  calves:     [{ p: 'M74 312 C69 326 70 348 76 366 C79 372 86 372 88 366 C92 346 93 326 90 312 C86 306 78 306 74 312 Z' }]
};

// La silhouette derrière les muscles (tête, cou, tronc, bras, jambes, mains, pieds).
const BODY = [
  { e: [100, 30, 16, 20, 0] },
  { r: [92, 46, 16, 20, 6] },
  { p: 'M100 60 C86 62 70 70 58 78 C48 86 44 100 44 112 L40 150 C36 170 32 190 32 204 C32 210 40 212 42 206 L52 160 C56 150 62 140 66 132 C66 150 66 170 68 188 C62 220 62 262 68 296 C66 312 66 340 72 372 L70 392 C70 398 90 398 90 392 L90 372 C94 348 95 322 92 300 C96 270 98 236 100 206 Z' },
  { e: [36, 212, 7, 10, 10] }
];

function shape(def, cls, mirror) {
  const flip = mirror ? { transform: `translate(${W} 0) scale(-1 1)` } : {};
  if (def.e) {
    const [cx, cy, rx, ry, rot] = def.e;
    return s('ellipse', { cx, cy, rx, ry, class: cls, transform: `${flip.transform || ''} rotate(${rot} ${cx} ${cy})`.trim() });
  }
  if (def.r) {
    const [x, y, w, hh, r] = def.r;
    return s('rect', { x, y, width: w, height: hh, rx: r, class: cls, ...flip });
  }
  return s('path', { d: def.p, class: cls, ...flip });
}

function figure(shapes, opts) {
  const g = s('g', {});
  for (const def of BODY) { g.append(shape(def, 'body', false)); g.append(shape(def, 'body', true)); }
  for (const [m, defs] of Object.entries(shapes)) {
    const cls = `muscle ${opts.classOf?.(m) || ''}`.trim();
    const grp = s('g', { class: cls, 'data-m': m });
    grp.append(s('title', {}, L(MUSCLES[m])));
    for (const def of defs) { grp.append(shape(def, '', false)); grp.append(shape(def, '', true)); }
    if (opts.onPick) {
      grp.setAttribute('tabindex', '0');
      grp.setAttribute('role', 'button');
      grp.setAttribute('aria-label', L(MUSCLES[m]));
      grp.addEventListener('click', () => opts.onPick(m));
      grp.addEventListener('keydown', e => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); opts.onPick(m); } });
    }
    g.append(grp);
  }
  return g;
}

// opts.classOf(muscle) -> classe CSS ('ready' | 'recovering' | 'tired' | 'hit' | 'hit2' | '')
// opts.onPick(muscle)  -> rend les muscles cliquables
// opts.sides           -> ['front', 'back'] par défaut
export function bodyMap(opts = {}) {
  const sides = opts.sides || ['front', 'back'];
  const wrap = h('div', { class: `bodymap ${opts.class || ''}`.trim() });
  for (const side of sides) {
    const svg = s('svg', { viewBox: `24 6 ${W - 48} ${H - 22}`, role: 'img', 'aria-label': opts.label || '', class: `figure ${side}` });
    svg.append(figure(side === 'front' ? FRONT : BACK, opts));
    wrap.append(h('figure', {}, svg, opts.captions ? h('figcaption', { text: opts.captions[side] }) : null));
  }
  return wrap;
}

// Muscles d'une liste d'exercices : principal = 'hit', secondaire = 'hit2'.
export function musclesClass(primary, secondary = []) {
  const p = new Set(primary), q = new Set(secondary);
  return m => (p.has(m) ? 'hit' : q.has(m) ? 'hit2' : '');
}
