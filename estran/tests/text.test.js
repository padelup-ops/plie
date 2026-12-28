import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { encode, decode, toLevel, blankDesign } from '../public/js/code.js';
import { moonOn, pullOf, shiftDay } from '../public/js/moon.js';
import { Sim } from '../public/js/sim.js';

globalThis.navigator ??= { language: 'fr' };
const { KEYS } = await import('../public/js/i18n.js');

test('français et anglais ont les mêmes textes', () => {
  const shape = (o) => (typeof o === 'object' && !Array.isArray(o) ? Object.fromEntries(Object.entries(o).map(([k, v]) => [k, shape(v)])) : Array.isArray(o) ? o.length : typeof o);
  assert.deepEqual(shape(KEYS.en), shape(KEYS.fr));
});

test('chaque texte demandé par la page existe', () => {
  const html = readFileSync(new URL('../public/index.html', import.meta.url), 'utf8');
  for (const [, k] of html.matchAll(/data-(?:t|label)="([^"]+)"/g)) assert.equal(typeof KEYS.fr[k], 'string', k);
});

test('un code de l’atelier survit à l’aller-retour', () => {
  const d = blankDesign();
  d.bridges.push({ x: 8, y: 4 }); d.clouds.push({ x: 5, s: 0.7 }); d.valves.push({ x: 9, dir: -1 }); d.castles.push({ x: 15 });
  const code = encode(d);
  const e = decode(`Voici mon estran :\n${code}\n`);
  assert.ok(e); assert.equal(encode(e), code);
  assert.ok(code.length < 110, `code de ${code.length} signes`);
  assert.ok(new Sim(toLevel(e)).volume() > 0);
});

test('un code abîmé est refusé sans erreur', () => {
  const code = encode(blankDesign());
  assert.equal(decode(''), null); assert.equal(decode('ESTRAN-'), null); assert.equal(decode('bonjour'), null);
  for (let i = 8; i < code.length; i += 3) { const c = code[i] === 'A' ? 'B' : 'A'; const bad = code.slice(0, i) + c + code.slice(i + 1); const d = decode(bad); if (d) assert.doesNotThrow(() => new Sim(toLevel(d))); }
  assert.equal(decode(code.slice(0, -6)), null);
});

test('la lune : phases et marées connues', () => {
  assert.ok(moonOn('2015-03-20').lit < 0.02, 'nouvelle lune de l’éclipse de mars 2015');
  assert.ok(moonOn('2015-09-28').lit > 0.98, 'pleine lune de l’éclipse de septembre 2015');
  assert.ok(moonOn('2015-03-21').coef >= 110, 'marée du siècle');
  assert.ok(moonOn('2026-08-08').coef < 60, 'mortes-eaux');
  assert.ok(pullOf(20) < 1 && pullOf(120) > 1);
  assert.equal(shiftDay('2026-12-31', 1), '2027-01-01');
});
