// Le gardien : un robot qui cherche tout seul comment ramener les bateaux.
//
// Il garde une archive de situations déjà vues (position des bateaux, étoiles, répartition
// de l'eau...), repart au hasard de l'une d'elles et essaie quelques gestes de plus.
// Pour chaque situation, il ne garde que le chemin le plus rapide. La simulation étant
// exacte, un chemin trouvé ici est une preuve : le niveau est faisable.

import { Sim, TICK, DT } from './sim.js';

const TPS = 1 / (DT * TICK); // ticks par seconde

/** Petit générateur aléatoire reproductible. */
export function rng(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function keyOf(sim) {
  let k = '';
  for (const b of sim.boats) k += b.home ? 'H' : `${Math.round(b.x / 0.7)},${Math.round(b.y / 0.9)},${b.vx > 0.8 ? 1 : b.vx < -0.8 ? -1 : 0};`;
  k += '|';
  for (const s of sim.stars) k += s.got ? 1 : 0;
  for (const b of sim.bells) k += b.on;
  k += '|';
  const parts = 5;
  const len = sim.n / parts;
  for (let p = 0; p < parts; p++) {
    let v = 0;
    for (let i = Math.floor(p * len); i < Math.floor((p + 1) * len); i++) v += sim.h[i];
    k += Math.round((v * 0.1) / 2.2) + ',';
  }
  return k;
}

export class Solver {
  constructor(level, { coef = 1, seed = 1, minHold = 0.5, maxHold = 1.6, night } = {}) {
    this.level = night ? { ...level, night } : level;
    this.coef = coef;
    this.rand = rng(seed);
    this.minHold = minHold;
    this.maxHold = maxHold;
    this.cells = new Map();
    this.list = [];
    this.best = null; // arrivée la plus rapide
    this.bestStars = null; // arrivée la plus rapide avec le plus d'étoiles
    this.tries = 0;
    this.add(new Sim(this.level, coef), null);
  }

  add(sim, node) {
    const key = keyOf(sim);
    const old = this.cells.get(key);
    if (old) {
      if (sim.t < old.t - 0.05) {
        old.t = sim.t;
        old.sim = sim.clone();
        old.node = node;
        old.visits *= 0.5;
      }
      return old;
    }
    const cell = { key, t: sim.t, sim: sim.clone(), node, visits: 0, got: sim.got, home: sim.boats.filter((b) => b.home).length };
    this.cells.set(key, cell);
    this.list.push(cell);
    return cell;
  }

  pick() {
    // Tournoi : on préfère les situations peu visitées et avancées.
    let best = null;
    let score = -1;
    const n = this.list.length;
    for (let k = 0; k < 6; k++) {
      const recent = this.rand() < 0.35;
      const c = this.list[recent ? n - 1 - Math.floor(this.rand() * Math.min(n, 80)) : Math.floor(this.rand() * n)];
      let s = 1 / Math.sqrt(1 + c.visits);
      s *= 1 + 0.6 * c.got + 1.2 * c.home;
      if (this.best && c.t > this.best.t && c.got <= this.best.got) s *= 0.15;
      if (this.bestStars && c.t > this.bestStars.t) s *= 0.05;
      s *= 0.5 + this.rand();
      if (s > score) { score = s; best = c; }
    }
    return best;
  }

  action(sim) {
    const r = this.rand();
    const w = sim.w;
    const live = sim.boats.filter((b) => !b.home);
    const b = live[Math.floor(this.rand() * live.length)];
    let x;
    if (r < 0.55) x = b.x + (this.rand() * 2 - 1) * 4;
    else if (r < 0.65) x = sim.ports[b.port].x + (this.rand() * 2 - 1);
    else x = this.rand() * w;
    const s = [0, 0.3, 0.6, 1, 1][Math.floor(this.rand() * 5)];
    const hold = this.minHold + this.rand() * (this.maxHold - this.minHold);
    return [Math.round(Math.min(w, Math.max(0, x)) * 10) / 10, s, Math.round(hold * TPS)];
  }

  /** Un essai : repartir d'une situation connue et enchaîner quelques gestes. */
  explore() {
    this.tries++;
    const cell = this.pick();
    cell.visits++;
    const sim = cell.sim.clone();
    let node = cell.node;
    const len = 1 + Math.floor(this.rand() * 5);
    for (let k = 0; k < len; k++) {
      const [x, s, hold] = this.action(sim);
      node = { prev: node, tick: Math.round(sim.step / TICK), x, s };
      sim.aim(x, s);
      for (let i = 0; i < hold && sim.state === 'play'; i++) sim.tick();
      if (sim.state === 'won') { this.win(sim, node); return; }
      if (sim.state !== 'play') return;
      if (this.bestStars && this.bestStars.got === sim.stars.length && sim.t > this.bestStars.t && sim.t > this.best.t) return;
      this.add(sim, node);
    }
  }

  win(sim, node) {
    const moves = [];
    for (let k = node; k; k = k.prev) moves.push([k.tick, k.x, k.s]);
    moves.reverse();
    const r = { t: sim.t, got: sim.got, moves };
    if (!this.best || r.t < this.best.t) this.best = r;
    const b = this.bestStars;
    if (!b || r.got > b.got || (r.got === b.got && r.t < b.t)) this.bestStars = r;
  }

  run(ms) {
    const end = performance.now() + ms;
    while (performance.now() < end) for (let k = 0; k < 8; k++) this.explore();
    return this;
  }
}

/** Rejoue des gestes et dit comment la nuit se termine. */
export function judge(level, moves, coef = 1) {
  const sim = new Sim(level, coef);
  let k = 0;
  let tick = 0;
  while (sim.state === 'play') {
    while (k < moves.length && moves[k][0] <= tick) { sim.aim(moves[k][1], moves[k][2]); k++; }
    sim.tick();
    tick++;
  }
  return { state: sim.state, t: sim.t, got: sim.got };
}

/** Simplifie une solution : moins de gestes, plus courts, sans rien perdre. */
export function polish(level, sol, { coef = 1, seed = 7, rounds = 400 } = {}) {
  const rand = rng(seed);
  let best = sol;
  let cost = sol.t + sol.moves.length * 0.35;
  const night = { ...level, night: Math.min(level.night, sol.t + 4) };
  for (let r = 0; r < rounds; r++) {
    const m = best.moves.map((v) => v.slice());
    const i = Math.floor(rand() * m.length);
    const op = rand();
    if (op < 0.35 && m.length > 1) m.splice(i, 1);
    else if (op < 0.6) m[i][1] = Math.round(Math.min(level.w, Math.max(0, m[i][1] + (rand() * 2 - 1) * 1.2)) * 10) / 10;
    else if (op < 0.75) m[i][2] = [0, 0.3, 0.6, 1][Math.floor(rand() * 4)];
    else {
      const d = Math.round((rand() * 2 - 1) * 14);
      for (let j = i; j < m.length; j++) m[j][0] += d;
    }
    m[0][0] = Math.max(0, m[0][0]);
    let ok = true;
    for (let j = 1; j < m.length; j++) if (m[j][0] < m[j - 1][0] + 6) ok = false;
    if (!ok) continue;
    const j = judge(night, m, coef);
    if (j.state !== 'won' || j.got < sol.got) continue;
    const c = j.t + m.length * 0.35;
    if (c < cost) { cost = c; best = { t: j.t, got: j.got, moves: m }; }
  }
  return best;
}
