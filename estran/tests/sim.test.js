import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { Sim, HULLS, tri } from '../public/js/sim.js';
import { rng } from '../public/js/solver.js';

const base = {
  w: 16, night: 60, moon: [3, 0], water: 3,
  ground: [[0, 6], [1, 5], [2, 1], [7, 1], [8, 3.4], [9, 1.2], [14, 1], [15, 4], [16, 6]],
  boats: [{ kind: 'sardine', x: 3.5 }], ports: [{ x: 12.5 }], stars: [],
};
const run = (sim, sec) => { for (let i = 0; i < sec * 30 && sim.state === 'play'; i++) sim.tick(); return sim; };

test('la masse d’eau est conservée, même sous une lune qui s’agite', () => {
  const s = new Sim(base);
  const v = s.volume();
  const r = rng(4);
  for (let k = 0; k < 40; k++) { s.aim(r() * 16, r()); run(s, 1); }
  assert.ok(Math.abs(s.volume() / v - 1) < 1e-9, `écart ${s.volume() / v - 1}`);
  assert.ok(s.h.every((h) => h >= 0 && Number.isFinite(h)));
});

test('sans lune, la mer reste plate', () => {
  const s = new Sim({ ...base, boats: [] , ports: [], night: 20 });
  s.coef = 0;
  s.state = 'play';
  for (let i = 0; i < 1200; i++) { s.advance(); s.state = 'play'; }
  assert.ok(Math.max(...s.u.map(Math.abs)) < 1e-6);
});

test('au repos sous la lune, la surface prend la forme de la bosse', () => {
  const s = new Sim({ ...base, ground: [[0, 0], [16, 0]], water: 3, night: 200, ports: [{ x: 99 }] });
  s.aim(8, 1);
  run(s, 60);
  const top = s.surfaceAt(8) - s.surfaceAt(1);
  assert.ok(top > 2.4 && top < 2.75, `bosse de ${top}`);
  assert.ok(Math.abs(s.boats[0].x - 8) < 0.4, 'le bateau rejoint la lune');
});

test('même suite de gestes, même résultat au bit près', () => {
  const play = () => { const s = new Sim(base); const r = rng(9); for (let k = 0; k < 25; k++) { s.aim(r() * 16, r()); run(s, 0.7); } return s; };
  const a = play(); const b = play();
  assert.deepEqual([...a.h], [...b.h]);
  assert.equal(a.boats[0].x, b.boats[0].x);
});

test('une copie évolue comme l’original', () => {
  const s = new Sim(base); s.aim(9, 1); run(s, 2);
  const c = s.clone();
  run(s, 3); run(c, 3);
  assert.deepEqual([...s.h], [...c.h]);
  assert.equal(s.boats[0].y, c.boats[0].y);
});

test('le moteur n’utilise que des opérations identiques partout', () => {
  const code = readFileSync(new URL('../public/js/sim.js', import.meta.url), 'utf8').replace(/\/\/.*|\/\*[\s\S]*?\*\//g, '');
  const used = new Set([...code.matchAll(/Math\.(\w+)/g)].map((m) => m[1]));
  for (const f of used) assert.ok(['min', 'max', 'floor', 'round', 'abs', 'sqrt'].includes(f), `Math.${f}`);
  assert.ok(!code.includes('**') && !code.includes('Date') && !code.includes('random'));
});

test('chaque coque flotte à peu près à son tirant d’eau', () => {
  for (const kind of Object.keys(HULLS)) {
    const s = new Sim({ ...base, boats: [{ kind, x: 11.4 }], ports: [{ x: 99 }], moon: [11.4, 0] });
    run(s, 8);
    const gap = s.boats[0].y - s.surfaceAt(s.boats[0].x);
    assert.ok(Math.abs(gap) < 0.16, `${kind} : ${gap.toFixed(3)}`);
  }
});

test('le clapet ne laisse passer l’eau que dans un sens', () => {
  const flat = { ...base, ground: [[0, 0.5], [16, 0.5]], ports: [{ x: 99 }], boats: [{ kind: 'papier', x: 2 }], valves: [{ x: 8, dir: 1 }] };
  const left = (s) => s.h.slice(0, 80).reduce((a, b) => a + b, 0);
  const s = new Sim({ ...flat, water: [[0, 8, 2], [8, 16, 3.5]] });
  const l0 = left(s); run(s, 6);
  assert.ok(Math.abs(left(s) - l0) < 1e-6, 'rien ne revient en arrière');
  const q = new Sim({ ...flat, water: [[0, 8, 3.5], [8, 16, 2]] });
  const l1 = left(q); run(q, 6);
  assert.ok(left(q) < l1 - 20, 'l’eau passe dans le sens de la flèche');
});

test('la cloche ouvre sa porte, et la porte reste ouverte', () => {
  const s = new Sim({ ...base, ground: [[0, 1], [16, 1]], ports: [{ x: 99 }], bells: [{ x: 3, y: 4.4, gate: 8 }] });
  run(s, 2); assert.equal(s.walls[0].a, 0);
  s.aim(3, 1); run(s, 5);
  assert.equal(s.bells[0].on, 1); assert.equal(s.walls[0].a, 1);
  s.aim(14, 0); run(s, 4); assert.equal(s.walls[0].a, 1);
});

test('un nuage coupe la lune, un château mouillé perd la nuit, l’aube aussi', () => {
  const c = new Sim({ ...base, clouds: [{ x: 8, s: 1, w: 4, h: 0.8 }], ports: [{ x: 99 }] });
  c.aim(8, 1); run(c, 4); assert.ok(c.power < 0.01);
  const k = new Sim({ ...base, castles: [{ x: 7.9 }], ports: [{ x: 99 }] });
  k.aim(8, 1); run(k, 6); assert.equal(k.state, 'castle');
  const d = new Sim({ ...base, night: 3 }); run(d, 5); assert.equal(d.state, 'dawn');
});

test('le mât ne traverse pas un pont trop bas', () => {
  const s = new Sim({ ...base, ground: [[0, 0.5], [16, 0.5]], bridges: [{ x0: 7, x1: 9, y: 3.6 }], ports: [{ x: 99 }], water: 4 });
  s.aim(6.5, 0.35); run(s, 5); s.aim(12, 0.12); run(s, 15);
  assert.ok(s.boats[0].x < 7.4, `bateau à ${s.boats[0].x}`);
});

test('l’onde triangulaire reste entre -1 et 1', () => {
  for (let i = -50; i < 50; i++) assert.ok(Math.abs(tri(i * 0.137)) <= 1);
  assert.equal(tri(0.25), 1); assert.equal(tri(0.75), -1);
});
