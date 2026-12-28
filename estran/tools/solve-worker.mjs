import { parentPort, workerData } from 'node:worker_threads';
import { Solver, polish } from '../public/js/solver.js';

const { level, coef = 1, ms = 6000, seed = 1, polishRounds = 0, opts = {}, stopOnStars = false } = workerData;
const s = new Solver(level, { coef, seed, ...opts });
const t0 = performance.now();
let first = null;
let firstStars = null;
const all = (level.stars || []).length;
while (performance.now() - t0 < ms) {
  s.run(150);
  if (!first && s.best) first = s.tries;
  if (!firstStars && s.bestStars?.got === all) firstStars = s.tries;
  if (stopOnStars && firstStars) break;
}
let best = s.best;
let stars = s.bestStars;
if (polishRounds && best) {
  stars = polish(level, stars, { coef, rounds: polishRounds });
  if (best.got === stars.got && best.t < stars.t) stars = best;
}
parentPort.postMessage({ id: level.id, tries: s.tries, cells: s.cells.size, first, firstStars, best, stars });
