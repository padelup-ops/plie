import http from 'node:http';
import crypto from 'node:crypto';
import { WebSocketServer } from 'ws';
import { config } from './config.js';
import { clientIp, countryFor } from './geo.js';
import { Bucket, createFilter, createModeration } from './moderation.js';
import { legalPage } from './legal.js';

const PROTOCOL_VERSION = 2;
const GROUP_SIZES = [2, 3, 4];
const TRANSCRIPT_SIZE = 40;
const REPORT_REASONS = new Set(['harassment', 'sexual', 'spam', 'minor', 'other']);

const hash = (value) =>
  crypto.createHmac('sha256', config.hashSalt).update(String(value)).digest('hex').slice(0, 32);

const filter = createFilter({ allowLinks: config.allowLinks });
const moderation = createModeration(config);

/** @type {Set<object>} every connected client */
const clients = new Set();
/** @type {Map<number, object[]>} people waiting, by requested group size, oldest first */
const queues = new Map(GROUP_SIZES.map((size) => [size, []]));
/** @type {Map<string, number>} open sockets per IP hash */
const perIp = new Map();

function send(client, payload) {
  if (client.ws.readyState === client.ws.OPEN) client.ws.send(JSON.stringify(payload));
}

// ---------------------------------------------------------------- matching

/** Tell everyone waiting for a group of this size how many are ready. */
function announceQueue(size) {
  if (size <= 2) return;
  const queue = queues.get(size);
  for (const c of queue) send(c, { t: 'queue', have: queue.length, need: size });
}

function unqueue(client) {
  const queue = queues.get(client.size);
  const i = queue ? queue.indexOf(client) : -1;
  if (i === -1) return;
  queue.splice(i, 1);
  announceQueue(client.size);
}

function recentlyTogether(a, b) {
  const at = a.lastPeers.get(b.device);
  return at !== undefined && Date.now() - at < config.rematchCooldownMs;
}

function compatible(a, b) {
  if (a === b || a.device === b.device) return false;
  if (moderation.isBlocked(a.device, b.device)) return false;
  return !recentlyTogether(a, b) && !recentlyTogether(b, a);
}

/** A full group around `seed` taken from `queue`, or null if there are not enough compatible people. */
function formGroup(queue, size, seed) {
  const group = [seed];
  for (const other of queue) {
    if (other === seed || !group.every((member) => compatible(member, other))) continue;
    group.push(other);
    if (group.length === size) return group;
  }
  return null;
}

function openRoom(group) {
  const size = group.length;
  const queue = queues.get(size);
  for (const member of group) {
    const i = queue.indexOf(member);
    if (i !== -1) queue.splice(i, 1);
  }
  // `roster` keeps everyone who was ever in the room, so a report can still name someone who left.
  const room = {
    size,
    members: [...group],
    roster: group.map((client, i) => ({ idx: i + 1, client, device: client.device, ip: client.ip, country: client.country })),
    log: [],
    reports: new Set(),
  };
  for (const entry of room.roster) {
    const { client } = entry;
    client.state = 'chatting';
    client.room = room;
    client.lastRoom = null;
    client.idx = entry.idx;
    send(client, {
      t: 'matched',
      size,
      you: entry.idx,
      members: room.roster.filter((e) => e !== entry).map((e) => ({ i: e.idx, country: e.country })),
    });
  }
  announceQueue(size);
}

function findGroup(client) {
  const queue = queues.get(client.size);
  const group = formGroup(queue, client.size, client);
  if (group) return openRoom(group);
  if (!queue.includes(client)) queue.push(client);
  client.state = 'waiting';
  announceQueue(client.size);
}

/** People who could not be grouped earlier (rematch cooldown) get another go. */
function sweepQueues() {
  for (const [size, queue] of queues) {
    let formed = true;
    while (formed) {
      formed = false;
      for (const seed of queue) {
        const group = formGroup(queue, size, seed);
        if (group) {
          openRoom(group);
          formed = true;
          break;
        }
      }
    }
  }
}

/** Take the client out of its room. The room carries on until one person is left. */
function leaveRoom(client) {
  const room = client.room;
  if (!room) return;
  const now = Date.now();
  room.members = room.members.filter((m) => m !== client);
  client.room = null;
  client.state = 'idle';
  client.lastRoom = room; // kept until the next search so a report can still be filed

  for (const [device, at] of client.lastPeers) {
    if (now - at > config.rematchCooldownMs) client.lastPeers.delete(device);
  }
  for (const other of room.members) {
    client.lastPeers.set(other.device, now);
    other.lastPeers.set(client.device, now);
    send(other, { t: 'left', from: client.idx });
  }
  if (room.members.length === 1) {
    const last = room.members[0];
    room.members = [];
    last.room = null;
    last.state = 'idle';
    last.lastRoom = room;
    send(last, { t: 'ended' });
  }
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

function onFind(client, msg) {
  if (!client.findBucket.take()) return send(client, { t: 'notice', code: 'rate' });
  leaveRoom(client);
  unqueue(client);
  client.lastRoom = null;
  client.size = GROUP_SIZES.includes(msg.size) ? msg.size : 2;
  send(client, { t: 'waiting', size: client.size });
  findGroup(client);
}

function onLeave(client) {
  leaveRoom(client);
  unqueue(client);
  client.state = 'idle';
}

function onMsg(client, msg) {
  const room = client.room;
  if (!room || typeof msg.m !== 'string') return;
  const text = msg.m.trim().slice(0, config.maxMessageLength);
  if (!text) return;
  // `id` lets the sender's app mark exactly which message was refused.
  const id = Number.isSafeInteger(msg.id) ? msg.id : undefined;
  if (!client.msgBucket.take()) return send(client, { t: 'notice', code: 'rate', id });
  const refused = filter(text);
  if (refused) return send(client, { t: 'notice', code: refused === 'link' ? 'link' : 'filtered', id });

  room.log.push({ from: client.idx, m: text });
  if (room.log.length > TRANSCRIPT_SIZE) room.log.shift();
  for (const other of room.members) if (other !== client) send(other, { t: 'msg', m: text, from: client.idx });
}

function onTyping(client, msg) {
  const room = client.room;
  if (!room || !client.typingBucket.take()) return;
  const payload = { t: 'typing', on: msg.on === true, from: client.idx };
  for (const other of room.members) if (other !== client) send(other, payload);
}

function onReport(client, msg) {
  const room = client.room ?? client.lastRoom;
  if (!room) return;
  const others = room.roster.filter((e) => e.client !== client);
  // In a pair the target is implicit; in a group the app says who.
  const target = others.length === 1 ? others[0] : others.find((e) => e.idx === msg.target);
  const key = target && `${client.idx}>${target.idx}`;
  if (!target || room.reports.has(key)) return;
  room.reports.add(key);

  const banned = moderation.report({
    reporter: client.device,
    reported: target.device,
    reportedIp: target.ip,
    reportedCountry: target.country,
    reason: REPORT_REASONS.has(msg.reason) ? msg.reason : 'other',
    transcript: room.log.map((e) => ({
      from: e.from === target.idx ? 'reported' : e.from === client.idx ? 'reporter' : 'other',
      m: e.m,
    })),
  });

  leaveRoom(client);
  send(client, { t: 'reported' });

  if (banned) {
    const reported = target.client;
    leaveRoom(reported);
    unqueue(reported);
    send(reported, { t: 'banned', until: Date.now() + config.banMs });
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
    size: 2,
    room: null,
    lastRoom: null,
    idx: 0,
    lastPeers: new Map(),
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
    leaveRoom(client);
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
  setInterval(sweepQueues, 2_000),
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
