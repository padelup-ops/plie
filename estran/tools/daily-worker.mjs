// Cherche, pour une date, le premier estran qui soit faisable avec ses trois étoiles sans être trop facile.
import { parentPort, workerData } from 'node:worker_threads';
import { Solver, polish } from '../public/js/solver.js';
import { Sim } from '../public/js/sim.js';
import { generate, seedOf } from '../public/js/gen.js';
import { moonOn, pullOf } from '../public/js/moon.js';
import { pack } from './pack.mjs';

const { date, ms = 2500 } = workerData;
const coef = pullOf(moonOn(date).coef);

/** Tenir la lune à distance fixe devant le bateau ne doit pas suffire. */
function tooEasy(level) {
  for (const a of [0.8, 1.6, 2.4, 3.2]) for (const f of [0.35, 0.6, 1]) {
    const s = new Sim(level, coef);
    while (s.state === 'play' && s.t < 40) {
      if (s.step % 60 === 0) {
        const b = s.boats[0]; const p = s.ports[b.port].x; const d = p - b.x;
        s.aim(Math.abs(d) < a ? p : b.x + Math.sign(d) * a, f);
      }
      s.tick();
    }
    if (s.state === 'won' && s.got === 3) return true;
  }
  return false;
}

function find() {
  for (let k = 0; k < 60; k++) {
    const level = generate(seedOf(date, k));
    let s0;
    try { s0 = new Sim(level, coef); } catch { continue; }
    if (level.stars.some(([x, y]) => y < s0.groundAt(x) + 0.35)) continue;
    if (s0.castles.some((c) => s0.h[c.i] > 0.01) || s0.bells.some((b) => s0.z[b.i] + s0.h[b.i] >= b.y)) continue;
    if (tooEasy(level)) continue;
    const s = new Solver(level, { coef, seed: 7 + k });
    const t0 = performance.now();
    while (performance.now() - t0 < ms && s.bestStars?.got !== 3) s.run(100);
    if (s.bestStars?.got !== 3) continue;
    s.run(400);
    const best = polish(level, s.bestStars, { coef, rounds: 120 });
    if (best.got !== 3 || best.t < 5 || best.t > level.night / 2.2) continue;
    return { date, k, row: [k, Math.round(best.t * 100), best.got, ...pack(best.moves)] };
  }
  return { date, k: -1 };
}
parentPort.postMessage(find());
