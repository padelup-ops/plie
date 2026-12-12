import http from 'node:http';
import fs from 'node:fs';
import crypto from 'node:crypto';
import { WebSocketServer } from 'ws';
import { config } from './config.js';
import { clientIp, countryFor } from './geo.js';
import { Bucket, createFilter, createModeration } from './moderation.js';
import { asksToMoveElsewhere, statedMinorAge } from './safety.js';
import { STICKERS } from './stickers.js';
import { createVoices } from './voice.js';
import { isModerator, legalPage, lettersModerationPage, moderationPage, pageLanguage, safetyPage, supportPage } from './legal.js';
import { lettersConfig } from './letters/config.js';
import { createPlus } from './plus.js';
import { createPusher, LANGUAGES, messageNotification, readyNotification } from './push.js';

const PROTOCOL_VERSION = 4;
const GROUP_SIZES = [2, 3, 4];
const TRANSCRIPT_SIZE = 40;
/** Events kept per person so that a returning app can be sent exactly what it missed. */
const REPLAY_SIZE = 200;
/** Not worth replaying or notifying: they only describe the present moment. */
const TRANSIENT = new Set(['typing', 'online', 'queue', 'plus', 'again', 'accepted']);
/** What stands for a voice message where only text can go: a notification, the written part of a report. */
const VOICE_MARK = '🎤';
const PUSH_TOKEN = /^[0-9a-f]{64,200}$/i;
const REPORT_REASONS = new Set(['harassment', 'sexual', 'spam', 'minor', 'other']);
/** What someone may say they are interested in on their card (the app has the words for each). */
const CARD_TAGS = new Set(['music', 'films', 'books', 'games', 'sport', 'travel', 'food', 'art', 'tech', 'nature', 'languages', 'humor']);
const CARD_NAME_MIN = 2;
const CARD_NAME_MAX = 16;
const CARD_MAX_TAGS = 3;

const hash = (value) =>
  crypto.createHmac('sha256', config.hashSalt).update(String(value)).digest('hex').slice(0, 32);

const filter = createFilter({ allowLinks: config.allowLinks });
const moderation = createModeration(config);
const pusher = createPusher(config.apns);
const plus = createPlus(config.plus);
const voices = createVoices(config.voice);
/**
 * The letters (see letters/app.js) are an addition to the chat: if they cannot start, on a Node
 * without SQLite for instance, the chat runs without them.
 */
let letters = null;
try {
  const { createLetters } = await import('./letters/app.js');
  const lettersSettings = lettersConfig();
  letters = Object.assign(
    createLetters(lettersSettings, { pusher, chatBan: (deviceId) => moderation.bannedUntil(hash(`d:${deviceId}`)) }),
    { settings: lettersSettings },
  );
} catch (err) {
  console.error('[somewho] letters are off:', err.message);
}
/** Whether this person has the paid options right now (a subscription or a pass that has not run out). */
const isPlus = (client) => client.plusUntil > Date.now();

/**
 * A session is one person, identified by their device. It outlives the socket: someone
 * who leaves the app keeps their place for a while and can come back to the same chat.
 * `ws` is null while they are away.
 * @type {Map<string, object>} by device hash
 */
const sessions = new Map();
/** @type {Set<object>} every open socket, whether or not it has said hello */
const conns = new Set();
/** How many files, sockets included, the system lets this process open (Linux); null when unknown. */
const FILE_LIMIT = (() => {
  try {
    const soft = /Max open files\s+(\S+)/.exec(fs.readFileSync('/proc/self/limits', 'utf8'))?.[1];
    return soft === 'unlimited' ? Infinity : Number(soft) || null;
  } catch {
    return null;
  }
})();
/**
 * Lounges people choose to meet in: the whole world, or the lounge of a language. Without the
 * paid options the only language lounge open to someone is the one of their own app's language;
 * with them, any. Only people of the same lounge are put together. (A "room" in this file is one chat.)
 */
const LOUNGES = ['world', ...LANGUAGES];
/** @type {Map<string, object[]>} people waiting, by lounge and requested group size, oldest first */
const queues = new Map(LOUNGES.flatMap((lounge) => GROUP_SIZES.map((size) => [`${lounge}:${size}`, []])));
const queueOf = (client) => queues.get(`${client.lounge}:${client.size}`);
/** @type {Map<string, number>} open sockets per IP hash */
const perIp = new Map();

const isOpen = (ws) => ws !== null && ws.readyState === ws.OPEN;
const raw = (ws, payload) => isOpen(ws) && ws.send(JSON.stringify(payload));
/** Told about new messages by notification while away. */
const notified = (client) => pusher.enabled && client.push !== null;
/** Reachable now, or by notification. */
const reachable = (client) => client.ws !== null || notified(client);

/**
 * Deliver an event. Lasting events are numbered and remembered, so they can be replayed
 * to an app that was away; someone who is away gets a notification instead.
 */
function send(client, payload) {
  if (TRANSIENT.has(payload.t)) return raw(client.ws, payload);
  const event = { ...payload, n: ++client.seq };
  client.sent.push(event);
  if (client.sent.length > REPLAY_SIZE) client.sent.shift();
  if (isOpen(client.ws)) client.ws.send(JSON.stringify(event));
  else notify(client, payload);
}

function notify(client, payload) {
  if (!notified(client)) return;
  let notification;
  if (payload.t === 'msg') {
    client.unread += 1;
    if (!client.pushBucket.take()) return;
    notification = messageNotification({
      lang: client.lang,
      from: payload.from,
      name: client.room?.roster.find((e) => e.idx === payload.from)?.name,
      group: (client.room?.size ?? 2) > 2,
      text: payload.m,
      badge: client.unread,
      appName: 'Somewho',
    });
  } else if (payload.t === 'matched' || payload.t === 'proposal') {
    notification = readyNotification({ lang: client.lang, appName: 'Somewho' });
  } else {
    return;
  }
  const token = client.push;
  pusher.send(token, notification, { collapseId: payload.t === 'msg' ? undefined : 'ready' }).then((result) => {
    if (result.gone && client.push === token) client.push = null;
  });
}

// ---------------------------------------------------------------- presence

function tellAway(client, on) {
  client.awayAnnounced = on;
  if (!client.room) return;
  const payload = { t: 'away', from: client.idx, on, push: on && notified(client) };
  for (const other of client.room.members) if (other !== client) send(other, payload);
}

/** Forget the session entirely. */
function drop(client) {
  clearTimeout(client.awayTimer);
  clearTimeout(client.noticeTimer);
  if (sessions.get(client.device) === client) sessions.delete(client.device);
}

/** The grace period ran out: the person loses their place. */
function expire(client) {
  withdraw(client);
  leaveRoom(client);
  unqueue(client);
  drop(client);
}

/**
 * The socket is gone. Someone in a chat or in the queue keeps their place: for a long
 * while if their app said it was going to the background or can be notified, briefly
 * otherwise (a network blip).
 */
function detach(client, { background = false } = {}) {
  const conn = client.conn;
  client.conn = null;
  client.ws = null;
  if (conn) {
    conn.session = null;
    if (background) conn.ws.close(1000, 'background');
  }
  if (client.state === 'idle') return drop(client);
  // The paid options keep the place longer.
  const hold = background || client.push ? (isPlus(client) ? config.plus.awayMs : config.awayMs) : config.reconnectMs;
  client.awayTimer = setTimeout(() => expire(client), hold);
  if (config.awayNoticeMs < hold) {
    client.noticeTimer = setTimeout(() => !client.ws && !client.awayAnnounced && tellAway(client, true), config.awayNoticeMs);
  }
}

/** Bind a socket to a session, replacing the previous socket if there was one. */
function attach(client, conn) {
  const previous = client.conn;
  if (previous) {
    previous.session = null;
    previous.ws.close(4002, 'replaced');
  }
  clearTimeout(client.awayTimer);
  clearTimeout(client.noticeTimer);
  client.conn = conn;
  client.ws = conn.ws;
  client.ip = conn.ip;
  client.country = conn.country;
  client.unread = 0;
  conn.session = client;
  if (client.awayAnnounced) tellAway(client, false);
}

/** Everything a freshly opened app needs to show the chat it is still part of. */
/** True when one of these two people of a room blocked the other: neither sees what the other writes. */
function hidden(room, a, b) {
  return room.blocks.has(`${a}>${b}`) || room.blocks.has(`${b}>${a}`);
}

function snapshot(client) {
  const room = client.room;
  const queue = queueOf(client);
  return {
    t: 'sync',
    n: client.seq,
    state: client.state,
    size: client.size,
    lounge: client.lounge,
    country: client.wantCountry,
    you: room ? client.idx : null,
    members: room
      ? room.roster
          .filter((e) => e.client !== client)
          .map((e) => ({
            i: e.idx,
            name: e.name,
            tags: e.tags,
            country: e.country,
            left: !room.members.includes(e.client),
            away: room.members.includes(e.client) && e.client.awayAnnounced,
            push: notified(e.client),
            blocked: room.blocks.has(`${client.idx}>${e.idx}`),
            voice: e.client.voice,
          }))
      : [],
    // Someone who has not switched voice messages on is not shown the ones of the others.
    log: room ? room.log.filter((e) => e.from === client.idx || (!hidden(room, client.idx, e.from) && (!e.v || client.voice))) : [],
    queue: client.state === 'waiting' && client.size > 2 ? { have: queue.length, need: client.size } : null,
    proposal: client.proposal ? proposalFor(client.proposal, client) : null,
  };
}

// ---------------------------------------------------------------- matching

/** Tell everyone waiting in this queue (a lounge and a group size) how many are ready. */
function announceQueue(queue, size) {
  if (size <= 2) return;
  for (const c of queue) send(c, { t: 'queue', have: queue.length, need: size });
}

function unqueue(client) {
  const queue = queueOf(client);
  const i = queue ? queue.indexOf(client) : -1;
  if (i === -1) return;
  queue.splice(i, 1);
  announceQueue(queue, client.size);
}

function recentlyTogether(a, b) {
  const at = a.lastPeers.get(b.device);
  return at !== undefined && Date.now() - at < config.rematchCooldownMs;
}

function compatible(a, b) {
  if (a === b || a.device === b.device) return false;
  if (!reachable(a) || !reachable(b)) return false;
  if (moderation.isBlocked(a.device, b.device)) return false;
  // Someone who asked for one country (a paid option) only meets people seen in that country.
  if (a.wantCountry && b.country !== a.wantCountry) return false;
  if (b.wantCountry && a.country !== b.wantCountry) return false;
  if (passedOn(a, b) || passedOn(b, a)) return false;
  return !recentlyTogether(a, b) && !recentlyTogether(b, a);
}

/** True when `a` passed on `b` (or let the offer run out) not long ago: they are not shown to each other again yet. */
function passedOn(a, b) {
  const at = a.passed.get(b.device);
  return at !== undefined && Date.now() - at < config.passMs;
}

/** A full group around `seed` taken from `queue`, or null if there are not enough compatible people. */
function formGroup(queue, size, seed) {
  if (!reachable(seed)) return null;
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
  const queue = queueOf(group[0]);
  for (const member of group) {
    const i = queue.indexOf(member);
    if (i !== -1) queue.splice(i, 1);
  }
  // `roster` keeps everyone who was ever in the room, so a report can still name someone who left.
  const room = {
    size,
    members: [...group],
    roster: group.map((client, i) => ({ idx: i + 1, client, device: client.device, ip: client.ip, country: client.country, ...client.card })),
    log: [],
    reports: new Set(),
    // Who blocked whom in this room ("2>3"): the two no longer see each other's messages.
    blocks: new Set(),
    // Who was already shown the safety reminder in this room.
    warned: new Set(),
    // Who was already invited to switch voice messages on, and by whom ("2>3").
    invited: new Set(),
  };
  for (const entry of room.roster) {
    const { client } = entry;
    client.state = 'chatting';
    client.room = room;
    client.lastRoom = null;
    client.idx = entry.idx;
    // A new chat closes any pending wish to find the previous person again.
    client.againWith = null;
    // Someone matched while their app is closed has been notified; the others see them as away until they are back.
    client.awayAnnounced = client.ws === null;
  }
  for (const entry of room.roster) {
    send(entry.client, {
      t: 'matched',
      size,
      you: entry.idx,
      members: room.roster
        .filter((e) => e !== entry)
        .map((e) => ({ i: e.idx, name: e.name, tags: e.tags, country: e.country, away: e.client.awayAnnounced, push: notified(e.client), voice: e.client.voice })),
    });
  }
  announceQueue(queue, size);
}

function findGroup(client) {
  const queue = queueOf(client);
  const group = formGroup(queue, client.size, client);
  if (group) return propose(group);
  if (!queue.includes(client)) {
    // People with the paid options wait ahead of the others, in their order of arrival.
    const behind = isPlus(client) ? queue.findIndex((other) => !isPlus(other)) : -1;
    queue.splice(behind === -1 ? queue.length : behind, 0, client);
  }
  client.state = 'waiting';
  announceQueue(queue, client.size);
}

/** Put together everyone in this queue who can be: each group found is shown its proposal. */
function matchQueue(queue) {
  if (queue.length < 2) return;
  const size = queue[0].size;
  let formed = true;
  while (formed) {
    formed = false;
    for (const seed of queue) {
      const group = formGroup(queue, size, seed);
      if (group) {
        propose(group);
        formed = true;
        break;
      }
    }
  }
}

/** People who could not be grouped earlier (rematch cooldown) get another go. */
function sweepQueues() {
  for (const queue of queues.values()) matchQueue(queue);
}

// ---------------------------------------------------------------- proposals

/** What one member of a proposal is shown: the others' cards, and how the answers stand. */
function proposalFor(proposal, client) {
  return {
    size: proposal.members.length,
    you: proposal.members.indexOf(client) + 1,
    ms: Math.max(0, proposal.until - Date.now()),
    accepted: proposal.yes.has(client),
    have: proposal.yes.size,
    members: proposal.members
      .map((member, i) => ({ i: i + 1, name: member.card.name, tags: member.card.tags, country: member.country }))
      .filter((_, i) => proposal.members[i] !== client),
  };
}

/**
 * Nobody is put straight into a chat. The people found for each other are first shown each other's
 * cards (name, country, interests), and the chat only opens once every one of them has accepted.
 */
function propose(group) {
  const queue = queueOf(group[0]);
  for (const member of group) {
    const i = queue.indexOf(member);
    if (i !== -1) queue.splice(i, 1);
  }
  const ms = group.some((member) => member.ws === null) ? config.proposalAwayMs : config.proposalMs;
  const proposal = { members: [...group], yes: new Set(), until: Date.now() + ms, timer: null };
  proposal.timer = setTimeout(() => endProposal(proposal, null), ms);
  for (const member of group) {
    member.state = 'proposed';
    member.proposal = proposal;
  }
  for (const member of group) send(member, { t: 'proposal', ...proposalFor(proposal, member) });
  announceQueue(queue, group.length);
}

/**
 * A proposal ends without a chat. `leaver` passed (`requeue`: they go on looking) or went away;
 * with no leaver the time ran out, and whoever had not answered stops looking. The others get their
 * place back at the head of the line, and none of them is shown the leaver again for a while.
 */
function endProposal(proposal, leaver, { requeue = false } = {}) {
  clearTimeout(proposal.timer);
  const now = Date.now();
  const silent = leaver ? [leaver] : proposal.members.filter((member) => !proposal.yes.has(member));
  const staying = proposal.members.filter((member) => !silent.includes(member));
  for (const member of proposal.members) {
    member.proposal = null;
    member.state = 'idle';
  }
  for (const gone of silent) {
    for (const other of proposal.members) {
      if (other === gone) continue;
      gone.passed.set(other.device, now);
      for (const [device, at] of gone.passed) if (now - at > config.passMs) gone.passed.delete(device);
    }
    if (!leaver) send(gone, { t: 'passed', by: 'time' });
  }
  if (!staying.length && !requeue) return;
  const queue = queueOf(proposal.members[0]);
  for (const member of staying) {
    member.state = 'waiting';
    send(member, { t: 'passed', by: 'other' });
  }
  queue.unshift(...staying);
  if (leaver && requeue) {
    leaver.state = 'waiting';
    send(leaver, { t: 'passed', by: 'you' });
    queue.push(leaver);
  }
  announceQueue(queue, proposal.members.length);
  matchQueue(queue);
}

/** Take someone out of the proposal they are looking at, if any, without putting them back in line. */
function withdraw(client) {
  if (client.proposal) endProposal(client.proposal, client);
}

/** The answer to a proposal: accept, or pass and go on looking. */
function onAnswer(client, msg) {
  const proposal = client.proposal;
  if (!proposal) return;
  if (msg.ok !== true) return endProposal(proposal, client, { requeue: true });
  if (proposal.yes.has(client)) return;
  proposal.yes.add(client);
  if (proposal.yes.size < proposal.members.length) {
    for (const member of proposal.members) send(member, { t: 'accepted', have: proposal.yes.size, need: proposal.members.length });
    return;
  }
  clearTimeout(proposal.timer);
  for (const member of proposal.members) member.proposal = null;
  openRoom(proposal.members);
}

/** Take the client out of its room. The room carries on until one person is left. */
function leaveRoom(client) {
  const room = client.room;
  if (!room) return;
  const now = Date.now();
  room.members = room.members.filter((m) => m !== client);
  client.room = null;
  client.state = 'idle';
  client.awayAnnounced = false;
  client.lastRoom = room; // kept until the next search so a report can still be filed

  for (const [device, at] of client.lastPeers) {
    if (now - at > config.rematchCooldownMs) client.lastPeers.delete(device);
  }
  if (!room.members.length) voices.close(room);
  for (const other of room.members) {
    client.lastPeers.set(other.device, now);
    other.lastPeers.set(client.device, now);
    send(other, { t: 'left', from: client.idx });
  }
  if (room.members.length === 1) {
    const last = room.members[0];
    if (room.size === 2) {
      // The two of a one-to-one chat may ask to find each other again for a while (a paid option).
      client.lastPair = { device: last.device, at: now };
      last.lastPair = { device: client.device, at: now };
    }
    room.members = [];
    voices.close(room);
    last.room = null;
    last.state = 'idle';
    last.awayAnnounced = false;
    last.lastRoom = room;
    send(last, { t: 'ended' });
  }
}

// ---------------------------------------------------------------- messages

/**
 * The card someone shows before a chat: a name they chose and up to three interests. Returns null when
 * the name cannot be shown (too short or long, a link, contact details, a refused term).
 */
function cleanCard(card) {
  if (!card || typeof card.name !== 'string') return null;
  const name = card.name.replace(/\s+/g, ' ').trim();
  const length = [...name].length;
  if (length < CARD_NAME_MIN || length > CARD_NAME_MAX) return null;
  if (/[@<>\/\\]|\d{4}/.test(name) || filter(name)) return null;
  const tags = Array.isArray(card.tags) ? [...new Set(card.tags.filter((tag) => CARD_TAGS.has(tag)))].slice(0, CARD_MAX_TAGS) : [];
  return { name, tags };
}

function onHello(conn, msg) {
  if (conn.session) return;
  if (typeof msg.device !== 'string' || msg.device.length < 8 || msg.device.length > 128) {
    return conn.ws.close(4000, 'bad hello');
  }
  const device = hash(`d:${msg.device}`);
  const until = moderation.bannedUntil(device, conn.ip);
  if (until) {
    raw(conn.ws, { t: 'banned', until, why: moderation.banReason(device) ?? 'reports' });
    return conn.ws.close(4003, 'banned');
  }

  let client = sessions.get(device);
  const resumed = Boolean(client);
  if (!client) {
    client = {
      id: crypto.randomBytes(8).toString('hex'),
      device,
      conn: null,
      ws: null,
      ip: conn.ip,
      country: conn.country,
      lang: 'en',
      state: 'idle',
      size: 2,
      lounge: 'world',
      wantCountry: null,
      plusUntil: 0,
      lastPair: null,
      againWith: null,
      room: null,
      lastRoom: null,
      idx: 0,
      lastPeers: new Map(),
      // The card shown to others before a chat, the proposal being looked at, and who was passed on lately.
      card: null,
      proposal: null,
      passed: new Map(),
      // Voice messages are only exchanged between people who have each switched them on in their app.
      voice: false,
      seq: 0,
      sent: [],
      push: null,
      unread: 0,
      awayAnnounced: false,
      awayTimer: null,
      noticeTimer: null,
      msgBucket: new Bucket(8, 1.5),
      typingBucket: new Bucket(6, 2),
      findBucket: new Bucket(10, 0.5),
      pushBucket: new Bucket(6, 0.5),
      plusBucket: new Bucket(6, 0.2),
      voiceBucket: new Bucket(4, 0.1),
    };
    sessions.set(device, client);
  }
  if (LANGUAGES.includes(msg.lang)) client.lang = msg.lang;
  if (msg.card !== undefined) client.card = cleanCard(msg.card);
  if (typeof msg.voice === 'boolean') setVoice(client, msg.voice);
  attach(client, conn);
  raw(conn.ws, {
    t: 'ready',
    v: PROTOCOL_VERSION,
    online: sessions.size,
    country: client.country,
    session: resumed ? 'resumed' : 'new',
    sid: client.id,
    // Whether this server can send notifications, and for how long a place is kept.
    push: pusher.enabled,
    keep: isPlus(client) ? config.plus.awayMs : config.awayMs,
    plus: isPlus(client) ? client.plusUntil : 0,
  });
  if (!resumed) return;

  // An app that kept its state says where it stopped and gets only what it missed.
  // One that was closed in the meantime (or missed too much) gets the whole picture.
  const seq = msg.sid === client.id && Number.isSafeInteger(msg.seq) ? msg.seq : -1;
  const oldest = client.sent[0]?.n ?? client.seq + 1;
  if (seq >= 0 && seq <= client.seq && oldest <= seq + 1) {
    for (const event of client.sent) if (event.n > seq) raw(conn.ws, event);
  } else {
    raw(conn.ws, snapshot(client));
  }
}

function onFind(client, msg) {
  if (!client.findBucket.take()) return send(client, { t: 'notice', code: 'rate' });
  withdraw(client);
  leaveRoom(client);
  unqueue(client);
  client.lastRoom = null;
  // Nobody is shown to others without a card: the app asks for it before the first search.
  if (!client.card) {
    client.state = 'idle';
    return raw(client.ws, { t: 'card', error: 'name' });
  }
  client.size = GROUP_SIZES.includes(msg.size) ? msg.size : 2;
  // Without the paid options the only language lounge open to someone is their own, and there is
  // no choice of country. An app from before the lounges names none: it meets the whole world.
  const paid = isPlus(client);
  client.lounge = LANGUAGES.includes(msg.lounge) && (paid || msg.lounge === client.lang) ? msg.lounge : 'world';
  client.wantCountry = paid && typeof msg.country === 'string' && /^[A-Z]{2}$/.test(msg.country) ? msg.country : null;
  send(client, { t: 'waiting', size: client.size, lounge: client.lounge, country: client.wantCountry });
  findGroup(client);
}

function onLeave(client) {
  withdraw(client);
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

  // The app is for adults. Someone who writes that they are under 18 is taken out at once: the
  // message is not passed on, the chat ends for them, and their device is kept out (see safety.js).
  const answers = room.log.filter((e) => e.from !== client.idx).slice(-4).map((e) => e.m);
  if (statedMinorAge(text, answers)) {
    const until = moderation.minorStated({ device: client.device, country: client.country, name: client.card?.name, message: text });
    return ban(client, until, 'age');
  }

  room.log.push({ from: client.idx, m: text });
  if (room.log.length > TRANSCRIPT_SIZE) room.log.shift();
  // Naming another app or giving a number is allowed between adults, but it is also how someone
  // is drawn away from where they can report: the people who receive it are reminded once per chat.
  const elsewhere = asksToMoveElsewhere(text);
  for (const other of room.members) {
    if (other === client || hidden(room, client.idx, other.idx)) continue;
    send(other, { t: 'msg', m: text, from: client.idx });
    if (elsewhere && !room.warned.has(other.idx)) {
      room.warned.add(other.idx);
      send(other, { t: 'notice', code: 'safety' });
    }
  }
}

/**
 * A sticker is one of the app's own drawings, named by `s`. It travels as a message whose text is an
 * emoji, so an app from before the stickers shows that emoji, and notifications and reports need nothing new.
 */
function onSticker(client, msg) {
  const room = client.room;
  const emoji = STICKERS.get(msg.s);
  if (!room || !emoji) return;
  const id = Number.isSafeInteger(msg.id) ? msg.id : undefined;
  if (!client.msgBucket.take()) return send(client, { t: 'notice', code: 'rate', id });
  room.log.push({ from: client.idx, m: emoji, s: msg.s });
  if (room.log.length > TRANSCRIPT_SIZE) room.log.shift();
  for (const other of room.members) {
    if (other !== client && !hidden(room, client.idx, other.idx)) send(other, { t: 'msg', m: emoji, s: msg.s, from: client.idx });
  }
}

/** Record whether this person takes voice messages, and tell the people they are chatting with when it changes. */
function setVoice(client, on) {
  if (client.voice === on) return;
  client.voice = on;
  const room = client.room;
  if (!room) return;
  for (const other of room.members) if (other !== client) send(other, { t: 'vopt', from: client.idx, on });
}

function onVoiceOpt(client, msg) {
  if (typeof msg.on === 'boolean') setVoice(client, msg.on);
}

/**
 * Someone who takes voice messages would like to send one to people who have not switched them on:
 * those are told, once per chat and per person asking, and decide for themselves.
 */
function onVoiceAsk(client) {
  const room = client.room;
  if (!room || !client.voice) return;
  for (const other of room.members) {
    const key = `${client.idx}>${other.idx}`;
    if (other === client || other.voice || room.invited.has(key) || hidden(room, client.idx, other.idx)) continue;
    room.invited.add(key);
    send(other, { t: 'vask', from: client.idx });
  }
}

/**
 * A voice message: a short recording, sent whole. It only goes to the people of the chat who switched
 * voice messages on, as a message that names the clip; their apps fetch the sound when they listen.
 * No filter can read a voice: what protects here is that both sides chose to take them, the length
 * limit, and the report, which carries the recordings to the moderator.
 */
function onVoice(client, msg) {
  const room = client.room;
  if (!room || typeof msg.d !== 'string') return;
  const id = Number.isSafeInteger(msg.id) ? msg.id : undefined;
  const refuse = (code) => send(client, { t: 'notice', code, id });
  if (!client.voice) return refuse('voiceoff');
  const to = room.members.filter((other) => other !== client && other.voice && !hidden(room, client.idx, other.idx));
  if (!to.length) return refuse('voiceoff');
  if (!client.voiceBucket.take() || !client.msgBucket.take()) return refuse('rate');
  const ms = Number.isFinite(msg.ms) ? Math.round(msg.ms) : 0;
  if (ms < 300 || ms > config.voice.maxMs + 1500 || msg.d.length > Math.ceil(config.voice.maxBytes / 3) * 4) return refuse('voicebad');
  const data = Buffer.from(msg.d, 'base64');
  const clip = data.length <= config.voice.maxBytes ? voices.put(room, data, Math.min(ms, config.voice.maxMs)) : null;
  if (!clip) return refuse('voicebad');
  room.log.push({ from: client.idx, m: VOICE_MARK, v: clip });
  if (room.log.length > TRANSCRIPT_SIZE) room.log.shift();
  for (const other of to) send(other, { t: 'msg', m: VOICE_MARK, v: clip, from: client.idx });
}

function onTyping(client, msg) {
  const room = client.room;
  if (!room || !client.typingBucket.take()) return;
  const payload = { t: 'typing', on: msg.on === true, from: client.idx };
  for (const other of room.members) if (other !== client && !hidden(room, client.idx, other.idx)) send(other, payload);
}

/**
 * A card can be reported or blocked before any chat, from the proposal that shows it. The person who
 * does so leaves the proposal; the others get their place back.
 */
function onProposalFlag(client, msg, report) {
  const proposal = client.proposal;
  const others = proposal.members.filter((member) => member !== client);
  const target = others.length === 1 ? others[0] : proposal.members[msg.target - 1];
  if (!target || target === client) return;
  let out = 0;
  if (report) {
    out = moderation.report({
      reporter: client.device,
      reported: target.device,
      reportedIp: target.ip,
      reportedCountry: target.country,
      reportedName: target.card.name,
      reason: REPORT_REASONS.has(msg.reason) ? msg.reason : 'other',
      transcript: [],
    });
  } else {
    moderation.block(client.device, target.device, true);
  }
  endProposal(proposal, client);
  send(client, { t: report ? 'reported' : 'blocked' });
  if (out) ban(target, out);
}

/**
 * Someone who has just been suspended is taken out of everything and their app is told until
 * when, and why (an app from before the reasons shows the date alone).
 */
function ban(reported, until = Date.now() + config.banMs, why = moderation.banReason(reported.device) ?? 'reports') {
  withdraw(reported);
  leaveRoom(reported);
  unqueue(reported);
  raw(reported.ws, { t: 'banned', until, why });
  const conn = reported.conn;
  if (conn) {
    conn.session = null;
    conn.ws.close(4003, 'banned');
  }
  drop(reported);
}

function onReport(client, msg) {
  if (client.proposal) return onProposalFlag(client, msg, true);
  const room = client.room ?? client.lastRoom;
  if (!room) return;
  const others = room.roster.filter((e) => e.client !== client);
  // In a pair the target is implicit; in a group the app says who.
  const target = others.length === 1 ? others[0] : others.find((e) => e.idx === msg.target);
  const key = target && `${client.idx}>${target.idx}`;
  if (!target || room.reports.has(key)) return;
  room.reports.add(key);

  const out = moderation.report({
    reporter: client.device,
    reported: target.device,
    reportedIp: target.ip,
    reportedCountry: target.country,
    reportedName: target.name,
    reason: REPORT_REASONS.has(msg.reason) ? msg.reason : 'other',
    transcript: room.log.map((e) => ({
      from: e.from === target.idx ? 'reported' : e.from === client.idx ? 'reporter' : 'other',
      m: e.m,
      ...(e.s ? { s: e.s } : {}),
      // A voice message goes to the moderator as its recording, when the server still has it.
      ...(e.v ? { v: { ms: e.v.ms, x: e.v.x, data: voices.get(e.v.k)?.data ?? null } } : {}),
    })),
  });

  leaveRoom(client);
  send(client, { t: 'reported' });

  if (out) ban(target.client, out);
}

/**
 * Block someone without reporting them: the two are never matched again, and nothing goes to moderation.
 * In a pair the chat ends for the person who blocks. In a group they stay, and the two stop seeing
 * each other's messages: the app takes the blocked person's messages off the screen.
 */
function onBlock(client, msg) {
  if (client.proposal) return onProposalFlag(client, msg, false);
  const room = client.room ?? client.lastRoom;
  if (!room) return;
  const others = room.roster.filter((e) => e.client !== client);
  const target = others.length === 1 ? others[0] : others.find((e) => e.idx === msg.target);
  if (!target || room.blocks.has(`${client.idx}>${target.idx}`)) return;
  room.blocks.add(`${client.idx}>${target.idx}`);
  moderation.block(client.device, target.device, true);
  if (client.room === room && room.size > 2) return send(client, { t: 'blocked', target: target.idx });
  leaveRoom(client);
  send(client, { t: 'blocked' });
}

/** The app is going to the background: keep the place and switch to notifications. */
function onBackground(client) {
  detach(client, { background: true });
}

/** The app registers (or withdraws) the address Apple uses to notify this device. */
function onPushToken(client, msg) {
  if (msg.token === null) client.push = null;
  else if (typeof msg.token === 'string' && PUSH_TOKEN.test(msg.token)) {
    if (client.push?.value !== msg.token) client.push = { value: msg.token, sandbox: false };
  }
}

/**
 * The app shows a purchase made from Apple (a subscription or a pass). The answer says until when
 * the paid options are on for this person (0: not at all) and how long their place is now kept.
 */
function onPlus(client, msg) {
  if (!client.plusBucket.take()) return;
  const until = plus.grant(client.device, msg.jws);
  if (until > client.plusUntil) client.plusUntil = until;
  send(client, { t: 'plus', until: isPlus(client) ? client.plusUntil : 0, keep: isPlus(client) ? config.plus.awayMs : config.awayMs });
}

/**
 * Find the previous person again, after a one-to-one chat. The first to ask needs the paid options;
 * the other is told and only has to agree. Once both have asked, they are put back together,
 * whatever each was doing meanwhile.
 */
function onAgain(client) {
  if (!client.findBucket.take()) return send(client, { t: 'notice', code: 'rate' });
  const pair = client.lastPair;
  const other = pair && Date.now() - pair.at < config.plus.againMs ? sessions.get(pair.device) : null;
  if (!other || other.ws === null || other.lastPair?.device !== client.device || moderation.isBlocked(client.device, other.device)) {
    client.lastPair = null;
    return send(client, { t: 'again', state: 'gone' });
  }
  if (other.againWith !== client.device) {
    if (!isPlus(client)) return send(client, { t: 'notice', code: 'plus' });
    client.againWith = other.device;
    send(client, { t: 'again', state: 'asked' });
    return send(other, { t: 'again', state: 'invited' });
  }
  for (const one of [client, other]) {
    withdraw(one);
    leaveRoom(one);
    unqueue(one);
    one.lastRoom = null;
    one.lastPair = null;
    one.size = 2;
    one.wantCountry = null;
    one.lounge = client.lounge;
  }
  openRoom([client, other]);
}

const handlers = {
  plus: onPlus,
  again: onAgain,
  find: onFind,
  answer: onAnswer,
  leave: onLeave,
  msg: onMsg,
  typing: onTyping,
  report: onReport,
  block: onBlock,
  sticker: onSticker,
  voice: onVoice,
  vopt: onVoiceOpt,
  vask: onVoiceAsk,
  bg: onBackground,
  push: onPushToken,
};

/** How many people are waiting or chatting in each lounge right now; empty lounges are left out. */
function loungeCounts() {
  const counts = {};
  for (const client of sessions.values()) {
    if (client.state === 'idle') continue;
    counts[client.lounge] = (counts[client.lounge] ?? 0) + 1;
  }
  return counts;
}

// ---------------------------------------------------------------- sockets

const server = http.createServer((req, res) => {
  const url = new URL(req.url ?? '/', 'http://localhost');
  res.setHeader('access-control-allow-origin', '*');
  if (url.pathname === '/health' || url.pathname === '/stats') {
    res.setHeader('content-type', 'application/json');
    res.setHeader('cache-control', 'no-store');
    return res.end(
      JSON.stringify({
        ok: true,
        online: sessions.size,
        // Open sockets, the most this server accepts, and how many files (sockets) the system lets it open.
        sockets: { open: conns.size, max: config.maxConnections, system: FILE_LIMIT },
        push: pusher.enabled,
        lounges: loungeCounts(),
        // Voice messages held in memory right now (see voice.js); the field also tells that this server takes them.
        voice: voices.stats(),
        letters: letters ? letters.post.stats() : null,
      }),
    );
  }
  if (url.pathname === '/about') {
    // The address people write to, shown inside the app (contact sheet).
    res.setHeader('content-type', 'application/json');
    res.setHeader('cache-control', 'max-age=300');
    return res.end(JSON.stringify({ contact: config.contactEmail || null }));
  }
  if (url.pathname.startsWith('/v1/')) {
    if (letters) return letters.handle(req, res, url);
    res.statusCode = 503;
    res.setHeader('content-type', 'application/json');
    return res.end(JSON.stringify({ error: 'server' }));
  }
  if (url.pathname === '/legal' || url.pathname === '/support') {
    // The pages state how long letters are kept: the figures come from the settings in force.
    const letterDays = letters
      ? { days: letters.settings.letterRetentionDays, reportDays: letters.settings.reportRetentionDays }
      : undefined;
    const lang = pageLanguage(url, req.headers['accept-language']);
    res.setHeader('content-type', 'text/html; charset=utf-8');
    return res.end(
      url.pathname === '/legal'
        ? legalPage(config.contactEmail, lang, config.reportRetentionDays, letterDays)
        : supportPage(config.contactEmail, lang, letterDays),
    );
  }
  if (url.pathname === '/moderation' && isModerator(url.searchParams.get('key'), config.adminKey)) {
    res.setHeader('content-type', 'text/html; charset=utf-8');
    res.setHeader('cache-control', 'no-store');
    res.setHeader('x-robots-tag', 'noindex');
    return res.end(
      moderationPage(moderation.listReports(), {
        key: url.searchParams.get('key'),
        retentionDays: config.reportRetentionDays,
        banThreshold: config.reportBanThreshold,
        windowHours: Math.round(config.reportWindowMs / 3600_000),
        banHours: Math.round(config.banMs / 3600_000),
        holdHours: Math.round(config.minorHoldMs / 3600_000),
      }),
    );
  }
  // The moderator's decision on one report: ban for good, or close it and let the person back in.
  if (url.pathname === '/moderation/decide' && req.method === 'POST' && isModerator(url.searchParams.get('key'), config.adminKey)) {
    let body = '';
    req.on('data', (chunk) => {
      body += chunk;
      if (body.length > 2048) req.destroy();
    });
    req.on('end', () => {
      const form = new URLSearchParams(body);
      const done = moderation.decide(form.get('id') ?? '', form.get('action') ?? '');
      // Someone banned while they are in the app is taken out of it right away.
      const live = done?.until ? sessions.get(done.device) : null;
      if (live) ban(live, done.until, 'mod');
      res.statusCode = 303;
      res.setHeader('location', `/moderation?key=${encodeURIComponent(url.searchParams.get('key'))}#r${encodeURIComponent(form.get('id') ?? '')}`);
      res.end();
    });
    return undefined;
  }
  // A voice message of a chat in progress, by the name the server gave it (only the people of the chat know it).
  const clipName = /^\/voice\/([0-9a-f]{32})\.(m4a|webm)$/.exec(url.pathname);
  if (clipName) {
    const clip = voices.get(clipName[1]);
    if (!clip || clip.ext !== clipName[2]) {
      res.statusCode = 404;
      return res.end();
    }
    return sendBytes(req, res, clip.data, clip.type);
  }
  // A recording kept with a report, for the moderator to listen to.
  if (url.pathname === '/moderation/voice' && isModerator(url.searchParams.get('key'), config.adminKey)) {
    const kept = moderation.voiceFile(url.searchParams.get('f') ?? '');
    if (!kept) {
      res.statusCode = 404;
      return res.end();
    }
    res.setHeader('x-robots-tag', 'noindex');
    return sendBytes(req, res, kept.data, kept.type);
  }
  if (url.pathname === '/safety') {
    res.setHeader('content-type', 'text/html; charset=utf-8');
    return res.end(safetyPage(config.contactEmail, pageLanguage(url, req.headers['accept-language']), { holdHours: Math.round(config.minorHoldMs / 3600_000) }));
  }
  if (letters && url.pathname === '/moderation/letters' && isModerator(url.searchParams.get('key'), config.adminKey)) {
    res.setHeader('content-type', 'text/html; charset=utf-8');
    res.setHeader('cache-control', 'no-store');
    res.setHeader('x-robots-tag', 'noindex');
    return res.end(
      lettersModerationPage(letters.post.reports(), {
        retentionDays: letters.settings.reportRetentionDays,
        banThreshold: letters.settings.reportBanThreshold,
        windowDays: Math.round(letters.settings.reportWindowMs / 86_400_000),
        banDays: Math.round(letters.settings.banMs / 86_400_000),
      }),
    );
  }
  res.statusCode = url.pathname === '/' ? 200 : 404;
  res.setHeader('content-type', 'text/plain; charset=utf-8');
  res.end(url.pathname === '/' ? 'Somewho — serveur de mise en relation.\n' : 'Not found\n');
});

/**
 * Send a sound file. Players, the iPhone's above all, ask for a file in pieces (`Range`) and will
 * not play from a server that cannot answer that way.
 */
function sendBytes(req, res, data, type) {
  res.setHeader('content-type', type);
  res.setHeader('accept-ranges', 'bytes');
  res.setHeader('cache-control', 'private, no-store');
  const range = /^bytes=(\d*)-(\d*)$/.exec(req.headers.range ?? '');
  let start = 0;
  let end = data.length - 1;
  if (range && (range[1] || range[2])) {
    if (range[1]) {
      start = Number(range[1]);
      if (range[2]) end = Math.min(Number(range[2]), end);
    } else {
      start = Math.max(0, data.length - Number(range[2]));
    }
    if (start > end || start >= data.length) {
      res.statusCode = 416;
      res.setHeader('content-range', `bytes */${data.length}`);
      return res.end();
    }
    res.statusCode = 206;
    res.setHeader('content-range', `bytes ${start}-${end}/${data.length}`);
  }
  res.setHeader('content-length', end - start + 1);
  return res.end(req.method === 'HEAD' ? undefined : data.subarray(start, end + 1));
}

// Room for a voice message (its file, written in base64), by far the largest thing an app sends.
const wss = new WebSocketServer({ server, path: '/ws', maxPayload: Math.ceil(config.voice.maxBytes / 3) * 4 + 4096 });

wss.on('connection', (ws, req) => {
  const rawIp = clientIp(req);
  const ip = hash(`i:${rawIp}`);

  if (conns.size >= config.maxConnections || (perIp.get(ip) ?? 0) >= config.maxPerIp) {
    ws.send(JSON.stringify({ t: 'full' }));
    return ws.close(4001, 'full');
  }

  const conn = { ws, ip, country: countryFor(req, rawIp), alive: true, session: null };
  conns.add(conn);
  perIp.set(ip, (perIp.get(ip) ?? 0) + 1);

  // A socket that never says hello is dropped.
  const helloTimer = setTimeout(() => !conn.session && ws.close(4000, 'no hello'), 10_000);

  ws.on('pong', () => (conn.alive = true));

  ws.on('message', (data, isBinary) => {
    if (isBinary) return;
    let msg;
    try {
      msg = JSON.parse(data.toString());
    } catch {
      return;
    }
    if (!msg || typeof msg.t !== 'string') return;
    if (msg.t === 'hello') return onHello(conn, msg);
    if (!conn.session) return;
    handlers[msg.t]?.(conn.session, msg);
  });

  ws.on('close', () => {
    clearTimeout(helloTimer);
    // `session` is already null when the socket was replaced, sent to the background or banned.
    if (conn.session) detach(conn.session);
    conns.delete(conn);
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
    if (sessions.size === lastOnline) return;
    lastOnline = sessions.size;
    for (const c of sessions.values()) send(c, { t: 'online', n: lastOnline });
  }, 4_000),
  setInterval(() => {
    for (const conn of conns) {
      if (!conn.alive) {
        conn.ws.terminate();
        continue;
      }
      conn.alive = false;
      conn.ws.ping();
    }
  }, 20_000),
  setInterval(() => moderation.sweep(), 10 * 60_000),
  setInterval(() => voices.sweep(), 60_000),
  setInterval(() => moderation.purgeReports(), 6 * 3600_000),
];
moderation.purgeReports();

server.listen(config.port, () => {
  console.log(`[somewho] listening on :${config.port}`);
  if (!pusher.enabled) console.warn('[somewho] APNS_KEY is not set: notifications are off.');
  if (letters) console.log(`[somewho] letters kept in ${letters.settings.dataDir}`);
  if (!config.hasStableSalt) {
    console.warn('[somewho] HASH_SALT is not set: bans and blocks reset at each restart.');
  }
});

function shutdown() {
  for (const t of timers) clearInterval(t);
  for (const conn of conns) conn.ws.close(1001, 'server restarting');
  pusher.close();
  letters?.close();
  server.close(() => process.exit(0));
  setTimeout(() => process.exit(0), 3_000).unref();
}
process.on('SIGTERM', shutdown);
process.on('SIGINT', shutdown);
