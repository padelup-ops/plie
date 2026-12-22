// Ce que l'iPhone envoie à la montre : le radar du jeu, réduit à quelques nombres.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { packet, feed, pulse, idle, watch } from '../public/js/watch.js';

const thing = (type, yaw, dist, extra = {}) => ({ type, yaw, dist, ...extra });

test('paquet : angles relatifs au regard, distances de 0 à 100, vie en pourcentage', () => {
  const p = packet({
    mode: 'solo', viewYaw: Math.PI / 2, range: 10, hp: 45, hpMax: 90, score: 350, label: '4',
    things: [thing('drone', Math.PI / 2, 5), thing('crawler', Math.PI, 2.5), thing('boss', 0, 20, { charge: 0.4 })],
  });
  assert.equal(p.v, 1); assert.equal(p.s, 'game'); assert.equal(p.m, 'solo');
  assert.equal(p.hp, 50); assert.equal(p.sc, '350'); assert.equal(p.t, -1); assert.equal(p.l, '4'); assert.equal(p.a, 1);
  // les plus proches d'abord : la chenille à droite (90°), le drone droit devant, le boss à gauche, au bord, qui charge
  assert.deepEqual(p.b, [[90, 25, 1, 0], [0, 50, 0, 0], [-90, 100, 3, 1]]);
});

test('paquet : l’angle reste entre -180 et 180, même après plusieurs tours', () => {
  const p = packet({ viewYaw: 7 * Math.PI, things: [thing('drone', -5 * Math.PI + 0.1, 3), thing('swarm', 0.2 - 9 * Math.PI, 3)] });
  for (const [a] of p.b) assert.ok(a >= -180 && a <= 180, String(a));
  assert.deepEqual(p.b.map((x) => x[0]), [6, 11]);
});

test('paquet : 24 points au plus, les plus proches ; ce qui n’est pas un ennemi connu est ignoré', () => {
  const things = Array.from({ length: 40 }, (_, i) => thing('swarm', i * 0.1, 40 - i));
  things.push(thing('inconnu', 0, 0.1), thing('drone', NaN, 1), null);
  const p = packet({ things });
  assert.equal(p.b.length, 24);
  assert.equal(p.b[0][1], Math.round(1 / 11 * 100));
  assert.ok(p.b.every((x) => x[2] === 2));
});

test('paquet : contre la montre et duel (temps restant arrondi vers le haut, pas de points)', () => {
  const rush = packet({ mode: 'rush', left: 12.2, hp: 100, hpMax: 100, score: 1250 });
  assert.equal(rush.t, 13); assert.equal(rush.m, 'rush');
  const duel = packet({ mode: 'versus', left: 0, hp: 0, hpMax: 100, score: '3', alive: false });
  assert.deepEqual([duel.t, duel.hp, duel.a, duel.b.length], [0, 0, 0, 0]);
  assert.equal(JSON.parse(JSON.stringify(duel)).sc, '3');
});

test('sans montre ouverte, rien ne part et rien ne plante (web, Android, montre au repos)', () => {
  assert.equal(watch.reachable, false);
  let built = 0;
  assert.equal(feed(() => { built++; return {}; }, 1000), false);
  assert.equal(built, 0, 'le paquet n’est même pas construit');
  assert.doesNotThrow(() => { pulse('hit'); idle(); });
});

test('montre ouverte : cinq envois par seconde au plus, en JSON', () => {
  const sent = [];
  globalThis.window = { Capacitor: { nativePromise: (plugin, method, opts) => { sent.push([plugin, method, opts]); return Promise.resolve({}); } } };
  watch.reachable = true; watch.supported = true; watch.installed = true;
  try {
    const make = () => packet({ things: [thing('drone', 0, 3)], hp: 80, hpMax: 100, score: 10 });
    assert.equal(feed(make, 5000), true);
    assert.equal(feed(make, 5100), false, 'trop tôt');
    assert.equal(feed(make, 5200), true);
    pulse('hit'); idle();
    assert.deepEqual(sent.map((x) => x[1]), ['update', 'update', 'event', 'idle']);
    assert.ok(sent.every((x) => x[0] === 'LumenWatch'));
    assert.deepEqual(JSON.parse(sent[0][2].p).b, [[0, 27, 0, 0]]);
    assert.deepEqual(sent[2][2], { name: 'hit' });
  } finally { watch.reachable = false; watch.supported = false; watch.installed = false; delete globalThis.window; }
});
