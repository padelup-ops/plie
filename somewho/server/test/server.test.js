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
function connect(device, hello = {}) {
  const ws = new WebSocket(`ws://127.0.0.1:${PORT}/ws`);
  const inbox = [];
  const waiters = [];
  ws.on('message', (d) => {
    const msg = JSON.parse(String(d));
    if (typeof msg.n === 'number') c.seq = msg.n;
    const i = waiters.findIndex((w) => w.t === msg.t);
    if (i !== -1) waiters.splice(i, 1)[0].resolve(msg);
    else inbox.push(msg);
  });
  const c = {
    ws,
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
      c.send({ t: 'hello', device, v: 3, ...hello });
      c.ready = await c.next('ready');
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

test('someone waiting with the app closed is matched and notified; without notifications they are skipped', async () => {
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
  const match = await y.next('matched');
  assert.deepEqual(match.members.map((m) => m.away), [true]);
  // The server is another process: give it a moment to write the notification down.
  for (let i = 0; i < 20 && pushes().length === before; i++) await sleep(25);
  const sent = pushes().slice(before);
  assert.equal(sent.length, 1);
  assert.equal(sent[0].payload.aps.alert.title, 'Your chat is ready');

  const x3 = await connect('device-alpha-12', { sid: x.ready.sid, seq: x.seq });
  await x3.next('matched');
  assert.equal((await y.next('away')).on, false);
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
  assert.match(html, /<article>/);
  assert.match(html, /Personne signalée/);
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
