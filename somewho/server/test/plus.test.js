// The paid options: purchases signed by a stand-in for Apple (a chain of certificates made with
// openssl, trusted through PLUS_ROOTS) and what they open on the server.
import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync, spawn } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import WebSocket from 'ws';
import { createPlus } from '../src/plus.js';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..');
const PORT = 18797;
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'somewho-plus-'));
const BUNDLE = 'com.padelup.somewho';
const MONTHLY = 'com.padelup.somewho.plus.monthly';
const PASS = 'com.padelup.somewho.plus.pass24';
const HOUR = 3600_000;
let proc;

const ssl = (...args) => execFileSync('openssl', args, { cwd: dir, stdio: ['ignore', 'pipe', 'ignore'] });
/** A root, an intermediate and a leaf, the last two carrying the markers Apple puts in its own. */
function chain(name) {
  const key = (n) => ssl('ecparam', '-name', 'prime256v1', '-genkey', '-noout', '-out', `${name}-${n}.key`);
  key('root');
  ssl('req', '-x509', '-new', '-key', `${name}-root.key`, '-days', '2', '-subj', `/CN=${name} root`, '-out', `${name}-root.pem`);
  for (const [n, issuer, ext] of [
    ['mid', 'root', 'basicConstraints=CA:TRUE\n1.2.840.113635.100.6.2.1=DER:0500\n'],
    ['leaf', 'mid', '1.2.840.113635.100.6.11.1=DER:0500\n'],
  ]) {
    key(n);
    fs.writeFileSync(path.join(dir, `${name}-${n}.ext`), ext);
    ssl('req', '-new', '-key', `${name}-${n}.key`, '-subj', `/CN=${name} ${n}`, '-out', `${name}-${n}.csr`);
    ssl('x509', '-req', '-in', `${name}-${n}.csr`, '-CA', `${name}-${issuer}.pem`, '-CAkey', `${name}-${issuer}.key`,
      '-CAcreateserial', '-days', '2', '-extfile', `${name}-${n}.ext`, '-out', `${name}-${n}.pem`);
  }
  const cert = (n) => new crypto.X509Certificate(fs.readFileSync(path.join(dir, `${name}-${n}.pem`)));
  return {
    x5c: ['leaf', 'mid', 'root'].map((n) => cert(n).raw.toString('base64')),
    key: fs.readFileSync(path.join(dir, `${name}-leaf.key`)),
    fingerprint: cert('root').fingerprint256.replaceAll(':', '').toLowerCase(),
  };
}

const apple = chain('apple');
const stranger = chain('stranger');
const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
/** A transaction as StoreKit hands it to the app. */
function purchase(fields, signer = apple) {
  const now = Date.now();
  const body = `${b64({ alg: 'ES256', x5c: signer.x5c })}.${b64({
    bundleId: BUNDLE, productId: MONTHLY, environment: 'Sandbox', transactionId: String(crypto.randomInt(1e9)),
    originalTransactionId: String(crypto.randomInt(1e9)), purchaseDate: now, signedDate: now, expiresDate: now + HOUR, ...fields,
  })}`;
  const signature = crypto.sign('sha256', Buffer.from(body), { key: signer.key, dsaEncoding: 'ieee-p1363' });
  return `${body}.${signature.toString('base64url')}`;
}

before(async () => {
  proc = spawn('node', ['src/index.js'], {
    cwd: root,
    env: { ...process.env, PORT: String(PORT), DATA_DIR: dir, MAX_PER_IP: '50', PLUS_ROOTS: apple.fingerprint,
      RECONNECT_SECONDS: '0.2', AWAY_MINUTES: '0.01', PLUS_AWAY_MINUTES: '0.05', PUSH_LOG: path.join(dir, 'push.jsonl') },
    stdio: ['ignore', 'pipe', 'inherit'],
  });
  await new Promise((resolve) => proc.stdout.on('data', (d) => String(d).includes('listening') && resolve()));
});
after(() => {
  proc.kill();
  fs.rmSync(dir, { recursive: true, force: true });
});

function connect(device, { lang = 'en', country } = {}) {
  const ws = new WebSocket(`ws://127.0.0.1:${PORT}/ws`, { headers: country ? { 'x-country-code': country } : {} });
  const inbox = [];
  const waiters = [];
  ws.on('message', (d) => {
    const msg = JSON.parse(String(d));
    // Everyone is shown the others' cards before a chat: these clients accept at once.
    if (msg.t === 'proposal') return c.send({ t: 'answer', ok: true });
    if (msg.t === 'passed' || msg.t === 'accepted') return;
    const i = waiters.findIndex((w) => w.t === msg.t);
    if (i !== -1) waiters.splice(i, 1)[0].resolve(msg);
    else inbox.push(msg);
  });
  const c = {
    send: (o) => ws.send(JSON.stringify(o)),
    next: (t, ms = 3000) =>
      new Promise((resolve, reject) => {
        const i = inbox.findIndex((m) => m.t === t);
        if (i !== -1) return resolve(inbox.splice(i, 1)[0]);
        const timer = setTimeout(() => reject(new Error(`timeout waiting for "${t}"`)), ms);
        waiters.push({ t, resolve: (m) => (clearTimeout(timer), resolve(m)) });
      }),
    none: async (t, ms = 400) => {
      await new Promise((r) => setTimeout(r, ms));
      assert.equal(inbox.some((m) => m.t === t), false, `unexpected "${t}"`);
    },
    /** Show a purchase and say until when the options are on. */
    buy: async (fields) => {
      c.send({ t: 'plus', jws: purchase(fields) });
      return (await c.next('plus')).until;
    },
    close: () => ws.close(),
  };
  return new Promise((resolve) =>
    ws.on('open', async () => {
      c.send({ t: 'hello', device, v: 4, lang, card: { name: device.slice(-12), tags: [] } });
      c.ready = await c.next('ready');
      resolve(c);
    }),
  );
}

test('only a purchase signed by Apple for this app, still running, gives the options', () => {
  const plus = createPlus({ bundleId: BUNDLE, subscriptions: [MONTHLY], passes: { [PASS]: 24 * HOUR }, roots: [apple.fingerprint], maxDevices: 2 });
  const now = Date.now();
  assert.equal(plus.grant('d1', purchase({ expiresDate: now + HOUR })), now + HOUR);
  assert.equal(plus.grant('d1', purchase({ expiresDate: now - 1000 })), 0, 'expired subscription');
  assert.equal(plus.grant('d1', purchase({ bundleId: 'com.other.app' })), 0, 'another app');
  assert.equal(plus.grant('d1', purchase({ productId: 'com.padelup.somewho.other' })), 0, 'unknown product');
  assert.equal(plus.grant('d1', purchase({ revocationDate: now })), 0, 'refunded');
  assert.equal(plus.grant('d1', purchase({ environment: 'Xcode' })), 0, 'local test purchase');
  assert.equal(plus.grant('d1', purchase({}, stranger)), 0, 'signed by someone else');
  const forged = purchase({}).split('.');
  forged[1] = b64({ bundleId: BUNDLE, productId: MONTHLY, environment: 'Production', expiresDate: now + 99 * HOUR });
  assert.equal(plus.grant('d1', forged.join('.')), 0, 'payload changed after signing');
  assert.equal(plus.grant('d1', 'not a purchase'), 0);
  // The app lives under two App Store records: a purchase from either counts, each with its own products.
  const both = createPlus({ bundleIds: ['com.padelup.somewhoapp', BUNDLE], subscriptions: ['com.padelup.somewhoapp.plus.monthly', MONTHLY], passes: {}, roots: [apple.fingerprint], maxDevices: 2 });
  assert.equal(both.grant('d1', purchase({ bundleId: 'com.padelup.somewhoapp', productId: 'com.padelup.somewhoapp.plus.monthly', expiresDate: now + HOUR })), now + HOUR);
  assert.equal(both.grant('d1', purchase({ expiresDate: now + HOUR })), now + HOUR);
  assert.equal(both.grant('d1', purchase({ bundleId: 'com.other.app', expiresDate: now + HOUR })), 0, 'another app');
  assert.equal(plus.grant('d1', undefined), 0);

  // A pass lasts 24 hours from the purchase.
  assert.equal(plus.grant('d1', purchase({ productId: PASS, purchaseDate: now - HOUR, expiresDate: undefined })), now + 23 * HOUR);
  assert.equal(plus.grant('d1', purchase({ productId: PASS, purchaseDate: now - 25 * HOUR, expiresDate: undefined })), 0, 'pass used up');

  // One purchase serves the devices of one person, not everyone it is passed to.
  const shared = purchase({ originalTransactionId: 'shared' });
  assert.ok(plus.grant('d1', shared));
  assert.ok(plus.grant('d2', shared));
  assert.equal(plus.grant('d3', shared), 0, 'third device');
  assert.ok(plus.grant('d1', shared), 'a known device again');
});

test('with the options, any language lounge is open; without them only one’s own', async () => {
  const paid = await connect('plus-lounge-paid', { lang: 'en' });
  const free = await connect('plus-lounge-free', { lang: 'en' });
  const french = await connect('plus-lounge-fr', { lang: 'fr' });
  assert.equal(paid.ready.plus, 0);
  paid.send({ t: 'plus', jws: purchase({}, stranger) });
  assert.equal((await paid.next('plus')).until, 0);
  assert.ok((await paid.buy({})) > Date.now());

  french.send({ t: 'find', size: 2, lounge: 'fr' });
  await french.next('waiting');
  free.send({ t: 'find', size: 2, lounge: 'fr' });
  assert.equal((await free.next('waiting')).lounge, 'world');
  await french.none('matched', 300);
  paid.send({ t: 'find', size: 2, lounge: 'fr' });
  assert.equal((await paid.next('waiting')).lounge, 'fr');
  await Promise.all([paid.next('matched'), french.next('matched')]);
  for (const c of [paid, free, french]) c.close();
});

test('a choice of country only brings people from that country, and only with the options', async () => {
  await new Promise((r) => setTimeout(r, 500));
  const paid = await connect('plus-country-paid', { country: 'FR' });
  const brazil = await connect('plus-country-br', { country: 'BR' });
  const japan = await connect('plus-country-jp', { country: 'JP' });
  await paid.buy({ productId: PASS, expiresDate: undefined });
  brazil.send({ t: 'find', size: 2 });
  await brazil.next('waiting');
  paid.send({ t: 'find', size: 2, country: 'JP' });
  assert.equal((await paid.next('waiting')).country, 'JP');
  await paid.none('matched', 300);
  // Without the options the choice is ignored: this one meets whoever is there.
  japan.send({ t: 'find', size: 2, country: 'XX' });
  assert.equal((await japan.next('waiting')).country, null);
  const [mine] = await Promise.all([paid.next('matched'), japan.next('matched')]);
  assert.equal(mine.members[0].country, 'JP');
  await brazil.none('matched', 100);
  for (const c of [paid, brazil, japan]) c.close();
});

test('people with the options wait ahead of the others', async () => {
  await new Promise((r) => setTimeout(r, 500));
  // Three people ask for a group of three in turn, then a fourth: the group forms around the
  // first three in the line, and the one with the options, although last to arrive, is among them.
  const free = [];
  for (const n of [1, 2, 3]) free.push(await connect(`plus-line-free${n}`));
  const paid = await connect('plus-line-paid');
  await paid.buy({});
  for (const c of free.slice(0, 2)) {
    c.send({ t: 'find', size: 4 });
    await c.next('waiting');
  }
  paid.send({ t: 'find', size: 4 });
  await paid.next('waiting');
  free[2].send({ t: 'find', size: 4 });
  const matched = await paid.next('matched');
  assert.equal(matched.you, 2, 'first of the line after the one who completed the group');
  for (const c of [...free, paid]) c.close();
});

test('the place of someone with the options is kept longer', async () => {
  await new Promise((r) => setTimeout(r, 500));
  const paid = await connect('plus-keep-paid');
  const other = await connect('plus-keep-other');
  assert.equal(paid.ready.keep, 600);
  paid.send({ t: 'plus', jws: purchase({}) });
  assert.equal((await paid.next('plus')).keep, 3000);
  paid.send({ t: 'find', size: 2 });
  other.send({ t: 'find', size: 2 });
  await Promise.all([paid.next('matched'), other.next('matched')]);
  paid.send({ t: 'bg' });
  // Without the options the place would be lost after 0.6 s.
  await other.none('ended', 1500);
  assert.equal((await other.next('ended', 3000)).t, 'ended');
  other.close();
});

test('two people find each other again once both have asked; the first to ask needs the options', async () => {
  await new Promise((r) => setTimeout(r, 500));
  const paid = await connect('plus-again-paid');
  const free = await connect('plus-again-free');
  await paid.buy({});
  paid.send({ t: 'find', size: 2 });
  free.send({ t: 'find', size: 2 });
  await Promise.all([paid.next('matched'), free.next('matched')]);
  free.send({ t: 'leave' });
  await paid.next('ended');

  // Without the options one cannot ask first.
  free.send({ t: 'again' });
  assert.equal((await free.next('notice')).code, 'plus');
  await paid.none('again', 200);

  paid.send({ t: 'again' });
  assert.equal((await paid.next('again')).state, 'asked');
  assert.equal((await free.next('again')).state, 'invited');
  await paid.none('matched', 200);
  // The other is already looking for someone else: agreeing brings them back all the same.
  free.send({ t: 'find', size: 2 });
  await free.next('waiting');
  free.send({ t: 'again' });
  const [a, b] = await Promise.all([paid.next('matched'), free.next('matched')]);
  assert.equal(a.size, 2);
  assert.equal(b.size, 2);
  paid.send({ t: 'msg', m: 'te revoilà' });
  assert.equal((await free.next('msg')).m, 'te revoilà');

  // Once the other is gone, there is nobody to find.
  free.close();
  await paid.next('ended');
  await new Promise((r) => setTimeout(r, 400));
  paid.send({ t: 'again' });
  assert.equal((await paid.next('again')).state, 'gone');
  paid.close();
});
