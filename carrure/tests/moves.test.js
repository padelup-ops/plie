// Les gestes dessinés : chaque exercice a le sien, et chaque fichier se lit en entier.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { EXERCISES } from '../public/js/data/exercises.js';
import { MOVES } from '../public/js/data/moves.js';
import { readMove } from '../public/js/move-file.js';

const DIR = new URL('../public/anim/', import.meta.url);
const files = readdirSync(DIR);

test('gestes : tous les exercices, et rien de plus', () => {
  const ids = EXERCISES.map(ex => ex.id).sort();
  assert.deepEqual([...MOVES].sort(), ids);
  assert.deepEqual(files.map(f => f.replace(/\.bin$/, '')).sort(), ids);
});

test('gestes : chaque fichier se lit, bouge et montre le muscle qui travaille', () => {
  for (const id of MOVES) {
    const file = readFileSync(new URL(`${id}.bin`, DIR));
    const move = readMove(file.buffer.slice(file.byteOffset, file.byteOffset + file.length));
    assert.equal(move.fps, 15, id);
    assert.ok(move.duration > 0.7 && move.duration < 12, `${id} : ${move.duration} s`);
    const [x0, y0, x1, y1] = move.box;
    assert.ok(x0 >= 0 && y0 >= 0 && x1 <= 1080 && y1 <= 1080 && x1 - x0 > 150 && y1 - y0 > 100, `${id} : cadre ${move.box}`);
    assert.ok(move.frames.every(f => f[1].length > 0), `${id} : une image sans personne`);
    assert.ok(move.frames.some(f => f[5].length > 0), `${id} : aucun muscle principal visible`);
    const looks = new Set(move.frames.map(f => f[1].map(p => p.join()).join('|')));
    assert.ok(looks.size >= 6, `${id} : le dessin ne bouge pas (${looks.size} images différentes)`);
  }
});

test('gestes : le tout reste léger, et un fichier abîmé est refusé', () => {
  const total = files.reduce((sum, f) => sum + statSync(new URL(f, DIR)).size, 0);
  assert.ok(total < 14e6, `${Math.round(total / 1e3)} Ko de dessins`);
  const file = readFileSync(new URL('push_up.bin', DIR));
  const whole = file.buffer.slice(file.byteOffset, file.byteOffset + file.length);
  assert.throws(() => readMove(whole.slice(0, -5)), /coupé/);
  const longer = new Uint8Array(whole.byteLength + 2);
  longer.set(new Uint8Array(whole));
  assert.throws(() => readMove(longer.buffer), /trop long/);
});
