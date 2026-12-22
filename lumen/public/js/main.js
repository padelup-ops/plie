// Chef d'orchestre : écrans, salon, lancement des parties, réglages.
import { settings, save, onSettings, resetSettings, ecoMode, roomToken } from './settings.js';
import { initLang, setLang, t, applyDom, LANGS, LANG_NAMES } from './i18n.js';
import { initLayout, onLayout, isDual, isTabletop } from './layout.js';
import { startOrient, recenter, orient, dragView } from './orient.js';
import { camera, startCamera, resumeCamera, stopCamera, setTorch } from './camera.js';
import { ar, arSupported, arWanted, startAR, stopAR, resetAR } from './ar.js';
import { pass, initPass, buyPass, restorePass, onPass } from './pass.js';
import { createVision, signature } from './vision.js';
import { net, on, me, isHost, send, createRoom, joinRoom, leaveRoom, serverNow } from './net.js';
import * as sfx from './sfx.js';
import * as music from './music.js';
import { Stage } from './game/stage.js';
import { SoloMode } from './game/solo.js';
import { VersusMode, SentinelMode, coopAdapter, feedEvent } from './game/versus.js';
import { hud, scoreRows, playerColor, esc } from './game/hud.js';
import { WEAPONS, SETTING_CHOICES, LIMITS, PASS, weaponUnlocked } from '/shared/config.js';
import { career, rankLabel, TRAILS, RANK_XP } from './career.js';
import qrcode from '/vendor/qrcode.mjs';
import { bootReady } from './boot.js';
import { watch as wrist, initWatch, idle as wristIdle } from './watch.js';

const $ = (id) => document.getElementById(id);
const params = new URLSearchParams(location.search);
const MOCK = params.has('mock');

let stage = null, mode = null, gameKind = null, activeRound = -1, paused = false;
let visionPromise = null, wakeLock = null, toastTimer = 0, pendingAction = null, pendingZone = null, lastSolo = null;
const RUSH_SECONDS = 90; // durée d'une partie contre la montre
let soloTimed = 0;       // durée de la partie solo en cours ou de la dernière (0 = Invasion)

// ---------------------------------------------------------------- utilitaires
const SCREENS = ['home', 'lobby', 'game', 'results'];
let current = 'home';
function show(name) {
  current = name;
  if (name === 'home') { renderResume(); renderHomeWeapons(); renderCareer(); }
  for (const s of SCREENS) $(`screen-${s}`).hidden = s !== name;
  if (name !== 'game') { document.body.dataset.role = ''; releaseWake(); wristIdle(); }
  // le présentoir 3D ne tourne que lorsqu'on le voit
  if (name === 'home' && $('onboarding').hidden) { showcase?.resize(); showcase?.start(); } else showcase?.stop();
  syncAudio();
}
// Sons et musique suivent les réglages et l'écran. Dans un salon, la musique se cale sur l'horloge du serveur :
// tous les téléphones de la pièce jouent la même mesure.
function syncAudio() {
  sfx.setEnabled(settings.sound);
  music.setLight(ecoMode());
  music.setClock(net.room ? serverNow : null);
  music.setEnabled(settings.music);
  music.setScene(current === 'game' ? 'game' : 'menu');
}
function toast(text, ms = 2600) {
  if (current === 'game') return hud.toast(text, ms); // en jeu : dans la vue caméra, pas par-dessus les commandes
  const el = $('app-toast'); el.textContent = text; el.hidden = false;
  clearTimeout(toastTimer); toastTimer = setTimeout(() => { el.hidden = true; }, ms);
}
function loading(text) { $('loading').hidden = text == null; if (text != null) $('loading-text').textContent = text; }
function openSheet(id) { $(id).hidden = false; }
function closeSheet(id) { $(id).hidden = true; }
async function keepAwake() { try { wakeLock = await navigator.wakeLock?.request('screen'); } catch { /* non pris en charge */ } }
function releaseWake() { try { wakeLock?.release(); } catch { /* ignore */ } wakeLock = null; }
function seg(id, value, onPick) {
  const box = $(id);
  for (const b of box.querySelectorAll('button')) b.classList.toggle('on', b.dataset.v === String(value));
  if (onPick && !box._bound) {
    box._bound = true;
    box.addEventListener('click', (e) => { const b = e.target.closest('button'); if (b && !b.disabled) { sfx.play('ui'); onPick(b.dataset.v); } });
  }
}
const playerName = () => (settings.name || '').trim() || `${t('common.you')}${Math.floor(Math.random() * 90 + 10)}`;

// Geste utilisateur : débloque le son et demande les capteurs de mouvement (iOS).
async function primeGesture() {
  sfx.unlock(); syncAudio();
  const src = await startOrient();
  return src;
}

function ensureVision() {
  if (!visionPromise) {
    const mock = MOCK || !camera.ok;
    if (mock && !MOCK) window.__mockPersons = [];
    visionPromise = createVision({ eco: ecoMode(), mock }).catch((e) => {
      console.error(e); toast(t('error.vision'), 4000);
      window.__mockPersons = [];
      return createVision({ mock: true });
    });
  }
  return visionPromise;
}

ar.onFail = () => { if (gameKind) prepareCamera(); };
// walk : la partie peut utiliser le suivi de la marche (ennemis virtuels, pas de joueurs à détecter).
async function prepareCamera({ walk = false } = {}) {
  if (walk && await arWanted()) {
    // ARKit a besoin de la caméra pour lui seul : on libère celle de la page avant de le lancer
    stopCamera($('cam'));
    if (await startAR($('stage'))) { $('cam').hidden = true; return { ok: true, ar: true }; }
  } else await stopAR();
  const cam = await startCamera($('cam'), { eco: ecoMode() });
  $('cam').hidden = !cam.ok;
  if (!cam.ok) toast(t(cam.error === 'denied' ? 'perm.cameraDenied' : 'perm.noCamera'), 4200);
  return cam;
}

// Première fois : rappel de sécurité + autorisations, puis l'action demandée.
function withSafety(action) {
  if (settings.safetySeen) return action();
  pendingAction = action;
  openSheet('sheet-safety');
}

// Solo : avant la toute première partie, on demande où le joueur joue. « Devant moi » (assis, peu de place) garde
// les ennemis face à lui ; « tout autour » les fait venir de partout. Modifiable ensuite dans Réglages.
function withZone(action) {
  if (settings.zone) return action();
  pendingZone = action;
  for (const b of document.querySelectorAll('.zone-pick')) b.classList.toggle('on', b.dataset.zone === 'front');
  openSheet('sheet-zone');
}

// ---------------------------------------------------------------- accueil
function initHome() {
  const name = $('in-name');
  name.value = settings.name;
  name.addEventListener('input', () => save({ name: name.value.slice(0, LIMITS.nameMax) }));
  $('btn-solo').addEventListener('click', () => withSafety(() => withZone(() => startSolo())));
  $('btn-rush').addEventListener('click', () => withSafety(() => withZone(() => startSolo(RUSH_SECONDS))));
  for (const b of document.querySelectorAll('.zone-pick')) b.addEventListener('click', () => {
    sfx.play('ui'); save({ zone: b.dataset.zone }); closeSheet('sheet-zone');
    const a = pendingZone; pendingZone = null; a?.();
  });
  $('home-weapons').addEventListener('click', (e) => {
    const b = e.target.closest('[data-w]'); if (!b) return;
    sfx.unlock(); pickWeapon(b.dataset.w); sfx.play('ui');
  });
  $('wp-lock').addEventListener('click', () => (WEAPONS[shownWeapon()].tier === 'rank' ? openCareer() : openPass()));
  $('career-strip').addEventListener('click', () => openCareer());
  $('contract').addEventListener('click', () => openCareer());
  $('wp-prev').addEventListener('click', () => cycleWeapon(-1));
  $('wp-next').addEventListener('click', () => cycleWeapon(1));
  // le blaster du présentoir se fait pivoter au doigt
  let dragX = null;
  const sc = $('showcase');
  sc.addEventListener('pointerdown', (e) => { dragX = e.clientX; sc.setPointerCapture?.(e.pointerId); });
  sc.addEventListener('pointermove', (e) => { if (dragX == null) return; showcase?.nudge(e.clientX - dragX); dragX = e.clientX; });
  for (const ev of ['pointerup', 'pointercancel']) sc.addEventListener(ev, () => { dragX = null; });
  addEventListener('resize', () => showcase?.resize());
  renderHomeWeapons();
  $('btn-create').addEventListener('click', () => withSafety(async () => {
    $('home-error').hidden = true;
    loading(t('lobby.connecting'));
    primeGesture();
    createRoom(playerName(), ownWeapon());
  }));
  $('join-form').addEventListener('submit', (e) => {
    e.preventDefault();
    const code = $('in-code').value.trim().toUpperCase();
    if (code.length !== 4) { $('in-code').focus(); return; }
    withSafety(async () => {
      $('home-error').hidden = true;
      loading(t('lobby.connecting'));
      primeGesture();
      joinRoom(code, playerName(), { role: $('in-sentinel').checked ? 'sentinel' : 'player', weapon: ownWeapon() });
    });
  });
  $('btn-resume-room').addEventListener('click', () => {
    const last = lastRoom(); if (!last) return;
    loading(t('lobby.connecting')); primeGesture();
    joinRoom(last.code, playerName(), { weapon: ownWeapon() });
  });
  $('btn-howto').addEventListener('click', () => openSheet('sheet-howto'));
  initOnboarding();
  $('btn-settings').addEventListener('click', () => openSettings());
  $('btn-safety-go').addEventListener('click', () => {
    save({ safetySeen: true }); closeSheet('sheet-safety');
    const a = pendingAction; pendingAction = null; a?.();
  });
  const join = params.get('join');
  if (join) $('in-code').value = join.toUpperCase().slice(0, 4);
  const standalone = navigator.standalone || matchMedia('(display-mode: standalone)').matches;
  $('install-tip').hidden = standalone || window.LUMEN_APP || !/iPhone|iPad|iPod/.test(navigator.userAgent);
  renderDuoCard(); placeControls();
  onLayout(() => { renderDuoCard(); placeControls(); showcase?.resize(); });
}

// ---------------------------------------------------------------- introduction
// Première ouverture : 4 écrans (principe, visée, sécurité, autorisations).
let onbStep = 0;
const ONB_LAST = 3;
function renderOnb() {
  for (const el of document.querySelectorAll('.onb-step')) el.hidden = Number(el.dataset.step) !== onbStep;
  [...$('onb-ticks').children].forEach((el, i) => el.classList.toggle('on', i <= onbStep));
  $('onb-back').hidden = onbStep === 0;
  $('onb-skip').hidden = onbStep === ONB_LAST;
  $('onb-next').textContent = t(onbStep === ONB_LAST ? 'onb.allow' : 'onb.next');
  // « Caméra : pour voir… » -> « Pour voir… » (le nom est déjà en titre)
  for (const el of document.querySelectorAll('#onboarding [data-perm]')) {
    const txt = t(el.dataset.perm).replace(/^[^:：]{1,24}[:：]\s*/, '');
    el.textContent = txt.charAt(0).toUpperCase() + txt.slice(1);
  }
}
function openOnboarding() {
  onbStep = 0;
  $('onb-name').value = settings.name;
  for (const id of ['onb-cam', 'onb-motion']) { $(id).className = ''; $(id).querySelector('em').textContent = ''; }
  import('./game/gfx3d.js').then((m) => { $('onb-weapon').src = m.renderWeaponThumbs([settings.weapon], 1100, 640)[settings.weapon] ?? ''; }).catch(() => {});
  renderOnb();
  $('onboarding').hidden = false;
  showcase?.stop();
}
function closeOnboarding(done) {
  $('onboarding').hidden = true;
  // « Passer » ne valide pas le rappel de sécurité : il s'affichera avant la première partie
  save(done ? { onboarded: true, safetySeen: true } : { onboarded: true });
  $('in-name').value = settings.name;
  if (current === 'home') { showcase?.resize(); showcase?.start(); }
}
async function probeCamera() {
  try {
    const s = await navigator.mediaDevices.getUserMedia({ video: { facingMode: 'environment' }, audio: false });
    for (const tr of s.getTracks()) tr.stop();
    return true;
  } catch { return false; }
}
async function finishOnboarding() {
  const btn = $('onb-next'); btn.disabled = true;
  const name = $('onb-name').value.trim().slice(0, LIMITS.nameMax); if (name) save({ name });
  const mark = (id, ok, text) => { const li = $(id); li.className = ok ? 'ok' : 'no'; li.querySelector('em').textContent = text; };
  // les deux demandes partent dans le même geste (iOS l'exige pour les capteurs)
  const motion = primeGesture().then((src) => src === 'sensor', () => false);
  const cam = MOCK ? Promise.resolve(true) : probeCamera();
  const m = await motion; mark('onb-motion', m, m ? t('onb.granted') : t('settings.aim.touch'));
  const c = await cam; mark('onb-cam', c, t(c ? 'onb.granted' : 'onb.denied'));
  await new Promise((r) => setTimeout(r, 700));
  btn.disabled = false;
  closeOnboarding(true);
  if (!c) toast(t('perm.cameraDenied'), 5000);
}
function initOnboarding() {
  $('onb-next').addEventListener('click', () => {
    sfx.unlock(); sfx.play('ui');
    if (onbStep === ONB_LAST) return finishOnboarding();
    onbStep++; renderOnb();
  });
  $('onb-back').addEventListener('click', () => { if (onbStep > 0) { onbStep--; renderOnb(); } });
  $('onb-skip').addEventListener('click', () => closeOnboarding(false));
  $('st-intro').addEventListener('click', () => { closeSheet('sheet-settings'); openOnboarding(); });
}

// Dernière partie rejointe (moins de 15 min) : permet de reprendre son siège
// après une fermeture de l'onglet, un plantage ou un rechargement.
function lastRoom(value) {
  try {
    if (value === null) { localStorage.removeItem('lumen.lastRoom'); return null; }
    if (value) { localStorage.setItem('lumen.lastRoom', JSON.stringify({ code: value, ts: Date.now() })); return null; }
    const v = JSON.parse(localStorage.getItem('lumen.lastRoom') || 'null');
    return v && Date.now() - v.ts < 15 * 60_000 && roomToken(v.code) ? v : null;
  } catch { return null; }
}
function renderResume() {
  const last = net.room ? null : lastRoom();
  $('btn-resume-room').hidden = !last;
  if (last) $('btn-resume-room').textContent = t('home.resume', { code: last.code });
}

// Écran déplié : les commandes (tir, munitions, gadgets) passent dans le panneau
// tactique, sous les pouces, et la vue caméra reste entièrement dégagée.
function placeControls() {
  const ctl = $('hud-bottom'), want = isDual() ? $('tac-controls') : $('hud');
  if (ctl.parentElement !== want) want.append(ctl);
}

function renderDuoCard() {
  const dual = isDual();
  $('duo-card').hidden = !dual;
  if (dual) $('duo-card-text').textContent = `${t('duo.hint')} ${t('duo.baseHelp')}`;
  $('sentinel-posture').hidden = !isTabletop();
}

function homeError(text) { loading(null); show('home'); const el = $('home-error'); el.textContent = text; el.hidden = false; }

// ---------------------------------------------------------------- salon
function initLobby() {
  $('btn-leave').addEventListener('click', () => { quitRoom(); show('home'); });
  $('btn-copy').addEventListener('click', async () => {
    try { await navigator.clipboard.writeText(inviteUrl()); toast(t('common.copied'), 1200); } catch { toast(inviteUrl(), 4000); }
  });
  $('btn-share').addEventListener('click', async () => {
    const data = { title: 'Lumen Clash', text: `${t('lobby.code')} : ${net.room.code}`, url: inviteUrl() };
    try { if (navigator.share) await navigator.share(data); else { await navigator.clipboard.writeText(data.url); toast(t('common.copied'), 1200); } } catch { /* annulé */ }
  });
  $('btn-ready').addEventListener('click', () => { primeGesture(); send({ t: 'me', ready: !me()?.ready }); sfx.play('ui'); });
  $('btn-start').addEventListener('click', () => { primeGesture(); send({ t: 'start' }); });
  $('btn-team').addEventListener('click', () => send({ t: 'me', team: me()?.team === 'A' ? 'B' : 'A' }));
  $('btn-shuffle').addEventListener('click', () => send({ t: 'shuffle' }));
  $('btn-scan').addEventListener('click', () => openScan());
  $('lobby-players').addEventListener('click', (e) => { const b = e.target.closest('[data-kick]'); if (b) send({ t: 'kick', target: b.dataset.kick }); });

  // règles : listes déroulantes
  const fmt = {
    hp: (v) => String(v), lives: (v) => (v === 0 ? t('lobby.lives.inf') : String(v)),
    duration: (v) => t('lobby.minutes', { n: v }), respawn: (v) => t('lobby.seconds', { n: v }), dmgMul: (v) => `×${v}`,
  };
  for (const k of Object.keys(fmt)) {
    const sel = $(`set-${k}`);
    sel._fmt = fmt[k]; sel._choices = SETTING_CHOICES[k];
    sel.addEventListener('change', () => send({ t: 'set', settings: { [k]: Number(sel.value) } }));
  }
  for (const k of ['friendlyFire', 'gadgets']) $(`set-${k}`).addEventListener('change', (e) => send({ t: 'set', settings: { [k]: e.target.checked } }));
  $('weapon-list').addEventListener('click', (e) => {
    const b = e.target.closest('[data-w]'); if (!b) return;
    const id = b.dataset.w;
    if (!hasWeapon(id, net.room)) { sfx.play('empty'); return WEAPONS[id].tier === 'rank' ? openCareer() : openPass(); }
    if (hasWeapon(id)) save({ weapon: id }); // ne retient que ce qui est à soi (pas le prêt de l'hôte)
    send({ t: 'me', weapon: id }); sfx.play('ui'); renderWeapons();
  });
  $('btn-lobby-pass').addEventListener('click', () => openPass());
}

// Départ volontaire : on libère le siège et on oublie la partie.
function quitRoom() { lastRoom(null); leaveRoom(); }

// Dans l'application iOS, la page est embarquée : le lien d'invitation pointe vers le serveur.
const inviteUrl = () => `${window.LUMEN_ORIGIN || location.origin}/?join=${net.room?.code ?? ''}`;

function renderWeapons() { $('weapon-list').innerHTML = weaponCards(me()?.weapon ?? settings.weapon, net.room); }

let qrFor = '';
function renderQr() {
  const url = inviteUrl();
  if (qrFor === url) return; qrFor = url;
  const qr = qrcode(0, 'M'); qr.addData(url); qr.make();
  const n = qr.getModuleCount(), cv = $('lobby-qr'), ctx = cv.getContext('2d');
  const cell = Math.floor(296 / n), size = cell * n;
  cv.width = cv.height = size;
  ctx.fillStyle = '#fff'; ctx.fillRect(0, 0, size, size); ctx.fillStyle = '#0b0d12';
  for (let r = 0; r < n; r++) for (let c = 0; c < n; c++) if (qr.isDark(r, c)) ctx.fillRect(c * cell, r * cell, cell, cell);
}

function renderLobby() {
  const room = net.room, my = me(); if (!room || !my) return;
  const host = isHost(), s = room.settings, sentinel = my.role === 'sentinel';
  $('lobby-code').textContent = room.code;
  renderQr();
  const players = room.players.filter((p) => p.role === 'player');
  $('lobby-count').textContent = t('lobby.players', { n: players.length, max: LIMITS.maxPlayers });
  // tenues trop proches : on le dit avant la partie, avec quoi faire
  const twins = room.twins ?? [], nameOf = (id) => room.players.find((p) => p.id === id)?.name ?? '?';
  $('lobby-twins').hidden = !twins.length;
  $('lobby-twins').textContent = twins.map(([a, b]) => t('lobby.twins', { a: nameOf(a), b: nameOf(b) })).join(' ');
  $('lobby-players').innerHTML = room.players.map((p) => {
    const tags = [];
    if (p.id === room.hostId) tags.push(`<span class="tag host">${esc(t('lobby.host'))}</span>`);
    if (p.role === 'sentinel') tags.push(`<span class="tag warn">${esc(t('lobby.sentinelTag'))}</span>`);
    else {
      if (s.mode === 'teams') tags.push(`<span class="tag">${esc(t(p.team === 'A' ? 'lobby.teamA' : 'lobby.teamB'))}</span>`);
      if (s.mode !== 'coop' && players.length > 2) tags.push(`<span class="tag ${p.scanned ? 'ok' : ''}">${p.scanned ? '✓' : '?'}</span>`);
      if (p.ready) tags.push(`<span class="tag ok">${esc(t('lobby.ready'))}</span>`);
    }
    if (p.rank > 1) tags.unshift(`<span class="tag rk">R${p.rank}</span>`);
    const kick = host && p.id !== my.id ? `<button class="x" data-kick="${p.id}" aria-label="${esc(t('lobby.kick'))}">✕</button>` : '';
    return `<li class="${p.connected ? '' : 'off'}" style="--c:${playerColor(room, p)}"><i></i><b>${esc(p.name)}${p.id === my.id ? ` (${esc(t('common.you'))})` : ''}</b>${tags.join('')}${kick}</li>`;
  }).join('');
  $('team-row').hidden = s.mode !== 'teams' || sentinel;
  $('btn-shuffle').hidden = !host;
  document.querySelector('.scan-box').hidden = s.mode === 'coop';

  seg('set-mode', s.mode, (v) => {
    if (!net.room?.pass && !PASS.freeModes.includes(v)) { sfx.play('empty'); return openPass(); }
    send({ t: 'set', settings: { mode: v } });
  });
  for (const b of $('set-mode').querySelectorAll('button')) { b.disabled = !host; b.classList.toggle('locked', !room.pass && !PASS.freeModes.includes(b.dataset.v)); }
  // Pass Arène : ce que cette partie permet, et qui peut l'ouvrir
  $('lobby-pass').classList.toggle('open', !!room.pass);
  $('lobby-pass-text').textContent = t(room.pass ? (host ? 'pass.roomOpen' : 'pass.roomGuest') : 'pass.roomFree');
  $('btn-lobby-pass').hidden = !!room.pass || !host;
  for (const k of ['hp', 'lives', 'duration', 'respawn', 'dmgMul']) {
    const sel = $(`set-${k}`);
    sel.innerHTML = sel._choices.map((v) => `<option value="${v}" ${v === s[k] ? 'selected' : ''}>${esc(sel._fmt(v))}</option>`).join('');
    sel.disabled = !host;
    sel.closest('label').hidden = s.mode === 'coop' && (k === 'lives' || k === 'duration' || k === 'dmgMul');
  }
  for (const k of ['friendlyFire', 'gadgets']) { const el = $(`set-${k}`); el.checked = s[k]; el.disabled = !host; }
  $('set-friendlyFire').closest('label').hidden = s.mode !== 'teams';
  $('rules-note').hidden = host;

  $('loadout-panel').hidden = sentinel;
  $('sentinel-panel').hidden = !sentinel;
  if (sentinel) seg('sentinel-team', my.team ?? '', (v) => send({ t: 'me', team: v || null }));
  else renderWeapons();

  $('btn-ready').hidden = sentinel;
  $('btn-ready').classList.toggle('is-on', my.ready);
  $('btn-ready').textContent = my.ready ? `✓ ${t('lobby.ready')}` : t('lobby.imReady');
  $('btn-start').hidden = !host;
  const enough = s.mode === 'coop' ? players.length >= 1 : players.filter((p) => p.connected).length >= 2;
  $('btn-start').disabled = !enough;
  $('lobby-hint').textContent = host ? (enough ? '' : t(room.pass ? 'lobby.needTwo' : 'lobby.needTwoFree')) : t('lobby.waitingHost');
}

function renderConn() {
  const el = $('lobby-conn');
  el.textContent = net.state === 'online' ? '' : t(net.room ? 'lobby.reconnecting' : 'lobby.connecting');
  el.classList.toggle('bad', net.state !== 'online');
}

// ---------------------------------------------------------------- scan de tenue
let scanTarget = null, scanRaf = 0, scanVision = null;
async function openScan() {
  const room = net.room; if (!room) return;
  openSheet('sheet-scan');
  scanTarget = null;
  $('btn-scan-capture').disabled = true;
  $('scan-msg').textContent = t('lobby.scanPick');
  const others = room.players.filter((p) => p.role === 'player');
  $('scan-players').innerHTML = others.map((p) => `<button data-id="${p.id}">${esc(p.name)}${p.scanned ? ' ✓' : ''}</button>`).join('');
  const video = $('scan-video');
  const cam = await startCamera(video, { eco: ecoMode() });
  if (!cam.ok && !MOCK) { $('scan-msg').textContent = t(cam.error === 'denied' ? 'perm.cameraDenied' : 'perm.noCamera'); return; }
  $('scan-msg').textContent = t('hud.loadingVision');
  scanVision = await ensureVision();
  if ($('sheet-scan').hidden) return;
  $('scan-msg').textContent = t('lobby.scanPick');
  const cv = $('scan-fx'), ctx = cv.getContext('2d');
  let last = 0, persons = [];
  const loop = (now) => {
    if ($('sheet-scan').hidden) return;
    scanRaf = requestAnimationFrame(loop);
    if (now - last < 160) return; last = now;
    persons = scanVision.detect(video);
    const r = cv.getBoundingClientRect(); cv.width = r.width; cv.height = r.height;
    const vw = video.videoWidth || 1280, vh = video.videoHeight || 720, sc = Math.max(r.width / vw, r.height / vh);
    const ox = (r.width - vw * sc) / 2, oy = (r.height - vh * sc) / 2;
    ctx.clearRect(0, 0, cv.width, cv.height); ctx.strokeStyle = '#6dff9a'; ctx.lineWidth = 3;
    for (const p of persons) ctx.strokeRect(p.torso.x0 * sc + ox, p.torso.y0 * sc + oy, (p.torso.x1 - p.torso.x0) * sc, (p.torso.y1 - p.torso.y0) * sc);
    cv._persons = persons;
  };
  scanRaf = requestAnimationFrame(loop);
}
function initScan() {
  $('scan-players').addEventListener('click', (e) => {
    const b = e.target.closest('button'); if (!b) return;
    scanTarget = b.dataset.id;
    for (const x of $('scan-players').children) x.classList.toggle('on', x === b);
    $('btn-scan-capture').disabled = false;
    $('scan-msg').textContent = t('lobby.scanAim', { name: b.textContent.replace(' ✓', '') });
  });
  $('btn-scan-capture').addEventListener('click', () => {
    const persons = $('scan-fx')._persons ?? [];
    const p = persons.slice().sort((a, b) => b.size - a.size)[0];
    const sig = p && (p.mockSig ?? signature($('scan-video'), p, scanVision?.gamma ?? 1));
    if (!sig) { $('scan-msg').textContent = t('lobby.scanFail'); sfx.play('empty'); return; }
    send({ t: 'sig', target: scanTarget, sig });
    const name = net.room?.players.find((x) => x.id === scanTarget)?.name ?? '';
    $('scan-msg').textContent = t('lobby.scanOk', { name }); sfx.play('medkit');
    for (const x of $('scan-players').children) if (x.dataset.id === scanTarget && !x.textContent.endsWith('✓')) x.textContent += ' ✓';
  });
}

// ---------------------------------------------------------------- parties
function ensureStage() { stage ??= new Stage($('stage')); return stage; }

// Vignettes 3D des blasters (accueil et salon), rendues une seule fois.
let thumbs = null;
async function loadThumbs() {
  try {
    const { renderWeaponThumbs } = await import('./game/gfx3d.js');
    thumbs = renderWeaponThumbs(Object.keys(WEAPONS));
    if (net.room && current === 'lobby') renderWeapons();
  } catch (e) { console.warn('[lumen] vignettes 3D indisponibles', e); }
  try {
    const { WeaponShowcase } = await import('./game/gfx3d.js');
    showcase = new WeaponShowcase($('showcase'));
    showcase.setWeapon(settings.weapon); showcase.resize();
    if (current === 'home' && $('onboarding').hidden) showcase.start();
  } catch (e) { console.warn('[lumen] présentoir 3D indisponible', e); showcase = null; $('showcase').hidden = true; }
  renderHomeWeapons();
}
// ── Accès aux blasters : gratuit, gagné au rang, ou Pass Arène (le sien, ou celui de l'hôte de la partie).
const hasWeapon = (id, room = null) => weaponUnlocked(id, { pass: pass.owned || !!room?.pass, rank: career.rank.rank });
// Le blaster retenu dans les réglages, s'il est toujours à soi (Pass remboursé, données effacées…).
function ownWeapon() { if (!hasWeapon(settings.weapon)) save({ weapon: 'pulse' }); return settings.weapon; }
const lockTag = (id) => (WEAPONS[id].tier === 'rank' ? t('pass.rankTag', { rank: WEAPONS[id].rank }) : t('pass.lockTag'));

function weaponCards(mine, room) {
  return Object.values(WEAPONS).map((w) => {
    const locked = !hasWeapon(w.id, room);
    return `
    <button class="weapon ${w.id === mine ? 'on' : ''} ${locked ? 'locked' : ''}" data-w="${w.id}">
      ${thumbs?.[w.id] ? `<img src="${thumbs[w.id]}" alt="">` : ''}
      <b>${esc(t(`weapon.${w.id}`))}</b><span>${esc(t(`weapon.${w.id}Desc`))}</span>
      <em>${w.dmg}${w.burst ? `×${w.burst}` : ''} · ${w.mag}</em>
      ${locked ? `<i class="lk">${esc(lockTag(w.id))}</i>` : ''}
    </button>`; }).join('');
}
// Accueil : onglets des blasters + fiche de celui qui est sur le présentoir.
const WP_IDS = Object.keys(WEAPONS);
const WP_COLOR = { pulse: '#ffd23f', lance: '#4cc9ff', scatter: '#ff7a3f', arc: '#c58bff', needle: '#6dff9a', echo: '#9fb4ff', vortex: '#ff4fd8', nova: '#ff5a4a' };
let showcase = null;
// Un blaster verrouillé peut être regardé sur le présentoir (preview) sans devenir le blaster choisi.
let preview = null;
const shownWeapon = () => preview ?? ownWeapon();
function pickWeapon(id) {
  if (hasWeapon(id)) { preview = null; save({ weapon: id }); } else preview = id;
  renderHomeWeapons();
}
function renderHomeWeapons() {
  if (preview && hasWeapon(preview)) { save({ weapon: preview }); preview = null; } // vient d'être débloqué
  const w = WEAPONS[shownWeapon()] ?? WEAPONS.pulse, locked = !hasWeapon(w.id);
  $('home-weapons').innerHTML = WP_IDS.map((id) => {
    const lk = !hasWeapon(id);
    return `<button class="wp-tab ${id === w.id ? 'on' : ''} ${lk ? 'locked' : ''}" data-w="${id}" role="tab" aria-selected="${id === w.id}" style="--c:${WP_COLOR[id]}">${esc(t(`weapon.${id}`))}${lk ? `<i class="lk">${esc(lockTag(id))}</i>` : ''}</button>`;
  }).join('');
  const lock = $('wp-lock'); lock.hidden = !locked;
  if (locked) lock.textContent = w.tier === 'rank' ? t('pass.rankLock', { rank: w.rank, xp: Math.max(0, RANK_XP[w.rank - 1] - career.xp) }) : t('pass.unlockWith');
  $('hangar').classList.toggle('locked', locked);
  $('hangar').style.setProperty('--wp', WP_COLOR[w.id]);
  $('hangar-name').textContent = $('wp-name').textContent = t(`weapon.${w.id}`);
  $('wp-desc').textContent = t(`weapon.${w.id}Desc`);
  // cadence réelle en tirs par seconde (une rafale compte tous ses tirs)
  const perSec = w.burst ? w.burst * 1000 / ((w.burst - 1) * w.rate + w.burstGap) : 1000 / w.rate;
  const rows = [['stat.dmg', `${w.dmg}${w.burst ? `×${w.burst}` : ''}`, w.dmg * (w.burst || 1) / 55], ['stat.rate', `${perSec.toFixed(1)}/s`, perSec / 7.2], ['stat.mag', w.mag, w.mag / 24]];
  $('wp-stats').innerHTML = rows.map(([k, v, f]) => `<div><dt>${esc(t(k))}</dt><dd><i style="--f:${Math.min(1, f).toFixed(2)}"></i><b>${v}</b></dd></div>`).join('');
  showcase?.setWeapon(w.id);
  const img = $('showcase-img'); img.hidden = !!showcase || !thumbs?.[w.id]; if (!img.hidden) img.src = thumbs[w.id];
  $('home-best').textContent = settings.best.score > 0 ? `${t('home.best')}\n${settings.best.score}` : '';
  $('home-rush-best').textContent = career.records.rush > 0 ? `${t('home.best')}\n${career.records.rush}` : '';
}
function cycleWeapon(d) {
  const i = WP_IDS.indexOf(shownWeapon());
  sfx.unlock(); pickWeapon(WP_IDS[(i + d + WP_IDS.length) % WP_IDS.length]); sfx.play('ui');
}

// ---------------------------------------------------------------- Pass Arène
function openPass() { renderPass(); $('pass-msg').textContent = pass.owned ? t('pass.owned') : pass.canBuy ? '' : t('pass.webOnly'); openSheet('sheet-pass'); }
function renderPass() {
  const ids = WP_IDS.filter((id) => WEAPONS[id].tier === 'pass');
  $('pass-guns').innerHTML = ids.map((id) => `<figure style="--c:${WP_COLOR[id]}">${thumbs?.[id] ? `<img src="${thumbs[id]}" alt="">` : ''}<figcaption>${esc(t(`weapon.${id}`))}</figcaption></figure>`).join('');
  $('pass-b1d').textContent = t('pass.b1d', { list: ids.map((id) => t(`weapon.${id}`)).join(', '), needle: t('weapon.needle') });
  $('pass-b3').textContent = t('pass.b3', { teams: t('lobby.mode.teams'), coop: t('lobby.mode.coop') });
  const buy = $('btn-pass-buy');
  buy.hidden = pass.owned || !pass.canBuy; buy.disabled = false;
  buy.textContent = pass.price ? t('pass.buy', { price: pass.price }) : t('pass.buyNoPrice');
  $('btn-pass-restore').hidden = pass.owned || !pass.canBuy;
  $('sheet-pass').classList.toggle('owned', pass.owned);
}
function initPassUi() {
  const say = (key, good = false) => { const m = $('pass-msg'); m.textContent = key ? t(key) : ''; m.classList.toggle('ok', good); };
  $('btn-pass-buy').addEventListener('click', async () => {
    const b = $('btn-pass-buy'); b.disabled = true; say(null);
    const r = await buyPass(); b.disabled = false;
    if (r === 'owned') { sfx.play('win'); say('pass.owned', true); }
    else if (r === 'pending') say('pass.pending');
    else if (r === 'error') say('pass.failed');
    renderPass();
  });
  $('btn-pass-restore').addEventListener('click', async () => {
    say(null);
    const r = await restorePass();
    say(r === 'owned' ? 'pass.owned' : r === 'none' ? 'pass.none' : 'pass.failed', r === 'owned');
    renderPass();
  });
  // le Pass arrive (achat, restauration, autre appareil) ou repart (remboursement) : tout ce qui est verrouillé se met à jour
  onPass(() => { renderHomeWeapons(); if (!$('sheet-pass').hidden) renderPass(); if (net.room && current === 'lobby') renderLobby(); });
}

// ---------------------------------------------------------------- carrière
const goalLabel = (g) => t(`career.goal.${g.k}`, { n: g.n, w: g.w ? t(`weapon.${g.w}`) : '' });
const goalRow = (g) => `<li class="${g.done ? 'done' : ''}"><span>${esc(goalLabel(g))}</span><em>${g.done ? '✓' : `${Math.min(g.v, g.n)}/${g.n}`}</em><b>+${g.xp}</b><i style="--f:${Math.min(1, g.v / g.n).toFixed(2)}"></i></li>`;
function renderCareer() {
  const r = career.rank, c = career.contract(), n = career.streak;
  $('cs-rank').textContent = rankLabel(r.rank, t);
  $('cs-num').textContent = t('pass.rankTag', { rank: r.rank });
  $('cs-pips').innerHTML = c.goals.map((g) => `<i class="${g.done ? 'on' : ''}"></i>`).join('');
  $('cs-fill').style.width = `${Math.round(r.frac * 100)}%`;
  $('cs-xp').textContent = r.max ? `${career.xp} XP` : `${r.into} / ${r.need} XP`;
  $('cs-streak').hidden = n < 2; $('cs-streak').textContent = t('career.streak', { n });
  $('contract-goals').innerHTML = c.goals.map(goalRow).join('');
  $('contract-state').textContent = c.bonus ? t('career.contractDone') : `${c.goals.filter((g) => g.done).length}/3`;
  $('contract').classList.toggle('done', c.bonus);
  net.rank = r.rank;
}
function openCareer() {
  const r = career.rank, rec = career.records;
  $('cr-rank').textContent = `${rankLabel(r.rank, t)} · ${t('pass.rankTag', { rank: r.rank })}`;
  $('cr-xp').textContent = `${career.xp} XP`;
  $('cr-fill').style.width = `${Math.round(r.frac * 100)}%`;
  $('cr-next').textContent = r.max ? t('career.max') : t('career.next', { n: r.left, rank: rankLabel(r.rank + 1, t) });
  $('cr-streak').textContent = `${career.streak > 0 ? `${t('career.streak', { n: career.streak })}. ` : ''}${t('career.streakHelp')}`;
  const rewards = [
    ...Object.values(WEAPONS).filter((w) => w.tier === 'rank').map((w) => ({ rank: w.rank, label: t('career.unlock.weapon', { name: t(`weapon.${w.id}`) }), color: WP_COLOR[w.id] })),
    ...TRAILS.filter((x) => x.rank > 1).map((x) => ({ rank: x.rank, label: t('career.unlock.trail'), color: x.color })),
  ].sort((a, b) => a.rank - b.rank);
  $('cr-rewards').innerHTML = rewards.map((x) => `<li class="${x.rank <= r.rank ? 'got' : ''}" style="--c:${x.color}"><em>${esc(t('pass.rankTag', { rank: x.rank }))}</em><span>${esc(x.label)}</span><i></i></li>`).join('');
  $('cr-trails').innerHTML = TRAILS.map((x) => `<button data-trail="${x.id}" class="${career.trail.id === x.id ? 'on' : ''}" style="--c:${x.color}" ${x.rank > r.rank ? 'disabled' : ''} aria-label="${esc(t('career.trail'))}">${x.rank > r.rank ? `<small>R${x.rank}</small>` : ''}</button>`).join('');
  $('cr-records').innerHTML = [
    ['career.rec.score', rec.score], ['career.rec.wave', rec.wave], ['career.rec.rush', rec.rush], ['career.rec.chain', rec.chain], ['career.rec.kills', rec.kills],
    ['career.rec.games', career.state.games], ['career.rec.wins', rec.wins], ...(rec.walked >= 1 ? [['career.rec.walked', `${Math.round(rec.walked)} m`]] : []),
  ].map(([k, v]) => `<div class="stat"><small>${esc(t(k))}</small><b>${esc(v)}</b></div>`).join('');
  openSheet('sheet-career');
}
function initCareerUi() {
  $('cr-trails').addEventListener('click', (e) => { const b = e.target.closest('[data-trail]'); if (!b || b.disabled) return; career.setTrail(b.dataset.trail); sfx.play('ui'); openCareer(); });
}
// Fin de partie : on crédite la carrière et on montre ce que la partie a rapporté.
function creditGame(g) {
  const res = career.addGame(g), a = res.after, fill = $('rc-fill');
  $('rc-rank').textContent = rankLabel(a.rank, t);
  $('rc-gain').textContent = `+${res.gained} XP`;
  $('rc-next').textContent = a.max ? t('career.max') : t('career.next', { n: a.left, rank: rankLabel(a.rank + 1, t) });
  // la barre part de là où elle était et monte ; en cas de changement de rang, elle repart de zéro
  fill.style.transition = 'none'; fill.style.width = `${res.rankUp ? 0 : Math.round(res.before.frac * 100)}%`;
  requestAnimationFrame(() => requestAnimationFrame(() => { fill.style.transition = ''; fill.style.width = `${Math.round(a.frac * 100)}%`; }));
  const lines = [];
  if (res.rankUp) lines.push(`<li class="up"><span>${esc(t('career.rankUp', { rank: rankLabel(a.rank, t) }))}</span></li>`);
  for (const u of res.unlocked) lines.push(`<li class="up" style="--c:${u.type === 'weapon' ? WP_COLOR[u.id] : u.color}"><span>${esc(u.type === 'weapon' ? t('career.unlock.weapon', { name: t(`weapon.${u.id}`) }) : t('career.unlock.trail'))}</span></li>`);
  for (const k of res.records) lines.push(`<li class="rec"><span>${esc(t('career.record'))} · ${esc(t(`career.rec.${k}`))}</span></li>`);
  for (const p of res.parts) {
    const label = p.k === 'game' ? t('career.part.game') : p.k === 'streak' ? t('career.part.streak', { n: p.days }) : p.k === 'bonus' ? t('career.part.bonus') : goalLabel(p.goal);
    lines.push(`<li class="p-${p.k}"><span>${esc(label)}</span><b>+${p.xp}</b></li>`);
  }
  for (const g2 of res.contract.goals) if (!g2.done && g2.v > 0) lines.push(`<li class="todo"><span>${esc(goalLabel(g2))}</span><b>${Math.min(g2.v, g2.n)}/${g2.n}</b></li>`);
  $('rc-lines').innerHTML = lines.join('');
  $('results-career').hidden = false;
  $('results-career').classList.toggle('up', res.rankUp);
  if (res.rankUp) setTimeout(() => sfx.play('win'), 500);
  net.rank = a.rank; if (net.room) send({ t: 'me', rank: a.rank });
  return res;
}

function endGame() {
  mode?.destroy?.(); mode = null;
  stage?.stop();
  stopAR(); // rend la caméra à la page (scan des tenues, modes avec joueurs)
  gameKind = null; paused = false; closeSheet('pause');
  hud.dead(null); hud.count(null);
  releaseWake();
}

async function startSolo(timed = 0) {
  endGame();
  soloTimed = timed;
  await primeGesture();
  show('game'); document.body.dataset.game = 'solo'; document.body.dataset.role = '';
  await prepareCamera({ walk: true });
  recenter();
  gameKind = 'solo'; keepAwake();
  const st = ensureStage();
  await st.initGfx();
  mode = new SoloMode(st, { weapon: ownWeapon(), timed, onEnd: (stats) => soloResults(stats) });
  if (orient.source !== 'sensor') hud.toast(t('perm.motionDenied'), 3800);
  $('btn-endgame').hidden = true;
  st.start(mode);
}

function soloResults(stats) {
  lastSolo = stats;
  const rush = !!stats.timed;   // contre la montre : son propre record, tenu par la carrière
  const best = settings.best, before = rush ? career.records.rush : best.score;
  const isBest = stats.score > before;
  if (!rush && (isBest || stats.wave > best.wave)) save({ best: { wave: Math.max(best.wave, stats.wave), score: Math.max(best.score, stats.score) } });
  setTimeout(() => {
    endGame();
    sfx.play(isBest ? 'win' : 'lose');
    $('results-title').textContent = rush ? t('rush.title') : t('hud.wave', { n: stats.wave });
    $('results-sub').textContent = isBest ? t('results.newBest') : `${t('results.best')} : ${before}`;
    const acc = stats.shots ? Math.round((stats.hits / stats.shots) * 100) : 0;
    $('results-stats').innerHTML = [
      [t('hud.score'), stats.score, isBest], rush ? [t('results.chain'), stats.chain] : [t('results.wave'), stats.wave], [t('results.kills'), stats.kills], [t('results.accuracy'), `${acc}%`],
    ].map(([k, v, hot]) => `<div class="stat ${hot ? 'new' : ''}"><small>${esc(k)}</small><b>${esc(v)}</b></div>`).join('');
    $('results-board').innerHTML = '';
    $('results-hint').textContent = '';
    creditGame({ kind: rush ? 'rush' : 'solo', ...stats });
    $('btn-rematch').hidden = false; $('btn-rematch').disabled = false;
    $('btn-to-lobby').hidden = true;
    show('results');
  }, 900);
}

async function startOnline() {
  const room = net.room, my = me(); if (!room || !my) return;
  endGame();
  activeRound = room.round;
  const kind = my.role === 'sentinel' ? 'sentinel' : room.settings.mode === 'coop' ? 'coop' : 'versus';
  show('game');
  document.body.dataset.game = kind === 'coop' ? 'coop' : 'versus';
  document.body.dataset.role = kind === 'sentinel' ? 'sentinel' : '';
  gameKind = 'online'; keepAwake();
  $('btn-endgame').hidden = !isHost();
  const st = ensureStage();
  await Promise.all([prepareCamera({ walk: kind === 'coop' }), st.initGfx()]);
  if (activeRound !== net.room?.round || gameKind !== 'online') return;
  if (kind === 'coop') {
    recenter();
    mode = new SoloMode(st, { weapon: my.weapon, maxHp: room.settings.hp, coop: coopAdapter() });
    mode.off = on('ev', (ev) => feedEvent(ev, net.room));
    const destroy = mode.destroy.bind(mode);
    mode.destroy = () => { mode?.off?.(); destroy(); };
  } else {
    hud.reset({ gadgets: false, zoom: false });
    hud.toast(t('hud.loadingVision'), 6000);
    const vision = await ensureVision();
    if (activeRound !== net.room?.round || gameKind !== 'online') return;
    $('hud-toast').hidden = true;
    mode = kind === 'sentinel' ? new SentinelMode(st, vision) : new VersusMode(st, vision);
  }
  hud.scoreboard(net.room, net.id);
  st.start(mode);
}

let creditedRound = null;
function onlineResults() {
  const room = net.room, my = me(); if (!room || !my) return;
  // coop : la vague, les critiques et la série viennent de la partie locale, avant qu'elle soit démontée
  const local = mode instanceof SoloMode ? { wave: mode.wave, score: mode.score, crits: mode.crits, chain: mode.bestChain, walked: mode.walked } : {};
  endGame();
  const last = room.last ?? {}, s = room.settings;
  let title, sub = '';
  if (s.mode === 'coop') { title = t('hud.wave', { n: last.wave }); sub = `${t('results.teamScore')} : ${last.score}`; sfx.play('lose'); }
  else if (last.draw) { title = t('results.draw'); sfx.play('lose'); }
  else {
    const won = my.role === 'sentinel' ? null : s.mode === 'teams' ? last.winTeam === my.team : last.winner === my.id;
    title = won === null ? t('results.title') : t(won ? 'results.victory' : 'results.defeat');
    sub = s.mode === 'teams'
      ? t('results.teamWins', { name: t(last.winTeam === 'A' ? 'lobby.teamA' : 'lobby.teamB') })
      : t('results.winner', { name: room.players.find((p) => p.id === last.winner)?.name ?? '?' });
    sfx.play(won ? 'win' : 'lose');
  }
  $('results-title').textContent = title; $('results-sub').textContent = sub;
  const acc = my.shots ? Math.round((my.hits / my.shots) * 100) : 0;
  $('results-stats').innerHTML = my.role === 'sentinel' ? '' : [
    [t('results.kills'), my.kills], [t('results.deaths'), my.deaths], [t('results.damage'), my.dmg],
    ...(s.mode === 'coop' ? [] : [[t('results.accuracy'), `${acc}%`]]),
  ].map(([k, v]) => `<div class="stat"><small>${esc(k)}</small><b>${esc(v)}</b></div>`).join('');
  $('results-board').innerHTML = scoreRows(room).map((r) => r.header
    ? `<li class="sb-team" style="--c:${r.color}"><b>${esc(r.name)}</b><span>${r.kills}</span></li>`
    : `<li class="${r.id === my.id ? 'me' : ''}" style="--c:${r.color}"><i></i><b>${esc(r.name)}</b><span>${r.kills}/${r.deaths}</span><em>${r.score}</em></li>`).join('');
  $('results-career').hidden = true;
  const key = `${room.code}:${room.round}`;
  if (my.role !== 'sentinel' && creditedRound !== key) {
    creditedRound = key;
    const coop = s.mode === 'coop';
    const won = !coop && !last.draw && (s.mode === 'teams' ? last.winTeam === my.team : last.winner === my.id);
    creditGame({ kind: coop ? 'coop' : 'versus', kills: my.kills, shots: my.shots, hits: my.hits, weapon: my.weapon, won, ...local });
  }
  renderResultsButtons();
  show('results');
}

function renderResultsButtons() {
  const online = !!net.room, host = isHost();
  $('btn-rematch').hidden = online && !host;
  $('btn-to-lobby').hidden = !online || !host;
  $('results-hint').textContent = online && !host ? t('lobby.waitingHost') : '';
}

function initGameControls() {
  const fire = $('btn-fire');
  const down = (e) => { e.preventDefault(); sfx.unlock(); fire.classList.add('down'); try { fire.setPointerCapture(e.pointerId); } catch { /* ignore */ } mode?.gun?.trigger(true); };
  const up = () => { fire.classList.remove('down'); mode?.gun?.trigger(false); };
  fire.addEventListener('pointerdown', down);
  for (const ev of ['pointerup', 'pointercancel', 'lostpointercapture']) fire.addEventListener(ev, up);
  fire.addEventListener('contextmenu', (e) => e.preventDefault());
  $('btn-reload').addEventListener('click', () => mode?.gun?.reload());
  $('btn-zoom').addEventListener('click', () => { mode?.toggleZoom?.(); $('btn-zoom').classList.toggle('on', !!mode?.zoomed); });
  $('btn-lamp').addEventListener('click', async () => { const b = $('btn-lamp'), on = !b.classList.contains('on'); b.classList.toggle('on', (await setTorch(on)) && on); });
  $('hud-gadgets').addEventListener('click', (e) => { const b = e.target.closest('[data-g]'); if (b && !b.disabled) mode?.useGadget?.(b.dataset.g); });
  $('btn-pause').addEventListener('click', () => setPaused(true));
  $('btn-resume').addEventListener('click', () => setPaused(false));
  $('btn-recenter').addEventListener('click', () => { recenter(); stage?.recenterAim(); mode?.recentre?.(); setPaused(false); });
  $('btn-pause-settings').addEventListener('click', () => openSettings());
  $('btn-endgame').addEventListener('click', () => { send({ t: 'stop' }); setPaused(false); });
  $('btn-quit').addEventListener('click', () => {
    const online = gameKind === 'online';
    endGame();
    if (online) quitRoom();
    show('home');
  });
  $('btn-rematch').addEventListener('click', () => { primeGesture(); if (net.room) send({ t: 'start' }); else startSolo(soloTimed); });
  $('btn-to-lobby').addEventListener('click', () => send({ t: 'lobby' }));
  $('btn-to-home').addEventListener('click', () => { if (net.room) quitRoom(); show('home'); });

  // clavier (ordinateur) : espace = tir, R = recharger, flèches = regarder
  addEventListener('keydown', (e) => {
    if (current !== 'game' || e.repeat && e.code === 'Space') return;
    if (e.code === 'Space') { e.preventDefault(); mode?.gun?.trigger(true); }
    else if (e.code === 'KeyR') mode?.gun?.reload();
    else if (e.code === 'KeyZ') $('btn-zoom').click();
    else if (e.code === 'Escape') setPaused(!paused);
    else if (e.code.startsWith('Arrow')) {
      const d = 0.09; dragView(e.code === 'ArrowLeft' ? -d : e.code === 'ArrowRight' ? d : 0, e.code === 'ArrowUp' ? d : e.code === 'ArrowDown' ? -d : 0);
    }
  });
  addEventListener('keyup', (e) => { if (e.code === 'Space') mode?.gun?.trigger(false); });
}

function setPaused(v) {
  if (!mode && v) return;
  paused = v;
  $('pause').hidden = !v;
  if (net.room) hud.scoreboard(net.room, net.id); else $('pause-board').innerHTML = '';
  // Solo : la partie s'arrête vraiment. En ligne : simple menu, le jeu continue.
  if (gameKind === 'solo') { if (v) stage.pause(); else stage.resume(); }
  if (v) mode?.gun?.trigger(false);
}

// ---------------------------------------------------------------- réglages
function openSettings() {
  renderSettings();
  openSheet('sheet-settings');
}
function renderSettings() {
  const sel = $('st-lang');
  sel.innerHTML = LANGS.map((c) => `<option value="${c}" ${c === document.documentElement.lang ? 'selected' : ''}>${LANG_NAMES[c]}</option>`).join('');
  seg('st-aim', settings.aim, (v) => { save({ aim: v }); stage?.recenterAim(); renderSettings(); });
  $('st-aim-desc').textContent = t(`settings.aim.${settings.aim}Desc`);
  seg('st-hand', settings.hand, (v) => { save({ hand: v }); document.body.dataset.hand = v; renderSettings(); });
  seg('st-perf', settings.perf, (v) => { save({ perf: v }); stage?.resize(); renderSettings(); });
  seg('st-zone', settings.zone || 'front', (v) => { save({ zone: v }); mode?.setZone?.(v); renderSettings(); });
  $('st-zone-desc').textContent = t(settings.zone === 'around' ? 'zone.aroundDesc' : 'zone.frontDesc');
  seg('st-walk', settings.walk, (v) => { save({ walk: v }); renderSettings(); });
  arSupported().then((ok) => { $('row-walk').hidden = !ok; });
  seg('st-duo', settings.duo, (v) => { save({ duo: v }); renderSettings(); });
  seg('st-duoSide', settings.duoSide, (v) => { save({ duoSide: v }); renderSettings(); });
  seg('st-viewRot', settings.viewRot, (v) => { save({ viewRot: Number(v) }); renderSettings(); });
  for (const k of ['reticleY', 'sensitivity']) $(`st-${k}`).value = settings[k];
  for (const k of ['autoReload', 'sound', 'music', 'haptics', 'flashes']) $(`st-${k}`).checked = settings[k];
}
function initSettings() {
  $('st-lang').addEventListener('change', async (e) => { await setLang(e.target.value); rerenderAll(); });
  for (const k of ['reticleY', 'sensitivity']) $(`st-${k}`).addEventListener('input', (e) => save({ [k]: Number(e.target.value) }));
  for (const k of ['autoReload', 'sound', 'music', 'haptics', 'flashes']) $(`st-${k}`).addEventListener('change', (e) => { save({ [k]: e.target.checked }); sfx.unlock(); syncAudio(); });
  $('st-reset').addEventListener('click', () => { resetSettings(); renderSettings(); });
  document.addEventListener('click', (e) => {
    const b = e.target.closest('[data-close]'); if (!b) return;
    const sheet = b.closest('.sheet'); sheet.hidden = true;
    if (sheet.id === 'sheet-scan') cancelAnimationFrame(scanRaf);
  });
}
function rerenderAll() {
  renderCareer(); if (!$('sheet-pass').hidden) renderPass();
  applyDom(document);
  renderHomeWeapons();
  renderResume();
  renderDuoCard();
  if (net.room && current === 'lobby') renderLobby();
  if (!$('sheet-settings').hidden) renderSettings();
  if (!$('onboarding').hidden) renderOnb();
}

// ---------------------------------------------------------------- réseau -> écrans
function initNet() {
  on('welcome', (room) => { loading(null); $('home-error').hidden = true; lastRoom(room.code); prepareCamera(); });
  on('room', (room) => {
    renderConn();
    if (room.phase === 'lobby') {
      if (gameKind === 'online') endGame();
      if (current !== 'lobby') show('lobby');
      renderLobby();
    } else if (room.phase === 'countdown' || room.phase === 'playing') {
      if (activeRound !== room.round || gameKind !== 'online') startOnline();
    } else if (room.phase === 'results') {
      if (gameKind === 'online' || current !== 'results') onlineResults();
      else renderResultsButtons();
    }
  });
  on('state', () => { renderConn(); if (gameKind === 'online' && net.state !== 'online') hud.toast(t('lobby.reconnecting'), 2500); });
  on('err', (code) => {
    if (code === 'roomNotFound') { lastRoom(null); homeError(t('lobby.roomNotFound')); }
    else if (code === 'roomFull') homeError(t('lobby.roomFull'));
    else if (code === 'kicked') { endGame(); lastRoom(null); homeError(t('error.kicked')); }
    else if (code === 'replaced') { endGame(); show('home'); }
    else if (code === 'needTwo') toast(t(net.room?.pass ? 'lobby.needTwo' : 'lobby.needTwoFree'));
    else if (code === 'needPassHost') homeError(t('pass.needHost'));
    else if (code === 'needPass') openPass();
    else toast(t('error.generic'));
  });
  on('unreachable', () => { if (!net.room) { leaveRoom(); homeError(t('lobby.offline')); } });
  on('ev', (ev) => {
    if (current === 'lobby' && ev.e === 'host') toast(t('error.hostLeft', { name: ev.name }));
    if (ev.e === 'passWanted') toast(t('pass.wanted', { name: ev.name }), 5200);
  });
}

// ---------------------------------------------------------------- démarrage
async function boot() {
  await initLang();
  initPass(); // sans attendre : l'accueil ne doit pas dépendre de l'App Store
  // Apple Watch : la ligne des réglages n'apparaît que si une montre est jumelée
  wrist.onChange = (w) => {
    $('row-watch').hidden = !(w.supported && w.paired);
    $('st-watch').textContent = t(!w.installed ? 'watch.install' : w.reachable ? 'watch.on' : 'watch.open');
  };
  initWatch();
  resetAR();
  initLayout();
  syncAudio();
  // Le son ne peut démarrer que dans un geste : le premier appui, où qu'il soit, le débloque.
  for (const ev of ['click', 'touchend']) addEventListener(ev, () => { sfx.unlock(); music.start(); }, { capture: true, passive: true });
  initHome(); initLobby(); initScan(); initGameControls(); initSettings(); initNet(); initPassUi(); initCareerUi();
  onSettings(() => { document.body.dataset.hand = settings.hand; });
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'visible') { resumeCamera($('cam')); if (gameKind) keepAwake(); }
    else if (gameKind === 'solo' && !paused) setPaused(true);
  });
  addEventListener('error', (e) => console.error('[lumen]', e.message));
  if ('serviceWorker' in navigator && location.protocol === 'https:') navigator.serviceWorker.register('/sw.js').catch(() => {});
  // accès de test / débogage
  window.__lumen = { net, settings, pass, career, get stage() { return stage; }, get mode() { return mode; }, get screen() { return current; } };
  show('home');
  // première ouverture (et pas un joueur qui a déjà validé l'ancien rappel de sécurité)
  if (!settings.onboarded && !settings.safetySeen) openOnboarding();
  // l'ouverture s'efface quand l'accueil est complet : écran choisi, textes en place, blaster 3D rendu
  setTimeout(() => loadThumbs().finally(bootReady), 60);
}
boot().catch((e) => { bootReady(); throw e; });
