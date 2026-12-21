// Chef d'orchestre : écrans, salon, lancement des parties, réglages.
import { settings, save, onSettings, resetSettings, ecoMode, roomToken } from './settings.js';
import { initLang, setLang, t, applyDom, LANGS, LANG_NAMES } from './i18n.js';
import { initLayout, onLayout, isDual, isTabletop } from './layout.js';
import { startOrient, recenter, orient, dragView } from './orient.js';
import { camera, startCamera, resumeCamera } from './camera.js';
import { createVision, signature } from './vision.js';
import { net, on, me, isHost, send, createRoom, joinRoom, leaveRoom } from './net.js';
import * as sfx from './sfx.js';
import { Stage } from './game/stage.js';
import { SoloMode } from './game/solo.js';
import { VersusMode, SentinelMode, coopAdapter, feedEvent } from './game/versus.js';
import { hud, scoreRows, playerColor, esc } from './game/hud.js';
import { WEAPONS, SETTING_CHOICES, LIMITS } from '/shared/config.js';
import qrcode from '/vendor/qrcode.mjs';

const $ = (id) => document.getElementById(id);
const params = new URLSearchParams(location.search);
const MOCK = params.has('mock');

let stage = null, mode = null, gameKind = null, activeRound = -1, paused = false;
let visionPromise = null, wakeLock = null, toastTimer = 0, pendingAction = null, lastSolo = null;

// ---------------------------------------------------------------- utilitaires
const SCREENS = ['home', 'lobby', 'game', 'results'];
let current = 'home';
function show(name) {
  current = name;
  if (name === 'home') { renderResume(); renderHomeWeapons(); }
  for (const s of SCREENS) $(`screen-${s}`).hidden = s !== name;
  if (name !== 'game') { document.body.dataset.role = ''; releaseWake(); }
  // le présentoir 3D ne tourne que lorsqu'on le voit
  if (name === 'home' && $('onboarding').hidden) { showcase?.resize(); showcase?.start(); } else showcase?.stop();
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
  sfx.unlock(); sfx.setEnabled(settings.sound);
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

async function prepareCamera() {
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

// ---------------------------------------------------------------- accueil
function initHome() {
  const name = $('in-name');
  name.value = settings.name;
  name.addEventListener('input', () => save({ name: name.value.slice(0, LIMITS.nameMax) }));
  $('btn-solo').addEventListener('click', () => withSafety(() => startSolo()));
  $('home-weapons').addEventListener('click', (e) => {
    const b = e.target.closest('[data-w]'); if (!b) return;
    sfx.unlock(); save({ weapon: b.dataset.w }); sfx.play('ui'); renderHomeWeapons();
  });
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
    createRoom(playerName(), settings.weapon);
  }));
  $('join-form').addEventListener('submit', (e) => {
    e.preventDefault();
    const code = $('in-code').value.trim().toUpperCase();
    if (code.length !== 4) { $('in-code').focus(); return; }
    withSafety(async () => {
      $('home-error').hidden = true;
      loading(t('lobby.connecting'));
      primeGesture();
      joinRoom(code, playerName(), { role: $('in-sentinel').checked ? 'sentinel' : 'player', weapon: settings.weapon });
    });
  });
  $('btn-resume-room').addEventListener('click', () => {
    const last = lastRoom(); if (!last) return;
    loading(t('lobby.connecting')); primeGesture();
    joinRoom(last.code, playerName(), { weapon: settings.weapon });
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
    save({ weapon: b.dataset.w }); send({ t: 'me', weapon: b.dataset.w }); sfx.play('ui'); renderWeapons();
  });
}

// Départ volontaire : on libère le siège et on oublie la partie.
function quitRoom() { lastRoom(null); leaveRoom(); }

// Dans l'application iOS, la page est embarquée : le lien d'invitation pointe vers le serveur.
const inviteUrl = () => `${window.LUMEN_ORIGIN || location.origin}/?join=${net.room?.code ?? ''}`;

function renderWeapons() { $('weapon-list').innerHTML = weaponCards(me()?.weapon ?? settings.weapon); }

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
  $('lobby-players').innerHTML = room.players.map((p) => {
    const tags = [];
    if (p.id === room.hostId) tags.push(`<span class="tag host">${esc(t('lobby.host'))}</span>`);
    if (p.role === 'sentinel') tags.push(`<span class="tag warn">${esc(t('lobby.sentinelTag'))}</span>`);
    else {
      if (s.mode === 'teams') tags.push(`<span class="tag">${esc(t(p.team === 'A' ? 'lobby.teamA' : 'lobby.teamB'))}</span>`);
      if (s.mode !== 'coop' && players.length > 2) tags.push(`<span class="tag ${p.scanned ? 'ok' : ''}">${p.scanned ? '✓' : '?'}</span>`);
      if (p.ready) tags.push(`<span class="tag ok">${esc(t('lobby.ready'))}</span>`);
    }
    const kick = host && p.id !== my.id ? `<button class="x" data-kick="${p.id}" aria-label="${esc(t('lobby.kick'))}">✕</button>` : '';
    return `<li class="${p.connected ? '' : 'off'}" style="--c:${playerColor(room, p)}"><i></i><b>${esc(p.name)}${p.id === my.id ? ` (${esc(t('common.you'))})` : ''}</b>${tags.join('')}${kick}</li>`;
  }).join('');
  $('team-row').hidden = s.mode !== 'teams' || sentinel;
  $('btn-shuffle').hidden = !host;
  document.querySelector('.scan-box').hidden = s.mode === 'coop';

  seg('set-mode', s.mode, (v) => send({ t: 'set', settings: { mode: v } }));
  for (const b of $('set-mode').querySelectorAll('button')) b.disabled = !host;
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
  $('lobby-hint').textContent = host ? (enough ? '' : t('lobby.needTwo')) : t('lobby.waitingHost');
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
    const sig = p && (p.mockSig ?? signature($('scan-video'), p));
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
function weaponCards(mine) {
  return Object.values(WEAPONS).map((w) => `
    <button class="weapon ${w.id === mine ? 'on' : ''}" data-w="${w.id}">
      ${thumbs?.[w.id] ? `<img src="${thumbs[w.id]}" alt="">` : ''}
      <b>${esc(t(`weapon.${w.id}`))}</b><span>${esc(t(`weapon.${w.id}Desc`))}</span>
      <em>${w.dmg}${w.burst ? `×${w.burst}` : ''} · ${w.mag}</em>
    </button>`).join('');
}
// Accueil : onglets des blasters + fiche de celui qui est sur le présentoir.
const WP_IDS = Object.keys(WEAPONS);
const WP_COLOR = { pulse: '#ffd23f', lance: '#4cc9ff', scatter: '#ff7a3f', arc: '#c58bff' };
let showcase = null;
function renderHomeWeapons() {
  const w = WEAPONS[settings.weapon] ?? WEAPONS.pulse;
  $('home-weapons').innerHTML = WP_IDS.map((id) => `<button class="wp-tab ${id === w.id ? 'on' : ''}" data-w="${id}" role="tab" aria-selected="${id === w.id}" style="--c:${WP_COLOR[id]}">${esc(t(`weapon.${id}`))}</button>`).join('');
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
}
function cycleWeapon(d) {
  const i = WP_IDS.indexOf(settings.weapon);
  sfx.unlock(); save({ weapon: WP_IDS[(i + d + WP_IDS.length) % WP_IDS.length] }); sfx.play('ui'); renderHomeWeapons();
}

function endGame() {
  mode?.destroy?.(); mode = null;
  stage?.stop();
  gameKind = null; paused = false; closeSheet('pause');
  hud.dead(null); hud.count(null);
  releaseWake();
}

async function startSolo() {
  endGame();
  await primeGesture();
  show('game'); document.body.dataset.game = 'solo'; document.body.dataset.role = '';
  await prepareCamera();
  recenter();
  gameKind = 'solo'; keepAwake();
  const st = ensureStage();
  await st.initGfx();
  mode = new SoloMode(st, { weapon: settings.weapon, onEnd: (stats) => soloResults(stats) });
  if (orient.source !== 'sensor') hud.toast(t('perm.motionDenied'), 3800);
  $('btn-endgame').hidden = true;
  st.start(mode);
}

function soloResults(stats) {
  lastSolo = stats;
  const best = settings.best;
  const isBest = stats.score > best.score;
  if (isBest || stats.wave > best.wave) save({ best: { wave: Math.max(best.wave, stats.wave), score: Math.max(best.score, stats.score) } });
  setTimeout(() => {
    endGame();
    sfx.play(isBest ? 'win' : 'lose');
    $('results-title').textContent = t('hud.wave', { n: stats.wave });
    $('results-sub').textContent = isBest ? t('results.newBest') : `${t('results.best')} : ${settings.best.score}`;
    const acc = stats.shots ? Math.round((stats.hits / stats.shots) * 100) : 0;
    $('results-stats').innerHTML = [
      [t('hud.score'), stats.score, isBest], [t('results.wave'), stats.wave], [t('results.kills'), stats.kills], [t('results.accuracy'), `${acc}%`],
    ].map(([k, v, hot]) => `<div class="stat ${hot ? 'new' : ''}"><small>${esc(k)}</small><b>${esc(v)}</b></div>`).join('');
    $('results-board').innerHTML = '';
    $('results-hint').textContent = '';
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
  await Promise.all([prepareCamera(), st.initGfx()]);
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

function onlineResults() {
  const room = net.room, my = me(); if (!room || !my) return;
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
  $('hud-gadgets').addEventListener('click', (e) => { const b = e.target.closest('[data-g]'); if (b && !b.disabled) mode?.useGadget?.(b.dataset.g); });
  $('btn-pause').addEventListener('click', () => setPaused(true));
  $('btn-resume').addEventListener('click', () => setPaused(false));
  $('btn-recenter').addEventListener('click', () => { recenter(); stage?.recenterAim(); setPaused(false); });
  $('btn-pause-settings').addEventListener('click', () => openSettings());
  $('btn-endgame').addEventListener('click', () => { send({ t: 'stop' }); setPaused(false); });
  $('btn-quit').addEventListener('click', () => {
    const online = gameKind === 'online';
    endGame();
    if (online) quitRoom();
    show('home');
  });
  $('btn-rematch').addEventListener('click', () => { primeGesture(); if (net.room) send({ t: 'start' }); else startSolo(); });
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
  seg('st-duo', settings.duo, (v) => { save({ duo: v }); renderSettings(); });
  seg('st-duoSide', settings.duoSide, (v) => { save({ duoSide: v }); renderSettings(); });
  seg('st-viewRot', settings.viewRot, (v) => { save({ viewRot: Number(v) }); renderSettings(); });
  for (const k of ['reticleY', 'sensitivity']) $(`st-${k}`).value = settings[k];
  for (const k of ['autoReload', 'sound', 'haptics', 'flashes']) $(`st-${k}`).checked = settings[k];
}
function initSettings() {
  $('st-lang').addEventListener('change', async (e) => { await setLang(e.target.value); rerenderAll(); });
  for (const k of ['reticleY', 'sensitivity']) $(`st-${k}`).addEventListener('input', (e) => save({ [k]: Number(e.target.value) }));
  for (const k of ['autoReload', 'sound', 'haptics', 'flashes']) $(`st-${k}`).addEventListener('change', (e) => { save({ [k]: e.target.checked }); sfx.setEnabled(settings.sound); });
  $('st-reset').addEventListener('click', () => { resetSettings(); renderSettings(); });
  document.addEventListener('click', (e) => {
    const b = e.target.closest('[data-close]'); if (!b) return;
    const sheet = b.closest('.sheet'); sheet.hidden = true;
    if (sheet.id === 'sheet-scan') cancelAnimationFrame(scanRaf);
  });
}
function rerenderAll() {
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
    else if (code === 'needTwo') toast(t('lobby.needTwo'));
    else toast(t('error.generic'));
  });
  on('unreachable', () => { if (!net.room) { leaveRoom(); homeError(t('lobby.offline')); } });
  on('ev', (ev) => { if (current === 'lobby' && ev.e === 'host') toast(t('error.hostLeft', { name: ev.name })); });
}

// ---------------------------------------------------------------- démarrage
async function boot() {
  await initLang();
  initLayout();
  sfx.setEnabled(settings.sound);
  initHome(); initLobby(); initScan(); initGameControls(); initSettings(); initNet();
  onSettings(() => { document.body.dataset.hand = settings.hand; });
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'visible') { resumeCamera($('cam')); if (gameKind) keepAwake(); }
    else if (gameKind === 'solo' && !paused) setPaused(true);
  });
  addEventListener('error', (e) => console.error('[lumen]', e.message));
  if ('serviceWorker' in navigator && location.protocol === 'https:') navigator.serviceWorker.register('/sw.js').catch(() => {});
  // accès de test / débogage
  window.__lumen = { net, settings, get stage() { return stage; }, get mode() { return mode; }, get screen() { return current; } };
  show('home');
  // première ouverture (et pas un joueur qui a déjà validé l'ancien rappel de sécurité)
  if (!settings.onboarded && !settings.safetySeen) openOnboarding();
  setTimeout(loadThumbs, 60);
}
boot();
