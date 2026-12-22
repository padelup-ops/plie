// Affichage tête haute (éléments DOM par-dessus la scène) + panneau tactique.
import { t } from '../i18n.js';
import { settings } from '../settings.js';
import { GADGETS, TEAM_COLORS, PLAYER_COLORS } from '/shared/config.js';
import * as sfx from '../sfx.js';

const $ = (id) => document.getElementById(id);
const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
let toastTimer = 0, bannerTimer = 0;

export function vibrate(pattern) {
  if (!settings.haptics) return;
  // Dans l'application iOS : moteur haptique natif (léger pour un tir, fort pour un coup reçu, « erreur » pour une élimination).
  const cap = window.Capacitor;
  if (window.LUMEN_APP && cap?.nativePromise) {
    const ms = Array.isArray(pattern) ? pattern.reduce((a, b) => a + b, 0) : pattern;
    const call = ms >= 150 ? ['notification', { type: 'ERROR' }] : ['impact', { style: ms <= 10 ? 'LIGHT' : ms <= 40 ? 'MEDIUM' : 'HEAVY' }];
    cap.nativePromise('Haptics', call[0], call[1]).catch(() => { /* module absent : retour visuel et sonore */ });
    return;
  }
  // Dans Safari sur iPhone il n'y a pas d'API de vibration : le retour y est visuel et sonore.
  if (navigator.vibrate) { try { navigator.vibrate(pattern); } catch { /* ignore */ } }
}

export const hud = {
  lamp(show) { const b = $('btn-lamp'); b.hidden = !show; if (!show) b.classList.remove('on'); },
  reset({ gadgets = true, zoom = false, timer = true } = {}) {
    $('hud-feed').innerHTML = ''; $('tac-feed').innerHTML = '';
    $('hud-banner').hidden = true; $('hud-toast').hidden = true; $('hud-dead').hidden = true; $('hud-count').hidden = true;
    $('hud-gadgets').hidden = !gadgets;
    $('btn-zoom').hidden = !zoom;
    $('hud-timer').hidden = !timer;
    $('hud-sub').textContent = ''; $('hud-sub').hidden = true;
    $('hud-score').textContent = '0';
    $('hud-shield').hidden = true;
    document.body.dataset.hand = settings.hand;
    this.hp(100, 100); this.gadgets({}, 0);
  },
  hp(v, max) {
    const pct = Math.max(0, Math.min(100, (v / max) * 100));
    $('hud-hp-fill').style.width = `${pct}%`;
    $('hud-hp-fill').dataset.level = pct > 50 ? 'ok' : pct > 25 ? 'mid' : 'low';
    $('hud-hp-num').textContent = Math.max(0, Math.ceil(v));
  },
  ammo(n, mag, reloading) {
    $('hud-ammo').textContent = reloading ? '···' : n;
    $('hud-mag').textContent = `/${mag}`;
    $('btn-reload').classList.toggle('low', !reloading && n <= Math.ceil(mag * 0.25));
    $('btn-reload').classList.toggle('reloading', !!reloading);
  },
  timer(ms, urgentAt = 30) {
    const s = Math.max(0, Math.ceil(ms / 1000));
    $('hud-timer').textContent = `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
    $('hud-timer').classList.toggle('urgent', s <= urgentAt);
  },
  timerText(text) { $('hud-timer').textContent = text; $('hud-timer').classList.remove('urgent'); },
  sub(text) { const el = $('hud-sub'); el.textContent = text; el.hidden = !text; el.classList.remove('combo'); },
  // Solo : multiplicateur, éliminations enchaînées et temps restant avant que la série retombe.
  combo(mult, chain, frac) {
    const el = $('hud-sub'), on = mult > 1;
    el.hidden = !on; el.classList.toggle('combo', on);
    if (on) { el.textContent = `×${mult} · ${chain}`; el.style.setProperty('--t', frac.toFixed(2)); }
  },
  score(text) { $('hud-score').textContent = text; },
  shielded(on) { $('hud-shield').hidden = !on; },
  toast(text, ms = 2200) {
    const el = $('hud-toast'); el.textContent = text; el.hidden = false;
    clearTimeout(toastTimer); toastTimer = setTimeout(() => { el.hidden = true; }, ms);
  },
  banner(title, sub = '', ms = 1800) {
    const el = $('hud-banner'); el.querySelector('b').textContent = title; el.querySelector('span').textContent = sub;
    el.hidden = false; el.classList.remove('pop'); void el.offsetWidth; el.classList.add('pop');
    clearTimeout(bannerTimer); bannerTimer = setTimeout(() => { el.hidden = true; }, ms);
  },
  feed(html) {
    for (const id of ['hud-feed', 'tac-feed']) {
      const box = $(id), row = document.createElement('div');
      row.innerHTML = html; box.prepend(row);
      while (box.children.length > (id === 'hud-feed' ? 4 : 12)) box.lastChild.remove();
      if (id === 'hud-feed') setTimeout(() => row.classList.add('gone'), 4200);
    }
  },
  count(text) { const el = $('hud-count'); el.hidden = text == null; if (text != null) { el.textContent = text; el.classList.remove('pop'); void el.offsetWidth; el.classList.add('pop'); } },
  dead(title, sub) { $('hud-dead').hidden = title == null; if (title != null) { $('hud-dead-title').textContent = title; $('hud-dead-sub').textContent = sub ?? ''; } },
  deadSub(sub) { $('hud-dead-sub').textContent = sub; },
  // readyAt : { shield: instantOùPrêt, ... } ; now dans la même horloge
  gadgets(readyAt, now) {
    for (const g of Object.values(GADGETS)) {
      const b = $(`gadget-${g.id}`); if (!b) continue;
      const left = Math.max(0, (readyAt[g.id] ?? 0) - now);
      b.disabled = left > 0;
      b.style.setProperty('--cd', (left / g.cooldown).toFixed(3));
      b.querySelector('i').textContent = left > 0 ? Math.ceil(left / 1000) : '';
    }
  },
  // Classement en direct (panneau tactique + écran de pause).
  scoreboard(room, myId) {
    const rows = scoreRows(room);
    const html = rows.map((r) => r.header
      ? `<li class="sb-team" style="--c:${r.color}"><b>${esc(r.name)}</b><span>${r.kills}</span></li>`
      : `<li class="${r.id === myId ? 'me' : ''} ${r.alive ? '' : 'out'}" style="--c:${r.color}"><i></i><b>${esc(r.name)}</b><span>${r.kills}/${r.deaths}</span><em>${r.score}</em></li>`).join('');
    for (const id of ['tac-board', 'pause-board']) { const el = $(id); if (el) el.innerHTML = html; }
  },
};

export function playerColor(room, p) {
  return room.settings.mode === 'teams' && p.team ? TEAM_COLORS[p.team] : PLAYER_COLORS[p.color % PLAYER_COLORS.length];
}

export function scoreRows(room) {
  const ps = room.players.filter((p) => p.role === 'player');
  const rank = (a, b) => b.score - a.score || b.kills - a.kills || a.deaths - b.deaths;
  const row = (p) => ({ id: p.id, name: p.name, kills: p.kills, deaths: p.deaths, score: p.score, alive: p.alive || !!p.respawnAt, color: playerColor(room, p), connected: p.connected, shots: p.shots, hits: p.hits, dmg: p.dmg });
  if (room.settings.mode !== 'teams') return ps.sort(rank).map(row);
  const out = [];
  for (const team of ['A', 'B']) {
    const list = ps.filter((p) => p.team === team).sort(rank);
    out.push({ header: true, team, name: t(team === 'A' ? 'lobby.teamA' : 'lobby.teamB'), color: TEAM_COLORS[team], kills: list.reduce((s, p) => s + p.kills, 0) });
    out.push(...list.map(row));
  }
  return out;
}

export { esc, sfx };
