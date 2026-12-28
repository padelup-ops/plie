// La scène de la série en plein écran, dessinée sur un canvas : l'objet qu'on soulève, la couleur qui monte
// quand l'effort monte, les grands chiffres et la réglette. Des aplats cernés d'un trait, rien d'autre.
// Là où la couleur recouvre un texte, le texte change de couleur : on le lit partout.
//
// La scène ne décide de rien : ui/live.js lui donne des cibles (où, combien, quelle couleur) et elle y va
// en douceur. frame() renvoie true tant que quelque chose bouge : à l'arrêt, plus rien n'est redessiné.

import { platesFor, PLATES, PLATES_LB, BAR } from '../core/plates.js';
import { clamp01, lerp, ease, reducedMotion } from './motion.js';

export const INK = '#141312', PAPER = '#f0ebdf', DIM = '#45423d', STEEL = '#bdb6a7';
export const TONES = {
  red: { main: '#d6302b', dark: '#9c1f1b', on: '#fbf8f1' },
  blue: { main: '#1f4fd1', dark: '#163a9b', on: '#fbf8f1' },
  yellow: { main: '#f5b914', dark: '#b98a0b', on: INK },
  green: { main: '#17804a', dark: '#0f5a34', on: '#fbf8f1' },
  orange: { main: '#e8742c', dark: '#ab5019', on: INK },
  white: { main: PAPER, dark: '#bdb6a7', on: INK },
  black: { main: '#6b665b', dark: '#4a463f', on: PAPER },
  silver: { main: '#bdb6a7', dark: '#8b8577', on: INK }
};
// Rayon et épaisseur de chaque disque, en part du plus grand.
const SIZE = { red: [1, 0.25], blue: [0.95, 0.22], yellow: [0.86, 0.2], green: [0.74, 0.18], white: [0.56, 0.13], black: [0.46, 0.11], silver: [0.38, 0.09] };
const FONT = '"Big Shoulders Display", "Arial Narrow", sans-serif';
const TAU = Math.PI * 2;
const RED_FROM = 24, BLUE_FROM = 16, YELLOW_FROM = 9;     // un haltère prend la couleur du disque de son poids
const toneFor = kg => (kg >= RED_FROM ? 'red' : kg >= BLUE_FROM ? 'blue' : kg >= YELLOW_FROM ? 'yellow' : 'green');

function mix(a, b, k) {
  const p = c => [1, 3, 5].map(i => parseInt(c.slice(i, i + 2), 16));
  const [x, y] = [p(a), p(b)];
  return `rgb(${x.map((v, i) => Math.round(lerp(v, y[i], k))).join(',')})`;
}

// Les disques d'un côté de la barre, du plus proche du centre au bout : [{ kg, color, r, w }].
export function rackOf(load, unit = 'kg') {
  const p = platesFor(load, BAR[unit], unit === 'lb' ? PLATES_LB : PLATES);
  const out = [];
  for (const x of p?.perSide || []) {
    for (let i = 0; i < x.n; i++) {
      const [r, w] = SIZE[x.color];
      // Deux disques pareils : le second un peu plus petit, sinon il cacherait le premier vu de face.
      out.push({ kg: x.kg, color: x.color, r: Math.min(r, (out[out.length - 1]?.r ?? 2) * 0.92), w });
    }
  }
  return out;
}

export function createScene(canvas) {
  const ctx = canvas.getContext('2d');
  let W = 0, H = 0, dpr = 1, t = 0;
  const still = reducedMotion();

  const fig = { kind: 'disc', unit: 'kg', load: 0, cap: 100, tone: 'yellow', label: '', x: 0, y: 0, r: 0, turn: 0, to: null, bob: 0.5, vel: 0, travel: 0, rack: [], shown: 0 };
  const ring = { on: 0, to: 0, k: 1, color: PAPER };
  const num = { text: '', unit: '', prev: '', from: -9, dir: 1, pop: -9, x: 0, y: 0, size: 0, to: null };
  const word = { text: '', x: 0, y: 0, w: 0, size: 0, from: -9 };
  const ruler = { box: null, value: 0, step: 2.5, min: 0, max: 200, marks: [] };
  let layers = [];

  function resize() {
    const box = canvas.getBoundingClientRect();
    dpr = Math.min(3, window.devicePixelRatio || 1);
    W = box.width; H = box.height;
    canvas.width = Math.round(W * dpr); canvas.height = Math.round(H * dpr);
  }

  // ---- La couleur qui monte ---------------------------------------------------------------------------

  // Verse une couleur jusqu'à une hauteur (0 à 1). Une nouvelle couleur recouvre l'ancienne par le bas.
  function pour(color, level) {
    const top = layers[layers.length - 1];
    if (top && top.color === color && !top.leaving) { top.to = level; return; }
    for (const l of layers) if (l.level > level + 0.02) { l.to = -0.12; l.leaving = true; }
    layers.push({ color, level: still ? level : -0.06, to: level, seed: (layers.length + 1) * 1.7 + (top ? top.seed : 0) });
    if (layers.length > 5) layers.shift();
  }
  function drain() { for (const l of layers) { l.to = -0.12; l.leaving = true; } }

  const surface = (l, x) => {
    const base = H * (1 - l.level);
    if (still) return base;
    const agitation = 5 + Math.min(9, Math.abs(fig.vel) * 9);
    const wave = Math.sin(x * 0.013 + t * 1.25 + l.seed) * agitation + Math.sin(x * 0.027 - t * 1.9 + l.seed * 2) * agitation * 0.45;
    const d = (x - fig.x) / Math.max(60, fig.r * 1.15);
    return base + wave - fig.vel * 26 * Math.exp(-d * d);
  };
  function wavePath(l, lift = 0) {
    ctx.beginPath();
    ctx.moveTo(0, H + 2);
    for (let x = 0; x <= W + 8; x += 8) ctx.lineTo(x, surface(l, x) - lift);
    ctx.lineTo(W + 8, H + 2);
    ctx.closePath();
  }

  // ---- L'objet ----------------------------------------------------------------------------------------

  // Un cylindre vu de côté (sin = 0) ou de face (sin = 1), cerné d'un trait d'encre.
  function cylinder(cx, cy, s0, s1, r, cos, sin, tone, gap = 2.5) {
    const rr = Math.min(5, r * 0.3, Math.max(1, (s1 - s0) * 0.28));
    const rad = r - rr, rx = Math.max(0.01, rad * sin);
    const a = cx + (s0 + rr) * cos, b = cx + (s1 - rr) * cos;
    ctx.beginPath();
    ctx.ellipse(a, cy, rx, rad, 0, Math.PI / 2, Math.PI * 1.5);
    ctx.lineTo(b, cy - rad);
    ctx.ellipse(b, cy, rx, rad, 0, -Math.PI / 2, Math.PI / 2);
    ctx.closePath();
    const body = mix(tone.main, tone.dark, clamp01(sin * 1.6));
    ctx.lineJoin = 'round';
    ctx.lineWidth = 2 * (rr + gap); ctx.strokeStyle = INK; ctx.stroke();
    ctx.lineWidth = 2 * rr; ctx.strokeStyle = body; ctx.stroke();
    ctx.fillStyle = body; ctx.fill();
    if (sin > 0.02) {
      ctx.beginPath(); ctx.ellipse(b, cy, rx, rad, 0, 0, TAU);
      ctx.lineWidth = 2 * rr; ctx.strokeStyle = tone.main; ctx.stroke();
      ctx.fillStyle = tone.main; ctx.fill();
    }
    return b;
  }

  // Rectangle aux coins arrondis (roundRect n'existe pas sur iOS 15, que l'app accepte encore).
  function box(x, y, w, hgt, r) {
    ctx.beginPath(); ctx.moveTo(x + r, y);
    ctx.arcTo(x + w, y, x + w, y + hgt, r); ctx.arcTo(x + w, y + hgt, x, y + hgt, r);
    ctx.arcTo(x, y + hgt, x, y, r); ctx.arcTo(x, y, x + w, y, r); ctx.closePath();
  }

  // Un texte posé en cercle sur la face d'un disque, en haut et en bas.
  function around(text, cx, cy, radius, size, color, sin) {
    if (sin < 0.75 || size < 8) return;
    ctx.save();
    ctx.translate(cx, cy); ctx.scale(sin, 1);
    ctx.font = `800 ${size}px ${FONT}`; ctx.fillStyle = color; ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    const chars = [...text];
    const step = i => (ctx.measureText(chars[i]).width + size * 0.12) / radius;
    const total = chars.reduce((n, _, i) => n + step(i), 0);
    for (const half of [0, Math.PI]) {
      let angle = half - total / 2;
      for (let i = 0; i < chars.length; i++) {
        const w = step(i);
        ctx.save(); ctx.rotate(angle + w / 2); ctx.translate(0, -radius); ctx.fillText(chars[i], 0, 0); ctx.restore();
        angle += w;
      }
    }
    ctx.restore();
  }

  function centered(text, x, y, size, color, weight = 900) {
    ctx.font = `${weight} ${size}px ${FONT}`; ctx.fillStyle = color; ctx.textAlign = 'center'; ctx.textBaseline = 'alphabetic';
    const m = ctx.measureText(text);
    ctx.fillText(text, x, y + (m.actualBoundingBoxAscent - m.actualBoundingBoxDescent) / 2);
  }

  function drawBar(cx, cy, R, cos, sin) {
    const list = fig.rack;
    const first = list.find(p => !p.leaving)?.r ?? 0;
    const zoom = lerp(1, first ? Math.max(1, 0.72 / first) : 2.4, fig.turn);   // une petite charge se rapproche quand on la voit de face
    const unit = R * zoom;
    const total = list.reduce((n, p) => n + (p.leaving ? 0 : p.w * unit + 3), 0);
    const room = Math.max(40, Math.min(W * 0.46, R * 2.4));
    const fit = total > room ? room / total : 1;
    const half = Math.min(total, room) / 2;
    const collar = 0.07 * R + 4;
    const bar = 0.06 * unit;
    // La barre vient du bord gauche ; de face, elle disparaît derrière les disques.
    const steel = { main: STEEL, dark: '#8b8577' };
    if (cos > 0.02) cylinder(cx, cy, -half - collar - (cx + 40) / Math.max(0.2, cos), -half - collar, bar, cos, sin, steel);
    cylinder(cx, cy, -half - collar, -half - 2, 0.17 * unit, cos, sin, steel);
    // Le manchon traverse les disques et dépasse au bout ; son bout est redessiné par-dessus quand on le voit de face.
    const end = half + lerp(R * 0.6, R * 0.12, sin);
    cylinder(cx, cy, -half - 2, end, 0.085 * unit, cos, sin, steel, 0);
    let s = -half;
    const faces = [];
    for (const p of list) {
      const w = p.w * unit * fit;
      const at = s + p.off * (W * 0.6);
      const b = cylinder(cx, cy, at, at + w, p.r * unit, cos, sin, TONES[p.color]);
      faces.push({ p, b, r: p.r * unit });
      if (!p.leaving) s += w + 3 * fit;
    }
    if (sin > 0.01) cylinder(cx, cy, half + 1, end, 0.085 * unit, cos, sin, steel, 2.5 * Math.min(1, sin * 3));
    // Le poids écrit sur la partie visible de chaque disque.
    faces.forEach(({ p, b, r }, i) => {
      const inner = faces[i + 1]?.r ?? Math.max(0.15 * unit, r * 0.4);
      const band = r - inner;
      if (p.off < 0.02) around(`${String(p.kg).replace('.', fig.comma ? ',' : '.')} ${fig.unit.toUpperCase()}`, b, cy, r - Math.min(band / 2, 17), Math.min(19, band * 0.62), TONES[p.color].on, sin);
    });
  }

  function drawDumbbell(cx, cy, R, cos, sin) {
    const kg = fig.unit === 'lb' ? fig.load / 2.20462 : fig.load;
    const r = R * lerp(0.5 + 0.36 * clamp01(kg / 40), 0.62 + 0.3 * clamp01(kg / 40), fig.turn);
    const w = R * (0.2 + 0.24 * clamp01(kg / 40)), grip = R * 0.5, cap = w * 0.34;
    const tone = TONES[toneFor(kg)], steel = { main: STEEL, dark: '#8b8577' };
    cylinder(cx, cy, -grip - w - cap, -grip - w, r * 0.72, cos, sin, tone);
    cylinder(cx, cy, -grip - w, -grip, r, cos, sin, tone);
    cylinder(cx, cy, -grip + 1, grip - 1, R * 0.1, cos, sin, steel);
    cylinder(cx, cy, grip, grip + w, r, cos, sin, tone);
    const b = cylinder(cx, cy, grip + w, grip + w + cap, r * 0.72, cos, sin, tone);
    if (sin > 0.6) {
      ctx.save(); ctx.translate(b, cy); ctx.scale(sin, 1);
      centered(fig.label, 0, 0, r * 0.62, tone.on); ctx.restore();
    }
  }

  function drawKettlebell(cx, cy, R) {
    const kg = fig.unit === 'lb' ? fig.load / 2.20462 : fig.load;
    const r = R * (0.58 + 0.16 * clamp01(kg / 32)), y = cy + R * 0.98 - r;
    const tone = TONES[toneFor(kg)];
    const top = y - r * 1.62, wide = r * 0.62;
    const handle = () => { ctx.beginPath(); ctx.moveTo(cx - r * 0.72, y - r * 0.5); ctx.lineTo(cx - wide, top + r * 0.3); ctx.quadraticCurveTo(cx - wide, top, cx - wide * 0.55, top); ctx.lineTo(cx + wide * 0.55, top); ctx.quadraticCurveTo(cx + wide, top, cx + wide, top + r * 0.3); ctx.lineTo(cx + r * 0.72, y - r * 0.5); };
    ctx.lineJoin = 'round'; ctx.lineCap = 'round';
    handle(); ctx.lineWidth = r * 0.34 + 5; ctx.strokeStyle = INK; ctx.stroke();
    ctx.lineWidth = r * 0.34; ctx.strokeStyle = tone.dark; ctx.stroke();
    ctx.beginPath(); ctx.arc(cx, y, r, Math.PI * 0.68, Math.PI * 2.32); ctx.closePath();
    ctx.lineWidth = 5; ctx.strokeStyle = INK; ctx.stroke(); ctx.fillStyle = tone.main; ctx.fill();
    centered(fig.label, cx, y + r * 0.02, r * 0.8, tone.on);
  }

  // Une machine : la pile de plaques, la goupille à la charge choisie, et la part soulevée qui monte.
  function drawStack(cx, cy, R, lifted) {
    const N = 12, w = R * 1.36, top = cy - R * 0.52, gap = 3, hgt = (R * 1.5) / N;
    const target = Math.max(1, Math.min(N, (fig.shown / fig.cap) * N));
    const k = Math.max(1, Math.round(target));
    ctx.fillStyle = DIM;
    for (const side of [-1, 1]) ctx.fillRect(cx + side * w * 0.3 - 2, cy - R, 4, R * 2);
    const up = lifted * R * 0.34;
    // Le câble descend d'une poulie, en haut du bâti.
    ctx.fillRect(cx - w * 0.36, cy - R, w * 0.72, 6);
    ctx.fillStyle = STEEL; ctx.fillRect(cx - 2, cy - R + 3, 4, top - up - (cy - R + 3));
    ctx.beginPath(); ctx.arc(cx, cy - R + 5, 8, 0, TAU); ctx.lineWidth = 4; ctx.strokeStyle = INK; ctx.stroke(); ctx.fill();
    const slab = (i, y, color) => { box(cx - w / 2, y, w, hgt - gap, 3); ctx.lineWidth = 4; ctx.strokeStyle = INK; ctx.stroke(); ctx.fillStyle = color; ctx.fill(); };
    for (let i = N - 1; i >= 0; i--) {
      const on = i < k;
      slab(i, top + i * hgt - (on ? up : 0), on ? TONES.yellow.main : DIM);
    }
    const py = top + (k - 1) * hgt - up + (hgt - gap) / 2;
    ctx.beginPath(); ctx.arc(cx + w / 2 + 9, py, 8, 0, TAU); ctx.lineWidth = 4; ctx.strokeStyle = INK; ctx.stroke(); ctx.fillStyle = TONES.red.main; ctx.fill();
    ctx.fillRect(cx + w * 0.3, py - 2, w * 0.2 + 4, 4);
  }

  function drawDisc(cx, cy, R) {
    const tone = TONES[fig.tone];
    const b = cylinder(cx, cy, -R * 0.07, R * 0.07, R * 0.96, 0, 1, tone);
    around(fig.label, b, cy, R * 0.76, R * 0.17, tone.on, 1);
    cylinder(cx, cy, -2, 2, R * 0.42, 0, 1, { main: tone.dark, dark: tone.dark });
    cylinder(cx, cy, -2, 2, R * 0.13, 0, 1, { main: STEEL, dark: STEEL });
  }

  function drawFigure() {
    if (fig.r < 2) return;
    const angle = fig.turn * (Math.PI / 2), cos = Math.cos(angle), sin = Math.sin(angle);
    const cx = fig.x;
    // Une machine ne bouge pas : seule sa pile monte et descend.
    const cy = fig.y + (fig.kind === 'stack' ? 0 : (0.5 - fig.bob) * fig.travel);
    if (ring.on > 0.01) {
      const rr = fig.r + 15;
      ctx.globalAlpha = ring.on;
      ctx.beginPath(); ctx.arc(cx, cy, rr + 11, 0, TAU); ctx.fillStyle = INK; ctx.fill();
      ctx.lineWidth = 8; ctx.lineCap = 'butt';
      ctx.beginPath(); ctx.arc(cx, cy, rr, 0, TAU); ctx.strokeStyle = DIM; ctx.stroke();
      if (ring.k > 0.001) { ctx.beginPath(); ctx.arc(cx, cy, rr, -Math.PI / 2, -Math.PI / 2 + TAU * Math.min(1, ring.k)); ctx.strokeStyle = ring.color; ctx.stroke(); }
      ctx.globalAlpha = 1;
    }
    if (fig.kind === 'bar') drawBar(cx, cy, fig.r, cos, sin);
    else if (fig.kind === 'dumbbell') drawDumbbell(cx, cy, fig.r, cos, sin);
    else if (fig.kind === 'kettlebell') drawKettlebell(cx, cy, fig.r);
    else if (fig.kind === 'stack') drawStack(cx, cy, fig.r, fig.turn > 0.5 && fig.travel > 1 ? fig.bob : 0);
    else drawDisc(cx, cy, fig.r);
  }

  // ---- Les textes -------------------------------------------------------------------------------------

  // La taille d'un chiffre qui tient dans sa case. Un texte plus long que la case rapetisse au lieu de déborder.
  function fitText(text, unit, box) {
    ctx.font = `900 100px ${FONT}`;
    const m = ctx.measureText('0');
    const cap = m.actualBoundingBoxAscent / 100;
    let size = box.height / cap;
    const width = ctx.measureText(text).width / 100 + (unit ? 0.4 : 0);
    if (width * size > box.width) size = box.width / width;
    return { size, cap };
  }

  function drawNumber(color) {
    if (!num.text || num.size < 4) return;
    const pop = still ? 0 : clamp01((t - num.pop) / 0.28);
    const size = num.size * (num.pop > 0 && pop < 1 ? 1 + 0.1 * (1 - ease.out(pop)) : 1);
    ctx.font = `900 ${size}px ${FONT}`;
    ctx.textBaseline = 'alphabetic'; ctx.textAlign = 'left'; ctx.fillStyle = color;
    const cap = num.cap * size, base = num.y + cap / 2;
    const width = ctx.measureText(num.text).width;
    const unitSize = Math.max(18, size * 0.24);
    let unitWidth = 0;
    if (num.unit) { ctx.font = `800 ${unitSize}px ${FONT}`; unitWidth = ctx.measureText(num.unit).width + size * 0.07; ctx.font = `900 ${size}px ${FONT}`; }
    let x = num.x - (width + unitWidth) / 2;
    const k = still ? 1 : ease.out(clamp01((t - num.from) / 0.26));
    const a = [...num.text], b = [...num.prev];
    ctx.save();
    if (k < 1) { ctx.beginPath(); ctx.rect(0, base - cap - size * 0.06, W, cap + size * 0.12); ctx.clip(); }
    a.forEach((c, i) => {
      const old = b[b.length - (a.length - i)];
      const w = ctx.measureText(c).width;
      if (k >= 1 || old === c) ctx.fillText(c, x, base);
      else {
        const go = (cap * 1.25) * num.dir;
        ctx.fillText(c, x, base + go * (1 - k));
        if (old) ctx.fillText(old, x + (w - ctx.measureText(old).width) / 2, base - go * k);
      }
      x += w;
    });
    ctx.restore();
    if (num.unit) { ctx.font = `800 ${unitSize}px ${FONT}`; ctx.fillStyle = color; ctx.fillText(num.unit, x + size * 0.07, base); }
  }

  function drawWord(color) {
    if (!word.text || word.size < 4) return;
    ctx.font = `800 ${word.size}px ${FONT}`;
    const w = ctx.measureText(word.text).width;
    const size = w > word.w ? word.size * (word.w / w) : word.size;
    const k = still ? 1 : ease.out(clamp01((t - word.from) / 0.22));
    centered(word.text, word.x, word.y + (1 - k) * 8, size, color, 800);
  }

  // ---- La réglette ------------------------------------------------------------------------------------

  function drawRuler() {
    const b = ruler.box;
    if (!b) return;
    const px = 13, R = Math.max(b.width * 1.05, 330), cx = b.left + b.width / 2, top = b.top + 26, cy = top + R;
    const every = [5, 10, 20, 25, 50].find(n => n / ruler.step >= 4 && Number.isInteger(n / ruler.step)) || ruler.step * 5;
    const span = Math.ceil(b.width / 2 / px) + 1;
    const mid = Math.round(ruler.value / ruler.step);
    ctx.textAlign = 'center'; ctx.textBaseline = 'alphabetic';
    const at = (v, fn) => { ctx.save(); ctx.translate(cx, cy); ctx.rotate((((v - ruler.value) / ruler.step) * px) / R); ctx.translate(0, -R); fn(); ctx.restore(); };
    for (let i = mid - span; i <= mid + span; i++) {
      const v = Math.round(i * ruler.step * 100) / 100;
      if (v < ruler.min || v > ruler.max) continue;
      const major = Number.isInteger(Math.round((v / every) * 1e6) / 1e6);
      const far = Math.abs(v - ruler.value) / ruler.step * px / (b.width / 2);
      if (far > 1) continue;
      at(v, () => {
        ctx.fillStyle = major ? PAPER : '#8b8577';
        const len = (major ? 24 : 14) * (1 - 0.45 * far * far);
        ctx.fillRect(-1.25, 0, 2.5, len);
        if (major && far < 0.9) { ctx.font = `700 15px ${FONT}`; ctx.fillStyle = '#bdb6a7'; ctx.fillText(String(v), 0, 43); }
      });
    }
    for (const m of ruler.marks) {
      if (m.v === null || m.v < ruler.min || m.v > ruler.max || Math.abs(m.v - ruler.value) / ruler.step * px > b.width / 2 - 14) continue;
      at(m.v, () => {
        ctx.fillStyle = TONES[m.tone].main;
        ctx.beginPath(); ctx.arc(0, -8, 4, 0, TAU); ctx.fill();
        if (Math.abs(m.v - ruler.value) > ruler.step * 0.5) { ctx.font = `800 13px ${FONT}`; ctx.fillStyle = PAPER; ctx.fillText(m.label.toUpperCase(), 0, -17); }
      });
    }
    ctx.fillStyle = TONES.yellow.main;
    ctx.fillRect(cx - 2.5, top - 3, 5, 36);
  }

  // ---- Une image --------------------------------------------------------------------------------------

  // Rapproche une valeur de sa cible ; renvoie true tant qu'elle n'y est pas.
  let moving = false;
  const glide = (obj, key, to, dt, speed = 9, eps = 0.3) => {
    const d = to - obj[key];
    if (still || Math.abs(d) <= eps) { obj[key] = to; return; }
    obj[key] += d * (1 - Math.exp(-dt * speed));
    moving = true;
  };

  function frame(now, dt) {
    t = now; moving = false;
    if (fig.to) {
      glide(fig, 'x', fig.to.x, dt); glide(fig, 'y', fig.to.y, dt); glide(fig, 'r', fig.to.r, dt);
      glide(fig, 'turn', fig.to.turn, dt, 6, 0.002); glide(fig, 'travel', fig.to.travel, dt, 6);
    }
    glide(fig, 'shown', fig.load, dt, 14, 0.2);
    glide(ring, 'on', ring.to, dt, 8, 0.01);
    for (const p of fig.rack) { p.v = (p.v || 0); glide(p, 'off', p.leaving ? 1 : 0, dt, p.leaving ? 7 : 13, 0.004); }
    fig.rack = fig.rack.filter(p => !(p.leaving && p.off > 0.96));
    if (num.to) { glide(num, 'x', num.to.x, dt, 12); glide(num, 'y', num.to.y, dt, 12); glide(num, 'size', num.to.size, dt, 12); }
    for (const l of layers) glide(l, 'level', l.to, dt, l.leaving ? 4.5 : 5, 0.003);
    layers = layers.filter(l => !(l.leaving && l.level < -0.08));
    const top = layers[layers.length - 1];
    if (top && !top.leaving && Math.abs(top.level - top.to) < 0.01) layers = layers.filter(l => l === top || (l.leaving && l.level > top.level));

    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.fillStyle = INK; ctx.fillRect(0, 0, W, H);
    drawNumber(PAPER); drawWord(PAPER);
    for (const l of layers) {
      const tone = TONES[l.color];
      // Chaque encre recouvre les textes, puis les réécrit dans sa propre couleur de texte.
      const ink = color => { ctx.fillStyle = color; ctx.fill(); ctx.save(); ctx.clip(); drawNumber(tone.on); drawWord(tone.on); ctx.restore(); };
      // Une bande plus foncée devance la couleur, comme une seconde encre.
      if (!still && l.level < 0.98) { wavePath({ ...l, seed: l.seed + 1.1 }, 9); ink(tone.dark); }
      wavePath(l); ink(tone.main);
    }
    drawRuler();
    drawFigure();
    if (!still && layers.some(l => l.leaving || l.level < 1.05)) moving = true;      // l'eau bouge tant qu'on en voit la surface
    if (t - num.from < 0.3 || t - num.pop < 0.3 || t - word.from < 0.3) moving = true;
    return moving;
  }

  return {
    resize, pour, drain, frame,
    get width() { return W; }, get height() { return H; },
    // Ce qu'on soulève. Changer de charge fait glisser les disques sur la barre.
    figure(next) {
      const change = next.kind !== undefined && next.kind !== fig.kind;
      Object.assign(fig, next);
      if (change) { fig.rack = []; fig.shown = fig.load; }
      if (fig.kind === 'bar') {
        const want = rackOf(fig.load, fig.unit);
        const have = fig.rack.filter(p => !p.leaving);
        let same = 0;
        while (same < want.length && same < have.length && want[same].kg === have[same].kg) same++;
        have.slice(same).forEach(p => { p.leaving = true; });
        const fresh = want.slice(same).map((p, i) => ({ ...p, off: still ? 0 : 1 + i * 0.35 }));
        fig.rack = still ? [...have.slice(0, same), ...fresh] : [...have.slice(0, same), ...fresh, ...fig.rack.filter(p => p.leaving)];
      }
    },
    // Où se place l'objet : une case à l'écran, vu de côté (turn 0) ou de face (turn 1), et de combien il bouge.
    place(box, { turn = 0, travel = 0, snap = false, inset = 0 } = {}) {
      if (!box) { fig.to = { ...(fig.to || { x: W / 2, y: H / 3 }), r: 0, turn, travel: 0 }; return; }
      const r = Math.max(10, Math.min(box.width / 2 - inset, (box.height - travel * box.height) / 2 - inset));
      fig.to = { x: box.left + box.width / 2, y: box.top + box.height / 2, r, turn, travel: travel * box.height };
      if (snap || !fig.r) Object.assign(fig, fig.to);
    },
    lift(pos, vel) { fig.bob = pos; fig.vel = still ? 0 : vel; },
    ring(on, k = 1, color = PAPER) { ring.to = on ? 1 : 0; ring.k = k; ring.color = color; },
    number(text, { unit = '', box = null, up = true, pop = false } = {}) {
      if (text !== num.text) { num.prev = num.text; num.text = text; num.dir = up ? 1 : -1; num.from = num.size ? t : -9; }
      num.unit = unit;
      if (pop) num.pop = t;
      if (box) {
        const { size, cap } = fitText(text, unit, box);
        num.cap = cap;
        num.to = { x: box.left + box.width / 2, y: box.top + box.height / 2, size };
        if (!num.size) Object.assign(num, num.to);
      } else if (!text) { num.size = 0; num.to = null; }
    },
    word(text, box = null) {
      if (text !== word.text) { word.text = text; word.from = t; }
      if (box) { word.x = box.left + box.width / 2; word.y = box.top + box.height / 2; word.w = box.width; word.size = box.height; }
    },
    ruler(next) { Object.assign(ruler, next); },
    get state() { return { fig, num, word, ruler, layers, ring }; }
  };
}
