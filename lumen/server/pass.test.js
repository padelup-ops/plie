// Pass Arène : vérification des achats signés (pass.js) et règles du palier gratuit (rooms.js).
import test from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { createPrivateKey, sign, X509Certificate } from 'node:crypto';
import { readSignedTransaction, makePassCheck, APPLE_ROOT_G3 } from './pass.js';
import { Hub } from './rooms.js';
import { PASS, WEAPONS, weaponUnlocked } from '../shared/config.js';

// ── Une chaîne de certificats de test (racine -> intermédiaire -> feuille), fabriquée avec openssl ──
let pki = null;
try {
  const d = mkdtempSync(path.join(tmpdir(), 'lumen-pki-'));
  const ssl = (...a) => execFileSync('openssl', a, { cwd: d, stdio: ['ignore', 'pipe', 'ignore'] });
  writeFileSync(path.join(d, 'ca.ext'), 'basicConstraints=critical,CA:TRUE\nkeyUsage=critical,keyCertSign\n');
  writeFileSync(path.join(d, 'leaf.ext'), 'basicConstraints=CA:FALSE\n');
  for (const n of ['root', 'inter', 'leaf', 'other']) ssl('ecparam', '-name', 'prime256v1', '-genkey', '-noout', '-out', `${n}.key`);
  ssl('req', '-x509', '-new', '-key', 'root.key', '-subj', '/CN=Test Root', '-days', '30', '-out', 'root.pem', '-addext', 'basicConstraints=critical,CA:TRUE');
  ssl('req', '-x509', '-new', '-key', 'other.key', '-subj', '/CN=Other Root', '-days', '30', '-out', 'other.pem', '-addext', 'basicConstraints=critical,CA:TRUE');
  ssl('req', '-new', '-key', 'inter.key', '-subj', '/CN=Test Inter', '-out', 'inter.csr');
  ssl('x509', '-req', '-in', 'inter.csr', '-CA', 'root.pem', '-CAkey', 'root.key', '-CAcreateserial', '-days', '30', '-extfile', 'ca.ext', '-out', 'inter.pem');
  ssl('req', '-new', '-key', 'leaf.key', '-subj', '/CN=Test Leaf', '-out', 'leaf.csr');
  ssl('x509', '-req', '-in', 'leaf.csr', '-CA', 'inter.pem', '-CAkey', 'inter.key', '-CAcreateserial', '-days', '30', '-extfile', 'leaf.ext', '-out', 'leaf.pem');
  const der = (n) => new X509Certificate(readFileSync(path.join(d, `${n}.pem`))).raw.toString('base64');
  pki = { root: der('root'), inter: der('inter'), leaf: der('leaf'), other: der('other'),
    leafKey: createPrivateKey(readFileSync(path.join(d, 'leaf.key'))), otherKey: createPrivateKey(readFileSync(path.join(d, 'other.key'))) };
} catch { /* openssl absent : les tests de signature sont sautés */ }

const b64u = (b) => Buffer.from(b).toString('base64url');
function jws(payload, { key = pki.leafKey, x5c = [pki.leaf, pki.inter, pki.root] } = {}) {
  const h = b64u(JSON.stringify({ alg: 'ES256', x5c })), p = b64u(JSON.stringify(payload));
  return `${h}.${p}.${b64u(sign('sha256', Buffer.from(`${h}.${p}`), { key, dsaEncoding: 'ieee-p1363' }))}`;
}
const TX = { bundleId: 'com.padelup.lumenclash', productId: PASS.productId, environment: 'Production', transactionId: '1' };
const skip = !pki && 'openssl indisponible';

test('achat signé : accepté quand la chaîne remonte à la racine épinglée', { skip }, () => {
  const check = makePassCheck({ root: pki.root });
  assert.equal(check(jws(TX)), true);
  assert.equal(check(jws({ ...TX, environment: 'Sandbox' })), true, 'TestFlight');
  assert.deepEqual(readSignedTransaction(jws(TX), { root: pki.root }).productId, PASS.productId);
});

test('achat signé : refusé si autre app, autre produit, remboursé ou achat de test Xcode', { skip }, () => {
  const check = makePassCheck({ root: pki.root });
  assert.equal(check(jws({ ...TX, bundleId: 'com.autre.app' })), false);
  assert.equal(check(jws({ ...TX, productId: 'autre.produit' })), false);
  assert.equal(check(jws({ ...TX, revocationDate: 1700000000000 })), false);
  assert.equal(check(jws({ ...TX, environment: 'Xcode' })), false);
});

test('achat signé : refusé si falsifié', { skip }, () => {
  const check = makePassCheck({ root: pki.root });
  const good = jws(TX), [h, , s] = good.split('.');
  assert.equal(check(`${h}.${b64u(JSON.stringify({ ...TX, transactionId: '2' }))}.${s}`), false, 'contenu modifié après signature');
  assert.equal(check(jws(TX, { key: pki.otherKey })), false, 'signé par une autre clé');
  assert.equal(check(jws(TX, { key: pki.otherKey, x5c: [pki.other, pki.other] })), false, 'chaîne auto-signée');
  assert.equal(check(jws(TX, { x5c: [pki.leaf, pki.other, pki.root] })), false, 'intermédiaire étranger');
  assert.equal(makePassCheck()(jws(TX)), false, 'la chaîne de test ne remonte pas à Apple');
  for (const junk of ['', 'a.b.c', 'x', null, 42, 'a.b.c.d']) assert.equal(check(junk), false);
});

test('racine Apple épinglée : c’est bien Apple Root CA - G3', () => {
  const c = new X509Certificate(Buffer.from(APPLE_ROOT_G3, 'base64'));
  assert.match(c.subject, /Apple Root CA - G3/);
  assert.equal(c.fingerprint256, '63:34:3A:BF:B8:9A:6A:03:EB:B5:7E:9B:3F:5F:A7:BE:7C:4F:5C:75:6F:30:17:B3:A8:C4:88:C3:65:3E:91:79');
});

test('jeton de développement : accepté seulement s’il est configuré', () => {
  assert.equal(makePassCheck({ devToken: 'dev' })('dev'), true);
  assert.equal(makePassCheck()('dev'), false);
});

// ── Règles du palier gratuit ──
function setup() {
  const hub = new Hub({ passCheck: (t) => t === 'PASS' });
  const client = () => { const out = []; const conn = hub.connect((m) => out.push(m)); return { conn, out, last: (t) => out.filter((m) => m.t === t).at(-1), errs: () => out.filter((m) => m.t === 'err').map((m) => m.code) }; };
  return { hub, client };
}
const roomOf = (c) => c.last('room')?.room ?? c.last('welcome')?.room;

test('blasters : 2 gratuits, 1 au rang 3, les autres avec le Pass', () => {
  const free = Object.keys(WEAPONS).filter((id) => weaponUnlocked(id));
  assert.deepEqual(free, ['pulse', 'scatter']);
  assert.equal(weaponUnlocked('needle', { rank: 2 }), false);
  assert.equal(weaponUnlocked('needle', { rank: 3 }), true);
  assert.equal(weaponUnlocked('lance', { rank: 99 }), false);
  assert.equal(Object.keys(WEAPONS).every((id) => weaponUnlocked(id, { pass: true })), true);
  assert.equal(Object.keys(WEAPONS).length, 8);
});

test('sans Pass : duel à 2, troisième joueur refusé et hôte prévenu ; pas de Balise', () => {
  const { hub, client } = setup(), a = client(), b = client(), c = client(), s = client();
  hub.handle(a.conn, { t: 'create', name: 'A' });
  const code = a.conn.room.code;
  hub.handle(b.conn, { t: 'join', code, name: 'B' });
  assert.equal(a.conn.room.players.size, 2);
  hub.handle(c.conn, { t: 'join', code, name: 'C' });
  assert.deepEqual(c.errs(), ['needPassHost']);
  assert.equal(a.out.some((m) => m.t === 'ev' && m.e === 'passWanted' && m.name === 'C'), true);
  hub.handle(s.conn, { t: 'join', code, name: 'S', role: 'sentinel' });
  assert.deepEqual(s.errs(), ['needPassHost']);
  assert.equal(a.conn.room.players.size, 2);
});

test('sans Pass : Équipes et coop refusés, blasters du Pass refusés', () => {
  const { hub, client } = setup(), a = client();
  hub.handle(a.conn, { t: 'create', name: 'A', weapon: 'nova' });
  const me = () => a.conn.room.players.get(a.conn.pid);
  assert.equal(me().weapon, 'pulse');
  hub.handle(a.conn, { t: 'set', settings: { mode: 'teams', hp: 150 } });
  assert.equal(a.conn.room.settings.mode, 'ffa');
  assert.equal(a.conn.room.settings.hp, 150, 'les autres réglages restent libres');
  hub.handle(a.conn, { t: 'me', weapon: 'lance' });
  assert.equal(me().weapon, 'pulse');
  hub.handle(a.conn, { t: 'me', weapon: 'needle' });
  assert.equal(me().weapon, 'needle', 'blaster de rang : laissé à l’app');
  assert.deepEqual(a.errs(), ['needPass', 'needPass']);
});

test('Pass de l’hôte : tout est débloqué pour tout le monde', () => {
  const { hub, client } = setup(), a = client(), guests = [client(), client(), client()], s = client();
  hub.handle(a.conn, { t: 'create', name: 'A', pass: 'PASS', weapon: 'vortex' });
  const room = a.conn.room;
  assert.equal(room.pass, true);
  assert.equal(hub.snapshot(room).pass, true);
  for (const [i, g] of guests.entries()) hub.handle(g.conn, { t: 'join', code: room.code, name: `G${i}`, weapon: 'lance' });
  hub.handle(s.conn, { t: 'join', code: room.code, name: 'S', role: 'sentinel' });
  assert.equal(room.players.size, 5);
  assert.equal([...room.players.values()].filter((p) => p.weapon === 'lance').length, 3, 'les invités sans Pass ont les blasters du Pass');
  hub.handle(a.conn, { t: 'set', settings: { mode: 'teams' } });
  assert.equal(room.settings.mode, 'teams');
});

test('achat pendant le salon : la partie se débloque aussitôt', () => {
  const { hub, client } = setup(), a = client(), b = client(), c = client();
  hub.handle(a.conn, { t: 'create', name: 'A' });
  const room = a.conn.room;
  hub.handle(b.conn, { t: 'join', code: room.code, name: 'B' });
  hub.handle(c.conn, { t: 'join', code: room.code, name: 'C' });
  assert.equal(room.players.size, 2);
  hub.handle(a.conn, { t: 'pass', token: 'faux' });
  assert.equal(room.pass, false);
  hub.handle(a.conn, { t: 'pass', token: 'PASS' });
  assert.equal(room.pass, true);
  assert.equal(a.last('pass').ok, true);
  hub.handle(c.conn, { t: 'join', code: room.code, name: 'C' });
  assert.equal(room.players.size, 3);
});

test('un invité qui a le Pass garde ses blasters dans une partie gratuite, sans débloquer la partie', () => {
  const { hub, client } = setup(), a = client(), b = client();
  hub.handle(a.conn, { t: 'create', name: 'A' });
  hub.handle(b.conn, { t: 'join', code: a.conn.room.code, name: 'B', pass: 'PASS', weapon: 'nova' });
  assert.equal(a.conn.room.players.get(b.conn.pid).weapon, 'nova');
  assert.equal(a.conn.room.pass, false);
});
