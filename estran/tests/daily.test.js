import test from 'node:test';
import assert from 'node:assert/strict';
import { FIRST, DAYS } from '../public/js/daily-data.js';
import { dailyLevel } from '../public/js/daily.js';
import { judge } from '../public/js/solver.js';
import { moonOn, pullOf, shiftDay } from '../public/js/moon.js';

test('au moins un an de marées prêtes', () => { assert.ok(DAYS.length >= 366, `${DAYS.length} jours`); });

test('chaque marée du jour se rejoue avec ses trois étoiles', () => {
  for (let i = 0; i < DAYS.length; i++) {
    const L = dailyLevel(shiftDay(FIRST, i));
    const j = judge(L, L.sol.moves, L.coef);
    assert.equal(j.state, 'won', L.date);
    assert.equal(j.got, 3, L.date);
    assert.ok(L.night >= L.sol.t * 2.2, `${L.date} : nuit trop courte`);
  }
});

test('hors de la période préparée, le jeu propose encore un estran faisable', () => {
  for (const d of ['2026-01-05', '2026-12-13', shiftDay(FIRST, DAYS.length), '2031-07-14']) {
    const L = dailyLevel(d);
    assert.equal(judge(L, L.sol.moves, L.coef).got, 3, d);
    assert.equal(L.date, d);
  }
});

test('la lune : phases connues et coefficients plausibles', () => {
  // nouvelle lune du 6 janvier 2000 et du 12 août 2026 (éclipse), pleine lune du 28 août 2026
  assert.ok(moonOn('2000-01-06').lit < 0.02);
  assert.ok(moonOn('2026-08-12').lit < 0.02);
  assert.ok(moonOn('2026-08-28').lit > 0.98);
  for (let i = 0; i < 800; i += 3) { const m = moonOn(shiftDay('2026-01-01', i)); assert.ok(m.coef >= 20 && m.coef <= 120); assert.ok(pullOf(m.coef) >= 0.84 && pullOf(m.coef) <= 1.16); }
});
