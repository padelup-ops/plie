// Suivi des personnes entre deux détections.
//
// Le détecteur de pose ne passe que quelques fois par seconde (toutes les 90 à 420 ms). Entre deux
// passages, les cadres restaient figés dans l'image : dès qu'on tournait le téléphone, ils glissaient
// à côté de la personne, puis sautaient à la détection suivante. Ce module corrige trois choses :
//
//  1. Ancrage par le gyroscope : à chaque détection, la position d'une personne est convertie en
//     direction dans la pièce. À chaque image, on la reprojette avec l'orientation du moment : le cadre
//     reste sur la personne pendant qu'on tourne le téléphone.
//  2. Lissage : un filtre « One Euro » par personne enlève le tremblement des détections sans
//     ajouter de retard quand la personne bouge vite.
//  3. Identité stable : une personne garde le même numéro d'une détection à l'autre, ce qui permet
//     d'avoir un filtre par personne et de prolonger son mouvement entre deux détections.
//
// Module pur (ni DOM ni capteurs) : testé dans tests/tracks.test.js.

// Filtre One Euro — Casiez, Roussel & Vogel, CHI 2012. Écrit d'après la référence
// github.com/casiez/OneEuroFilter (BSD-3-Clause).
const alphaFor = (cutoff, dt) => { const tau = 1 / (2 * Math.PI * cutoff); return 1 / (1 + tau / dt); };
export class OneEuro {
  constructor(minCutoff = 1.2, beta = 15, dCutoff = 1) {
    this.minCutoff = minCutoff; this.beta = beta; this.dCutoff = dCutoff;
    this.x = null; this.dx = 0; this.t = 0;
  }
  // x : mesure, t : instant en secondes. Retourne la valeur lissée.
  filter(x, t) {
    if (this.x === null) { this.x = x; this.dx = 0; this.t = t; return x; }
    const dt = Math.max(1e-3, t - this.t);
    const dRaw = (x - this.x) / dt;
    this.dx += alphaFor(this.dCutoff, dt) * (dRaw - this.dx);
    const a = alphaFor(this.minCutoff + this.beta * Math.abs(this.dx), dt);
    this.x += a * (x - this.x); this.t = t;
    return this.x;
  }
}

const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
export const IDENTITY = { fwd: [0, 1, 0], right: [1, 0, 0], up: [0, 0, 1] };

// Pixel vidéo -> direction dans la pièce. cam = { vw, vh, fv, basis } ; fv : focale en pixels vidéo.
export function dirOf(x, y, cam) {
  const { fwd, right, up } = cam.basis, a = (x - cam.vw / 2) / cam.fv, b = -(y - cam.vh / 2) / cam.fv;
  const d = [fwd[0] + right[0] * a + up[0] * b, fwd[1] + right[1] * a + up[1] * b, fwd[2] + right[2] * a + up[2] * b];
  const n = Math.hypot(d[0], d[1], d[2]);
  return [d[0] / n, d[1] / n, d[2] / n];
}
// Direction dans la pièce -> pixel vidéo (null si derrière la caméra).
export function pixelOf(d, cam) {
  const z = dot(d, cam.basis.fwd);
  if (z < 0.05) return null;
  return { x: cam.vw / 2 + (dot(d, cam.basis.right) / z) * cam.fv, y: cam.vh / 2 - (dot(d, cam.basis.up) / z) * cam.fv };
}

const center = (p) => ({ x: (p.torso.x0 + p.torso.x1) / 2, y: (p.torso.y0 + p.torso.y1) / 2 });
function shifted(p, dx, dy, id) {
  const mv = (b) => ({ x0: b.x0 + dx, y0: b.y0 + dy, x1: b.x1 + dx, y1: b.y1 + dy });
  return { ...p, id, head: { x: p.head.x + dx, y: p.head.y + dy, r: p.head.r }, torso: mv(p.torso), legs: p.legs ? mv(p.legs) : null, box: mv(p.box) };
}

const LOST_MS = 650;      // une personne non revue disparaît après ce délai
const PREDICT_MS = 300;   // on ne prolonge pas un mouvement au-delà
const STILL = 0.04;      // vitesse (largeurs d'image par seconde) sous laquelle on considère la personne immobile
const PREDICT_GAIN = 0.7; // prudence : mieux vaut un cadre un peu en retard qu'un cadre qui dépasse

export class PersonTracker {
  constructor() { this.tracks = []; this.nextId = 1; }

  // À chaque détection. persons : sortie du détecteur (pixels vidéo), t : instant (ms).
  update(persons, t, cam) {
    const free = new Set(this.tracks);
    const pairs = [];
    for (const p of persons) {
      const c = center(p), reach = Math.max(p.torso.x1 - p.torso.x0, p.torso.y1 - p.torso.y0) * 1.1 + 12;
      for (const tr of this.tracks) {
        const q = pixelOf(tr.dir, cam);
        if (!q) continue;
        const d = Math.hypot(q.x - c.x, q.y - c.y);
        if (d <= reach) pairs.push({ p, tr, d });
      }
    }
    pairs.sort((a, b) => a.d - b.d);
    const done = new Set();
    for (const { p, tr } of pairs) {
      if (done.has(p) || !free.has(tr)) continue;
      done.add(p); free.delete(tr); this._feed(tr, p, t, cam);
    }
    for (const p of persons) {
      if (done.has(p)) continue;
      const tr = { id: this.nextId++, fa: new OneEuro(), fb: new OneEuro(), va: 0, vb: 0 };
      this.tracks.push(tr); this._feed(tr, p, t, cam);
    }
    this.tracks = this.tracks.filter((tr) => t - tr.seen <= LOST_MS);
  }

  _feed(tr, p, t, cam) {
    const c = center(p), d = dirOf(c.x, c.y, cam);
    // Lissage sur deux angles dans la pièce (cap et élévation), exprimés en « largeurs d'image ».
    const k = cam.fv / Math.max(cam.vw, cam.vh);
    const a0 = Math.atan2(d[0], d[1]), b0 = Math.asin(Math.max(-1, Math.min(1, d[2])));
    // le cap est déroulé autour de la dernière valeur pour passer ±180° sans saut
    let a = a0;
    if (tr.a !== undefined) a = tr.a + Math.atan2(Math.sin(a0 - tr.a), Math.cos(a0 - tr.a));
    tr.a = a;
    const fa = tr.fa.filter(a * k, t / 1000) / k, fb = tr.fb.filter(b0 * k, t / 1000) / k;
    // vitesses angulaires lissées (rad/s) ; en dessous du seuil c'est du bruit de mesure, pas un déplacement
    tr.va = Math.abs(tr.fa.dx) > STILL ? tr.fa.dx / k : 0; tr.vb = Math.abs(tr.fb.dx) > STILL ? tr.fb.dx / k : 0;
    tr.fa0 = fa; tr.fb0 = fb;
    tr.dir = [Math.sin(fa) * Math.cos(fb), Math.cos(fa) * Math.cos(fb), Math.sin(fb)];
    tr.person = p; tr.c = c; tr.seen = t;
  }

  // À chaque image : les personnes replacées pour l'instant t et l'orientation courante.
  current(t, cam) {
    const out = [];
    for (const tr of this.tracks) {
      const lead = Math.min(PREDICT_MS, Math.max(0, t - tr.seen)) / 1000 * PREDICT_GAIN;
      const a = tr.fa0 + tr.va * lead, b = tr.fb0 + tr.vb * lead;
      const q = pixelOf([Math.sin(a) * Math.cos(b), Math.cos(a) * Math.cos(b), Math.sin(b)], cam);
      if (!q) continue;
      out.push(shifted(tr.person, q.x - tr.c.x, q.y - tr.c.y, tr.id));
    }
    return out;
  }
}
