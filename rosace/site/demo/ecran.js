// L'écran de Rosace, tel que la démo le montre : de vraies captures de l'app (dossier shots, faites par
// rosace/tools/demo.py), et par-dessus la rosace, le pavé virtuel et le pointeur, redessinés pour bouger.
// Tout est en points de l'écran : 466 × 678 fermé (f), 951 × 669 ouvert (o). Aucune 3D ici : si le navigateur
// n'a pas WebGL, la page montre directement cette image, qui réagit de la même façon.
// La géométrie de la rosace est celle de l'app (Rosace/WheelGeometry.swift), le menu celui de Rosace/Wheel.swift.

export const SIZE = { f: { w: 466, h: 678 }, o: { w: 951, h: 669 } };
const DENSITY = 2;
const C = { accent: '#3661e3', soft: '#dde4f6', ink: '#1b2130', white: '#ffffff' };
const FAB = { f: [432, 619], o: [909, 618] };
const PAD = { w: 260, h: 226 };
const PANE = [526, 0, 341, 669];                       // ouvert : le volet du détail

// Ce qui se pose devant un écran, et se referme.
const SHEETS = new Set(['image', 'detail', 'jour', 'pave-dates', 'nouveau', 'nouvelle-tache', 'nouvelle-note']);
const IN_PANE = new Set(['detail', 'jour', 'nouveau', 'nouvelle-tache', 'nouvelle-note']);           // ouvert : à droite, à côté de la liste
const HINTS = new Set(['itineraire', 'lien', 'app', 'jour28']);
const INNER = ['nouveau', 'nouvelle-tache', 'nouvelle-note', 'scan', 'saisie', 'mois'];
const OUTER = ['liste', 'semaine', 'mois', 'tags', 'accueil', 'boite', 'taches', 'echeances', 'pave-dates', 'reglages'];
// Les étiquettes de la rosace, dans l'ordre de la planche shots/<langue>/rosace.webp.
const LABELS = ['nouveau', 'nouvelle-tache', 'nouvelle-note', 'scan', 'saisie', 'aujourdhui', ...OUTER];
const LABEL = { w: 66, h: 54, cols: 4 };

const rad = d => d * Math.PI / 180;
const inside = (r, x, y, m = 0) => x >= r[0] - m && y >= r[1] - m && x <= r[0] + r[2] + m && y <= r[1] + r[3] + m;

export function outerFor(screen) {
  const here = screen === 'notes' ? 'taches' : screen;
  return OUTER.filter(name => name !== here).slice(0, 9);
}

export const wheel = {
  r1: 35, r2: 96, r3: 100, r4: 164, hub: 30, start: 20.5, span: 27.2,
  center: pose => ({ x: SIZE[pose].w - 183, y: SIZE[pose].h - 164 - 14 }),
  inner: i => [60 - i * 60, 120 - i * 60],
  outer: j => [20.5 + j * 27.2, 20.5 + (j + 1) * 27.2],
  /** Le contour d'un secteur, avec le même intervalle entre voisins au bord et au centre. */
  path(p, cx, cy, r0, r1, [from, to], gap = 1.6) {
    const go = gap / r1, gi = gap / r0, a = rad(from), b = rad(to);
    p.moveTo(cx + Math.cos(a + go) * r1, cy - Math.sin(a + go) * r1);
    p.arc(cx, cy, r1, -(a + go), -(b - go), true);
    p.arc(cx, cy, r0, -(b - gi), -(a + gi), false);
    p.closePath();
  },
  hit(cx, cy, x, y, count, loose) {
    const dx = x - cx, dy = cy - y, r = Math.hypot(dx, dy);
    if (r < 30) return { hub: true };
    let deg = Math.atan2(dy, dx) * 180 / Math.PI;
    if (r <= 98) return { ring: 0, i: ((Math.round((90 - deg) / 60) % 6) + 6) % 6 };
    if (r <= 168 || loose) {
      if (deg < 20.5) deg += 360;
      const j = Math.floor((deg - 20.5) / 27.2);
      if (j >= 0 && j < count) return { ring: 1, i: j };
    }
    return null;
  },
};

export class Ecran {
  /** `say(clé)` : le mot à afficher sous le téléphone. `change()` : quelque chose est à redessiner. */
  constructor({ lang, zones, base, say, change }) {
    Object.assign(this, { lang, zones, base, say, change });
    this.canvas = {}; this.ctx = {};
    for (const p of ['f', 'o']) {
      const c = this.canvas[p] = document.createElement('canvas');
      c.width = SIZE[p].w * DENSITY; c.height = SIZE[p].h * DENSITY;
      this.ctx[p] = c.getContext('2d', { alpha: false });
    }
    this.images = new Map();
    this.screen = 'mois'; this.sheet = null; this.from = null; this.fade = 0;
    this.open = false; this.w = 0;                     // la rosace : voulue, et où elle en est
    this.pad = false; this.p = 0;
    this.cursor = { x: 233, y: 203 }; this.press = 0; this.pulse = 1;
    this.hot = null; this.touch = null; this.ring = 0; this.beat = -1;
    this.pose = 'f';
  }

  // ——— Les images ———
  load(name, pose = this.pose) {
    const key = `${pose}-${name}`;
    if (!this.images.has(key)) {
      const image = new Image();
      const entry = { image, ok: false, done: null };
      entry.done = new Promise(resolve => {
        image.onload = () => { entry.ok = true; this.change(); resolve(true); };
        image.onerror = () => resolve(false);
      });
      image.src = `${this.base}${this.lang}/${key}.webp`;
      this.images.set(key, entry);
    }
    return this.images.get(key);
  }
  get(name, pose) { const e = this.load(name, pose); return e.ok ? e.image : null; }
  async start() {
    await Promise.all([this.load('mois', 'f').done, this.load('rosace', 'x').done, this.load('pave', 'f').done]);
  }
  /** Le reste, une fois la page affichée, sans gêner ce que l'on fait. */
  async rest() {
    const names = Object.keys(this.zones.f);
    for (const pose of ['f', 'o']) for (const name of names) if (this.zones[pose][name]) await this.load(name, pose).done;
  }

  // ——— Où l'on est ———
  view() { return { screen: this.screen, sheet: this.sheet }; }
  go(name) {
    this.from = this.view(); this.fade = 1;
    if (SHEETS.has(name)) this.sheet = name; else { this.screen = name; this.sheet = null; }
    this.load(name);
    this.say(name); this.change();
  }
  back() { if (this.sheet) { this.from = this.view(); this.fade = 1; this.sheet = null; this.say(this.screen); this.change(); } }
  setPose(pose) {
    if (pose === this.pose) return;
    this.pose = pose; this.open = false; this.pad = false; this.hot = null; this.w = 0; this.p = 0; this.from = null; this.fade = 0;
    this.load(this.screen); if (this.sheet) this.load(this.sheet);
    this.change();
  }
  hasFab() { return !this.sheet || (this.pose === 'o' && IN_PANE.has(this.sheet)); }
  openWheel() {
    if (!this.hasFab()) { this.sheet = null; }
    this.pad = false; this.open = true; this.hot = null; this.say('rosace'); this.change();
  }
  openPad() {
    if (!this.hasFab()) { this.sheet = null; }
    this.open = false; this.hot = null; this.pad = true;
    this.cursor = { x: SIZE[this.pose].w / 2, y: SIZE[this.pose].h * 0.3 };
    this.say('pave'); this.change();
  }
  padBox() { return this.zones.pad[this.pose]; }

  // ——— Toucher ———
  /** Ce qu'il y a sous le doigt : sert au curseur de la souris et au toucher. */
  target(x, y, viaPad = false) {
    const pose = this.pose;
    if (this.open) {
      if (Math.hypot(x - FAB[pose][0], y - FAB[pose][1]) < 31) return { fab: true };
      const c = wheel.center(pose), hit = wheel.hit(c.x, c.y, x, y, outerFor(this.screen).length, false);
      return hit ? { wheel: hit } : { close: true };
    }
    if (this.pad && !viaPad && inside(this.padBox(), x, y)) {
      const [px, py, pw] = this.padBox();
      if (x > px + pw - 46 && y < py + 40) return { padClose: true };
      if (inside([px + 10, py + 44, 192, 128], x, y)) return { padArea: true };
      return { padBody: true };
    }
    const sheet = this.sheet, pane = pose === 'o' && IN_PANE.has(sheet);
    if (sheet && !(pane && x < PANE[0])) {
      const zone = this.zone(sheet, x, y, pane);
      if (zone) return zone;
      if (!pane) return null;
    }
    if (this.hasFab() && !this.pad && Math.hypot(x - FAB[pose][0], y - FAB[pose][1]) < 31) return { fab: true };
    if (pane && x >= PANE[0] && x < PANE[0] + PANE[2]) return null;
    return this.zone(this.screen, x, y);
  }
  zone(name, x, y) {
    let best = null;
    for (const z of this.zones[this.pose][name] || []) {
      if (inside(z, x, y, 3) && (!best || z[2] * z[3] < best[2] * best[3])) best = z;
    }
    return best ? { go: best[4] } : null;
  }

  down(x, y) {
    const t = this.target(x, y);
    this.touch = { x, y, x0: x, y0: y, t, moved: false, cursor: { ...this.cursor }, at: performance.now() };
    if (t?.padArea) this.press = 1;
    this.change();
    return t;
  }
  move(x, y) {
    const d = this.touch;
    if (!d) { this.hover(x, y); return; }
    const dx = x - d.x0, dy = y - d.y0;
    d.x = x; d.y = y;
    if (!d.moved && Math.hypot(dx, dy) > 7) d.moved = true;
    if (!d.moved) return;
    if (d.t?.padArea) {
      const s = SIZE[this.pose];
      this.press = 0;
      this.cursor = { x: Math.min(s.w - 4, Math.max(2, d.cursor.x + dx * 1.8)), y: Math.min(s.h - 4, Math.max(2, d.cursor.y + dy * 1.8)) };
      this.change();
    } else if (d.t?.fab) {                             // glisser depuis le bouton, relâcher sur un secteur
      if (!this.open) this.openWheel();
      const c = wheel.center(this.pose);
      this.hot = wheel.hit(c.x, c.y, x, y, outerFor(this.screen).length, true);
      this.change();
    }
  }
  up() {
    const d = this.touch;
    this.touch = null; this.press = 0;
    if (!d) return;
    if (d.moved && d.t?.fab) { const h = this.hot; this.hot = null; if (h && !h.hub) this.run(h); this.change(); return; }
    if (d.moved) { this.change(); return; }
    this.ring = 1; this.ringAt = { x: d.x0, y: d.y0 };
    this.act(d.t);
    this.change();
  }
  cancel() { this.touch = null; this.press = 0; this.hot = null; this.change(); }
  hover(x, y) {
    const t = this.open ? this.target(x, y) : null;
    const hot = t?.wheel && !t.wheel.hub ? t.wheel : null;
    if (JSON.stringify(hot) !== JSON.stringify(this.hot)) { this.hot = hot; this.change(); }
  }
  act(t) {
    if (!t) return;
    if (t.fab) { this.beat = -1; this.open ? this.openPad() : this.openWheel(); }
    else if (t.close || t.wheel?.hub) { this.open = false; this.hot = null; this.say(this.screen); }
    else if (t.wheel) this.run(t.wheel);
    else if (t.padClose) { this.pad = false; this.say(this.screen); }
    else if (t.padArea) {
      this.pulse = 0;
      const under = this.target(this.cursor.x, this.cursor.y, true);
      if (under && !under.padArea) this.act(under);
    } else if (t.go === 'fermer') this.back();
    else if (t.go === 'rosace') this.openWheel();
    else if (t.go === 'rien') return;
    else if (HINTS.has(t.go)) this.say(t.go);           // un vrai bouton de l'app, mais sans suite dans la démo
    else if (t.go) this.go(t.go);
  }
  run(hit) {
    this.open = false; this.hot = null;
    this.go(hit.ring === 0 ? INNER[hit.i] : outerFor(this.screen)[hit.i]);
  }

  // ——— Le temps ———
  /** Avance de dt secondes. Rend vrai tant que quelque chose bouge. */
  tick(dt, still = false) {
    const ease = (v, to, rate) => (still || Math.abs(to - v) < 0.004 ? to : v + (to - v) * (1 - Math.exp(-rate * dt)));
    const before = [this.w, this.p, this.fade, this.ring, this.pulse].join();
    this.w = ease(this.w, this.open ? 1 : 0, this.open ? 15 : 22);
    this.p = ease(this.p, this.pad ? 1 : 0, 16);
    if (this.fade > 0 && this.ready()) this.fade = still ? 0 : Math.max(0, this.fade - dt / 0.2);
    if (this.fade === 0) this.from = null;
    this.ring = still ? 0 : Math.max(0, this.ring - dt / 0.4);
    this.pulse = still ? 1 : Math.min(1, this.pulse + dt / 0.35);
    if (this.beat >= 0) { this.beat += dt; if (this.beat > 2.4) this.beat = -1; }
    return this.beat >= 0 || before !== [this.w, this.p, this.fade, this.ring, this.pulse].join();
  }
  ready() {
    const { screen, sheet } = this;
    return !!this.get(screen) && (!sheet || !!this.get(sheet));
  }

  // ——— Dessiner ———
  layer(ctx, pose, view, alpha) {
    const { w, h } = SIZE[pose], base = this.get(view.screen, pose);
    ctx.globalAlpha = alpha;
    const pane = pose === 'o' && IN_PANE.has(view.sheet);
    if (view.sheet && !pane) { const im = this.get(view.sheet, pose); if (im) ctx.drawImage(im, 0, 0, w, h); }
    else {
      if (base) ctx.drawImage(base, 0, 0, w, h);
      if (pane) {
        const im = this.get(view.sheet, pose), k = im ? im.width / w : 0;
        if (im) ctx.drawImage(im, PANE[0] * k, 0, PANE[2] * k, h * k, PANE[0], 0, PANE[2], h);
        const row = view.sheet === 'detail' && (this.zones[pose][view.screen] || []).find(z => z[4] === 'detail');
        if (im && row) {
          ctx.globalCompositeOperation = 'multiply'; ctx.fillStyle = C.soft;
          ctx.beginPath(); ctx.roundRect(row[0], row[1], row[2], row[3], 10); ctx.fill();
          ctx.globalCompositeOperation = 'source-over';
        }
      }
    }
    ctx.globalAlpha = 1;
  }
  draw(pose = this.pose) {
    const ctx = this.ctx[pose], { w, h } = SIZE[pose], live = pose === this.pose;
    ctx.setTransform(DENSITY, 0, 0, DENSITY, 0, 0);
    if (this.fade > 0 && this.from && live) {
      this.layer(ctx, pose, this.from, 1);
      if (this.ready()) this.layer(ctx, pose, this.view(), 1 - this.fade);
    } else this.layer(ctx, pose, this.view(), 1);
    if (!live) return;
    if (this.beat >= 0 && this.hasFab() && !this.open) this.drawBeat(ctx, pose);
    if (this.p > 0.01) this.drawPad(ctx, pose);
    if (this.w > 0.01) this.drawWheel(ctx, pose);
    if (this.ring > 0) {
      const k = 1 - this.ring;
      ctx.beginPath(); ctx.arc(this.ringAt.x, this.ringAt.y, 10 + 22 * k, 0, 7);
      ctx.fillStyle = `rgba(27,33,48,${0.2 * this.ring})`; ctx.fill();
    }
    // Les coins de l'écran restent noirs, comme sur l'appareil.
    if (this.w > 0.01) this.corners(ctx, pose, w, h);
  }
  corners(ctx, pose, w, h) {
    const r = pose === 'f' ? [6, 58, 58, 6] : 52;
    ctx.beginPath(); ctx.rect(0, 0, w, h); ctx.roundRect(0, 0, w, h, r);
    ctx.fillStyle = '#000'; ctx.fill('evenodd');
    if (pose === 'f') { ctx.beginPath(); ctx.arc(418, 47.6, 19, 0, 7); ctx.fill(); }
  }
  drawBeat(ctx, pose) {
    const [x, y] = FAB[pose];
    for (const lag of [0, 0.35]) {
      const k = (this.beat - lag) / 1.5;
      if (k <= 0 || k >= 1) continue;
      ctx.beginPath(); ctx.arc(x, y, 25 + 30 * (1 - (1 - k) ** 3), 0, 7);
      ctx.strokeStyle = `rgba(54,97,227,${0.75 * (1 - k)})`; ctx.lineWidth = 3.5; ctx.stroke();
    }
  }
  drawFab(ctx, pose) {
    const [x, y] = FAB[pose];
    ctx.beginPath(); ctx.arc(x, y, 25, 0, 7); ctx.fillStyle = C.accent; ctx.fill();
    ctx.fillStyle = `rgba(0,0,0,${0.22 * this.w})`; ctx.fill();
    ctx.strokeStyle = C.white; ctx.lineWidth = 2.5; ctx.lineCap = 'round';
    ctx.beginPath(); ctx.moveTo(x - 9.5, y); ctx.lineTo(x + 9.5, y); ctx.moveTo(x, y - 9.5); ctx.lineTo(x, y + 9.5); ctx.stroke();
  }
  drawWheel(ctx, pose) {
    const { w, h } = SIZE[pose], { x: cx, y: cy } = wheel.center(pose), [fx, fy] = FAB[pose], t = this.w;
    const outer = outerFor(this.screen), sheet = this.get('rosace', 'x');
    ctx.fillStyle = `rgba(0,0,0,${0.3 * t})`; ctx.fillRect(0, 0, w, h);
    this.drawFab(ctx, pose);
    ctx.save();
    const k = 0.35 + 0.65 * t;                         // elle s'ouvre depuis le bouton
    ctx.translate(fx, fy); ctx.scale(k, k); ctx.translate(-fx, -fy);
    ctx.globalAlpha = Math.min(1, t * 1.4);
    const all = [];
    for (let i = 0; i < 6; i++) all.push({ ring: 0, i, name: LABELS[i], a: wheel.inner(i), r0: 35, r1: 96, rl: 68.5 });
    outer.forEach((name, i) => all.push({ ring: 1, i, name, a: wheel.outer(i), r0: 100, r1: 164, rl: 133 }));
    ctx.save();
    ctx.shadowColor = 'rgba(0,0,0,.2)'; ctx.shadowBlur = 20 * DENSITY; ctx.shadowOffsetY = 3 * DENSITY;
    ctx.beginPath(); for (const s of all) wheel.path(ctx, cx, cy, s.r0, s.r1, s.a);
    ctx.fillStyle = C.white; ctx.fill();
    ctx.restore();
    for (const s of all) {
      const on = this.hot && this.hot.ring === s.ring && this.hot.i === s.i;
      if (on) { ctx.beginPath(); wheel.path(ctx, cx, cy, s.r0, s.r1, s.a); ctx.fillStyle = C.soft; ctx.fill(); }
      const n = LABELS.indexOf(s.name), a = rad((s.a[0] + s.a[1]) / 2);
      if (sheet && n >= 0) {
        const q = sheet.width / (LABEL.w * LABEL.cols);
        ctx.globalCompositeOperation = 'multiply';
        ctx.drawImage(sheet, (n % LABEL.cols) * LABEL.w * q, Math.floor(n / LABEL.cols) * LABEL.h * q, LABEL.w * q, LABEL.h * q,
          cx + Math.cos(a) * s.rl - LABEL.w / 2, cy - Math.sin(a) * s.rl - LABEL.h / 2, LABEL.w, LABEL.h);
        ctx.globalCompositeOperation = 'source-over';
      }
    }
    ctx.beginPath(); ctx.arc(cx, cy, 17, 0, 7); ctx.fillStyle = C.white; ctx.fill();
    ctx.strokeStyle = '#62666f'; ctx.lineWidth = 2; ctx.lineCap = 'round'; ctx.beginPath();
    ctx.moveTo(cx - 5, cy - 5); ctx.lineTo(cx + 5, cy + 5); ctx.moveTo(cx + 5, cy - 5); ctx.lineTo(cx - 5, cy + 5); ctx.stroke();
    ctx.restore();
  }
  drawPad(ctx, pose) {
    const image = this.get('pave', 'f'), box = this.padBox(), from = this.zones.pad.f, t = this.p;
    if (image) {
      const k = image.width / SIZE.f.w, y = box[1] + 40 * (1 - t);
      ctx.save(); ctx.globalAlpha = Math.min(1, t * 1.3);
      ctx.save(); ctx.shadowColor = 'rgba(0,0,0,.26)'; ctx.shadowBlur = 34 * DENSITY; ctx.shadowOffsetY = 6 * DENSITY;
      ctx.beginPath(); ctx.roundRect(box[0], y, PAD.w, PAD.h, 22); ctx.fillStyle = C.white; ctx.fill(); ctx.restore();
      ctx.beginPath(); ctx.roundRect(box[0], y, PAD.w, PAD.h, 22); ctx.clip();
      ctx.drawImage(image, from[0] * k, from[1] * k, PAD.w * k, PAD.h * k, box[0], y, PAD.w, PAD.h);
      if (this.touch?.t?.padArea) {
        ctx.beginPath(); ctx.arc(this.touch.x, this.touch.y, 17, 0, 7); ctx.fillStyle = 'rgba(54,97,227,.22)'; ctx.fill();
      }
      ctx.restore();
    }
    const { x, y } = this.cursor;
    ctx.save(); ctx.globalAlpha = t;
    if (this.pulse < 1) {
      ctx.beginPath(); ctx.arc(x, y, 17 * (0.2 + 0.8 * this.pulse), 0, 7);
      ctx.strokeStyle = `rgba(54,97,227,${0.8 * (1 - this.pulse)})`; ctx.lineWidth = 2; ctx.stroke();
    }
    ctx.translate(x, y); const s = 1 - 0.14 * this.press; ctx.scale(s, s);
    ctx.beginPath(); [[0, 0], [0, 20.5], [5.2, 15.8], [8.8, 24], [12, 22.6], [8.4, 14.6], [15, 14.6]].forEach(([a, b], i) => (i ? ctx.lineTo(a, b) : ctx.moveTo(a, b)));
    ctx.closePath();
    ctx.shadowColor = 'rgba(0,0,0,.35)'; ctx.shadowBlur = 4 * DENSITY; ctx.shadowOffsetY = DENSITY;
    ctx.fillStyle = '#000'; ctx.fill(); ctx.shadowColor = 'transparent';
    ctx.lineJoin = 'round'; ctx.lineWidth = 1.6; ctx.strokeStyle = C.white; ctx.stroke();
    ctx.restore();
  }
}
