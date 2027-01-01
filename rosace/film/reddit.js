// ROSACE : la démonstration pour Reddit et X. 40,2 secondes, 1080 × 1350 (4:5), 60 images par seconde, en anglais.
// L'app est filmée pour de vrai sur le simulateur de l'iPhone Duo, fermé puis ouvert : un doigt s'en sert
// (Rosace/Demo.swift). Les prises passent sur les deux écrans du modèle 3D acheté (le même que sur le site), qui arrive,
// se déplie et se referme pour de vrai. Autour, les phrases et la marque. Tout se lit sans le son.
// Le temps des prises est étiré de peu entre deux gestes, pour que chaque appui tombe sur un temps de la musique
// (0,6 s). Les gestes sont dans footage/marks.js, écrits par reddit_prepare.py.
// Chaque image est une fonction de son numéro : draw(f) ne dépend d'aucune image précédente.
import MARKS from './footage/marks.js';
import * as THREE from './footage/duo/three.min.mjs';
import { loadDuo, DUO } from './footage/duo/duo.js';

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
  await Promise.all([build(), picture('closed', 1), picture('open', 1)]);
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

// ——— L'iPhone Duo, en 3D ———
const SIZE = { f: { w: 466, h: 678 }, o: { w: 951, h: 669 } };      // les écrans, en points de l'app
const FAB = [432, 619], FAB_OPEN = [909, 618];
// Les poses : centre à l'image (x, y), pixels pour une hauteur d'appareil, inclinaisons, pli (0 fermé, 1 à plat).
// Entre deux poses, un trajet adouci. De près pour lire, d'un peu plus loin quand le bas de l'écran travaille.
const FAR = 962, NEAR = 1180, TOP = 322, low = px => TOP + px / 2;
const POSES = [
  [T.rise, { x: 540, y: 2050, px: 1000, rx: 0.34, ry: -2.5, rz: 0.1, k: 0 }, 'out'],
  [T.land + 0.1, { x: 540, y: low(FAR), px: FAR, rx: 0.05, ry: -0.2, rz: 0, k: 0 }],
  [5.3, { x: 540, y: low(FAR), px: FAR, rx: 0.03, ry: -0.11, rz: 0, k: 0 }],
  [6.15, { x: 540, y: low(NEAR), px: NEAR, rx: 0.03, ry: 0.1, rz: 0, k: 0 }],
  [7.1, { x: 540, y: low(NEAR), px: NEAR, rx: 0.03, ry: 0.07, rz: 0, k: 0 }],
  [7.8, { x: 540, y: low(FAR), px: FAR, rx: 0.02, ry: -0.05, rz: 0, k: 0 }],
  [9.1, { x: 540, y: low(FAR), px: FAR, rx: 0.02, ry: -0.09, rz: 0, k: 0 }],
  [9.8, { x: 540, y: low(NEAR), px: NEAR, rx: 0.03, ry: 0.06, rz: 0, k: 0 }],
  [11.1, { x: 540, y: low(NEAR), px: NEAR, rx: 0.03, ry: 0.1, rz: 0, k: 0 }],
  [11.8, { x: 540, y: low(FAR), px: FAR, rx: 0.03, ry: -0.1, rz: 0, k: 0 }],
  [16.4, { x: 540, y: low(FAR), px: FAR, rx: 0.02, ry: 0.06, rz: 0, k: 0 }],
  [19.25, { x: 540, y: low(FAR), px: FAR, rx: 0.02, ry: 0.1, rz: 0, k: 0 }],
  [20, { x: 540, y: low(NEAR), px: NEAR, rx: 0.02, ry: -0.07, rz: 0, k: 0 }],
  [23.5, { x: 540, y: low(NEAR), px: NEAR, rx: 0.02, ry: -0.04, rz: 0, k: 0 }],
  [T.fold - 0.05, { x: 540, y: 812, px: 760, rx: 0.06, ry: 0.5, rz: 0, k: 0 }],
  [T.fold + 1.05, { x: 540, y: 812, px: 690, rx: 0.1, ry: -0.24, rz: 0, k: 1 }],
  [26.3, { x: 540, y: 812, px: 718, rx: 0.05, ry: -0.1, rz: 0, k: 1 }],
  [29.6, { x: 540, y: 812, px: 722, rx: 0.04, ry: 0.07, rz: 0, k: 1 }],
  [T.end, { x: 540, y: 812, px: 722, rx: 0.05, ry: -0.08, rz: 0, k: 1 }],
  [T.end + 1.15, { x: 540, y: 1216, px: 900, rx: 0.1, ry: -0.5, rz: 0.03, k: 0 }],
  [DURATION, { x: 540, y: 1216, px: 912, rx: 0.08, ry: -0.3, rz: 0.03, k: 0 }]
];
function poseAt(t) {
  if (t <= POSES[0][0]) return POSES[0][1];
  for (let i = 1; i < POSES.length; i++) {
    const [from, a, how] = POSES[i - 1], [to, b] = POSES[i];
    if (t > to) continue;
    const raw = seg(t, from, to), k = how === 'out' ? ease.out(raw) : i === POSES.length - 1 ? ease.out(raw) : raw * raw * (3 - 2 * raw);
    return Object.fromEntries(Object.keys(a).map(key => [key, lerp(a[key], b[key], k)]));
  }
  return POSES[POSES.length - 1][1];
}
// Les moments rapides : la 3D est redessinée à chaque pose du flou de mouvement ; ailleurs, une fois par image.
const FAST = [[T.rise, T.land + 0.15], [5.3, 6.2], [7.05, 7.85], [9.05, 9.85], [11.05, 11.85], [19.2, 20.05], [23.45, T.fold + 1.1], [T.end, T.end + 1.2]];
const SHARP = 1.5;                                        // la 3D est dessinée plus grand, puis réduite : texte de l'app net
let stage = null;
async function build() {
  const surface = document.createElement('canvas');
  const renderer = new THREE.WebGLRenderer({ canvas: surface, alpha: true, antialias: true, preserveDrawingBuffer: true });
  renderer.setPixelRatio(1); renderer.setSize(W * SHARP, H * SHARP, false);
  renderer.toneMapping = THREE.NeutralToneMapping;
  const scene = new THREE.Scene(), camera = new THREE.PerspectiveCamera(24, W / H, 0.1, 50);
  // Le studio blanc du site : une grande fenêtre en haut à gauche, une bande à droite, le reste très clair.
  const room = new THREE.Scene(), box = (w, h, x, y, z, color, power) => {
    const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({ color: new THREE.Color(color).multiplyScalar(power), side: THREE.DoubleSide }));
    m.position.set(x, y, z); m.lookAt(0, 0, 0); room.add(m);
  };
  box(9, 7, -5, 7, 6, 0xffffff, 5); box(2.4, 9, 8, 1, 3, 0xffffff, 4.5); box(14, 14, 0, -9, 1, 0xf2f4f8, 0.9); box(16, 10, 0, 1, -8, 0xffffff, 0.9); box(12, 9, 0, 1, 11, 0xe9ebf0, 0.5);
  room.background = new THREE.Color(0x9ba1ac);
  const pm = new THREE.PMREMGenerator(renderer);
  scene.environment = pm.fromScene(room, 0.03).texture; pm.dispose();
  const sun = new THREE.DirectionalLight(0xffffff, 1.1); sun.position.set(-2, 3, 4); scene.add(sun);
  const textures = {};
  for (const p of ['f', 'o']) {
    const c = document.createElement('canvas'); c.width = SIZE[p].w * 2; c.height = SIZE[p].h * 2;
    const x = textures[p] = new THREE.CanvasTexture(c);
    x.colorSpace = THREE.SRGBColorSpace; x.anisotropy = renderer.capabilities.getMaxAnisotropy();
    x.minFilter = THREE.LinearFilter; x.generateMipmaps = false;
  }
  const duo = await loadDuo(textures.o, textures.f);
  scene.add(duo.root);
  stage = { surface, renderer, scene, camera, textures, duo, shown: {}, drawn: null };
}
function put(p, shot) {
  if (!shot || stage.shown[p] === shot) return;
  const c = stage.textures[p].image, x = c.getContext('2d');
  x.drawImage(shot, 0, 0, c.width, c.height);
  stage.textures[p].needsUpdate = true; stage.shown[p] = shot; stage.drawn = null;
}
// L'écran fermé, noir à l'arrivée, s'allume à partir du bouton rond quand il se pose.
const wakeUp = document.createElement('canvas'); wakeUp.width = SIZE.f.w * 2; wakeUp.height = SIZE.f.h * 2;
function lit(t, shot) {
  const k = ease.inOut(seg(t, T.land - 0.12, T.land + 0.45));
  if (k >= 1) return shot;
  const x = wakeUp.getContext('2d');
  x.fillStyle = '#000'; x.fillRect(0, 0, wakeUp.width, wakeUp.height);
  if (k > 0) { x.save(); x.beginPath(); x.arc(FAB[0] * 2, FAB[1] * 2, lerp(26, 790, k) * 2, 0, 7); x.clip(); x.drawImage(shot, 0, 0, wakeUp.width, wakeUp.height); x.restore(); }
  stage.shown.f = null;
  return wakeUp;
}
function aim(t) {
  const q = poseAt(t), { camera, duo } = stage, d = H / (q.px * 2 * Math.tan(12 * Math.PI / 180));
  duo.setFold(q.k);
  duo.root.rotation.set(q.rx, q.ry, q.rz);
  camera.position.set(0, 0, d); camera.near = d * 0.3; camera.far = d * 3;
  camera.setViewOffset(W, H, W / 2 - q.x, H / 2 - q.y, W, H); camera.updateProjectionMatrix(); camera.updateMatrixWorld(true);
  return q;
}
// Où tombe un point de l'écran de l'app, à l'image.
function onScreen(p, point, t) {
  aim(t);
  const v = stage.duo.locate(p, point[0], point[1], SIZE[p]).project(stage.camera);
  return [(v.x + 1) / 2 * W, (1 - v.y) / 2 * H];
}
// L'ombre de l'appareil, qui flotte : une large tache très douce, un peu plus bas que lui.
function shade(q, alpha) {
  const half = DUO.L * q.px * (1 + q.k) / 2 * Math.max(0.35, Math.abs(Math.cos(q.ry))), high = q.px / 2;
  g.save();
  g.globalAlpha = alpha;
  g.shadowColor = 'rgba(34,44,110,0.34)'; g.shadowBlur = 90; g.shadowOffsetX = 4000; g.shadowOffsetY = 44;
  g.beginPath(); g.roundRect(q.x - half + 26 - 4000, q.y - high + 30, half * 2 - 52, high * 2 - 50, 60); g.fill();
  g.restore();
}
function device(t, held) {
  if (t < T.rise) return;
  const fast = FAST.some(([a, b]) => t >= a && t <= b), at = fast ? t : held, q = poseAt(at);
  if (stage.drawn !== at) { aim(at); stage.renderer.render(stage.scene, stage.camera); stage.drawn = at; }
  shade(q, 1);
  g.drawImage(stage.surface, 0, 0, W, H);
}

// ——— Les phrases, au-dessus de l'appareil : elles montent derrière une ligne, puis s'effacent vers le haut ———
function say(t) {
  for (const { at, to, lines, second } of SAY) {
    if (t < at || t > to) continue;
    const out = ease.in(seg(t, to - 0.28, to)), size = 96, step = 106;
    const drop = at > T.fold ? 74 : 0;                   // appareil ouvert : il est plus bas, la phrase descend avec lui
    lines.forEach((line, n) => {
      const from = n && second ? second : at + n * 0.1, k = ease.out5(seg(t, from, from + 0.5)), y = 142 + drop + n * step;
      if (k <= 0) return;
      g.save();
      g.beginPath(); g.rect(0, y - size, W, size * 1.28); g.clip();
      type(line, W / 2, y + lerp(size, 0, k) - 40 * out, { size, weight: 800, align: 'center', alpha: (1 - out) * seg(k, 0, 0.3), color: n ? C.blue : C.ink });
      g.restore();
    });
  }
}

// ——— Le bouton rond, d'un bout à l'autre, et la fin ———
const NAME = 200, DOT = NAME * 0.6, BASE = 300;
function nameBox() {
  const left = widthOf('R', NAME, 800), right = widthOf('sace', NAME, 800), gap = NAME * 0.035;
  const total = left + gap + DOT + gap + right, x = W / 2 - total / 2;
  return { x, gap, left, dot: [x + left + gap + DOT / 2, BASE - NAME * 0.285] };
}
function theButton(t) {
  if (t < T.land + 0.05) {
    // Il attend sous la phrase, bat quand la rosace s'ouvre, puis file vers le coin du téléphone qui monte.
    const k = ease.inOut(seg(t, T.rise + 0.05, T.land)), to = k > 0 ? onScreen('f', FAB, Math.max(t, T.rise + 0.45)) : [HUB.x, HUB.y], s = poseAt(T.land).px / 696;
    const beat = Math.sin(Math.PI * seg(t, T.halo - 0.1, T.halo + 0.2));
    button(lerp(HUB.x, to[0], k), lerp(HUB.y, to[1], k) - 60 * Math.sin(k * Math.PI), lerp(HUB.d * (1 - 0.08 * beat), 50 * s, k));
    return;
  }
  if (t < T.end) return;
  const box = nameBox(), k = ease.inOut(seg(t, T.end, T.name));
  const from = onScreen('o', FAB_OPEN, T.end);
  const pop = Math.sin(Math.PI * seg(t, T.name - 0.02, T.name + 0.28));
  button(lerp(from[0], box.dot[0], k), lerp(from[1], box.dot[1], k) - 70 * Math.sin(k * Math.PI), lerp(50 * poseAt(T.end).px / 696, DOT, k) * (1 + 0.1 * pop));
}
function ending(t) {
  if (t < T.name - 0.2) return;
  const box = nameBox(), k = ease.out5(seg(t, T.name - 0.1, T.name + 0.5));
  type('R', box.x - 40 * (1 - k), BASE, { size: NAME, weight: 800, alpha: k });
  type('sace', box.dot[0] + DOT / 2 + box.gap + 40 * (1 - k), BASE, { size: NAME, weight: 800, alpha: k });
  const s = ease.out(seg(t, T.sign, T.sign + 0.5));
  type('Everything under your thumb.', W / 2, BASE + 100 + 22 * (1 - s), { size: 58, weight: 600, align: 'center', alpha: s, color: C.ink });
  const f = ease.out(seg(t, T.free, T.free + 0.5)), label = 'Free on the App Store', wide = widthOf(label, 48, 700) + 96, y = BASE + 166 + 22 * (1 - f);
  rounded(W / 2 - wide / 2, y, wide, 104, 52, C.blue, f);
  type(label, W / 2, y + 69, { size: 48, weight: 700, align: 'center', alpha: f, color: C.white });
  type('iPhone · iPhone Duo · iPad', W / 2, y + 164, { size: 36, weight: 500, align: 'center', alpha: f, color: C.sub, track: -0.01 });
}

export async function draw(frame) {
  const t = frame / FPS;
  // Une seule image de la prise par image du film, même quand le film est dessiné en plusieurs poses pour son flou.
  const held = Math.floor(frame + 1e-6) / FPS;
  if (held >= T.rise - 0.1) {
    const ending = held >= T.end;
    // Replié pour la fin, il montre le calendrier du début de la prise, avant que le doigt arrive.
    put('f', lit(held, await picture('closed', ending ? 12 : frameOf('closed', Math.max(held, T.land)))));
    if (held >= T.fold - 0.1) put('o', await picture('open', frameOf('open', held)));
  }
  ground();
  halo(t);
  opening(t);
  device(t, held);
  say(t);
  ending(t);
  theButton(t);
}
