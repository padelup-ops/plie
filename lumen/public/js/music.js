// Musique du jeu, jouée à la volée avec Web Audio : aucun fichier son.
//
// Une boucle électro en la mineur, 108 à la noire, seize mesures : basse, arpège avec écho, nappe, batterie,
// et un thème qui entre à la deuxième moitié. Deux intensités sur le même tempo, pour passer de l'une à
// l'autre sans coupure : « menu » (calme) et « game » (toute la batterie, l'arpège en doubles croches).
//
// Dans une partie à plusieurs, tous les téléphones suivent l'horloge du serveur (setClock) : la pièce entend
// une seule musique, pas douze boucles décalées.
import { context } from './sfx.js';

export const BPM = 108;
export const STEP = 60 / BPM / 4;         // une double croche, en secondes
const BARS = 16;
export const STEPS = BARS * 16;           // longueur de la boucle
const AHEAD = 0.3;                        // les notes sont programmées 300 ms à l'avance
const LEVEL = { menu: 0.3, game: 0.24 };  // la musique reste sous les bruitages

// La mineur, fa, do, sol : deux mesures chacun. [basse, trois notes de l'accord] en numéros MIDI.
const CHORDS = [[45, 57, 60, 64], [41, 57, 60, 65], [48, 55, 60, 64], [43, 55, 59, 62]];
const ARP = [0, 2, 3, 2, 4, 3, 2, 3, 0, 2, 3, 2, 5, 4, 3, 2];   // dans l'accord étalé sur deux octaves
const BASS = {                                                 // pas -> [octave en plus, durée en pas]
  game: { 0: [0, 2], 3: [0, 1.5], 6: [12, 1.5], 8: [0, 2], 11: [0, 1.5], 14: [12, 1.5] },
  menu: { 0: [0, 6], 8: [0, 2.5], 11: [0, 4] },
};
// Le thème (mesures 9 à 16) : [mesure, pas, note, durée en pas].
const THEME = [
  [8, 0, 76, 6], [8, 6, 74, 2], [8, 8, 72, 4], [8, 12, 69, 4], [9, 8, 72, 2], [9, 10, 74, 2], [9, 12, 76, 4],
  [10, 0, 72, 6], [10, 6, 69, 2], [10, 8, 65, 4], [10, 12, 69, 4], [11, 8, 69, 2], [11, 10, 72, 2], [11, 12, 74, 4],
  [12, 0, 76, 6], [12, 6, 79, 2], [12, 8, 76, 4], [12, 12, 72, 4], [13, 8, 74, 2], [13, 10, 76, 2], [13, 12, 79, 4],
  [14, 0, 74, 6], [14, 6, 71, 2], [14, 8, 67, 4], [14, 12, 71, 4], [15, 0, 74, 8], [15, 8, 76, 8],
];
const LEAD = new Map(THEME.map(([bar, step, note, len]) => [bar * 16 + step, [note, len]]));

const hz = (midi) => 440 * 2 ** ((midi - 69) / 12);

let ctx = null, out = null, echo = null, noise = null;
let enabled = true, scene = 'off', light = false, clock = null;
let timer = null, last = -1;

function build() {
  if (ctx) return true;
  ctx = context();
  if (!ctx) return false;
  out = ctx.createGain();
  out.gain.value = 0;
  out.connect(ctx.destination);
  // écho : une croche pointée, qui se répète en s'assombrissant
  echo = ctx.createDelay(1);
  echo.delayTime.value = STEP * 3;
  const back = ctx.createGain(); back.gain.value = 0.34;
  const dark = ctx.createBiquadFilter(); dark.type = 'lowpass'; dark.frequency.value = 2400;
  const wet = ctx.createGain(); wet.gain.value = 0.45;
  echo.connect(dark); dark.connect(back); back.connect(echo);
  dark.connect(wet); wet.connect(out);
  const len = Math.floor(ctx.sampleRate * 0.5);
  noise = ctx.createBuffer(1, len, ctx.sampleRate);
  const data = noise.getChannelData(0);
  for (let i = 0; i < len; i++) data[i] = Math.random() * 2 - 1;
  return true;
}

// Une note : onde -> filtre passe-bas qui se referme -> enveloppe.
function note(at, freq, { type = 'sawtooth', dur = 0.2, attack = 0.005, amp = 0.2, cut = 2000, cutTo, q = 1, detune = 0, send = 0 }) {
  const end = at + dur;
  const gain = ctx.createGain();
  gain.gain.setValueAtTime(0, at);
  gain.gain.linearRampToValueAtTime(amp, at + Math.min(attack, dur * 0.4));
  gain.gain.setTargetAtTime(0, at + dur * 0.55, dur * 0.18);
  const filter = ctx.createBiquadFilter();
  filter.type = 'lowpass'; filter.Q.value = q;
  filter.frequency.setValueAtTime(cut, at);
  if (cutTo) filter.frequency.exponentialRampToValueAtTime(cutTo, end);
  filter.connect(gain);
  for (const cents of detune ? [-detune, detune] : [0]) {
    const osc = ctx.createOscillator();
    osc.type = type; osc.frequency.value = freq; osc.detune.value = cents;
    osc.connect(filter); osc.start(at); osc.stop(end + dur * 0.9 + 0.05);
  }
  gain.connect(out);
  if (send) { const s = ctx.createGain(); s.gain.value = send; gain.connect(s); s.connect(echo); }
}

function hiss(at, { dur, amp, type, freq, q = 0.8 }) {
  const src = ctx.createBufferSource();
  src.buffer = noise; src.loop = true;
  const filter = ctx.createBiquadFilter();
  filter.type = type; filter.frequency.value = freq; filter.Q.value = q;
  const gain = ctx.createGain();
  gain.gain.setValueAtTime(amp, at);
  gain.gain.exponentialRampToValueAtTime(amp * 0.002, at + dur);
  src.connect(filter); filter.connect(gain); gain.connect(out);
  src.start(at, Math.random() * 0.4); src.stop(at + dur + 0.02);
}

function kick(at, amp) {
  const osc = ctx.createOscillator(), gain = ctx.createGain();
  osc.frequency.setValueAtTime(150, at);
  osc.frequency.exponentialRampToValueAtTime(46, at + 0.09);
  gain.gain.setValueAtTime(amp, at);
  gain.gain.exponentialRampToValueAtTime(amp * 0.002, at + 0.24);
  osc.connect(gain); gain.connect(out);
  osc.start(at); osc.stop(at + 0.26);
  hiss(at, { dur: 0.012, amp: amp * 0.25, type: 'highpass', freq: 3000 });   // l'attaque, pour les petits haut-parleurs
}

// Programme tout ce qui se joue au pas k, à l'heure `at`.
function playStep(k, at, sc) {
  const pos = ((k % STEPS) + STEPS) % STEPS;
  const bar = Math.floor(pos / 16), s = pos % 16;
  const chord = CHORDS[Math.floor(bar / 2) % 4];
  const game = sc === 'game';
  const second = bar >= 8;   // deuxième moitié de la boucle : le thème entre, l'arpège monte

  // batterie
  if (game) {
    if (s % 4 === 0) kick(at, 0.62);
    if (s === 4 || s === 12) { hiss(at, { dur: 0.13, amp: 0.26, type: 'bandpass', freq: 1700 }); note(at, 190, { type: 'triangle', dur: 0.07, amp: 0.12, cut: 900 }); }
    if (s % 4 === 2) hiss(at, { dur: 0.05, amp: 0.085, type: 'highpass', freq: 7500 });
    else if (s % 2 === 1 && !light) hiss(at, { dur: 0.025, amp: 0.035, type: 'highpass', freq: 8500 });
    if (bar % 4 === 3 && s === 14) kick(at, 0.45);   // relance en fin de phrase
  } else {
    if (s === 0 || s === 8) kick(at, 0.3);
    if (s === 4 || s === 12) hiss(at, { dur: 0.04, amp: 0.045, type: 'highpass', freq: 7500 });
  }

  // basse
  const b = BASS[game ? 'game' : 'menu'][s];
  if (b) note(at, hz(chord[0] + b[0]), { dur: STEP * b[1], amp: game ? 0.3 : 0.24, cut: game ? 900 : 620, cutTo: 240, q: 2, detune: 6 });

  // arpège : doubles croches en jeu, croches au menu
  if (game && !light ? true : s % 2 === 0) {
    const i = ARP[s], tone = chord[1 + (i % 3)] + (i >= 3 ? 12 : 0) + (second && game ? 12 : 0);
    const accent = s % 4 === 0 ? 1 : 0.62;
    note(at, hz(tone), { dur: STEP * 1.1, amp: (game ? 0.085 : 0.07) * accent, cut: game ? 2300 : 1500, cutTo: 420, q: 2.5, send: 0.5 });
  }

  // nappe : un accord tenu, relancé à chaque changement
  if (s === 0 && bar % 2 === 0 && !light) {
    for (const tone of chord.slice(1)) note(at, hz(tone), { dur: STEP * 30, attack: 0.5, amp: 0.035, cut: 1100, q: 0.7, detune: 9 });
  }

  // thème
  const lead = LEAD.get(pos);
  if (lead) note(at, hz(lead[0]), { dur: STEP * lead[1] * 0.95, attack: 0.025, amp: game ? 0.06 : 0.075, cut: 2000, cutTo: 1200, q: 0.9, detune: 7, send: 0.35 });
}

function tick() {
  if (!ctx || ctx.state !== 'running') return;
  const stepMs = STEP * 1000;
  const nowMs = clock ? clock() : ctx.currentTime * 1000;
  let k = Math.floor(nowMs / stepMs) + 1;
  if (last >= 0 && k <= last && last - k < 8) k = last + 1;   // jamais deux fois le même pas
  for (; ; k++) {
    const at = ctx.currentTime + (k * stepMs - nowMs) / 1000;
    if (at > ctx.currentTime + AHEAD) break;
    playStep(k, at, scene);
    last = k;
  }
}

function refresh() {
  const want = enabled && scene !== 'off' && (typeof document === 'undefined' || !document.hidden);
  if (!want) {
    if (timer) { clearInterval(timer); timer = null; }
    if (out) out.gain.setTargetAtTime(0, ctx.currentTime, 0.08);
    return;
  }
  if (!build()) return;
  out.gain.setTargetAtTime(LEVEL[scene] ?? LEVEL.menu, ctx.currentTime, 0.35);
  if (!timer) { last = -1; timer = setInterval(tick, 60); tick(); }
}

/** Réglage « Musique ». */
export function setEnabled(on) { enabled = !!on; refresh(); }
/** 'menu', 'game' ou 'off'. Sans effet tant que le son n'a pas été débloqué par un geste (sfx.unlock). */
export function setScene(name) { scene = name; refresh(); }
/** Horloge partagée (millisecondes) pour jouer à l'unisson dans une partie à plusieurs ; null = horloge locale. */
export function setClock(fn) { if (fn !== clock) { clock = fn; last = -1; } }
/** Version allégée (vieux téléphones) : ni nappe ni doubles croches. */
export function setLight(on) { light = !!on; }
/** À rappeler après un geste : le contexte audio vient peut-être d'être créé. */
export function start() { refresh(); }

if (typeof document !== 'undefined') document.addEventListener('visibilitychange', refresh);

/** Pour les essais : programme `steps` pas d'un coup à partir de l'instant zéro (contexte hors ligne). */
export function preview(sc, steps, from = 0) {
  if (!build()) return false;
  out.gain.value = LEVEL[sc] ?? LEVEL.menu;
  for (let k = 0; k < steps; k++) playStep(from + k, 0.05 + k * STEP, sc);
  return true;
}
