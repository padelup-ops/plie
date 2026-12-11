import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import http from 'node:http';
import { lettersConfig as loadConfig, stableSalt } from '../src/letters/config.js';
import { createLetters } from '../src/letters/app.js';
import { createFilter } from '../src/letters/filter.js';
import { isModerator, lettersModerationPage } from '../src/legal.js';
import { createPusher } from '../src/push.js';

/** The letters on a server of their own, as index.js mounts them next to the chat. */
function createApp(config, { now, log, chatBan } = {}) {
  const pusher = createPusher({ logFile: config.pushLog }, log);
  const letters = createLetters(config, { pusher, now, log, chatBan });
  const server = http.createServer((req, res) => {
    const url = new URL(req.url ?? '/', 'http://localhost');
    res.setHeader('access-control-allow-origin', '*');
    if (url.pathname.startsWith('/v1/')) return letters.handle(req, res, url);
    if (url.pathname === '/moderation' && isModerator(url.searchParams.get('key'), 'test-moderation-key')) {
      res.setHeader('content-type', 'text/html; charset=utf-8');
      return res.end(lettersModerationPage(letters.post.reports(), { retentionDays: 90, banThreshold: config.reportBanThreshold, windowDays: 30, banDays: 30 }));
    }
    res.statusCode = 404;
    res.end('Not found');
  });
  return { server, post: letters.post, close: () => new Promise((resolve) => server.close(() => resolve(letters.close()))) };
}

const dataDir = fs.mkdtempSync(path.join(os.tmpdir(), 'somewho-letters-'));
const pushLog = path.join(dataDir, 'push.jsonl');
let app;
let base;
/** The tests move the clock themselves. */
let clock = Date.now();
const HOUR = 3600_000;
const DAY = 24 * HOUR;

const pushes = () =>
  fs.existsSync(pushLog) ? fs.readFileSync(pushLog, 'utf8').trim().split('\n').filter(Boolean).map(JSON.parse) : [];

/** A person: their app's secret id, the country their requests come from, their language. */
function person(name, country = 'FR', lang = 'fr', at = base) {
  const headers = { 'x-device': `device-${name}-0001`, 'x-country-code': country, 'x-lang': lang, 'content-type': 'application/json' };
  const call = async (method, route, body) => {
    const res = await fetch(`${at}/v1${route}`, { method, headers, body: body ? JSON.stringify(body) : undefined });
    return { status: res.status, ...(await res.json()) };
  };
  return {
    hello: (body = {}) => call('POST', '/hello', body),
    box: async () => (await call('GET', '/box')).box,
    send: (text, more = {}) => call('POST', '/letters', { text, ...more }),
    open: (id) => call('POST', `/letters/${id}/open`),
    reply: (id, text) => call('POST', `/letters/${id}/reply`, { text }),
    report: (id, reason) => call('POST', `/letters/${id}/report`, { reason }),
    block: (id) => call('POST', `/letters/${id}/block`),
    remove: (id) => call('DELETE', `/letters/${id}`),
    erase: () => call('DELETE', '/me'),
  };
}
const LETTER = 'Bonjour à toi qui lis cette lettre, où que tu sois dans le monde.';
/** Letters from other people only (not the welcome letter). */
const fromPeople = (box) => box.received.filter((l) => !l.team);

const quiet = { error() {}, warn() {}, log() {} };
const started = [];
/** A post office of its own, with nobody in it yet. */
async function start(env = {}) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'somewho-letters-'));
  const config = { ...loadConfig({ DATA_DIR: dir, LETTER_REPORT_BAN_THRESHOLD: '2', ...env }), pushLog: path.join(dir, 'push.jsonl') };
  const { chatBan } = env;
  const one = createApp(config, { now: () => clock, log: quiet, chatBan });
  await new Promise((resolve) => one.server.listen(0, '127.0.0.1', resolve));
  started.push(one);
  const url = `http://127.0.0.1:${one.server.address().port}`;
  return { app: one, url, person: (name, country, lang) => person(name, country, lang, url) };
}

before(async () => {
  const config = { ...loadConfig({ DATA_DIR: dataDir, LETTER_REPORT_BAN_THRESHOLD: '2', LETTERS_PER_DAY: '6' }), pushLog };
  app = createApp(config, { now: () => clock, log: quiet });
  await new Promise((resolve) => app.server.listen(0, '127.0.0.1', resolve));
  base = `http://127.0.0.1:${app.server.address().port}`;
});
after(() => Promise.all([app, ...started].map((one) => one.close())));

test('a new mailbox holds a welcome letter that cannot be answered', async () => {
  const a = person('welcome');
  const { box } = await a.hello();
  assert.equal(box.received.length, 1);
  assert.equal(box.received[0].team, true);
  assert.equal(box.owed, 0);
  assert.deepEqual(box.limits, { letter: 300, reply: 300, min: 20 });
  assert.equal((await a.reply(box.received[0].id, 'merci')).error, 'gone');
  assert.equal((await a.report(box.received[0].id, 'spam')).error, 'gone');
  assert.equal((await a.hello()).box.received.length, 1, 'no second welcome letter');
});

test('a letter goes to one person, who answers once; the writer gets the next letter', async () => {
  const a = person('alice', 'FR', 'fr');
  const b = person('bruno', 'BR', 'pt');
  const c = person('chloe', 'JP', 'ja');
  await a.hello({ push: 'a1'.repeat(32) });
  await b.hello({ push: 'b2'.repeat(32) });
  await c.hello();

  const sent = await a.send(LETTER);
  assert.equal(sent.ok, true);
  assert.equal(sent.box.owed, 1);
  assert.equal(sent.box.sent[0].state, 'waiting');
  assert.equal(fromPeople(await b.box()).length, 0, 'nothing is delivered to someone who has not written');

  clock += 1000;
  const fromB = await b.send('Olá! Escrevo do Brasil, onde hoje chove sem parar.');
  // Each gets the other's letter, and nobody else does.
  const got = fromPeople(fromB.box);
  assert.equal(got.length, 1);
  assert.equal(got[0].text, LETTER);
  assert.equal(got[0].country, 'FR');
  assert.equal(got[0].opened, false);
  assert.equal(fromB.box.owed, 0);
  const boxA = await a.box();
  assert.equal(fromPeople(boxA)[0].country, 'BR');
  assert.equal(boxA.sent[0].state, 'delivered');
  assert.equal(boxA.sent[0].country, 'BR');
  assert.equal(fromPeople(await c.box()).length, 0);

  // Both were told by notification, in their own language, with the flag of where it was written.
  const notes = pushes();
  const toB = notes.find((n) => n.token.value === 'b2'.repeat(32));
  assert.equal(toB.payload.aps.alert.title, 'Chegou uma carta');
  assert.match(toB.payload.aps.alert.body, /^🇫🇷 Bonjour/);
  assert.equal(toB.payload.aps.badge, 2, 'the welcome letter and this one are unread');
  assert.equal(notes.find((n) => n.token.value === 'a1'.repeat(32)).payload.aps.alert.title, 'Une lettre est arrivée');

  // The reader opens it, then answers: once.
  assert.equal((await b.open(got[0].id)).ok, true);
  assert.equal((await a.box()).sent[0].state, 'opened');
  assert.equal((await c.reply(got[0].id, 'moi aussi')).error, 'gone', 'only the reader may answer');
  assert.equal((await a.reply(got[0].id, 'à moi-même')).error, 'gone');
  const replied = await b.reply(got[0].id, 'Obrigado pela carta!');
  assert.equal(replied.ok, true);
  assert.deepEqual(fromPeople(replied.box)[0].reply.text, 'Obrigado pela carta!');
  assert.equal((await b.reply(got[0].id, 'mais uma')).error, 'replied');

  const after = (await a.box()).sent[0];
  assert.equal(after.state, 'replied');
  assert.equal(after.reply.text, 'Obrigado pela carta!');
  assert.equal(after.reply.seen, false);
  const replyNote = pushes().at(-1);
  assert.equal(replyNote.payload.aps.alert.title, 'Quelqu’un a répondu à ta lettre');
  assert.equal(replyNote.payload.kind, 'reply');
  assert.match(replyNote.payload.aps.alert.body, /^🇧🇷 Obrigado/);
  await a.open(after.id);
  assert.equal((await a.box()).sent[0].reply.seen, true);
});

test('letters that break the rules are turned down, with the reason', async () => {
  const a = person('rules');
  await a.hello();
  assert.equal((await a.send('trop court')).error, 'short');
  assert.equal((await a.send('x'.repeat(301))).error, 'long');
  assert.equal((await a.send('Viens voir mon site www.exemple.com il est super bien')).error, 'link');
  assert.equal((await a.send('Écris-moi à jean.dupont@exemple.fr quand tu veux')).error, 'contact');
  assert.equal((await a.send('Mon numéro est le 06 12 34 56 78, appelle-moi')).error, 'contact');
  assert.equal((await a.send('Ajoute-moi sur Instagram, on parlera mieux là-bas')).error, 'contact');
  assert.equal((await a.send('Retrouve-moi, mon pseudo est @jean_dupont partout')).error, 'contact');
  assert.equal((await a.send('Je n’en peux plus, j’ai envie de mourir ce soir')).error, 'care');
  assert.equal((await a.send('I keep thinking that I want to kill myself lately')).error, 'care');
  const box = await a.box();
  assert.equal(box.sent.length, 0);
  assert.equal(box.owed, 0);
  // Ordinary sadness, numbers and dots are fine.
  assert.equal((await a.send('Ma grand-mère est morte en 2019. Elle me manque. Et toi, qui te manque ?')).ok, true);
});

test('the filter leaves ordinary sentences alone', () => {
  const check = createFilter();
  for (const text of [
    'Il est 23 h 45 et je regarde la neige tomber depuis le 12e étage.',
    'I ran 10 km today, my first since 2021. Proud of myself.',
    'Signal faible ici, mais la ligne de bus 42 passe encore.',
    'What a snap decision that was. No regrets, though.',
  ]) {
    assert.equal(check(text), null, text);
  }
});

test('no more than three letters wait at once, and withdrawing one gives back the place', async () => {
  const office = await start({ LETTERS_PER_DAY: '5' });
  const a = office.person('prolific');
  for (let i = 1; i <= 3; i += 1) assert.equal((await a.send(`${LETTER} Numéro ${i}.`)).ok, true);
  let box = await a.box();
  assert.equal(box.owed, 3);
  assert.equal((await a.send(`${LETTER} Une de trop.`)).error, 'waiting');
  assert.equal((await a.remove(box.sent[0].id)).ok, true);
  box = await a.box();
  assert.equal(box.sent.length, 2);
  assert.equal(box.owed, 2, 'the letter owed in exchange goes with it');
  // Five a day in this test: three are gone, two more pass, the next is refused until tomorrow.
  assert.equal((await a.send(`${LETTER} Quatrième.`)).ok, true);
  await a.remove((await a.box()).sent[0].id);
  assert.equal((await a.send(`${LETTER} Cinquième.`)).ok, true);
  await a.remove((await a.box()).sent[0].id);
  assert.equal((await a.send(`${LETTER} Sixième.`)).error, 'rate');
  clock += DAY + 1000;
  assert.equal((await a.send(`${LETTER} Le lendemain.`)).ok, true);
});

test('a block takes the letter out of the mailbox and keeps the two apart, without a report', async () => {
  const office = await start();
  const writer = office.person('writer', 'DE', 'de');
  const reader = office.person('reader', 'ES', 'es');
  await writer.hello();
  await reader.hello();

  const first = await writer.send('Das ist ein Brief, den jemand lieber nicht mehr sehen möchte.');
  clock += 1000;
  const got = fromPeople((await reader.send('Hola, escribo desde Sevilla, donde hace mucho calor hoy.')).box)[0];
  assert.equal(got.id, first.id);
  const blocked = await reader.block(got.id);
  assert.equal(blocked.ok, true);
  assert.equal(fromPeople(blocked.box).length, 0, 'gone from the mailbox');
  assert.equal(blocked.box.owed, 0, 'a block does not earn another letter');
  assert.equal((await reader.reply(got.id, 'no')).error, 'gone');
  assert.equal(office.app.post.reports().length, 0, 'nothing went to moderation');
  // The writer is not told.
  assert.equal((await writer.box()).sent.find((l) => l.id === first.id).state, 'delivered');

  // The writer's next letter never goes to the person who blocked them.
  clock += 1000;
  const second = await writer.send('Noch ein Brief von mir, diesmal über das Wetter in Hamburg.');
  clock += 1000;
  const next = await reader.send('Otra carta desde Sevilla: hoy por fin ha llovido un poco.');
  assert.equal(fromPeople(next.box).some((l) => l.id === second.id), false);

  // The welcome letter cannot be blocked.
  const team = (await reader.box()).received.find((l) => l.team);
  assert.equal((await reader.block(team.id)).error, 'gone');
});

test('a report hides the letter, keeps the two apart and suspends after several reporters', async () => {
  const office = await start();
  const bad = office.person('bad', 'DE', 'de');
  const r1 = office.person('reader1', 'ES', 'es');
  const r2 = office.person('reader2', 'IT', 'it');
  await bad.hello();
  await r1.hello();
  await r2.hello();

  const first = await bad.send('Das ist ein gemeiner Brief voller Beleidigungen gegen dich.');
  clock += 1000;
  const target = fromPeople((await r1.send('Hola, escribo desde Sevilla, donde hace mucho calor hoy.')).box)[0];
  assert.equal(target.id, first.id);
  assert.equal((await r1.report(target.id, 'nonsense')).error, 'reason');
  const reported = await r1.report(target.id, 'harassment');
  assert.equal(reported.ok, true);
  assert.equal(fromPeople(reported.box).length, 0, 'gone from the mailbox');
  assert.equal(reported.box.owed, 1, 'another letter is owed to the reader');
  assert.equal((await r1.report(target.id, 'harassment')).error, 'gone', 'one report per letter');
  assert.equal((await r1.reply(target.id, 'no')).error, 'gone');
  // The writer is not told: for them the letter was simply delivered.
  assert.equal((await bad.box()).sent.find((l) => l.id === first.id).state, 'delivered');

  // The writer's next letter never goes to the person who reported them, though a letter is owed to that person.
  clock += 1000;
  const second = await bad.send('Noch ein Brief von mir, diesmal ein bisschen netter gemeint.');
  assert.equal(second.box.sent.find((l) => l.id === second.id).state, 'waiting');
  assert.equal(fromPeople(await r1.box()).length, 0);

  // A second reader gets it and reports it too: two different reporters, the writer is suspended.
  clock += 1000;
  const letter2 = fromPeople((await r2.send('Ciao, scrivo da Torino. Oggi ho imparato a fare il pane.')).box)[0];
  assert.equal(letter2.id, second.id);
  // Meanwhile reader1, who was owed a letter, received reader2's.
  assert.equal(fromPeople(await r1.box())[0].country, 'IT');
  assert.equal((await r2.report(letter2.id, 'harassment')).ok, true);

  const suspended = await bad.box();
  assert.ok(suspended.banned > clock);
  const refused = await bad.send('Ein dritter Brief, der nicht mehr verschickt werden darf.');
  assert.equal(refused.error, 'banned');
  assert.equal(refused.status, 403);
  assert.ok(refused.until > clock);
  assert.equal(suspended.owed, 0, 'nothing more is owed to someone suspended');

  // The moderation page lists what was reported.
  assert.equal((await fetch(`${office.url}/moderation`)).status, 404);
  assert.equal((await fetch(`${office.url}/moderation?key=nope`)).status, 404);
  const page = await (await fetch(`${office.url}/moderation?key=test-moderation-key`)).text();
  assert.match(page, /gemeiner Brief/);
  assert.match(page, /suspendue automatiquement/);

  // The suspension lifts by itself.
  clock += 31 * DAY;
  assert.equal((await bad.box()).banned, 0);
});

test('the writer can report a reply; it disappears for them', async () => {
  const office = await start();
  const w = office.person('writer2', 'CA', 'en');
  const r = office.person('replier2', 'MX', 'es');
  const mine = await w.send('Hello from Montreal. It snowed all night and the city is silent.');
  clock += 1000;
  const got = fromPeople((await r.send('Hola desde Oaxaca. Hoy hay fiesta en la calle y música.')).box)[0];
  assert.equal(got.id, mine.id);
  await r.reply(got.id, 'Una respuesta muy desagradable para ti.');
  assert.equal((await w.box()).sent.find((l) => l.id === mine.id).state, 'replied');
  const out = await w.report(mine.id, 'harassment');
  assert.equal(out.ok, true);
  const letter = out.box.sent.find((l) => l.id === mine.id);
  assert.equal(letter.reply, null);
  assert.equal(letter.state, 'opened');
  assert.equal((await w.report(mine.id, 'harassment')).error, 'gone');
  assert.match(await (await fetch(`${office.url}/moderation?key=test-moderation-key`)).text(), /Réponse signalée/);
});

test('a letter first looks for a reader who shares its language', async () => {
  const office = await start();
  // One person writes in Japanese, then, their phone switched to French, in French: two letters wait.
  const inJapanese = office.person('polyglot', 'JP', 'ja');
  const inFrench = office.person('polyglot', 'JP', 'fr');
  const older = await inJapanese.send('こんにちは。今日は雪が降っています。あなたの街はどうですか。');
  clock += 1000;
  const newer = await inFrench.send('Bonjour, il neige chez moi ce matin, tout est blanc et calme.');
  clock += 1000;
  // A French reader gets the French letter, though the Japanese one has waited longer.
  const reader = office.person('lecteur', 'BE', 'fr');
  const got = fromPeople((await reader.send('Salut de Bruxelles, où il pleut comme toujours en décembre.')).box);
  assert.equal(got.length, 1);
  assert.equal(got[0].id, newer.id);
  // After six hours without a reader of its language, a letter goes to anyone.
  clock += 7 * HOUR;
  const other = office.person('lectrice', 'CH', 'fr');
  const next = fromPeople((await other.send('Bonjour de Genève, le lac est gris et les cygnes ont froid.')).box);
  assert.equal(next[0].id, older.id);
});

test('erasing a mailbox deletes what its owner wrote', async () => {
  const office = await start();
  const a = office.person('eraser', 'FR', 'fr');
  const b = office.person('keeper', 'SE', 'en');
  const mine = await a.send('Une lettre que je vais effacer juste après son arrivée chez toi.');
  clock += 1000;
  const theirs = await b.send('A letter from Sweden that the other person will answer shortly.');
  const got = fromPeople(await a.box()).find((l) => l.id === theirs.id);
  await a.reply(got.id, 'Ma réponse, qui doit disparaître aussi.');
  assert.equal((await b.box()).sent.find((l) => l.id === theirs.id).reply.text, 'Ma réponse, qui doit disparaître aussi.');

  assert.equal((await a.erase()).ok, true);
  const boxB = await b.box();
  assert.equal(fromPeople(boxB).some((l) => l.id === mine.id), false, 'the letter is gone from the reader’s mailbox');
  assert.equal(boxB.sent.find((l) => l.id === theirs.id).reply, null, 'and so is the reply');
  // The app starts again from a fresh mailbox.
  const fresh = await a.box();
  assert.equal(fresh.sent.length, 0);
  assert.equal(fresh.received.length, 1);
  assert.equal(fresh.received[0].team, true);
});

test('letters are deleted at the end of their retention period', async () => {
  const office = await start();
  const a = office.person('old1');
  const b = office.person('old2');
  const letter = await a.send(LETTER);
  clock += 1000;
  const got = fromPeople((await b.send(`${LETTER} Et la mienne.`)).box)[0];
  await b.report(got.id, 'spam');
  assert.equal(office.app.post.stats().delivered, 2);
  assert.match(await (await fetch(`${office.url}/moderation?key=test-moderation-key`)).text(), /<article>/);

  clock += 89 * DAY;
  assert.deepEqual({ ...office.app.post.purge() }, { letters: 0, reports: 0 });
  clock += 2 * DAY;
  // The two letters and the two welcome letters go, and the report with them.
  assert.deepEqual({ ...office.app.post.purge() }, { letters: 4, reports: 1 });
  assert.equal((await a.box()).sent.some((l) => l.id === letter.id), false);
  assert.equal(office.app.post.stats().delivered, 2, 'the count of letters delivered is kept');
  assert.equal((await (await fetch(`${office.url}/moderation?key=test-moderation-key`)).text()).includes('<article>'), false);
});

test('requests without a device id, unknown routes and oversized bodies are refused', async () => {
  assert.equal((await fetch(`${base}/v1/box`)).status, 400);
  const headers = { 'x-device': 'device-misc-0001', 'content-type': 'application/json' };
  assert.equal((await fetch(`${base}/v1/nothing`, { headers })).status, 404);
  assert.equal((await fetch(`${base}/v1/letters`, { method: 'POST', headers, body: '{not json' })).status, 400);
  assert.equal((await fetch(`${base}/v1/letters`, { method: 'POST', headers, body: JSON.stringify({ text: 'x'.repeat(9000) }) }).catch(() => ({ status: 400 }))).status, 400);
  const options = await fetch(`${base}/v1/box`, { method: 'OPTIONS' });
  assert.equal(options.status, 204);
  assert.match(options.headers.get('access-control-allow-headers'), /x-device/);
});

test('the salt is drawn once and kept with the data', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'somewho-salt-'));
  const first = stableSalt(dir, '');
  assert.equal(first.length, 48);
  assert.equal(stableSalt(dir, ''), first);
  assert.equal(stableSalt(dir, 'given'), 'given');
});

test('a letter can be marked as shareable by its writer, and the reader is told', async () => {
  const office = await start();
  const a = office.person('share-a');
  const b = office.person('share-b');
  await a.hello();
  await b.hello();
  assert.equal((await a.send(LETTER, { share: true })).ok, true);
  assert.equal((await b.send(`${LETTER} Encore.`)).ok, true);
  assert.equal(fromPeople(await b.box())[0].share, true, 'the reader may show this one');
  assert.equal(fromPeople(await a.box())[0].share, false, 'not that one');
  assert.equal((await a.box()).sent[0].share, true);
});

test('someone the chat has suspended cannot write letters or replies', async () => {
  const until = Date.now() + 3600_000;
  const office = await start({ chatBan: (deviceId) => (deviceId === 'device-banned-0001' ? until : 0) });
  const banned = office.person('banned');
  const other = office.person('other');
  await banned.hello();
  const refused = await banned.send(LETTER);
  assert.equal(refused.status, 403);
  assert.equal(refused.error, 'banned');
  assert.equal(refused.until, until);
  assert.equal((await other.send(LETTER)).ok, true);
});
