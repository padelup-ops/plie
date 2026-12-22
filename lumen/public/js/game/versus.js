// Multijoueur : duel réel entre joueurs filmés par la caméra.
// Le téléphone détecte les personnes (sur l'appareil), le serveur arbitre.
import { SENTINEL } from '/shared/config.js';
import { net, me, send, serverNow, on } from '../net.js';
import { orient, pitchOf } from '../orient.js';
import { settings, ecoMode } from '../settings.js';
import { t } from '../i18n.js';
import { pickTarget, signature } from '../vision.js';
import { career } from '../career.js';
import { PersonTracker, IDENTITY } from './tracks.js';
import { camera, setLowLight, torchSupported, setTorch } from '../camera.js';
import { Gun } from './gun.js';
import { hud, vibrate, sfx, esc, playerColor } from './hud.js';
import * as wrist from '../watch.js';

const nameOf = (room, id) => room.players.find((p) => p.id === id)?.name ?? '?';
const colored = (room, id) => {
  const p = room.players.find((x) => x.id === id);
  return p ? `<b style="color:${playerColor(room, p)}">${esc(p.name)}</b>` : '?';
};

// Journal commun aux modes en ligne.
export function feedEvent(ev, room) {
  if (!room) return;
  if (ev.e === 'hit' && ev.killed) hud.feed(t('hud.kill', { a: colored(room, ev.by), b: colored(room, ev.target) }));
  else if (ev.e === 'joined') hud.feed(t('hud.joined', { name: `<b>${esc(ev.name)}</b>` }));
  else if (ev.e === 'left') hud.feed(t('hud.left', { name: `<b>${esc(ev.name)}</b>` }));
  else if (ev.e === 'host') hud.feed(t('error.hostLeft', { name: `<b>${esc(ev.name)}</b>` }));
}

// Compte à rebours commun (3, 2, 1, GO). Retourne true tant qu'il est en cours.
// `holder` mémorise le dernier affichage (lastCount, started).
export function runCountdown(holder, room) {
  const left = room.startAt - serverNow();
  if (left > 0) {
    const n = Math.ceil(left / 1000), label = n > 3 ? t('hud.countdown') : String(n);
    if (label !== holder.lastCount) { holder.lastCount = label; hud.count(label); sfx.play('countdown'); }
    return true;
  }
  if (!holder.started) { holder.started = true; hud.count(t('hud.go')); sfx.play('go'); setTimeout(() => hud.count(null), 700); }
  return false;
}

class OnlineBase {
  constructor(stage, vision) {
    this.stage = stage; this.vision = vision; this.eco = ecoMode();
    this.persons = []; this.lastDetect = 0; this.lastCount = null; this.started = false;
    this.tracker = new PersonTracker();
    this.sigs = new Map(); // personne suivie -> signature de tenue moyenne
    this.night = false; this.lowLight = false;
    this.off = [on('ev', (ev) => this.onEv(ev))];
  }
  // Repère de la caméra pour le suivi (voir tracks.js). Sans capteurs (visée au doigt), l'image ne
  // bouge pas quand le regard tourne : on garde alors un repère fixe et le suivi ne fait que lisser.
  trackCam() {
    const vw = camera.w || this.stage.video.videoWidth || 1280, vh = camera.h || this.stage.video.videoHeight || 720;
    const c = this.stage.cover;
    return { vw, vh, fv: this.stage.focal / c.s, basis: orient.source === 'sensor' ? orient : IDENTITY };
  }
  detect(now) {
    const gap = Math.max(this.eco ? 170 : 90, Math.min(420, this.vision.cost * 2.5));
    if (now - this.lastDetect < gap) return false;
    this.lastDetect = now;
    this.tracker.update(this.vision.detect(this.stage.video), now, this.trackCam());
    // Mode nuit : le détecteur travaille sur une image éclaircie (vision.js) ; ici on éclaircit aussi
    // l'affichage, on demande une pose plus longue à la caméra et on propose la lampe si elle existe.
    const v = this.vision;
    if (!v.mock && v.night !== this.night) {
      this.night = v.night;
      this.stage.setNight(v.night ? v.gamma : 1);
      // La pose longue et le bouton de la lampe restent jusqu'à la fin de la partie : si on les retirait dès que
      // l'image redevient assez claire (grâce à eux, justement), le mode nuit s'allumerait et s'éteindrait en boucle.
      if (v.night && !this.lowLight) {
        this.lowLight = true;
        setLowLight(true); hud.lamp(torchSupported());
        hud.toast(t('hud.night'), 3400);
      }
    }
    return true;
  }
  // Signature moyenne de chaque personne suivie : moins sensible à une image floue ou à un pli de tissu
  // qu'une mesure prise à l'instant du tir.
  learnSigs() {
    const seen = new Set();
    for (const p of this.persons) {
      seen.add(p.id);
      if (p.mockSig) continue;
      const s = signature(this.stage.video, p, this.vision.gamma); if (!s) continue;
      const cur = this.sigs.get(p.id);
      if (!cur || s.length > cur.length) this.sigs.set(p.id, s); // première mesure, ou les jambes viennent d'apparaître
      else this.sigs.set(p.id, cur.map((x, i) => (i < s.length ? +(x * 0.7 + s[i] * 0.3).toFixed(4) : x)));
    }
    for (const id of this.sigs.keys()) if (!seen.has(id)) this.sigs.delete(id);
  }
  // Ce qu'on envoie au serveur pour un tir : la tenue de la cible, celles des autres personnes visibles
  // (pour départager deux tenues proches) et le numéro de suivi de la cible.
  hitInfo(person) {
    const sigOf = (p) => p.mockSig ?? this.sigs.get(p.id) ?? signature(this.stage.video, p, this.vision.gamma);
    return { sig: sigOf(person), others: this.persons.filter((p) => p.id !== person.id).map(sigOf).filter(Boolean).slice(0, 3), tid: person.id };
  }
  // À chaque image : détection si c'est le moment, puis personnes replacées pour l'orientation courante.
  track(now) {
    const fresh = this.detect(now);
    this.persons = this.tracker.current(now, this.trackCam());
    if (fresh) this.learnSigs();
    return fresh;
  }
  countdown(room) { return runCountdown(this, room); }
  // marquage 3D des personnes détectées (voir gfx3d._syncHolos)
  holoColor(p) { return p === this.lock?.person ? 0x6dff9a : 0x8fdcff; }
  holos(st) {
    return this.persons.map((p) => {
      const hd = st.toScreen(p.head.x, p.head.y - p.head.r * 2.3), a = st.toScreen(p.torso.x0, p.torso.y0), b = st.toScreen(p.torso.x1, p.torso.y1);
      return { hx: hd.x, hy: hd.y, tx: (a.x + b.x) / 2, ty: a.y + (b.y - a.y) * 0.55, w: Math.max(b.x - a.x, (b.y - a.y) * 0.6), color: this.holoColor(p), lock: p === this.lock?.person };
    });
  }
  // cadre en coins autour d'une personne détectée
  bracket(ctx, st, p, color, strong) {
    const a = st.toScreen(p.box.x0, p.box.y0), b = st.toScreen(p.box.x1, p.box.y1);
    const w = b.x - a.x, h = b.y - a.y, L = Math.max(10, Math.min(w, h) * 0.18);
    ctx.strokeStyle = 'rgba(0,0,0,.5)'; ctx.lineWidth = strong ? 6 : 4; this._corners(ctx, a, b, L);
    ctx.strokeStyle = color; ctx.lineWidth = strong ? 3.5 : 2; this._corners(ctx, a, b, L);
    if (strong) {
      const hd = st.toScreen(p.head.x, p.head.y);
      ctx.globalAlpha = 0.8; ctx.lineWidth = 1.5; ctx.beginPath(); ctx.arc(hd.x, hd.y, p.head.r * st.cover.s, 0, 6.283); ctx.stroke(); ctx.globalAlpha = 1;
    }
  }
  _corners(ctx, a, b, L) {
    ctx.beginPath();
    ctx.moveTo(a.x, a.y + L); ctx.lineTo(a.x, a.y); ctx.lineTo(a.x + L, a.y);
    ctx.moveTo(b.x - L, a.y); ctx.lineTo(b.x, a.y); ctx.lineTo(b.x, a.y + L);
    ctx.moveTo(b.x, b.y - L); ctx.lineTo(b.x, b.y); ctx.lineTo(b.x - L, b.y);
    ctx.moveTo(a.x + L, b.y); ctx.lineTo(a.x, b.y); ctx.lineTo(a.x, b.y - L);
    ctx.stroke();
  }
  onEv() {}
  destroy() {
    for (const f of this.off) f(); this.stage.zoomTarget = 1;
    this.stage.setNight(1);
    if (this.lowLight) { setLowLight(false); setTorch(false); }
    hud.lamp(false);
  }
}

export class VersusMode extends OnlineBase {
  constructor(stage, vision) {
    super(stage, vision);
    const p = me();
    this.gun = new Gun(p?.weapon ?? settings.weapon, {
      onFire: (w) => this.fire(w),
      onReload: (s) => { if (s === 'start') sfx.play('reload'); },
      onEmpty: () => sfx.play('empty'),
    });
    this.zoomed = false; this.lock = null; this.wasAlive = true; this.lowT = 0; this.lastHp = null;
    stage.lookDrag = false;
    hud.reset({ gadgets: net.room.settings.gadgets, zoom: this.gun.w.zoom > 1, timer: true });
  }

  setZoom(on) { this.zoomed = on && this.gun.w.zoom > 1; this.stage.zoomTarget = this.zoomed ? this.gun.w.zoom : 1; }
  toggleZoom() { this.setZoom(!this.zoomed); }
  useGadget(id) { send({ t: 'gadget', g: id }); }

  aim() {
    const st = this.stage, w = this.gun.w;
    const v = st.toVideo(st.reticle.x, st.reticle.y);
    return pickTarget(this.persons, v.x, v.y, w.spread * Math.max(st.video.videoWidth || 1280, st.video.videoHeight || 720));
  }

  fire(w) {
    const st = this.stage;
    sfx.play(`shot_${w.id}`); vibrate(8);
    const p = me();
    st.tracer(p && serverNow() < p.overUntil ? '#ff9d3f' : career.trail.color, w.tracer ?? 1);
    const target = this.aim();
    let hit = null;
    if (target) {
      hit = { zone: target.zone, size: +target.person.size.toFixed(3), ...this.hitInfo(target.person) };
      st.spark(st.reticle.x, st.reticle.y, '#fff', 4, 0.6);
    }
    send({ t: 'shot', hit });
  }

  onEv(ev) {
    const room = net.room, st = this.stage; if (!room) return;
    feedEvent(ev, room);
    if (ev.e === 'hit') {
      if (ev.by === net.id) {
        st.markHit(ev.killed ? 'kill' : ev.zone === 'head' ? 'head' : 'hit');
        st.floater(st.reticle.x, st.reticle.y - 30, String(ev.dmg), ev.zone === 'head' ? '#ffd23f' : '#fff', ev.zone === 'head');
        sfx.play(ev.killed ? 'kill' : ev.zone === 'head' ? 'headshot' : 'hit');
        if (ev.killed) { hud.banner(t('hud.youKilled', { name: nameOf(room, ev.target) }), '', 1500); wrist.pulse('kill'); }
        vibrate(ev.killed ? [20, 40, 60] : 15);
      }
      if (ev.target === net.id) {
        st.takeHit(Math.min(0.9, 0.3 + ev.dmg / 40));
        sfx.play(ev.killed ? 'death' : 'hurt'); vibrate(ev.killed ? 250 : [30, 30, 30]); wrist.pulse(ev.killed ? 'down' : 'hit');
        if (ev.killed) { this.killer = nameOf(room, ev.by); this.setZoom(false); }
      }
    } else if (ev.e === 'blocked') { hud.toast(t('hud.shielded'), 900); sfx.play('shield'); }
    else if (ev.e === 'miss' && ev.why === 'unknown') hud.toast(t('lobby.scanHelp'), 2600);
    else if (ev.e === 'gadget' && ev.id === net.id) sfx.play(ev.g);
    else if (ev.e === 'respawn' && ev.id === net.id) sfx.play('respawn');
  }

  update(dt, now) {
    const room = net.room, p = me(); if (!room || !p) return;
    const sNow = serverNow();
    const counting = this.countdown(room);
    this.track(now);
    const st = this.stage;
    this.gun.enabled = p.alive && !counting && room.phase === 'playing';
    if (!this.gun.enabled) this.gun.trigger(false);
    this.gun.update(now);
    if (orient.source === 'sensor' && pitchOf(orient.fwd) < -1.05) { this.lowT += dt; if (this.lowT > 0.25) this.gun.reload(now); } else this.lowT = 0;
    this.lock = p.alive ? this.aim() : null;

    hud.hp(p.hp, room.settings.hp);
    hud.ammo(this.gun.ammo, this.gun.w.mag, this.gun.reloading);
    hud.timer(room.endsAt - Math.max(sNow, room.startAt));
    hud.score(`${p.kills} ⚡`);
    // au poignet : la vie, le temps et les éliminations (pas de points sur le radar : le téléphone ne sait pas où sont les vrais joueurs)
    wrist.feed(() => wrist.packet({
      mode: 'versus', hp: p.hp, hpMax: room.settings.hp, score: `${p.kills}`,
      left: counting ? -1 : Math.max(0, (room.endsAt - Math.max(sNow, room.startAt)) / 1000), alive: p.alive,
    }), now);
    hud.sub(room.settings.lives > 0 ? `${t('hud.lives')} ${p.lives}` : '');
    hud.gadgets(p.gadgetAt ?? {}, sNow);
    hud.shielded(p.alive && sNow < p.shieldUntil);
    if (!p.alive) {
      const title = this.killer ? t('hud.eliminated', { name: this.killer }) : t('hud.eliminatedSelf');
      const sub = p.respawnAt ? t('hud.respawnIn', { n: Math.max(0, Math.ceil((p.respawnAt - sNow) / 1000)) }) : t('hud.spectating');
      hud.dead(title, sub);
    } else if (!this.wasAlive) { hud.dead(null); this.gun.ammo = this.gun.w.mag; this.gun.reloadEnd = 0; this.killer = null; }
    this.wasAlive = p.alive;
    if (now - (this._sb ?? 0) > 500) { this._sb = now; hud.scoreboard(room, net.id); }
  }

  draw(ctx, st) {
    const lockP = this.lock?.person;
    // avec le rendu 3D, les joueurs portent un hologramme ; le cadre ne reste que sur la cible verrouillée
    for (const p of this.persons) if (p === lockP || !st.gfx?.ok) this.bracket(ctx, st, p, p === lockP ? '#6dff9a' : 'rgba(255,255,255,.75)', p === lockP);
    const now = performance.now(), w = this.gun.w;
    st.drawReticle(ctx, { lock: !!this.lock, spread: w.spread * st.longSide, reload: this.gun.reloadProgress(now), disabled: !this.gun.enabled });
  }
}

// Balise : téléphone posé (idéalement un pliable ouvert à 90°). Il garde la zone
// devant sa caméra, tire tout seul sur les adversaires et affiche le score.
export class SentinelMode extends OnlineBase {
  constructor(stage, vision) {
    super(stage, vision);
    this.warnAt = 0; this.nextShot = 0; this.alert = 0;
    stage.lookDrag = false;
    hud.reset({ gadgets: false, zoom: false, timer: true });
    hud.sub(t('hud.sentinel'));
  }
  setZoom() {} toggleZoom() {} useGadget() {}
  holoColor() { return 0xff5a4a; }

  onEv(ev) {
    const room = net.room; if (!room) return;
    feedEvent(ev, room);
    if (ev.e === 'hit' && ev.by === net.id) {
      hud.toast(t('hud.sentinelHit', { name: nameOf(room, ev.target) }), 1500);
      sfx.play('hit'); this.stage.whiteFlash(0.25);
    }
  }

  update(dt, now) {
    const room = net.room; if (!room) return;
    const counting = this.countdown(room);
    this.track(now);
    hud.timer(room.endsAt - Math.max(serverNow(), room.startAt));
    if (now - (this._sb ?? 0) > 500) { this._sb = now; hud.scoreboard(room, net.id); }
    this.alert *= Math.exp(-dt * 3);
    if (counting || room.phase !== 'playing') return;
    // zone gardée : les 80 % centraux de l'image
    const vw = this.stage.video.videoWidth || 1280;
    const inZone = this.persons.filter((p) => { const cx = (p.torso.x0 + p.torso.x1) / 2; return cx > vw * 0.1 && cx < vw * 0.9; });
    if (!inZone.length) { this.warnAt = 0; return; }
    if (!this.warnAt) { this.warnAt = now; sfx.play('alarm'); }
    this.alert = 1;
    if (now - this.warnAt >= SENTINEL.warn && now >= this.nextShot) {
      this.nextShot = now + SENTINEL.rate;
      const target = inZone.sort((a, b) => b.size - a.size)[0];
      send({ t: 'shot', hit: { zone: 'body', size: +target.size.toFixed(3), ...this.hitInfo(target) } });
      const c = this.stage.toScreen((target.torso.x0 + target.torso.x1) / 2, (target.torso.y0 + target.torso.y1) / 2);
      this.stage.spark(c.x, c.y, '#ff5a4a', 12);
      sfx.play('enemy_shot');
    }
  }

  draw(ctx, st) {
    for (const p of this.persons) this.bracket(ctx, st, p, '#ff5a4a', true);
    // bandes de zone gardée
    ctx.strokeStyle = `rgba(255,90,74,${0.35 + this.alert * 0.5})`; ctx.lineWidth = 3; ctx.setLineDash([10, 8]);
    const a = st.toScreen((st.video.videoWidth || 1280) * 0.1, 0), b = st.toScreen((st.video.videoWidth || 1280) * 0.9, 0);
    ctx.beginPath(); ctx.moveTo(a.x, 0); ctx.lineTo(a.x, st.h); ctx.moveTo(b.x, 0); ctx.lineTo(b.x, st.h); ctx.stroke();
    ctx.setLineDash([]);
  }
}

// Passerelle entre le mode Invasion local et la partie coop sur le serveur.
export function coopAdapter() {
  const holder = { lastCount: null, started: false };
  return {
    // true pendant le compte à rebours (les vagues ne démarrent qu'ensuite)
    counting: () => !net.room || runCountdown(holder, net.room) || net.room.phase !== 'playing',
    state: () => (net.room?.phase === 'playing' ? net.room.coop : null),
    share: () => {
      const n = net.room?.players.filter((p) => p.role === 'player' && p.connected).length || 1;
      return 1 / Math.pow(n, 0.55);
    },
    teamScore: () => net.room?.coop?.score ?? 0,
    score: (kills, score) => send({ t: 'coop', a: 'score', kills, score }),
    clear: (wave) => send({ t: 'coop', a: 'clear', wave }),
    down: () => send({ t: 'coop', a: 'down' }),
    hp: (hp) => send({ t: 'coop', a: 'hp', hp: Math.ceil(hp) }),
    aliveOnServer: () => !!me()?.alive,
    respawnText: () => {
      const p = me(), c = net.room?.coop;
      if (p?.respawnAt) return t('hud.respawnIn', { n: Math.max(0, Math.ceil((p.respawnAt - serverNow()) / 1000)) });
      return c ? `${t('hud.lives')} ${c.lives}` : '';
    },
  };
}
