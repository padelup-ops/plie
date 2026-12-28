// Le gardien, au travail dans l'atelier sans bloquer l'image.
import { Solver, polish } from './solver.js';

onmessage = (e) => {
  const { level, ms } = e.data;
  const s = new Solver({ ...level, night: Math.min(level.night, 90) }, { seed: 3 });
  const end = performance.now() + ms;
  let found = 0;
  while (performance.now() < end) {
    s.run(200);
    if (s.bestStars && s.bestStars.got === level.stars.length) { found ||= performance.now(); if (performance.now() - found > 2500) break; }
  }
  const best = s.bestStars && polish(level, s.bestStars, { rounds: 120 });
  postMessage(best ? { t: best.t, got: best.got, moves: best.moves } : null);
};
