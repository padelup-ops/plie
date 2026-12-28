// ROSACE : le film de lancement. 28,8 secondes, 1920 × 1080, 60 images par seconde.
// Une seule règle visuelle : le bouton rond bleu EST l'app. Il attire à lui les mots épars (rendez-vous, tâches,
// notes, trajets, billets), se pose dans le coin du téléphone et allume l'écran, y répand le calendrier de l'iPhone,
// ouvre la rosace puis le pavé virtuel, reste en place quand l'appareil se déplie, et finit en « o » du nom.
// Chaque image est une fonction de son numéro : draw(f) ne dépend d'aucune image précédente.
// Les écrans sont des captures de la vraie app sur le simulateur de l'iPhone Duo (film/shots, voir prepare.py),
// avec les données d'exemple. Sont dessinés par-dessus : le doigt, le pointeur du pavé, le secteur survolé.
// Le mois vide se remplit avec les étiquettes découpées dans la capture du mois plein, chacune à sa vraie place.
import GEO from './shots/geo.js';

const W = 1920, H = 1080;
export const FPS = 60;
export const DURATION = 28.8;
export const FRAMES = Math.round(DURATION * FPS);
// Aucune coupe franche : tout est raccordé par le bouton rond.
export const CUTS = [];

const C = { top: '#f3f4fc', low: '#e2e6f8', ink: '#17204a', sub: '#5c6480', blue: '#3661e3', soft: '#dde4f6', white: '#ffffff',
            body: '#0b0b0e', edge: '#2b2d36', orange: '#c4812f', red: '#d9534f', sky: '#3f7fc6', purple: '#775c86' };
// La langue : ?lang=en dans un navigateur, ou l'attribut lang de la page (index-en.html, index-ja.html) pour le rendu.
const Q = new URLSearchParams(location.search).get('lang') || document.documentElement.lang;
const LANG = Q === 'en' || Q === 'ja' ? Q : 'fr';
const JA = LANG === 'ja';
const FACE = JA ? '"Noto Sans JP", "Inter Display", sans-serif' : '"Inter Display", Inter, sans-serif';
const TRACK = JA ? 0 : -0.022;
const G = GEO[LANG];
const COPY = {
  fr: { words: ['Rendez-vous', 'Tâches', 'Notes', 'Trajets', 'Billets'], one: 'Tout au même endroit.',
        blocks: [['Votre calendrier,', 'déjà là.'], ['Fermé,', 'plein écran.'], ['Une main', 'suffit.'], ['Depuis la liste,', 'un seul geste.'], ['Ouvert,', 'deux volets.']],
        subs: [['Rosace reprend celui de l’iPhone.'], ['Jusqu’au bord de l’appareil photo.'], ['Le bouton rond ouvre la rosace.', 'Le pavé virtuel atteint le haut de l’écran.'],
               ['Itinéraire', ', ', 'réservation', ', ', 'billet', '.'], ['La liste à gauche,\nle détail à droite.']],
        sign: 'Tout sous le pouce.', foot: 'Agenda, tâches et notes pour iPhone et iPhone Duo' },
  en: { words: ['Events', 'To-dos', 'Notes', 'Travel times', 'Tickets'], one: 'All in one place.',
        blocks: [['Your calendar,', 'already in.'], ['Closed,', 'full screen.'], ['One hand', 'is enough.'], ['From the list,', 'one tap.'], ['Open,', 'two panes.']],
        subs: [['Rosace brings in your iPhone calendar.'], ['Right up to the camera.'], ['The round button opens the wheel.', 'The virtual pad reaches the top of the screen.'],
               ['Route', ', ', 'booking', ', ', 'ticket', '.'], ['The list on the left,\nthe details on the right.']],
        sign: 'Everything under your thumb.', foot: 'Planner, to-dos and notes for iPhone and iPhone Duo' },
  ja: { words: ['予定', 'ToDo', 'メモ', '移動時間', 'チケット'], one: 'ぜんぶ、ひとつに。',
        blocks: [['いつもの予定が、', 'もうここに。'], ['閉じたまま、', '全画面。'], ['上のほうも、', '親指だけで。'], ['経路もチケットも、', '一覧からワンタップ。'], ['開いたら、', '一覧と詳細を', '並べて。']],
        subs: [['iPhoneのカレンダーを、そのまま表示。'], ['カメラのきわまで。'], ['丸ボタンでホイールが開く。', '仮想パッドで画面の上まで届く。'],
               ['経路', '、', '予約サイト', '、', 'チケット', '。'], ['左に一覧、右に詳細。']],
        sign: 'ぜんぶ、親指の下に。', foot: '予定・ToDo・メモ。iPhone と iPhone Duo に' }
}[LANG];

// ——— Le temps, en secondes. Pulsation à 100 : un temps = 0,6 s, et chaque appui tombe sur un temps. ———
export const T = {
  pop: 0.1,                        // le bouton rond arrive
  words: 0.3,                      // les cinq mots, épars
  gather: 2.4,                     // le bouton les attire
  one: 3.0,                      // « Tout au même endroit. », la rosace en filigrane
  phone: 4.8,                      // le téléphone monte, le bouton file vers son coin
  land: 5.4,                       // il s'y pose : l'écran s'allume à partir de lui
  ask: 6.6,                        // appui sur « Afficher le calendrier de l'iPhone »
  fill: [7.2, 8.8],                // le mois vide se remplit : les rendez-vous sortent du bouton rond
  cam: [11.4, 12],                 // deux ondes autour de l'appareil photo
  hand: 13.2,                       // « Une main suffit. »
  wheel: 13.8,                    // appui : la rosace
  hover: [14.4, 15],              // le doigt survole deux secteurs
  pad: 15.6,                       // second appui : le pavé virtuel
  drag: [16.2, 17.3],              // le doigt glisse sur le pavé, le pointeur monte
  click: 17.4,                     // appui sur le pavé : le pointeur touche « Liste »
  list: 18,                      // « Depuis la liste, un seul geste. »
  marks: [18.6, 19.2],             // Itinéraire, Lien
  ticket: 19.8,                  // appui sur la vignette : le billet
  fold: 21,                      // l'appareil se retourne et se déplie
  open: 21.6,                      // « Ouvert, deux volets. »
  row: 22.8,                     // appui sur un rendez-vous : le détail à droite
  end: 24.6,                       // l'appareil s'efface, le bouton va vers le nom
  name: 25.2,                      // le nom
  sign: 25.8                     // la signature
};
// Les phrases à côté du téléphone : [début, fin].
const BLOCKS = [[5.55, 10.05], [10.2, 13.1], [13.2, 17.9], [18, 20.9], [21.6, 24.5]];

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

const shots = {};
export const ready = (async () => {
  await Promise.all([
    ...['vide', 'mois-vide', 'mois', 'roue', 'pave', 'liste', 'image', 'ouvert-accueil', 'ouvert-detail'].map(async name => {
      const img = new Image(); img.src = `shots/${LANG}/${name}.png`; await img.decode(); shots[name] = img;
    }),
    ...[500, 600, 700, 800].map(w => document.fonts.load(`${w} 100px "Inter Display"`, 'Rosace Tâches’')),
    ...(JA ? [500, 700, 800].map(w => document.fonts.load(`${w} 100px "Noto Sans JP"`, COPY.sign + COPY.one)) : [])
  ]);
})();

// ——— Outils de dessin ———
function setFont(size, weight, track = TRACK, face = FACE) {
  g.font = `${weight} ${size}px ${face}`;
  g.letterSpacing = `${track * size}px`;
}
function widthOf(str, size, weight, track = TRACK, face = FACE) {
  setFont(size, weight, track, face);
  return g.measureText(str).width;
}
function type(str, x, y, { size, weight = 700, color = C.ink, align = 'left', alpha = 1, track = TRACK, face = FACE }) {
  if (alpha <= 0) return;
  setFont(size, weight, track, face);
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
function rgb(c) { return [1, 3, 5].map(i => parseInt(c.slice(i, i + 2), 16)); }
function mix(a, b, k) {
  const p = rgb(a), q = rgb(b);
  return `rgb(${p.map((v, i) => Math.round(lerp(v, q[i], k))).join(',')})`;
}

// Le bouton rond : un disque bleu et son « + ». (cx, cy) son centre, d son diamètre.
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

// ——— Le fond : un dégradé clair, deux lueurs ———
function ground() {
  const sky = g.createLinearGradient(0, 0, 0, H);
  sky.addColorStop(0, C.top); sky.addColorStop(1, C.low);
  g.fillStyle = sky; g.fillRect(0, 0, W, H);
  for (const [x, y, r, color] of [[330, 190, 760, 'rgba(255,255,255,0.85)'], [1640, 960, 820, 'rgba(206,211,247,0.75)']]) {
    const glow = g.createRadialGradient(x, y, 0, x, y, r);
    glow.addColorStop(0, color); glow.addColorStop(1, color.replace(/[\d.]+\)$/, '0)'));      // même teinte, transparente
    g.fillStyle = glow; g.fillRect(0, 0, W, H);
  }
}

// ——— L'ouverture : cinq mots épars, que le bouton attire ———
const HUB = { x: 960, y: 452, d: 156 };
const WORDS = [
  { x: 520, y: 286, color: C.blue }, { x: 1404, y: 250, color: C.orange }, { x: 1468, y: 640, color: C.purple },
  { x: 446, y: 668, color: C.sky }, { x: 1010, y: 826, color: C.red }
];
function wordChip(i, t) {
  const word = WORDS[i], label = COPY.words[i];
  const born = T.words + i * 0.17, pulled = T.gather + i * 0.1;
  const a = ease.out(seg(t, born, born + 0.4));
  if (a <= 0) return;
  const k = ease.in(seg(t, pulled, pulled + 0.5));
  if (k >= 1) return;
  const drift = Math.sin((t + i * 1.3) * 1.4) * 7;
  const size = 50, pad = 30, dot = 18;
  const wide = widthOf(label, size, 600) + pad * 2 + dot + 16, high = 92;
  // Vers le bouton, par une courbe : le mot rétrécit et s'efface en entrant.
  const bend = (i % 2 ? 1 : -1) * 90 * Math.sin(k * Math.PI);
  const x = lerp(word.x, HUB.x, k) + bend * 0.5, y = lerp(word.y + drift, HUB.y, k) + bend;
  const s = lerp(lerp(0.86, 1, a), 0.16, k), alpha = a * (1 - seg(k, 0.72, 1));
  g.save();
  g.translate(x, y); g.scale(s, s);
  g.globalAlpha = alpha;
  g.shadowColor = 'rgba(40,52,120,0.16)'; g.shadowBlur = 34; g.shadowOffsetY = 12;
  g.fillStyle = C.white;
  g.beginPath(); g.roundRect(-wide / 2, -high / 2, wide, high, high / 2); g.fill();
  g.shadowColor = 'transparent';
  g.fillStyle = word.color;
  g.beginPath(); g.arc(-wide / 2 + pad + dot / 2, 0, dot / 2, 0, 7); g.fill();
  g.restore();
  type(label, x + s * (-wide / 2 + pad + dot + 16), y + s * size * 0.355, { size: size * s, weight: 600, alpha });
}
// La rosace en filigrane autour du bouton : six secteurs, puis neuf, comme dans l'app.
function halo(t) {
  const a = ease.out(seg(t, T.one, T.one + 0.55)) * (1 - ease.inOut(seg(t, T.phone - 0.15, T.phone + 0.3)));
  if (a <= 0) return;
  const unit = 1.72 * lerp(0.82, 1, ease.out5(seg(t, T.one, T.one + 0.7))) * lerp(1, 0.7, ease.in(seg(t, T.phone - 0.15, T.phone + 0.3)));
  const ring = (r1, r2, from, span, count, base) => {
    for (let i = 0; i < count; i++) {
      const k = ease.out(seg(t, T.one + base + i * 0.035, T.one + base + i * 0.035 + 0.3));
      if (k <= 0) continue;
      const a0 = -(from + i * span) * Math.PI / 180, a1 = -(from + (i + 1) * span) * Math.PI / 180;
      const gap0 = 2.4 / r2, gap1 = 2.4 / r1;
      g.globalAlpha = a * k * 0.9;
      g.fillStyle = C.white;
      g.beginPath();
      g.arc(HUB.x, HUB.y, r2 * unit, a0 - gap0, a1 + gap0, true);
      g.arc(HUB.x, HUB.y, r1 * unit, a1 + gap1, a0 - gap1, false);
      g.closePath(); g.fill();
      if (count === 6 && i < 5) {
        const mid = (a0 + a1) / 2, r = (r1 + r2) / 2 * unit;
        g.fillStyle = WORDS[i].color;
        g.beginPath(); g.arc(HUB.x + Math.cos(mid) * r, HUB.y + Math.sin(mid) * r, 9, 0, 7); g.fill();
      }
    }
  };
  g.save();
  g.shadowColor = 'rgba(40,52,120,0.12)'; g.shadowBlur = 30; g.shadowOffsetY = 10;
  ring(52, 104, 60, 60, 6, 0);
  ring(110, 170, 20.5, 27.2, 9, 0.12);
  g.restore();
  g.globalAlpha = 1;
}
function opening(t) {
  if (t > T.phone + 0.6) return;
  halo(t);
  for (let i = 0; i < 5; i++) wordChip(i, t);
  const a = ease.out(seg(t, T.one + 0.1, T.one + 0.5)) * (1 - seg(t, T.phone - 0.1, T.phone + 0.2));
  type(COPY.one, W / 2, 906 + lerp(26, 0, ease.out(seg(t, T.one + 0.1, T.one + 0.6))), { size: 84, weight: 800, align: 'center', alpha: a });
}

// ——— L'iPhone Duo fermé : 466 × 678 points ———
const CL = { w: 466, h: 678, s: 1.3, cx: 1392, cy: 542, bezel: 12, radius: 46 };
const CAMERA = { x: 418.2, y: 47.8, r: 18.6 };
const HUB_WHEEL = { x: 283, y: 500 };               // le moyeu de la rosace, dans le coin du bouton
const OP = { w: 951, h: 669, s: 1.08, cx: 1304, cy: 542, bezel: 12, radius: 34 };

function closedLift(t) { return lerp(1180, 0, ease.out5(seg(t, T.phone, T.phone + 0.8))); }
// Du point de l'écran fermé au pixel de l'image.
function onClosed(x, y, t) {
  return [CL.cx + (x - CL.w / 2) * CL.s, CL.cy + (y - CL.h / 2) * CL.s + closedLift(t)];
}
function onOpen(x, y) { return [OP.cx + (x - OP.w / 2) * OP.s, OP.cy + (y - OP.h / 2) * OP.s]; }

// Un secteur de la rosace, teinté comme quand le doigt le survole (angles en degrés, 90 en haut).
function sectorTint(r1, r2, from, to, alpha) {
  if (alpha <= 0) return;
  const a0 = -from * Math.PI / 180, a1 = -to * Math.PI / 180;
  g.save();
  g.globalCompositeOperation = 'multiply';
  g.globalAlpha = alpha; g.fillStyle = '#c9d6fb';
  g.beginPath();
  g.arc(HUB_WHEEL.x, HUB_WHEEL.y, r2 - 1, a0 - 0.012, a1 + 0.012, true);
  g.arc(HUB_WHEEL.x, HUB_WHEEL.y, r1 + 1, a1 + 0.03, a0 - 0.03, false);
  g.closePath(); g.fill();
  g.restore();
}
// Le doigt : un disque translucide ; press de 0 à 1 quand il appuie.
function finger(x, y, alpha, press = 0) {
  if (alpha <= 0) return;
  const r = lerp(21, 17, press);
  g.save();
  g.globalAlpha = alpha;
  g.fillStyle = `rgba(23,32,74,${lerp(0.2, 0.36, press)})`;
  g.beginPath(); g.arc(x, y, r, 0, 7); g.fill();
  g.lineWidth = 1.6; g.strokeStyle = 'rgba(255,255,255,0.95)';
  g.beginPath(); g.arc(x, y, r, 0, 7); g.stroke();
  g.lineWidth = 0.7; g.strokeStyle = 'rgba(23,32,74,0.35)';
  g.beginPath(); g.arc(x, y, r + 1.1, 0, 7); g.stroke();
  g.restore();
}
// L'onde d'un appui, en points de l'écran.
function ripple(x, y, t, at, color = C.blue, reach = 46) {
  const k = (t - at) / 0.5;
  if (k < 0 || k > 1) return;
  g.save();
  g.globalAlpha = 0.6 * (1 - k); g.strokeStyle = color; g.lineWidth = 2.6;
  g.beginPath(); g.arc(x, y, lerp(16, reach, ease.out(k)), 0, 7); g.stroke();
  g.restore();
}
function press(t, at) { return seg(t, at - 0.07, at) * (1 - seg(t, at + 0.06, at + 0.2)); }
// Le pointeur du pavé virtuel : une flèche noire bordée de blanc, pointe en (x, y).
function pointer(x, y, alpha, squeeze = 0) {
  if (alpha <= 0) return;
  const s = 1.18 * (1 - 0.14 * squeeze);
  g.save();
  g.translate(x, y); g.scale(s, s);
  g.globalAlpha = alpha;
  g.shadowColor = 'rgba(0,0,0,0.3)'; g.shadowBlur = 5; g.shadowOffsetY = 2;
  g.beginPath();
  for (const [i, [px, py]] of [[0, 0], [0, 17.4], [4.3, 13.5], [7.4, 20.3], [10, 19.1], [6.9, 12.5], [12.6, 12.5]].entries()) i ? g.lineTo(px, py) : g.moveTo(px, py);
  g.closePath();
  g.lineJoin = 'round'; g.lineWidth = 2.6; g.strokeStyle = C.white; g.stroke();
  g.shadowColor = 'transparent';
  g.fillStyle = '#111318'; g.fill();
  g.restore();
}
function ringRect([x, y, w, h], t, at) {
  const k = (t - at) / 0.75;
  if (k < 0 || k > 1) return;
  const grow = lerp(1, 9, ease.out(k));
  g.save();
  g.globalAlpha = 0.9 * (1 - seg(k, 0.35, 1)); g.strokeStyle = C.blue; g.lineWidth = 2.4;
  g.beginPath(); g.roundRect(x - grow, y - grow, w + grow * 2, h + grow * 2, (h + grow * 2) / 2); g.stroke();
  g.restore();
}

// Où est le doigt sur l'écran fermé, et où est le pointeur.
const PADC = [G.pad[0] + G.pad[2] * 0.44, G.pad[1] + G.pad[3] * 0.5];
const PAD_A = [PADC[0] + 34, PADC[1] + 30], PAD_B = [PADC[0] - 30, PADC[1] - 34];
const SEGMENT = [G.modes[0] + G.modes[2] / 8, G.modes[1] + G.modes[3] / 2 + 2];     // « Liste », premier des quatre
const POINTER_A = [233, 318];
const IN0 = [HUB_WHEEL.x, HUB_WHEEL.y - 68], OUT0 = [HUB_WHEEL.x + 110, HUB_WHEEL.y - 75];
const THUMB = [G.thumb[0] + G.thumb[2] / 2, G.thumb[1] + G.thumb[3] / 2];
const FAB = [G.fab[0], G.fab[1]];
const ASK = [G.ask[0] + G.ask[2] * 0.62, G.ask[1] + G.ask[3] / 2];                        // « Afficher le calendrier de l'iPhone »
function path(t, stops) {
  // stops : [instant, point], dans l'ordre ; entre deux, un trajet adouci.
  if (t <= stops[0][0]) return stops[0][1];
  for (let i = 1; i < stops.length; i++) {
    if (t <= stops[i][0]) {
      const k = ease.inOut(seg(t, stops[i - 1][0], stops[i][0]));
      return [lerp(stops[i - 1][1][0], stops[i][1][0], k), lerp(stops[i - 1][1][1], stops[i][1][1], k)];
    }
  }
  return stops[stops.length - 1][1];
}
function closedFinger(t) {
  const below = [FAB[0] + 6, CL.h + 60];
  const p = path(t, [
    [T.ask - 0.6, [ASK[0] + 46, CL.h + 60]], [T.ask - 0.08, ASK], [T.ask + 0.2, ASK], [T.ask + 0.8, [ASK[0] + 60, CL.h + 60]],
    [T.hand + 0.2, below], [T.wheel - 0.08, FAB], [T.wheel + 0.22, FAB], [T.hover[0], IN0], [T.hover[0] + 0.28, IN0],
    [T.hover[1], OUT0], [T.hover[1] + 0.25, OUT0], [T.pad - 0.08, FAB], [T.pad + 0.2, FAB], [T.drag[0] - 0.12, PAD_A],
    [T.drag[0], PAD_A], [T.drag[1], PAD_B], [T.click + 0.25, PAD_B], [T.list + 0.05, [FAB[0] - 10, CL.h + 60]],
    [T.ticket - 0.5, [THUMB[0] + 30, CL.h + 60]], [T.ticket - 0.08, THUMB], [T.ticket + 0.3, THUMB], [T.ticket + 0.75, [THUMB[0] + 40, CL.h + 60]]
  ]);
  const down = Math.max(press(t, T.ask), press(t, T.wheel), press(t, T.pad), press(t, T.click), press(t, T.ticket),
    seg(t, T.drag[0] - 0.05, T.drag[0] + 0.05) * (1 - seg(t, T.drag[1], T.drag[1] + 0.06)));
  const alpha = seg(t, T.ask - 0.6, T.ask - 0.4) * (1 - seg(t, T.ask + 0.35, T.ask + 0.65)) + seg(t, T.hand + 0.2, T.hand + 0.4) * (1 - seg(t, T.click + 0.4, T.list)) + seg(t, T.ticket - 0.5, T.ticket - 0.3) * (1 - seg(t, T.ticket + 0.4, T.ticket + 0.7));
  return { p, down, alpha: clamp01(alpha) };
}

// L'arrivée du calendrier de l'iPhone : l'app encore vide, un appui, et le mois vide se remplit. Chaque étiquette est
// découpée dans la capture du mois plein ; elle sort du bouton rond et rejoint sa case, les plus proches d'abord.
const CHIPS = G.chips.map(([x, y, w, h], i) => {
  const cx = x + w / 2, cy = y + h / 2, far = Math.hypot(cx - FAB[0], cy - FAB[1]);
  return { x, y, w, h, cx, cy, far, sway: ((i * 7) % 5 - 2) * 9 };
}).sort((a, b) => a.far - b.far);
const FARTHEST = Math.max(...CHIPS.map(c => c.far));
const FLIGHT = 0.62;
function arrival(t) {
  const month = ease.inOut(seg(t, T.ask + 0.06, T.ask + 0.5));
  if (month < 1) g.drawImage(shots.vide, 0, 0, CL.w, CL.h);
  if (month <= 0) return;
  g.save();
  // Le mois s'ouvre à partir du doigt, comme l'écran s'est allumé à partir du bouton.
  if (month < 1) { g.beginPath(); g.arc(ASK[0], ASK[1], lerp(10, 640, month), 0, 7); g.clip(); }
  g.drawImage(shots['mois-vide'], 0, 0, CL.w, CL.h);
  const [from, to] = T.fill;
  // Ce qui n'est pas une étiquette (« +5 », jours fériés) apparaît une fois tout le monde en place.
  const rest = seg(t, to - 0.1, to + 0.25);
  if (rest > 0) { g.globalAlpha = rest; g.drawImage(shots.mois, 0, 0, CL.w, CL.h); g.globalAlpha = 1; }
  if (rest < 1) for (let i = CHIPS.length - 1; i >= 0; i--) {
    const c = CHIPS[i], start = from + (c.far / FARTHEST) * (to - from - FLIGHT);
    const raw = seg(t, start, start + FLIGHT);
    if (raw <= 0) continue;
    const k = ease.out(raw), s = lerp(0.5, 1, ease.out(seg(raw, 0, 0.8))), lift = Math.sin(raw * Math.PI);
    const x = lerp(FAB[0], c.cx, k) + c.sway * lift, y = lerp(FAB[1], c.cy, k) - 26 * lift;
    g.save();
    g.globalAlpha = seg(raw, 0, 0.18);
    if (raw < 1) { g.shadowColor = `rgba(23,32,74,${0.32 * lift})`; g.shadowBlur = 16 * CL.s; g.shadowOffsetY = 7 * lift * CL.s; }
    g.beginPath(); g.roundRect(x - c.w * s / 2, y - c.h * s / 2, c.w * s, c.h * s, 3 * s); g.fillStyle = '#8b93b5';
    if (raw < 1) g.fill();
    g.shadowColor = 'transparent'; g.clip();
    g.drawImage(shots.mois, c.x * 2, c.y * 2, c.w * 2, c.h * 2, x - c.w * s / 2, y - c.h * s / 2, c.w * s, c.h * s);
    g.restore();
  }
  // Le bouton rond passe devant : c'est de lui que tout sort. Il bat à chaque temps.
  if (t > from - 0.05 && t < to + 0.1) {
    const beat = Math.max(...[0, 0.6, 1.2].map(b => Math.sin(Math.PI * seg(t, from + b - 0.05, from + b + 0.22))));
    button(FAB[0], FAB[1], G.fab[2] * 2 * (1 + 0.09 * beat), 1);
    for (const b of [0, 0.6]) ripple(FAB[0], FAB[1], t, from + b, C.blue, 60);
  }
  g.restore();
}

// Ce que montre l'écran fermé à l'instant t, en points de l'écran.
function closedScreen(t) {
  const lit = ease.inOut(seg(t, T.land, T.land + 0.8));
  g.fillStyle = '#000'; g.fillRect(0, 0, CL.w, CL.h);
  if (lit <= 0) return;
  g.save();
  if (lit < 1) { g.beginPath(); g.arc(FAB[0], FAB[1], lerp(26, 790, lit), 0, 7); g.clip(); }
  // Le mois, puis la liste quand le pointeur a touché « Liste ».
  const toList = seg(t, T.click + 0.02, T.click + 0.27);
  if (t < T.fill[1] + 0.3) arrival(t);
  else if (toList < 1) g.drawImage(shots.mois, 0, 0, CL.w, CL.h);
  if (toList > 0) { g.globalAlpha = toList; g.drawImage(shots.liste, 0, 0, CL.w, CL.h); g.globalAlpha = 1; }

  // La rosace : le voile gagne l'écran, le disque de la rosace sort du bouton.
  const bloom = t < T.pad ? ease.out(seg(t, T.wheel, T.wheel + 0.34)) : 1 - ease.in(seg(t, T.pad, T.pad + 0.24));
  if (bloom > 0 && t < T.pad + 0.3) {
    const disc = 172, settled = t >= T.wheel + 0.36 && t < T.pad;
    g.save();
    if (!settled) { g.beginPath(); g.rect(0, 0, CL.w, CL.h); g.arc(HUB_WHEEL.x, HUB_WHEEL.y, disc, 0, 7); g.clip('evenodd'); }
    g.globalAlpha = bloom; g.drawImage(shots.roue, 0, 0, CL.w, CL.h);
    g.restore();
    g.save();
    if (!settled) {
      const s = lerp(0.25, 1, t < T.pad ? ease.back(seg(t, T.wheel, T.wheel + 0.36)) : bloom);
      g.translate(FAB[0], FAB[1]); g.scale(s, s); g.translate(-FAB[0], -FAB[1]);
      g.beginPath(); g.arc(HUB_WHEEL.x, HUB_WHEEL.y, disc, 0, 7); g.clip();
      g.globalAlpha = clamp01(bloom * 1.6); g.drawImage(shots.roue, 0, 0, CL.w, CL.h);
      g.globalAlpha = 1;
    }
    const hot = (at, until) => seg(t, at - 0.1, at) * (1 - seg(t, until, until + 0.12));
    sectorTint(35, 96, 60, 120, hot(T.hover[0], T.hover[0] + 0.36));
    sectorTint(100, 164, 20.5, 47.7, hot(T.hover[1], T.hover[1] + 0.34));
    g.restore();
  }

  // Le pavé virtuel : découpé dans sa capture, il monte du bas ; il redescend quand la liste est là.
  const up = ease.out(seg(t, T.pad + 0.12, T.pad + 0.45)), away = ease.in(seg(t, T.click + 0.4, T.list));
  if (up > 0 && away < 1) {
    const [x, y, w, h] = G.pad;
    g.save();
    g.globalAlpha = up * (1 - away);
    g.translate(0, lerp(46, 0, up) + away * 70);
    if (toList > 0) { g.beginPath(); g.roundRect(x + 1, y + 1, w - 2, h - 2, 22); g.clip(); }
    g.drawImage(shots.pave, x * 2 - 36, y * 2 - 36, w * 2 + 72, h * 2 + 72, x - 18, y - 18, w + 36, h + 36);
    g.restore();
  }
  // Depuis la liste : deux ondes sur « Itinéraire » et « Lien », puis le billet s'ouvre depuis sa vignette.
  ringRect(G.route, t, T.marks[0]);
  ringRect(G.link, t, T.marks[1]);
  const view = ease.inOut(seg(t, T.ticket + 0.03, T.ticket + 0.45));
  if (view > 0) {
    const [x, y, w, h] = G.thumb;
    g.save();
    g.beginPath();
    g.roundRect(lerp(x, 0, view), lerp(y, 0, view), lerp(w, CL.w, view), lerp(h, CL.h, view), lerp(10, 0, view));
    g.clip();
    g.globalAlpha = seg(view, 0, 0.35);
    g.drawImage(shots.image, 0, 0, CL.w, CL.h);
    g.restore();
  }

  // Le pointeur et son appui.
  const shown = seg(t, T.pad + 0.3, T.pad + 0.5) * (1 - seg(t, T.click + 0.35, T.click + 0.6));
  if (shown > 0) {
    const k = ease.inOut(seg(t, T.drag[0], T.drag[1]));
    const px = lerp(POINTER_A[0], SEGMENT[0], k), py = lerp(POINTER_A[1], SEGMENT[1], k);
    ripple(px, py, t, T.click, C.blue, 34);
    pointer(px, py, shown, press(t, T.click));
  }
  // L'onde autour de l'appareil photo : l'écran va jusqu'à lui.
  for (const at of T.cam) {
    const k = (t - at) / 0.9;
    if (k < 0 || k > 1) continue;
    g.globalAlpha = 0.85 * (1 - k); g.strokeStyle = C.blue; g.lineWidth = lerp(3.4, 1.2, k);
    g.beginPath(); g.arc(CAMERA.x, CAMERA.y, lerp(CAMERA.r + 2, CAMERA.r + 62, ease.out(k)), 0, 7); g.stroke();
    g.globalAlpha = 1;
  }
  g.restore();

  // Le doigt, par-dessus tout.
  const f = closedFinger(t);
  ripple(ASK[0], ASK[1], t, T.ask, C.white);
  ripple(FAB[0], FAB[1], t, T.wheel); ripple(FAB[0], FAB[1], t, T.pad);
  ripple(PAD_B[0], PAD_B[1], t, T.click, C.ink, 34); ripple(THUMB[0], THUMB[1], t, T.ticket);
  finger(f.p[0], f.p[1], f.alpha, f.down);
}

// Le boîtier : un rectangle noir arrondi, une ombre douce, un liseré.
function body(x, y, w, h, r, alpha = 1) {
  g.save();
  g.globalAlpha = alpha;
  g.shadowColor = 'rgba(34,44,110,0.30)'; g.shadowBlur = 80; g.shadowOffsetY = 34;
  g.fillStyle = C.body;
  g.beginPath(); g.roundRect(x, y, w, h, r); g.fill();
  g.shadowColor = 'transparent';
  g.lineWidth = 2; g.strokeStyle = C.edge;
  g.beginPath(); g.roundRect(x + 1, y + 1, w - 2, h - 2, r - 1); g.stroke();
  g.restore();
}
// La lentille, dans le rond noir que l'écran contourne.
function lens(x, y, r) {
  g.save();
  g.strokeStyle = 'rgba(255,255,255,0.09)'; g.lineWidth = r * 0.09;
  g.beginPath(); g.arc(x, y, r * 0.56, 0, 7); g.stroke();
  const glass = g.createRadialGradient(x - r * 0.12, y - r * 0.14, 0, x, y, r * 0.42);
  glass.addColorStop(0, '#2a3564'); glass.addColorStop(1, '#070912');
  g.fillStyle = glass;
  g.beginPath(); g.arc(x, y, r * 0.4, 0, 7); g.fill();
  g.fillStyle = 'rgba(255,255,255,0.5)';
  g.beginPath(); g.arc(x - r * 0.15, y - r * 0.17, r * 0.07, 0, 7); g.fill();
  g.restore();
}

// ——— Les deux appareils, et le passage de l'un à l'autre ———
const FLIP = 0.42, UNFOLD = 0.75;
function closedPhone(t) {
  if (t < T.phone || t >= T.fold + FLIP) return;
  // Il se retourne : sa largeur se referme sur la charnière de l'appareil ouvert.
  const turn = ease.in(seg(t, T.fold, T.fold + FLIP));
  const sx = lerp(1, 0.05, turn);
  const cx = lerp(CL.cx, OP.cx, turn), cy = CL.cy + closedLift(t);
  const w = CL.w * CL.s, h = CL.h * CL.s;
  g.save();
  g.translate(cx, cy); g.scale(sx, 1); g.translate(-w / 2, -h / 2);
  body(-CL.bezel, -CL.bezel, w + CL.bezel * 2, h + CL.bezel * 2, CL.radius * CL.s + 2);
  g.save();
  g.beginPath(); g.roundRect(0, 0, w, h, (CL.radius - 8) * CL.s); g.clip();
  g.scale(CL.s, CL.s);
  closedScreen(t);
  g.restore();
  lens(CAMERA.x * CL.s, CAMERA.y * CL.s, CAMERA.r * CL.s);
  if (turn > 0) rounded(-CL.bezel, -CL.bezel, w + CL.bezel * 2, h + CL.bezel * 2, CL.radius * CL.s + 2, '#05060a', turn * 0.75);
  g.restore();
}
function openScreen(t, alpha) {
  g.globalAlpha = alpha;
  g.drawImage(shots['ouvert-accueil'], 0, 0, OP.w, OP.h);
  const k = ease.inOut(seg(t, T.row + 0.03, T.row + 0.33));
  if (k > 0) { g.globalAlpha = alpha * k; g.drawImage(shots['ouvert-detail'], 0, 0, OP.w, OP.h); }
  g.globalAlpha = 1;
  if (alpha < 1) return;
  const [x, y, w, h] = G.picked, at = [x + w * 0.55, y + h * 0.5];
  const p = path(t, [[T.row - 0.5, [at[0] + 40, OP.h + 60]], [T.row - 0.08, at], [T.row + 0.3, at], [T.row + 0.8, [at[0] + 50, OP.h + 60]]]);
  ripple(at[0], at[1], t, T.row);
  finger(p[0], p[1], seg(t, T.row - 0.5, T.row - 0.3) * (1 - seg(t, T.row + 0.4, T.row + 0.7)), press(t, T.row));
}
function openDevice(t) {
  if (t < T.fold + FLIP || t > T.end + 0.6) return;
  const k = seg(t, T.fold + FLIP, T.fold + FLIP + UNFOLD);
  const sx = lerp(0.05, 1, ease.out5(k));
  // À la fin, il rétrécit vers son bouton rond et s'efface.
  const gone = ease.inOut(seg(t, T.end, T.end + 0.42));
  const [fx, fy] = onOpen(G.fabOpen[0], G.fabOpen[1]);
  const w = OP.w * OP.s, h = OP.h * OP.s;
  g.save();
  g.globalAlpha = 1 - gone;
  g.translate(fx, fy); g.scale(lerp(1, 0.72, gone), lerp(1, 0.72, gone)); g.translate(-fx, -fy);
  g.translate(OP.cx, OP.cy); g.scale(sx, 1); g.translate(-w / 2, -h / 2);
  body(-OP.bezel, -OP.bezel, w + OP.bezel * 2, h + OP.bezel * 2, OP.radius * OP.s + 6, 1 - gone);
  g.save();
  g.beginPath(); g.roundRect(0, 0, w, h, OP.radius * OP.s); g.clip();
  g.scale(OP.s, OP.s);
  openScreen(t, 1 - gone);
  g.restore();
  // La charnière : un pli très léger au milieu, plus marqué tant que l'appareil s'ouvre.
  const fold = g.createLinearGradient(w / 2 - 46, 0, w / 2 + 46, 0);
  const depth = lerp(0.42, 0.045, ease.out(k));
  fold.addColorStop(0, 'rgba(10,14,40,0)'); fold.addColorStop(0.5, `rgba(10,14,40,${depth * (1 - gone)})`); fold.addColorStop(1, 'rgba(10,14,40,0)');
  g.fillStyle = fold; g.fillRect(w / 2 - 46, 0, 92, h);
  if (k < 1) rounded(-OP.bezel, -OP.bezel, w + OP.bezel * 2, h + OP.bezel * 2, OP.radius * OP.s + 6, '#05060a', (1 - ease.out(k)) * 0.75);
  g.restore();
}

// ——— Les phrases, à gauche de l'appareil ———
const COL = 150;
function fit(lines, base, room) {
  const widest = Math.max(...lines.map(line => widthOf(line, base, 800)));
  return widest > room ? base * room / widest : base;
}
function subLine(i, t, y, alpha) {
  const parts = COPY.subs[i], size = JA ? 38 : 40;
  if (i === 3) {
    // Trois mots, chacun s'éclaire quand son bouton répond à l'écran.
    let x = COL;
    const marks = [T.marks[0], T.marks[1], T.ticket];
    parts.forEach((part, n) => {
      const lit = n % 2 === 0 ? seg(t, marks[n / 2] - 0.05, marks[n / 2] + 0.2) : 0;
      type(part, x, y, { size, weight: lit > 0 ? 600 : 500, color: mix(C.sub, C.blue, lit), alpha, track: JA ? 0 : -0.01 });
      x += widthOf(part, size, 600, JA ? 0 : -0.01);
    });
    return;
  }
  if (parts.length === 1) {
    // Une phrase, sur une ou deux lignes (à côté de l'appareil ouvert, la colonne est étroite).
    parts[0].split('\n').forEach((line, n) => type(line, COL, y + n * size * 1.32, { size, weight: 500, color: C.sub, alpha, track: JA ? 0 : -0.01 }));
    return;
  }
  // Deux phrases qui se relaient quand le pavé remplace la rosace.
  const swap = ease.inOut(seg(t, T.pad - 0.05, T.pad + 0.35));
  type(parts[0], COL, y - 22 * swap, { size, weight: 500, color: C.sub, alpha: alpha * (1 - seg(swap, 0, 0.45)), track: JA ? 0 : -0.01 });
  type(parts[1], COL, y + 22 * (1 - swap), { size, weight: 500, color: C.sub, alpha: alpha * seg(swap, 0.55, 1), track: JA ? 0 : -0.01 });
}
function copy(t) {
  BLOCKS.forEach(([from, to], i) => {
    if (t < from || t > to + 0.05) return;
    const lines = COPY.blocks[i];
    const room = (i === 4 ? OP.cx - OP.w * OP.s / 2 : CL.cx - CL.w * CL.s / 2) - COL - 84;
    const size = fit(lines, JA ? 96 : 108, room), step = size * (JA ? 1.2 : 1.07);
    const out = ease.in(seg(t, to - 0.3, to));
    const below = COPY.subs[i].length === 1 && COPY.subs[i][0].includes('\n') ? 122 : 70;
    const top = 520 - (lines.length * step + below) / 2 + size * 0.78;
    lines.forEach((line, n) => {
      const k = ease.out5(seg(t, from + n * 0.09, from + n * 0.09 + 0.55));
      type(line, COL, top + n * step + lerp(34, 0, k) - 18 * out, { size, weight: 800, alpha: seg(k, 0, 0.5) * (1 - out) });
    });
    const k = ease.out(seg(t, from + 0.3, from + 0.75));
    subLine(i, t, top + (lines.length - 1) * step + 78 + lerp(20, 0, k) - 18 * out, k * (1 - out));
  });
}

// ——— Le bouton rond, d'un bout à l'autre, et le nom ———
const NAME = 196, DOT = NAME * 0.6;
const NAME_FACE = '"Inter Display", Inter, sans-serif';      // le nom garde la même lettre dans les trois langues
function nameBox() {
  // « R », le bouton à la place du « o », « sace ».
  const left = widthOf('R', NAME, 800, -0.022, NAME_FACE), right = widthOf('sace', NAME, 800, -0.022, NAME_FACE), gap = NAME * 0.035;
  const total = left + gap + DOT + gap + right, x = W / 2 - total / 2, base = 548;
  return { x, base, left, gap, right, dot: [x + left + gap + DOT / 2, base - NAME * 0.285] };
}
function theButton(t) {
  const pop = ease.back(seg(t, T.pop, T.pop + 0.5));
  if (t < T.phone) {
    // Il bat à chaque mot qu'il attire.
    let beat = 0;
    for (let i = 0; i < 5; i++) beat = Math.max(beat, Math.sin(Math.PI * seg(t, T.gather + i * 0.1 + 0.4, T.gather + i * 0.1 + 0.62)));
    button(HUB.x, HUB.y, HUB.d * pop * (1 + 0.07 * beat));
    return;
  }
  if (t < T.land + 0.5) {
    // Il file vers le coin du téléphone, s'y pose, et laisse la place à celui de l'app.
    const k = ease.inOut(seg(t, T.phone, T.land));
    const [x, y] = onClosed(FAB[0], FAB[1], t);
    const d = lerp(HUB.d, G.fab[2] * 2 * CL.s, k);
    button(lerp(HUB.x, x, k), lerp(HUB.y, y, k), d * (1 + 0.1 * Math.sin(Math.PI * seg(t, T.land, T.land + 0.3))), 1 - seg(t, T.land + 0.3, T.land + 0.5));
    return;
  }
  if (t >= T.end) {
    const box = nameBox();
    const k = ease.inOut(seg(t, T.end, T.name));
    const [x, y] = onOpen(G.fabOpen[0], G.fabOpen[1]);
    button(lerp(x, box.dot[0], k), lerp(y, box.dot[1], k), lerp(G.fabOpen[2] * 2 * OP.s, DOT, k) * (1 + 0.06 * Math.sin(Math.PI * seg(t, T.name, T.name + 0.3))));
  }
}
function finale(t) {
  if (t < T.name - 0.05) return;
  const box = nameBox();
  const k = ease.out5(seg(t, T.name, T.name + 0.6));
  // Les lettres sortent de derrière le bouton.
  g.save();
  g.beginPath(); g.rect(0, 0, box.dot[0], H); g.clip();
  type('R', box.x + lerp(box.left * 0.7, 0, k), box.base, { size: NAME, weight: 800, alpha: seg(k, 0, 0.4), track: -0.022, face: NAME_FACE });
  g.restore();
  g.save();
  g.beginPath(); g.rect(box.dot[0], 0, W, H); g.clip();
  type('sace', box.dot[0] + DOT / 2 + box.gap - lerp(box.right * 0.5, 0, k), box.base, { size: NAME, weight: 800, alpha: seg(k, 0, 0.4), track: -0.022, face: NAME_FACE });
  g.restore();
  const s = ease.out(seg(t, T.sign, T.sign + 0.55));
  type(COPY.sign, W / 2, 690 + lerp(24, 0, s), { size: JA ? 60 : 64, weight: 600, color: C.ink, align: 'center', alpha: s });
  const foot = ease.out(seg(t, T.sign + 0.5, T.sign + 1.0));
  type(COPY.foot, W / 2, 968, { size: 30, weight: 500, color: C.sub, align: 'center', alpha: foot * 0.9, track: JA ? 0 : -0.005 });
}

export function draw(f) {
  const t = f / FPS;
  g.setTransform(1, 0, 0, 1, 0, 0);
  g.globalAlpha = 1; g.globalCompositeOperation = 'source-over'; g.shadowColor = 'transparent';
  ground();
  opening(t);
  closedPhone(t);
  openDevice(t);
  copy(t);
  finale(t);
  theButton(t);
}
