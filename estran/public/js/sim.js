// Estran : la simulation.
//
// L'eau suit les équations de Saint-Venant à une dimension, sur une grille décalée
// (hauteur au centre des cases, vitesse sur les faces). La lune crée une force
// horizontale : au repos, la surface prend exactement la forme d'une bosse sous elle.
// Les bateaux sont des corps rigides portés par cette surface.
//
// Rien ici ne dépend de Math.exp, sin, tanh... : seules les opérations dont le résultat
// est fixé par la norme IEEE 754 (+ − × ÷ √) sont utilisées. Une même suite de gestes
// donne donc le même résultat, au bit près, sur tous les appareils. C'est ce qui permet
// de rejouer les solutions du gardien.

export const DT = 1 / 120; // pas de temps, en secondes
export const DX = 0.1; // largeur d'une case, en unités du monde
export const TICK = 4; // pas de simulation par tick de commande (30 commandes par seconde)
const G = 10;

// La lune
export const MOON = {
  sigma: 2.3, // largeur de la bosse
  amp: 2.7, // hauteur de la bosse quand la lune est au plus bas
  speed: 9, // vitesse maximale, en unités par seconde
  dip: 2.2, // vitesse à laquelle elle descend ou remonte (force par seconde)
  pull: 1.7, // attraction directe sur les bateaux
};

// Les coques. l : longueur, d : tirant d'eau, m : hauteur du mât au-dessus de l'eau,
// drag : entraînement par le courant, sail : prise au vent, pull : sensibilité à la lune.
export const HULLS = {
  sardine: { l: 1.3, d: 0.26, m: 1.25, drag: 1.5, sail: 1, pull: 1 },
  papier: { l: 0.85, d: 0.12, m: 0.5, drag: 3, sail: 1.6, pull: 1.15 },
  chalut: { l: 1.7, d: 0.48, m: 1.5, drag: 1.1, sail: 0.5, pull: 0.85 },
  baleine: { l: 2.5, d: 0.74, m: 0.34, drag: 0.9, sail: 0, pull: 0.8 },
};

const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
const SAMPLES = 5;

// Onde triangulaire de période 1, entre -1 et 1 (à la place d'un sinus).
export function tri(t) {
  const f = t - Math.floor(t);
  return f < 0.25 ? 4 * f : f < 0.75 ? 2 - 4 * f : 4 * f - 4;
}

/** Relief du sol : points de contrôle reliés, puis adoucis pour éviter les arêtes. */
export function buildGround(level) {
  const n = Math.round(level.w / DX);
  const pts = level.ground;
  let z = new Float64Array(n);
  let k = 0;
  for (let i = 0; i < n; i++) {
    const x = (i + 0.5) * DX;
    while (k < pts.length - 2 && x > pts[k + 1][0]) k++;
    const [x0, z0] = pts[k];
    const [x1, z1] = pts[k + 1];
    const t = x1 > x0 ? clamp((x - x0) / (x1 - x0), 0, 1) : 1;
    z[i] = z0 + (z1 - z0) * t;
  }
  for (let pass = 0; pass < 2; pass++) {
    const s = new Float64Array(n);
    for (let i = 0; i < n; i++) {
      const a = z[i > 0 ? i - 1 : 0];
      const b = z[i < n - 1 ? i + 1 : n - 1];
      s[i] = 0.25 * a + 0.5 * z[i] + 0.25 * b;
    }
    z = s;
  }
  return z;
}

export class Sim {
  constructor(level, coef = 1) {
    this.level = level;
    this.n = Math.round(level.w / DX);
    this.w = level.w;
    this.coef = coef;
    this.z = buildGround(level);
    const n = this.n;
    this.h = new Float64Array(n);
    this.u = new Float64Array(n + 1);
    this.q = new Float64Array(n + 1);
    this.flow = new Float64Array(n); // force de la lune, recalculée à chaque pas
    this.t = 0;
    this.step = 0;

    const zones = Array.isArray(level.water) ? level.water : [[0, level.w, level.water]];
    for (const [a, b, lvl] of zones) {
      for (let i = 0; i < n; i++) {
        const x = (i + 0.5) * DX;
        if (x >= a && x < b) this.h[i] = Math.max(0, lvl - this.z[i]);
      }
    }

    this.mx = level.moon ? level.moon[0] : level.w / 2;
    this.ms = level.moon ? level.moon[1] : 0;
    this.tx = this.mx;
    this.ts = this.ms;
    this.shade = 1; // 1 : lune dégagée, 0 : derrière un nuage
    this.power = 0;

    // Murs : clapets (un seul sens) et portes à cloche. a : ouverture entre 0 et 1.
    this.walls = [];
    for (const v of level.valves || []) {
      this.walls.push({ kind: 'valve', f: Math.round(v.x / DX), dir: v.dir, a: 0, x: v.x });
    }
    this.bells = (level.bells || []).map((b) => {
      this.walls.push({ kind: 'gate', f: Math.round(b.gate / DX), dir: 0, a: 0, x: b.gate });
      return { x: b.x, y: b.y, on: 0, wall: this.walls.length - 1, i: clamp(Math.floor(b.x / DX), 0, n - 1) };
    });
    this.bridges = level.bridges || [];
    this.clouds = level.clouds || [];
    this.springs = (level.springs || []).map((s) => ({ i: clamp(Math.floor(s.x / DX), 0, n - 1), q: s.q }));
    this.castles = (level.castles || []).map((c) => ({ x: c.x, i: clamp(Math.floor(c.x / DX), 0, n - 1), wet: 0, gone: 0 }));
    this.wind = level.wind || null;
    this.gust = 0;

    this.boats = level.boats.map((b) => {
      const hull = HULLS[b.kind];
      const i = clamp(Math.floor(b.x / DX), 0, n - 1);
      const boat = {
        kind: b.kind, hull, port: b.port || 0,
        x: b.x, y: 0, a: 0, vx: 0, vy: 0, va: 0,
        moor: 0, home: 0, wetness: 0, hit: 0, surf: 0, rise: 0,
      };
      // Le bateau commence posé sur l'eau, ou échoué si l'eau manque.
      const float = this.z[i] + this.h[i];
      let bed = -99;
      for (let s = 0; s < SAMPLES; s++) {
        const xs = b.x + hull.l * (s / (SAMPLES - 1) - 0.5) * 0.92;
        bed = Math.max(bed, this.groundAt(xs));
      }
      boat.y = Math.max(float, bed + hull.d);
      boat.surf = this.surfaceAt(b.x);
      return boat;
    });
    this.ports = level.ports;
    this.stars = (level.stars || []).map(([x, y]) => ({ x, y, got: 0 }));
    this.got = 0;
    this.state = 'play'; // play, won, dawn, castle
    this.events = [];
  }

  /** Copie complète, pour le robot qui explore. */
  clone() {
    const c = Object.create(Sim.prototype);
    Object.assign(c, this);
    c.h = this.h.slice();
    c.u = this.u.slice();
    c.q = new Float64Array(this.n + 1);
    c.flow = new Float64Array(this.n);
    c.walls = this.walls.map((w) => ({ ...w }));
    c.bells = this.bells.map((b) => ({ ...b }));
    c.castles = this.castles.map((b) => ({ ...b }));
    c.boats = this.boats.map((b) => ({ ...b }));
    c.stars = this.stars.map((s) => ({ ...s }));
    c.events = [];
    return c;
  }

  groundAt(x) {
    const p = clamp(x / DX - 0.5, 0, this.n - 1.001);
    const i = Math.floor(p);
    const f = p - i;
    return this.z[i] * (1 - f) + this.z[i + 1] * f;
  }

  /** Niveau de la surface. Sur le sable sec, c'est le niveau du sol. */
  surfaceAt(x) {
    const p = clamp(x / DX - 0.5, 0, this.n - 1.001);
    const i = Math.floor(p);
    const f = p - i;
    const e0 = this.z[i] + this.h[i];
    const e1 = this.z[i + 1] + this.h[i + 1];
    // Au bord de l'eau, on prolonge la surface mouillée au lieu de grimper sur la roche.
    if (this.h[i] < 0.01 && this.h[i + 1] >= 0.01) return e1;
    if (this.h[i + 1] < 0.01 && this.h[i] >= 0.01) return e0;
    return e0 * (1 - f) + e1 * f;
  }

  depthAt(x) {
    return this.h[clamp(Math.floor(x / DX), 0, this.n - 1)];
  }

  currentAt(x) {
    const p = clamp(x / DX, 0, this.n - 0.001);
    const i = Math.floor(p);
    const f = p - i;
    return this.u[i] * (1 - f) + this.u[i + 1] * f;
  }

  volume() {
    let v = 0;
    for (let i = 0; i < this.n; i++) v += this.h[i];
    return v * DX;
  }

  /** Position d'un nuage, qui va et vient lentement. */
  cloudX(c, t = this.t) {
    return c.x + (c.drift || 0) * tri(t / (c.period || 20));
  }

  /** Commande : où la lune doit aller (x du monde, force entre 0 et 1). */
  aim(x, s) {
    this.tx = clamp(x, 0, this.w);
    this.ts = clamp(s, 0, 1);
  }

  /** Un tick de commande : TICK pas de simulation. */
  tick() {
    for (let k = 0; k < TICK && this.state === 'play'; k++) this.advance();
  }

  advance() {
    const { n, z, h, u, q } = this;
    this.step++;
    if (this.state === 'play') this.t = this.step * DT; // l'heure s'arrête avec la partie, pas la mer

    // --- Lune ---
    const mv = MOON.speed * DT;
    const ms = MOON.dip * DT;
    // Elle ralentit en approchant de sa cible : pas de secousse.
    this.mx += clamp((this.tx - this.mx) * 0.09, -mv, mv);
    this.ms += clamp((this.ts - this.ms) * 0.09, -ms, ms);
    let clear = 1;
    for (const c of this.clouds) {
      const cx = this.cloudX(c);
      const dx = (this.mx - cx) / (c.w * 0.5);
      const dy = (this.ms - c.s) / (c.h * 0.5);
      const r = dx * dx * dx * dx + dy * dy * dy * dy;
      clear = Math.min(clear, clamp((r - 0.6) * 2, 0, 1));
    }
    this.shade += clamp(clear - this.shade, -4 * DT, 4 * DT);
    // Même au plus haut, la lune tire encore un tout petit peu.
    this.power = (0.04 + 0.96 * this.ms) * this.shade * this.coef;
    const amp = MOON.amp * this.power;

    // --- Vannes ---
    for (const wl of this.walls) {
      const f = wl.f;
      let want;
      if (wl.kind === 'valve') {
        const el = z[f - 1] + h[f - 1];
        const er = z[f] + h[f];
        want = (el - er) * wl.dir > 0.03 ? 1 : 0;
        // Une coque en travers empêche le clapet de se refermer.
        for (const b of this.boats) {
          if (!b.home && Math.abs(b.x - wl.x) < b.hull.l * 0.55 && wl.a > 0.3) want = 1;
        }
      } else {
        want = wl.on ? 1 : 0;
      }
      wl.a += clamp(want - wl.a, -3 * DT, 3 * DT);
    }

    // --- Vitesses ---
    const kd = 0.22;
    const inv = 1 / MOON.sigma;
    let prev = 0; // ancienne vitesse de la face de gauche
    for (let f = 1; f < n; f++) {
      const zl = z[f - 1];
      const zr = z[f];
      const zf = zl > zr ? zl : zr;
      let a = zl + h[f - 1];
      let b = zr + h[f];
      if (a < zf) a = zf;
      if (b < zf) b = zf;
      const old = u[f];
      if (a - zf < 1e-4 && b - zf < 1e-4) {
        u[f] = 0;
        prev = old;
        continue;
      }
      const r = (f * DX - this.mx) * inv;
      const r2 = 1 + r * r;
      const pull = (-4 * r * inv * amp * G) / (r2 * r2 * r2);
      const next = u[f + 1];
      const adv = old > 0 ? (old * (old - prev)) / DX : (old * (next - old)) / DX;
      const hf = old > 0 ? a - zf : old < 0 ? b - zf : (a > b ? a : b) - zf;
      const visc = (0.03 * (prev - 2 * old + next)) / (DX * DX);
      let v = old + DT * ((-G * (b - a)) / DX + pull - adv + visc);
      v /= 1 + DT * (kd + (0.035 * (old < 0 ? -old : old)) / (hf > 0.04 ? hf : 0.04));
      u[f] = v > 5.4 ? 5.4 : v < -5.4 ? -5.4 : v;
      prev = old;
    }
    for (const wl of this.walls) {
      const f = wl.f;
      if (wl.a <= 0) u[f] = 0;
      else if (wl.kind === 'valve' && u[f] * wl.dir < 0) u[f] = 0;
      else u[f] *= wl.a;
    }
    u[0] = 0;
    u[n] = 0;

    // --- Débits, avec limite : une case ne peut pas donner plus d'eau qu'elle n'en a ---
    for (let f = 1; f < n; f++) {
      const v = u[f];
      if (v === 0) { q[f] = 0; continue; }
      const zf = z[f - 1] > z[f] ? z[f - 1] : z[f];
      const d = v > 0 ? z[f - 1] + h[f - 1] - zf : z[f] + h[f] - zf;
      q[f] = d > 0 ? v * d : 0;
    }
    q[0] = 0;
    q[n] = 0;
    const lam = DT / DX;
    for (let i = 0; i < n; i++) {
      const out = (q[i + 1] > 0 ? q[i + 1] : 0) - (q[i] < 0 ? q[i] : 0);
      if (out * lam > h[i]) {
        const s = h[i] / (out * lam);
        if (q[i + 1] > 0) q[i + 1] *= s;
        if (q[i] < 0) q[i] *= s;
      }
    }
    for (let i = 0; i < n; i++) {
      const v = h[i] + lam * (q[i] - q[i + 1]);
      h[i] = v > 0 ? v : 0;
    }
    for (const s of this.springs) h[s.i] = Math.max(0, h[s.i] + (s.q * DT) / DX);

    // --- Vent ---
    if (this.wind) this.gust = this.wind.f * (this.wind.period ? 0.5 + 0.5 * tri(this.t / this.wind.period) : 1);

    for (const b of this.boats) if (!b.home) this.moveBoat(b);

    // --- Cloches ---
    for (const b of this.bells) {
      if (!b.on && this.h[b.i] > 0.05 && this.z[b.i] + this.h[b.i] >= b.y) {
        b.on = 1;
        this.walls[b.wall].on = 1;
        this.events.push({ type: 'bell', x: b.x });
      }
    }
    // --- Châteaux de sable ---
    for (const c of this.castles) {
      if (c.gone) continue;
      c.wet = clamp(c.wet + (this.h[c.i] > 0.1 ? 2.2 : -0.6) * DT, 0, 1);
      if (c.wet >= 1) {
        c.gone = 1;
        this.state = 'castle';
        this.events.push({ type: 'castle', x: c.x });
      }
    }

    if (this.state === 'play') {
      if (this.boats.every((b) => b.home)) {
        this.state = 'won';
        this.events.push({ type: 'won' });
      } else if (this.t >= this.level.night) {
        this.state = 'dawn';
        this.events.push({ type: 'dawn' });
      }
    }
  }

  moveBoat(b) {
    const hull = b.hull;
    const a = b.a;
    // sinus et cosinus par développement limité : l'angle reste petit
    const a2 = a * a;
    const sn = a * (1 - a2 / 6 + (a2 * a2) / 120);
    const cs = 1 - a2 / 2 + (a2 * a2) / 24;
    let fx = 0;
    let fy = -G;
    let tq = 0;
    let wet = 0;
    let slope = 0;
    let cur = 0;
    let touch = 0;
    // Vitesse verticale de la surface sous le bateau : l'amortissement est relatif à l'eau.
    const here = this.surfaceAt(b.x);
    const rise = clamp((here - b.surf) / DT, -4, 4);
    b.surf = here;
    b.rise += (rise - b.rise) * 0.1;

    for (let s = 0; s < SAMPLES; s++) {
      const lx = hull.l * (s / (SAMPLES - 1) - 0.5) * 0.92;
      // L'avant et l'arrière de la coque remontent un peu.
      const e = (2 * s) / (SAMPLES - 1) - 1;
      const ly = -hull.d * (1 - 0.35 * e * e);
      const rx = lx * cs - ly * sn;
      const ry = lx * sn + ly * cs;
      const px = b.x + rx;
      const py = b.y + ry;
      const vx = b.vx - b.va * ry;
      const vy = b.vy + b.va * rx;

      const i = clamp(Math.floor(px / DX), 0, this.n - 1);
      if (this.h[i] > 0.015) {
        const sub = this.surfaceAt(px) - py;
        if (sub > 0) {
          const k = clamp(sub / hull.d, 0, 2.6);
          const lift = (G / SAMPLES) * (k / (1 - 0.35 * e * e)) * 0.98;
          const uw = this.currentAt(px);
          const damp = 1.5 * Math.min(1, k) * (b.rise - vy);
          fy += lift + damp;
          tq += rx * (lift + damp);
          const w1 = Math.min(1, k) / SAMPLES;
          wet += w1;
          cur += uw * w1;
          const j0 = clamp(i - 2, 0, this.n - 1);
          const j1 = clamp(i + 2, 0, this.n - 1);
          if (this.h[j0] > 0.015 && this.h[j1] > 0.015) {
            slope += (w1 * (this.z[j1] + this.h[j1] - this.z[j0] - this.h[j0])) / ((j1 - j0) * DX);
          }
        }
      }

      // Contact avec le sol
      const g = this.groundAt(px);
      if (py < g) {
        const gs = (this.groundAt(px + 0.1) - this.groundAt(px - 0.1)) / 0.2;
        const il = 1 / Math.sqrt(1 + gs * gs);
        const nx = -gs * il;
        const ny = il;
        const pen = Math.min((g - py) * il, 0.3);
        const vn = vx * nx + vy * ny;
        const f = Math.max(0, 900 * pen - 14 * vn);
        const vt = vx * ny - vy * nx;
        const fr = clamp(-vt * 6, -0.45 * f, 0.45 * f);
        const cx = f * nx + fr * ny;
        const cy = f * ny - fr * nx;
        fx += cx / SAMPLES * 2;
        fy += cy / SAMPLES * 2;
        tq += ((rx * cy - ry * cx) / SAMPLES) * 2;
        touch = Math.max(touch, -vn);
      }
    }

    // Le mât sous les ponts
    if (this.bridges.length) {
      const rx = -hull.m * sn;
      const ry = hull.m * cs;
      const px = b.x + rx;
      const py = b.y + ry;
      for (const br of this.bridges) {
        if (px > br.x0 && px < br.x1 && py > br.y) {
          const dl = px - br.x0;
          const dr = br.x1 - px;
          const dd = py - br.y;
          let nx = 0;
          let ny = 0;
          let pen;
          if (dd < dl && dd < dr) { ny = -1; pen = dd; }
          else if (dl < dr) { nx = -1; pen = dl; }
          else { nx = 1; pen = dr; }
          pen = Math.min(pen, 0.3);
          const vn = (b.vx - b.va * ry) * nx + (b.vy + b.va * rx) * ny;
          const f = Math.max(0, 420 * pen - 12 * vn);
          fx += f * nx;
          fy += f * ny;
          tq += (rx * f * ny - ry * f * nx) * 0.25;
          touch = Math.max(touch, -vn);
        }
      }
    }

    // Vannes fermées et bords du monde
    const half = hull.l * 0.5;
    for (const wl of this.walls) {
      if (wl.a > 0.55) continue;
      const d = b.x - wl.x;
      const pen = half - (d < 0 ? -d : d);
      if (pen > 0) {
        const s = d < 0 ? -1 : 1;
        fx += s * Math.max(0, 260 * Math.min(pen, 0.4) - 12 * b.vx * s);
      }
    }
    if (b.x < half) fx += 260 * (half - b.x) - 12 * Math.min(0, b.vx);
    if (b.x > this.w - half) fx -= 260 * (b.x - this.w + half) + 12 * Math.max(0, b.vx);

    if (wet > 0) {
      const r = (b.x - this.mx) / MOON.sigma;
      const r2 = 1 + r * r;
      const field = (-4 * r * MOON.amp * this.power * G) / (MOON.sigma * r2 * r2 * r2);
      fx += wet * field - G * slope;
      fx += hull.drag * (cur - wet * b.vx);
      // La lune attire aussi le bateau lui-même, de loin comme de près.
      const d = this.mx - b.x;
      const far = 1 / (1 + (d * d) / 40);
      fx += wet * MOON.pull * hull.pull * this.power * clamp(d / 1.1, -1, 1) * far;
      fx += wet * this.gust * hull.sail;
    }

    tq -= a * hull.l * 3.2 * wet;
    const inertia = (hull.l * hull.l) / 9;
    b.vx += fx * DT;
    b.vy += fy * DT;
    b.va += (tq / inertia) * DT;
    b.va *= 1 - 2.4 * DT;
    b.vx = clamp(b.vx, -6, 6);
    b.vy = clamp(b.vy, -9, 9);
    b.va = clamp(b.va, -6, 6);
    b.x += b.vx * DT;
    b.y += b.vy * DT;
    b.a = clamp(b.a + b.va * DT, -0.9, 0.9);
    b.wetness = wet;
    if (touch > 1.4 && this.t - b.hit > 0.25) {
      b.hit = this.t;
      this.events.push({ type: 'bump', x: b.x, v: touch });
    }

    // Étoiles tombées
    for (const st of this.stars) {
      if (st.got) continue;
      const dx = (b.x - st.x) / (half + 0.3);
      const dy = (b.y + 0.35 - st.y) / 0.8;
      if (dx * dx + dy * dy < 1) {
        st.got = this.t;
        this.got++;
        this.events.push({ type: 'star', x: st.x, y: st.y, i: this.stars.indexOf(st), n: this.got });
      }
    }

    // Arrivée au port : rester presque immobile devant la bouée
    const p = this.ports[b.port];
    const inside = Math.abs(b.x - p.x) < (p.r || 0.7) && wet > 0.35;
    if (p.open) {
      if (inside) { b.home = this.t; this.events.push({ type: 'home', x: b.x, kind: b.kind }); }
    } else {
      const slow = Math.abs(b.vx) < 0.75;
      b.moor = clamp(b.moor + (inside && slow ? 1.25 : -2) * DT, 0, 1);
      if (b.moor >= 1) {
        b.home = this.t;
        this.events.push({ type: 'home', x: b.x, kind: b.kind });
      }
    }
  }
}

/** Rejoue une liste de gestes [tick, x, force] et rend l'état final. */
export function replay(level, moves, coef = 1, onTick) {
  const sim = new Sim(level, coef);
  let k = 0;
  let tick = 0;
  while (sim.state === 'play') {
    while (k < moves.length && moves[k][0] <= tick) {
      sim.aim(moves[k][1], moves[k][2]);
      k++;
    }
    sim.tick();
    tick++;
    if (onTick) onTick(sim, tick);
  }
  return sim;
}
