import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import WebSocket from 'ws';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..');
const PORT = 18787;
const dataDir = fs.mkdtempSync(path.join(os.tmpdir(), 'somewho-test-'));
let proc;

before(async () => {
  proc = spawn('node', ['src/index.js'], {
    cwd: root,
    env: { ...process.env, PORT: String(PORT), DATA_DIR: dataDir, MAX_PER_IP: '50', REPORT_BAN_THRESHOLD: '2' },
    stdio: ['ignore', 'pipe', 'inherit'],
  });
  await new Promise((resolve) => proc.stdout.on('data', (d) => String(d).includes('listening') && resolve()));
});

after(() => {
  proc.kill();
  fs.rmSync(dataDir, { recursive: true, force: true });
});

/** A test client that records what it receives and lets a test await a message type. */
function connect(device) {
  const ws = new WebSocket(`ws://127.0.0.1:${PORT}/ws`);
  const inbox = [];
  const waiters = [];
  ws.on('message', (d) => {
    const msg = JSON.parse(String(d));
    const i = waiters.findIndex((w) => w.t === msg.t);
    if (i !== -1) waiters.splice(i, 1)[0].resolve(msg);
    else inbox.push(msg);
  });
  const c = {
    ws,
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
    close: () => ws.close(),
  };
  return new Promise((resolve) =>
    ws.on('open', async () => {
      c.send({ t: 'hello', device, v: 1 });
      await c.next('ready');
      resolve(c);
    }),
  );
}

/** Connect the named devices and put them in one room of that size. */
async function matchedGroup(...names) {
  const size = names.length;
  const group = [];
  for (const name of names) group.push(await connect(name));
  for (const c of group) {
    c.send({ t: 'find', size });
    if (c !== group.at(-1)) await c.next('waiting');
  }
  const matches = await Promise.all(group.map((c) => c.next('matched')));
  group.forEach((c, i) => (c.me = matches[i].you));
  return group;
}

const matchedPair = (a, b) => matchedGroup(a, b);

test('two people are matched and can talk', async () => {
  const [a, b] = await matchedPair('device-alpha-1', 'device-bravo-1');
  a.send({ t: 'msg', m: '  bonjour  ' });
  assert.equal((await b.next('msg')).m, 'bonjour');
  b.send({ t: 'typing', on: true });
  assert.equal((await a.next('typing')).on, true);
  b.send({ t: 'msg', m: 'salut' });
  assert.equal((await a.next('msg')).m, 'salut');
  a.close();
  assert.equal((await b.next('left')).from, a.me);
  await b.next('ended');
  b.close();
});

test('skipping ends the chat for the other side and does not rematch the same pair at once', async () => {
  const [a, b] = await matchedPair('device-alpha-2', 'device-bravo-2');
  a.send({ t: 'find' });
  await b.next('ended');
  await a.next('waiting');
  b.send({ t: 'find' });
  await b.next('waiting');
  await a.none('matched');
  const c = await connect('device-charlie-2');
  c.send({ t: 'find' });
  await c.next('matched');
  for (const x of [a, b, c]) x.close();
});

test('links and blocklisted terms are refused, long messages are cut', async () => {
  const [a, b] = await matchedPair('device-alpha-3', 'device-bravo-3');
  a.send({ t: 'msg', m: 'viens sur https://exemple.com' });
  assert.equal((await a.next('notice')).code, 'link');
  a.send({ t: 'msg', m: 'ok' });
  a.send({ t: 'msg', m: 'KYS' });
  assert.equal((await a.next('notice')).code, 'filtered');
  a.send({ t: 'msg', m: 'x'.repeat(5000) });
  assert.equal((await b.next('msg')).m, 'ok');
  assert.equal((await b.next('msg')).m.length, 1000);
  a.close();
  b.close();
});

test('message flooding is rate limited', async () => {
  const [a, b] = await matchedPair('device-alpha-4', 'device-bravo-4');
  for (let i = 0; i < 30; i++) a.send({ t: 'msg', m: `m${i}` });
  assert.equal((await a.next('notice')).code, 'rate');
  a.close();
  b.close();
});

test('a group of three talks together and carries on when one person leaves', async () => {
  const [a, b, c] = await matchedGroup('device-alpha-6', 'device-bravo-6', 'device-charlie-6');
  assert.deepEqual(new Set([a.me, b.me, c.me]), new Set([1, 2, 3]));

  a.send({ t: 'msg', m: 'bonjour a tous' });
  for (const other of [b, c]) {
    const got = await other.next('msg');
    assert.deepEqual([got.m, got.from], ['bonjour a tous', a.me]);
  }
  await a.none('msg', 150);

  b.send({ t: 'typing', on: true });
  assert.equal((await c.next('typing')).from, b.me);

  // One person leaves: the two others stay together.
  a.send({ t: 'leave' });
  assert.equal((await b.next('left')).from, a.me);
  assert.equal((await c.next('left')).from, a.me);
  await b.none('ended', 150);
  c.send({ t: 'msg', m: 'encore la' });
  assert.equal((await b.next('msg')).m, 'encore la');

  // The second departure leaves the last person alone: the room ends.
  b.close();
  await c.next('left');
  await c.next('ended');
  a.close();
  c.close();
});

test('people asking for different group sizes are not mixed, and the queue reports progress', async () => {
  const two = await connect('device-alpha-7');
  const three = await connect('device-bravo-7');
  two.send({ t: 'find', size: 2 });
  three.send({ t: 'find', size: 3 });
  assert.deepEqual((await three.next('queue')).need, 3);
  await two.none('matched');
  await three.none('matched', 100);

  const second = await connect('device-charlie-7');
  second.send({ t: 'find', size: 3 });
  const progress = await second.next('queue');
  assert.deepEqual([progress.have, progress.need], [2, 3]);
  await three.none('matched', 200);
  for (const x of [two, three, second]) x.close();
});

test('in a group a report names its target and only the reporter leaves', async () => {
  const [a, b, bad] = await matchedGroup('device-alpha-8', 'device-bravo-8', 'device-bad-8');
  bad.send({ t: 'msg', m: 'insulte' });
  await a.next('msg');
  a.send({ t: 'report', reason: 'harassment' }); // no target: ignored in a group
  await a.none('reported', 200);
  a.send({ t: 'report', reason: 'harassment', target: bad.me });
  await a.next('reported');
  assert.equal((await b.next('left')).from, a.me);
  await b.none('ended', 150);

  const log = fs.readFileSync(path.join(dataDir, 'reports.jsonl'), 'utf8').trim().split('\n').map(JSON.parse);
  assert.deepEqual(log.at(-1).transcript, [{ from: 'reported', m: 'insulte' }]);
  for (const x of [a, b, bad]) x.close();
});

// Kept last among the chat tests: the ban also covers the IP address, which every test client shares.
test('a report ends the chat, is logged with the transcript, and repeated reports ban', async () => {
  const [a, bad] = await matchedPair('device-alpha-5', 'device-bad-5');
  bad.send({ t: 'msg', m: 'message deplace' });
  await a.next('msg');
  a.send({ t: 'report', reason: 'harassment' });
  await a.next('reported');
  await bad.next('ended');
  await a.none('ended', 100);

  const log = fs.readFileSync(path.join(dataDir, 'reports.jsonl'), 'utf8').trim().split('\n').map(JSON.parse);
  assert.equal(log.at(-1).reason, 'harassment');
  assert.deepEqual(log.at(-1).transcript, [{ from: 'reported', m: 'message deplace' }]);

  // The pair is never matched again.
  a.send({ t: 'find' });
  bad.send({ t: 'find' });
  await a.next('waiting');
  await bad.next('waiting');
  await a.none('matched', 2500);

  // A second, different reporter reaches the threshold of 2.
  const c = await connect('device-charlie-5');
  a.send({ t: 'leave' });
  c.send({ t: 'find' });
  await c.next('matched');
  await bad.next('matched');
  c.send({ t: 'report', reason: 'spam' });
  await c.next('reported');
  assert.ok((await bad.next('banned')).until > Date.now());

  // The banned device is refused on reconnect.
  const again = new WebSocket(`ws://127.0.0.1:${PORT}/ws`);
  const first = await new Promise((resolve) => {
    again.on('open', () => again.send(JSON.stringify({ t: 'hello', device: 'device-bad-5', v: 1 })));
    again.on('message', (d) => resolve(JSON.parse(String(d))));
  });
  assert.equal(first.t, 'banned');
  a.close();
  c.close();
});

test('health endpoint reports the online count', async () => {
  const res = await fetch(`http://127.0.0.1:${PORT}/health`);
  const body = await res.json();
  assert.equal(body.ok, true);
  assert.equal(typeof body.online, 'number');
});
