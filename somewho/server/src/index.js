import http from 'node:http';
import crypto from 'node:crypto';
import { WebSocketServer } from 'ws';
import { config } from './config.js';
import { clientIp, countryFor } from './geo.js';
import { Bucket, createFilter, createModeration } from './moderation.js';
import { legalPage } from './legal.js';

const PROTOCOL_VERSION = 1;
const TRANSCRIPT_SIZE = 40;
const REPORT_REASONS = new Set(['harassment', 'sexual', 'spam', 'minor', 'other']);

const hash = (value) =>
  crypto.createHmac('sha256', config.hashSalt).update(String(value)).digest('hex').slice(0, 32);

const filter = createFilter({ allowLinks: config.allowLinks });
const moderation = createModeration(config);

/** @type {Set<object>} every connected client */
const clients = new Set();
/** @type {object[]} clients waiting for a partner, oldest first */
const queue = [];
/** @type {Map<string, number>} open sockets per IP hash */
const perIp = new Map();

function send(client, payload) {
  if (client.ws.readyState === client.ws.OPEN) client.ws.send(JSON.stringify(payload));
}

// ---------------------------------------------------------------- matching

function unqueue(client) {
  const i = queue.indexOf(client);
  if (i !== -1) queue.splice(i, 1);
}

function canPair(a, b) {
  if (a === b || a.device === b.device) return false;
  if (moderation.isBlocked(a.device, b.device)) return false;
  const now = Date.now();
  if (a.lastPeer === b.device && now - a.lastPeerAt < config.rematchCooldownMs) return false;
  if (b.lastPeer === a.device && now - b.lastPeerAt < config.rematchCooldownMs) return false;
  return true;
}

function pair(a, b) {
  unqueue(a);
  unqueue(b);
  const convo = { a, b, log: [] };
  for (const [me, other] of [[a, b], [b, a]]) {
    me.state = 'chatting';
    me.peer = other;
    me.convo = convo;
    send(me, { t: 'matched', country: other.country });
  }
}

function findPartner(client) {
  for (const other of queue) {
    if (canPair(client, other)) return pair(client, other);
  }
  if (!queue.includes(client)) queue.push(client);
  client.state = 'waiting';
}

/** Pairs that could not be matched earlier (rematch cooldown) get another go. */
function sweepQueue() {
  for (let i = 0; i < queue.length; i++) {
    for (let j = i + 1; j < queue.length; j++) {
      if (canPair(queue[i], queue[j])) {
        pair(queue[i], queue[j]);
        return sweepQueue();
      }
    }
  }
}

/** End the client's current chat, telling the other side why. */
function endChat(client, why) {
  const other = client.peer;
  if (!other) return;
  const now = Date.now();
  for (const [me, them] of [[client, other], [other, client]]) {
    me.peer = null;
    me.state = 'idle';
    me.lastPeer = them.device;
    me.lastPeerAt = now;
    // `convo` is kept until the next match so a report can still be filed.
  }
  send(other, { t: 'ended', why });
}

// ---------------------------------------------------------------- messages

function onHello(client, msg) {
  if (client.ready) return;
  if (typeof msg.device !== 'string' || msg.device.length < 8 || msg.device.length > 128) {
    return client.ws.close(4000, 'bad hello');
  }
  client.device = hash(`d:${msg.device}`);
  const until = moderation.bannedUntil(client.device, client.ip);
  if (until) {
    send(client, { t: 'banned', until });
    return client.ws.close(4003, 'banned');
  }
  client.ready = true;
  send(client, { t: 'ready', v: PROTOCOL_VERSION, online: clients.size, country: client.country });
}

function onFind(client) {
  if (!client.findBucket.take()) return send(client, { t: 'notice', code: 'rate' });
  if (client.state === 'chatting') endChat(client, 'left');
  client.convo = null;
  send(client, { t: 'waiting' });
  findPartner(client);
}

function onLeave(client) {
  if (client.state === 'chatting') endChat(client, 'left');
  unqueue(client);
  client.state = 'idle';
}

function onMsg(client, msg) {
  if (client.state !== 'chatting' || typeof msg.m !== 'string') return;
  const text = msg.m.trim().slice(0, config.maxMessageLength);
  if (!text) return;
  // `id` lets the sender's app mark exactly which message was refused.
  const id = Number.isSafeInteger(msg.id) ? msg.id : undefined;
  if (!client.msgBucket.take()) return send(client, { t: 'notice', code: 'rate', id });
  const refused = filter(text);
  if (refused) return send(client, { t: 'notice', code: refused === 'link' ? 'link' : 'filtered', id });

  const { convo } = client;
  convo.log.push({ from: client === convo.a ? 'a' : 'b', m: text });
  if (convo.log.length > TRANSCRIPT_SIZE) convo.log.shift();
  send(client.peer, { t: 'msg', m: text });
}

function onTyping(client, msg) {
  if (client.state !== 'chatting' || !client.typingBucket.take()) return;
  send(client.peer, { t: 'typing', on: msg.on === true });
}

function onReport(client, msg) {
  const { convo } = client;
  if (!convo || convo.reportedBy?.has(client)) return;
  const reported = client === convo.a ? convo.b : convo.a;
  const mine = client === convo.a ? 'a' : 'b';
  (convo.reportedBy ??= new Set()).add(client);

  const banned = moderation.report({
    reporter: client.device,
    reported: reported.device,
    reportedIp: reported.ip,
    reportedCountry: reported.country,
    reason: REPORT_REASONS.has(msg.reason) ? msg.reason : 'other',
    transcript: convo.log.map((e) => ({ from: e.from === mine ? 'reporter' : 'reported', m: e.m })),
  });

  if (client.state === 'chatting' && client.peer === reported) endChat(client, 'left');
  send(client, { t: 'reported' });

  if (banned) {
    const until = Date.now() + config.banMs;
    if (reported.state === 'chatting') endChat(reported, 'left');
    unqueue(reported);
    send(reported, { t: 'banned', until });
    reported.ws.close(4003, 'banned');
  }
}

const handlers = { find: onFind, leave: onLeave, msg: onMsg, typing: onTyping, report: onReport };

// ---------------------------------------------------------------- sockets

const server = http.createServer((req, res) => {
  const url = new URL(req.url ?? '/', 'http://localhost');
  res.setHeader('access-control-allow-origin', '*');
  if (url.pathname === '/health' || url.pathname === '/stats') {
    res.setHeader('content-type', 'application/json');
    res.setHeader('cache-control', 'no-store');
    return res.end(JSON.stringify({ ok: true, online: clients.size }));
  }
  if (url.pathname === '/legal') {
    res.setHeader('content-type', 'text/html; charset=utf-8');
    return res.end(legalPage(config.contactEmail));
  }
  res.statusCode = url.pathname === '/' ? 200 : 404;
  res.setHeader('content-type', 'text/plain; charset=utf-8');
  res.end(url.pathname === '/' ? 'Somewho — serveur de mise en relation.\n' : 'Not found\n');
});

const wss = new WebSocketServer({ server, path: '/ws', maxPayload: 8 * 1024 });

wss.on('connection', (ws, req) => {
  const rawIp = clientIp(req);
  const ip = hash(`i:${rawIp}`);

  if (clients.size >= config.maxConnections || (perIp.get(ip) ?? 0) >= config.maxPerIp) {
    ws.send(JSON.stringify({ t: 'full' }));
    return ws.close(4001, 'full');
  }

  const client = {
    ws,
    ip,
    device: '',
    country: countryFor(req, rawIp),
    ready: false,
    alive: true,
    state: 'idle',
    peer: null,
    convo: null,
    lastPeer: '',
    lastPeerAt: 0,
    msgBucket: new Bucket(8, 1.5),
    typingBucket: new Bucket(6, 2),
    findBucket: new Bucket(10, 0.5),
  };
  clients.add(client);
  perIp.set(ip, (perIp.get(ip) ?? 0) + 1);

  // A client that never says hello is dropped.
  const helloTimer = setTimeout(() => !client.ready && ws.close(4000, 'no hello'), 10_000);

  ws.on('pong', () => (client.alive = true));

  ws.on('message', (data, isBinary) => {
    if (isBinary) return;
    let msg;
    try {
      msg = JSON.parse(data.toString());
    } catch {
      return;
    }
    if (!msg || typeof msg.t !== 'string') return;
    if (msg.t === 'hello') return onHello(client, msg);
    if (!client.ready) return;
    handlers[msg.t]?.(client, msg);
  });

  ws.on('close', () => {
    clearTimeout(helloTimer);
    if (client.state === 'chatting') endChat(client, 'left');
    unqueue(client);
    clients.delete(client);
    const n = (perIp.get(ip) ?? 1) - 1;
    if (n <= 0) perIp.delete(ip);
    else perIp.set(ip, n);
  });

  ws.on('error', () => {});
});

// ---------------------------------------------------------------- housekeeping

let lastOnline = -1;
const timers = [
  setInterval(sweepQueue, 2_000),
  setInterval(() => {
    if (clients.size === lastOnline) return;
    lastOnline = clients.size;
    for (const c of clients) if (c.ready) send(c, { t: 'online', n: lastOnline });
  }, 4_000),
  setInterval(() => {
    for (const c of clients) {
      if (!c.alive) {
        c.ws.terminate();
        continue;
      }
      c.alive = false;
      c.ws.ping();
    }
  }, 30_000),
  setInterval(() => moderation.sweep(), 10 * 60_000),
];

server.listen(config.port, () => {
  console.log(`[somewho] listening on :${config.port}`);
  if (!config.hasStableSalt) {
    console.warn('[somewho] HASH_SALT is not set: bans and blocks reset at each restart.');
  }
});

function shutdown() {
  for (const t of timers) clearInterval(t);
  for (const c of clients) c.ws.close(1001, 'server restarting');
  server.close(() => process.exit(0));
  setTimeout(() => process.exit(0), 3_000).unref();
}
process.on('SIGTERM', shutdown);
process.on('SIGINT', shutdown);
