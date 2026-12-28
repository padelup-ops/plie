// Les estrans du jour : un relief et quelques obstacles tirés d'une graine.
// Chaque jour publié a été vérifié à l'avance par le gardien (voir daily-data.js).

import { rng } from './solver.js';

const r5 = (v) => Math.round(v * 20) / 20;

export function seedOf(date, k = 0) {
  let h = 2166136261;
  for (const c of `estran ${date} ${k}`) { h ^= c.charCodeAt(0); h = Math.imul(h, 16777619); }
  return h >>> 0;
}

export function generate(seed, extra = {}) {
  const r = rng(seed);
  const pick = (a) => a[Math.floor(r() * a.length)];
  const span = (a, b) => a + (b - a) * r();
  const W = 16;
  const water = r5(span(2.65, 2.95));
  const g = [];
  const stars = [];
  const L = { id: `jour-${seed}`, seed, w: W, water, night: 110, stars, ground: g, ch: Math.floor(r() * 5) };

  const kind = pick(['seuil', 'pont', 'cloche', 'clapet', 'nuage', 'chateau', 'vent', 'papier', 'baleine', 'chalut']);
  const whale = kind === 'baleine';
  const shelf = kind === 'cloche';

  // Rive gauche
  g.push([0, span(5.6, 6.6)], [span(0.5, 0.8), span(4.6, 5.3)]);
  let x;
  if (shelf) {
    const h = span(3, 3.25);
    g.push([1.3, h + 0.1], [2.3, h], [2.95, 2.1]);
    L.bells = [{ x: 1.8, y: r5(h + 0.5), gate: 0 }];
    stars.push([3.1, r5(span(4, 4.6))]);
    x = 3.7;
  } else if (whale) {
    const h = span(2.6, 2.85);
    g.push([1.5, 3.7], [2.4, h + 0.2], [5, h], [6.1, h - 0.4]);
    x = 7;
  } else {
    g.push([1.45, span(2.4, 2.9)]);
    x = span(2.1, 2.4);
  }

  // Une suite de bassins et de seuils
  const n = whale ? pick([0, 1]) : shelf ? pick([1, 1, 2]) : pick([1, 2, 2, 3]);
  const right = whale ? 16 : span(13.5, 13.9);
  const basins = [];
  const sills = [];
  const room = (right - x) / (n + 1);
  for (let i = 0; i <= n; i++) {
    const a = x + (i ? 0.75 : 0);
    const b = x + room - (i < n ? 0.75 : 0);
    const d0 = span(0.8, 1.4); const d1 = span(0.8, 1.4);
    g.push([a, d0], [b, d1]);
    basins.push([a, b]);
    if (i < n) {
      const c = b + 0.75;
      const top = whale ? span(2, 2.4) : span(water + 0.1, water + (n === 1 ? 1.35 : 0.85));
      const flat = span(0.15, 0.4);
      g.push([c - flat, top - 0.05], [c + flat, top]);
      sills.push([c, top]);
      x = c;
    }
  }
  if (whale) g.push([16, span(0.4, 0.8)]);
  else g.push([right + 0.9, span(2.9, 3.4)], [15.35, span(4.6, 5.1)], [16, span(5.4, 6)]);

  // Bateau et arrivée
  const first = basins[0]; const last = basins[basins.length - 1];
  const start = whale ? 3.9 : first[0] + (shelf ? 1.1 : 0.7);
  const boat = whale ? 'baleine' : kind === 'papier' ? 'papier' : kind === 'chalut' ? 'chalut' : 'sardine';
  L.boats = [{ kind: boat, x: r5(start) }];
  L.ports = [whale ? { x: 14.7, r: 1, open: true } : { x: r5(last[1] - span(0.6, 1)) }];
  L.moon = [r5(start), 0];

  const mid = basins[Math.floor(basins.length / 2)];
  const wide = basins.reduce((a, b) => (b[1] - b[0] > a[1] - a[0] ? b : a));
  if (kind === 'pont' || (kind === 'chalut' && r() < 0.5)) {
    const c = (wide[0] + wide[1]) / 2; const w = Math.min(1.5, (wide[1] - wide[0]) * 0.5);
    const mast = boat === 'chalut' ? 1.5 : 1.25;
    L.bridges = [{ x0: r5(c - w / 2), x1: r5(c + w / 2), y: r5(water + mast - span(0.05, 0.35)) }];
    stars.push([r5(c), r5(water - 0.1)]);
  }
  if (shelf) L.bells[0].gate = r5(basins.length > 1 && r() < 0.5 ? (last[0] + 0.5) : Math.min(first[1], first[0] + 4) - 0.2);
  if (kind === 'clapet') L.valves = [{ x: r5((mid[0] + mid[1]) / 2 + (basins.length < 3 ? 0.6 : 0)), dir: 1 }];
  if (kind === 'nuage' || r() < 0.18) L.clouds = [{ x: r5(sills.length ? sills[0][0] : 8), s: 0.76, w: r5(span(3, 4.4)), h: 0.7, drift: r() < 0.6 ? r5(span(1.2, 2.6)) : 0, period: Math.round(span(11, 19)) }];
  if (kind === 'chateau') {
    const h = water + span(0.65, 0.9);
    g.splice(-3, 3, [right + 0.75, h - 0.15], [15.4, h + 0.1], [16, h + 0.9]);
    L.castles = [{ x: r5(right + 1.3) }];
  }
  if (kind === 'vent' || kind === 'papier') L.wind = { f: r5(kind === 'vent' ? -span(0.8, 1.6) : span(-0.7, 0.7)), period: Math.round(span(7, 12)) };

  // Étoiles : au-dessus des seuils, puis dans les bassins
  for (const [c, h] of sills) if (stars.length < 3) stars.push([r5(c), r5(h + span(1.05, 1.5))]);
  const spots = basins.map(([a, b]) => (a + b) / 2);
  let k = Math.floor(r() * spots.length);
  while (stars.length < 3) {
    const sx = spots[k++ % spots.length] + span(-0.8, 0.8);
    if (Math.abs(sx - start) > 1.2 && stars.every((s) => Math.abs(s[0] - sx) > 1)) stars.push([r5(sx), r5(water + span(0.5, 1.7))]);
    else if (k > 40) stars.push([r5(sx), r5(water + 0.6)]);
  }
  stars.sort((a, b) => a[0] - b[0]);
  for (const p of g) { p[0] = r5(p[0]); p[1] = r5(p[1]); }
  return { ...L, ...extra };
}
