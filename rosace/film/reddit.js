// ROSACE : la démonstration pour Reddit et X. 40,2 secondes, 1080 × 1350 (4:5), 60 images par seconde, en anglais.
// L'app est filmée pour de vrai sur le simulateur de l'iPhone Duo, fermé puis ouvert : un doigt s'en sert
// (Rosace/Demo.swift). Autour, les phrases, l'appareil et la marque. Tout se lit sans le son.
// Le temps des prises est étiré de peu entre deux gestes, pour que chaque appui tombe sur un temps de la musique
// (0,6 s). Les gestes sont dans footage/marks.js, écrits par reddit_prepare.py.
// Chaque image est une fonction de son numéro : draw(f) ne dépend d'aucune image précédente.
import MARKS from './footage/marks.js';

const W = 1080, H = 1350;
export const FPS = 60;
export const DURATION = 40.2;
export const FRAMES = Math.round(DURATION * FPS);
export const CUTS = [];

const C = { top: '#f3f4fc', low: '#e2e6f8', ink: '#17204a', sub: '#5c6480', blue: '#3661e3', white: '#ffffff', body: '#0b0b0e', edge: '#2b2d36' };
const FACE = '"Inter Display", Inter, sans-serif';

// ——— Le temps, en secondes ———
export const T = {
  halo: 0.45, rise: 1.5, land: 2.4,
  // fermé : l'instant du film où tombe chaque geste de la prise
  closed: { roue: 3, 'roue-lache': 5.4, billet: 7.2, 'billet-ferme': 9, tache: 10.2, 'pave-roue': 12, pave: 12.6, pointeur: 13.8,
            'pointeur-clic': 15, 'pave-ferme': 16.2, 'roue-saisie': 17.4, 'roue-saisie-lache': 19.2, ecrire: 19.8, ajoute: 22.8 },
  fold: 24.6,
  open: { aquarium: 26.4, courses: 28.2, calendrier: 30, jour: 31.8, 'mois-suivant': 33.6 },
  end: 35.1, name: 36, sign: 36.6, free: 37.2
};
const SAY = [
  { at: 2.55, to: 5.35, lines: ['One button.', 'The whole app.'] },
  { at: 5.5, to: 9, lines: ['Your ticket,', 'one tap away.'] },
  { at: 9.15, to: 11.45, lines: ['Done?', 'Tick it off.'] },
  { at: 11.6, to: 17, lines: ['Can’t reach the top?', 'Use the trackpad.'], second: 12.6 },
  { at: 17.15, to: 24.3, lines: ['Type it like', 'you’d say it.'] },
  { at: 25.2, to: 29.6, lines: ['Open it: list left,', 'details right.'] },
  { at: 29.75, to: 34.9, lines: ['Pick a day.', 'See all of it.'] }
];

const clamp01 = x => (x < 0 ? 0 : x > 1 ? 1 : x);
const lerp = (a, b, k) => a + (b - a) * k;
const seg = (t, a, b) => clamp01((t - a) / (b - a));
const ease = {
  in: k => k * k * k,
  out: k => 1 - (1 - k) ** 3,
  out5: k => 1 - (1 - k) ** 5,
  inOut: k => (k < 0.5 ? 4 * k ** 3 : 1 - ((-2 * k + 2) ** 3) / 2),
  back: k => { const c = 1.7; return 1 + (c + 1) * (k - 1) ** 3 + c * (k - 1) ** 2; }
};

export const canvas = document.getElementById('film');
canvas.width = W; canvas.height = H;
const g = canvas.getContext('2d', { alpha: false });
g.imageSmoothingQuality = 'high';

// ——— Les prises : une image par 1/60 s, chargée quand il le faut ———
const kept = new Map();
async function picture(take, n) {
  const name = `footage/${take}/${String(Math.max(1, Math.min(MARKS[take].frames, n))).padStart(5, '0')}.jpg`;
  if (!kept.has(name)) {
    const img = new Image(); img.src = name; await img.decode();
    kept.set(name, img);
    if (kept.size > 12) kept.delete(kept.keys().next().value);
  }
  return kept.get(name);
}
// De l'instant du film à celui de la prise : droit entre deux gestes, à vitesse normale avant le premier et après le dernier.
function inTake(take, t) {
  const at = MARKS[take].at, pins = Object.entries(T[take]).map(([name, film]) => [film, at[name]]);
  if (t <= pins[0][0]) return Math.max(0, pins[0][1] - (pins[0][0] - t));
  for (let i = 1; i < pins.length; i++) {
    const [a, b] = [pins[i - 1], pins[i]];
    if (t <= b[0]) return lerp(a[1], b[1], (t - a[0]) / (b[0] - a[0]));
  }
  const last = pins[pins.length - 1];
  return last[1] + (t - last[0]);
}
const frameOf = (take, t) => Math.round(inTake(take, t) * 60) + 1;

export const ready = (async () => {
  await Promise.all([500, 600, 700, 800].map(w => document.fonts.load(`${w} 100px "Inter Display"`, 'Rosace’')));
  await Promise.all([picture('closed', 1), picture('open', 1)]);
})();

// ——— Outils de dessin ———
function setFont(size, weight, track = -0.022) { g.font = `${weight} ${size}px ${FACE}`; g.letterSpacing = `${track * size}px`; }
function widthOf(str, size, weight, track = -0.022) { setFont(size, weight, track); return g.measureText(str).width; }
function type(str, x, y, { size, weight = 700, color = C.ink, align = 'left', alpha = 1, track = -0.022 }) {
  if (alpha <= 0) return;
  setFont(size, weight, track);
  g.textAlign = align; g.textBaseline = 'alphabetic';
  g.globalAlpha = alpha; g.fillStyle = color;
  g.fillText(str, x, y);
  g.globalAlpha = 1;
}
function rounded(x, y, w, h, r, color, alpha = 1) {
  if (alpha <= 0 || w <= 0 || h <= 0) return;
  g.globalAlpha = alpha; g.fillStyle = color;
  g.beginPath(); g.roundRect(x, y, w, h, Math.max(0, Math.min(r, w / 2, h / 2))); g.fill();
  g.globalAlpha = 1;
}
function button(cx, cy, d, alpha = 1) {
  if (alpha <= 0 || d <= 0) return;
  g.save();
  g.globalAlpha = alpha;
  g.shadowColor = 'rgba(54,97,227,0.38)'; g.shadowBlur = d * 0.32; g.shadowOffsetY = d * 0.1;
  g.fillStyle = C.blue;
  g.beginPath(); g.arc(cx, cy, d / 2, 0, 7); g.fill();
  g.shadowColor = 'transparent';
  g.fillStyle = C.white;
  const arm = d * 0.2, thick = d * 0.062;
  g.beginPath();
  g.roundRect(cx - arm, cy - thick / 2, arm * 2, thick, thick / 2);
  g.roundRect(cx - thick / 2, cy - arm, thick, arm * 2, thick / 2);
  g.fill();
  g.restore();
}
function ground() {
  const sky = g.createLinearGradient(0, 0, 0, H);
  sky.addColorStop(0, C.top); sky.addColorStop(1, C.low);
  g.fillStyle = sky; g.fillRect(0, 0, W, H);
  for (const [x, y, r, color] of [[200, 180, 640, 'rgba(255,255,255,0.85)'], [960, 1180, 700, 'rgba(206,211,247,0.75)']]) {
    const glow = g.createRadialGradient(x, y, 0, x, y, r);
    glow.addColorStop(0, color); glow.addColorStop(1, color.replace(/[\d.]+\)$/, '0)'));
    g.fillStyle = glow; g.fillRect(0, 0, W, H);
  }
}

// ——— L'ouverture : la phrase est là dès la première image, la rosace s'ouvre autour du bouton ———
const HUB = { x: W / 2, y: 872, d: 190 };
function halo(t) {
  const gone = ease.inOut(seg(t, T.rise, T.rise + 0.45)), a = seg(t, T.halo, T.halo + 0.3) * (1 - gone);
  if (a <= 0) return;
  const unit = 2.32 * lerp(0.8, 1, ease.out5(seg(t, T.halo, T.halo + 0.7))) * lerp(1, 0.6, gone);
  const ring = (r1, r2, from, span, count, base) => {
    for (let i = 0; i < count; i++) {
      const k = ease.out(seg(t, T.halo + base + i * 0.03, T.halo + base + i * 0.03 + 0.3));
      if (k <= 0) continue;
      const a0 = -(from + i * span) * Math.PI / 180, a1 = -(from + (i + 1) * span) * Math.PI / 180, g0 = 2.4 / r2, g1 = 2.4 / r1;
      g.globalAlpha = a * k * 0.92; g.fillStyle = C.white;
      g.beginPath();
      g.arc(HUB.x, HUB.y, r2 * unit, a0 - g0, a1 + g0, true);
      g.arc(HUB.x, HUB.y, r1 * unit, a1 + g1, a0 - g1, false);
      g.closePath(); g.fill();
    }
  };
  g.save();
  g.shadowColor = 'rgba(40,52,120,0.13)'; g.shadowBlur = 30; g.shadowOffsetY = 10;
  ring(50, 104, 60, 60, 6, 0);
  ring(109, 168, 20.5, 27.2, 9, 0.1);
  g.restore();
  g.globalAlpha = 1;
}
function opening(t) {
  const out = ease.in(seg(t, T.rise - 0.05, T.rise + 0.3));
  if (out >= 1) return;
  type('A whole calendar', W / 2, 236 - 30 * out, { size: 112, weight: 800, align: 'center', alpha: 1 - out });
  type('under one thumb.', W / 2, 358 - 30 * out, { size: 112, weight: 800, align: 'center', alpha: 1 - out });
}

// ——— Les deux appareils ———
const CL = { w: 466, h: 678, bezel: 9, radius: 46, top: 322 };
const OP = { w: 951, h: 669, s: 1.055, cx: W / 2, cy: 818, bezel: 11, radius: 34 };
const FAB = [432, 619], FAB_OPEN = [909, 618];
// Le grossissement de l'appareil fermé : de près pour lire, d'un peu plus loin quand le bas de l'écran travaille.
const NEAR = 1.72, FAR = 1.4;
const ZOOM = [[0, FAR], [5.35, FAR], [6.15, NEAR], [7.1, NEAR], [7.75, FAR], [9.1, FAR], [9.8, NEAR], [11.1, NEAR], [11.75, FAR], [19.25, FAR], [20, NEAR], [23.6, NEAR], [24.4, FAR], [99, FAR]];
function zoom(t) {
  for (let i = 1; i < ZOOM.length; i++) if (t <= ZOOM[i][0]) return lerp(ZOOM[i - 1][1], ZOOM[i][1], ease.inOut(seg(t, ZOOM[i - 1][0], ZOOM[i][0])));
  return FAR;
}
function closedBox(t) {
  const s = zoom(t), lift = lerp(1150, 0, ease.out5(seg(t, T.rise, T.rise + 0.95)));
  return { s, x: W / 2 - CL.w * s / 2, y: CL.top + lift };
}
function body(x, y, w, h, r, alpha = 1) {
  g.save();
  g.globalAlpha = alpha;
  g.shadowColor = 'rgba(34,44,110,0.30)'; g.shadowBlur = 70; g.shadowOffsetY = 28;
  g.fillStyle = C.body;
  g.beginPath(); g.roundRect(x, y, w, h, r); g.fill();
  g.shadowColor = 'transparent';
  g.lineWidth = 2; g.strokeStyle = C.edge;
  g.beginPath(); g.roundRect(x + 1, y + 1, w - 2, h - 2, r - 1); g.stroke();
  g.restore();
}
function lens(x, y, r) {
  g.save();
  g.strokeStyle = 'rgba(255,255,255,0.09)'; g.lineWidth = r * 0.09;
  g.beginPath(); g.arc(x, y, r * 0.56, 0, 7); g.stroke();
  const glass = g.createRadialGradient(x - r * 0.12, y - r * 0.14, 0, x, y, r * 0.42);
  glass.addColorStop(0, '#2a3564'); glass.addColorStop(1, '#070912');
  g.fillStyle = glass;
  g.beginPath(); g.arc(x, y, r * 0.4, 0, 7); g.fill();
  g.restore();
}
const FLIP = 0.4, UNFOLD = 0.75;
function closedPhone(t, shot) {
  if (t < T.rise || t >= T.fold + FLIP) return;
  const { s, x, y } = closedBox(t), w = CL.w * s, h = CL.h * s, b = CL.bezel * s;
  const turn = ease.in(seg(t, T.fold, T.fold + FLIP)), sx = lerp(1, 0.05, turn);
  g.save();
  g.translate(x + w / 2, y + lerp(0, OP.cy - (y + h / 2), turn)); g.scale(sx, 1); g.translate(-w / 2, 0);
  body(-b, -b, w + b * 2, h + b * 2, (CL.radius + 2) * s);
  g.save();
  g.beginPath(); g.roundRect(0, 0, w, h, (CL.radius - 8) * s); g.clip();
  g.fillStyle = '#000'; g.fillRect(0, 0, w, h);
  // L'écran s'allume à partir du bouton rond, quand il se pose.
  const lit = ease.inOut(seg(t, T.land - 0.1, T.land + 0.5));
  if (lit > 0) {
    if (lit < 1) { g.beginPath(); g.arc(FAB[0] * s, FAB[1] * s, lerp(26, 790, lit) * s, 0, 7); g.clip(); }
    g.drawImage(shot, 0, 0, w, h);
  }
  g.restore();
  lens(418.2 * s, 47.8 * s, 18.6 * s);
  if (turn > 0) rounded(-b, -b, w + b * 2, h + b * 2, (CL.radius + 2) * s, '#05060a', turn * 0.75);
  g.restore();
}
function openPhone(t, shot) {
  if (t < T.fold + FLIP || t > T.end + 0.6) return;
  const k = seg(t, T.fold + FLIP, T.fold + FLIP + UNFOLD), sx = lerp(0.05, 1, ease.out5(k));
  const gone = ease.inOut(seg(t, T.end, T.end + 0.45)), w = OP.w * OP.s, h = OP.h * OP.s, b = OP.bezel;
  const fx = OP.cx + (FAB_OPEN[0] - OP.w / 2) * OP.s, fy = OP.cy + (FAB_OPEN[1] - OP.h / 2) * OP.s;
  g.save();
  g.globalAlpha = 1 - gone;
  g.translate(fx, fy); g.scale(lerp(1, 0.72, gone), lerp(1, 0.72, gone)); g.translate(-fx, -fy);
  g.translate(OP.cx, OP.cy); g.scale(sx, 1); g.translate(-w / 2, -h / 2);
  body(-b, -b, w + b * 2, h + b * 2, OP.radius * OP.s + 6, 1 - gone);
  g.save();
  g.beginPath(); g.roundRect(0, 0, w, h, OP.radius * OP.s); g.clip();
  g.globalAlpha = 1 - gone;
  g.drawImage(shot, 0, 0, w, h);
  g.restore();
  const fold = g.createLinearGradient(w / 2 - 40, 0, w / 2 + 40, 0), depth = lerp(0.42, 0.04, ease.out(k)) * (1 - gone);
  fold.addColorStop(0, 'rgba(10,14,40,0)'); fold.addColorStop(0.5, `rgba(10,14,40,${depth})`); fold.addColorStop(1, 'rgba(10,14,40,0)');
  g.fillStyle = fold; g.fillRect(w / 2 - 40, 0, 80, h);
  if (k < 1) rounded(-b, -b, w + b * 2, h + b * 2, OP.radius * OP.s + 6, '#05060a', (1 - ease.out(k)) * 0.75);
  g.restore();
}

// ——— Les phrases, au-dessus de l'appareil : elles montent derrière une ligne, puis s'effacent vers le haut ———
function say(t) {
  for (const { at, to, lines, second } of SAY) {
    if (t < at || t > to) continue;
    const out = ease.in(seg(t, to - 0.28, to)), size = 96, step = 106;
    const low = at > T.fold ? 62 : 0;                    // appareil ouvert : il est plus bas, la phrase descend avec lui
    lines.forEach((line, n) => {
      const from = n && second ? second : at + n * 0.1, k = ease.out5(seg(t, from, from + 0.5)), y = 142 + low + n * step;
      if (k <= 0) return;
      g.save();
      g.beginPath(); g.rect(0, y - size, W, size * 1.28); g.clip();
      type(line, W / 2, y + lerp(size, 0, k) - 40 * out, { size, weight: 800, align: 'center', alpha: (1 - out) * seg(k, 0, 0.3), color: n ? C.blue : C.ink });
      g.restore();
    });
  }
}

// ——— Le bouton rond, d'un bout à l'autre, et la fin ———
const NAME = 200, DOT = NAME * 0.6, BASE = 604;
function nameBox() {
  const left = widthOf('R', NAME, 800), right = widthOf('sace', NAME, 800), gap = NAME * 0.035;
  const total = left + gap + DOT + gap + right, x = W / 2 - total / 2;
  return { x, gap, left, dot: [x + left + gap + DOT / 2, BASE - NAME * 0.285] };
}
function theButton(t) {
  if (t < T.land + 0.05) {
    // Il attend sous la phrase, bat quand la rosace s'ouvre, puis file vers le coin du téléphone qui monte.
    const k = ease.inOut(seg(t, T.rise + 0.05, T.land)), { s, x, y } = closedBox(t);
    const beat = Math.sin(Math.PI * seg(t, T.halo - 0.1, T.halo + 0.2));
    button(lerp(HUB.x, x + FAB[0] * s, k), lerp(HUB.y, y + FAB[1] * s, k) - 60 * Math.sin(k * Math.PI), lerp(HUB.d * (1 - 0.08 * beat), 50 * s, k));
    return;
  }
  if (t < T.end) return;
  const box = nameBox(), k = ease.inOut(seg(t, T.end, T.name));
  const from = [OP.cx + (FAB_OPEN[0] - OP.w / 2) * OP.s, OP.cy + (FAB_OPEN[1] - OP.h / 2) * OP.s];
  const pop = Math.sin(Math.PI * seg(t, T.name - 0.02, T.name + 0.28));
  button(lerp(from[0], box.dot[0], k), lerp(from[1], box.dot[1], k) - 70 * Math.sin(k * Math.PI), lerp(50 * OP.s, DOT, k) * (1 + 0.1 * pop));
}
function ending(t) {
  if (t < T.name - 0.2) return;
  const box = nameBox(), k = ease.out5(seg(t, T.name - 0.1, T.name + 0.5));
  type('R', box.x - 40 * (1 - k), BASE, { size: NAME, weight: 800, alpha: k });
  type('sace', box.dot[0] + DOT / 2 + box.gap + 40 * (1 - k), BASE, { size: NAME, weight: 800, alpha: k });
  const s = ease.out(seg(t, T.sign, T.sign + 0.5));
  type('Everything under your thumb.', W / 2, BASE + 104 + 22 * (1 - s), { size: 58, weight: 600, align: 'center', alpha: s, color: C.ink });
  const f = ease.out(seg(t, T.free, T.free + 0.5)), label = 'Free on the App Store', wide = widthOf(label, 48, 700) + 96, y = BASE + 196 + 22 * (1 - f);
  rounded(W / 2 - wide / 2, y, wide, 104, 52, C.blue, f);
  type(label, W / 2, y + 69, { size: 48, weight: 700, align: 'center', alpha: f, color: C.white });
  type('iPhone · iPhone Duo · iPad', W / 2, y + 180, { size: 38, weight: 500, align: 'center', alpha: f, color: C.sub, track: -0.01 });
}

export async function draw(frame) {
  const t = frame / FPS;
  // Une seule image de la prise par image du film, même quand le film est dessiné en plusieurs poses pour son flou.
  const held = Math.floor(frame + 1e-6) / FPS;
  const closed = t >= T.rise && t < T.fold + FLIP ? await picture('closed', frameOf('closed', Math.max(held, T.land))) : null;
  const open = t >= T.fold + FLIP && t <= T.end + 0.6 ? await picture('open', frameOf('open', held)) : null;
  ground();
  halo(t);
  opening(t);
  if (closed) closedPhone(t, closed);
  if (open) openPhone(t, open);
  say(t);
  ending(t);
  theButton(t);
}
