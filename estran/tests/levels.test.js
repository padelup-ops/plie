import test from 'node:test';
import assert from 'node:assert/strict';
import { LEVELS, CHAPTERS } from '../public/js/levels.js';
import { SOLUTIONS } from '../public/js/solutions.js';
import { HULLS, Sim } from '../public/js/sim.js';
import { judge } from '../public/js/solver.js';

test('trente nuits, six par chapitre, identifiants uniques', () => {
  assert.equal(LEVELS.length, 30);
  assert.equal(new Set(LEVELS.map((l) => l.id)).size, 30);
  CHAPTERS.forEach((_, i) => assert.equal(LEVELS.filter((l) => l.ch === i).length, 6));
});

for (const l of LEVELS) {
  test(`${l.id} : la solution du gardien rejoue et ramasse tout`, () => {
    const s = SOLUTIONS[l.id];
    assert.ok(s, 'pas de solution');
    const j = judge(l, s.moves);
    assert.equal(j.state, 'won');
    assert.equal(j.got, l.stars.length);
    assert.ok(Math.abs(j.t - s.t) < 0.01);
    // La nuit laisse au joueur bien plus de temps qu'au gardien.
    assert.ok(l.night >= s.t * 2.2, `nuit de ${l.night} s pour une traversée de ${s.t} s`);
  });
}

test('chaque niveau est bien formé', () => {
  for (const l of LEVELS) {
    assert.ok(l.name.fr && l.name.en, l.id);
    if (l.hint) assert.ok(l.hint.fr && l.hint.en, l.id);
    assert.equal(l.stars.length, 3, l.id);
    assert.equal(l.ground[0][0], 0); assert.equal(l.ground.at(-1)[0], l.w);
    l.ground.forEach((p, i) => i && assert.ok(p[0] >= l.ground[i - 1][0], `${l.id} : relief désordonné`));
    for (const b of l.boats) { assert.ok(HULLS[b.kind], l.id); assert.ok(l.ports[b.port || 0], l.id); }
    const s = new Sim(l);
    for (const [x, y] of l.stars) assert.ok(y > s.groundAt(x) + 0.3, `${l.id} : étoile enterrée en ${x}`);
    for (const c of s.castles) assert.ok(s.h[c.i] < 0.01, `${l.id} : château déjà mouillé`);
    for (const b of s.bells) assert.ok(s.z[b.i] + s.h[b.i] < b.y, `${l.id} : cloche déjà sonnée`);
  }
});
