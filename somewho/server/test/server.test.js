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
const pushLog = path.join(dataDir, 'push.jsonl');
let proc;

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
/** Notifications the server would have sent (PUSH_LOG writes them to a file instead). */
const pushes = () =>
  fs.existsSync(pushLog) ? fs.readFileSync(pushLog, 'utf8').trim().split('\n').filter(Boolean).map(JSON.parse) : [];
const TOKEN_A = 'a1'.repeat(32);
const TOKEN_B = 'b2'.repeat(32);

before(async () => {
  proc = spawn('node', ['src/index.js'], {
    cwd: root,
    env: {
      ...process.env,
      PORT: String(PORT),
      DATA_DIR: dataDir,
      MAX_PER_IP: '50',
      REPORT_BAN_THRESHOLD: '2',
      // Short delays so the tests do not wait: a dropped connection keeps its place 0.2 s,
      // an app in the background 1.8 s, and the others are told after 0.3 s.
      RECONNECT_SECONDS: '0.2',
      AWAY_MINUTES: '0.03',
      AWAY_NOTICE_SECONDS: '0.3',
      // Someone who does not answer a proposal loses it after 1 s.
      PROPOSAL_SECONDS: '1',
      PUSH_LOG: pushLog,
      ADMIN_KEY: 'test-moderation-key',
    },
    stdio: ['ignore', 'pipe', 'inherit'],
  });
  await new Promise((resolve) => proc.stdout.on('data', (d) => String(d).includes('listening') && resolve()));
});

after(() => {
  proc.kill();
  fs.rmSync(dataDir, { recursive: true, force: true });
});

/** A test client that records what it receives and lets a test await a message type. */
/**
 * The server shows everyone the others' cards before a chat: a test client carries a card named after
 * its device and accepts every proposal at once, unless `manual` (the test then answers itself).
 */
function connect(device, hello = {}, { manual = false } = {}) {
  const ws = new WebSocket(`ws://127.0.0.1:${PORT}/ws`);
  const inbox = [];
  const waiters = [];
  ws.on('message', (d) => {
    const msg = JSON.parse(String(d));
    if (typeof msg.n === 'number') c.seq = msg.n;
    if (!manual && msg.t === 'proposal') return c.send({ t: 'answer', ok: true });
    if (!manual && (msg.t === 'passed' || msg.t === 'accepted')) return;
    const i = waiters.findIndex((w) => w.t === msg.t);
    if (i !== -1) waiters.splice(i, 1)[0].resolve(msg);
    else inbox.push(msg);
  });
  const c = {
    ws,
    // The name on this client's card, as the others see it.
    name: hello.card ? hello.card.name : device.slice(-12),
    seq: 0,
    closed: new Promise((resolve) => ws.on('close', resolve)),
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
      c.send({ t: 'hello', device, v: 4, card: { name: device.slice(-12), tags: ['music'] }, ...hello });
      c.ready = await c.next('ready');
      resolve(c);
    }),
  );
}

/** Connect the named devices and put them in one room of that size. */
async function matchedGroup(...names) {
  const group = [];
  for (const name of names) group.push(await connect(name));
  return matchUp(group);
}

/** Put people who are already connected in one room. Each keeps its "matched" message as `matched`. */
async function matchUp(group) {
  const size = group.length;
  for (const c of group) {
    c.send({ t: 'find', size });
    if (c !== group.at(-1)) await c.next('waiting');
  }
  const matches = await Promise.all(group.map((c) => c.next('matched')));
  group.forEach((c, i) => ((c.me = matches[i].you), (c.matched = matches[i])));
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

test('a language lounge only holds people of that language, and they only meet each other', async () => {
  // Someone left waiting by the test above keeps their place for up to 1.8 s: let them go first.
  await sleep(2200);
  const fr1 = await connect('device-lounge-fr1', { lang: 'fr' });
  const en1 = await connect('device-lounge-en1', { lang: 'en' });
  const old = await connect('device-lounge-old', { lang: 'fr' });
  fr1.send({ t: 'find', size: 2, lounge: 'fr' });
  assert.equal((await fr1.next('waiting')).lounge, 'fr');
  en1.send({ t: 'find', size: 2, lounge: 'en' });
  assert.equal((await en1.next('waiting')).lounge, 'en');
  // An app from before the lounges does not name one: it meets the whole world.
  old.send({ t: 'find', size: 2 });
  assert.equal((await old.next('waiting')).lounge, 'world');
  await fr1.none('matched');
  await en1.none('matched', 50);
  await old.none('matched', 50);

  const stats = await (await fetch(`http://127.0.0.1:${PORT}/stats`)).json();
  assert.deepEqual(stats.lounges, { fr: 1, en: 1, world: 1 });

  const fr2 = await connect('device-lounge-fr2', { lang: 'fr' });
  fr2.send({ t: 'find', size: 2, lounge: 'fr' });
  await Promise.all([fr1.next('matched'), fr2.next('matched')]);
  fr1.send({ t: 'msg', m: 'salut' });
  assert.equal((await fr2.next('msg')).m, 'salut');
  await en1.none('matched', 200);

  // Someone whose app is in English cannot enter the French lounge: they are sent to the world.
  en1.send({ t: 'find', size: 2, lounge: 'fr' });
  assert.equal((await en1.next('waiting')).lounge, 'world');
  await Promise.all([en1.next('matched'), old.next('matched')]);

  // A group fills up within its lounge only.
  const es = [];
  for (const name of ['es1', 'es2', 'es3']) es.push(await connect(`device-lounge-${name}`, { lang: 'es' }));
  es[0].send({ t: 'find', size: 3, lounge: 'es' });
  es[1].send({ t: 'find', size: 3, lounge: 'es' });
  es[2].send({ t: 'find', size: 3 });
  assert.equal((await es[2].next('waiting')).lounge, 'world');
  await es[0].none('matched', 300);
  es[2].send({ t: 'find', size: 3, lounge: 'es' });
  const matched = await Promise.all(es.map((c) => c.next('matched')));
  assert.deepEqual(matched.map((m) => m.size), [3, 3, 3]);
  for (const c of [fr1, fr2, en1, old, ...es]) c.close();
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

test('someone who leaves the app keeps their place, is notified, and gets what they missed on return', async () => {
  const [a, b] = await matchedPair('device-alpha-9', 'device-bravo-9');
  assert.equal(b.ready.session, 'new');
  b.send({ t: 'push', token: TOKEN_B });
  b.send({ t: 'bg' });
  await b.closed;

  const before = pushes().length;
  a.send({ t: 'msg', m: 'tu es la ?' });
  a.send({ t: 'msg', m: 'reviens' });
  await a.none('left', 500);
  assert.deepEqual([(await a.next('away')).from, true], [b.me, true]);

  const sent = pushes().slice(before);
  assert.equal(sent.length, 2);
  assert.equal(sent[0].token.value, TOKEN_B);
  assert.equal(sent[0].payload.aps.alert.body, 'tu es la ?');
  assert.deepEqual([sent[0].payload.aps.badge, sent[1].payload.aps.badge], [1, 2]);

  // Back in the app: same session, only the missed events are sent again.
  const back = await connect('device-bravo-9', { sid: b.ready.sid, seq: b.seq });
  assert.equal(back.ready.session, 'resumed');
  assert.equal((await back.next('msg')).m, 'tu es la ?');
  assert.equal((await back.next('msg')).m, 'reviens');
  await back.none('matched', 100);
  assert.equal((await a.next('away')).on, false);

  back.send({ t: 'msg', m: 'me revoila' });
  assert.equal((await a.next('msg')).m, 'me revoila');
  // Present again: no notification.
  const count = pushes().length;
  a.send({ t: 'msg', m: 'top' });
  assert.equal((await back.next('msg')).m, 'top');
  assert.equal(pushes().length, count);
  back.send({ t: 'leave' });
  await a.next('ended');
  a.close();
  back.close();
});

test('an app that was closed in the meantime gets the whole chat back', async () => {
  const [a, b, c] = await matchedGroup('device-alpha-10', 'device-bravo-10', 'device-charlie-10');
  a.send({ t: 'msg', m: 'un' });
  await b.next('msg');
  b.send({ t: 'msg', m: 'deux' });
  await a.next('msg');
  b.send({ t: 'bg' });
  await b.closed;
  c.send({ t: 'leave' });
  a.send({ t: 'msg', m: 'trois' });

  const back = await connect('device-bravo-10'); // no sid, no seq: a cold start
  assert.equal(back.ready.session, 'resumed');
  const sync = await back.next('sync');
  assert.deepEqual([sync.state, sync.size, sync.you], ['chatting', 3, b.me]);
  assert.deepEqual(sync.log.map((e) => [e.from, e.m]), [[a.me, 'un'], [b.me, 'deux'], [a.me, 'trois']]);
  assert.deepEqual(
    sync.members.map((m) => [m.i, m.left]).sort(),
    [[a.me, false], [c.me, true]].sort(),
  );
  back.send({ t: 'leave' });
  for (const x of [a, c, back]) x.close();
});

test('the place is given up when the person does not come back in time', async () => {
  const [a, b] = await matchedPair('device-alpha-11', 'device-bravo-11');
  b.send({ t: 'bg' });
  await b.closed;
  assert.equal((await a.next('away')).on, true);
  assert.equal((await a.next('left', 4000)).from, b.me);
  await a.next('ended');
  const back = await connect('device-bravo-11', { sid: b.ready.sid, seq: b.seq });
  assert.equal(back.ready.session, 'new');
  await back.none('sync', 150);
  a.close();
  back.close();
});

test('someone waiting with the app closed is called back by a notification to accept; without notifications they are skipped', async () => {
  const quiet = await connect('device-quiet-12');
  quiet.send({ t: 'find', size: 2 });
  await quiet.next('waiting');
  quiet.send({ t: 'bg' });
  await quiet.closed;

  const x = await connect('device-alpha-12');
  x.send({ t: 'find', size: 2 });
  await x.next('waiting');
  await x.none('matched', 300); // "quiet" cannot be told, so is not picked
  await sleep(1700); // "quiet" has lost their place by now
  x.send({ t: 'push', token: TOKEN_A });
  x.send({ t: 'bg' });
  await x.closed;

  const before = pushes().length;
  const y = await connect('device-bravo-12');
  y.send({ t: 'find', size: 2 });
  // "x" is shown the proposal by notification: the chat waits for them to come back and accept.
  for (let i = 0; i < 40 && pushes().length === before; i++) await sleep(25);
  const sent = pushes().slice(before);
  assert.equal(sent.length, 1);
  assert.equal(sent[0].payload.aps.alert.title, 'Your chat is ready');
  await y.none('matched', 100);

  const x3 = await connect('device-alpha-12', { sid: x.ready.sid, seq: x.seq });
  await x3.next('matched');
  assert.deepEqual((await y.next('matched')).members.map((m) => m.away), [false]);
  x3.send({ t: 'leave' });
  y.close();
  x3.close();
});

test('opening the app on a second socket replaces the first one', async () => {
  const first = await connect('device-alpha-13');
  first.send({ t: 'find', size: 3 });
  await first.next('waiting');
  const second = await connect('device-alpha-13');
  const code = await first.closed;
  assert.equal(code, 4002);
  assert.equal((await second.next('sync')).state, 'waiting');
  second.send({ t: 'leave' });
  second.close();
});

test('a block ends a one-to-one chat, is remembered, and files no report', async () => {
  const reportsBefore = fs.existsSync(path.join(dataDir, 'reports.jsonl')) ? fs.readFileSync(path.join(dataDir, 'reports.jsonl'), 'utf8') : '';
  const [a, b] = await matchedPair('device-alpha-20', 'device-bravo-20');
  b.send({ t: 'msg', m: 'pas sympa' });
  await a.next('msg');
  a.send({ t: 'block' });
  assert.equal((await a.next('blocked')).target, undefined);
  await b.next('ended');
  a.send({ t: 'block' }); // once is enough
  await a.none('blocked', 150);

  const state = JSON.parse(fs.readFileSync(path.join(dataDir, 'state.json'), 'utf8'));
  assert.ok(state.blocks.length >= 1, 'the block is written to disk');
  assert.ok(state.blocks.some(([, until]) => until > Date.now() + 50 * 365 * 24 * 3600 * 1000), 'a block someone asked for does not expire');
  const reportsAfter = fs.existsSync(path.join(dataDir, 'reports.jsonl')) ? fs.readFileSync(path.join(dataDir, 'reports.jsonl'), 'utf8') : '';
  assert.equal(reportsAfter, reportsBefore, 'nothing went to moderation');
  for (const x of [a, b]) x.close();
});

test('in a group a block hides two people from each other and nobody leaves', async () => {
  const [a, b, bad] = await matchedGroup('device-alpha-21', 'device-bravo-21', 'device-bad-21');
  bad.send({ t: 'msg', m: 'avant' });
  await a.next('msg');
  await b.next('msg');
  a.send({ t: 'block' }); // no target: ignored in a group
  await a.none('blocked', 150);
  a.send({ t: 'block', target: bad.me });
  assert.equal((await a.next('blocked')).target, bad.me);
  await b.none('left', 150);

  // From now on the two do not see what the other writes; the third person sees everyone.
  bad.send({ t: 'msg', m: 'apres' });
  assert.equal((await b.next('msg')).m, 'apres');
  await a.none('msg', 200);
  a.send({ t: 'msg', m: 'coucou' });
  assert.equal((await b.next('msg')).m, 'coucou');
  await bad.none('msg', 200);

  // An app that comes back gets the room without the blocked person's messages, and knows who is blocked.
  a.close();
  await a.closed;
  const back = await connect('device-alpha-21', { sid: 'none' });
  const sync = await back.next('sync');
  assert.deepEqual(sync.log.map((e) => e.m), ['coucou']);
  assert.equal(sync.members.find((m) => m.i === bad.me).blocked, true);
  assert.equal(sync.members.find((m) => m.i === b.me).blocked, false);
  for (const x of [back, b, bad]) x.close();
});

test('the contact address is given to the app', async () => {
  const res = await fetch(`http://127.0.0.1:${PORT}/about`);
  assert.equal(res.status, 200);
  assert.ok('contact' in (await res.json()));
});

// Kept last among the chat tests: the ban also covers the IP address, which every test client shares.
// ---------------------------------------------------------------- cards and proposals

const manual = (device, card) => connect(device, card === undefined ? {} : { card }, { manual: true });

test('nobody chats before seeing the other card and accepting; both have to accept', async () => {
  const a = await manual('device-card-a1', { name: '  Léa  ', tags: ['music', 'travel', 'nope', 'books', 'art'] });
  const b = await manual('device-card-b1', { name: 'Kenji', tags: [] });
  a.send({ t: 'find', size: 2 });
  await a.next('waiting');
  b.send({ t: 'find', size: 2 });
  const [pa, pb] = [await a.next('proposal'), await b.next('proposal')];
  // Each sees the other: a name, a country, interests (at most three, only known ones).
  assert.deepEqual(pa.members.map((m) => [m.name, m.tags]), [['Kenji', []]]);
  assert.deepEqual(pb.members.map((m) => [m.name, m.tags]), [['Léa', ['music', 'travel', 'books']]]);
  assert.ok('country' in pa.members[0]);
  assert.equal(pa.size, 2);
  assert.ok(pa.ms > 0 && pa.ms <= 1000);
  // Nothing can be said yet.
  a.send({ t: 'msg', m: 'too early' });
  await b.none('msg', 150);
  await a.none('matched', 50);

  a.send({ t: 'answer', ok: true });
  assert.deepEqual([(await b.next('accepted')).have, 2], [1, 2]);
  await a.none('matched', 100);
  b.send({ t: 'answer', ok: true });
  const [ma, mb] = [await a.next('matched'), await b.next('matched')];
  assert.equal(ma.members[0].name, 'Kenji');
  assert.equal(mb.members[0].name, 'Léa');
  a.send({ t: 'msg', m: 'bonjour' });
  assert.equal((await b.next('msg')).m, 'bonjour');
  a.close();
  await b.next('ended');
  b.close();
});

test('passing sends both back to the line, and the two are not shown to each other again', async () => {
  const a = await manual('device-card-a2');
  const b = await manual('device-card-b2');
  a.send({ t: 'find', size: 2 });
  await a.next('waiting');
  b.send({ t: 'find', size: 2 });
  await a.next('proposal');
  await b.next('proposal');
  a.send({ t: 'answer', ok: true });
  b.send({ t: 'answer', ok: false });
  assert.equal((await b.next('passed')).by, 'you');
  assert.equal((await a.next('passed')).by, 'other');
  await a.none('proposal', 2300); // the queue is swept every 2 s: they are still not offered each other
  // Someone new is offered to the one who was passed on, who kept the head of the line.
  const c = await manual('device-card-c2');
  c.send({ t: 'find', size: 2 });
  assert.equal((await c.next('proposal')).members[0].name, a.name);
  await a.next('proposal');
  await b.none('proposal', 100);
  for (const one of [a, b, c]) one.send({ t: 'leave' });
  for (const one of [a, b, c]) one.close();
});

test('a proposal left unanswered runs out: whoever accepted goes on looking, the other stops', async () => {
  const a = await manual('device-card-a3');
  const b = await manual('device-card-b3');
  a.send({ t: 'find', size: 2 });
  await a.next('waiting');
  b.send({ t: 'find', size: 2 });
  await a.next('proposal');
  await b.next('proposal');
  a.send({ t: 'answer', ok: true });
  assert.equal((await b.next('passed', 2000)).by, 'time');
  assert.equal((await a.next('passed')).by, 'other');
  // "a" still waits; "b" is out of the line, and a new socket of theirs is told so.
  const a2 = await manual('device-card-a3');
  assert.equal((await a2.next('sync')).state, 'waiting');
  const b2 = await manual('device-card-b3');
  assert.equal((await b2.next('sync')).state, 'idle');
  a2.send({ t: 'leave' });
  a2.close();
  b2.close();
});

test('without a card that can be shown there is no search', async () => {
  for (const card of [null, { name: 'x' }, { name: 'call 0612345678' }, { name: 'me@mail' }, { name: 'a'.repeat(17) }, { name: 'see http://x.io' }]) {
    const c = await manual(`device-card-bad-${String(card?.name).length}`, card);
    c.send({ t: 'find', size: 2 });
    assert.equal((await c.next('card')).error, 'name');
    await c.none('waiting', 100);
    c.close();
  }
});

test('in a group everyone sees everyone and all have to accept; one pass sends the others back to the head of the line', async () => {
  const [a, b, c] = [await manual('device-card-a5'), await manual('device-card-b5'), await manual('device-card-c5')];
  for (const one of [a, b, c]) one.send({ t: 'find', size: 3 });
  const pa = await a.next('proposal');
  await b.next('proposal');
  await c.next('proposal');
  assert.deepEqual(pa.members.map((m) => m.name).sort(), [b.name, c.name].sort());
  a.send({ t: 'answer', ok: true });
  b.send({ t: 'answer', ok: true });
  c.send({ t: 'answer', ok: false });
  assert.equal((await a.next('passed')).by, 'other');
  assert.equal((await b.next('passed')).by, 'other');
  // A fourth person completes the group again, without the one who passed.
  const d = await manual('device-card-d5');
  d.send({ t: 'find', size: 3 });
  assert.deepEqual((await d.next('proposal')).members.map((m) => m.name).sort(), [a.name, b.name].sort());
  for (const one of [a, b, d]) one.send({ t: 'answer', ok: true });
  assert.equal((await a.next('matched')).members.length, 2);
  await c.none('matched', 100);
  for (const one of [a, b, c, d]) one.send({ t: 'leave' });
  for (const one of [a, b, c, d]) one.close();
});

test('a card can be reported or blocked from the proposal, before any chat', async () => {
  const a = await manual('device-card-a6');
  const bad = await manual('device-card-b6', { name: 'Rude name', tags: [] });
  a.send({ t: 'find', size: 2 });
  await a.next('waiting');
  bad.send({ t: 'find', size: 2 });
  await a.next('proposal');
  await bad.next('proposal');
  a.send({ t: 'report', reason: 'harassment' });
  await a.next('reported');
  assert.equal((await bad.next('passed')).by, 'other');
  const log = fs.readFileSync(path.join(dataDir, 'reports.jsonl'), 'utf8').trim().split('\n').map(JSON.parse);
  assert.equal(log.at(-1).reportedName, 'Rude name');
  assert.deepEqual(log.at(-1).transcript, []);
  const page = await (await fetch(`http://127.0.0.1:${PORT}/moderation?key=test-moderation-key`)).text();
  assert.ok(page.includes('Rude name'));

  const c = await manual('device-card-c6');
  c.send({ t: 'find', size: 2 });
  await c.next('proposal');
  await bad.next('proposal');
  c.send({ t: 'block' });
  assert.equal((await c.next('blocked')).target, undefined);
  assert.equal((await bad.next('passed')).by, 'other');
  for (const one of [a, bad, c]) one.send({ t: 'leave' });
  for (const one of [a, bad, c]) one.close();
});

test('an app that opens during a proposal is shown it again', async () => {
  const a = await manual('device-card-a7');
  const b = await manual('device-card-b7');
  a.send({ t: 'find', size: 2 });
  await a.next('waiting');
  b.send({ t: 'find', size: 2 });
  await a.next('proposal');
  a.send({ t: 'answer', ok: true });
  const a2 = await manual('device-card-a7');
  const sync = await a2.next('sync');
  assert.equal(sync.state, 'proposed');
  assert.equal(sync.proposal.members[0].name, b.name);
  assert.equal(sync.proposal.accepted, true);
  b.send({ t: 'answer', ok: true });
  await a2.next('matched');
  a2.send({ t: 'leave' });
  a2.close();
  b.close();
});

// ---------------------------------------------------------------- reports (the ban that ends this part also covers the test machine's address)

test('a sticker reaches the others by name, with an emoji for an app that does not know stickers', async () => {
  const [a, b] = await matchedPair('device-sticker-1', 'device-sticker-2');
  a.send({ t: 'sticker', s: 'hello' });
  assert.deepEqual(await b.next('msg'), { t: 'msg', m: '👋', s: 'hello', from: a.me, n: b.seq });
  // Anything that is not one of the app's stickers goes nowhere.
  a.send({ t: 'sticker', s: 'not-a-sticker' });
  a.send({ t: 'sticker', s: '<svg onload=alert(1)>' });
  a.send({ t: 'sticker' });
  await b.none('msg', 300);

  // An app that reopens gets the sticker back with the rest of the chat, and a report shows it.
  b.send({ t: 'msg', m: 'nice one' });
  await a.next('msg');
  a.close();
  const back = await connect('device-sticker-1', { sid: 'none' });
  const sync = await back.next('sync');
  assert.deepEqual(sync.log, [{ from: a.me, m: '👋', s: 'hello' }, { from: 3 - a.me, m: 'nice one' }]);
  b.send({ t: 'report', reason: 'other' });
  await b.next('reported');
  const log = fs.readFileSync(path.join(dataDir, 'reports.jsonl'), 'utf8').trim().split('\n').map(JSON.parse);
  assert.deepEqual(log.at(-1).transcript, [{ from: 'reported', m: '👋', s: 'hello' }, { from: 'reporter', m: 'nice one' }]);
  back.close();
  b.close();
});

test('stickers count against the same limit as messages', async () => {
  const [a, b] = await matchedPair('device-sticker-3', 'device-sticker-4');
  for (let i = 0; i < 12; i++) a.send({ t: 'sticker', s: 'laugh', id: i });
  assert.equal((await a.next('notice')).code, 'rate');
  a.close();
  b.close();
});

const clipFile = (name) => fs.readFileSync(path.join(root, 'test', 'fixtures', name));
const http = (pathAndQuery, init) => fetch(`http://127.0.0.1:${PORT}${pathAndQuery}`, init);

test('a voice message only goes between people who both switched them on; it is listened to from the server', async () => {
  const a = await connect('device-voice-1', { voice: true });
  const b = await connect('device-voice-2');
  await matchUp([a, b]);
  assert.equal(a.matched.members[0].voice, false);
  assert.equal(b.matched.members[0].voice, true);
  const m4a = clipFile('clip.m4a');
  const d = m4a.toString('base64');

  // The other person has not switched voice messages on: nothing is passed on.
  a.send({ t: 'voice', d, ms: 2000, id: 5 });
  assert.deepEqual(await a.next('notice'), { t: 'notice', code: 'voiceoff', id: 5, n: a.seq });
  await b.none('msg', 300);
  // They are told once that someone would like to, and decide for themselves.
  a.send({ t: 'vask' });
  assert.deepEqual(await b.next('vask'), { t: 'vask', from: a.me, n: b.seq });
  a.send({ t: 'vask' });
  await b.none('vask', 300);
  // Someone who has not switched them on cannot send one either.
  b.send({ t: 'voice', d, ms: 2000, id: 6 });
  assert.equal((await b.next('notice')).code, 'voiceoff');

  b.send({ t: 'vopt', on: true });
  assert.deepEqual(await a.next('vopt'), { t: 'vopt', from: b.me, on: true, n: a.seq });
  a.send({ t: 'voice', d, ms: 2000, id: 7 });
  const got = await b.next('msg');
  assert.equal(got.m, '🎤');
  assert.equal(got.from, a.me);
  assert.match(got.v.k, /^[0-9a-f]{32}$/);
  assert.deepEqual({ x: got.v.x, ms: got.v.ms }, { x: 'm4a', ms: 2000 });

  // The sound itself is fetched by its name: whole, or in pieces as phones ask for it.
  const whole = await http(`/voice/${got.v.k}.m4a`);
  assert.equal(whole.status, 200);
  assert.equal(whole.headers.get('content-type'), 'audio/mp4');
  assert.equal(whole.headers.get('accept-ranges'), 'bytes');
  assert.deepEqual(Buffer.from(await whole.arrayBuffer()), m4a);
  const piece = await http(`/voice/${got.v.k}.m4a`, { headers: { range: 'bytes=10-109' } });
  assert.equal(piece.status, 206);
  assert.equal(piece.headers.get('content-range'), `bytes 10-109/${m4a.length}`);
  assert.deepEqual(Buffer.from(await piece.arrayBuffer()), m4a.subarray(10, 110));
  const tail = await http(`/voice/${got.v.k}.m4a`, { headers: { range: 'bytes=-50' } });
  assert.deepEqual(Buffer.from(await tail.arrayBuffer()), m4a.subarray(m4a.length - 50));
  assert.equal((await http(`/voice/${got.v.k}.m4a`, { headers: { range: `bytes=${m4a.length}-` } })).status, 416);
  assert.equal((await http(`/voice/${got.v.k}.webm`)).status, 404);
  assert.equal((await http(`/voice/${'0'.repeat(32)}.m4a`)).status, 404);

  // What is not a sound file, or claims an impossible length, is refused.
  a.send({ t: 'voice', d: Buffer.from('<script>alert(1)</script> is not a sound').toString('base64'), ms: 2000, id: 8 });
  assert.deepEqual(await a.next('notice'), { t: 'notice', code: 'voicebad', id: 8, n: a.seq });
  a.send({ t: 'voice', d, ms: 90_000, id: 9 });
  assert.equal((await a.next('notice')).code, 'voicebad');
  await b.none('msg', 300);

  // A browser's recording (Opus in WebM) is taken too.
  b.send({ t: 'voice', d: clipFile('clip.webm').toString('base64'), ms: 1900 });
  const answer = await a.next('msg');
  assert.equal(answer.v.x, 'webm');
  assert.equal((await http(`/voice/${answer.v.k}.webm`)).headers.get('content-type'), 'audio/webm');

  // An app that reopens gets the voice messages back with the rest of the chat.
  a.close();
  const back = await connect('device-voice-1', { sid: 'none', voice: true });
  const sync = await back.next('sync');
  assert.deepEqual(sync.log, [{ from: a.me, m: '🎤', v: got.v }, { from: b.me, m: '🎤', v: answer.v }]);
  assert.equal(sync.members[0].voice, true);

  // A report carries the recordings to the moderator, who can listen to them; nobody else can.
  b.send({ t: 'report', reason: 'harassment' });
  await b.next('reported');
  const report = fs.readFileSync(path.join(dataDir, 'reports.jsonl'), 'utf8').trim().split('\n').map(JSON.parse).at(-1);
  assert.deepEqual(report.transcript.map((line) => [line.from, line.m, line.v.x, line.v.ms]), [['reported', '🎤', 'm4a', 2000], ['reporter', '🎤', 'webm', 1900]]);
  const file = report.transcript[0].v.f;
  assert.match(file, new RegExp(`^${report.id}-0\\.m4a$`));
  assert.deepEqual(fs.readFileSync(path.join(dataDir, 'voices', file)), m4a);
  assert.equal(JSON.stringify(report).includes(d.slice(0, 40)), false, 'the report log holds no sound, only the name of its file');
  const page = await (await http('/moderation?key=test-moderation-key')).text();
  assert.ok(page.includes(`<audio controls preload="none" src="/moderation/voice?key=test-moderation-key&amp;f=${file}">`));
  const kept = await http(`/moderation/voice?key=test-moderation-key&f=${file}`);
  assert.equal(kept.status, 200);
  assert.deepEqual(Buffer.from(await kept.arrayBuffer()), m4a);
  assert.equal((await http(`/moderation/voice?f=${file}`)).status, 404);
  assert.equal((await http(`/moderation/voice?key=wrong&f=${file}`)).status, 404);
  assert.equal((await http('/moderation/voice?key=test-moderation-key&f=../state.json')).status, 404);
  back.close();
  b.close();
});

test('in a group a voice message reaches those who take them and nobody else', async () => {
  const a = await connect('device-voice-3', { voice: true });
  const b = await connect('device-voice-4', { voice: true });
  const c = await connect('device-voice-5');
  await matchUp([a, b, c]);
  a.send({ t: 'voice', d: clipFile('clip.m4a').toString('base64'), ms: 1200 });
  assert.equal((await b.next('msg')).v.ms, 1200);
  await c.none('msg', 300);
  c.send({ t: 'msg', m: 'what are you two up to?' });
  await a.next('msg');
  // Reopening the app does not show them to the person who does not take them.
  c.close();
  const back = await connect('device-voice-5', { sid: 'none' });
  assert.deepEqual((await back.next('sync')).log, [{ from: c.me, m: 'what are you two up to?' }]);
  // Switching them off again stops them coming.
  b.send({ t: 'vopt', on: false });
  assert.deepEqual(await a.next('vopt'), { t: 'vopt', from: b.me, on: false, n: a.seq });
  a.send({ t: 'voice', d: clipFile('clip.m4a').toString('base64'), ms: 1200, id: 3 });
  assert.equal((await a.next('notice')).code, 'voiceoff');
  for (const one of [a, b, back]) one.close();
});

test('voice messages are limited: a handful in a row, then one every few seconds', async () => {
  const a = await connect('device-voice-6', { voice: true });
  const b = await connect('device-voice-7', { voice: true });
  await matchUp([a, b]);
  const d = clipFile('clip.m4a').toString('base64');
  for (let i = 0; i < 6; i++) a.send({ t: 'voice', d, ms: 1000, id: i });
  assert.deepEqual(await a.next('notice'), { t: 'notice', code: 'rate', id: 4, n: a.seq });
  a.close();
  b.close();
});

test('someone who writes they are under 18 is taken out at once and kept out', async () => {
  const [kid, adult] = await matchedPair('device-kid-age-1', 'device-adult-age-1');
  adult.send({ t: 'msg', m: 'how old are you?' });
  await kid.next('msg');
  kid.send({ t: 'msg', m: '15' });
  const banned = await kid.next('banned');
  assert.equal(banned.why, 'age');
  assert.ok(banned.until > Date.now() + 300 * 24 * 3600_000);
  await kid.closed;
  // The message is not passed on; the chat ends for the other person.
  assert.equal((await adult.next('left')).from, kid.me);
  await adult.none('msg', 200);

  // The device is refused when it comes back, and told why.
  const again = new WebSocket(`ws://127.0.0.1:${PORT}/ws`);
  const first = await new Promise((resolve) => {
    again.on('open', () => again.send(JSON.stringify({ t: 'hello', device: 'device-kid-age-1', v: 4 })));
    again.on('message', (d) => resolve(JSON.parse(String(d))));
  });
  assert.equal(first.t, 'banned');
  assert.equal(first.why, 'age');

  // The moderator sees the one message that says so, nothing else from the chat.
  const log = fs.readFileSync(path.join(dataDir, 'reports.jsonl'), 'utf8').trim().split('\n').map(JSON.parse);
  assert.equal(log.at(-1).reason, 'age');
  assert.deepEqual(log.at(-1).transcript, [{ from: 'reported', m: '15' }]);
  adult.close();
});

test('an adult saying their age, or a number that is not an age, changes nothing', async () => {
  const [a, b] = await matchedPair('device-adult-age-2', 'device-adult-age-3');
  a.send({ t: 'msg', m: "I'm 25, and I'm 15 minutes late" });
  assert.equal((await b.next('msg')).m, "I'm 25, and I'm 15 minutes late");
  b.send({ t: 'msg', m: '15' });
  assert.equal((await a.next('msg')).m, '15');
  a.close();
  b.close();
});

test('when someone names another app or gives a number, the others get a safety reminder once per chat', async () => {
  const [a, b] = await matchedPair('device-elsewhere-1', 'device-elsewhere-2');
  a.send({ t: 'msg', m: 'hello' });
  await b.next('msg');
  await b.none('notice', 150);
  a.send({ t: 'msg', m: "t'as snap ?" });
  // The message goes through, then the reminder.
  assert.equal((await b.next('msg')).m, "t'as snap ?");
  assert.equal((await b.next('notice')).code, 'safety');
  await a.none('notice', 150);
  a.send({ t: 'msg', m: 'ou ton numéro, 06 12 34 56 78' });
  await b.next('msg');
  await b.none('notice', 200);
  // The other way round, the first person is reminded too.
  b.send({ t: 'msg', m: 'my insta is b.b' });
  await a.next('msg');
  assert.equal((await a.next('notice')).code, 'safety');
  a.close();
  b.close();
});

test('one report about a minor suspends the person at once; the moderator then bans or lifts', async () => {
  const [reporter, suspect] = await matchedPair('device-minor-rep-1', 'device-minor-sus-1');
  suspect.send({ t: 'msg', m: 'tu es en quelle classe' });
  await reporter.next('msg');
  reporter.send({ t: 'report', reason: 'minor' });
  await reporter.next('reported');
  const banned = await suspect.next('banned');
  assert.equal(banned.why, 'review');
  assert.ok(banned.until > Date.now() + 71 * 3600_000 && banned.until <= Date.now() + 72 * 3600_000);
  await suspect.closed;

  const page = async () => (await fetch(`http://127.0.0.1:${PORT}/moderation?key=test-moderation-key`)).text();
  const html = await page();
  assert.match(html, /class="urgent"/);
  assert.match(html, /suspendue en attendant ta décision/);
  const id = /<article id="r([0-9a-f]{16})" class="urgent">\s*<header><b>Mineur ou mise en danger/.exec(html)[1];
  const decide = (action, key = 'test-moderation-key') =>
    fetch(`http://127.0.0.1:${PORT}/moderation/decide?key=${key}`, {
      method: 'POST',
      headers: { 'content-type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({ id, action }),
      redirect: 'manual',
    });
  // Without the key there is no such page, and nothing changes.
  assert.equal((await decide('lift', 'wrong')).status, 404);
  assert.match(await page(), /suspendue en attendant ta décision/);

  // Lifted: the person is let back in.
  assert.equal((await decide('lift')).status, 303);
  assert.match(await page(), /classé sans suite, suspension levée/);
  const back = await connect('device-minor-sus-1');
  assert.equal(back.ready.t, 'ready');

  // Banned while in the app: taken out right away, for good.
  assert.equal((await decide('ban')).status, 303);
  const out = await back.next('banned');
  assert.equal(out.why, 'mod');
  assert.ok(out.until > Date.now() + 50 * 365 * 24 * 3600_000);
  assert.match(await page(), /bannie définitivement par toi/);
  reporter.close();
});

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
    again.on('open', () => again.send(JSON.stringify({ t: 'hello', device: 'device-bad-5', v: 3 })));
    again.on('message', (d) => resolve(JSON.parse(String(d))));
  });
  assert.equal(first.t, 'banned');
  a.close();
  c.close();
});

test('the legal and support pages are served in the 14 languages of the app', async () => {
  const get = async (path, headers = {}) => (await fetch(`http://127.0.0.1:${PORT}${path}`, { headers })).text();
  assert.match(await get('/legal?lang=fr'), /Règles et confidentialité/);
  assert.match(await get('/legal?lang=en'), /Rules and privacy/);
  assert.match(await get('/legal', { 'accept-language': 'fr-FR,fr;q=0.9' }), /Conservés 90 jours/);
  assert.match(await get('/legal', { 'accept-language': 'nl-NL,sv;q=0.8' }), /Kept for 90 days/);
  assert.match(await get('/legal', { 'accept-language': 'nl-NL,de-DE;q=0.8' }), /<html lang="de"/);
  assert.match(await get('/support?lang=en'), /Help and contact/);
  assert.match(await get('/support?lang=fr'), /Aide et contact/);
  assert.match(await get('/legal?lang=zh-Hans'), /<html lang="zh-Hans" dir="ltr"/);
  assert.match(await get('/legal?lang=ar'), /<html lang="ar" dir="rtl"/);

  const english = { legal: await get('/legal?lang=en'), support: await get('/support?lang=en') };
  // Letters are stored, unlike the chat: the pages say so, with the app's own words for the share permission.
  assert.match(english.legal, /<h2>Letters<\/h2>[\s\S]*“It may be shared”[\s\S]*deleted 90 days after/);
  assert.match(english.support, /How do letters work\?/);
  assert.match(await get('/legal?lang=fr'), /« Elle peut être partagée »/);
  const count = (html, tag) => html.split(`<${tag}>`).length;
  for (const lang of ['fr', 'es', 'pt', 'de', 'it', 'ru', 'ar', 'hi', 'zh', 'ja', 'ko', 'id', 'tr']) {
    for (const page of ['legal', 'support']) {
      const html = await get(`/${page}?lang=${lang}`);
      assert.match(html, new RegExp(`<html lang="${lang === 'zh' ? 'zh-Hans' : lang}"`), `${page} ${lang}`);
      assert.equal(count(html, 'h2'), count(english[page], 'h2'), `${page} ${lang}: sections`);
      assert.equal(count(html, 'li'), count(english[page], 'li'), `${page} ${lang}: list items`);
      assert.ok(!html.includes('${'), `${page} ${lang}: a placeholder was left unfilled`);
      assert.ok(!html.includes('undefined'), `${page} ${lang}: a value is missing`);
    }
    assert.match(await get(`/legal?lang=${lang}`), /90/, `legal ${lang}: retention period`);
    assert.ok((await get(`/support?lang=${lang}`)).includes(`href="/legal?lang=${lang}"`), `support ${lang}: link to the rules`);
  }
});

test('the moderation page needs its key and shows the reports on file', async () => {
  const get = (path) => fetch(`http://127.0.0.1:${PORT}${path}`);
  assert.equal((await get('/moderation')).status, 404);
  assert.equal((await get('/moderation?key=wrong')).status, 404);
  const res = await get('/moderation?key=test-moderation-key');
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('cache-control'), 'no-store');
  const html = await res.text();
  // Earlier tests filed reports: they are listed with the messages that came with them.
  assert.match(html, /signalement\(s\) en mémoire/);
  assert.match(html, /<article id="r[0-9a-f]{16}"/);
  assert.match(html, /Personne signalée/);
});

test('the child safety standards are published, with the contact', async () => {
  const get = async (path) => (await fetch(`http://127.0.0.1:${PORT}${path}`)).text();
  const en = await get('/safety?lang=en');
  assert.match(en, /Child safety standards/);
  assert.match(en, /com\.padelup\.somewho/);
  assert.match(en, /72 hours at most/);
  assert.match(await get('/safety?lang=fr'), /Normes de sécurité des enfants/);
  // A language without its own text gets the English one.
  assert.match(await get('/safety?lang=ja'), /Child safety standards/);
});

test('health endpoint reports the online count', async () => {
  const res = await fetch(`http://127.0.0.1:${PORT}/health`);
  const body = await res.json();
  assert.equal(body.ok, true);
  assert.equal(typeof body.online, 'number');
});

test('letters are served next to the chat, under /v1', async () => {
  const headers = { 'x-device': 'device-letters-0001', 'x-lang': 'fr', 'content-type': 'application/json' };
  const hello = await (await fetch(`http://127.0.0.1:${PORT}/v1/hello`, { method: 'POST', headers, body: '{}' })).json();
  assert.equal(hello.ok, true);
  assert.equal(hello.box.received.length, 1, 'the welcome letter');
  const sent = await (await fetch(`http://127.0.0.1:${PORT}/v1/letters`, { method: 'POST', headers, body: JSON.stringify({ text: 'Bonjour à toi qui lis cette lettre, où que tu sois.', share: true }) })).json();
  assert.equal(sent.ok, true);
  assert.equal(sent.box.sent[0].share, true);
  const stats = await (await fetch(`http://127.0.0.1:${PORT}/stats`)).json();
  assert.deepEqual(stats.letters, { delivered: 0, waiting: 1 });
  assert.equal((await fetch(`http://127.0.0.1:${PORT}/moderation/letters`)).status, 404);
});
