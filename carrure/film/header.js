// L'en-tête de la fiche App Store : 3840 × 1646. Une affiche : un disque géant, une athlète devant, les autres
// mouvements de part et d'autre. Pas de texte à traduire, pas de prix (Apple ne le veut pas).
// Les athlètes sont les dessins de l'app (public/anim), lus et peints par le même code (public/js/move-file.js).
// Zone sûre d'Apple : 1646 × 661 au centre. Le reste peut être rogné.
import { readMove, paintMove } from './assets/move-file.js';

export const W = 3840, H = 1646, FPS = 30;
export const SECONDS = 12;
export const FRAMES = SECONDS * FPS;
export const canvas = document.getElementById('film');
canvas.width = W; canvas.height = H;
const g = canvas.getContext('2d', { alpha: false });
const C = { paper: '#f0ebdf', ink: '#141312', red: '#d6302b', blue: '#1f4fd1', yellow: '#f5b914', green: '#17804a' };
const FACE = '"Big Shoulders Display"';
const FLOOR = 1340, CX = W / 2, CY = 1090, R = 680;
const CLAIM = document.documentElement.lang === 'en' ? 'NO SUBSCRIPTION' : 'SANS ABONNEMENT';

const moves = {};
// x : la place ; k : l'échelle ; pose : l'image du mouvement montrée au départ (et sur l'affiche fixe).
const CAST = [
  { id: 'overhead_press', x: 330, k: 0.8, pose: 34 }, { id: 'barbell_curl', x: 900, k: 0.8, pose: 30 },
  { id: 'dumbbell_lunge', x: 2900, k: 0.84, pose: 30 }, { id: 'barbell_row', x: 3440, k: 0.8, pose: 30 },
  { id: 'back_squat', x: CX + 14, k: 1.06, pose: 25, hero: true }
];
export const ready = (async () => {
  await Promise.all([
    ...CAST.map(async a => { moves[a.id] = readMove(await (await fetch(`assets/anim/${a.id}.bin`)).arrayBuffer()); }),
    document.fonts.load(`800 100px ${FACE}`, 'CARRURE SANS ABONNEMENT NO SUBSCRIPTION')
  ]);
})();

// Le grand disque : les anneaux de la série en plein écran de l'app, la promesse et le nom gravés en arc.
function disc(cx, cy, r, color, dark, turn) {
  const ring = (rr, fill) => { g.beginPath(); g.arc(cx, cy, rr, 0, 7); g.fillStyle = fill; g.fill(); g.lineWidth = 12; g.strokeStyle = C.ink; g.stroke(); };
  ring(r, color); ring(r * 0.6, dark);
  g.save(); g.translate(cx, cy);
  const size = r * 0.2, rr = r * 0.8, gap = size * 0.07;
  g.font = `800 ${size}px ${FACE}`; g.fillStyle = C.ink; g.textAlign = 'center'; g.textBaseline = 'alphabetic';
  for (const [word, at] of [[CLAIM, 0], ['CARRURE', 1.6], ['CARRURE', -1.6]]) {
    const w = [...word].map(ch => g.measureText(ch).width + gap), all = w.reduce((x, y) => x + y, 0);
    let x = -all / 2;
    [...word].forEach((ch, i) => { g.save(); g.rotate(turn + at + (x + w[i] / 2) / rr); g.fillText(ch, 0, -rr + size * 0.36); g.restore(); x += w[i]; });
  }
  g.restore();
}

// Chacun fait un nombre entier de répétitions dans la boucle : la dernière image s'enchaîne avec la première.
function athlete(a, t, look) {
  const m = moves[a.id], scale = a.k, reps = Math.max(1, Math.round(SECONDS / m.duration));
  const f = Math.floor(a.pose + (t / SECONDS) * reps * m.frames.length) % m.frames.length;
  const [x0, , x1, y1] = m.box;
  g.save();
  g.translate(a.x - ((x0 + x1) / 2) * scale, FLOOR + 6 - y1 * scale); g.scale(scale, scale);
  paintMove(g, m, f, k => look[k], 9 / scale);
  g.restore();
}

export function draw(f) {
  const t = f / FPS;
  g.setTransform(1, 0, 0, 1, 0, 0);
  g.fillStyle = C.blue; g.fillRect(0, 0, W, H);
  disc(CX, CY, R, C.yellow, '#b9870c', 0);
  g.fillStyle = C.blue; g.fillRect(0, FLOOR - 8, W, H); g.fillStyle = C.ink; g.fillRect(0, FLOOR - 8, W, 14);
  // Les autres : des silhouettes ton sur ton, seuls les muscles ressortent.
  const quiet = { ground: 'transparent', body: '#3a68e4', dark: '#2c55c6', deep: '#173da6', side: '#3a68e4', main: C.yellow, ink: C.ink };
  const hero = { ground: 'transparent', body: '#e6decd', dark: '#a49a89', deep: '#5f594f', side: C.yellow, main: C.red, ink: C.ink };
  for (const a of CAST) athlete(a, t, a.hero ? hero : quiet);
}
