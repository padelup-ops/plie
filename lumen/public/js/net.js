// Client réseau : WebSocket avec reconnexion automatique et reprise de siège.
import { roomToken } from './settings.js';

const handlers = new Map();
let ws = null, retry = 0, retryTimer = null, pingTimer = null, wantOpen = false;
let pending = null; // message à envoyer dès l'ouverture (create / join)

export const net = {
  rank: 1, // rang de carrière, affiché à côté du nom dans le salon
  state: 'offline', // offline | connecting | online
  id: null,
  room: null,
  offset: 0, // horloge serveur - horloge locale (ms)
  rtt: 0,
  pass: null, // jeton d'achat du Pass Arène (voir pass.js), présenté au serveur à chaque entrée dans un salon
};

export const on = (evt, fn) => { if (!handlers.has(evt)) handlers.set(evt, new Set()); handlers.get(evt).add(fn); return () => handlers.get(evt).delete(fn); };
const emit = (evt, data) => { for (const fn of handlers.get(evt) ?? []) { try { fn(data); } catch (e) { console.error(e); } } };

export const serverNow = () => Date.now() + net.offset;
export const me = () => net.room?.players.find((p) => p.id === net.id) ?? null;
export const isHost = () => !!net.room && net.room.hostId === net.id;

function url() {
  const custom = new URLSearchParams(location.search).get('server') || window.LUMEN_SERVER;
  if (custom) return custom;
  return `${location.protocol === 'https:' ? 'wss' : 'ws'}://${location.host}/ws`;
}

function setState(s) { if (net.state !== s) { net.state = s; emit('state', s); } }

function open() {
  if (ws && (ws.readyState === WebSocket.OPEN || ws.readyState === WebSocket.CONNECTING)) return;
  setState('connecting');
  try { ws = new WebSocket(url()); } catch { return scheduleRetry(); }
  const sock = ws;
  sock.onopen = () => {
    if (sock !== ws) return;
    retry = 0;
    setState('online');
    clearInterval(pingTimer);
    pingTimer = setInterval(ping, 4000); ping();
    if (pending) { raw(pending); pending = null; }
    else if (net.room) raw({ t: 'join', code: net.room.code, token: roomToken(net.room.code), name: me()?.name, pass: net.pass }); // reprise
  };
  sock.onmessage = (e) => {
    let m; try { m = JSON.parse(e.data); } catch { return; }
    receive(m);
  };
  sock.onclose = () => {
    if (sock !== ws) return;
    clearInterval(pingTimer);
    setState(wantOpen ? 'connecting' : 'offline');
    if (wantOpen) scheduleRetry();
  };
  sock.onerror = () => {};
}

function scheduleRetry() {
  clearTimeout(retryTimer);
  const delay = Math.min(5000, 400 * 2 ** retry++);
  if (retry === 4) emit('unreachable');
  retryTimer = setTimeout(open, delay);
}

function raw(m) { if (ws?.readyState === WebSocket.OPEN) { ws.send(JSON.stringify(m)); return true; } return false; }
function ping() { raw({ t: 'ping', c: Date.now() }); }

function receive(m) {
  switch (m.t) {
    case 'pong': {
      const now = Date.now();
      net.rtt = now - m.c;
      const off = m.s - (m.c + net.rtt / 2);
      net.offset = net.offset === 0 ? off : net.offset * 0.7 + off * 0.3;
      break;
    }
    case 'welcome':
      net.id = m.id; net.room = m.room;
      roomToken(m.room.code, m.token);
      syncClock(m.room);
      emit('welcome', m.room); emit('room', m.room);
      break;
    case 'room':
      if (!net.room || m.room.code !== net.room.code) break;
      { const prev = net.room; net.room = m.room; syncClock(m.room); emit('room', m.room, prev); }
      break;
    case 'ev': emit('ev', m); break;
    case 'pass': emit('pass', m.ok); break;
    case 'err':
      if (['roomNotFound', 'roomFull', 'needPassHost', 'kicked', 'replaced'].includes(m.code)) {
        if (net.room && m.code !== 'roomFull' && m.code !== 'needPassHost') roomToken(net.room.code, null);
        net.room = null; net.id = null;
      }
      emit('err', m.code);
      break;
  }
}

// Premier calage d'horloge grossier à partir de l'instantané (affiné par les pings).
function syncClock(room) { if (net.offset === 0 && room.now) net.offset = room.now - Date.now(); }

export function send(m) { return raw(m); }
// Le Pass vient d'être acheté, restauré ou retiré : on le dit au serveur (utile si on est déjà dans un salon).
export function presentPass(token) { net.pass = token || null; raw({ t: 'pass', token: net.pass }); }

export function createRoom(name, weapon) {
  wantOpen = true; pending = { t: 'create', name, weapon, pass: net.pass, rank: net.rank };
  if (!raw(pending)) open(); else pending = null;
}

export function joinRoom(code, name, { role = 'player', weapon } = {}) {
  wantOpen = true;
  code = code.toUpperCase();
  pending = { t: 'join', code, name, role, weapon, token: roomToken(code), pass: net.pass, rank: net.rank };
  if (!raw(pending)) open(); else pending = null;
}

export function leaveRoom() {
  if (net.room) roomToken(net.room.code, null);
  raw({ t: 'leave' });
  net.room = null; net.id = null; pending = null;
  wantOpen = false;
  clearTimeout(retryTimer);
  try { ws?.close(); } catch { /* déjà fermé */ }
  ws = null;
  setState('offline');
}

// Retour au premier plan (iOS coupe les sockets en arrière-plan) : on rouvre tout de suite.
document.addEventListener('visibilitychange', () => {
  if (document.visibilityState === 'visible' && wantOpen && (!ws || ws.readyState > 1)) { retry = 0; clearTimeout(retryTimer); open(); }
});
addEventListener('online', () => { if (wantOpen) { retry = 0; clearTimeout(retryTimer); open(); } });
