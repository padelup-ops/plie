import test from 'node:test';
import assert from 'node:assert/strict';

const box = new Map();
globalThis.localStorage = { getItem: (k) => box.get(k) ?? null, setItem: (k, v) => box.set(k, v) };
globalThis.window = {};
const { store, countBits } = await import('../public/js/store.js');
const wait = (ms) => new Promise((ok) => setTimeout(ok, ms));

/** Une fausse base : un seul document, avec le compte des écritures. */
function cloud(start, { fromCache = false } = {}) {
  const c = { json: start && JSON.stringify(start), writes: 0 };
  const doc = { get: async () => ({ exists: !!c.json, metadata: { fromCache }, data: () => ({ json: c.json }) }), set: async (d) => { c.json = d.json; c.writes++; } };
  globalThis.window.claude = { use: async (n) => (n === 'db' ? { doc: (p) => { c.path = p; return doc; } } : { id: async () => 'u1' }) };
  return c;
}
function fresh(local) { box.clear(); if (local) box.set('estran.v1', JSON.stringify(local)); store.cloud = null; store.sent = undefined; store.data = { done: {}, daily: {}, mine: '' }; }

test('les étoiles s’ajoutent d’une partie à l’autre, le meilleur temps reste', () => {
  fresh(); globalThis.window.claude = undefined; store.load();
  assert.equal(store.record('done', 'raz', 0b001, 30).first, true);
  const r = store.record('done', 'raz', 0b100, 41.239);
  assert.deepEqual([r.s, r.t, r.better], [0b101, 30, false]);
  assert.equal(countBits(r.s), 2);
  assert.equal(JSON.parse(box.get('estran.v1')).done.raz.s, 5);
});

test('deux appareils : rien ne se perd', async () => {
  fresh({ done: { raz: { s: 1, t: 30 } } });
  const c = cloud({ done: { raz: { s: 4, t: 20 }, pont: { s: 7, t: 12 } } });
  store.load(); await wait(950);
  assert.equal(c.path, 'data/users/u1/progress');
  assert.deepEqual(JSON.parse(c.json).done, { raz: { s: 5, t: 20 }, pont: { s: 7, t: 12 } });
  // l'autre appareil gagne une nuit pendant qu'on joue
  const other = JSON.parse(c.json); other.done.arches = { s: 2, t: 50 }; c.json = JSON.stringify(other);
  store.record('done', 'gue', 1, 15); await wait(950);
  assert.deepEqual(Object.keys(JSON.parse(c.json).done).sort(), ['arches', 'gue', 'pont', 'raz']);
});

test('rien de neuf : on n’écrit pas', async () => {
  const d = { done: { raz: { s: 1, t: 30 } }, daily: {}, mine: '' };
  fresh(d); const c = cloud(d);
  store.load(); await wait(950);
  assert.equal(c.writes, 0);
});

test('une réponse gardée en mémoire ne remplace jamais la vraie sauvegarde', async () => {
  fresh({ done: { raz: { s: 1, t: 30 } } }); const c = cloud(null, { fromCache: true });
  store.load(); await wait(950);
  assert.equal(c.writes, 0);
});
