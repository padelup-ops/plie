// HÉLIUM : le film de lancement, en anglais, au format 4:5 des fils X et Reddit (1080 × 1350, 60 images par seconde).
// Une seule règle visuelle : chaque point est une pilule. Les questions du matin (« Did I take it? ») lâchent leur
// point, les pilules tombent dans le sachet du jour, et la dernière finit en point sur le « i » du nom.
// Le sachet, les pilules, la déchirure et les billes sont ceux de l'app : son shader (data/core.glsl, tiré de
// Shaders.metal) dessine ce que sa vraie scène a calculé (data/scene.json, voir sim/). L'interface autour (textes,
// anneau, menu) est redessinée à ses mesures. Chaque image est une fonction de son numéro.
const W = 1080, H = 1350;
export const FPS = 60;
export const DURATION = 25.5;
export const FRAMES = Math.round(DURATION * FPS);
export const CUTS = [];
const FACE = '"Inter Display", Inter, sans-serif';
const INK = '#111111', GREY = '#737373', PAPER = '#f1f1ef';

// ——— Le temps, en secondes. Tempo 120 : un temps = 0,5 s. sim/main.swift reprend ces instants. ———
export const T = {
  dot: 0.42, rows: [1.5, 1.75, 2, 2.25, 2.5, 2.75], drop: 3.5, day: 4.75, phone: 5, push: 6.3,
  hold: 7, pop: 7.5, land: 8.57, hold2: 9, pop2: 9.5, notNow: 10, menu: 10.75, later: 11.5,
  inside: 12.25, tap: 13, pour: 13.37, take: 15.75, pop3: 16.47, burst: [17.25, 17.5, 17.75], full: 18.8,
  week: 19, again: 20.75, swap: 21.75, name: 22.85, sign: 23.5
};

// Les pilules de la journée, dans l'ordre de la scène.
const C = { yellow: [1, 0.875, 0.29], amber: [1, 0.655, 0.17], red: [0.937, 0.20, 0.25], blue: [0.235, 0.51, 0.96], white: [0.985, 0.985, 0.99] };
const PILLS = [
  { kind: 0, half: 0, r: 43, c: [C.yellow, C.yellow], a: 0.47 }, { kind: 3, half: 22, r: 33.5, c: [C.amber, C.white], a: -0.4 },
  { kind: 0, half: 0, r: 43, c: [C.red, C.red], a: 0.47 }, { kind: 2, half: 31, r: 28.5, c: [C.blue, C.white], a: -0.4 },
  { kind: 3, half: 22, r: 33.5, c: [C.amber, C.white], a: -0.4 }, { kind: 1, half: 31, r: 29, c: [C.white, C.white], a: -0.4 }];
// Les questions, du haut en bas, et la pilule qui leur sert de point.
const ROWS = [['Did I take it?', 0], ['The red one?', 2], ['With food?', 1], ['Before bed?', 3], ['Twice today?', 5], ['Or yesterday?', 4]];
const ROW = { x: 88, y: 268, step: 171, size: 124 };
const HOOK = { x: 84, y: [640, 888], size: 262 };
// Le fond prend la couleur de la pilule qui attend dans la poche.
const GROUNDS = [[T.phone, ['#ffe588', '#ffcd45'], [201, 400]], [T.pop, ['#ffcb8c', '#ffa740'], null], [T.pop2, ['#ff9d95', '#f7655c'], null],
  [T.later, ['#a3cbff', '#5393f7'], null], [T.pop3, ['#ffcb8c', '#ffa740'], null], [T.burst[0], ['#ff9d95', '#f7655c'], null],
  [T.burst[1], ['#dcdfe8', '#c3c8d6'], null], [T.burst[2] + 0.02, [PAPER, PAPER], null]];

const clamp01 = x => (x < 0 ? 0 : x > 1 ? 1 : x);
const lerp = (a, b, k) => a + (b - a) * k;
const seg = (t, a, b) => clamp01((t - a) / (b - a));
const S = (a, b, x) => { const k = seg(x, a, b); return k * k * (3 - 2 * k); };
const E = {
  in: k => k * k * k, out: k => 1 - (1 - k) ** 3, out5: k => 1 - (1 - k) ** 5,
  inOut: k => (k < 0.5 ? 4 * k ** 3 : 1 - ((-2 * k + 2) ** 3) / 2),
  back: (k, c = 1.7) => 1 + (c + 1) * (k - 1) ** 3 + c * (k - 1) ** 2
};
const hex = c => `rgb(${c.map(v => Math.round(v * 255)).join(',')})`;

export const canvas = document.getElementById('film');
canvas.width = W; canvas.height = H;
const main = canvas.getContext('2d', { alpha: false });
let g = main;
g.imageSmoothingQuality = 'high';
const layer = Object.assign(document.createElement('canvas'), { width: W, height: H }).getContext('2d');

let D, G;                                   // la scène enregistrée, ses mesures
const glc = document.createElement('canvas'); glc.width = W; glc.height = H;
const gl = glc.getContext('webgl2', { premultipliedAlpha: true, preserveDrawingBuffer: true, alpha: true, antialias: false });
const P = {};
const only = new URLSearchParams(location.search).get('only');

export const ready = (async () => {
  await Promise.all([400, 500, 600, 700].map(w => document.fonts.load(`${w} 100px "Inter Display"`, 'Hélium?’')));
  if (only === 'dots') return;
  D = await (await fetch('data/scene.json')).json();
  G = D.geo;
  const core = await (await fetch('data/core.glsl')).text();
  const im = new Image(); im.src = 'data/folds.png'; await im.decode();
  const vs = '#version 300 es\nin vec2 a; void main() { gl_Position = vec4(a, 0.0, 1.0); }';
  const at = `uniform vec3 cam; out vec4 o; vec2 here() { return vec2(gl_FragCoord.x, ${H}.0 - gl_FragCoord.y) / cam.x + cam.yz; }`;
  const make = body => {
    const p = gl.createProgram();
    for (const [type, src] of [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, core + at + body]]) {
      const s = gl.createShader(type); gl.shaderSource(s, src); gl.compileShader(s);
      if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw Error(gl.getShaderInfoLog(s));
      gl.attachShader(p, s);
    }
    gl.bindAttribLocation(p, 0, 'a'); gl.linkProgram(p);
    const u = {};
    return { p, u: n => (n in u ? u[n] : (u[n] = gl.getUniformLocation(p, n))) };
  };
  P.pouch = make('uniform vec4 frame, shape, tear, pull; uniform float mode, seal; void main() { o = pouchColor(here(), 1.0 / cam.x, frame, shape, tear, pull, mode, seal, 0.0); }');
  P.pill = make('uniform vec2 center; uniform vec3 X, Y, Z, c1, c2; uniform vec4 shape; void main() { o = pillColor(here() - center, 1.0 / cam.x, X, Y, Z, shape, c1, c2); }');
  gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW);
  gl.enableVertexAttribArray(0); gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
  gl.bindTexture(gl.TEXTURE_2D, gl.createTexture());
  gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, im);
  for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.REPEAT], [gl.TEXTURE_WRAP_T, gl.REPEAT]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
  gl.viewport(0, 0, W, H); gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA); gl.enable(gl.SCISSOR_TEST);
})();

// ——— Le rendu de l'app ———
const CANVAS = { s: 1, x: W / 2, y: H / 2 };            // la « caméra » où un point vaut un pixel
function box(cam, x0, y0, x1, y1) {                     // limite le calcul au rectangle utile
  const px = x => (x - cam.x) * cam.s + W / 2, py = y => (y - cam.y) * cam.s + H / 2;
  const a = Math.max(0, Math.floor(px(x0))), b = Math.min(W, Math.ceil(px(x1))), c = Math.max(0, Math.floor(py(y0))), d = Math.min(H, Math.ceil(py(y1)));
  if (b <= a || d <= c) return false;
  gl.scissor(a, H - d, b - a, d - c);
  return true;
}
function start(prog, cam) {
  gl.useProgram(prog.p);
  gl.uniform3f(prog.u('cam'), cam.s, cam.x - W / 2 / cam.s, cam.y - H / 2 / cam.s);
}
function clear() { gl.scissor(0, 0, W, H); gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT); }
function show(alpha = 1) { g.globalAlpha = alpha; g.drawImage(glc, 0, 0); g.globalAlpha = 1; }
const flat = a => ({ X: [Math.cos(a), Math.sin(a), 0], Y: [-Math.sin(a), Math.cos(a), 0], Z: [0, 0, 1] });
function pill(cam, s) {                                 // s : {k, h, r, x, y, c:[6], X, Y, Z, o}
  const half = s.h + s.r * 1.1 + s.r * 0.5 * s.o + 3;
  if (s.r * cam.s < 0.6 || !box(cam, s.x - half, s.y - half, s.x + half, s.y + half)) return;
  const { u } = P.pill;
  start(P.pill, cam);
  gl.uniform2f(u('center'), s.x, s.y);
  for (const n of ['X', 'Y', 'Z']) gl.uniform3f(u(n), ...s[n]);
  gl.uniform3f(u('c1'), ...s.c.slice(0, 3)); gl.uniform3f(u('c2'), ...s.c.slice(3, 6));
  gl.uniform4f(u('shape'), s.k, s.h, s.r, s.o);
  gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
}
const spot = (i, x, y, r, a = PILLS[i].a) => ({ k: PILLS[i].kind, h: r * PILLS[i].half / PILLS[i].r, r, x, y, c: PILLS[i].c.flat(), ...flat(a), o: 0 });
/// Une pilule dessinée à l'écran, en pixels : le point d'une phrase.
let marks = [];
function dots() {
  if (!marks.length) return;
  for (const m of marks) {                               // une ombre légère : la pilule est posée sur la page
    g.save(); g.shadowColor = 'rgba(30,24,10,.30)'; g.shadowBlur = m.r * 0.7; g.shadowOffsetY = m.r * 0.22 + 4000; g.translate(m.x, m.y - 4000);
    g.lineCap = 'round'; g.lineWidth = m.r * 1.86; g.strokeStyle = '#000'; g.beginPath(); g.moveTo(-m.h * m.X[0], -m.h * m.X[1]); g.lineTo(m.h * m.X[0] + 0.01, m.h * m.X[1]); g.stroke(); g.restore();
  }
  clear(); for (const m of marks) pill(CANVAS, m); show(); marks = []; }
function pouch(cam, f, mode) {
  const [x, y, w, h] = f.f;
  if (!box(cam, x - 34, y - 26, x + w + 34, y + h + w * 0.26 + 40)) return;
  const { u } = P.pouch;
  start(P.pouch, cam);
  gl.uniform4f(u('frame'), x, y, w, h); gl.uniform4f(u('shape'), ...f.k); gl.uniform4f(u('tear'), ...f.t); gl.uniform4f(u('pull'), ...(f.q || [0, 0, 0, 0]));
  gl.uniform1f(u('mode'), mode); gl.uniform1f(u('seal'), f.e);
  gl.uniform1fv(u('D'), new Float32Array(f.p.length ? f.p : [0])); gl.uniform1i(u('count'), f.p.length);
  gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
}

// ——— Le texte ———
function font(size, weight = 700, track = -0.03) { g.font = `${weight} ${size}px ${FACE}`; g.letterSpacing = `${track * size}px`; g.textBaseline = 'alphabetic'; }
function width(str, size, weight, track) { font(size, weight, track); return g.measureText(str).width; }
function type(str, x, y, { size, weight = 700, color = INK, align = 'left', alpha = 1, track = -0.03 }) {
  if (alpha <= 0) return;
  font(size, weight, track); g.textAlign = align; g.globalAlpha = alpha; g.fillStyle = color; g.fillText(str, x, y); g.globalAlpha = 1; g.textAlign = 'left';
}
/// La place du point d'une phrase et son rayon : un peu plus gros que celui de la police.
function dotAt(sign, x, y, size, i) {
  const p = PILLS[i], r = size * (p.half ? 0.112 : 0.145);
  // Sous le crochet du « ? » ; après une phrase, un souffle plus loin que le point de la police.
  const wide = p.half ? r * (0.55 + p.half / p.r * 0.95) : r;
  return { x: sign === '?' ? x + size * 0.262 + (p.half ? r * 0.35 : 0) : x + size * 0.045 + wide, y: y - r * (p.half ? 1.05 : 0.94), r };
}
/// « ? » sans son point.
function hook(x, y, size, alpha = 1, color = INK) {
  const up = size * 0.115;
  g.save(); g.beginPath(); g.rect(x - size, y - size * 1.4, size * 3, size * 1.2 - up); g.clip();
  type('?', x + size * 0.03, y - up, { size, alpha, color }); g.restore();
}
const ends = str => [str.slice(0, -1), str.slice(-1)];
/// Une phrase dont le point est une pilule. Les mots montent l'un après l'autre derrière une ligne ; elle sort de même.
function phrase(str, i, x, y, size, t, a, b, { color = INK, step = 0.07, dot = true, squeeze = 0 } = {}) {
  if (t < a || t > b + 0.3) return;
  const [body, sign] = ends(str), words = body.split(' ');
  const all = size * (1 - squeeze), out = E.in(seg(t, b, b + 0.22));
  g.save(); g.beginPath(); g.rect(0, y - size * 1.0, W, size * 1.32); g.clip();
  let cx = x;
  words.forEach((w, k) => {
    const inn = E.out5(seg(t, a + k * step, a + k * step + 0.34));
    const dy = (1 - inn) * size * 1.15 - out * size * 1.2;
    type(w, cx, y + dy, { size: all, color });
    cx += width(w + (k < words.length - 1 ? ' ' : ''), all);
    if (k === words.length - 1 && sign === '?') hook(cx, y + dy, all, 1, color);
  });
  g.restore();
  const at = dotAt(sign, cx, y, all, i), d0 = a + words.length * step + 0.02, k = seg(t, d0, d0 + 0.3);
  if (dot && k > 0 && out < 1) {
    const drop = (1 - E.out(k)) * -size * 0.7 + Math.abs(Math.sin(k * Math.PI * 2)) * (1 - k) * -size * 0.12;
    marks.push(spot(i, at.x, at.y + drop - out * size * 1.1, at.r * (1 - 0.6 * out) * Math.min(1, k * 4)));
  }
}

// ——— La caméra : [instant, x, y, échelle], une seule prise du début à la fin de la journée. ———
const CAM = [[0, 201, -312, 2], [3.52, 201, -312, 2], [4.95, 201, 339, 1.21], [6.3, 201, 339, 1.23], [6.98, 201, 574, 2.05], [12.8, 201, 571, 2.09],
  [13.5, 201, 398, 1.98], [15.1, 201, 402, 2.0], [15.65, 201, 505, 2.0], [16.4, 201, 574, 2.05], [18.7, 201, 572, 2.09], [19, 201, 572, 2.09], [19.5, 201, -380, 2.09]];
function camera(t) {
  let i = 0;
  while (i < CAM.length - 2 && t >= CAM[i + 1][0]) i++;
  const [a, x0, y0, s0] = CAM[i], [b, x1, y1, s1] = CAM[i + 1];
  const still = Math.abs(y1 - y0) < 8, k = still ? seg(t, a, b) : E.inOut(seg(t, a, b));
  // L'échelle change en progression géométrique, pour un zoom régulier.
  return { x: lerp(x0, x1, k), y: lerp(y0, y1, k), s: s0 * (s1 / s0) ** k };
}

// ——— Les questions ———
function rowDot(n) {
  const [str, i] = ROWS[n], [body] = ends(str), y = ROW.y + n * ROW.step;
  return { i, ...dotAt('?', ROW.x + width(body, ROW.size), y, ROW.size, i) };
}
/// Pour sim/ : d'où part chaque pilule (en points, dans la scène), à quelle taille.
export function drops() {
  const c = CAM[0], out = [];
  ROWS.forEach((_, n) => {
    const d = rowDot(n);
    out[d.i] = { x: (d.x - W / 2) / c[3] + c[1], y: (d.y - H / 2) / c[3] + c[2], s: d.r / c[3] / PILLS[d.i].r, a: PILLS[d.i].a, t: T.drop + (5 - n) * 0.022 };
  });
  return out;
}
function questions(t, lift) {
  // La première question tient toute l'image, puis ses mots se rangent sur la première ligne.
  const k = E.inOut(seg(t, T.rows[0] - 0.12, T.rows[0] + 0.3)), size = lerp(HOOK.size, ROW.size, k);
  const places = [['Did ', 0, 0], ['I ', 0, width('Did ', 1000) / 1000], ['take ', 1, 0], ['it', 1, width('take ', 1000) / 1000], ['?', 1, width('take it', 1000) / 1000]];
  const one = width('Did I ', 1000) / 1000;
  places.forEach(([w, line, off], n) => {
    const hx = HOOK.x + off * HOOK.size, hy = HOOK.y[line];
    const rx = ROW.x + (off + (line ? one : 0)) * ROW.size, ry = ROW.y;
    const kk = E.inOut(seg(t, T.rows[0] - 0.12 + n * 0.02, T.rows[0] + 0.24 + n * 0.02));
    const x = lerp(hx, rx, kk), y = lerp(hy, ry, kk) - lift, s = lerp(HOOK.size, ROW.size, kk);
    if (w === '?') hook(x, y, s); else type(w, x, y, { size: s });
    if (n === 4 && t < T.drop) {
      const d = dotAt('?', x, y, s, 0), f = seg(t, 0.02, T.dot);
      // La pilule tombe à sa place et rebondit : la question est posée.
      const y0 = t < T.dot ? lerp(150, d.y, f * f) : d.y - 74 * Math.abs(Math.sin(seg(t, T.dot, T.dot + 0.42) * Math.PI)) * (1 - seg(t, T.dot, T.dot + 0.5)) - 16 * Math.sin(seg(t, T.dot + 0.42, T.dot + 0.62) * Math.PI);
      const squash = t > T.dot && t < T.dot + 0.07 ? 0.94 : 1;
      marks.push(spot(0, d.x, y0, d.r * squash, PILLS[0].a - (1 - seg(t, 0, T.dot + 0.5)) * 2.6));
    }
  });
  ROWS.forEach(([str, i], n) => {
    if (!n) return;
    phrase(str, i, ROW.x, ROW.y + n * ROW.step - lift, ROW.size, t, T.rows[n] - 0.06, 99, { step: 0.05, dot: t < T.drop });
  });
  return size;
}

// ——— Le téléphone et l'interface, en points de l'app ———
const path = d => new Path2D(d);
function round(x, y, w, h, r, color, alpha = 1) {
  if (alpha <= 0) return;
  g.globalAlpha = alpha; g.fillStyle = color; g.beginPath(); g.roundRect(x, y, w, h, r); g.fill(); g.globalAlpha = 1;
}
function disc(x, y, r, color, alpha = 1) { if (alpha <= 0 || r <= 0) return; g.globalAlpha = alpha; g.fillStyle = color; g.beginPath(); g.arc(x, y, r, 0, 7); g.fill(); g.globalAlpha = 1; }
function stroke(d, x, y, w, color = INK, alpha = 1, k = 1) {
  if (alpha <= 0) return;
  g.save(); g.translate(x, y); g.scale(k, k); g.globalAlpha = alpha; g.strokeStyle = color; g.lineWidth = w; g.lineCap = 'round'; g.lineJoin = 'round'; g.stroke(path(d)); g.restore();
}
const ICON = { check: 'M-7.2 .6 L-2.2 6 L7.4 -6.6', clock: 'M0 -9.6 A9.6 9.6 0 1 0 .01 -9.6 M0 -5.2 L0 .4 L4.4 .4', undo: 'M-4.6 -9.4 L-9 -4.8 L-4.6 -.2 M-8.6 -4.8 L3.4 -4.8 A5.4 5.4 0 0 1 3.4 6.4 L-1.4 6.4', cross: 'M-6.4 -6.4 L6.4 6.4 M6.4 -6.4 L-6.4 6.4' };

const stateAt = t => { let s = D.texts[0]; for (const x of D.texts) if (x.at <= t) s = x; return s; };
const since = (t, key) => { let v = null, at = 0; for (const x of D.texts) { if (x.at > t) break; const w = JSON.stringify(x[key]); if (w !== v) { v = w; at = x.at; } } return at; };
const before = at => { let s = D.texts[0]; for (const x of D.texts) if (x.at < at) s = x; return s; };
const landing = id => { for (const x of D.texts) if (x.ring.find(r => r.id === id && r.on)) return x.at; return 1e9; };

function ring(x, y, size, line, slices, alpha = 1) {     // slices : [{c, k}], k de 0 à 1
  const n = slices.length, step = 1 / n, rr = (size - line) / 2;
  const gap = Math.min(step * 0.42, (line * 0.55 + (size > 40 ? 3.4 : 1.6)) / (Math.PI * (size - line)) + line / (Math.PI * (size - line)));
  g.save(); g.globalAlpha = alpha; g.lineWidth = line; g.lineCap = 'round';
  slices.forEach((s, i) => {
    const a = (i * step + gap / 2) * 2 * Math.PI - Math.PI / 2, b = ((i + 1) * step - gap / 2) * 2 * Math.PI - Math.PI / 2;
    g.strokeStyle = '#dfdfdf'; g.beginPath(); g.arc(x, y, rr, a, b); g.stroke();
    if (s.k > 0) { g.strokeStyle = hex(s.c); g.beginPath(); g.arc(x, y, rr, a, lerp(a + 0.001, b, s.k)); g.stroke(); }
  });
  g.restore();
}
const slicesAt = t => stateAt(t).ring.map(r => { const at = landing(r.id); return { c: r.c, k: t < at ? 0 : E.out(seg(t, at, at + 0.4)) }; });

function phone(k) {                                       // le boîtier se referme autour du sachet
  const m = lerp(150, 0, E.out5(k)), a = clamp01(k * 3);
  g.save(); g.globalAlpha = a;
  g.shadowColor = 'rgba(40,20,0,.30)'; g.shadowBlur = 90; g.shadowOffsetY = 40;
  g.fillStyle = '#0b0b0d'; g.beginPath(); g.roundRect(-11 - m, -11 - m, 424 + 2 * m, 896 + 2 * m, 66 + m); g.fill();
  g.shadowColor = 'transparent'; g.strokeStyle = '#47484e'; g.lineWidth = 1.6; g.stroke();
  g.fillStyle = '#fdfdfd'; g.beginPath(); g.roundRect(-m, -m, 402 + 2 * m, 874 + 2 * m, 55 + m * 0.9); g.fill(); g.restore();
}
function statusBar(alpha) {
  round(138.5, 14, 125, 36.5, 18.3, '#000', alpha);
  type('9:41', 65, 38, { size: 17, weight: 600, align: 'center', alpha, track: -0.01 });
  g.globalAlpha = alpha; g.fillStyle = '#000';
  [4.2, 6.4, 8.8, 11.4].forEach((h, i) => { g.beginPath(); g.roundRect(309 + i * 4.9, 38 - h, 3.2, h, 1); g.fill(); });
  g.strokeStyle = '#000'; g.lineWidth = 2.5; g.lineCap = 'butt';
  for (const r of [3.4, 7.4, 11.4]) { g.beginPath(); g.arc(341.5, 37.6, r, -Math.PI * 0.75, -Math.PI * 0.25); g.stroke(); }
  g.globalAlpha = alpha * 0.4; g.lineWidth = 1; g.beginPath(); g.roundRect(357.5, 26.5, 24, 12, 3.8); g.stroke();
  g.globalAlpha = alpha; g.beginPath(); g.roundRect(359.5, 28.5, 20, 8, 2.2); g.fill(); g.globalAlpha = 1;
}
/// Un texte de l'app qui change : l'ancien s'efface pendant que le nouveau vient.
function swapText(t, key, draw) {
  const at = since(t, key), k = at <= D.start ? 1 : seg(t, at, at + 0.3);
  if (k < 0.45) draw(before(at)[key], 1 - S(0, 0.45, k));
  if (k > 0.35) draw(stateAt(t)[key], S(0.35, 1, k));
}
const OPEN = () => D.texts.find(x => x.opened).at, SHUT = () => D.texts.find((x, i) => i && D.texts[i - 1].opened && !x.opened).at;

function finger(t, x, y, a, b) {                          // le doigt : se pose en a, se lève en b
  const k = Math.min(E.out(seg(t, a - 0.22, a)), 1 - E.in(seg(t, b, b + 0.2)));
  if (k <= 0) return;
  const r = lerp(40, 25, E.out(seg(t, a - 0.22, a)));
  disc(x, y, r, '#000', 0.20 * k);
  g.globalAlpha = 0.5 * k; g.strokeStyle = '#fff'; g.lineWidth = 2; g.beginPath(); g.arc(x, y, r, 0, 7); g.stroke(); g.globalAlpha = 1;
}

function interface_(t, f, alpha) {
  const o = S(0, 1, seg(t, OPEN(), OPEN() + 0.5)) * (1 - S(0, 1, seg(t, SHUT(), SHUT() + 0.5)));       // composition ouverte
  const st = stateAt(t);
  const y = lerp(G.side[1], G.actionY, o);
  if (o > 0.01) {                                        // le trait des sachets, puis les lignes
    const [sx, sy, sw, sh] = D.sachets, n = D.parts.length, w = (sw - D.gap * (n - 1)) / n, l = S(0.86, 1, f.o) * alpha, op = S(0.45, 0.9, f.o) * S(0.35, 0.9, o) * alpha;
    if (f.k[1] > 1) {
      for (let i = 0; i < n; i++) round(sx + i * (w + D.gap) + 4, D.lineY, w - 8, 1, 0, '#b8b8b8', l);
      type(D.line, sx + sw - w / 2, D.lineY - 7, { size: 12.5, weight: 400, color: GREY, align: 'center', alpha: l, track: 0 });
      D.parts.forEach(([name, amount], i) => {
        const yy = G.rowsY + i * 44 + 27.5 + (1 - f.o) * 40;
        if (op > 0) { g.globalAlpha = op; g.drawImage(BEADS[i], sx, yy - 12, 12.5, 12.5); g.globalAlpha = 1; }
        type(name, sx + 22.5, yy, { size: 17, weight: 400, alpha: op, track: -0.012 });
        type(amount, sx + sw - 62, yy, { size: 17, weight: 400, color: GREY, align: 'right', alpha: op, track: -0.012 });
        type(`${f.n?.[i] ?? 0}%`, sx + sw, yy, { size: 17, weight: 500, align: 'right', alpha: op, track: -0.012 });
        if (i < n - 1) round(sx + 23, yy + 16, sw - 23, 1, 0, '#e5e5e5', op);
      });
    }
  }
  // Le nom et l'heure
  const ny = lerp(G.nameY, G.titleY, o), cy = lerp(G.nameY + 32, G.captionY, o), ns = lerp(28, 37, o);
  const travel = 1 - S(0, 0.3, o) * S(0, 0.3, 1 - o);      // le nom s'efface en passant devant les sachets
  swapText(t, 'name', (s, a) => type(s, 201, ny + ns * 0.36, { size: ns, weight: 600, align: 'center', alpha: a * alpha * travel, track: -0.022 }));
  swapText(t, 'caption', (s, a) => s && type(s, 201, cy + 6, { size: 17, weight: 400, color: GREY, align: 'center', alpha: a * alpha, track: -0.012 }));
  if (o > 0) type(D.texts.find(x => x.opened).note, 201, G.titleY + 39, { size: 17, weight: 400, color: GREY, align: 'center', alpha: S(0.75, 1, o) * alpha, track: -0.012 });
  // L'anneau
  const x = G.check[0];
  disc(x, y, 32, '#f2f2f2', alpha);
  if (t < T.week) ring(x, y, 64, 4.2, slicesAt(t), alpha);     // ensuite, c'est l'anneau de la semaine
  stroke(ICON.check, x, y, 2.1, INK, alpha);
  if (f.b) {
    const [r, gg, b, scale, fade, text] = f.b, a = fade * (1 - seg(t, T.week - 0.15, T.week));
    g.save(); g.translate(x, y - 12 * text); g.scale(scale, scale); g.globalAlpha = a * alpha;
    g.shadowColor = 'rgba(0,0,0,.14)'; g.shadowBlur = 18; g.shadowOffsetY = 8;
    const fill = g.createRadialGradient(-14, -20, 4, 0, 0, 52); fill.addColorStop(0, hex([lerp(r, 1, 0.45), lerp(gg, 1, 0.45), lerp(b, 1, 0.45)])); fill.addColorStop(0.45, hex([r, gg, b])); fill.addColorStop(1, hex([r * 0.88, gg * 0.88, b * 0.88]));
    g.fillStyle = fill; g.beginPath(); g.arc(0, 0, 49, 0, 7); g.fill(); g.shadowColor = 'transparent';
    type('+1', 0, 12.5, { size: 35, weight: 700, align: 'center', alpha: a * text * alpha, color: (r + gg + b) / 3 < 0.62 ? '#fff' : '#1c1c1c', track: -0.02 });
    g.restore();
  }
  // Le bouton de droite : annuler juste après une prise, sinon reporter, ou fermer
  const undo = seg(t, T.pop, T.pop + 0.25) * (1 - seg(t, T.notNow - 0.25, T.notNow)) + seg(t, T.pop3, T.pop3 + 0.25), cross = S(0.45, 0.8, o);
  const press = 1 - 0.08 * Math.sin(Math.PI * seg(t, T.menu - 0.1, T.menu + 0.18));
  disc(G.side[0], y, 32 * press, '#f2f2f2', alpha);
  stroke(ICON.clock, G.side[0], y, 1.9, INK, alpha * (1 - clamp01(undo)) * (1 - cross));
  stroke(ICON.undo, G.side[0], y, 2, INK, alpha * clamp01(undo) * (1 - cross));
  stroke(ICON.cross, G.side[0], y, 2.1, INK, alpha * cross);
  // « Take »
  const on = E.back(seg(t, T.tap + 0.5, T.tap + 0.9), 1.2) * (1 - E.in(seg(t, T.take, T.take + 0.18)));
  if (on > 0.02) {
    g.save(); g.translate(201, G.actionY); g.scale(on, on);
    round(-93, -32, 186, 64, 32, '#000', alpha * clamp01(on * 2)); type('Take now', 0, 6, { size: 17, weight: 500, color: '#fff', align: 'center', alpha: alpha * clamp01(on * 2), track: -0.01 }); g.restore();
  }
}
function menu(t, cam) {                                    // le menu « plus tard »
  const k = E.back(seg(t, T.menu, T.menu + 0.36), 1.3) * (1 - E.in(seg(t, T.later + 0.1, T.later + 0.3)));
  if (k <= 0.02) return;
  const x = 126.8, y = 485, w = 250, h = 245, z = lerp(0.25, 1, k), ox = x + w * 0.9, oy = y + h * 0.97, a = clamp01(k * 1.6);
  const X = v => (ox + (v - ox) * z - cam.x) * cam.s + W / 2, Y = v => (oy + (v - oy) * z - cam.y) * cam.s + H / 2;
  // Le verre dépoli : ce qui est dessous, flouté.
  g.save(); g.setTransform(1, 0, 0, 1, 0, 0);
  g.globalAlpha = a; g.shadowColor = 'rgba(0,0,0,.20)'; g.shadowBlur = 60; g.shadowOffsetY = 22;
  g.beginPath(); g.roundRect(X(x), Y(y), X(x + w) - X(x), Y(y + h) - Y(y), 36 * z * cam.s); g.fillStyle = '#fff'; g.fill(); g.shadowColor = 'transparent'; g.clip();
  g.filter = 'blur(42px)'; g.drawImage(under(), 0, 0); g.filter = 'none';
  g.globalAlpha = a * 0.62; g.fillStyle = '#fff'; g.fillRect(0, 0, W, H); g.restore();
  g.save(); g.translate(ox, oy); g.scale(z, z); g.translate(-ox, -oy);
  g.globalAlpha = a * 0.9; g.strokeStyle = '#fff'; g.lineWidth = 1; g.beginPath(); g.roundRect(x + 0.5, y + 0.5, w - 1, h - 1, 35.5); g.stroke(); g.globalAlpha = 1;
  const hit = seg(t, T.later - 0.12, T.later) * (1 - seg(t, T.later + 0.05, T.later + 0.2));
  round(x + 10, y + 70, w - 20, 53, 18, '#000', 0.08 * hit * a);
  type('Skip today', x + 24, y + 42, { size: 17, weight: 500, alpha: a, track: -0.012 });
  round(x + 24, y + 63, w - 48, 1, 0, '#000', 0.10 * a);
  [['4 hours later', 2], ['1 hour later', 1], ['30 minutes later', 0]].forEach(([s, i], n) => {
    const yy = y + 69 + n * 54;
    type(s, x + 24, yy + 24, { size: 17, weight: 500, alpha: a, track: -0.012 });
    type(D.later[i], x + 24, yy + 43, { size: 14, weight: 400, color: GREY, alpha: a, track: 0 });
  });
  g.restore();
}
let copy;
function under() { if (!copy) { copy = document.createElement('canvas'); copy.width = W; copy.height = H; } const c = copy.getContext('2d'); c.drawImage(canvas, 0, 0); return copy; }

// Les billes de la composition, comme BeadLook dans l'app.
const BEADS = [[0.90, 0.235, 0.20], [0.97, 0.815, 0.27], [0.20, 0.45, 0.93]].map(c => {
  const b = document.createElement('canvas'), n = 96; b.width = b.height = n;
  const x = b.getContext('2d'), shade = (k, w = 0) => hex(c.map(v => v * k * (1 - w) + w));
  const f = x.createRadialGradient(n * 0.40, n * 0.34, 0, n * 0.5, n * 0.5, n * 0.54);
  f.addColorStop(0, shade(1, 0.22)); f.addColorStop(0.42, shade(1, 0.04)); f.addColorStop(0.74, shade(0.9)); f.addColorStop(1, shade(0.66));
  x.fillStyle = f; x.beginPath(); x.arc(n / 2, n / 2, n / 2 - 4, 0, 7); x.fill();
  const s = x.createRadialGradient(n * 0.36, n * 0.28, 0, n * 0.36, n * 0.28, n * 0.17);
  s.addColorStop(0, 'rgba(255,255,255,.75)'); s.addColorStop(1, 'rgba(255,255,255,0)'); x.fillStyle = s; x.fill();
  return b;
});

function ground(t) {
  g.fillStyle = PAPER; g.fillRect(0, 0, W, H);
  if (t >= T.week) return;
  const cam = camera(t);
  for (const [at, [top, low], from] of GROUNDS) {
    if (t < at) break;
    const k = E.out(seg(t, at, at + 0.55)), [px, py] = from || G.pocket;
    const x = (px - cam.x) * cam.s + W / 2, y = (py - cam.y) * cam.s + H / 2;
    const fill = g.createLinearGradient(0, 0, 0, H); fill.addColorStop(0, top); fill.addColorStop(1, low);
    g.fillStyle = fill; g.beginPath(); g.arc(x, y, k * 1500, 0, 7); g.fill();
  }
}

const inBag = (p, i) => ({ k: p[i + 5], h: p[i + 6] * p[i + 4], r: p[i + 7] * p[i + 4], x: p[i], y: p[i + 1], c: p.slice(i + 8, i + 14), X: [p[i + 2], p[i + 3], 0], Y: [-p[i + 3], p[i + 2], 0], Z: [0, 0, 1], o: 0 });

// ——— La journée : chute, téléphone, prises, composition ———
function day(t) {
  const cam = camera(t), f = D.frames[Math.max(0, Math.min(D.frames.length - 1, Math.round((t - D.start) * D.fps)))];
  const ui = seg(t, T.phone, T.phone + 0.5);
  ground(t);
  if (t < 5) questions(t, (cam.y - CAM[0][2]) * 2);       // les phrases restent en haut pendant que l'on descend
  const world = () => g.setTransform(cam.s, 0, 0, cam.s, W / 2 - cam.x * cam.s, H / 2 - cam.y * cam.s), screen = () => g.setTransform(1, 0, 0, 1, 0, 0);
  if (ui > 0) { world(); phone(ui); statusBar(S(0.4, 1, ui)); screen(); }
  // Les pilules encore au-dessus du sachet, puis le sachet
  clear();
  if (t < 5) for (let i = 0; i < f.p.length; i += 16) {
    const b = inBag(f.p, i);
    if (b.y - b.r - b.h < f.f[1] + 4) pill(cam, b);
  }
  pouch(cam, f, 0);
  show();
  world();
  // Le jour, imprimé sur le film
  const print = (1 - S(0.02, 0.28, f.o)) * S(0.3, 1, ui);
  if (print > 0) {
    type(D.title, 46, 151, { size: 36, weight: 500, color: '#626262', alpha: print, track: -0.03 });
    const x = 46 + width(D.title, 36, 500, -0.03) + 11, badge = stateAt(t).badge, w = width(badge, 15, 500, 0) + 24;
    round(x, 123, w, 31, 15.5, '#e3e3e3', print); type(badge, x + 12, 144, { size: 15, weight: 500, color: '#5c5c5c', alpha: print, track: 0 });
  }
  screen();
  if (f.g) {
    world();
    const r = f.R * 1.08;
    for (let i = 0; i < f.g.length; i += 3) g.drawImage(BEADS[f.g[i] % 3], f.g[i + 1] - r, f.g[i + 2] - r, 2 * r, 2 * r);
    screen(); clear(); pouch(cam, f, 1); show(S(0.5, 1, f.o));
  }
  if (ui > 0) { world(); interface_(t, f, S(0.3, 1, ui)); screen(); }
  // Ce qui est écrit sur le sachet, au fil des gestes
  const X = (44 - cam.x) * cam.s + W / 2, Y = (352 - cam.y) * cam.s + H / 2, size = 126;
  const force = S(T.hold, T.pop, t);
  if (t > 6 && t < 13.2) {
    // Imprimé derrière les pilules : celles qui passent devant cachent les lettres.
    g = layer; g.clearRect(0, 0, W, H);
    phrase('Hold it.', 0, X, Y, size, t, 6.72, T.pop - 0.02, { squeeze: 0.10 * force });
    phrase('Taken.', 0, X, Y, size, t, T.land - 0.12, 9.25);
    phrase('Not now?', 2, X, Y, size, t, T.notNow - 0.05, T.later - 0.02);
    phrase('Later.', 2, X, Y, size, t, T.later + 0.16, T.inside - 0.1);
    phrase('What’s inside?', 3, X, Y, size * 0.83, t, T.inside + 0.1, T.tap + 0.02);
    dots(); clear();
    for (let i = 0; i < f.p.length; i += 16) if ((f.p[i + 1] - cam.y) * cam.s + H / 2 < Y + 190) pill(cam, inBag(f.p, i));
    g.globalCompositeOperation = 'destination-out'; show(); g.globalCompositeOperation = 'source-over';
    g = main; g.drawImage(layer.canvas, 0, 0);
  }
  // Les pilules hors du sachet
  if (f.s.length) {
    world();
    for (const s of f.s) {
      const glow = g.createRadialGradient(s.x, s.y + s.r * 0.34, 0, s.x, s.y + s.r * 0.34, s.r * 1.7), c = s.c.slice(0, 3).map(v => Math.round(v * 255)).join(',');
      glow.addColorStop(0, `rgba(${c},.20)`); glow.addColorStop(1, `rgba(${c},0)`); g.fillStyle = glow; g.beginPath(); g.arc(s.x, s.y + s.r * 0.34, s.r * 1.7, 0, 7); g.fill();
    }
    screen();
    // Celles qui rentrent par les côtés de l'écran s'arrêtent à son bord ; celles que l'on prend passent devant le boîtier.
    const taken = f.s.filter(s => !/^\d/.test(s.id)), back = f.s.filter(s => /^\d/.test(s.id));
    if (back.length) { clear(); for (const s of back) pill(cam, s); g.save(); world(); g.beginPath(); g.roundRect(0, 0, 402, 874, 55); g.clip(); screen(); show(); g.restore(); }
    clear(); for (const s of taken) pill(cam, s); show();
  }
  world();
  const [px, py] = G.pocket;
  menu(t, cam);
  finger(t, px, py, T.hold, T.pop + 0.05); finger(t, px, py, T.hold2, T.pop2 + 0.05);
  finger(t, G.side[0], G.side[1], T.menu - 0.06, T.menu + 0.06); finger(t, 210, 485 + 97, T.later - 0.1, T.later + 0.04);
  finger(t, px, py, T.tap - 0.06, T.tap + 0.05); finger(t, 201, G.actionY, T.take - 0.08, T.take + 0.04);
  screen();
  // Le titre de la vue d'ensemble
  phrase('Your day in one pouch.', 3, (W - width('Your day in one pouch', 88) - 26) / 2, 128, 88, t, T.day, 6.3, { step: 0.06 });
  dots();
}

// ——— La semaine : l'anneau du jour rejoint les six autres ———
const WEEK = { x: 129, step: 137, y: 760, size: 112, line: 10.5 }, DAYS = ['F', 'S', 'S', 'M', 'T', 'W', 'T'];
function week(t) {
  const k = E.inOut(seg(t, T.week, T.week + 0.55)), out = seg(t, T.again - 0.35, T.again);
  const cam = camera(T.week), last = D.texts[D.texts.length - 1].ring;
  const from = [(G.check[0] - cam.x) * cam.s + W / 2, (G.check[1] - cam.y) * cam.s + H / 2];
  for (let i = 0; i < 7; i++) {
    const today = i === 6, x = WEEK.x + i * WEEK.step, leave = E.in(clamp01(out * 1.5 - i * 0.07));
    if (today) {
      const s = lerp(64 * cam.s, WEEK.size, k) * (1 - leave);
      if (s > 14) ring(lerp(from[0], x, k), lerp(from[1], WEEK.y, k) - Math.sin(k * Math.PI) * 120, s, lerp(4.2 * cam.s, WEEK.line, k) * (1 - leave), last.map(r => ({ c: r.c, k: 1 })));
    } else {
      const inn = E.back(seg(t, T.week + 0.26 + i * 0.06, T.week + 0.6 + i * 0.06), 1.5) * (1 - leave);
      // Il y a trois jours, deux prises n'ont pas été cochées : c'est l'exemple de l'app.
      if (inn > 0.12) ring(x, WEEK.y, WEEK.size * inn, WEEK.line * inn, last.map((r, n) => ({ c: r.c, k: i === 2 && n > 3 ? 0 : E.out(seg(t, T.week + 0.4 + i * 0.06 + n * 0.045, T.week + 0.65 + i * 0.06 + n * 0.045)) })));
    }
    type(DAYS[i], x, WEEK.y + 124, { size: 40, weight: today ? 700 : 500, color: today ? INK : '#8b8b8b', align: 'center', alpha: seg(t, T.week + 0.3 + i * 0.05, T.week + 0.5 + i * 0.05) * (1 - clamp01(out * 2)), track: 0 });
  }
  phrase('Your week,.', 0, 88, 440, 128, t, T.week + 0.28, T.again - 0.35, { dot: false });
  phrase('ring by ring.', 3, 88, 580, 128, t, T.week + 0.4, T.again - 0.32);
  dots();
}

// ——— La réponse : « Did I » devient « I did », et le point rejoint le « i » du nom ———
function answer(t) {
  const size = HOOK.size, x0 = HOOK.x, up = E.out5(seg(t, T.again, T.again + 0.4));
  const k = seg(t, T.swap, T.swap + 0.42), e = E.inOut(k), away = E.in(seg(t, T.swap, T.swap + 0.3));
  const n = E.inOut(seg(t, T.name, T.name + 0.45));
  const wI = width('I ', size), wDid = width('Did ', size), wd = width('d', size);
  const base = lerp(HOOK.y[0], 700, e), rise = (1 - up) * 260;
  const loose = [size, 700, -0.008];                       // le nom respire un peu plus : son point est une pilule
  const total = width('Hélium', ...loose), nx = (W - total) / 2, iTo = nx + width('Hél', ...loose), iFrom = x0 + wI + wd;
  g.save(); if (t < T.swap) { g.beginPath(); g.rect(0, HOOK.y[0] - size, W, size * 1.28); g.clip(); }
  if (n < 1) {
    // « Did » saute par-dessus « I » ; la majuscule tombe en route.
    const dx = lerp(x0, x0 + wI, e), dy = base + rise - Math.sin(k * Math.PI) * 150, low = S(0.35, 0.65, k), gone = E.out(seg(t, T.name, T.name + 0.2));
    type('D', dx, dy + gone * 220, { size, alpha: (1 - low) * (1 - gone) }); type('d', dx, dy + gone * 220, { size, alpha: low * (1 - gone) });
    const cap = width('D', size) - wd, ix = dx + wd + cap * (1 - low);
    if (n <= 0) type('i', ix, dy, { size });
    type('d', ix + width('i', size), dy + gone * 220, { size, alpha: 1 - gone });
    type('I', lerp(x0 + wDid, x0, e), base + rise + Math.sin(k * Math.PI) * 40 + gone * 220, { size, alpha: 1 - gone });
  }
  g.restore();
  // La seconde ligne tombe ; seul son point reste.
  const qx = x0 + width('take it', size), y2 = HOOK.y[1];
  g.save(); if (t < T.swap) { g.beginPath(); g.rect(0, y2 - size, W, size * 1.3); g.clip(); }
  const rise2 = (1 - E.out5(seg(t, T.again + 0.08, T.again + 0.48))) * 260;
  if (away < 1) { type('take it', x0, y2 + rise2 + away * 240, { size, alpha: 1 - away }); hook(qx, y2 + rise2 + away * 240, size, 1 - away); }
  g.restore();
  const q = dotAt('?', qx, y2, size, 0), end = x0 + wI + width('did', size), p = { x: end + q.r * 1.18, y: 700 - q.r * 0.92 };
  // Le point du « i » de la police : son centre et son rayon.
  const it = { x: iTo + width('i', size) / 2 - 0.015 * size, y: 700 - size * 0.735, r: size * 0.088 };
  let dot;
  if (t < T.swap) { const d = seg(t, T.again + 0.2, T.again + 0.5); dot = { x: q.x, y: lerp(-80, q.y, d * d), r: q.r, a: 0.47 - (1 - d) * 2 }; }
  else if (t < T.name) dot = { x: lerp(q.x, p.x, e), y: lerp(q.y, p.y, e) - Math.sin(k * Math.PI) * 60, r: q.r, a: 0.47 + (p.x - q.x) / q.r * e };
  else { const j = seg(t, T.name, T.name + 0.45); dot = { x: lerp(p.x, it.x, E.inOut(j)), y: lerp(p.y, it.y, j) - Math.sin(j * Math.PI) * 210, r: lerp(q.r, it.r, j), a: 0.47 + (p.x - q.x) / q.r - j * 5 + (1 - j) * 0 }; }
  if (n > 0) {
    // Le « i » glisse à sa place ; les autres lettres sortent de lui.
    const ix = lerp(iFrom, iTo, n);
    type('ı', ix, 700, { size });
    if (n < 0.98) { const a = 1 - S(0.75, 0.98, n); disc(ix + width('i', size) / 2 - 0.015 * size, 700 - size * 0.7, size * 0.075, INK, a); }
    [['H', 'Hélium'.indexOf('H')], ['é', 1], ['l', 2], ['u', 4], ['m', 5]].forEach(([c, m]) => {
      const kk = E.out5(seg(t, T.name + 0.16 + Math.abs(m - 3) * 0.05, T.name + 0.55 + Math.abs(m - 3) * 0.05));
      const x = nx + width('Hélium'.slice(0, m), ...loose);
      g.save(); g.beginPath(); g.rect(0, 700 - size * 1.1, W, size * 1.16); g.clip(); type(c, x, 700 + (1 - kk) * size * 1.1, { size, alpha: clamp01(kk * 3) }); g.restore();
    });
  }
  if (dot.y > -70) marks.push(spot(0, dot.x, dot.y, dot.r, dot.a));
  dots();
  // Les cinq autres pilules du jour, au complet avec celle du « i ».
  [2, 1, 3, 4, 5].forEach((i, n) => {
    const s0 = T.sign + 0.35 + n * 0.125, d = seg(t, s0 - 0.3, s0), b = seg(t, s0, s0 + 0.3);
    if (d > 0) marks.push(spot(i, W / 2 + (n - 2) * 158, lerp(-80, 1000, d * d) - Math.sin(b * Math.PI) * 34 * (1 - b), PILLS[i].r * 1.12, PILLS[i].a - (1 - d) * 2.2 - (1 - b) * 0.25));
  });
  dots();
  const a = E.out(seg(t, T.sign, T.sign + 0.4)), b = E.out(seg(t, T.sign + 0.4, T.sign + 0.8));
  type('One pouch a day.', W / 2, 828 + (1 - a) * 30, { size: 76, weight: 600, align: 'center', alpha: a });
  type('Pill & supplement tracker for iPhone', W / 2, 1186 + (1 - b) * 20, { size: 46, weight: 500, color: '#3c3c3c', align: 'center', alpha: b, track: -0.015 });
  type('Pay once. No account. No subscription.', W / 2, 1250 + (1 - b) * 20, { size: 38, weight: 500, color: '#7a7a7a', align: 'center', alpha: b, track: -0.01 });
}

export function draw(index) {
  const t = index / FPS;
  g.setTransform(1, 0, 0, 1, 0, 0); g.globalAlpha = 1; g.filter = 'none'; marks = [];
  if (t < T.drop) { g.fillStyle = PAPER; g.fillRect(0, 0, W, H); questions(t, 0); dots(); return; }
  if (t < T.week) { day(t); return; }
  g.fillStyle = PAPER; g.fillRect(0, 0, W, H);
  if (t < T.week + 0.5) day(t);                            // la caméra remonte : le téléphone sort par le bas
  if (t < T.again) week(t); else answer(t);
}
