// Mode Invasion : vagues d'ennemis placés tout autour du joueur (360°).
// Variante « contre la montre » (opts.timed) : un temps fixe, des ennemis qui arrivent sans pause, le plus de points possible.
// Fonctionne hors ligne. En coop, un « adaptateur » relie les vagues, le score
// et les vies d'équipe au serveur (voir versus.js / main.js).
import { WEAPONS, GADGETS } from '/shared/config.js';
import { orient, dirFrom, viewAngles, pitchOf } from '../orient.js';
import { settings, save, ecoMode } from '../settings.js';
import { t } from '../i18n.js';
import { Gun } from './gun.js';
import { career } from '../career.js';
import { hud, vibrate, sfx } from './hud.js';
import { drawEnemy, drawHpBar, drawRadar, WEAK, ENEMY_COLOR } from './sprites.js';
import * as wrist from '../watch.js';

const EYE = 1.5; // hauteur des yeux du joueur (m)
// Zone de jeu « devant moi » : pour jouer assis ou dans peu de place. Les ennemis restent dans un secteur
// devant le joueur (demi-largeur « half », balancement compris) et autour de la hauteur où il tient son
// téléphone, bornée entre « low » et « high ». Le centre suit lentement son regard moyen (« follow », en secondes).
// « Tout autour » (settings.zone === 'around') : ils viennent de partout, il faut pouvoir tourner sur soi.
export const FRONT = { half: 0.5, sway: 0.2, follow: 10, low: -0.45, high: 0.15, floor: -0.3 };
// Ce que chaque type d'ennemi s'écarte de sa place (rad) : on lui garde cette marge à l'intérieur du secteur.
const SWAY = { drone: FRONT.sway, crawler: 0.12, boss: 0.3 };
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const wrap = (a) => Math.atan2(Math.sin(a), Math.cos(a));
const DODGE = 0.5; // pas de côté (m) qui fait rater un tir ennemi, quand la marche est suivie

// Le joueur s'est déplacé de mv (mètres, repère du jeu) : on ré-exprime la position de l'ennemi vue de
// sa nouvelle place. L'ennemi, lui, n'a pas bougé dans la pièce. Les ennemis au sol restent au sol.
function reanchor(e, mv) {
  const d = dirFrom(e.yaw, e.pitch), ground = e.type === 'crawler';
  const x = d[0] * e.dist - mv[0], y = d[1] * e.dist - mv[1], z = d[2] * e.dist - (ground ? 0 : mv[2]);
  const dist = Math.max(0.3, Math.hypot(x, y, z));
  let dy = Math.atan2(x, y) - orient.yaw0 - e.yaw; dy = Math.atan2(Math.sin(dy), Math.cos(dy));
  const dp = Math.asin(Math.max(-1, Math.min(1, z / dist))) - e.pitch;
  e.yaw += dy; if (e.baseYaw !== undefined) e.baseYaw += dy; if (e.homeYaw !== undefined) e.homeYaw += dy;
  e.pitch += dp; if (e.basePitch !== undefined) e.basePitch += dp;
  e.dist = dist;
}

function mulberry(seed) {
  let a = seed >>> 0;
  return () => { a = (a + 0x6D2B79F5) >>> 0; let x = Math.imul(a ^ (a >>> 15), 1 | a); x = (x + Math.imul(x ^ (x >>> 7), 61 | x)) ^ x; return ((x ^ (x >>> 14)) >>> 0) / 4294967296; };
}

const BASE = {
  drone:   { hp: 30,  r: 0.42, score: 50 },
  crawler: { hp: 45,  r: 0.9,  score: 75 },
  swarm:   { hp: 8,   r: 0.2,  score: 30 },
  boss:    { hp: 520, r: 1.5,  score: 1000 },
};

export class SoloMode {
  // opts : { weapon, maxHp, coop: adaptateur|null, timed: durée en secondes (contre la montre) ou 0, onEnd(stats) }
  constructor(stage, opts = {}) {
    this.stage = stage; this.opts = opts; this.coop = opts.coop ?? null;
    this.eco = ecoMode();
    this.maxHp = opts.maxHp ?? 100; this.hp = this.maxHp; this.alive = true;
    this.wave = 0; this.state = 'idle'; this.stateT = 0;
    this.enemies = []; this.queue = []; this.rng = Math.random;
    this.score = 0; this.kills = 0; this.shots = 0; this.hits = 0; this.combo = 0; this.comboT = 0;
    this.walked = 0; this.dodges = 0; // mètres parcourus et tirs esquivés (suivi de la marche)
    this.crits = 0; this.chain = 0; this.bestChain = 0; // tirs critiques ; éliminations enchaînées sans laisser retomber le combo
    this.pendKills = 0; this.pendScore = 0; this.syncT = 0;
    this.gadgetAt = {}; this.shieldUntil = 0; this.overUntil = 0;
    this.zoomed = false; this.lowT = 0; this.ended = false; this.clearSent = false;
    this.timed = this.coop ? 0 : opts.timed || 0; this.left = this.timed; // contre la montre : secondes restantes
    this.downT = 0; this.spawnT = 0; this.lastTick = 0;
    this.front = (opts.zone ?? settings.zone) !== 'around';
    this.zone = { yaw: 0, pitch: 0 }; this.anchor(1);
    this.gun = new Gun(opts.weapon ?? settings.weapon, {
      onFire: (w) => this.fire(w),
      onReload: (s) => { if (s === 'start') sfx.play('reload'); },
      onEmpty: () => sfx.play('empty'),
    });
    stage.lookDrag = true;
    hud.reset({ gadgets: true, zoom: this.gun.w.zoom > 1, timer: true });
    hud.hp(this.hp, this.maxHp);
  }

  // --- zone de jeu ------------------------------------------------------------
  // Recale le centre de la zone sur le regard du joueur (k = 1 : tout de suite ; 0,5 : à moitié).
  anchor(k) {
    const v = viewAngles();
    // téléphone pointé vers le sol (geste de rechargement) ou le plafond : le cap n'a plus de sens, on attend
    if (k < 1 && Math.abs(v.pitch) > 0.9) return;
    this.zone.yaw += wrap(v.yaw - this.zone.yaw) * k;
    this.zone.pitch += (clamp(v.pitch, FRONT.low, FRONT.high) - this.zone.pitch) * k;
  }

  // « Recentrer » (menu pause) : le joueur s'est réinstallé. Toute la zone, ennemis compris, vient devant lui,
  // à la hauteur où il tient maintenant son téléphone.
  recentre() {
    if (!this.front) return;
    const y0 = this.zone.yaw, p0 = this.zone.pitch;
    this.anchor(1);
    const dy = wrap(this.zone.yaw - y0), dp = this.zone.pitch - p0;
    for (const e of this.enemies) {
      e.yaw += dy; e.pitch += dp;
      for (const k of ['baseYaw', 'homeYaw']) if (e[k] !== undefined) e[k] += dy;
      for (const k of ['basePitch', 'lift']) if (e[k] !== undefined) e[k] += dp;
    }
  }

  // Changement de zone en cours de partie (Réglages) : vaut pour les prochains ennemis ; ceux déjà là finissent leur course.
  setZone(z) { this.front = z !== 'around'; if (this.front) this.anchor(1); }

  // Un cap d'apparition : dans la zone devant le joueur, ou à « spread » radians autour de son regard.
  around(spread) {
    const r = this.rng() * 2 - 1;
    return this.front ? this.zone.yaw + r * Math.min(FRONT.half - 0.2, spread) : viewAngles().yaw + r * spread;
  }

  // --- vagues -----------------------------------------------------------------
  startWave(n, seed, share = 1) {
    this.wave = n; this.clearSent = false; wrist.pulse('wave');
    this.anchor(n <= 1 ? 1 : 0.5);   // le joueur vient de souffler : c'est là qu'il est à l'aise
    this.rng = mulberry(seed ?? (Date.now() & 0xffffffff));
    const rng = this.rng, q = [];
    if (n % 5 === 0) q.push({ type: 'boss', at: 1.2 });
    const count = Math.max(2, Math.round((3 + n * 1.4) * share));
    let at = 0.6;
    for (let i = 0; i < count; i++) {
      const r = rng();
      const type = n >= 3 && r < 0.26 ? 'swarm' : n >= 2 && r < 0.58 ? 'crawler' : 'drone';
      if (type === 'swarm') for (let k = 0; k < 3; k++) q.push({ type, at: at + k * 0.25, group: i });
      else q.push({ type, at });
      at += Math.max(0.7, 2.6 - n * 0.12) * (0.6 + rng() * 0.8);
    }
    this.queue = q.sort((a, b) => a.at - b.at);
    this.state = 'fight'; this.stateT = 0;
    const boss = n % 5 === 0;
    hud.banner(boss ? t('hud.boss') : t('hud.wave', { n }), boss ? t('hud.wave', { n }) : '', 1800);
    hud.timerText(t('hud.wave', { n }));
    sfx.play(boss ? 'boss' : 'wave');
  }

  spawn(type, groupYaw) {
    const rng = this.rng, n = this.wave, b = BASE[type];
    const view = viewAngles();
    // Premières vagues : devant le joueur. Ensuite : de partout — sauf en zone « devant moi ».
    const arc = this.front ? Math.min(FRONT.half, 0.3 + n * 0.04) : Math.min(Math.PI, 0.35 + n * 0.3);
    let yaw = groupYaw ?? (this.front ? this.zone.yaw : view.yaw) + (rng() * 2 - 1) * arc;
    const edge = FRONT.half - (SWAY[type] ?? 0);
    if (this.front) yaw = this.zone.yaw + clamp(wrap(yaw - this.zone.yaw), -edge, edge);
    const lift = this.front ? this.zone.pitch : 0;   // hauteur de référence : l'horizon, ou celle du téléphone
    const hpMul = 1 + 0.07 * (n - 1);
    const e = {
      type, yaw, pitch: lift, dist: 8, r: b.r, hp: b.hp * hpMul, maxHp: b.hp * hpMul, score: b.score,
      seed: rng() * 100, age: 0, charge: 0, flash: 0, lunge: 0, cool: 2 + rng() * 2.5, hpFrac: 1,
      baseYaw: yaw, basePitch: lift, born: 0, lift, homeYaw: yaw,
    };
    const high = this.front ? 0.6 : 1;   // devant moi : les volants restent plus bas, près de la ligne de visée
    if (type === 'drone') { e.dist = 5.5 + rng() * 3.5; e.basePitch = lift + (this.front ? 0.02 : 0.08) + rng() * 0.32 * high; }
    if (type === 'crawler') { e.dist = 9 + rng() * 3; e.speed = (0.75 + rng() * 0.35) * (1 + 0.03 * n); }
    if (type === 'crawler' && !this.headTold && (settings.headTips | 0) < 3) {
      this.headTold = true; save({ headTips: (settings.headTips | 0) + 1 });
      hud.toast(t('hud.headTip'), 4200);
    }
    if (type === 'swarm') {
      e.dist = 9 + rng() * 2; e.basePitch = lift + (this.front ? 0.05 : 0.1) + rng() * 0.3 * high; e.speed = 2.1 + rng() * 0.6;
      e.baseYaw += (rng() - 0.5) * 0.5;
      if (this.front) e.baseYaw = this.zone.yaw + clamp(wrap(e.baseYaw - this.zone.yaw), -FRONT.half + 0.16, FRONT.half - 0.16);
    }
    if (type === 'boss') { e.dist = 8.5; e.basePitch = lift + (this.front ? 0.14 : 0.22); e.hp = e.maxHp = b.hp + 160 * (n / 5 - 1); e.cool = 3; e.summon = 8; e.volley = 0; }
    this.enemies.push(e);
    return e;
  }

  // --- tir du joueur ------------------------------------------------------------
  fire(w) {
    const st = this.stage, now = performance.now();
    this.shots++;
    const over = now < this.overUntil;
    sfx.play(`shot_${w.id}`);
    st.tracer(over ? '#ff9d3f' : career.trail.color, w.tracer ?? 1);
    vibrate(8);
    const tol = w.spread * st.longSide, rx = st.reticle.x, ry = st.reticle.y;
    const cands = [];
    for (const e of this.enemies) {
      if (e.dead || !e.p || e.p.z <= 0) continue;
      const d = Math.hypot(e.p.x - rx, e.p.y - ry);
      if (d <= e.rs + tol) cands.push(e);
    }
    if (!cands.length) return;
    cands.sort((a, b) => a.dist - b.dist);
    const targets = w.pierce ? cands : [cands[0]];
    let any = false, kill = false, crit = false, headKill = false;
    for (const e of targets) {
      let mul = 1;
      if (w.near) mul = Math.max(0.3, Math.min(1, 1.3 - e.dist / 7));
      const isCrit = this.onWeakSpot(e, tol);
      // Point faible = élimination directe (tête du rampant, œil du drone), quel que soit le blaster.
      // Le boss, lui, encaisse : son œil ne fait « que » multiplier les dégâts.
      const fatal = isCrit && e.type !== 'boss';
      const dmg = Math.round(w.dmg * (isCrit ? w.head : 1) * mul * (over ? 2 : 1));
      any = true; crit ||= isCrit;
      if (this.damageEnemy(e, fatal ? Math.max(dmg, Math.ceil(e.hp)) : dmg, isCrit, fatal)) { kill = true; headKill ||= fatal; }
    }
    if (any) {
      this.hits++; if (crit) this.crits++;
      st.markHit(headKill ? 'headkill' : kill ? 'kill' : crit ? 'head' : 'hit');
      sfx.play(kill ? 'explode' : crit ? 'headshot' : 'hit');
      if (headKill) { sfx.play('headshot'); vibrate(22); }
    }
  }

  // Point faible de l'ennemi à l'écran : { x, y, r } en pixels, ou null s'il n'en a pas.
  weakSpot(e) {
    const k = WEAK[e.type], st = this.stage;
    if (!k || !e.p) return null;
    if (!k.head) return { x: e.p.x, y: e.p.y, r: k.r * e.rs };
    if (!st.gfx?.ok) return { x: e.p.x, y: e.p.y - k.up2d * e.rs, r: k.r2d * e.rs };   // dessin 2D de secours
    // Modèle 3D : on reprend sa base (Z vers le joueur, X horizontal, Y = Z × X, voir gfx3d) et la tête suit le
    // corps, penché vers l'avant. Viser la tête que l'on VOIT doit suffire, de près comme de loin.
    const d = dirFrom(e.yaw, e.pitch), h = Math.hypot(d[0], d[1]) || 1e-6;
    const a = k.lean + (e.lunge || 0) * k.lunge, ca = Math.cos(a), sa = Math.sin(a);
    const s = e.r * (0.35 + 0.65 * Math.min(1, e.age * 3.5));
    const up = (k.head[0] * ca - k.head[1] * sa + k.bob) * s, fwd = (k.head[0] * sa + k.head[1] * ca) * s;
    const y = [d[2] * d[0] / h, d[2] * d[1] / h, -h].map((v) => -v);   // Y du modèle = (-zz·zx/h, -zz·zy/h, h) avec Z = -d
    const P = [0, 1, 2].map((i) => d[i] * (e.dist - fwd) + y[i] * up);
    const p = st.project(P);
    if (p.z <= 0) return null;
    return { x: p.x, y: p.y, r: st.focal * k.r * s / Math.max(0.3, Math.hypot(P[0], P[1], P[2])) };
  }

  // Le viseur est-il sur le point faible ? La marge ne dépend presque pas du blaster : c'est la visée qui compte.
  onWeakSpot(e, tol) {
    const spot = this.weakSpot(e), st = this.stage;
    return !!spot && Math.hypot(spot.x - st.reticle.x, spot.y - st.reticle.y) <= spot.r + Math.min(tol * 0.4, 0.012 * st.longSide);
  }

  damageEnemy(e, dmg, crit, fatal = false) {
    const st = this.stage;
    e.hp -= dmg; e.flash = 1; e.hpFrac = Math.max(0, e.hp / e.maxHp);
    if (e.type !== 'bolt' && e.type !== 'orb') st.floater(e.p.x, e.p.y - e.rs, fatal ? t('hud.headshot') : String(dmg), crit ? '#ffd23f' : '#fff', crit);
    st.spark(e.p.x, e.p.y, ENEMY_COLOR[e.type], 5);
    if (e.hp > 0) return false;
    e.dead = true;
    st.spark(e.p.x, e.p.y, ENEMY_COLOR[e.type], e.type === 'boss' ? 60 : 16, e.type === 'boss' ? 2 : 1.2);
    st.gfx?.burst(dirFrom(e.yaw, e.pitch), e.dist, ENEMY_COLOR[e.type], e.r * (e.type === 'boss' ? 2.2 : 1.6));
    if (e.type === 'orb') { this.heal(30); sfx.play('medkit'); return true; }
    if (e.type === 'bolt') { this.addScore(10, 0); return true; }
    this.combo = Math.min(5, this.combo + 1); this.comboT = 3;
    this.chain++; this.bestChain = Math.max(this.bestChain, this.chain);
    if (this.chain % 5 === 0) { st.floater(st.reticle.x, st.reticle.y - 70, t('hud.chain', { n: this.chain }), '#ffd23f', true); vibrate(18); }
    const gain = Math.round(e.score * this.combo * (fatal ? 1.5 : 1));   // la précision paie : +50 %
    this.addScore(gain, 1);
    st.floater(e.p.x, e.p.y, `+${gain}`, '#ffd23f', true);
    if (e.type === 'boss') { st.whiteFlash(0.5); sfx.play('kill'); }
    // parfois, une capsule de soin apparaît à la place
    if (this.rng() < (e.type === 'boss' ? 1 : 0.1) && e.type !== 'swarm') {
      this.enemies.push({ type: 'orb', yaw: e.yaw, pitch: Math.max(e.lift ?? 0, e.pitch), dist: Math.min(5, e.dist), r: 0.3, hp: 1, maxHp: 1, hpFrac: 1, seed: e.seed, age: 0, flash: 0, charge: 0, life: 9 });
    }
    return true;
  }

  addScore(score, kills) {
    this.score += score; this.kills += kills;
    this.pendScore += score; this.pendKills += kills;
    hud.score(this.coop ? this.coop.teamScore() + this.pendScore : this.score);
  }

  heal(n) { if (!this.alive) return; this.hp = Math.min(this.maxHp, this.hp + n); hud.hp(this.hp, this.maxHp); this.coop?.hp(this.hp); }

  hurt(dmg, e) {
    if (!this.alive) return;
    const now = performance.now();
    if (now < this.shieldUntil) { sfx.play('shield'); return; }
    this.hp -= dmg;
    this.stage.takeHit(Math.min(0.9, 0.3 + dmg / 30));
    sfx.play('hurt', e?.p ? { pan: Math.max(-1, Math.min(1, e.p.vx * 2)) } : undefined);
    vibrate([30, 30, 30]);
    hud.hp(this.hp, this.maxHp);
    if (this.hp > 0) wrist.pulse('hit');
    if (this.hp <= 0) this.die();
    else this.coop?.hp(this.hp);
  }

  die() {
    this.alive = false; this.hp = 0; this.gun.enabled = false; this.gun.trigger(false);
    this.setZoom(false);
    sfx.play('death'); vibrate(200); wrist.pulse('down');
    if (this.coop) { this.coop.down(); hud.dead(t('hud.eliminatedSelf'), ''); }
    // contre la montre : on ne perd pas la partie, on perd du temps (et sa série)
    else if (this.timed) { this.downT = 3; this.combo = 0; this.chain = 0; this.comboT = 0; hud.dead(t('rush.down'), t('rush.back', { n: 3 })); }
    else this.finish();
  }

  // coop : le serveur nous fait réapparaître ; contre la montre : on revient après quelques secondes
  revive() {
    this.alive = true; this.hp = this.maxHp; this.gun.enabled = true; this.gun.ammo = this.gun.w.mag;
    this.shieldUntil = performance.now() + 2000;
    this.enemies = this.enemies.filter((e) => e.type !== 'bolt');
    hud.dead(null); hud.hp(this.hp, this.maxHp); sfx.play('respawn');
  }

  finish() {
    if (this.ended) return;
    this.ended = true;
    wrist.pulse('end');
    this.flushCoop();
    this.opts.onEnd?.({ timed: this.timed, wave: this.timed ? 0 : this.wave, score: this.score, kills: this.kills, shots: this.shots, hits: this.hits, crits: this.crits, chain: this.bestChain, walked: this.walked, weapon: this.gun.w.id });
  }

  // --- gadgets (hors ligne : gérés ici ; coop : idem, le serveur n'arbitre pas les ennemis)
  useGadget(id) {
    const g = GADGETS[id], now = performance.now();
    if (!g || !this.alive || now < (this.gadgetAt[id] ?? 0)) return;
    this.gadgetAt[id] = now + g.cooldown;
    if (id === 'shield') this.shieldUntil = now + g.duration;
    if (id === 'overcharge') this.overUntil = now + g.duration;
    if (id === 'medkit') this.heal(g.heal);
    sfx.play(id);
  }

  setZoom(on) { this.zoomed = on && this.gun.w.zoom > 1; this.stage.zoomTarget = this.zoomed ? this.gun.w.zoom : 1; }
  toggleZoom() { this.setZoom(!this.zoomed); }

  flushCoop() {
    if (this.coop && (this.pendKills || this.pendScore)) { this.coop.score(this.pendKills, this.pendScore); this.pendKills = 0; this.pendScore = 0; }
  }

  // --- contre la montre -----------------------------------------------------------
  // Pas de vagues : les ennemis arrivent sans pause, de plus en plus vite. Le niveau (this.wave, qui règle
  // leur résistance, leur cadence et l'angle d'où ils viennent) monte toutes les 15 secondes.
  rush(dt) {
    if (this.state === 'idle') {
      hud.timer(this.timed * 1000, 10);
      if (this.stateT < 0.6) return;
      this.state = 'rush'; this.stateT = 0; this.wave = 1; this.rng = mulberry(Date.now() & 0xffffffff);
      this.anchor(1);
      hud.banner(t('rush.title'), t('rush.go', { n: this.timed }), 1800);
      sfx.play('wave'); wrist.pulse('wave');
      return;
    }
    this.left = Math.max(0, this.timed - this.stateT);
    hud.timer(this.left * 1000, 10);
    const sec = Math.ceil(this.left);
    if (sec <= 5 && sec > 0 && sec !== this.lastTick) { this.lastTick = sec; sfx.play('countdown'); }
    if (this.left <= 0) {
      this.gun.enabled = false; this.gun.trigger(false); this.setZoom(false);
      hud.dead(null); hud.banner(t('rush.end'), '', 1200); sfx.play('go');
      this.finish();
      return;
    }
    if (!this.alive) {
      this.downT -= dt;
      if (this.downT <= 0) this.revive(); else hud.deadSub(t('rush.back', { n: Math.ceil(this.downT) }));
    }
    const level = 1 + Math.floor(this.stateT / 15);
    if (level !== this.wave) this.wave = level;
    const live = this.enemies.reduce((k, e) => k + (BASE[e.type] ? 1 : 0), 0);
    this.spawnT -= dt;
    if (!live) this.spawnT = Math.min(this.spawnT, 0.2);   // tout nettoyé : la suite arrive tout de suite
    if (this.spawnT <= 0 && live < Math.min(this.eco ? 6 : 8, 3 + level)) {
      const r = this.rng();
      const type = level >= 3 && r < 0.2 ? 'swarm' : level >= 2 && r < 0.5 ? 'crawler' : 'drone';
      if (type === 'swarm') { const gy = this.around(1.6); for (let k = 0; k < 3; k++) this.spawn('swarm', gy + (this.rng() - 0.5) * 0.4); }
      else this.spawn(type);
      this.spawnT = Math.max(0.45, 1.25 - level * 0.12) * (0.7 + this.rng() * 0.6);
    }
  }

  // --- boucle -----------------------------------------------------------------
  update(dt, now) {
    if (this.ended) return;
    const st = this.stage;
    this.stateT += dt;
    this.gun.update(now);
    hud.ammo(this.gun.ammo, this.gun.w.mag, this.gun.reloading);
    hud.gadgets(this.gadgetAt, now);
    hud.shielded(now < this.shieldUntil);
    if (this.comboT > 0) { this.comboT -= dt; if (this.comboT <= 0) { this.combo = 0; this.chain = 0; } }
    hud.combo(this.combo, this.chain, Math.max(0, this.comboT / 3));

    // devant moi : le centre de la zone suit doucement le regard moyen du joueur (il se réinstalle, la zone suit)
    if (this.front && this.alive) this.anchor(1 - Math.exp(-dt / FRONT.follow));

    // geste : baisser le téléphone vers le sol = recharger
    if (orient.source === 'sensor' && pitchOf(orient.fwd) < -1.05) { this.lowT += dt; if (this.lowT > 0.25) this.gun.reload(now); } else this.lowT = 0;

    if (this.coop) {
      this.gun.enabled = this.alive && !this.coop.counting();
      this.syncT += dt; if (this.syncT > 0.8) { this.syncT = 0; this.flushCoop(); }
      const c = this.coop.state();
      if (c && c.wave !== this.wave && this.alive) this.startWave(c.wave, c.seed, this.coop.share());
      if (!this.alive && this.coop.aliveOnServer()) this.revive();
      if (!this.alive) hud.deadSub(this.coop.respawnText());
    } else if (this.timed) { this.rush(dt); if (this.ended) return; }
    else if (this.state === 'idle') { if (this.stateT > 0.6) this.startWave(1); }
    else if (this.state === 'clear' && this.stateT > 3) this.startWave(this.wave + 1);

    if (this.state === 'fight') {
      const maxLive = Math.min(this.eco ? 6 : 9, 4 + Math.floor(this.wave / 3));
      const live = () => this.enemies.reduce((k, e) => k + (BASE[e.type] ? 1 : 0), 0);
      while (this.queue.length && this.queue[0].at <= this.stateT && live() < maxLive) {
        const q = this.queue.shift();
        if (q.type === 'swarm') {
          this._gy ??= {};
          this._gy[q.group] ??= this.around(2.2);
          this.spawn('swarm', this._gy[q.group] + (this.rng() - 0.5) * 0.4);
        } else this.spawn(q.type);
      }
      if (!this.queue.length && !this.enemies.some((e) => BASE[e.type])) {
        this.state = 'clear'; this.stateT = 0; this._gy = null;
        this.enemies = this.enemies.filter((e) => e.type === 'orb');
        hud.banner(t('hud.waveClear'), '', 1600);
        this.heal(15);
        if (this.coop && !this.clearSent) { this.clearSent = true; this.flushCoop(); this.coop.clear(this.wave); }
      }
    }

    // ennemis
    const f = st.focal;
    // Suivi de la marche : le joueur a bougé de « mv » depuis l'image précédente. Chaque ennemi garde sa
    // place dans la pièce, donc sa direction et sa distance vues du joueur changent : s'avancer vers un
    // drone le rapproche vraiment, faire un pas de côté le décale, reculer devant un rampant fait gagner du temps.
    const mv = st.walkDelta();
    if (mv) {
      this.walked += Math.hypot(mv[0], mv[1]);
      if (!this.walkTold) { this.walkTold = true; hud.toast(t('hud.walkOn'), 4200); }
      for (const e of this.enemies) {
        // un tir ennemi retient de combien le joueur s'est déplacé depuis qu'il est parti
        if (e.type === 'bolt') { e.shift ??= [0, 0, 0]; e.shift[0] += mv[0]; e.shift[1] += mv[1]; e.shift[2] += mv[2]; }
        reanchor(e, mv);
      }
    }
    for (const e of this.enemies) {
      e.age += dt; e.flash *= Math.exp(-dt * 10);
      this.behave(e, dt);
      e.p = st.project(dirFrom(e.yaw, e.pitch));
      e.rs = Math.max(6, f * e.r / Math.max(0.5, e.dist));
    }
    if (this.enemies.some((e) => e.dead || e.gone)) this.enemies = this.enemies.filter((e) => !e.dead && !e.gone);
  }

  behave(e, dt) {
    const n = this.wave, tt = e.age + e.seed;
    switch (e.type) {
      case 'drone':
        e.yaw = e.baseYaw + Math.sin(tt * 0.55) * (this.front ? FRONT.sway : 0.38);
        e.pitch = e.basePitch + Math.sin(tt * 0.9) * 0.05;
        this.shooter(e, dt, 3.2 + 2 * (e.seed % 1), 0.9, 10);
        break;
      case 'crawler': {
        if (e.dist > 1.3) { e.dist = Math.max(1.3, e.dist - e.speed * dt); e.yaw = e.baseYaw + Math.sin(tt * 1.3) * 0.12 * Math.min(1, e.dist / 6); }
        else { e.cool -= dt; if (e.cool <= 0) { e.cool = 1.1; e.lunge = 1; if (this.alive) this.hurt(12, e); } }
        e.lunge *= Math.exp(-dt * 6);
        // au sol ; devant moi, on borne la plongée : inutile de viser ses pieds depuis un canapé
        e.pitch = this.front ? e.lift + Math.max(FRONT.floor, Math.atan2(e.r - EYE, e.dist)) : Math.atan2(e.r - EYE, e.dist);
        break;
      }
      case 'swarm':
        e.dist -= e.speed * dt;
        e.yaw = e.baseYaw + Math.sin(tt * 3) * 0.16 * Math.min(1, e.dist / 4);
        e.pitch = e.lift + (e.basePitch - e.lift) * Math.min(1, e.dist / 6) + Math.sin(tt * 4) * 0.04;
        if (e.dist <= 0.8) { e.gone = true; if (this.alive) { this.hurt(8, e); if (e.p) this.stage.spark(e.p.x, e.p.y, '#ff9d3f', 10); } }
        break;
      case 'boss':
        // tout autour : il tourne lentement autour du joueur ; devant moi : il va et vient dans le secteur
        if (this.front) e.baseYaw = e.homeYaw + Math.sin(tt * 0.3) * SWAY.boss; else e.baseYaw += 0.13 * dt;
        e.yaw = e.baseYaw;
        e.pitch = e.basePitch + Math.sin(tt * 0.6) * 0.06;
        if (e.volley > 0) {
          e.vt -= dt;
          if (e.vt <= 0) { e.volley--; e.vt = 0.28; this.bolt(e, 9, (this.rng() - 0.5) * 0.12); }
        } else this.shooter(e, dt, Math.max(2.6, 4.6 - n * 0.06), 1.1, 0, () => { e.volley = 3; e.vt = 0; });
        e.summon -= dt;
        if (e.summon <= 0) { e.summon = 11; for (let k = 0; k < 3; k++) this.spawn('swarm', e.yaw + (k - 1) * 0.18); }
        break;
      case 'bolt':
        e.dist -= e.speed * dt;
        if (e.dist <= 0.6) {
          e.gone = true;
          // Suivi de la marche : un pas de côté (plus de 50 cm hors de la trajectoire) et le tir passe à côté.
          const sh = e.shift, d = sh && dirFrom(e.yaw, e.pitch), along = sh ? sh[0] * d[0] + sh[1] * d[1] + sh[2] * d[2] : 0;
          const side = sh ? Math.hypot(sh[0] - along * d[0], sh[1] - along * d[1], sh[2] - along * d[2]) : 0;
          if (side > DODGE && this.alive) {
            this.dodges++; this.addScore(25, 0); sfx.play('shield'); vibrate(12);
            this.stage.floater(this.stage.w / 2, this.stage.h * 0.62, t('hud.dodge'), '#6dff9a', true);
          } else if (this.alive) this.hurt(e.dmg, e);
        }
        break;
      case 'orb':
        e.life -= dt; if (e.life <= 0) e.gone = true;
        break;
    }
  }

  // Tireur : pause, charge visible (télégraphie), puis tir.
  shooter(e, dt, interval, chargeTime, dmg, onFire) {
    if (!this.alive) { e.charge = 0; return; }
    if (e.charge > 0) {
      e.charge += dt / chargeTime;
      if (e.charge >= 1) { e.charge = 0; e.cool = interval * (0.8 + this.rng() * 0.4) / (1 + 0.03 * this.wave); onFire ? onFire() : this.bolt(e, dmg, 0); }
    } else { e.cool -= dt; if (e.cool <= 0) e.charge = 0.001; }
  }

  bolt(from, dmg, jitter) {
    sfx.play('enemy_shot', from.p ? { pan: Math.max(-1, Math.min(1, from.p.vx * 2)) } : undefined);
    this.enemies.push({ type: 'bolt', yaw: from.yaw + jitter, pitch: from.pitch + jitter * 0.5, dist: from.dist, speed: from.dist / 1.25, dmg, r: 0.16, hp: 1, maxHp: 1, hpFrac: 1, seed: 0, age: 0, flash: 0, charge: 0 });
  }

  draw(ctx, st) {
    const list = this.enemies.slice().sort((a, b) => b.dist - a.dist);
    const m = 30;
    for (const e of list) {
      const p = e.p; if (!p) continue;
      const on = p.z > 0 && p.x > -e.rs && p.x < st.w + e.rs && p.y > -e.rs && p.y < st.h + e.rs;
      if (on) {
        // fondu à l'apparition
        if (!st.gfx?.ok) { // repli 2D ; sinon l'ennemi est dessiné en volume par gfx3d
          ctx.globalAlpha = Math.min(1, e.age * 2.5);
          drawEnemy(ctx, e, p.x, p.y, e.rs, st.time, this.eco);
          ctx.globalAlpha = 1;
        }
        drawHpBar(ctx, e, p.x, p.y, e.rs);
      }
      const inside = p.z > 0 && p.x > m && p.x < st.w - m && p.y > m && p.y < st.h - m;
      if (!inside && e.type !== 'orb') {
        const danger = e.type === 'bolt' || e.charge > 0 || (e.type === 'crawler' && e.dist < 3) || (e.type === 'swarm' && e.dist < 4);
        st.drawEdgeArrow(ctx, p, danger ? '#ff5a4a' : ENEMY_COLOR[e.type], danger ? 1 : 0);
      }
    }
    const now = performance.now(), w = this.gun.w;
    // une cible est-elle sous le viseur ?
    const tol = w.spread * st.longSide;
    const under = this.enemies.filter((e) => !e.dead && e.p && e.p.z > 0 && Math.hypot(e.p.x - st.reticle.x, e.p.y - st.reticle.y) <= e.rs + tol);
    const lock = under.length > 0;
    // le viseur passe au jaune sur un point faible : on sait AVANT de tirer que le coup sera décisif
    const weak = this.alive && under.some((e) => this.onWeakSpot(e, tol));
    st.drawReticle(ctx, { lock, weak, spread: tol, reload: this.gun.reloadProgress(now), disabled: !this.alive, color: now < this.overUntil ? '#ff9d3f' : '#fff' });
    const yaw = viewAngles().yaw;
    const mini = document.getElementById('mini-radar'), tac = document.getElementById('tac-radar');
    if (mini.offsetParent) drawRadar(mini, this.enemies, yaw);
    if (tac.offsetParent) drawRadar(tac, this.enemies, yaw);
    // le même radar, au poignet
    wrist.feed(() => wrist.packet({
      mode: this.timed ? 'rush' : this.coop ? 'coop' : 'solo', things: this.enemies, viewYaw: yaw,
      hp: this.hp, hpMax: this.maxHp, score: this.score, left: this.timed ? this.left : -1,
      label: this.timed ? '' : String(this.wave), alive: this.alive,
    }), now);
  }

  destroy() { this.ended = true; this.stage.lookDrag = false; this.stage.zoomTarget = 1; }
}
