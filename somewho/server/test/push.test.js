import { test } from 'node:test';
import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import http2 from 'node:http2';
import { createPusher, LANGUAGES, messageNotification, readyNotification } from '../src/push.js';

/** A stand-in for Apple's push service: records each request and answers as told. */
function fakeApns(answer) {
  const requests = [];
  const server = http2.createServer();
  server.on('stream', (stream, headers) => {
    let body = '';
    stream.on('data', (chunk) => (body += chunk));
    stream.on('end', () => {
      requests.push({ headers, body: JSON.parse(body) });
      const { status, reason } = answer(requests.length);
      stream.respond({ ':status': status, 'content-type': 'application/json' });
      stream.end(reason ? JSON.stringify({ reason }) : '');
    });
  });
  return new Promise((resolve) =>
    server.listen(0, '127.0.0.1', () => resolve({ server, requests, origin: `http://127.0.0.1:${server.address().port}` })),
  );
}

const keys = crypto.generateKeyPairSync('ec', { namedCurve: 'prime256v1' });
const pem = keys.privateKey.export({ type: 'pkcs8', format: 'pem' });
const quiet = { error() {} };

test('a notification is posted to Apple in the expected form, signed with the key', async () => {
  const apns = await fakeApns(() => ({ status: 200 }));
  // The key is given on one line with literal "\n", as it ends up in an environment variable.
  const pusher = createPusher(
    { key: pem.replace(/\n/g, '\\n'), keyId: 'KEY1234567', teamId: 'TEAM123456', topic: 'com.example.app', host: apns.origin },
    quiet,
  );
  assert.equal(pusher.enabled, true);

  const payload = messageNotification({ lang: 'fr', from: 2, group: true, text: 'x'.repeat(300), badge: 3, appName: 'Somewho' });
  const result = await pusher.send({ value: 'ab'.repeat(32) }, payload);
  assert.equal(result.ok, true);
  await pusher.send({ value: 'cd'.repeat(32) }, payload);

  const [first, second] = apns.requests;
  assert.equal(first.headers[':method'], 'POST');
  assert.equal(first.headers[':path'], `/3/device/${'ab'.repeat(32)}`);
  assert.equal(first.headers['apns-topic'], 'com.example.app');
  assert.equal(first.headers['apns-push-type'], 'alert');
  assert.equal(first.body.aps.alert.title, 'Inconnu 2');
  assert.equal(first.body.aps.alert.body.length, 140);
  assert.equal(first.body.aps.badge, 3);

  const [scheme, jwt] = first.headers.authorization.split(' ');
  assert.equal(scheme, 'bearer');
  const [head, claims, signature] = jwt.split('.');
  assert.deepEqual(JSON.parse(Buffer.from(head, 'base64url')), { alg: 'ES256', kid: 'KEY1234567' });
  assert.equal(JSON.parse(Buffer.from(claims, 'base64url')).iss, 'TEAM123456');
  assert.equal(
    crypto.verify('sha256', Buffer.from(`${head}.${claims}`), { key: keys.publicKey, dsaEncoding: 'ieee-p1363' }, Buffer.from(signature, 'base64url')),
    true,
  );
  // The signed token is reused rather than recomputed for every notification.
  assert.equal(second.headers.authorization, first.headers.authorization);

  pusher.close();
  apns.server.close();
});

test('a token Apple no longer knows is reported as gone', async () => {
  const apns = await fakeApns(() => ({ status: 410, reason: 'Unregistered' }));
  const pusher = createPusher({ key: pem, keyId: 'K', teamId: 'T', topic: 'x', host: apns.origin }, quiet);
  const result = await pusher.send({ value: 'ab'.repeat(32) }, { aps: {} });
  assert.deepEqual([result.ok, result.status, result.gone], [false, 410, true]);
  pusher.close();
  apns.server.close();
});

test('a token of the app under its other bundle id is sent with that one, which is remembered', async () => {
  const apns = await fakeApns(() => ({ status: 200 }));
  // Apple refuses a token with the bundle id of another app.
  const refusing = await fakeApns(() => ({ status: 200 }));
  refusing.server.removeAllListeners('stream');
  refusing.server.on('stream', (stream, headers) => {
    stream.resume();
    stream.on('end', () => {
      refusing.requests.push({ headers });
      const wrong = headers['apns-topic'] !== 'app.old';
      stream.respond({ ':status': wrong ? 400 : 200, 'content-type': 'application/json' });
      stream.end(wrong ? JSON.stringify({ reason: 'DeviceTokenNotForTopic' }) : '');
    });
  });
  const config = { key: pem, keyId: 'K', teamId: 'T', topics: ['app.new', 'app.old'] };
  const direct = createPusher({ ...config, host: apns.origin }, quiet);
  const fresh = { value: 'ab'.repeat(32) };
  assert.equal((await direct.send(fresh, { aps: {} })).ok, true);
  assert.deepEqual([apns.requests.length, apns.requests[0].headers['apns-topic'], fresh.topic], [1, 'app.new', 'app.new']);

  const pusher = createPusher({ ...config, host: refusing.origin }, quiet);
  const token = { value: 'cd'.repeat(32) };
  const result = await pusher.send(token, { aps: {} });
  assert.deepEqual([result.ok, result.gone, token.topic], [true, undefined, 'app.old']);
  assert.deepEqual(refusing.requests.map((r) => r.headers['apns-topic']), ['app.new', 'app.old']);
  await pusher.send(token, { aps: {} });
  assert.equal(refusing.requests.length, 3, 'the bundle id that worked is tried first the next time');

  for (const x of [direct, pusher]) x.close();
  for (const x of [apns, refusing]) x.server.close();
});

test('without a key nothing is sent', async () => {
  const pusher = createPusher({ key: '', keyId: '', teamId: '', topic: 'x' }, quiet);
  assert.equal(pusher.enabled, false);
  assert.equal((await pusher.send({ value: 'ab' }, {})).ok, false);
});

test('notifications are written in each language of the app, English for any other', () => {
  const title = (lang, group) => messageNotification({ lang, from: 3, group, text: 'hi', badge: 1, appName: 'Somewho' }).aps.alert.title;
  assert.equal(LANGUAGES.length, 14);
  assert.equal(title('es', false), 'Desconocido');
  assert.equal(title('ja', true), 'メンバー 3');
  assert.equal(title('de', false), 'Dein Gegenüber');
  assert.equal(title('de', true), 'Person 3');
  assert.equal(title('xx', true), 'Stranger 3');
  assert.equal(readyNotification({ lang: 'tr', appName: 'Somewho' }).aps.alert.title, 'Sohbetin hazır');
  for (const lang of LANGUAGES) assert.ok(readyNotification({ lang, appName: 'Somewho' }).aps.alert.body.length > 10, lang);
});
