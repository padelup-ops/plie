// Les disques à mettre de chaque côté de la barre : le compte est juste, du plus lourd au plus léger.
import test from 'node:test';
import assert from 'node:assert/strict';
import { PLATES, platesFor } from '../public/js/core/plates.js';

const side = r => r.perSide.map(p => [p.kg, p.n]);
const loaded = r => r.perSide.reduce((kg, p) => kg + p.kg * p.n, 0);

test('disques : du plus lourd au plus léger, chacun avec sa couleur', () => {
  assert.deepEqual(PLATES.map(p => p.kg), [25, 20, 15, 10, 5, 2.5, 1.25]);
  assert.equal(new Set(PLATES.map(p => p.color)).size, PLATES.length, 'une couleur par disque');
  for (const p of PLATES) assert.ok(typeof p.color === 'string' && p.color.length > 0);
});

test('platesFor : les charges courantes', () => {
  assert.deepEqual(platesFor(20), { perSide: [], rest: 0 }, 'barre à vide');
  assert.deepEqual(side(platesFor(60)), [[20, 1]]);
  assert.deepEqual(side(platesFor(100)), [[25, 1], [15, 1]]);
  assert.deepEqual(side(platesFor(40)), [[10, 1]]);
  assert.deepEqual(side(platesFor(22.5)), [[1.25, 1]]);
  assert.deepEqual(side(platesFor(62.5)), [[20, 1], [1.25, 1]]);
  assert.deepEqual(side(platesFor(142.5)), [[25, 2], [10, 1], [1.25, 1]]);
  assert.deepEqual(side(platesFor(180)), [[25, 3], [5, 1]]);
  assert.deepEqual(side(platesFor(220)), [[25, 4]]);
  // Chaque ligne porte le poids, la couleur et le nombre de disques.
  assert.deepEqual(platesFor(100).perSide, [{ kg: 25, color: 'red', n: 1 }, { kg: 15, color: 'yellow', n: 1 }]);
  for (const total of [60, 100, 142.5, 180]) assert.equal(platesFor(total).rest, 0, `${total} kg tombe juste`);
});

test('platesFor : une autre barre', () => {
  assert.deepEqual(side(platesFor(35, 15)), [[10, 1]]);
  assert.deepEqual(side(platesFor(30, 10)), [[10, 1]]);
  assert.deepEqual(platesFor(15, 15), { perSide: [], rest: 0 });
  assert.equal(platesFor(12, 15), null);
});

test('platesFor : sous le poids de la barre, pas de réponse', () => {
  for (const total of [19.99, 19, 10, 0, -40, NaN, undefined, null]) {
    assert.equal(platesFor(total), null, `charge ${total}`);
  }
});

test('platesFor : une charge qu\'on ne peut pas faire exactement dit ce qui manque', () => {
  // 61 kg : 20 kg par côté, il reste 1 kg impossible à charger (le plus petit disque fait 1,25 kg).
  const r = platesFor(61);
  assert.deepEqual(side(r), [[20, 1]]);
  assert.equal(r.rest, 1);
  assert.deepEqual(platesFor(21), { perSide: [], rest: 1 });
  assert.equal(platesFor(22).rest, 2);
  const odd = platesFor(63.5);   // 21,75 par côté : 20 + 1,25, reste 0,5 par côté
  assert.deepEqual(side(odd), [[20, 1], [1.25, 1]]);
  assert.equal(odd.rest, 1);
  // Ce qui est chargé ne dépasse jamais la charge demandée.
  for (let total = 20; total <= 120; total += 0.1) {
    const t = Math.round(total * 10) / 10;
    const out = platesFor(t);
    assert.ok(20 + 2 * loaded(out) <= t + 1e-9, `${t} kg : trop chargé`);
    assert.ok(out.rest >= 0 && out.rest < 2.5, `${t} kg : reste ${out.rest}`);
    assert.ok(Math.abs(20 + 2 * loaded(out) + out.rest - t) < 1e-6, `${t} kg : le compte n'y est pas`);
  }
});

test('platesFor : tout multiple de 2,5 kg se charge exactement, sans disque en double', () => {
  for (let total = 20; total <= 400; total += 2.5) {
    const out = platesFor(total);
    assert.equal(out.rest, 0, `${total} kg : reste ${out.rest}`);
    assert.equal(20 + 2 * loaded(out), total, `${total} kg`);
    const kgs = out.perSide.map(p => p.kg);
    assert.deepEqual(kgs, [...kgs].sort((a, b) => b - a), `${total} kg : du plus lourd au plus léger`);
    assert.equal(new Set(kgs).size, kgs.length, `${total} kg : une ligne par disque`);
    for (const p of out.perSide) {
      assert.ok(Number.isInteger(p.n) && p.n >= 1, `${total} kg : ${p.n} disques de ${p.kg}`);
      assert.equal(p.color, PLATES.find(x => x.kg === p.kg).color);
      // Seul le plus gros disque se répète : deux 10 feraient un 20, deux 5 un 10…
      if (p.kg !== 25) assert.equal(p.n, 1, `${total} kg : ${p.n} disques de ${p.kg} kg`);
    }
  }
});
