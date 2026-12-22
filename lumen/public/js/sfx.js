// Bruitages du jeu, fabriqués à la volée avec Web Audio : aucun fichier son, aucune dépendance.
//
// Parti pris : de la matière et du poids plutôt que des notes. Un tir, c'est un claquement (bruit filtré),
// un corps (onde riche dans un filtre qui se referme) et un coup grave — pas un « piou » qui descend.
// Les confirmations sont des impacts secs, pas des bips ; les débuts de vague et les fins de partie sont des
// nappes graves et sobres, pas des jingles. Une courte réverbération donne l'impression d'une pièce.
//
// Pas de `window` au chargement : le module s'importe aussi dans Node.

const MAX_VOICES = 12;          // bruitages lancés au plus dans la fenêtre ci-dessous
const VOICE_WINDOW_MS = 100;
const DEFAULT_VOLUME = 0.6;
const NOISE_SECONDS = 1;        // longueur du bruit blanc gardé en mémoire
const ROOM_SECONDS = 0.34;      // longueur de la réverbération
const ROOM_LEVEL = 0.3;         // part de réverbération dans les sons qui y passent

let ctx = null;                 // AudioContext partagé
let master = null;              // volume général
let room = null;                // entrée des sons qui résonnent dans la pièce (tirs, explosions)
let noise = null;               // bruit blanc
let curve = null;               // courbe de saturation
let enabled = true;
let volume = DEFAULT_VOLUME;
const started = [];             // heures des derniers bruitages lancés

function audioCtor() {
  return typeof window === 'undefined' ? undefined : window.AudioContext || window.webkitAudioContext;
}

function ensureContext() {
  if (ctx) return ctx;
  const Ctor = audioCtor();
  if (!Ctor) return null;
  ctx = new Ctor();
  master = ctx.createGain();
  master.gain.value = volume;
  const compressor = ctx.createDynamicsCompressor();   // tient les pics quand plusieurs sons se superposent
  compressor.threshold.value = -20;
  compressor.knee.value = 10;
  compressor.ratio.value = 8;
  compressor.attack.value = 0.004;
  compressor.release.value = 0.12;
  const ceiling = ctx.createGain();                    // marge : le compresseur remonte le niveau de lui-même
  ceiling.gain.value = 0.85;
  master.connect(compressor);
  compressor.connect(ceiling);
  ceiling.connect(ctx.destination);
  room = ctx.createGain();
  room.connect(master);
  try {
    const reverb = ctx.createConvolver();
    reverb.buffer = roomImpulse();
    const wet = ctx.createGain();
    wet.gain.value = ROOM_LEVEL;
    room.connect(reverb);
    reverb.connect(wet);
    wet.connect(master);
  } catch (e) { /* pas de réverbération : les sons restent secs */ }
  return ctx;
}

/** Le contexte audio partagé (la musique s'y branche), ou null hors navigateur. */
export function context() {
  try { return ensureContext(); } catch (e) { return null; }
}

/** À appeler dans un geste de l'utilisateur : crée et réveille le contexte audio. */
export function unlock() {
  try {
    const c = ensureContext();
    if (c && c.state === 'suspended') c.resume()?.catch?.(() => {});
  } catch (e) {}
}

export function setEnabled(bool) {
  enabled = !!bool;
}

export function setVolume(v) {
  volume = Math.max(0, Math.min(1, Number(v) || 0));
  if (master) master.gain.value = volume;
}

function canStart() {
  if (!ctx) return false;
  const ms = Date.now();
  while (started.length && ms - started[0] > VOICE_WINDOW_MS) started.shift();
  return started.length < MAX_VOICES;
}

function whiteNoise() {
  if (noise) return noise;
  const len = Math.max(1, Math.floor(ctx.sampleRate * NOISE_SECONDS));
  noise = ctx.createBuffer(1, len, ctx.sampleRate);
  const data = noise.getChannelData(0);
  for (let i = 0; i < len; i++) data[i] = Math.random() * 2 - 1;
  return noise;
}

// Réponse d'une petite pièce : un souffle sombre qui s'éteint vite, différent à gauche et à droite.
function roomImpulse() {
  const len = Math.max(1, Math.floor(ctx.sampleRate * ROOM_SECONDS));
  const buf = ctx.createBuffer(2, len, ctx.sampleRate);
  for (let ch = 0; ch < 2; ch++) {
    const data = buf.getChannelData(ch);
    let low = 0;
    for (let i = 0; i < len; i++) {
      const k = 1 - i / len;
      low += (Math.random() * 2 - 1 - low) * 0.32;
      data[i] = low * k * k * k;
    }
  }
  return buf;
}

// Saturation douce : ajoute des harmoniques, pour que les graves s'entendent aussi sur le haut-parleur d'un téléphone.
function saturation() {
  if (curve) return curve;
  curve = new Float32Array(1024);
  for (let i = 0; i < curve.length; i++) curve[i] = Math.tanh(2 * (i / (curve.length - 1) * 2 - 1));
  return curve;
}

// Montée franche, palier éventuel, puis extinction naturelle (exponentielle) plutôt qu'une coupure.
function envelope(param, t, dur, attack, hold, amp) {
  const a = Math.min(attack, dur * 0.5);
  const h = Math.max(0, Math.min(hold, dur - a - 0.01));
  param.setValueAtTime(0, t);
  param.linearRampToValueAtTime(amp, t + a);
  if (h > 0) param.setValueAtTime(amp, t + a + h);
  param.exponentialRampToValueAtTime(Math.max(1e-4, amp * 1e-3), t + dur);
}

function output(node, pan, wet) {
  let out = node;
  // StereoPannerNode manque sur les vieux Safari.
  if (pan && typeof StereoPannerNode !== 'undefined') {
    out = new StereoPannerNode(ctx, { pan: Math.max(-1, Math.min(1, pan)) });
    node.connect(out);
  }
  out.connect(wet && room ? room : master);
}

// Une onde (deux, légèrement désaccordées, avec `detune`) -> filtre passe-bas -> saturation -> enveloppe.
function tone({ type = 'sine', freq = 440, to, glide, dur = 0.1, attack = 0.003, hold = 0, amp = 1, pan, pitch = 1, delay = 0,
                detune = 0, cut, cutTo, q = 0.7, hard = false, wet = false } = {}) {
  const t = ctx.currentTime + delay;
  const end = t + dur;
  const gain = ctx.createGain();
  envelope(gain.gain, t, dur, attack, hold, detune ? amp * 0.62 : amp);
  let head = gain;
  if (hard) {
    const shaper = ctx.createWaveShaper();
    shaper.curve = saturation();
    shaper.connect(head);
    head = shaper;
  }
  if (cut) {
    const filter = ctx.createBiquadFilter();
    filter.type = 'lowpass';
    filter.Q.value = q;
    filter.frequency.setValueAtTime(cut, t);
    if (cutTo) filter.frequency.exponentialRampToValueAtTime(cutTo, end);
    filter.connect(head);
    head = filter;
  }
  for (const cents of detune ? [0, detune] : [0]) {
    const osc = ctx.createOscillator();
    osc.type = type;
    osc.detune.value = cents;
    osc.frequency.setValueAtTime(freq * pitch, t);
    if (to) osc.frequency.exponentialRampToValueAtTime(Math.max(20, to * pitch), t + Math.min(glide || dur, dur));
    osc.connect(head);
    osc.start(t);
    osc.stop(end + 0.02);
  }
  output(gain, pan, wet);
}

// Un morceau de bruit blanc dans un filtre qui peut glisser. Chaque appel part d'un endroit différent du bruit :
// deux tirs de suite ne sont jamais identiques.
function burst({ dur = 0.1, attack = 0.001, hold = 0, amp = 1, pan, delay = 0, type = 'lowpass', from = 2000, to, q = 0.7, wet = false } = {}) {
  const t = ctx.currentTime + delay;
  const end = t + dur;
  const src = ctx.createBufferSource();
  src.buffer = whiteNoise();
  src.loop = true;
  const filter = ctx.createBiquadFilter();
  filter.type = type;
  filter.Q.value = q;
  filter.frequency.setValueAtTime(from, t);
  if (to) filter.frequency.exponentialRampToValueAtTime(to, end);
  const gain = ctx.createGain();
  envelope(gain.gain, t, dur, attack, hold, amp);
  src.connect(filter);
  filter.connect(gain);
  output(gain, pan, wet);
  src.start(t, Math.random() * (NOISE_SECONDS - 0.05));
  src.stop(end + 0.02);
}

// Chaque bruitage reçoit { pan, pitch }.
const effects = {
  // ---------- tirs
  shot_pulse({ pan, pitch }) {     // automatique : sec et court (~110 ms), supportable en rafale
    burst({ dur: 0.03, amp: 0.34, pan, type: 'highpass', from: 2600, wet: true });
    tone({ type: 'sawtooth', freq: 430, to: 120, dur: 0.1, amp: 0.4, pan, pitch, cut: 2800, cutTo: 480, hard: true, wet: true });
    tone({ freq: 170, to: 58, dur: 0.09, amp: 0.5, pitch });
  },
  shot_scatter({ pan, pitch }) {   // gerbe : une déflagration large et un coup sourd (~260 ms)
    burst({ dur: 0.24, amp: 0.68, pan, from: 5200, to: 420, wet: true });
    burst({ dur: 0.08, amp: 0.3, pan, type: 'bandpass', from: 900, q: 1.1 });
    tone({ freq: 150, to: 46, dur: 0.18, amp: 0.7, pitch, hard: true });
  },
  shot_needle({ pan, pitch }) {    // pistolet de précision : un claquement net et serré (~90 ms)
    burst({ dur: 0.028, amp: 0.4, pan, type: 'bandpass', from: 3800, q: 1.2, wet: true });
    tone({ type: 'triangle', freq: 760, to: 300, dur: 0.06, amp: 0.34, pan, pitch, cut: 4200, cutTo: 1200, wet: true });
    tone({ freq: 180, to: 70, dur: 0.07, amp: 0.42, pitch });
  },
  shot_lance({ pan, pitch }) {     // longue portée : détonation, corps métallique, queue qui file (~480 ms)
    burst({ dur: 0.05, amp: 0.5, pan, type: 'highpass', from: 3000, wet: true });
    tone({ type: 'sawtooth', freq: 250, to: 62, dur: 0.34, amp: 0.5, pan, pitch, detune: 14, cut: 3400, cutTo: 280, hard: true, wet: true });
    tone({ freq: 112, to: 38, dur: 0.42, amp: 0.7, pitch, hard: true });
    burst({ dur: 0.46, attack: 0.02, amp: 0.16, pan, type: 'bandpass', from: 2000, to: 480, q: 0.9, wet: true });
  },
  shot_arc({ pan, pitch }) {       // rafale de trois : très court (~70 ms)
    burst({ dur: 0.024, amp: 0.3, pan, type: 'highpass', from: 3400, wet: true });
    tone({ type: 'sawtooth', freq: 520, to: 210, dur: 0.065, amp: 0.34, pan, pitch, cut: 3400, cutTo: 900, wet: true });
    tone({ freq: 190, to: 80, dur: 0.055, amp: 0.32, pitch });
  },
  shot_echo({ pan, pitch }) {      // coup net, puis sa réplique étouffée
    burst({ dur: 0.03, amp: 0.34, pan, type: 'highpass', from: 2400, wet: true });
    tone({ type: 'sawtooth', freq: 380, to: 140, dur: 0.1, amp: 0.4, pan, pitch, cut: 2600, cutTo: 500, hard: true, wet: true });
    tone({ freq: 160, to: 60, dur: 0.09, amp: 0.46, pitch });
    tone({ type: 'sawtooth', freq: 300, to: 130, dur: 0.11, amp: 0.13, pan, pitch, cut: 1100, cutTo: 380, delay: 0.07, wet: true });
  },
  shot_vortex({ pan, pitch }) {    // mitrailleuse : un grain mat (~45 ms), sans traîne
    burst({ dur: 0.036, amp: 0.46, pan, type: 'bandpass', from: 1700, q: 0.9 });
    tone({ type: 'sawtooth', freq: 300, to: 150, dur: 0.045, amp: 0.4, pan, pitch, cut: 2200 });
    tone({ freq: 130, to: 70, dur: 0.045, amp: 0.36, pitch });
  },
  shot_nova({ pan, pitch }) {      // canon lourd : le plus gros son du jeu (~650 ms)
    burst({ dur: 0.05, amp: 0.42, pan, type: 'highpass', from: 2400, wet: true });
    burst({ dur: 0.46, amp: 0.58, pan, from: 3800, to: 120, wet: true });
    tone({ type: 'sawtooth', freq: 180, to: 45, dur: 0.32, amp: 0.4, pan, pitch, detune: 18, cut: 1800, cutTo: 200, hard: true, wet: true });
    tone({ freq: 92, to: 28, dur: 0.62, amp: 0.85, pitch, hard: true });
  },
  enemy_shot({ pan, pitch }) {     // tir adverse : plus loin, plus sourd
    burst({ dur: 0.12, amp: 0.3, pan, type: 'bandpass', from: 1300, to: 500, q: 0.8, wet: true });
    tone({ type: 'sawtooth', freq: 230, to: 90, dur: 0.13, amp: 0.3, pan, pitch, cut: 1200, cutTo: 400, wet: true });
  },

  // ---------- l'arme
  empty() {                        // chargeur vide : un déclic sec
    burst({ dur: 0.026, amp: 0.6, type: 'bandpass', from: 2400, q: 2 });
    tone({ type: 'triangle', freq: 190, to: 120, dur: 0.035, amp: 0.4 });
  },
  reload({ pitch }) {              // chargeur qui sort, charge qui monte, verrou (~520 ms)
    burst({ dur: 0.04, amp: 0.34, type: 'bandpass', from: 1500, q: 1.5 });
    tone({ freq: 140, to: 90, dur: 0.05, amp: 0.3 });
    tone({ type: 'sawtooth', freq: 90, to: 240, dur: 0.34, attack: 0.05, hold: 0.22, amp: 0.13, pitch, cut: 700, cutTo: 1900, delay: 0.07 });
    burst({ dur: 0.036, amp: 0.4, type: 'bandpass', from: 2600, q: 1.6, delay: 0.44 });
    tone({ freq: 160, to: 85, dur: 0.07, amp: 0.38, delay: 0.44 });
  },

  // ---------- touches
  hit({ pan, pitch }) {            // touche : un « tic » mat, pas un bip
    burst({ dur: 0.024, amp: 0.6, pan, type: 'bandpass', from: 2800, q: 1.5 });
    tone({ type: 'triangle', freq: 620, to: 420, dur: 0.05, amp: 0.55, pan, pitch });
  },
  headshot({ pan, pitch }) {       // tête : le même tic, avec un éclat métallique
    burst({ dur: 0.02, amp: 0.45, pan, type: 'highpass', from: 4500 });
    tone({ type: 'triangle', freq: 1180, dur: 0.14, amp: 0.4, pan, pitch });
    tone({ freq: 2844, dur: 0.09, amp: 0.18, pan, pitch });   // partiel non harmonique : du métal, pas une note
    tone({ freq: 250, to: 140, dur: 0.05, amp: 0.45, pitch });
  },
  kill({ pitch }) {                // élimination : un impact lourd, puis une résonance creuse (quinte à vide)
    tone({ freq: 150, to: 48, dur: 0.24, amp: 0.6, pitch, hard: true });
    burst({ dur: 0.18, amp: 0.3, from: 2600, to: 300, wet: true });
    tone({ type: 'triangle', freq: 440, dur: 0.3, amp: 0.15, pitch, delay: 0.03, wet: true });
    tone({ type: 'triangle', freq: 660, dur: 0.24, amp: 0.09, pitch, delay: 0.03, wet: true });
  },
  explode({ pan }) {               // ennemi détruit : souffle, grave, éclats
    burst({ dur: 0.55, amp: 0.66, pan, from: 5000, to: 70, wet: true });
    tone({ freq: 100, to: 28, dur: 0.5, amp: 0.8, hard: true });
    burst({ dur: 0.03, amp: 0.16, pan, type: 'bandpass', from: 2600, q: 2, delay: 0.09, wet: true });
    burst({ dur: 0.03, amp: 0.12, pan, type: 'bandpass', from: 1900, q: 2, delay: 0.17, wet: true });
  },

  // ---------- le joueur
  hurt({ pan, pitch }) {           // touché : un choc sourd
    tone({ freq: 90, to: 40, dur: 0.26, amp: 0.75, pitch, hard: true });
    burst({ dur: 0.16, amp: 0.42, pan, from: 1500, to: 200 });
  },
  death({ pitch }) {               // éliminé : tout s'éteint (~800 ms)
    tone({ type: 'sawtooth', freq: 200, to: 40, dur: 0.8, attack: 0.02, amp: 0.44, pitch, detune: 16, cut: 1600, cutTo: 120, hard: true, wet: true });
    tone({ freq: 82, to: 30, dur: 0.8, amp: 0.5, pitch });
    burst({ dur: 0.6, attack: 0.02, amp: 0.2, from: 900, to: 100, wet: true });
  },
  respawn({ pitch }) {             // retour en jeu : la charge remonte, puis un verrou
    burst({ dur: 0.46, attack: 0.3, amp: 0.22, type: 'bandpass', from: 300, to: 2400, q: 0.9, wet: true });
    tone({ type: 'sawtooth', freq: 60, to: 180, dur: 0.46, attack: 0.3, amp: 0.24, pitch, cut: 400, cutTo: 2200, wet: true });
    burst({ dur: 0.03, amp: 0.3, type: 'highpass', from: 3000, delay: 0.44 });
    tone({ freq: 220, to: 150, dur: 0.12, amp: 0.32, pitch, delay: 0.44 });
  },

  // ---------- gadgets
  shield({ pan, pitch }) {         // bouclier : un champ qui se tend
    tone({ type: 'sawtooth', freq: 110, dur: 0.6, attack: 0.05, hold: 0.25, amp: 0.26, pitch, detune: 12, cut: 320, cutTo: 1900, wet: true });
    burst({ dur: 0.6, attack: 0.08, hold: 0.2, amp: 0.15, pan, type: 'bandpass', from: 2400, to: 5200, q: 1.1, wet: true });
    tone({ freq: 55, dur: 0.5, attack: 0.03, amp: 0.3, pitch });
  },
  overcharge({ pan, pitch }) {     // surcharge : la tension monte et claque
    tone({ type: 'sawtooth', freq: 70, to: 420, dur: 0.6, attack: 0.04, hold: 0.5, amp: 0.3, pan, pitch, detune: 10, cut: 500, cutTo: 3200, hard: true, wet: true });
    burst({ dur: 0.58, attack: 0.4, amp: 0.12, pan, type: 'highpass', from: 1800, to: 4200 });
    burst({ dur: 0.04, amp: 0.34, pan, type: 'highpass', from: 2600, delay: 0.58, wet: true });
  },
  medkit({ pitch }) {              // soin, confirmation : un souffle et une nappe chaude
    tone({ freq: 196, dur: 0.55, attack: 0.08, hold: 0.12, amp: 0.24, pitch, wet: true });
    tone({ freq: 294, dur: 0.5, attack: 0.1, hold: 0.1, amp: 0.16, pitch, delay: 0.04, wet: true });
    burst({ dur: 0.34, attack: 0.03, amp: 0.07, type: 'bandpass', from: 2200, to: 900, q: 0.8 });
  },

  // ---------- la partie
  countdown({ pitch }) {           // décompte : un top grave et étouffé
    burst({ dur: 0.012, amp: 0.2, type: 'bandpass', from: 2000, q: 1.2 });
    tone({ type: 'triangle', freq: 440, dur: 0.1, hold: 0.03, amp: 0.4, pitch, cut: 1800 });
  },
  go({ pitch }) {                  // départ : un impact
    tone({ freq: 110, to: 45, dur: 0.36, amp: 0.7, pitch, hard: true });
    burst({ dur: 0.3, amp: 0.34, from: 3000, to: 300, wet: true });
    tone({ type: 'triangle', freq: 660, dur: 0.24, hold: 0.06, amp: 0.2, pitch, cut: 2400, wet: true });
  },
  wave({ pitch }) {                // nouvelle vague : un cuivre grave qui s'ouvre
    tone({ type: 'sawtooth', freq: 73.4, dur: 0.75, attack: 0.05, hold: 0.25, amp: 0.36, pitch, detune: 14, cut: 300, cutTo: 1500, hard: true, wet: true });
    tone({ type: 'sawtooth', freq: 110, dur: 0.7, attack: 0.07, hold: 0.22, amp: 0.2, pitch, detune: -10, cut: 300, cutTo: 1300, wet: true });
    tone({ freq: 36.7, dur: 0.7, attack: 0.03, amp: 0.5, pitch });
    burst({ dur: 0.5, attack: 0.1, amp: 0.1, from: 900, wet: true });
  },
  boss({ pitch }) {                // boss : deux coups dissonants
    for (const delay of [0, 0.45]) {
      tone({ type: 'sawtooth', freq: 55, dur: 0.42, attack: 0.02, hold: 0.1, amp: 0.36, pitch, cut: 900, cutTo: 160, hard: true, delay, wet: true });
      tone({ type: 'sawtooth', freq: 58.3, dur: 0.42, attack: 0.02, hold: 0.1, amp: 0.3, pitch, cut: 900, cutTo: 160, delay, wet: true });
      tone({ freq: 41, to: 30, dur: 0.4, amp: 0.6, pitch, delay });
      burst({ dur: 0.3, amp: 0.2, from: 1200, to: 150, delay, wet: true });
    }
  },
  alarm({ pan, pitch }) {          // balise : une sirène rauque, deux tons
    [392, 330, 392, 330].forEach((freq, i) => {
      tone({ type: 'sawtooth', freq, dur: 0.11, attack: 0.008, hold: 0.07, amp: 0.3, pan, pitch, detune: 9, cut: 1800, hard: true, delay: i * 0.12 });
    });
  },
  win({ pitch }) {                 // victoire, record, rang : deux accords à vide qui s'ouvrent, sans mélodie
    burst({ dur: 0.22, amp: 0.22, from: 2400, to: 300, wet: true });
    for (const [freq, amp] of [[110, 0.26], [165, 0.2], [220, 0.16]]) {
      tone({ type: 'sawtooth', freq, dur: 0.5, attack: 0.03, hold: 0.2, amp, pitch, detune: 11, cut: 500, cutTo: 2000, wet: true });
    }
    for (const [freq, amp] of [[146.8, 0.28], [220, 0.22], [293.7, 0.18]]) {
      tone({ type: 'sawtooth', freq, dur: 0.95, attack: 0.04, hold: 0.35, amp, pitch, detune: 11, cut: 600, cutTo: 2800, delay: 0.3, wet: true });
    }
    tone({ freq: 55, dur: 0.4, amp: 0.4, pitch });
    tone({ freq: 73.4, dur: 0.9, attack: 0.03, amp: 0.42, pitch, delay: 0.3 });
  },
  lose({ pitch }) {                // fin de partie sans victoire : une nappe qui descend
    tone({ type: 'sawtooth', freq: 110, to: 73.4, glide: 0.6, dur: 0.95, attack: 0.04, hold: 0.25, amp: 0.3, pitch, detune: 13, cut: 1300, cutTo: 220, wet: true });
    tone({ freq: 55, to: 36.7, glide: 0.6, dur: 0.9, attack: 0.03, amp: 0.42, pitch });
    burst({ dur: 0.6, attack: 0.05, amp: 0.09, from: 700, to: 150, wet: true });
  },

  // ---------- interface
  ui({ pan, pitch }) {             // appui : un déclic discret
    burst({ dur: 0.014, amp: 0.3, pan, type: 'bandpass', from: 2200, q: 1.2 });
    tone({ freq: 520, to: 400, dur: 0.035, amp: 0.22, pan, pitch });
  },
};

/** Joue un bruitage par son nom. Nom inconnu ignoré ; ne lève jamais ; muet tant que `unlock` n'a pas été appelé. */
export function play(name, opts = {}) {
  try {
    if (!enabled || !ctx || typeof name !== 'string') return;
    const fn = effects[name];
    if (!fn || !canStart()) return;
    started.push(Date.now());
    const asked = Number(opts.pitch);
    // Sans hauteur demandée, un tir varie de quelques pour cent : une rafale ne sonne pas comme une machine.
    const pitch = Number.isFinite(asked) && asked > 0 ? asked : name.startsWith('shot_') ? 0.97 + Math.random() * 0.06 : 1;
    fn({ pan: opts.pan == null ? undefined : opts.pan, pitch });
  } catch (e) {}
}

export const NAMES = Object.keys(effects);
