// Logique des parties : pure (pas de réseau), donc testable.
// Le serveur fait autorité sur les PV, les éliminations, les cadences de tir.
import {
  LIMITS, WEAPONS, PASS, SENTINEL, GADGETS, DEFAULT_SETTINGS, clampSettings,
  validSig, sigDistance, SIG_TWIN, shotDamage,
} from '../shared/config.js';

const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ'; // sans I ni O (confusions)
const SIG_MATCH_MAX = 1.15; // au-delà, la signature ne ressemble à personne
const SIG_MARGIN = 0.15;    // écart mini entre les deux meilleurs candidats pour être sûr de soi

let nextId = 1;
const uid = () => (nextId++).toString(36) + Math.floor(Math.random() * 1e6).toString(36);

// Rang de carrière annoncé par le joueur : purement décoratif (affiché à côté du nom), donc non vérifié.
const cleanRank = (r) => (Number.isInteger(r) && r >= 1 && r <= 12 ? r : 1);
function cleanName(n) {
  const s = String(n ?? '').replace(/[\u0000-\u001f<>]/g, '').trim().slice(0, LIMITS.nameMax);
  return s || 'Joueur';
}

export class Hub {
  // passCheck(jeton) : dit si un jeton d'achat donne le Pass Arène (voir pass.js). Par défaut : jamais.
  constructor({ now = Date.now, rng = Math.random, passCheck = () => false } = {}) {
    this.now = now;
    this.rng = rng;
    this.passCheck = passCheck;
    this.rooms = new Map();
  }

  // --- connexions -----------------------------------------------------------
  connect(send) {
    return { send, room: null, pid: null, pass: false };
  }

  disconnect(conn) {
    const room = conn.room;
    if (!room) return;
    const p = room.players.get(conn.pid);
    conn.room = null;
    if (!p || p.conn !== conn) return;
    p.conn = null;
    p.connected = false;
    p.lostAt = this.now();
    this.#broadcastRoom(room);
  }

  handle(conn, msg) {
    if (!msg || typeof msg !== 'object') return;
    const fn = this.#handlers[msg.t];
    if (!fn) return;
    try { fn.call(this, conn, msg); } catch (e) { conn.send({ t: 'err', code: 'generic' }); }
  }

  // --- boucle ---------------------------------------------------------------
  tick() {
    const now = this.now();
    for (const room of this.rooms.values()) {
      // ménage
      const anyone = [...room.players.values()].some((p) => p.connected);
      if (!anyone) {
        room.emptySince ??= now;
        if (now - room.emptySince > LIMITS.roomIdleMs) { this.rooms.delete(room.code); continue; }
      } else room.emptySince = null;

      // hôte parti depuis 8 s -> passation
      const host = room.players.get(room.hostId);
      if (!host || (!host.connected && now - host.lostAt > 8000)) this.#migrateHost(room);

      // joueurs déconnectés d'un salon depuis 90 s -> retirés
      if (room.phase === 'lobby' || room.phase === 'results') {
        for (const p of [...room.players.values()]) {
          if (!p.connected && now - p.lostAt > 90_000) this.#removePlayer(room, p, false);
        }
      }

      if (room.phase === 'countdown' && now >= room.startAt) {
        room.phase = 'playing';
        this.#broadcastRoom(room);
      }
      if (room.phase === 'playing') {
        let changed = false;
        for (const p of room.players.values()) {
          if (p.role === 'player' && !p.alive && p.respawnAt && now >= p.respawnAt) {
            this.#spawn(room, p, now);
            changed = true;
            this.#broadcast(room, { t: 'ev', e: 'respawn', id: p.id });
          }
        }
        if (room.settings.mode === 'coop') changed = this.#coopTick(room, now) || changed;
        if (now >= room.endsAt && room.settings.mode !== 'coop') this.#endGame(room, 'time');
        else if (changed) this.#broadcastRoom(room);
      }
    }
  }

  // --- messages -------------------------------------------------------------
  #handlers = {
    ping(conn, m) { conn.send({ t: 'pong', c: m.c, s: this.now() }); },

    create(conn, m) {
      this.#leave(conn);
      this.#readPass(conn, m);
      const code = this.#newCode();
      const room = {
        code, phase: 'lobby', hostId: null, settings: { ...DEFAULT_SETTINGS }, pass: conn.pass,
        players: new Map(), startAt: 0, endsAt: 0, emptySince: null, round: 0, coop: null, last: null,
      };
      this.rooms.set(code, room);
      const p = this.#addPlayer(room, conn, m, 'player');
      room.hostId = p.id;
      this.#welcome(conn, room, p);
    },

    join(conn, m) {
      const code = String(m.code ?? '').toUpperCase().replace(/[^A-Z]/g, '');
      const room = this.rooms.get(code);
      if (!room) return conn.send({ t: 'err', code: 'roomNotFound' });
      this.#readPass(conn, m);
      // reprise de siège (reconnexion) grâce au jeton
      const back = m.token && [...room.players.values()].find((p) => p.token === m.token);
      if (back) {
        if (conn.room && conn.room !== room) this.#leave(conn);
        if (back.conn && back.conn !== conn) { back.conn.room = null; back.conn.send({ t: 'err', code: 'replaced' }); }
        back.conn = conn; back.connected = true; back.lostAt = 0;
        if (conn.pass && room.hostId === back.id) room.pass = true;
        conn.room = room; conn.pid = back.id;
        this.#welcome(conn, room, back);
        this.#broadcastRoom(room);
        return;
      }
      this.#leave(conn);
      const role = m.role === 'sentinel' ? 'sentinel' : 'player';
      const count = [...room.players.values()].filter((p) => p.role === role).length;
      if (count >= (role === 'sentinel' ? LIMITS.maxSentinels : LIMITS.maxPlayers)) {
        return conn.send({ t: 'err', code: 'roomFull' });
      }
      // Sans Pass Arène chez l'hôte : duel à 2, pas de Balise. On prévient l'hôte que quelqu'un attend à la porte.
      if (!room.pass && (role === 'sentinel' || count >= PASS.freePlayers)) {
        room.players.get(room.hostId)?.conn?.send({ t: 'ev', e: 'passWanted', name: cleanName(m.name) });
        return conn.send({ t: 'err', code: 'needPassHost' });
      }
      const p = this.#addPlayer(room, conn, m, role);
      if (room.phase === 'playing' || room.phase === 'countdown') {
        this.#resetStats(room, p);
        this.#spawn(room, p, this.now());
      }
      this.#welcome(conn, room, p);
      this.#broadcast(room, { t: 'ev', e: 'joined', id: p.id, name: p.name });
      this.#broadcastRoom(room);
    },

    leave(conn) { this.#leave(conn); },

    // Le joueur présente (ou retire) son Pass Arène. Celui de l'hôte débloque toute la partie, pour de bon.
    pass(conn, m) {
      this.#readPass(conn, { pass: m.token ?? null });
      conn.send({ t: 'pass', ok: conn.pass });
      const { room, p } = this.#ctx(conn); if (!p) return;
      if (conn.pass && room.hostId === p.id && !room.pass) { room.pass = true; this.#broadcastRoom(room); }
    },

    me(conn, m) {
      const { room, p } = this.#ctx(conn); if (!p) return;
      if (typeof m.name === 'string') p.name = cleanName(m.name);
      if (m.rank !== undefined) p.rank = cleanRank(m.rank);
      if (m.weapon in WEAPONS) {
        if (this.#weaponOk(room, conn, m.weapon)) p.weapon = m.weapon;
        else conn.send({ t: 'err', code: 'needPass' });
      }
      if (m.team === 'A' || m.team === 'B' || (m.team === null && p.role === 'sentinel')) {
        if (room.phase === 'lobby' || room.phase === 'results' || p.role === 'sentinel') p.team = m.team;
      }
      if (typeof m.ready === 'boolean') p.ready = m.ready;
      this.#broadcastRoom(room);
    },

    set(conn, m) {
      const { room, p } = this.#ctx(conn); if (!p || room.hostId !== p.id) return;
      if (room.phase !== 'lobby' && room.phase !== 'results') return;
      const next = clampSettings(m.settings, room.settings);
      if (!room.pass && !PASS.freeModes.includes(next.mode)) { // Équipes et Invasion coop : avec le Pass
        next.mode = PASS.freeModes.includes(room.settings.mode) ? room.settings.mode : PASS.freeModes[0];
        conn.send({ t: 'err', code: 'needPass' });
      }
      room.settings = next;
      this.#broadcastRoom(room);
    },

    shuffle(conn) {
      const { room, p } = this.#ctx(conn); if (!p || room.hostId !== p.id) return;
      const ps = [...room.players.values()].filter((x) => x.role === 'player');
      for (let i = ps.length - 1; i > 0; i--) {
        const j = Math.floor(this.rng() * (i + 1)); [ps[i], ps[j]] = [ps[j], ps[i]];
      }
      ps.forEach((x, i) => { x.team = i % 2 ? 'B' : 'A'; });
      this.#broadcastRoom(room);
    },

    kick(conn, m) {
      const { room, p } = this.#ctx(conn); if (!p || room.hostId !== p.id) return;
      const target = room.players.get(m.target);
      if (!target || target.id === p.id) return;
      target.conn?.send({ t: 'err', code: 'kicked' });
      this.#removePlayer(room, target, true);
    },

    // Signature de tenue : n'importe qui peut scanner n'importe qui.
    sig(conn, m) {
      const { room, p } = this.#ctx(conn); if (!p) return;
      const target = room.players.get(m.target);
      if (!target || !validSig(m.sig)) return;
      target.sigs.push(m.sig);
      if (target.sigs.length > 4) target.sigs.shift();
      this.#broadcastRoom(room);
    },

    start(conn) {
      const { room, p } = this.#ctx(conn); if (!p || room.hostId !== p.id) return;
      if (room.phase !== 'lobby' && room.phase !== 'results') return;
      const players = [...room.players.values()].filter((x) => x.role === 'player' && x.connected);
      if (room.settings.mode !== 'coop' && players.length < 2) return conn.send({ t: 'err', code: 'needTwo' });
      if (room.settings.mode === 'teams') this.#balanceTeams(room, players);
      const now = this.now();
      room.round++;
      for (const x of room.players.values()) x.seen = null; // mémoire de suivi : une par manche
      room.phase = 'countdown';
      room.startAt = now + LIMITS.countdownMs;
      room.endsAt = room.startAt + room.settings.duration * 60_000;
      room.last = null;
      room.coop = room.settings.mode === 'coop'
        ? { wave: 1, seed: Math.floor(this.rng() * 1e9), cleared: [], lives: Math.max(3, players.length * 2), score: 0, nextAt: 0 }
        : null;
      for (const x of room.players.values()) { this.#resetStats(room, x); this.#spawn(room, x, room.startAt); x.ready = false; }
      this.#broadcastRoom(room);
    },

    // Retour au salon depuis les résultats (sans minuteur d'attente).
    lobby(conn) {
      const { room, p } = this.#ctx(conn); if (!p || room.hostId !== p.id) return;
      if (room.phase !== 'results') return;
      room.phase = 'lobby';
      this.#broadcastRoom(room);
    },

    stop(conn) {
      const { room, p } = this.#ctx(conn); if (!p || room.hostId !== p.id) return;
      if (room.phase === 'playing' || room.phase === 'countdown') this.#endGame(room, 'host');
    },

    shot(conn, m) {
      const { room, p } = this.#ctx(conn); if (!p || room.phase !== 'playing') return;
      if (room.settings.mode === 'coop') return;
      const now = this.now();
      const sentinel = p.role === 'sentinel';
      const w = sentinel ? null : WEAPONS[p.weapon];
      const minGap = (sentinel ? SENTINEL.rate : w.rate) * 0.75;
      if (!sentinel && (!p.alive || now < room.startAt)) return;
      if (now - p.lastShotAt < minGap) return; // cadence trop élevée : ignoré
      p.lastShotAt = now;
      p.shots++;
      const hit = m.hit;
      if (!hit || typeof hit !== 'object') return;
      const target = this.#resolveTarget(room, p, hit);
      if (!target) return conn.send({ t: 'ev', e: 'miss', why: 'unknown' });
      if (now < target.shieldUntil) return conn.send({ t: 'ev', e: 'blocked', target: target.id });
      const zone = hit.zone === 'head' || hit.zone === 'limb' ? hit.zone : 'body';
      const dmg = sentinel
        ? Math.round(SENTINEL.dmg * room.settings.dmgMul)
        : shotDamage(p.weapon, zone, hit.size, { dmgMul: room.settings.dmgMul, overcharged: now < p.overUntil });
      target.hp = Math.max(0, target.hp - dmg);
      p.hits++; p.dmg += dmg; p.score += dmg;
      const killed = target.hp <= 0;
      this.#broadcast(room, { t: 'ev', e: 'hit', by: p.id, target: target.id, dmg, zone, hp: target.hp, killed });
      if (killed) {
        target.alive = false; target.deaths++;
        p.kills++; p.score += 100;
        const lives = room.settings.lives;
        if (lives > 0) target.lives = Math.max(0, target.lives - 1);
        target.respawnAt = (lives === 0 || target.lives > 0) ? now + room.settings.respawn * 1000 : 0;
        this.#checkElimination(room);
      }
      if (room.phase === 'playing') this.#broadcastRoom(room);
    },

    gadget(conn, m) {
      const { room, p } = this.#ctx(conn); if (!p || room.phase !== 'playing' || !p.alive) return;
      if (!room.settings.gadgets || p.role !== 'player') return;
      const g = GADGETS[m.g]; if (!g) return;
      const now = this.now();
      if (now < (p.gadgetAt[g.id] ?? 0)) return;
      p.gadgetAt[g.id] = now + g.cooldown;
      if (g.id === 'shield') p.shieldUntil = now + g.duration;
      if (g.id === 'overcharge') p.overUntil = now + g.duration;
      if (g.id === 'medkit') p.hp = Math.min(room.settings.hp, p.hp + g.heal);
      this.#broadcast(room, { t: 'ev', e: 'gadget', id: p.id, g: g.id });
      this.#broadcastRoom(room);
    },

    // --- Invasion coop : les ennemis sont simulés sur chaque téléphone,
    // le serveur synchronise les vagues, le score commun et les vies d'équipe.
    coop(conn, m) {
      const { room, p } = this.#ctx(conn);
      if (!p || room.phase !== 'playing' || !room.coop || p.role !== 'player') return;
      const c = room.coop; const now = this.now();
      if (m.a === 'score') {
        const kills = clampInt(m.kills, 0, 50), score = clampInt(m.score, 0, 20000);
        p.kills += kills; p.score += score; c.score += score;
      } else if (m.a === 'clear') {
        if (m.wave === c.wave && !c.cleared.includes(p.id)) c.cleared.push(p.id);
      } else if (m.a === 'down') {
        if (!p.alive) return;
        p.alive = false; p.deaths++; p.hp = 0;
        c.lives = Math.max(0, c.lives - 1);
        p.respawnAt = c.lives > 0 ? now + room.settings.respawn * 1000 : 0;
        this.#broadcast(room, { t: 'ev', e: 'down', id: p.id });
        const alive = [...room.players.values()].some((x) => x.role === 'player' && x.connected && x.alive);
        if (c.lives <= 0 && !alive) return this.#endGame(room, 'wiped');
      } else if (m.a === 'hp') {
        if (p.alive) p.hp = clampInt(m.hp, 1, room.settings.hp);
      } else return;
      this.#broadcastRoom(room);
    },
  };

  // --- interne ----------------------------------------------------------------
  #ctx(conn) {
    const room = conn.room;
    const p = room?.players.get(conn.pid);
    return { room, p: p && p.conn === conn ? p : null };
  }

  #newCode() {
    for (;;) {
      let c = '';
      for (let i = 0; i < 4; i++) c += CODE_ALPHABET[Math.floor(this.rng() * CODE_ALPHABET.length)];
      if (!this.rooms.has(c)) return c;
    }
  }

  #readPass(conn, m) {
    if (m.pass !== undefined) conn.pass = m.pass ? !!this.passCheck(m.pass) : false;
  }
  // Blasters du Pass : utilisables si la partie est débloquée (Pass de l'hôte) ou si le joueur a le sien.
  // Les blasters gagnés au rang sont laissés à l'app du joueur (sa carrière est sur son appareil).
  #weaponOk(room, conn, id) {
    return WEAPONS[id].tier !== 'pass' || room.pass || conn.pass;
  }

  #addPlayer(room, conn, m, role) {
    const used = new Set([...room.players.values()].map((p) => p.color));
    let color = 0; while (used.has(color)) color++;
    const teams = [...room.players.values()].filter((p) => p.role === 'player');
    const a = teams.filter((p) => p.team === 'A').length;
    const p = {
      id: uid(), token: uid() + uid(), name: cleanName(m.name), rank: cleanRank(m.rank), role, conn, connected: true, lostAt: 0,
      color, team: role === 'sentinel' ? null : (a <= teams.length - a ? 'A' : 'B'),
      weapon: m.weapon in WEAPONS && this.#weaponOk(room, conn, m.weapon) ? m.weapon : 'pulse', ready: false, sigs: [],
      hp: room.settings.hp, lives: room.settings.lives, alive: role === 'player',
      kills: 0, deaths: 0, shots: 0, hits: 0, dmg: 0, score: 0,
      respawnAt: 0, shieldUntil: 0, overUntil: 0, gadgetAt: {}, lastShotAt: 0,
    };
    room.players.set(p.id, p);
    conn.room = room; conn.pid = p.id;
    return p;
  }

  #resetStats(room, p) {
    Object.assign(p, { kills: 0, deaths: 0, shots: 0, hits: 0, dmg: 0, score: 0, gadgetAt: {}, lastShotAt: 0, overUntil: 0, lives: room.settings.lives });
  }

  #spawn(room, p, at) {
    p.hp = room.settings.hp;
    p.alive = p.role === 'player';
    p.respawnAt = 0;
    p.shieldUntil = at + LIMITS.spawnProtectMs;
  }

  #balanceTeams(room, players) {
    const a = players.filter((p) => p.team === 'A'), b = players.filter((p) => p.team === 'B');
    while (Math.abs(a.length - b.length) > 1) {
      const [from, to, name] = a.length > b.length ? [a, b, 'B'] : [b, a, 'A'];
      const moved = from.pop(); moved.team = name; to.push(moved);
    }
  }

  // Qui est touché ? Parmi les cibles possibles, celle dont la tenue ressemble
  // le plus à la signature vue par le tireur.
  #resolveTarget(room, shooter, hit) {
    const ff = room.settings.friendlyFire;
    const teams = room.settings.mode === 'teams';
    const cands = [...room.players.values()].filter((x) => {
      if (x === shooter || x.role !== 'player' || !x.alive || !x.connected) return false;
      if (shooter.role === 'sentinel') return shooter.team === null || x.team !== shooter.team || !teams;
      if (teams && !ff && x.team === shooter.team) return false;
      return true;
    });
    if (cands.length === 0) return null;
    if (cands.length === 1) return cands[0];
    if (!validSig(hit.sig)) return null;
    const cost = (sig, pl) => { let d = Infinity; for (const s of pl.sigs) d = Math.min(d, sigDistance(s, sig)); return d; };
    const ranked = cands.map((c) => ({ c, d: cost(hit.sig, c) })).sort((x, y) => x.d - y.d);
    let best = ranked[0].c, bestD = ranked[0].d, sure = ranked.length < 2 || ranked[1].d - bestD >= SIG_MARGIN;

    // Tenues proches : si le tireur voit plusieurs personnes à la fois, on les attribue toutes ensemble,
    // une personne par joueur. Deux sosies ne peuvent pas être tous les deux « Alice ».
    const others = Array.isArray(hit.others) ? hit.others.filter(validSig).slice(0, 3) : [];
    if (!sure && others.length) {
      const all = [...room.players.values()].filter((x) => x !== shooter && x.role === 'player' && x.sigs.length);
      const seen = [hit.sig, ...others];
      let top = null, topCost = Infinity;
      const walk = (i, used, total, first) => {
        if (total >= topCost) return;
        if (i === seen.length) { topCost = total; top = first; return; }
        // « inconnu » : un passant, ou un joueur pas encore scanné
        walk(i + 1, used, total + SIG_MATCH_MAX, i === 0 ? null : first);
        for (const pl of i === 0 ? cands : all) {
          if (used.has(pl) || !pl.sigs.length) continue;
          used.add(pl); walk(i + 1, used, total + cost(seen[i], pl), i === 0 ? pl : first); used.delete(pl);
        }
      };
      walk(0, new Set(), 0, null);
      if (top) { best = top; bestD = cost(hit.sig, top); sure = true; }
    }

    // Mémoire par personne suivie : une fois quelqu'un identifié sans doute possible, il le reste
    // tant que le téléphone du tireur ne le perd pas de vue (tid = numéro de suivi côté tireur).
    const tid = Number.isInteger(hit.tid) ? hit.tid : null;
    shooter.seen ??= new Map();
    if (tid !== null && !sure) {
      const known = shooter.seen.get(tid);
      const pl = known && this.now() - known.at < 20_000 ? cands.find((c) => c.id === known.id) : null;
      if (pl && cost(hit.sig, pl) <= SIG_MATCH_MAX) { best = pl; bestD = cost(hit.sig, pl); sure = true; }
    }
    if (best && bestD <= SIG_MATCH_MAX) {
      if (tid !== null && sure) {
        if (shooter.seen.size > 32) shooter.seen.clear();
        shooter.seen.set(tid, { id: best.id, at: this.now() });
      }
      return best;
    }
    // une seule cible non scannée : par élimination, c'est elle
    const unscanned = cands.filter((c) => c.sigs.length === 0);
    if (unscanned.length === 1) return unscanned[0];
    return null;
  }

  // Paires de joueurs dont les tenues scannées se ressemblent trop (affiché dans le salon).
  #twins(room) {
    const ps = [...room.players.values()].filter((p) => p.role === 'player' && p.sigs.length), out = [];
    for (let i = 0; i < ps.length; i++) for (let j = i + 1; j < ps.length; j++) {
      let d = Infinity;
      for (const a of ps[i].sigs) for (const b of ps[j].sigs) d = Math.min(d, sigDistance(a, b));
      if (d < SIG_TWIN) out.push([ps[i].id, ps[j].id]);
    }
    return out;
  }

  #checkElimination(room) {
    if (room.settings.lives === 0) return;
    const inGame = [...room.players.values()].filter((p) => p.role === 'player' && (p.alive || p.respawnAt));
    if (room.settings.mode === 'teams') {
      const teams = new Set(inGame.map((p) => p.team));
      if (teams.size <= 1) this.#endGame(room, 'eliminated');
    } else if (inGame.length <= 1) this.#endGame(room, 'eliminated');
  }

  #coopTick(room, now) {
    const c = room.coop;
    const active = [...room.players.values()].filter((p) => p.role === 'player' && p.connected);
    if (active.length === 0) return false;
    const fighting = active.filter((p) => p.alive);
    if (!c.nextAt && fighting.length > 0 && fighting.every((p) => c.cleared.includes(p.id))) {
      c.nextAt = now + 4000;
      this.#broadcast(room, { t: 'ev', e: 'waveClear', wave: c.wave });
      return true;
    }
    if (c.nextAt && now >= c.nextAt) {
      c.wave++; c.cleared = []; c.nextAt = 0;
      c.seed = Math.floor(this.rng() * 1e9);
      return true;
    }
    return false;
  }

  #endGame(room, why) {
    const ps = [...room.players.values()].filter((p) => p.role === 'player');
    const rank = (a, b) => b.score - a.score || b.kills - a.kills || a.deaths - b.deaths;
    const mode = room.settings.mode;
    let winner = null, winTeam = null, draw = false;
    if (mode === 'teams') {
      const sum = (t) => ps.filter((p) => p.team === t);
      const stat = (t) => {
        const l = sum(t);
        return { alive: l.some((p) => p.alive || p.respawnAt), kills: l.reduce((s, p) => s + p.kills, 0), score: l.reduce((s, p) => s + p.score, 0) };
      };
      const A = stat('A'), B = stat('B');
      if (why === 'eliminated' && A.alive !== B.alive) winTeam = A.alive ? 'A' : 'B';
      else if (A.kills !== B.kills) winTeam = A.kills > B.kills ? 'A' : 'B';
      else if (A.score !== B.score) winTeam = A.score > B.score ? 'A' : 'B';
      else draw = true;
    } else if (mode === 'ffa') {
      const sorted = [...ps].sort(rank);
      if (why === 'eliminated') winner = ps.find((p) => p.alive || p.respawnAt)?.id ?? sorted[0]?.id ?? null;
      else if (sorted.length > 1 && rank(sorted[0], sorted[1]) === 0) draw = true;
      else winner = sorted[0]?.id ?? null;
    }
    room.phase = 'results';
    room.last = { why, winner, winTeam, draw, mode, wave: room.coop?.wave ?? 0, score: room.coop?.score ?? 0, round: room.round };
    for (const p of room.players.values()) { p.ready = false; p.respawnAt = 0; }
    this.#broadcastRoom(room);
  }

  #migrateHost(room) {
    const next = [...room.players.values()].find((p) => p.connected && p.role === 'player')
      ?? [...room.players.values()].find((p) => p.connected);
    if (!next || next.id === room.hostId) return;
    room.hostId = next.id;
    if (next.conn?.pass) room.pass = true; // une partie débloquée le reste ; un nouvel hôte avec le Pass la débloque
    this.#broadcast(room, { t: 'ev', e: 'host', id: next.id, name: next.name });
    this.#broadcastRoom(room);
  }

  #leave(conn) {
    const room = conn.room; if (!room) return;
    const p = room.players.get(conn.pid);
    conn.room = null; conn.pid = null;
    if (p && p.conn === conn) this.#removePlayer(room, p, true);
  }

  #removePlayer(room, p, announce) {
    room.players.delete(p.id);
    if (p.conn) { p.conn.room = null; p.conn.pid = null; }
    if (room.players.size === 0) { this.rooms.delete(room.code); return; }
    if (announce) this.#broadcast(room, { t: 'ev', e: 'left', id: p.id, name: p.name });
    if (room.hostId === p.id) this.#migrateHost(room);
    if (room.phase === 'playing') {
      if (room.settings.mode !== 'coop') {
        const left = [...room.players.values()].filter((x) => x.role === 'player');
        if (left.length < 2) return this.#endGame(room, 'left');
        this.#checkElimination(room);
      }
    }
    if (this.rooms.has(room.code)) this.#broadcastRoom(room);
  }

  #welcome(conn, room, p) {
    conn.send({ t: 'welcome', id: p.id, token: p.token, room: this.snapshot(room) });
  }

  snapshot(room) {
    return {
      code: room.code, phase: room.phase, hostId: room.hostId, settings: room.settings, pass: !!room.pass,
      twins: this.#twins(room),
      startAt: room.startAt, endsAt: room.endsAt, now: this.now(), round: room.round,
      coop: room.coop && { wave: room.coop.wave, seed: room.coop.seed, lives: room.coop.lives, score: room.coop.score, nextAt: room.coop.nextAt },
      last: room.last,
      players: [...room.players.values()].map((p) => ({
        id: p.id, name: p.name, rank: p.rank, role: p.role, team: p.team, color: p.color, weapon: p.weapon,
        ready: p.ready, connected: p.connected, scanned: p.sigs.length > 0,
        hp: p.hp, lives: p.lives, alive: p.alive, kills: p.kills, deaths: p.deaths,
        shots: p.shots, hits: p.hits, dmg: p.dmg, score: p.score,
        respawnAt: p.respawnAt, shieldUntil: p.shieldUntil, overUntil: p.overUntil, gadgetAt: p.gadgetAt,
      })),
    };
  }

  #broadcast(room, msg) {
    for (const p of room.players.values()) if (p.conn) p.conn.send(msg);
  }

  #broadcastRoom(room) {
    this.#broadcast(room, { t: 'room', room: this.snapshot(room) });
  }
}

function clampInt(v, lo, hi) {
  v = Math.floor(Number(v));
  if (!Number.isFinite(v)) return lo;
  return Math.min(hi, Math.max(lo, v));
}
