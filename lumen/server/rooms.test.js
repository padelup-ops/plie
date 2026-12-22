// Unit tests for the Hub room/game logic in server/rooms.js.
// Deterministic: a fake clock (`t`) and a seeded RNG (Math.random is stubbed
// because uid() in rooms.js calls it directly).
// Run: node --test server/rooms.test.js

import { test } from 'node:test';
import assert from 'node:assert/strict';
import { Hub } from './rooms.js';
import {
  LIMITS,
  SENTINEL,
  DEFAULT_SETTINGS,
  shotDamage,
  validSig,
} from '../shared/config.js';

// ---------------- deterministic clock / rng ----------------------

class XorShift {
  constructor(seed) {
    this.s = seed >>> 0;
  }
  next() {
    let x = this.s;
    x ^= x << 13;
    x ^= x >>> 17;
    x ^= x << 5;
    this.s = x >>> 0;
    return this.s / 4294967296;
  }
}

const rng = new XorShift(0x12345678);
// uid() in rooms.js calls Math.random directly
Math.random = () => rng.next();

let t = 1_000_000;
// These tests exercise the full game: every room is created by a host holding the Arena Pass.
// The free tier (2 players, ffa only, free blasters) is covered in pass.test.js.
const hub = new Hub({ now: () => t, rng: () => rng.next(), passCheck: (tok) => tok === 'PASS' });

const advance = (ms) => {
  t += ms;
  hub.tick();
};

// Latest room snapshot seen by a client ('welcome' carries one too).
const roomOf = (c) => {
  const m = c.msgs.findLast((x) => x.t === 'room' || x.t === 'welcome');
  return m ? m.room : null;
};

// ---------------- clients ----------------------------------------

const client = () => {
  const msgs = [];
  const conn = hub.connect((m) => msgs.push(m));
  return {
    conn,
    msgs,
    handle(msg) {
      hub.handle(conn, msg);
    },
    last(type) {
      return msgs.findLast((m) => m.t === type);
    },
    all(type) {
      return msgs.filter((m) => m.t === type);
    },
    clear() {
      msgs.length = 0;
    },
  };
};

const welcomeOf = (c) => c.last('welcome');

const create = (name) => {
  const c = client();
  c.handle({ t: 'create', name, pass: 'PASS' });
  assert.ok(welcomeOf(c), 'create must answer a welcome message');
  return c;
};

const join = (host, { name = 'Guest', role, token } = {}) => {
  const c = client();
  c.handle({
    t: 'join',
    code: welcomeOf(host).room.code,
    name,
    ...(role !== undefined ? { role } : {}),
    ...(token !== undefined ? { token } : {}),
  });
  return c;
};

// Start the game on the host's client and tick until 'playing'.
const startFfa = (c) => {
  c.handle({ t: 'start' });
  assert.strictEqual(roomOf(c).phase, 'countdown');
  const startAt = roomOf(c).startAt;
  t = startAt;
  hub.tick();
  assert.strictEqual(roomOf(c).phase, 'playing');
  return startAt;
};

// ---------------- tests ------------------------------------------

test('ping answers pong', () => {
  const c = create('Ping');
  const now = t;
  c.handle({ t: 'ping', c: 7 });
  const p = c.last('pong');
  assert.ok(p);
  assert.strictEqual(p.t, 'pong');
  assert.strictEqual(p.c, 7);
  assert.strictEqual(p.s, now);
});

test('create: welcome with id, token, 4-letter code, lobby phase, host', () => {
  const c = create('Ada');
  const w = welcomeOf(c);
  assert.match(w.id, /^[0-9a-z]+$/);
  assert.match(w.token, /^[0-9a-z]+$/);
  assert.match(w.room.code, /^[A-HJ-NP-Z]{4}$/);
  assert.strictEqual(w.room.code.length, 4);
  assert.strictEqual(w.room.phase, 'lobby');
  assert.strictEqual(w.room.hostId, w.id);
  assert.strictEqual(w.room.players.length, 1);
  assert.strictEqual(w.room.players[0].id, w.id);
  assert.strictEqual(w.room.players[0].team, 'A');
  assert.strictEqual(w.room.players[0].name, 'Ada');
  assert.strictEqual(w.room.settings.mode, 'ffa');
});

test('join: unknown code rejected; lowercase code accepted; room broadcast; team balance A then B', () => {
  const h = create('Host');
  const code = welcomeOf(h).room.code;

  const rejected = client();
  rejected.handle({ t: 'join', code: 'NOPE' });
  assert.strictEqual(rejected.last('err').code, 'roomNotFound');

  const p2 = client();
  p2.handle({ t: 'join', code: code.toLowerCase(), name: 'Béa' });
  const w2 = welcomeOf(p2);
  assert.ok(w2, 'second player gets a welcome');
  assert.strictEqual(w2.room.phase, 'lobby');
  assert.strictEqual(w2.room.players.length, 2);
  const me2 = w2.room.players.find((p) => p.id === w2.id);
  assert.strictEqual(me2.team, 'B'); // auto-balance: second player -> B

  assert.ok(h.all('ev').some((m) => m.e === 'joined' && m.id === w2.id));
  assert.ok(h.all('room').length >= 1, 'host receives a room broadcast');
  assert.ok(p2.all('room').length >= 1, 'joiner receives a room broadcast');

  const p3 = join(h, { name: 'Cec' });
  assert.strictEqual(welcomeOf(p3).room.players.find((p) => p.id === welcomeOf(p3).id).team, 'A'); // third -> A
});

test('room full: 12 players max, 13th rejected; 2 sentinels max, outside player count', () => {
  const h = create('Host');

  for (let i = 0; i < 11; i++) {
    const c = join(h, { name: `P${i}` });
    assert.ok(welcomeOf(c), `player ${i + 2} joined`);
  }
  // room now holds 12 players (host + 11)
  const p13 = join(h, { name: 'TooMany' });
  assert.strictEqual(p13.last('err').code, 'roomFull');

  // sentinels have their own limit of 2
  const s1 = join(h, { name: 'Sentinel1', role: 'sentinel' });
  assert.ok(welcomeOf(s1), 'first sentinel joins');
  const s2 = join(h, { name: 'Sentinel2', role: 'sentinel' });
  assert.ok(welcomeOf(s2), 'second sentinel joins');
  const s3 = join(h, { name: 'Sentinel3', role: 'sentinel' });
  assert.strictEqual(s3.last('err').code, 'roomFull');

  // players are still capped although sentinels are present
  const p13b = join(h, { name: 'P13b' });
  assert.strictEqual(p13b.last('err').code, 'roomFull');
});

test('settings: only host, invalid clamped/ignored, valid applied', () => {
  const h = create('Host');
  const p2 = join(h, { name: 'P2' });

  const valid = {
    mode: 'teams', hp: 150, lives: 3, duration: 8, respawn: 10, dmgMul: 1.5,
    friendlyFire: true, gadgets: false,
  };
  h.handle({ t: 'set', settings: valid });
  assert.deepStrictEqual(roomOf(h).settings, { ...DEFAULT_SETTINGS, ...valid });

  // non-host is ignored: no broadcast, settings unchanged
  const p2Rooms = p2.all('room').length;
  p2.handle({ t: 'set', settings: { hp: 300 } });
  assert.strictEqual(p2.all('room').length, p2Rooms);
  assert.deepStrictEqual(roomOf(h).settings, { ...DEFAULT_SETTINGS, ...valid });

  // invalid values are ignored (clampSettings)
  h.handle({ t: 'set', settings: { hp: 999, mode: 'banana', lives: 7, duration: 99, respawn: 99, dmgMul: 5, friendlyFire: 'yes', gadgets: 1 } });
  assert.deepStrictEqual(roomOf(h).settings, { ...DEFAULT_SETTINGS, ...valid });

  // valid partial update
  h.handle({ t: 'set', settings: { hp: 200, friendlyFire: false } });
  const s = roomOf(h).settings;
  assert.strictEqual(s.hp, 200);
  assert.strictEqual(s.friendlyFire, false);
  assert.strictEqual(s.gadgets, false);
  assert.strictEqual(s.mode, 'teams');

  // set during playing is ignored
  h.handle({ t: 'start' });
  t = roomOf(h).startAt;
  hub.tick();
  assert.strictEqual(roomOf(h).phase, 'playing');
  h.handle({ t: 'set', settings: { hp: 50 } });
  assert.strictEqual(roomOf(h).settings.hp, 200);
});

test('start: needTwo in ffa; coop starts alone; countdown -> playing via tick', () => {
  const h = create('Host');
  h.handle({ t: 'start' });
  assert.strictEqual(h.last('err').code, 'needTwo');
  assert.strictEqual(roomOf(h).phase, 'lobby');

  const p2 = join(h, { name: 'P2' });
  const t0 = t;
  h.handle({ t: 'start' });
  assert.strictEqual(roomOf(h).phase, 'countdown');
  assert.strictEqual(roomOf(h).startAt, t0 + LIMITS.countdownMs);
  assert.strictEqual(roomOf(h).endsAt, roomOf(h).startAt + 5 * 60_000);

  t = roomOf(h).startAt - 1;
  hub.tick();
  assert.strictEqual(roomOf(h).phase, 'countdown');
  t = roomOf(h).startAt;
  hub.tick();
  assert.strictEqual(roomOf(h).phase, 'playing');

  // coop can start with a single connected player
  const c = create('Solo');
  c.handle({ t: 'set', settings: { mode: 'coop' } });
  c.handle({ t: 'start' });
  assert.strictEqual(roomOf(c).phase, 'countdown');
  assert.ok(roomOf(c).coop);
  assert.ok(!c.last('err'));
});

test('shots ffa: no-signature hit targets the only opponent, damage formula, spawn protection, rate limit', () => {
  const h = create('Shooter');
  const p2 = join(h, { name: 'Target' });
  const startAt = startFfa(h);
  const hId = welcomeOf(h).id;
  const p2Id = welcomeOf(p2).id;
  const bodyDmg = shotDamage('pulse', 'body', undefined, { dmgMul: 1 }); // 12

  // spawn protection: shots blocked during the first spawnProtectMs after start
  t = startAt + LIMITS.spawnProtectMs - 1;
  hub.tick();
  h.handle({ t: 'shot', hit: {} });
  const blocked = h.last('ev');
  assert.ok(blocked);
  assert.strictEqual(blocked.e, 'blocked');
  assert.strictEqual(blocked.target, p2Id);
  assert.strictEqual(roomOf(h).players.find((p) => p.id === p2Id).hp, 100);

  // no signature, only one opponent -> attributed to it; damage == shotDamage(...)
  t = startAt + LIMITS.spawnProtectMs + 200; // > 105 ms after the blocked shot (fire-rate limit)
  hub.tick();
  h.handle({ t: 'shot', hit: {} });
  const hit1 = h.last('ev');
  assert.strictEqual(hit1.e, 'hit');
  assert.strictEqual(hit1.by, hId);
  assert.strictEqual(hit1.target, p2Id);
  assert.strictEqual(hit1.dmg, bodyDmg);
  assert.strictEqual(hit1.hp, 100 - bodyDmg);
  assert.strictEqual(roomOf(h).players.find((p) => p.id === p2Id).hp, 100 - bodyDmg);

  // headshot
  t += LIMITS.spawnProtectMs; // stay clear of the fire-rate limit
  hub.tick();
  h.handle({ t: 'shot', hit: { zone: 'head', size: 1 } });
  const head = h.last('ev');
  assert.strictEqual(head.dmg, shotDamage('pulse', 'head', 1, { dmgMul: 1 })); // 18

  // fire-rate limit: pulse rate 140 -> minGap 105 ms; a shot 50 ms later is ignored
  t += 50;
  hub.tick();
  const shotEvs = () => h.all('ev').filter((m) => ['hit', 'blocked', 'miss'].includes(m.e)).length; // ('joined' is an ev too)
  h.handle({ t: 'shot', hit: {} });
  assert.strictEqual(shotEvs(), 3); // blocked + 2 hits, no new event
  assert.strictEqual(roomOf(h).players.find((p) => p.id === hId).shots, 3);

  // exactly minGap later it is accepted again
  t += 55;
  hub.tick();
  h.handle({ t: 'shot', hit: {} });
  assert.strictEqual(shotEvs(), 4);
  assert.strictEqual(roomOf(h).players.find((p) => p.id === hId).shots, 4);
  assert.strictEqual(roomOf(h).players.find((p) => p.id === p2Id).hp, 100 - bodyDmg - head.dmg - bodyDmg);
});

test('kill: hp 0 => killed, stats updated, respawn after delay with full hp', () => {
  const h = create('A');
  const p2 = join(h, { name: 'B' });
  h.handle({ t: 'set', settings: { respawn: 3 } });
  h.handle({ t: 'me', weapon: 'lance' });
  const startAt = startFfa(h);
  const hId = welcomeOf(h).id;
  const p2Id = welcomeOf(p2).id;

  t = startAt + LIMITS.spawnProtectMs + 1;
  hub.tick();
  h.handle({ t: 'shot', hit: { zone: 'head', size: 1 } });
  const hit = h.last('ev');
  assert.strictEqual(hit.e, 'hit');
  assert.strictEqual(hit.killed, true);
  assert.strictEqual(hit.target, p2Id);
  assert.strictEqual(hit.dmg, shotDamage('lance', 'head', 1, { dmgMul: 1 })); // 110
  assert.strictEqual(hit.hp, 0);

  const snap = roomOf(h);
  assert.strictEqual(snap.players.find((p) => p.id === p2Id).alive, false);
  assert.strictEqual(snap.players.find((p) => p.id === p2Id).deaths, 1);
  assert.strictEqual(snap.players.find((p) => p.id === p2Id).respawnAt, t + 3000);
  const me = snap.players.find((p) => p.id === hId);
  assert.strictEqual(me.kills, 1);
  assert.strictEqual(me.score, hit.dmg + 100);

  // not yet respawned
  t += 1500;
  hub.tick();
  assert.strictEqual(roomOf(h).players.find((p) => p.id === p2Id).alive, false);

  // respawn: full hp
  t += 1500;
  hub.tick();
  const respawned = roomOf(h).players.find((p) => p.id === p2Id);
  assert.strictEqual(respawned.alive, true);
  assert.strictEqual(respawned.hp, 100);
  assert.strictEqual(respawned.respawnAt, 0);
  assert.ok(h.all('ev').some((m) => m.e === 'respawn' && m.id === p2Id));
});

test('lives: lives=1 ffa ends when one of two dies (eliminated, winner = survivor)', () => {
  const h = create('A');
  const p2 = join(h, { name: 'B' });
  h.handle({ t: 'set', settings: { lives: 1 } });
  h.handle({ t: 'me', weapon: 'lance' });
  const startAt = startFfa(h);
  const hId = welcomeOf(h).id;
  const p2Id = welcomeOf(p2).id;

  t = startAt + LIMITS.spawnProtectMs + 1;
  hub.tick();
  h.handle({ t: 'shot', hit: { zone: 'head', size: 1 } });
  assert.strictEqual(h.last('ev').killed, true);

  const snap = roomOf(h);
  assert.strictEqual(snap.phase, 'results');
  assert.strictEqual(snap.last.why, 'eliminated');
  assert.strictEqual(snap.last.winner, hId);
  assert.strictEqual(snap.last.mode, 'ffa');
  assert.strictEqual(snap.players.find((p) => p.id === p2Id).lives, 0);
  assert.strictEqual(snap.players.find((p) => p.id === p2Id).respawnAt, 0);

  // the dead player never respawns
  t += 10_000;
  hub.tick();
  assert.strictEqual(roomOf(h).phase, 'results');
  assert.strictEqual(roomOf(h).players.find((p) => p.id === p2Id).alive, false);
});

test('signatures: 3 players, sig-based targeting, miss when nobody matches', () => {
  const sigB = [0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0];
  const sigC = [0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0];
  const farSig = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1];
  [sigB, sigC, farSig].forEach((s) => assert.ok(validSig(s)));

  const h = create('A'); // scanner and shooter
  const p2 = join(h, { name: 'B' });
  const p3 = join(h, { name: 'C' });
  const startAt = startFfa(h);
  const ids = { h: welcomeOf(h).id, b: welcomeOf(p2).id, c: welcomeOf(p3).id };

  t = startAt + LIMITS.spawnProtectMs + 100;
  hub.tick();

  // register signatures (anyone can scan anyone)
  h.handle({ t: 'sig', target: ids.b, sig: sigB });
  h.handle({ t: 'sig', target: ids.c, sig: sigC });

  // shot whose signature is close to C's signature hits C and not B
  h.handle({ t: 'shot', hit: { sig: sigC } });
  const hitC = h.last('ev');
  assert.strictEqual(hitC.e, 'hit');
  assert.strictEqual(hitC.target, ids.c);
  const snap = roomOf(h);
  assert.strictEqual(snap.players.find((p) => p.id === ids.c).hp, 100 - shotDamage('pulse', 'body', undefined, { dmgMul: 1 }));
  assert.strictEqual(snap.players.find((p) => p.id === ids.b).hp, 100);

  // signature far from everyone, nobody unscanned -> miss
  t += 500; // clear of the fire-rate limit
  hub.tick();
  h.handle({ t: 'shot', hit: { sig: farSig } });
  assert.strictEqual(h.last('ev').e, 'miss');
  assert.strictEqual(h.last('ev').why, 'unknown');
});

test('teams: no friendly fire by default; friendlyFire allowed; winner team by kills at time end', () => {
  // Teams are re-balanced on start (2 vs 0 would become 1 vs 1), so use 2 vs 1.
  const sigMate = [0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0];
  const sigFoe = [0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0];
  const setup = (settings) => {
    const h = create('A1');
    h.handle({ t: 'set', settings });
    const mate = join(h, { name: 'A2' });
    const foe = join(h, { name: 'B1' });
    h.handle({ t: 'me', team: 'A' });
    mate.handle({ t: 'me', team: 'A' });
    foe.handle({ t: 'me', team: 'B' });
    const startAt = startFfa(h);
    const ids = { h: welcomeOf(h).id, mate: welcomeOf(mate).id, foe: welcomeOf(foe).id };
    const team = (id) => roomOf(h).players.find((p) => p.id === id).team;
    assert.strictEqual(team(ids.h), 'A');
    assert.strictEqual(team(ids.mate), 'A');
    assert.strictEqual(team(ids.foe), 'B');
    t = startAt + LIMITS.spawnProtectMs + 1;
    hub.tick();
    h.handle({ t: 'sig', target: ids.mate, sig: sigMate });
    h.handle({ t: 'sig', target: ids.foe, sig: sigFoe });
    return { h, ids };
  };

  // --- no friendly fire: even with the teammate's signature, the teammate is never hit
  {
    const { h, ids } = setup({ mode: 'teams' });
    h.handle({ t: 'shot', hit: { sig: sigMate } });
    assert.notStrictEqual(h.last('ev').target, ids.mate);
    assert.strictEqual(roomOf(h).players.find((p) => p.id === ids.mate).hp, 100);
  }

  // --- friendly fire: the teammate can be hit
  {
    const { h, ids } = setup({ mode: 'teams', friendlyFire: true });
    h.handle({ t: 'shot', hit: { sig: sigMate } });
    assert.strictEqual(h.last('ev').e, 'hit');
    assert.strictEqual(h.last('ev').target, ids.mate);
  }

  // --- winner team by kills at time end
  const h3 = create('T1');
  h3.handle({ t: 'set', settings: { mode: 'teams' } });
  const p5 = join(h3, { name: 'T2' });
  const startAt3 = startFfa(h3);
  const snap3 = roomOf(h3);
  const h3Id = welcomeOf(h3).id;
  const p5Id = welcomeOf(p5).id;
  const teamOf = (id) => snap3.players.find((p) => p.id === id).team;
  assert.strictEqual(teamOf(h3Id), 'A');
  assert.strictEqual(teamOf(p5Id), 'B');

  h3.handle({ t: 'me', weapon: 'lance' });
  t = startAt3 + LIMITS.spawnProtectMs + 1;
  hub.tick();
  h3.handle({ t: 'shot', hit: { zone: 'head', size: 1 } });
  assert.strictEqual(h3.last('ev').killed, true);

  t = snap3.endsAt;
  hub.tick();
  const last3 = roomOf(h3).last;
  assert.strictEqual(last3.why, 'time');
  assert.strictEqual(last3.winTeam, 'A');
  assert.strictEqual(last3.draw, false);
  assert.strictEqual(last3.winner, null);
});

test('time end: results with a winner in ffa, draw when tied', () => {
  // --- draw: equal scores
  const h = create('D1');
  const p2 = join(h, { name: 'D2' });
  const startAt = startFfa(h);
  const snap = roomOf(h);
  t = snap.endsAt;
  hub.tick();
  assert.strictEqual(roomOf(h).phase, 'results');
  assert.strictEqual(roomOf(h).last.why, 'time');
  assert.strictEqual(roomOf(h).last.draw, true);
  assert.strictEqual(roomOf(h).last.winner, null);

  // --- winner: higher score
  const h2 = create('W1');
  const p4 = join(h2, { name: 'W2' });
  const startAt2 = startFfa(h2);
  h2.handle({ t: 'me', weapon: 'lance' });
  t = startAt2 + LIMITS.spawnProtectMs + 1;
  hub.tick();
  h2.handle({ t: 'shot', hit: { zone: 'head', size: 1 } });
  assert.strictEqual(h2.last('ev').killed, true);
  t = roomOf(h2).endsAt;
  hub.tick();
  assert.strictEqual(roomOf(h2).last.why, 'time');
  assert.strictEqual(roomOf(h2).last.draw, false);
  assert.strictEqual(roomOf(h2).last.winner, welcomeOf(h2).id);
});

test('gadgets: shield invulnerability + cooldown, medkit capped at max hp, disabled when gadgets false', () => {
  const h = create('G1');
  const p2 = join(h, { name: 'G2' });
  const startAt = startFfa(h);
  const hId = welcomeOf(h).id;
  const p2Id = welcomeOf(p2).id;

  t = startAt + LIMITS.spawnProtectMs + 1;
  hub.tick();

  h.handle({ t: 'gadget', g: 'shield' });
  assert.ok(h.all('ev').some((m) => m.e === 'gadget' && m.g === 'shield' && m.id === hId));
  assert.ok(roomOf(h).players.find((p) => p.id === hId).shieldUntil > t);

  t += 1000;
  hub.tick();
  p2.handle({ t: 'shot', hit: {} }); // h is the only other candidate
  assert.strictEqual(p2.last('ev').e, 'blocked');
  assert.strictEqual(p2.last('ev').target, hId);
  assert.strictEqual(roomOf(h).players.find((p) => p.id === hId).hp, 100);

  // shield expired
  t = startAt + LIMITS.spawnProtectMs + 1 + 3000;
  hub.tick();
  p2.handle({ t: 'shot', hit: {} });
  assert.strictEqual(p2.last('ev').e, 'hit');
  assert.strictEqual(roomOf(h).players.find((p) => p.id === hId).hp, 100 - 12);

  // cooldown: immediate reuse ignored
  h.handle({ t: 'gadget', g: 'shield' });
  assert.strictEqual(h.all('ev').filter((m) => m.e === 'gadget' && m.g === 'shield').length, 1);

  // medkit heals but never above max hp
  h.handle({ t: 'gadget', g: 'medkit' });
  assert.strictEqual(roomOf(h).players.find((p) => p.id === hId).hp, 100); // 88 + 40 capped at 100

  // after cooldown the shield works again
  t += 30000;
  hub.tick();
  h.handle({ t: 'gadget', g: 'shield' });
  assert.strictEqual(h.all('ev').filter((m) => m.e === 'gadget' && m.g === 'shield').length, 2);

  // --- gadgets disabled
  const h3 = create('N1');
  h3.handle({ t: 'set', settings: { gadgets: false } });
  const p6 = join(h3, { name: 'N2' });
  const startAt3 = startFfa(h3);
  t = startAt3 + LIMITS.spawnProtectMs + 1;
  hub.tick();
  h3.handle({ t: 'gadget', g: 'shield' });
  assert.ok(!h3.all('ev').some((m) => m.e === 'gadget'));
  // only the spawn protection remains, no gadget shield
  assert.strictEqual(roomOf(h3).players.find((p) => p.id === welcomeOf(h3).id).shieldUntil, startAt3 + LIMITS.spawnProtectMs);
});

test('reconnection: same token returns same id and stats; host migration after 8s', () => {
  const h = create('Ada');
  const p2 = join(h, { name: 'Bob' });
  const hId = welcomeOf(h).id;
  const token = welcomeOf(h).token;

  // play to results so stats are meaningful
  const startAt = startFfa(h);
  h.handle({ t: 'me', weapon: 'lance' });
  t = startAt + LIMITS.spawnProtectMs + 1;
  hub.tick();
  h.handle({ t: 'shot', hit: { zone: 'head', size: 1 } });
  assert.strictEqual(h.last('ev').killed, true);
  t = roomOf(h).endsAt;
  hub.tick();
  assert.strictEqual(roomOf(h).phase, 'results');
  assert.strictEqual(roomOf(h).players.find((p) => p.id === hId).kills, 1);

  // disconnect the host, then reconnect with the same token
  const tNow = t;
  hub.disconnect(h.conn);
  const h2 = client();
  h2.handle({ t: 'join', code: welcomeOf(h).room.code, token, name: 'Ada2' });
  const w = welcomeOf(h2);
  assert.strictEqual(w.id, hId);
  assert.strictEqual(w.token, token);
  const me2 = w.room.players.find((p) => p.id === hId);
  assert.strictEqual(me2.name, 'Ada');
  assert.strictEqual(me2.kills, 1); // stats preserved
  assert.strictEqual(me2.connected, true);
  assert.strictEqual(w.room.hostId, hId);

  // disconnect again: no migration before 8 s
  hub.disconnect(h2.conn);
  t = tNow + 8000;
  hub.tick();
  assert.strictEqual(roomOf(p2).hostId, hId);

  // migration after 8 s
  t += 1;
  hub.tick();
  const p2Id = welcomeOf(p2).id;
  assert.strictEqual(roomOf(p2).hostId, p2Id);
  assert.ok(p2.all('ev').some((m) => m.e === 'host' && m.id === p2Id));
});

test('leave during a 2-player game ends the game (left)', () => {
  const h = create('L1');
  const p2 = join(h, { name: 'L2' });
  startFfa(h);
  const p2Id = welcomeOf(p2).id;

  h.handle({ t: 'leave' });
  assert.strictEqual(h.conn.room, null);
  assert.strictEqual(roomOf(p2).phase, 'results');
  assert.strictEqual(roomOf(p2).last.why, 'left');
});

test('rematch: from results, host start = new countdown with reset stats; lobby -> lobby', () => {
  const h = create('R1');
  const p2 = join(h, { name: 'R2' });
  const startAt = startFfa(h);
  h.handle({ t: 'me', weapon: 'lance' });
  t = startAt + LIMITS.spawnProtectMs + 1;
  hub.tick();
  h.handle({ t: 'shot', hit: { zone: 'head', size: 1 } });
  t = roomOf(h).endsAt;
  hub.tick();
  assert.strictEqual(roomOf(h).phase, 'results');
  assert.strictEqual(roomOf(h).round, 1);
  assert.strictEqual(roomOf(h).players.find((p) => p.id === welcomeOf(h).id).kills, 1);

  // non-host start is ignored
  p2.handle({ t: 'start' });
  assert.strictEqual(roomOf(p2).phase, 'results');

  // host rematch: new countdown immediately, stats reset
  h.handle({ t: 'start' });
  assert.strictEqual(roomOf(h).phase, 'countdown');
  assert.strictEqual(roomOf(h).round, 2);
  assert.strictEqual(roomOf(h).startAt, t + LIMITS.countdownMs);
  assert.strictEqual(roomOf(h).last, null);
  assert.strictEqual(roomOf(h).players.find((p) => p.id === welcomeOf(h).id).kills, 0);

  t = roomOf(h).startAt;
  hub.tick();
  assert.strictEqual(roomOf(h).phase, 'playing');

  // lobby from results
  const h3 = create('R3');
  const p4 = join(h3, { name: 'R4' });
  startFfa(h3);
  t = roomOf(h3).endsAt;
  hub.tick();
  assert.strictEqual(roomOf(h3).phase, 'results');
  h3.handle({ t: 'lobby' });
  assert.strictEqual(roomOf(h3).phase, 'lobby');
});

test('coop: score/clear/down shared state, wave +1 after 4s, wiped => results', () => {
  const c = create('Solo');
  c.handle({ t: 'set', settings: { mode: 'coop' } });
  c.handle({ t: 'start' });
  assert.strictEqual(roomOf(c).phase, 'countdown');
  assert.strictEqual(roomOf(c).coop.wave, 1);
  assert.strictEqual(roomOf(c).coop.lives, Math.max(3, 1 * 2));
  t = roomOf(c).startAt;
  hub.tick();
  assert.strictEqual(roomOf(c).phase, 'playing');

  const cId = welcomeOf(c).id;

  c.handle({ t: 'coop', a: 'score', kills: 2, score: 100 });
  assert.strictEqual(roomOf(c).coop.score, 100);
  assert.strictEqual(roomOf(c).players.find((p) => p.id === cId).kills, 2);

  // the "cleared" list is internal; the wave change is scheduled on the next tick
  c.handle({ t: 'coop', a: 'clear', wave: 1 });
  hub.tick();
  assert.strictEqual(roomOf(c).coop.nextAt, t + 4000);
  assert.ok(c.all('ev').some((m) => m.e === 'waveClear' && m.wave === 1));

  t = roomOf(c).coop.nextAt - 1;
  hub.tick();
  assert.strictEqual(roomOf(c).coop.wave, 1);

  t = roomOf(c).coop.nextAt;
  hub.tick();
  assert.strictEqual(roomOf(c).coop.wave, 2);
  assert.strictEqual(roomOf(c).coop.nextAt, 0);

  // clear for another wave is ignored
  c.handle({ t: 'coop', a: 'clear', wave: 99 });
  hub.tick();
  assert.strictEqual(roomOf(c).coop.nextAt, 0);
  assert.strictEqual(roomOf(c).coop.wave, 2);

  // wiped: 3 team lives, downed 3 times with respawns between (respawn = 5s)
  c.handle({ t: 'coop', a: 'down' });
  assert.strictEqual(roomOf(c).coop.lives, 2);
  t += 5000;
  hub.tick();
  assert.strictEqual(roomOf(c).players.find((p) => p.id === cId).alive, true);

  c.handle({ t: 'coop', a: 'down' });
  assert.strictEqual(roomOf(c).coop.lives, 1);
  t += 5000;
  hub.tick();
  assert.strictEqual(roomOf(c).players.find((p) => p.id === cId).alive, true);

  c.handle({ t: 'coop', a: 'down' });
  assert.strictEqual(roomOf(c).coop.lives, 0);
  assert.strictEqual(roomOf(c).phase, 'results');
  assert.strictEqual(roomOf(c).last.why, 'wiped');
});

test('sentinel: shot damages with SENTINEL.dmg, rate limited, never a target', () => {
  const sigH = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
  assert.ok(validSig(sigH));

  const h = create('T1');
  const p2 = join(h, { name: 'T2' });
  const sen = join(h, { name: 'Sen', role: 'sentinel' });
  const startAt = startFfa(h);
  const hId = welcomeOf(h).id;
  const senId = welcomeOf(sen).id;

  t = startAt + LIMITS.spawnProtectMs + 1;
  hub.tick();

  h.handle({ t: 'sig', target: hId, sig: sigH }); // anyone can scan anyone

  sen.handle({ t: 'shot', hit: { sig: sigH } });
  const hit = sen.last('ev');
  assert.strictEqual(hit.e, 'hit');
  assert.strictEqual(hit.by, senId);
  assert.strictEqual(hit.target, hId);
  assert.strictEqual(hit.dmg, Math.round(SENTINEL.dmg * 1)); // 14
  assert.strictEqual(roomOf(h).players.find((p) => p.id === hId).hp, 100 - 14);

  // rate limit: SENTINEL.rate 1300 -> minGap 975 ms
  sen.handle({ t: 'shot', hit: { sig: sigH } });
  assert.strictEqual(sen.all('ev').filter((m) => m.e === 'hit').length, 1);

  t += 975;
  hub.tick();
  sen.handle({ t: 'shot', hit: { sig: sigH } });
  assert.strictEqual(sen.all('ev').filter((m) => m.e === 'hit').length, 2);
  assert.strictEqual(roomOf(h).players.find((p) => p.id === hId).hp, 100 - 28);

  // a sentinel is never a target: disconnect the only other player, h shoots => miss
  hub.disconnect(p2.conn);
  h.handle({ t: 'shot', hit: {} });
  assert.strictEqual(h.last('ev').e, 'miss');
  assert.strictEqual(h.last('ev').why, 'unknown');
});

test('kick: host can kick; kicked client receives err kicked and is removed', () => {
  const h = create('K1');
  const p2 = join(h, { name: 'K2' });
  const p3 = join(h, { name: 'K3' });
  const p3Id = welcomeOf(p3).id;
  const hId = welcomeOf(h).id;

  h.handle({ t: 'kick', target: p3Id });
  assert.strictEqual(p3.last('err').code, 'kicked');
  assert.strictEqual(p3.conn.room, null);
  assert.strictEqual(p3.conn.pid, null);
  assert.ok(!roomOf(h).players.some((p) => p.id === p3Id));
  assert.ok(h.all('ev').some((m) => m.e === 'left' && m.id === p3Id));

  // kick self ignored
  h.handle({ t: 'kick', target: hId });
  assert.ok(roomOf(h).players.some((p) => p.id === hId));

  // non-host kick ignored
  p2.handle({ t: 'kick', target: hId });
  assert.ok(roomOf(p2).players.some((p) => p.id === hId));
});
