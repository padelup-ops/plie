// Tenues proches : signature à deux zones, attribution groupée, mémoire de suivi, alerte du salon.
import test from 'node:test';
import assert from 'node:assert/strict';
import { Hub } from './rooms.js';
import { sigDistance, validSig, SIG_TWIN, LIMITS } from '../shared/config.js';

const zone = (o) => { const z = new Array(11).fill(0); for (const [k, v] of Object.entries(o)) z[k] = v; return z; };
const RED = zone({ 0: 0.9, 9: 0.1 }), BLUE = zone({ 5: 0.9, 9: 0.1 }), JEANS = zone({ 5: 0.5, 8: 0.5 }), BLACK = zone({ 8: 1 }), WHITE = zone({ 10: 1 });

test('signature à deux zones : même haut, bas différent -> on les distingue', () => {
  const a = [...RED, ...JEANS], b = [...RED, ...BLACK], a2 = [...RED, ...JEANS.map((v, i) => (i === 5 ? v - 0.05 : i === 8 ? v + 0.05 : v))];
  assert.ok(validSig(a) && validSig(RED));
  assert.equal(sigDistance(RED, RED), 0);
  assert.ok(sigDistance(a, b) > SIG_TWIN, `bas différents : ${sigDistance(a, b).toFixed(2)}`);
  assert.ok(sigDistance(a, a2) < 0.06, 'même tenue, léger bruit');
  assert.equal(sigDistance(a, RED), 0, 'jambes cachées d’un côté : on compare le haut seulement');
  assert.ok(sigDistance([...RED, ...JEANS], [...BLUE, ...JEANS]) > 1, 'hauts différents');
});

let t = 1_000_000;
function game(sigs) {
  const hub = new Hub({ now: () => t, passCheck: () => true });
  const mk = () => { const out = []; const conn = hub.connect((m) => out.push(m)); return { conn, out, ev: () => out.filter((m) => m.t === 'ev').at(-1) }; };
  const cs = Object.keys(sigs).map(mk), names = Object.keys(sigs);
  hub.handle(cs[0].conn, { t: 'create', name: names[0], pass: 'x' });
  const room = cs[0].conn.room;
  for (let i = 1; i < cs.length; i++) hub.handle(cs[i].conn, { t: 'join', code: room.code, name: names[i] });
  const id = Object.fromEntries(names.map((n, i) => [n, cs[i].conn.pid]));
  for (const n of names) for (const s of [].concat(sigs[n] ? [sigs[n]] : [])) hub.handle(cs[0].conn, { t: 'sig', target: id[n], sig: s });
  const start = () => { hub.handle(cs[0].conn, { t: 'start' }); t = room.startAt + LIMITS.spawnProtectMs + 100; hub.tick(); };
  const shoot = (hit) => { t += 2000; hub.tick(); hub.handle(cs[0].conn, { t: 'shot', hit }); return cs[0].ev(); };
  return { hub, room, id, start, shoot, host: cs[0] };
}
const noisy = (s, k) => s.map((v, i) => +(Math.max(0, v + (i === 9 ? k : i === 0 || i === 5 ? -k : 0))).toFixed(4));

test('deux sosies vus ensemble : chacun reçoit sa propre identité', () => {
  // Alice et Bob : même haut rouge, mêmes jeans, à un cheveu près
  const alice = [...RED, ...JEANS], bob = [...noisy(RED, 0.04), ...JEANS];
  const g = game({ Tireur: null, Alice: alice, Bob: bob, Chloe: [...WHITE, ...BLACK] }); g.start();
  // ce que voit le tireur : la cible est Bob (un peu plus proche du scan d'Alice, par malchance), Alice est à côté
  const seesBob = [...noisy(RED, 0.015), ...JEANS], seesAlice = [...noisy(RED, -0.01), ...JEANS];
  assert.ok(sigDistance(seesBob, alice) < sigDistance(seesBob, bob), 'pris seul, le tir serait attribué à Alice');
  const alone = g.shoot({ sig: seesBob });
  assert.equal(alone.target, g.id.Alice, 'sans contexte : erreur attendue (c’est la limite d’avant)');
  const both = g.shoot({ sig: seesBob, others: [seesAlice], tid: 7 });
  assert.equal(both.e, 'hit');
  assert.equal(both.target, g.id.Bob, 'avec les deux à l’image : Bob');
  // Alice sort du champ : la personne suivie n°7 reste Bob
  const later = g.shoot({ sig: seesBob, tid: 7 });
  assert.equal(later.target, g.id.Bob, 'mémoire de suivi');
  // une autre personne suivie, non identifiée : retour à la meilleure ressemblance
  assert.equal(g.shoot({ sig: seesBob, tid: 8 }).target, g.id.Alice);
});

test('attribution groupée : un passant à côté de la cible ne vole pas son identité', () => {
  const g = game({ Tireur: null, Alice: [...RED, ...JEANS], Bob: [...BLUE, ...BLACK] }); g.start();
  const passerby = [...zone({ 2: 1 }), ...WHITE];
  const r = g.shoot({ sig: [...noisy(RED, 0.02), ...JEANS], others: [passerby], tid: 1 });
  assert.equal(r.target, g.id.Alice);
});

test('tenues nettement différentes : rien ne change', () => {
  const g = game({ Tireur: null, Alice: RED, Bob: BLUE }); g.start();
  assert.equal(g.shoot({ sig: noisy(BLUE, 0.03) }).target, g.id.Bob);
  assert.equal(g.shoot({ sig: zone({ 2: 1 }) }).e, 'miss');
});

test('salon : les tenues trop proches sont signalées', () => {
  const g = game({ Hote: [...WHITE, ...BLACK], Alice: [...RED, ...JEANS], Bob: [...noisy(RED, 0.04), ...JEANS], Chloe: [...BLUE, ...JEANS] });
  const twins = g.hub.snapshot(g.room).twins;
  assert.deepEqual(twins, [[g.id.Alice, g.id.Bob]]);
});
