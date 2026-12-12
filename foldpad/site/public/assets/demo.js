// Foldpad : la démonstration du site.
//
// Un iPhone Duo plié en équerre, dessiné par le code (aucun modèle acheté n'est publié ici). Sur la moitié relevée,
// une page web d'exemple et le curseur ; sur la moitié à plat, le pavé tactile de Foldpad : sa barre, sa grille de
// points qui s'allume sous les doigts, l'étiquette du geste reconnu.
// La page fait ce que fait l'extension, en plus simple :
//   - à la souris : survoler la moitié à plat, c'est y glisser un doigt ; un clic est un tap, la molette fait
//     défiler, le clic droit est un tap à deux doigts ;
//   - au doigt : les touchers posés sur la moitié à plat sont ceux du pavé (un doigt, deux doigts, pincer) ;
//   - sans geste depuis un moment, la démonstration joue les gestes toute seule.
// Tout est en mètres pour le téléphone (la charnière suit l'axe X, la moitié à plat va de z = 0, le pli, à
// z = DEPTH, vers le spectateur) et en points pour les deux moitiés d'écran (W × H chacune).
import * as THREE from './three.module.js';

const WIDTH = 0.1108, DEPTH = 0.07875;
const FOLD = 95, LIFT = (180 - FOLD) * Math.PI / 180;
const RISE = 0.87, DISTANCE = 0.42;
const SIN = Math.sin(LIFT), COS = Math.cos(LIFT);
const onWall = (u, v) => new THREE.Vector3(u, v * SIN, -v * COS);

// Une moitié d'écran, en points, et la barre du pavé. `S` : pixels dessinés par point.
// W × H est la taille de la démonstration en train de dessiner ou d'agir : 670 × 476 pour le Duo, une autre pour un
// iPhone ou un iPad (options.size). Chaque démonstration la remet (use()) avant de dessiner ou de répondre à un geste.
let W = 670, H = 476;
const BAR = 52, S = 2;
// Comme dans l'extension (CONFIG, foldpad.js).
const DOT = { gap: 15, radius: 0.85, alpha: 0.5, sigma: 50, rise: 30, fall: 4.6, lens: 7, stiffness: 380, damping: 21, waveSpeed: 0.46, waveLife: 760, waveBand: 30, reach: 150 };
const SPEEDS = [1, 1.5, 2, 3], SPEED_LABELS = ['1×', '1.5×', '2×', '3×'];

const SERIF = '"Instrument Serif", Georgia, "Times New Roman", serif';
const SANS = '"Instrument Sans", "Helvetica Neue", Helvetica, Arial, sans-serif';
const MONO = '"JetBrains Mono", ui-monospace, Menlo, Consolas, monospace';
const UI = '-apple-system, BlinkMacSystemFont, "SF Pro Text", "Instrument Sans", system-ui, sans-serif';
const PAPER = '#F3F0E8', INK = '#15140F', GREY = '#7A776E', RULE = '#D8D4C8', BLUE = '#2B4AD0';

const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const ease = k => k < 0.5 ? 2 * k * k : 1 - Math.pow(-2 * k + 2, 2) / 2;

function canvasTexture(w, h, draw) {
  const c = document.createElement('canvas'); c.width = w; c.height = h;
  draw(c.getContext('2d'), w, h);
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace;
  return t;
}
function rounded(g, x, y, w, h, r) {
  g.beginPath(); g.moveTo(x + r, y); g.arcTo(x + w, y, x + w, y + h, r); g.arcTo(x + w, y + h, x, y + h, r);
  g.arcTo(x, y + h, x, y, r); g.arcTo(x, y, x + w, y, r); g.closePath();
}

// ------------------------------------------------------------------ la page d'exemple (moitié relevée)
/** Met la page en place une fois : chaque morceau de texte, chaque lien, chaque mot que l'on peut sélectionner. */
function layoutPage(text) {
  const m = document.createElement('canvas').getContext('2d');
  const runs = [], links = {}, words = [], rules = [];
  const put = (font, s, x, y, role = 'ink', link = null) => { m.font = font; const w = m.measureText(s).width; runs.push({ font, s, x, y, role, link, w }); return w; };
  const area = (id, x, y, w, h, path) => { (links[id] || (links[id] = { rects: [], path })).rects.push({ x, y, w, h }); };

  // L'en-tête : le nom du site, trois rubriques.
  put(`400 25px ${SERIF}`, text.brand, 28, 37);
  let right = W - 28;
  [...text.nav].reverse().forEach((s, i) => {
    const id = 'nav' + (text.nav.length - 1 - i), font = `500 13px ${SANS}`;
    m.font = font; const w = m.measureText(s).width;
    put(font, s, right - w, 34, 'link', id); area(id, right - w - 7, 14, w + 14, 32, '/' + s.toLowerCase());
    right -= w + 24;
  });
  rules.push(54);
  // Sur un écran étroit (iPhone), la page passe sur une colonne : titre plus petit, carte sous le texte.
  const narrow = W < 560;
  put(`400 10.5px ${MONO}`, text.kicker.toUpperCase(), 28, 86, 'dim');
  text.title.forEach((s, i) => narrow ? put(`400 34px ${SERIF}`, s, 27, 124 + i * 36) : put(`400 41px ${SERIF}`, s, 27, 131 + i * 43));

  // Le texte : mot par mot, pour que le double-clic en sélectionne un. Dans une langue qui s'écrit sans espaces
  // (`segment` : japonais, chinois), les mots sont ceux que trouve le navigateur, la ponctuation collée au mot d'avant.
  const cut = text.segment && typeof Intl !== 'undefined' && Intl.Segmenter ? new Intl.Segmenter(text.segment, { granularity: 'word' }) : null;
  const pieces = body => {
    if (!cut) return body.split(/\s+/).filter(Boolean);
    const out = [];
    for (const s of cut.segment(body)) { if (s.isWordLike || !out.length) out.push(s.segment); else out[out.length - 1] += s.segment; }
    return out.map(s => s.trim()).filter(Boolean);
  };
  const paragraph = (parts, x, y, wide, lead, size) => {
    const font = `400 ${size}px ${SANS}`; m.font = font;
    const gap = cut ? 0 : m.measureText(' ').width;
    let cx = x, cy = y;
    parts.forEach(part => {
      const link = typeof part === 'string' ? null : part.link, body = typeof part === 'string' ? part : part.s;
      pieces(body).forEach(word => {
        const glued = /^[,.;:!?)»]/.test(word) && cx > x;   // la ponctuation reste collée au lien qui la précède
        const w = m.measureText(word).width;
        if (!glued && cx + w > x + wide) { cx = x; cy += lead; }
        const at = glued ? cx - gap : cx;
        runs.push({ font, s: word, x: at, y: cy, role: link ? 'link' : 'ink', link, w, word: words.length });
        words.push({ x: at, y: cy - size, w, h: size + 6, s: word });
        if (link) area(link, at - 2, cy - size - 2, w + 4, size + 10, '/' + body.toLowerCase().replace(/\s+/g, '-'));
        cx = at + w + gap;
      });
    });
    return cy;
  };
  const end = narrow ? paragraph(text.para, 28, 196, W - 56, 23, 15) : paragraph(text.para, 28, 212, 400, 24, 15.5);

  // Le bouton et le lien de partage.
  m.font = `500 13px ${SANS}`;
  const top = end + 24, wide = Math.max(m.measureText(text.save).width, m.measureText(text.saved).width) + 44;
  const button = { x: 28, y: top, w: wide, h: 38 };
  area('save', button.x, button.y, button.w, button.h, null);
  const sw = put(`500 13px ${SANS}`, text.share, button.x + wide + 22, top + 24, 'link', 'share');
  area('share', button.x + wide + 15, top + 4, sw + 14, 30, '/' + text.share.toLowerCase());

  // La carte, à droite du texte (sous le bouton, sur un écran étroit).
  const figure = narrow ? { x: 28, y: top + 64, w: W - 56, h: 150 } : { x: 462, y: 78, w: 180, h: 186 };
  put(`400 10px ${MONO}`, text.caption.toUpperCase(), figure.x, figure.y + figure.h + 17, 'dim');

  // Plus bas, sous le pli de la page : d'autres articles.
  const below = narrow ? figure.y + figure.h + 52 : 398;
  rules.push(below);
  put(`400 10.5px ${MONO}`, text.more.toUpperCase(), 28, below + 27, 'dim');
  const rows = text.rows.map((s, i) => {
    const y = below + 44 + i * 58;
    put(`400 10.5px ${MONO}`, String(i + 1).padStart(2, '0'), 28, y + 36, 'dim');
    put(`400 ${narrow ? 22 : 25}px ${SERIF}`, s, 74, y + 39, 'row', 'row' + i);
    area('row' + i, 28, y, W - 56, 58, '/' + (i + 1));
    rules.push(y + 58);
    return { y };
  });
  const after = paragraph(text.para2, 28, rows[rows.length - 1].y + 58 + 44, Math.min(470, W - 56), 24, 15.5);
  rules.push(after + 40);
  put(`400 10.5px ${MONO}`, text.foot.toUpperCase(), 28, after + 66, 'dim');
  const pick = Math.max(0, words.findIndex(w => w.s.replace(/[,.;:、。，]/g, '') === text.pick));
  return { runs, links, words, rules, button, figure, height: after + 92, pick };
}

/** La carte : des courbes de niveau et un chemin, au trait. */
function drawMap(g, f) {
  g.save(); g.beginPath(); g.rect(f.x, f.y, f.w, f.h); g.clip();
  g.fillStyle = '#E9E5DA'; g.fillRect(f.x, f.y, f.w, f.h);
  g.strokeStyle = 'rgba(21,20,15,.3)'; g.lineWidth = 0.8;
  for (const [cx, cy, rx, ry, turn, count] of [[0.34, 0.36, 0.3, 0.2, 0.5, 5], [0.76, 0.72, 0.34, 0.24, -0.4, 6], [0.9, 0.1, 0.3, 0.22, 0.2, 3]]) {
    for (let i = 1; i <= count; i++) {
      const k = i / count; g.beginPath();
      for (let a = 0; a <= 64; a++) {
        const t = a / 64 * Math.PI * 2, wob = 1 + 0.09 * Math.sin(3 * t + i) + 0.05 * Math.sin(5 * t - i * 2);
        const x = Math.cos(t) * rx * k * wob, y = Math.sin(t) * ry * k * wob;
        const px = f.x + (cx + x * Math.cos(turn) - y * Math.sin(turn)) * f.w, py = f.y + (cy + x * Math.sin(turn) + y * Math.cos(turn)) * f.h;
        a ? g.lineTo(px, py) : g.moveTo(px, py);
      }
      g.stroke();
    }
  }
  g.strokeStyle = BLUE; g.lineWidth = 1.6; g.setLineDash([5, 4]); g.beginPath();
  g.moveTo(f.x + 0.08 * f.w, f.y + 0.92 * f.h);
  g.bezierCurveTo(f.x + 0.3 * f.w, f.y + 0.8 * f.h, f.x + 0.2 * f.w, f.y + 0.58 * f.h, f.x + 0.44 * f.w, f.y + 0.54 * f.h);
  g.bezierCurveTo(f.x + 0.66 * f.w, f.y + 0.5 * f.h, f.x + 0.5 * f.w, f.y + 0.3 * f.h, f.x + 0.86 * f.w, f.y + 0.2 * f.h);
  g.stroke(); g.setLineDash([]);
  g.fillStyle = BLUE; g.beginPath(); g.arc(f.x + 0.86 * f.w, f.y + 0.2 * f.h, 3.2, 0, Math.PI * 2); g.fill();
  g.fillStyle = INK; g.beginPath(); g.arc(f.x + 0.08 * f.w, f.y + 0.92 * f.h, 2.4, 0, Math.PI * 2); g.fill();
  g.restore();
  g.strokeStyle = RULE; g.lineWidth = 1; g.strokeRect(f.x + 0.5, f.y + 0.5, f.w - 1, f.h - 1);
}

const ARROW = 'M1 1 L1 17 L5.5 12.8 L8.6 20 L11.4 18.8 L8.4 11.8 L14.5 11.8 Z';

function drawPage(g, page, st, fx, now, text) {
  g.setTransform(S, 0, 0, S, 0, 0);
  g.fillStyle = PAPER; g.fillRect(0, 0, W, H);
  g.save();
  g.translate(W / 2, 0); g.scale(st.zoom, st.zoom); g.translate(-W / 2, -st.scroll);
  g.textBaseline = 'alphabetic';
  g.strokeStyle = RULE; g.lineWidth = 1;
  for (const y of page.rules) { g.beginPath(); g.moveTo(28, y + 0.5); g.lineTo(W - 28, y + 0.5); g.stroke(); }
  drawMap(g, page.figure);
  // La ligne survolée, dans la liste d'articles.
  if (st.hover && st.hover.startsWith('row')) { const r = page.links[st.hover].rects[0]; g.fillStyle = 'rgba(43,74,208,.06)'; g.fillRect(r.x, r.y + 1, r.w, r.h - 1); }
  // Le mot sélectionné.
  if (st.selected >= 0) { const w = page.words[st.selected]; g.fillStyle = 'rgba(43,74,208,.24)'; g.fillRect(w.x - 2, w.y - 2, w.w + 4, w.h); }
  for (const r of page.runs) {
    const hot = r.link && (st.hover === r.link || st.flash === r.link);
    g.font = r.font;
    g.fillStyle = hot ? BLUE : r.role === 'dim' ? GREY : INK;
    g.fillText(r.s, r.x, r.y);
    if (r.role === 'link') { g.fillRect(r.x, r.y + 3, r.w, hot ? 1.6 : 0.8); }
  }
  // Le bouton : au trait, plein au survol, bleu une fois l'article enregistré.
  const b = page.button, over = st.hover === 'save';
  g.fillStyle = st.saved ? BLUE : over ? INK : PAPER; g.fillRect(b.x, b.y, b.w, b.h);
  g.strokeStyle = st.saved ? BLUE : INK; g.lineWidth = 1; g.strokeRect(b.x + 0.5, b.y + 0.5, b.w - 1, b.h - 1);
  g.font = `500 13px ${SANS}`; g.textAlign = 'center';
  g.fillStyle = st.saved || over ? PAPER : INK;
  g.fillText(st.saved ? text.saved : text.save, b.x + b.w / 2, b.y + 24); g.textAlign = 'left';
  g.restore();

  // La barre de défilement, le temps du geste.
  const shown = 1 - clamp((now - st.scrolled - 500) / 300, 0, 1), most = page.height - H / st.zoom;
  if (shown > 0 && most > 0) {
    const tall = Math.max(40, H * (H / st.zoom) / page.height), y = 6 + (H - 12 - tall) * clamp(st.scroll / most, 0, 1);
    g.fillStyle = `rgba(21,20,15,${0.34 * shown})`; rounded(g, W - 8, y, 3.5, tall, 1.75); g.fill();
  }
  // L'onde du clic, sous le curseur.
  for (const r of fx.clicks) {
    const k = (now - r.t) / 420; if (k < 0 || k >= 1) continue;
    g.strokeStyle = `rgba(10,132,255,${0.7 * (1 - k)})`; g.lineWidth = 2;
    g.beginPath(); g.arc(r.x, r.y, 5 + 20 * k, 0, Math.PI * 2); g.stroke();
    if (r.twice) { g.beginPath(); g.arc(r.x, r.y, 5 + 11 * k, 0, Math.PI * 2); g.stroke(); }
  }
  // Le curseur de Foldpad : la flèche bleue de l'extension.
  if (st.bare) return;
  g.save(); g.translate(st.cx - 1.15, st.cy - 1.15); g.scale(1.15, 1.15);
  const arrow = new Path2D(ARROW);
  g.shadowColor = 'rgba(0,0,0,.28)'; g.shadowBlur = 5 * S; g.shadowOffsetY = 1.5 * S;
  g.fillStyle = '#0a84ff'; g.fill(arrow);
  g.shadowColor = 'transparent'; g.lineJoin = 'round'; g.lineWidth = 1.5; g.strokeStyle = '#fff'; g.stroke(arrow); g.fill(arrow);
  g.restore();
}

// ------------------------------------------------------------------ le pavé (moitié à plat)
/** La feuille de points du pavé, comme dans l'extension (FX, foldpad.js) : chaque point a une lumière qui monte vite
 *  et s'éteint lentement, et tient à un petit ressort ; un toucher enfonce la feuille, un clic y lance une onde, deux
 *  doigts la font glisser (défilement) ou l'étirent (pincement). */
function makeSheet() {
  const top = BAR + 4, cols = Math.ceil(W / DOT.gap) + 2, rows = Math.ceil((H - top) / DOT.gap) + 2, n = cols * rows;
  const x = new Float32Array(n), y = new Float32Array(n), e = new Float32Array(n), ox = new Float32Array(n), oy = new Float32Array(n), vx = new Float32Array(n), vy = new Float32Array(n);
  for (let r = 0, i = 0; r < rows; r++) for (let c = 0; c < cols; c++, i++) { x[i] = (W - (cols - 2) * DOT.gap) / 2 - DOT.gap / 2 + c * DOT.gap; y[i] = top - DOT.gap / 2 + r * DOT.gap; }
  const glow = document.createElement('canvas'); glow.width = glow.height = 64;
  { const k = glow.getContext('2d'), g = k.createRadialGradient(32, 32, 0, 32, 32, 32);
    g.addColorStop(0, 'rgba(255,255,255,.9)'); g.addColorStop(0.25, 'rgba(255,255,255,.42)'); g.addColorStop(0.6, 'rgba(255,255,255,.1)'); g.addColorStop(1, 'rgba(255,255,255,0)');
    k.fillStyle = g; k.fillRect(0, 0, 64, 64); }
  const held = [], gone = [], waves = [], drift = { x: 0, y: 0 }, grab = { s: 1, to: 1, x: W / 2, y: H / 2 };
  return {
    /** Les doigts posés à cet instant. */
    set(points) {
      points.forEach((p, i) => {
        if (held[i]) { held[i].x = p.x; held[i].y = p.y; }
        else { held[i] = { x: p.x, y: p.y, sx: p.x, sy: p.y, vx: 0, vy: 0, on: true, power: 0, press: 0, pressV: 9 }; this.wave(p.x, p.y, 0.32); }
      });
      while (held.length > points.length) { const f = held.pop(); f.on = false; f.pressV += 5; gone.push(f); }
      if (points.length < 2) grab.to = 1;
    },
    wave(px, py, strength) { waves.push({ x: px, y: py, t: performance.now(), strength }); if (waves.length > 12) waves.shift(); },
    slide(dx, dy) { drift.x += dx; drift.y += dy; },
    stretch(scale, px, py) { grab.to = clamp(scale, 0.6, 1.6); grab.x = px; grab.y = py; },
    /** Une image : fait bouger la feuille, la dessine, et dit si quelque chose bouge encore. */
    draw(g, now, dt) {
      let moving = false;
      const fingers = [];
      for (const f of [...held, ...gone]) {
        const k = 1 - Math.exp(-dt * 42), px = f.sx, py = f.sy;
        f.sx += (f.x - f.sx) * k; f.sy += (f.y - f.sy) * k;
        if (dt > 0) { f.vx += ((f.sx - px) / dt - f.vx) * 0.3; f.vy += ((f.sy - py) / dt - f.vy) * 0.3; }
        f.power += ((f.on ? 1 : 0) - f.power) * (1 - Math.exp(-dt * (f.on ? 20 : 7.5)));
        f.pressV += ((f.on ? 1 : 0) - f.press) * 300 * dt - f.pressV * 15 * dt; f.press += f.pressV * dt;
        if (!f.on && f.power < 0.012) { gone.splice(gone.indexOf(f), 1); continue; }
        fingers.push(f); moving = true;
      }
      const pair = held.length === 2 ? held : null, live = [];
      for (let i = waves.length - 1; i >= 0; i--) {
        const v = waves[i], age = Math.max(0, now - v.t), life = 1 - age / DOT.waveLife;
        if (life <= 0) { waves.splice(i, 1); continue; }
        live.push({ x: v.x, y: v.y, r: age * DOT.waveSpeed + 6, gain: v.strength * life * life }); moving = true;
      }
      grab.s += (grab.to - grab.s) * (1 - Math.exp(-dt * 18));
      const grabbed = Math.abs(grab.s - 1) > 0.002; if (grabbed) moving = true;
      const mod = v => ((v % DOT.gap) + DOT.gap) % DOT.gap, driftX = mod(drift.x + DOT.gap / 2) - DOT.gap / 2, driftY = mod(drift.y + DOT.gap / 2) - DOT.gap / 2;

      g.save(); g.beginPath(); g.rect(0, top, W, H - top); g.clip();
      // Sous chaque doigt, la feuille s'enfonce un peu : une ombre douce, et une flaque de lumière au milieu.
      for (const f of fingers) {
        const speed = Math.hypot(f.vx, f.vy), long = 1 + Math.min(0.55, speed / 2200);
        g.save(); g.translate(f.sx, f.sy); g.rotate(Math.atan2(f.vy, f.vx)); g.scale(long, 1 / Math.sqrt(long));
        const shade = g.createRadialGradient(0, 0, 0, 0, 0, 150);
        shade.addColorStop(0, `rgba(16,18,30,${0.1 * f.power})`); shade.addColorStop(0.42, `rgba(16,18,30,${0.15 * f.power})`); shade.addColorStop(1, 'rgba(16,18,30,0)');
        g.fillStyle = shade; g.beginPath(); g.arc(0, 0, 150, 0, Math.PI * 2); g.fill();
        g.globalCompositeOperation = 'lighter';
        const pool = g.createRadialGradient(-10 * (long - 1), 0, 0, 0, 0, 78);
        pool.addColorStop(0, `rgba(255,255,255,${0.3 * f.power})`); pool.addColorStop(0.4, `rgba(255,255,255,${0.12 * f.power})`); pool.addColorStop(1, 'rgba(255,255,255,0)');
        g.fillStyle = pool; g.beginPath(); g.arc(0, 0, 78, 0, Math.PI * 2); g.fill();
        g.globalCompositeOperation = 'source-over'; g.restore();
      }
      g.globalCompositeOperation = 'lighter';
      if (pair) { g.strokeStyle = `rgba(255,255,255,${0.045 * Math.min(pair[0].power, pair[1].power)})`; g.lineWidth = 54; g.lineCap = 'round'; g.beginPath(); g.moveTo(pair[0].sx, pair[0].sy); g.lineTo(pair[1].sx, pair[1].sy); g.stroke(); }
      for (const v of live) {
        g.strokeStyle = `rgba(255,255,255,${0.2 * v.gain})`; g.lineWidth = 1.5; g.beginPath(); g.arc(v.x, v.y, v.r, 0, Math.PI * 2); g.stroke();
        g.strokeStyle = `rgba(255,255,255,${0.05 * v.gain})`; g.lineWidth = 9; g.stroke();
      }
      g.globalCompositeOperation = 'source-over';

      const twoSigma = 2 * DOT.sigma * DOT.sigma, far = 9 * DOT.sigma * DOT.sigma, twoGrab = 2 * DOT.reach * DOT.reach;
      const up = 1 - Math.exp(-dt * DOT.rise), down = 1 - Math.exp(-dt * DOT.fall), lit = [];
      g.fillStyle = `rgba(255,255,255,${DOT.alpha})`; g.beginPath();
      for (let i = 0; i < n; i++) {
        const X = x[i] + driftX, Y = y[i] + driftY;
        let te = 0, tx = 0, ty = 0;
        for (const f of fingers) {
          const dx = X - f.sx, dy = Y - f.sy, d2 = dx * dx + dy * dy;
          if (d2 > far) continue;
          const k = Math.exp(-d2 / twoSigma) * f.power;
          if (k > te) te = k;
          if (d2 > 0.01) { const d = Math.sqrt(d2), push = DOT.lens * k * (1 - k * 0.5); tx += dx / d * push; ty += dy / d * push; }
        }
        if (pair) {
          const ax = pair[0].sx, ay = pair[0].sy, bx = pair[1].sx - ax, by = pair[1].sy - ay, len2 = bx * bx + by * by;
          if (len2 > 1 && len2 < 300 * 300) {
            const t = clamp(((X - ax) * bx + (Y - ay) * by) / len2, 0, 1), qx = X - ax - bx * t, qy = Y - ay - by * t;
            const k = 0.42 * Math.exp(-(qx * qx + qy * qy) / (2 * 26 * 26)) * Math.min(pair[0].power, pair[1].power);
            if (k > te) te = k;
          }
        }
        for (const v of live) {
          const dx = X - v.x, dy = Y - v.y, d = Math.sqrt(dx * dx + dy * dy), off = Math.abs(d - v.r);
          if (off > DOT.waveBand) continue;
          const amp = (0.5 + 0.5 * Math.cos(Math.PI * off / DOT.waveBand)) * v.gain;
          te += 0.85 * amp; if (d > 0.01) { tx += dx / d * 6.5 * amp; ty += dy / d * 6.5 * amp; }
        }
        if (grabbed) { const dx = X - grab.x, dy = Y - grab.y, fall = Math.exp(-(dx * dx + dy * dy) / twoGrab); tx += dx * (grab.s - 1) * fall; ty += dy * (grab.s - 1) * fall; }
        if (te > 1) te = 1;
        let en = e[i]; en += (te - en) * (te > en ? up : down); if (en < 0.004 && te === 0) en = 0; e[i] = en;
        let px = ox[i], py = oy[i];
        if (tx !== 0 || ty !== 0 || px !== 0 || py !== 0 || vx[i] !== 0 || vy[i] !== 0) {
          vx[i] += ((tx - px) * DOT.stiffness - vx[i] * DOT.damping) * dt; vy[i] += ((ty - py) * DOT.stiffness - vy[i] * DOT.damping) * dt;
          px += vx[i] * dt; py += vy[i] * dt;
          if (tx === 0 && ty === 0 && Math.abs(px) + Math.abs(py) < 0.03 && Math.abs(vx[i]) + Math.abs(vy[i]) < 0.6) px = py = vx[i] = vy[i] = 0;
          ox[i] = px; oy[i] = py;
        }
        if (en > 0 || px !== 0 || py !== 0) moving = true;
        const dx = X + px, dy = Y + py;
        if (en < 0.02) { g.moveTo(dx + DOT.radius, dy); g.arc(dx, dy, DOT.radius, 0, 6.2832); } else lit.push(dx, dy, en);
      }
      g.fill();
      g.globalCompositeOperation = 'lighter';
      for (let i = 0; i < lit.length; i += 3) {
        const en = lit[i + 2]; if (en < 0.16) continue;
        const size = 7 + 17 * en; g.globalAlpha = Math.min(1, 0.62 * en * en + 0.1 * en); g.drawImage(glow, lit[i] - size / 2, lit[i + 1] - size / 2, size, size);
      }
      g.globalAlpha = 1; g.globalCompositeOperation = 'source-over';
      for (let i = 0; i < lit.length; i += 3) {
        // Blanc au cœur de la lumière, bleu glacé sur son bord.
        const en = lit[i + 2], cold = 4 * en * (1 - en) * 0.55;
        g.fillStyle = `rgba(${Math.round(255 - 80 * cold)},${Math.round(255 - 34 * cold)},255,${Math.min(1, DOT.alpha + (1 - DOT.alpha) * Math.min(1, en * 1.5))})`;
        g.beginPath(); g.arc(lit[i], lit[i + 1], DOT.radius + 1.55 * Math.pow(en, 0.8), 0, 6.2832); g.fill();
      }
      // Autour de chaque doigt, un cercle fin : il sort au contact, s'élargit et s'efface quand le doigt se lève.
      for (const f of fingers) {
        const r = 21 + 9 * f.press + (f.on ? 0 : 16 * (1 - f.power)); if (r < 4) continue;
        g.strokeStyle = `rgba(255,255,255,${0.5 * f.power})`; g.lineWidth = 1.25; g.beginPath(); g.arc(f.sx, f.sy, r, 0, Math.PI * 2); g.stroke();
      }
      g.restore();
      return moving;
    },
  };
}

function drawPad(g, st, fx, now, text, sheet, dt) {
  g.setTransform(S, 0, 0, S, 0, 0);
  g.fillStyle = PAPER; g.fillRect(0, 0, W, H);
  // Le panneau dépoli de l'extension : gris, coins du haut arrondis, plus sombre vers les bords.
  rounded(g, 0, 0, W, H + 40, 26); g.save(); g.clip();
  const body = g.createLinearGradient(0, 0, 0, H); body.addColorStop(0, '#C5C5CC'); body.addColorStop(1, '#A3A3AB');
  g.fillStyle = body; g.fillRect(0, 0, W, H);
  const dark = g.createRadialGradient(W / 2, H * 0.52, H * 0.3, W / 2, H * 0.52, W * 0.72);
  dark.addColorStop(0, 'rgba(0,0,0,0)'); dark.addColorStop(1, 'rgba(0,0,0,.2)');
  g.fillStyle = dark; g.fillRect(0, 0, W, H);
  const moving = sheet.draw(g, now, dt);
  // Les doigts, montrés par un disque clair (options.touches) : il grandit et s'efface quand le doigt se lève.
  if (fx.marks) for (const m of fx.marks) {
    if (m.a <= 0) continue;
    const r = m.on ? 13 + 5 * m.a : 18 + 9 * (1 - m.a);
    g.beginPath(); g.arc(m.x, m.y, r, 0, Math.PI * 2);
    g.fillStyle = `rgba(255,255,255,${0.3 * m.a})`; g.fill();
    g.strokeStyle = `rgba(255,255,255,${0.85 * m.a})`; g.lineWidth = 1.5; g.stroke();
  }

  // La barre : précédent / suivant, l'adresse, le clavier et la vitesse, fermer.
  const pill = (x, w) => { rounded(g, x, 8, w, 36, 18); g.fillStyle = 'rgba(255,255,255,.3)'; g.fill(); g.strokeStyle = 'rgba(255,255,255,.42)'; g.lineWidth = 1; g.stroke(); };
  const icon = (d, x, y, wide = 2.1) => { g.save(); g.translate(x - 9, y - 9); g.strokeStyle = '#1c1c1e'; g.lineWidth = wide; g.lineCap = 'round'; g.lineJoin = 'round'; g.stroke(new Path2D(d)); g.restore(); };
  pill(14, 96); icon('M11 16L6 9L11 2', 40, 26); icon('M7 16L12 9L7 2', 84, 26);
  // Sur un pavé étroit (iPhone), pas de bouton clavier et vitesse : l'adresse va jusqu'au bouton Fermer.
  const narrow = W < 560, urlWide = W - 122 - (narrow ? 92 : 252); pill(122, urlWide);
  g.fillStyle = '#1c1c1e'; g.font = `500 14px ${UI}`; g.textBaseline = 'middle';
  g.save(); g.beginPath(); g.rect(122, 8, urlWide - 44, 36); g.clip(); g.fillText(text.url + st.path, 140, 26.5); g.restore();
  g.save(); g.translate(122 + urlWide - 34, 18); g.strokeStyle = '#1c1c1e'; g.lineWidth = 2; g.lineCap = 'round'; g.lineJoin = 'round';
  g.stroke(new Path2D('M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8')); g.stroke(new Path2D('M3 3v5h5')); g.restore();
  if (!narrow) {
  pill(W - 240, 150);
  g.save(); g.translate(W - 222, 17); g.strokeStyle = '#1c1c1e'; g.lineWidth = 1.8; g.lineCap = 'round'; g.lineJoin = 'round';
  rounded(g, 1, 4, 16, 12, 2); g.stroke(); g.stroke(new Path2D('M3 10h12M3 14h12M7 6h4')); g.restore();
  g.fillStyle = '#1c1c1e'; g.font = `500 15px ${UI}`; g.textAlign = 'center';
  g.fillText(SPEED_LABELS[SPEEDS.indexOf(st.speed)] || st.speed + '×', W - 134, 26.5); g.textAlign = 'left';
  }
  pill(W - 78, 64); icon('M4 4L14 14M14 4L4 14', W - 46, 26);

  // L'étiquette du geste reconnu.
  if (fx.hint) {
    const age = now - fx.hint.t, a = clamp(age / 140, 0, 1) * (1 - clamp((age - 760) / 220, 0, 1));
    if (a > 0) {
      g.font = `500 13px ${UI}`; const wide = g.measureText(fx.hint.s).width + 32, y = BAR + 12 - 8 * (1 - clamp(age / 140, 0, 1));
      g.globalAlpha = a; rounded(g, W / 2 - wide / 2, y, wide, 29, 14.5); g.fillStyle = 'rgba(28,28,30,.86)'; g.fill();
      g.fillStyle = '#fff'; g.textAlign = 'center'; g.fillText(fx.hint.s, W / 2, y + 15); g.textAlign = 'left'; g.globalAlpha = 1;
    }
  }
  g.textBaseline = 'alphabetic';
  g.restore();
  return moving;
}

// ------------------------------------------------------------------ le téléphone
function roundedHalf(width, depth, radius) {
  // Du pli (y = 0) au bord opposé (y = depth) : les coins ne sont arrondis que du côté opposé au pli.
  const s = new THREE.Shape(), x = width / 2;
  s.moveTo(-x, 0); s.lineTo(x, 0); s.lineTo(x, depth - radius); s.quadraticCurveTo(x, depth, x - radius, depth);
  s.lineTo(-x + radius, depth); s.quadraticCurveTo(-x, depth, -x, depth - radius); s.lineTo(-x, 0);
  return s;
}

function buildPhone(wallMaterial, floorMaterial) {
  const EDGE = 0.0021, THICK = 0.0052, CORNER = 0.0105;
  const phone = new THREE.Group();
  const frame = new THREE.MeshStandardMaterial({ color: 0xc9c6bf, metalness: 0.88, roughness: 0.3, envMapIntensity: 1.5 });
  const glass = new THREE.MeshStandardMaterial({ color: 0x06070a, metalness: 0.3, roughness: 0.16 });
  const sheen = new THREE.MeshStandardMaterial({ color: 0xffffff, transparent: true, opacity: 0.04, roughness: 0.04, metalness: 0, depthWrite: false });
  function half(material, fromFold) {
    const g = new THREE.Group();   // dans ce repère : x le long du pli, y en s'éloignant du pli, z vers celui qui regarde
    const slab = new THREE.ExtrudeGeometry(roundedHalf(WIDTH + 2 * EDGE, DEPTH + EDGE, CORNER), { depth: THICK - 0.0012, bevelEnabled: true, bevelThickness: 0.0006, bevelSize: 0.0006, bevelSegments: 3, curveSegments: 16 });
    const body = new THREE.Mesh(slab, [glass, frame]); body.position.z = -THICK + 0.0006; g.add(body);
    const face = new THREE.ShapeGeometry(roundedHalf(WIDTH, DEPTH, CORNER - EDGE), 16);
    // L'image de la moitié d'écran : sa largeur sur la largeur, son haut au pli (moitié à plat) ou au bord (moitié relevée).
    const at = face.attributes.position, uv = face.attributes.uv;
    for (let i = 0; i < at.count; i++) uv.setXY(i, at.getX(i) / WIDTH + 0.5, fromFold ? 1 - at.getY(i) / DEPTH : at.getY(i) / DEPTH);
    const screen = new THREE.Mesh(face, material); screen.position.z = 0.00012; g.add(screen);
    const shine = new THREE.Mesh(face, sheen); shine.position.z = 0.0002; shine.renderOrder = 3; g.add(shine);
    return g;
  }
  // La moitié à plat : son y devient le z du monde.
  const floor = half(floorMaterial, true); floor.rotation.x = Math.PI / 2; floor.scale.z = -1; phone.add(floor);
  // La moitié relevée : elle part du pli et monte, penchée de LIFT.
  const wall = half(wallMaterial, false); wall.rotation.x = LIFT - Math.PI / 2; phone.add(wall);
  const lens = new THREE.Mesh(new THREE.CircleGeometry(0.0017, 24), new THREE.MeshBasicMaterial({ color: 0x020203 }));
  lens.position.set(0, DEPTH - 0.0048, 0.0003); lens.renderOrder = 2; wall.add(lens);
  // Le dos de la charnière.
  const spine = new THREE.CylinderGeometry(THICK, THICK, WIDTH + 2 * EDGE, 32, 1, false, -Math.PI / 2 - LIFT, LIFT);
  spine.rotateZ(Math.PI / 2);
  phone.add(new THREE.Mesh(spine, frame));
  return phone;
}

// ------------------------------------------------------------------ la démonstration
export function createDemo(canvas, options = {}) {
  const text = options.page, words = options.hints;
  // Sans téléphone (headless) : la démonstration ne dessine que ses deux moitiés d'écran (screens, textures), pour
  // qu'une autre scène les pose sur un autre appareil ; `canvas` ne sert alors qu'à savoir si elle est à l'écran.
  const headless = !!options.headless, size = options.size || [670, 476];
  const use = () => { W = size[0]; H = size[1]; };
  use();
  const renderer = headless ? null : new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true, powerPreference: 'high-performance' });
  if (renderer) {
    renderer.outputColorSpace = THREE.SRGBColorSpace;
    renderer.toneMapping = THREE.ACESFilmicToneMapping; renderer.toneMappingExposure = 1.05;
    renderer.setClearColor(0x000000, 0);
  }
  const still = options.still || matchMedia('(prefers-reduced-motion: reduce)').matches;

  // --- les deux moitiés d'écran : deux images dessinées à la main, posées sur le téléphone.
  const sheet = () => {
    const c = document.createElement('canvas'); c.width = W * S; c.height = H * S;
    const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = renderer ? renderer.capabilities.getMaxAnisotropy() : 8;
    return { g: c.getContext('2d'), t, dirty: true };
  };
  const upper = sheet(), lower = sheet();
  const lit = t => new THREE.MeshBasicMaterial({ map: t, toneMapped: false });

  const scene = new THREE.Scene();
  // Le reflet du métal : un studio gris, une lampe au-dessus, une autre sur le côté. Aucune couleur.
  if (renderer) scene.environment = new THREE.PMREMGenerator(renderer).fromEquirectangular(canvasTexture(256, 128, (g, w, h) => {
    const k = g.createLinearGradient(0, 0, 0, h); k.addColorStop(0, '#6a6a68'); k.addColorStop(0.5, '#1c1c1b'); k.addColorStop(1, '#050505');
    g.fillStyle = k; g.fillRect(0, 0, w, h);
    for (const [x, y, r, c] of [[64, 22, 36, 'rgba(255,253,246,.95)'], [196, 30, 26, 'rgba(236,232,223,.6)'], [128, 10, 22, 'rgba(255,255,255,.8)']]) {
      const s = g.createRadialGradient(x, y, 0, x, y, r); s.addColorStop(0, c); s.addColorStop(1, 'rgba(0,0,0,0)'); g.fillStyle = s; g.fillRect(0, 0, w, h);
    }
  })).texture;
  const sun = new THREE.DirectionalLight(0xffffff, 1.2); sun.position.set(-0.3, 0.9, 0.5); scene.add(sun);
  if (renderer) scene.add(buildPhone(lit(upper.t), lit(lower.t)));

  // --- l'état de la page d'exemple et du pavé.
  let page = layoutPage(text);
  // Pour les vidéos : `bare` (une page sans curseur, comme Safari sans le pavé) et `touches` (un disque sous chaque
  // doigt posé, puisqu'on n'y voit pas de main).
  const st = { cx: W * 0.56, cy: H * 0.5, scroll: 0, zoom: 1, speed: 1.5, hover: null, flash: null, flashed: 0, saved: false, selected: -1, path: '', scrolled: -1e9, glide: 0, bare: !!options.bare };
  const fx = { fingers: [], clicks: [], hint: null, marks: options.touches ? [] : null }, surface = makeSheet();
  const hint = s => { fx.hint = { s, t: performance.now() }; lower.dirty = true; };
  const most = () => Math.max(0, page.height - H / st.zoom);
  /** Du curseur (sur l'écran) à la page (défilée, agrandie). */
  const onPage = () => ({ x: (st.cx - W / 2) / st.zoom + W / 2, y: st.cy / st.zoom + st.scroll });
  /** D'un endroit de la page à l'écran. */
  const onScreen = (x, y) => ({ x: (x - W / 2) * st.zoom + W / 2, y: (y - st.scroll) * st.zoom });
  function under() {
    if (st.bare) return null;
    const p = onPage();
    for (const id in page.links) for (const r of page.links[id].rects) if (p.x >= r.x && p.x <= r.x + r.w && p.y >= r.y && p.y <= r.y + r.h) return id;
    return null;
  }
  function look() { const id = under(); if (id !== st.hover) { st.hover = id; } upper.dirty = true; }
  function moveCursor(dx, dy) { st.cx = clamp(st.cx + dx, 0, W - 2); st.cy = clamp(st.cy + dy, 0, H - 2); look(); }
  function scrollBy(dy) {
    const before = st.scroll; st.scroll = clamp(st.scroll + dy, 0, most());
    if (st.scroll !== before) { st.scrolled = performance.now(); look(); }
    return st.scroll !== before;
  }
  function zoomTo(z) { st.zoom = clamp(z, 1, 3); st.scroll = clamp(st.scroll, 0, most()); look(); }
  // Là où le navigateur sait faire vibrer l'appareil (Android), un clic fait par un vrai doigt se sent. L'iPhone n'offre
  // pas de vibration aux pages web : dans l'extension, c'est le tic d'un interrupteur natif qui en tient lieu.
  const buzz = pattern => { if (!script && navigator.vibrate) try { navigator.vibrate(pattern); } catch {} };
  const wave = (twice = false) => { fx.clicks.push({ x: st.cx, y: st.cy, t: performance.now(), twice }); upper.dirty = true; buzz(twice ? [8, 46, 8] : 8); };
  function click() {
    const id = under(); wave(); hint(words.click); st.selected = -1;
    if (id === 'save') st.saved = !st.saved;
    else if (id) { st.path = page.links[id].path || ''; st.flash = id; st.flashed = performance.now(); lower.dirty = true; }
  }
  function doubleClick() {
    const p = onPage(); wave(true); hint(words.doubleClick);
    st.selected = page.words.findIndex(w => p.x >= w.x - 3 && p.x <= w.x + w.w + 3 && p.y >= w.y - 3 && p.y <= w.y + w.h + 1);
  }
  function rightClick() { wave(true); hint(words.rightClick); }

  // --- les gestes : les doigts posés sur le pavé (réels ou joués), un état par geste, comme dans l'extension.
  let touch = null, lastTap = -1e9;
  const middle = p => ({ x: p.reduce((s, q) => s + q.x, 0) / p.length, y: p.reduce((s, q) => s + q.y, 0) / p.length });
  const spread = p => p.length > 1 ? Math.hypot(p[0].x - p[1].x, p[0].y - p[1].y) : 0;
  function tap(now, at) {
    if (at) surface.wave(at.x, at.y, 1);
    if (now - lastTap < 350) { doubleClick(); lastTap = -1e9; } else { click(); lastTap = now; }
  }
  /** `points` : les doigts posés à cet instant. `hover` : un doigt qui ne fait que survoler (la souris), sans tap. */
  function feed(points, now, hover = false) {
    fx.fingers = points; surface.set(points); lower.dirty = true;
    const n = points.length;
    if (!n) {
      if (touch && !touch.hover) {
        const quick = now - touch.t < 320 && touch.moved < 10;
        if (touch.most === 1 && quick) tap(now, touch.last[0]);
        else if (touch.most === 2 && quick && !touch.mode) { for (const f of touch.last) surface.wave(f.x, f.y, 0.8); rightClick(); }
        else if (touch.mode === 'scroll') st.glide = touch.speed;
      }
      touch = null; return;
    }
    if (!touch) { touch = { t: now, at: now, most: n, n, moved: 0, mode: null, hover, speed: 0 }; st.glide = 0; }
    if (n !== touch.n || !touch.c) {
      touch.most = Math.max(touch.most, n); touch.n = n;
      touch.c = touch.c0 = middle(points); touch.d0 = spread(points); touch.z0 = st.zoom; touch.last = points; touch.at = now;
      return;
    }
    const c = middle(points), dx = c.x - touch.c.x, dy = c.y - touch.c.y, dt = Math.max(1, now - touch.at);
    touch.moved += Math.hypot(dx, dy);
    if (touch.most === 1) moveCursor(dx * st.speed, dy * st.speed);
    else if (n === 2 && touch.most === 2) {
      const d = spread(points);
      if (!touch.mode) {
        if (touch.d0 > 0 && Math.abs(d / touch.d0 - 1) > 0.08) touch.mode = 'pinch';
        else if (Math.abs(c.y - touch.c0.y) > 12) { touch.mode = 'scroll'; hint(words.scroll); }
      }
      if (touch.mode === 'scroll') { scrollBy(-dy / st.zoom); surface.slide(0, dy); touch.speed = touch.speed * 0.6 + (-dy / dt) * 0.4; }
      else if (touch.mode === 'pinch') { zoomTo(touch.z0 * d / touch.d0); surface.stretch(d / touch.d0, c.x, c.y); hint(`${words.zoom} ${st.zoom.toFixed(1)}×`); }
    }
    touch.c = c; touch.last = points; touch.at = now;
  }

  // --- les gestes joués : de petits scénarios qui posent des doigts sur le pavé, image après image.
  // Les gestes joués ont leur propre horloge : elle avance image par image, si bien qu'un tap joué reste un tap,
  // et un double tap un double tap, même quand l'affichage ralentit.
  let played = [], script = null, playing = null, playedAt = 0, turn = options.turn || 0, quiet = performance.now() + 900 + (options.delay || 0), lastInput = -1e9, finger = { x: W / 2, y: (BAR + H) / 2 };
  const AUTO = ['click', 'scroll', 'double', 'zoom', 'right'];
  function* wait(ms) { let t = 0; while (t < ms) t += yield; }
  function* home() {
    const from = { s: st.scroll, z: st.zoom };
    if (from.s < 2 && from.z === 1) return;
    let t = 0; while (t < 360) { t += yield; const k = ease(Math.min(1, t / 360)); st.zoom = from.z + (1 - from.z) * k; st.scroll = from.s * (1 - k); st.scrolled = performance.now(); look(); }
  }
  /** Glisse un doigt juste ce qu'il faut pour amener le curseur sur un point de l'écran. */
  function* reach(target, ms = 760) {
    const dx = (target.x - st.cx) / st.speed, dy = (target.y - st.cy) / st.speed;
    const from = { x: clamp(W / 2 - dx / 2, 34, W - 34), y: clamp((BAR + H) / 2 - dy / 2, BAR + 34, H - 34) };
    played = [from]; yield* wait(140);
    let t = 0; while (t < ms) { t += yield; const k = ease(Math.min(1, t / ms)); played = [{ x: from.x + dx * k, y: from.y + dy * k }]; }
    finger = played[0]; yield* wait(120); played = []; yield* wait(170);
  }
  function* press(count = 1) {
    played = count === 1 ? [finger] : [{ x: finger.x - 21, y: finger.y }, { x: finger.x + 21, y: finger.y + 4 }];
    yield* wait(85); played = []; yield* wait(70);
  }
  function* pair(from, to, ms) {
    let t = 0; played = from; yield* wait(90);
    while (t < ms) { t += yield; const k = ease(Math.min(1, t / ms)); played = from.map((p, i) => ({ x: p.x + (to[i].x - p.x) * k, y: p.y + (to[i].y - p.y) * k })); }
    played = [];
  }
  const centre = id => { const r = page.links[id].rects[0], p = onScreen(r.x + r.w / 2, r.y + r.h / 2); return p; };
  const two = (x, y, half = 22) => [{ x: x - half, y }, { x: x + half, y }];
  const scripts = {
    *click() { yield* home(); yield* reach(centre('save')); yield* press(); yield* wait(700); },
    *double() { yield* home(); const w = page.words[page.pick]; yield* reach(onScreen(w.x + w.w / 2, w.y + w.h / 2)); yield* press(); yield* press(); yield* wait(1100); },
    *right() { yield* home(); yield* reach(centre('share')); yield* press(2); yield* wait(900); },
    *scroll() {
      const x = W / 2, y = (BAR + H) / 2;
      if (st.zoom !== 1) yield* home();
      yield* pair(two(x, y + 70), two(x, y - 80), 720); yield* wait(1300);
      yield* pair(two(x, y - 80), two(x, y + 90), 720); yield* wait(700); yield* home();
    },
    // Deux gestes qui ne sont pas joués d'eux-mêmes : amener le curseur sur le bouton sans cliquer, et le ramener à
    // son point de départ. Ils servent aux vidéos en boucle, qui doivent finir comme elles ont commencé.
    *hover() { yield* home(); yield* reach(centre('save')); yield* wait(300); },
    *rest() { yield* home(); yield* reach({ x: W * 0.56, y: H * 0.5 }); },
    // Pour la vidéo des réseaux : le curseur se promène d'un lien à l'autre (ils réagissent au survol), sans cliquer.
    *tour() { yield* home(); yield* reach(centre('nav1'), 640); yield* wait(120); yield* reach(centre('p0'), 640); yield* wait(200); },
    *zoom() {
      const x = W / 2, y = (BAR + H) / 2;
      yield* home(); yield* pair(two(x, y, 40), two(x, y, 64), 700); yield* wait(1100);
      yield* pair(two(x, y, 64), two(x, y, 40), 600); yield* wait(300); st.zoom = 1; look();
    },
  };
  const tell = name => { if (name !== playing) { playing = name; if (options.onGesture) options.onGesture(name); } };
  function begin(name) { touch = null; lastTap = -1e9; script = scripts[name](); tell(name); }
  function stop() { if (script) { script = null; played = []; touch = null; lastTap = -1e9; feed([], performance.now(), true); tell(null); } lastInput = performance.now(); }
  function play(name) {
    use();
    if (!scripts[name]) return false;
    stop(); lastInput = -1e9; quiet = 0; begin(name); refresh();
    return true;
  }

  // --- le point de vue.
  const camera = new THREE.PerspectiveCamera(20, 1, 0.06, 3);
  const aim = new THREE.Vector3(0, DEPTH * 0.44, DEPTH * 0.42);
  const view = { turn: 0, rise: RISE }, goal = { turn: 0, rise: RISE };
  const LIMIT = { turn: 0.6, low: 0.5, high: 1.15 };
  const eyeAt = (a, b, out) => out.set(Math.sin(a) * Math.cos(b), Math.sin(b), Math.cos(a) * Math.cos(b)).multiplyScalar(DISTANCE);
  let held = false, lastTouch = -1e9, clock = 0, width = 0, height = 0, ratio = 1;
  let onPadMouse = false, padTouch = false;

  // Le cadrage : la page dit dans quelle partie de l'image le téléphone doit tenir (`region`).
  const corners = [], spot = new THREE.Vector3(), probe = new THREE.PerspectiveCamera();
  for (const x of [-WIDTH / 2 - 0.003, WIDTH / 2 + 0.003]) {
    const top = onWall(x, DEPTH + 0.003);
    corners.push(top, top.clone().add(new THREE.Vector3(0, -COS, -SIN).multiplyScalar(0.006)), new THREE.Vector3(x, -0.006, DEPTH + 0.003), new THREE.Vector3(x, 0, DEPTH + 0.003), new THREE.Vector3(x, -0.006, -0.006));
  }
  function extent(eye) {
    probe.position.copy(eye); probe.lookAt(aim); probe.updateMatrixWorld(true);
    let x = 0, y = 0;
    for (const c of corners) { spot.copy(c).applyMatrix4(probe.matrixWorldInverse); x = Math.max(x, Math.abs(spot.x / spot.z)); y = Math.max(y, Math.abs(spot.y / spot.z)); }
    return { x, y };
  }
  const degrees = tangent => 2 * Math.atan(tangent) * 180 / Math.PI;
  let region = [0, 0, 1, 1];
  function fit() {
    region = (typeof options.region === 'function' ? options.region() : options.region) || [0, 0, 1, 1];
    camera.aspect = width / height;
    const dx = ((region[0] + region[2]) / 2 - 0.5) * width, dy = ((region[1] + region[3]) / 2 - 0.5) * height;
    camera.setViewOffset(width, height, -dx, -dy, width, height);
  }
  function resize() {
    if (headless) { width = height = 1; return; }
    const w = canvas.clientWidth, h = canvas.clientHeight;
    if (!w || !h) return;
    ratio = Math.min(options.ratio || window.devicePixelRatio || 1, 2);
    if (w === width && h === height) return;
    width = w; height = h;
    renderer.setPixelRatio(ratio); renderer.setSize(w, h, false);
    fit(); refresh();
  }

  /** D'un point de la fenêtre au pavé : où le regard, passant par ce point, touche la moitié à plat. */
  const ray = new THREE.Raycaster(), ndc = new THREE.Vector2();
  function toPad(clientX, clientY) {
    const box = canvas.getBoundingClientRect();
    if (!box.width || !box.height) return null;
    ndc.set((clientX - box.left) / box.width * 2 - 1, 1 - (clientY - box.top) / box.height * 2);
    camera.updateMatrixWorld(true); ray.setFromCamera(ndc, camera);
    const o = ray.ray.origin, d = ray.ray.direction;
    if (d.y > -1e-6) return null;
    const t = -o.y / d.y, x = (o.x + d.x * t) / WIDTH * W + W / 2, y = (o.z + d.z * t) / DEPTH * H;
    return { x, y, inside: x >= 0 && x <= W && y >= BAR && y <= H };
  }
  /** L'inverse, pour les vérifications : où un point du pavé se trouve dans la fenêtre. */
  function fromPad(x, y) {
    use();
    const box = canvas.getBoundingClientRect(), p = new THREE.Vector3((x - W / 2) / W * WIDTH, 0, y / H * DEPTH).project(camera);
    return { x: box.left + (p.x + 1) / 2 * box.width, y: box.top + (1 - p.y) / 2 * box.height };
  }

  function frame(dt) {
    use();
    clock += dt;
    const now = performance.now(), busy = onPadMouse || padTouch;
    if (renderer) {
      // Sans geste depuis un moment, le point de vue se balance tout seul, doucement.
      const idle = !held && !busy && now - lastTouch > 2600;
      if (idle && !still) { goal.turn = 0.3 * Math.sin(clock * 0.42); goal.rise = RISE - 0.05 + 0.09 * Math.sin(clock * 0.31 + 0.85); }
      const k = still ? 1 : 1 - Math.exp(-dt * (idle ? 2.2 : 5.5));
      view.turn += (goal.turn - view.turn) * k; view.rise += (goal.rise - view.rise) * k;
      eyeAt(view.turn, view.rise, camera.position); camera.lookAt(aim); camera.updateMatrixWorld(true);
      const seen = extent(camera.position), margin = options.margin || 1.1;
      camera.fov = degrees(Math.max(seen.y / (region[3] - region[1]), seen.x / ((region[2] - region[0]) * camera.aspect)) * margin); camera.updateProjectionMatrix();
    }

    // Les gestes joués, quand personne ne touche au pavé.
    if (!script && !still && !busy && now - lastInput > 4200 && now > quiet) begin(AUTO[turn++ % AUTO.length]);
    if (script) {
      const step = script.next(dt * 1000); playedAt += dt * 1000;
      feed(played, playedAt);
      if (step.done) { script = null; tell(null); quiet = now + 1100; }
    }
    // L'élan du défilement, après le geste.
    if (Math.abs(st.glide) > 0.02) { if (scrollBy(st.glide * dt * 1000)) surface.slide(0, -st.glide * dt * 1000 * st.zoom); else st.glide = 0; st.glide *= Math.pow(0.95, dt * 60); } else st.glide = 0;
    if (st.flash && now - st.flashed > 600) { st.flash = null; upper.dirty = true; }
    const waves = fx.clicks.length; fx.clicks = fx.clicks.filter(r => now - r.t < 420);
    const fading = now - st.scrolled < 900;
    if (upper.dirty || waves || fading) { drawPage(upper.g, page, st, fx, now, text); upper.t.needsUpdate = true; upper.dirty = false; }
    const label = fx.hint && now - fx.hint.t < 1000;
    if (fx.marks) {
      fx.fingers.forEach((f, i) => { const m = fx.marks[i] || (fx.marks[i] = { a: 0 }); m.x = f.x; m.y = f.y; m.on = true; });
      for (let i = fx.fingers.length; i < fx.marks.length; i++) fx.marks[i].on = false;
      for (const m of fx.marks) { const to = m.on ? 1 : 0; if (m.a !== to) { m.a = m.on ? Math.min(1, m.a + dt * 16) : Math.max(0, m.a - dt * 3.4); lower.dirty = true; } }
    }
    if (lower.dirty || label) { lower.dirty = drawPad(lower.g, st, fx, now, text, surface, dt) || !!label; lower.t.needsUpdate = true; }
    if (fx.hint && now - fx.hint.t >= 1000) fx.hint = null;
    if (renderer) renderer.render(scene, camera);
    frames++;
    if (options.onCursor) options.onCursor(Math.round(st.cx), Math.round(st.cy));
  }

  // --- la boucle : elle ne tourne que si la démonstration est à l'écran.
  let running = false, visible = true, last = 0, raf = 0, frames = 0;
  function tick(now) {
    raf = 0;
    if (!running || !visible) return;
    const dt = Math.min(0.05, Math.max(0, (now - last) / 1000)); last = now;
    resize();
    if (!width) return;
    frame(dt);
    const settled = Math.abs(goal.turn - view.turn) + Math.abs(goal.rise - view.rise) < 1e-4 && !script && !lower.dirty && !upper.dirty && !st.glide && !fx.clicks.length && performance.now() - st.scrolled > 900;
    if (!still || held || !settled) raf = requestAnimationFrame(tick);
  }
  function refresh() { if (running && visible && !raf) { last = performance.now(); raf = requestAnimationFrame(tick); } }
  function start() { running = true; refresh(); }
  let inView = true;
  const wake = () => { visible = inView && !document.hidden; refresh(); };
  if ('IntersectionObserver' in window) new IntersectionObserver(e => { inView = e[e.length - 1].isIntersecting; wake(); }).observe(canvas);
  document.addEventListener('visibilitychange', wake);
  window.addEventListener('resize', refresh);
  // Les caractères de la page d'exemple arrivent après coup : on la remet en place avec eux.
  if (document.fonts && document.fonts.load) {
    Promise.all([`400 25px ${SERIF}`, `400 15px ${SANS}`, `500 13px ${SANS}`, `400 10px ${MONO}`].map(f => document.fonts.load(f))).then(() => { use(); page = layoutPage(text); upper.dirty = lower.dirty = true; look(); refresh(); }).catch(() => {});
  }

  // --- les gestes de la personne.
  // À la souris : sur la moitié à plat, le pointeur est un doigt posé sur le pavé ; ailleurs, c'est votre tête, et
  // vous tournez autour du téléphone. Au doigt : sur la moitié à plat, ce sont les doigts du pavé ; ailleurs, on
  // fait glisser pour tourner le téléphone (le défilement vertical de la page reste libre).
  // Les écoutes du pavé : seulement autour d'un téléphone dessiné, et avec la taille de cette démonstration.
  const on = (type, fn, opts) => { if (!headless) canvas.addEventListener(type, e => { use(); fn(e); }, opts); };
  let from = null;
  const bound = () => { goal.turn = clamp(goal.turn, -LIMIT.turn, LIMIT.turn); goal.rise = clamp(goal.rise, LIMIT.low, LIMIT.high); };
  const head = e => {
    const box = canvas.getBoundingClientRect(), x = (e.clientX - box.left) / box.width - 0.5, y = (e.clientY - box.top) / box.height - 0.5;
    goal.turn = x * 2.2 * LIMIT.turn; goal.rise = RISE - y * 0.9;
  };
  const inPad = p => ({ x: clamp(p.x, 6, W - 6), y: clamp(p.y, BAR + 6, H - 6) });
  function mouse(e) {
    const p = toPad(e.clientX, e.clientY), now = performance.now();
    if (p && p.inside) {
      if (!onPadMouse) { onPadMouse = true; stop(); goal.turn = view.turn; goal.rise = view.rise; canvas.style.cursor = 'none'; }
      lastInput = lastTouch = now; feed([inPad(p)], now, true);
      return true;
    }
    if (onPadMouse) { onPadMouse = false; canvas.style.cursor = ''; feed([], now, true); lastInput = now; }
    return false;
  }
  on('pointerdown', e => {
    if (e.pointerType === 'mouse') {
      if (mouse(e)) { refresh(); return; }
      held = true; lastTouch = performance.now(); from = null; head(e);
    } else {
      const p = toPad(e.clientX, e.clientY);
      if (padTouch || (p && p.inside)) return;
      held = true; lastTouch = performance.now(); goal.turn = view.turn; goal.rise = view.rise; from = { x: e.clientX, turn: view.turn };
    }
    try { canvas.setPointerCapture(e.pointerId); } catch (_) {}
    bound(); refresh();
  });
  on('pointermove', e => {
    if (e.pointerType === 'mouse') { if (mouse(e)) { refresh(); return; } head(e); }
    else if (held && from && !padTouch) goal.turn = from.turn - (e.clientX - from.x) / Math.max(240, Math.min(width, 700)) * 1.7;
    else return;
    lastTouch = performance.now(); bound(); refresh();
  });
  const release = () => { held = false; from = null; lastTouch = performance.now(); refresh(); };
  on('pointerup', e => {
    if (e.pointerType === 'mouse' && onPadMouse && e.button === 0) { tap(e.timeStamp, fx.fingers[0]); lower.dirty = true; }
    release();
  });
  on('pointercancel', release);
  on('pointerleave', e => {
    if (e.pointerType !== 'mouse') return;
    if (onPadMouse) { onPadMouse = false; canvas.style.cursor = ''; feed([], performance.now(), true); }
    if (!held) lastTouch = performance.now() - 1600;
  });
  on('contextmenu', e => {
    if (!onPadMouse) return;
    e.preventDefault(); const now = performance.now(), f = fx.fingers[0];
    if (f) { surface.wave(f.x - 21, f.y, 0.8); surface.wave(f.x + 21, f.y, 0.8); lower.dirty = true; }
    rightClick(); refresh();
  });
  on('wheel', e => {
    const p = toPad(e.clientX, e.clientY);
    if (!p || !p.inside) return;
    const dy = (e.deltaMode ? e.deltaY * 32 : e.deltaY) * 0.7;
    if (!scrollBy(dy / st.zoom)) return;   // au bout de la page d'exemple, c'est le site qui défile
    e.preventDefault(); stop(); st.glide = 0; surface.slide(0, -dy); lower.dirty = true;
    if (!fx.hint || fx.hint.s !== words.scroll || performance.now() - fx.hint.t > 500) hint(words.scroll); else fx.hint.t = performance.now() - 200;
    refresh();
  }, { passive: false });
  const fingers = e => [...e.touches].map(t => toPad(t.clientX, t.clientY)).filter(Boolean);
  on('touchstart', e => {
    const pts = fingers(e);
    if (!padTouch && !(pts.length === e.touches.length && pts.every(p => p.inside))) return;
    if (!padTouch) { padTouch = true; stop(); goal.turn = view.turn; goal.rise = view.rise; held = false; from = null; }
    e.preventDefault(); lastInput = lastTouch = performance.now(); feed(pts.map(inPad), e.timeStamp); refresh();
  }, { passive: false });
  on('touchmove', e => {
    if (!padTouch) return;
    e.preventDefault(); lastInput = lastTouch = performance.now(); feed(fingers(e).map(inPad), e.timeStamp); refresh();
  }, { passive: false });
  const lift = e => {
    if (!padTouch) return;
    // L'heure du toucher, pas celle où la page le traite : un tap reste un tap même si l'image a pris du retard.
    e.preventDefault(); lastInput = lastTouch = performance.now();
    feed(fingers(e).map(inPad), e.timeStamp); if (!e.touches.length) padTouch = false;
    refresh();
  };
  on('touchend', lift, { passive: false }); on('touchcancel', lift, { passive: false });
  // Au clavier : les flèches déplacent le curseur, Entrée clique.
  on('keydown', e => {
    const step = { ArrowLeft: [-24, 0], ArrowRight: [24, 0], ArrowUp: [0, -24], ArrowDown: [0, 24] }[e.key];
    if (step) { e.preventDefault(); stop(); moveCursor(step[0], step[1]); refresh(); }
    else if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); stop(); tap(performance.now(), null); refresh(); }
  });

  return {
    start, play, fromPad,
    /** Les deux moitiés d'écran telles qu'elles sont dessinées (la page, le pavé) : pour les poser sur un autre téléphone. */
    screens: { page: upper.g.canvas, pad: lower.g.canvas },
    /** Où se trouve un lien de la page, à l'écran (le centre de sa première boîte) : pour y amener le curseur. */
    spot(id) { use(); return page.links[id] ? centre(id) : null; },
    /** Les deux moitiés d'écran en textures three.js, tenues à jour à chaque image dessinée. */
    textures: { page: upper.t, pad: lower.t },
    /** La vitesse du curseur : 1, 1,5, 2 ou 3 fois le chemin du doigt. */
    setSpeed(v) { if (SPEEDS.includes(v)) { st.speed = v; lower.dirty = true; refresh(); } return st.speed; },
    nextSpeed() { return this.setSpeed(SPEEDS[(SPEEDS.indexOf(st.speed) + 1) % SPEEDS.length]); },
    /** Pour les vérifications : pose le point de vue sans attendre, et arrête le balancement et les gestes joués. */
    look(a, b) { goal.turn = view.turn = a; goal.rise = view.rise = b; held = false; stop(); lastTouch = lastInput = performance.now() + 1e9; refresh(); },
    get state() {
      return { cursor: { x: st.cx, y: st.cy }, scroll: st.scroll, zoom: st.zoom, speed: st.speed, hover: st.hover, saved: st.saved, path: st.path,
        selected: st.selected >= 0 ? page.words[st.selected].s : null, hint: fx.hint ? fx.hint.s : null, playing, frames, turn: view.turn, rise: view.rise };
    },
  };
}
