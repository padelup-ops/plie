// public/js/sfx.js
// Tiny procedural SFX module for Lumen Clash (AR laser tag).
// Web Audio API only: oscillators, noise, gain envelopes, biquad filters.
// No audio files, no dependencies. No top-level `window` so it imports in Node.

const MAX_VOICES = 12;          // max simultaneous sounds
const VOICE_WINDOW_MS = 100;    // polyphony window
const DEFAULT_VOLUME = 0.6;     // master volume
const NOISE_SECONDS = 1;        // cached white-noise buffer length

let ctx = null;                 // shared AudioContext
let master = null;              // master GainNode
let compressor = null;          // DynamicsCompressorNode -> destination
let noise = null;               // cached 1s white-noise AudioBuffer
let enabled = true;             // master mute
let volume = DEFAULT_VOLUME;    // master volume
const started = [];             // timestamps of recently started voices

function audioCtor() {
  return typeof window === 'undefined'
    ? undefined
    : window.AudioContext || window.webkitAudioContext;
}

function ensureContext() {
  if (ctx) return ctx;
  const Ctor = audioCtor();
  if (!Ctor) return null;
  ctx = new Ctor();
  master = ctx.createGain();
  master.gain.value = volume;
  compressor = ctx.createDynamicsCompressor();
  compressor.threshold.value = -24;
  compressor.knee.value = 12;
  compressor.ratio.value = 12;
  compressor.attack.value = 0.003;
  compressor.release.value = 0.08;
  master.connect(compressor);
  compressor.connect(ctx.destination);
  return ctx;
}

export function unlock() {
  // Call inside a user gesture. Lazily creates and resumes the AudioContext.
  try {
    const c = ensureContext();
    if (c && c.state === 'suspended') c.resume();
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

function registerStart() {
  started.push(Date.now());
}

function cacheNoise() {
  if (noise) return noise;
  if (!ctx) return null;
  const rate = ctx.sampleRate;
  const len = Math.max(1, Math.floor(rate * NOISE_SECONDS));
  const buf = ctx.createBuffer(1, len, rate);
  const data = buf.getChannelData(0);
  for (let i = 0; i < len; i++) data[i] = Math.random() * 2 - 1;
  noise = buf;
  return buf;
}

function panNode(pan) {
  // StereoPannerNode is unavailable on older Safari; feature-detect first.
  if (pan == null || pan === 0 || typeof StereoPannerNode === 'undefined') return null;
  const p = new StereoPannerNode(ctx, { pan: Math.max(-1, Math.min(1, pan)) });
  return p;
}

function pitchOf(opts) {
  const p = Number(opts.pitch);
  return Number.isFinite(p) && p > 0 ? p : 1;
}

function panOf(opts) {
  return opts.pan == null ? undefined : opts.pan;
}

// One oscillator with a fast attack then linear release to zero.
function tone({ type = 'sine', freq = 440, glideTo, dur = 0.1, attack = 0.01,
                pan, amp = 1, pitch = 1, delay = 0 } = {}) {
  const t = ctx.currentTime + delay;
  const end = t + dur;
  const o = ctx.createOscillator();
  o.type = type;
  o.frequency.setValueAtTime(freq * pitch, t);
  if (glideTo) o.frequency.exponentialRampToValueAtTime(glideTo * pitch, end);
  const g = ctx.createGain();
  g.gain.setValueAtTime(0.001, t);
  g.gain.exponentialRampToValueAtTime(amp, t + attack);
  g.gain.linearRampToValueAtTime(0, end);
  o.connect(g);
  const p = panNode(pan);
  const out = p ? (g.connect(p), p) : g;
  out.connect(master);
  o.start(t);
  o.stop(end);
}

// A slice of the cached white-noise buffer through a gain envelope (optional filter).
function noiseBurst({ dur = 0.2, attack = 0.01, pan, amp = 1, filt, delay = 0 } = {}) {
  const t = ctx.currentTime + delay;
  const end = t + dur;
  const buf = cacheNoise();
  if (!buf) return;
  const src = ctx.createBufferSource();
  src.buffer = buf;
  src.loop = true;
  let node = src;
  if (filt) {
    const f = ctx.createBiquadFilter();
    f.type = filt.type || 'lowpass';
    const from = Number.isFinite(filt.from) ? filt.from : 400;
    f.frequency.setValueAtTime(from, t);
    if (Number.isFinite(filt.to)) f.frequency.exponentialRampToValueAtTime(filt.to, end);
    src.connect(f);
    node = f;
  }
  const g = ctx.createGain();
  g.gain.setValueAtTime(0.001, t);
  g.gain.exponentialRampToValueAtTime(amp, t + attack);
  g.gain.linearRampToValueAtTime(0, end);
  node.connect(g);
  const p = panNode(pan);
  const out = p ? (g.connect(p), p) : g;
  out.connect(master);
  src.start(t, 0, dur);
  src.stop(end);
}

const effects = {
  shot_pulse(opts) {       // short bright laser zap, descending pitch (~120 ms)
    const p = pitchOf(opts);
    tone({ type: 'square', freq: 900, glideTo: 200, dur: 0.12, attack: 0.004, amp: 0.5, pan: panOf(opts), pitch: p });
  },
  shot_lance(opts) {       // heavy charged beam shot, deep + high layer (~350 ms)
    const p = pitchOf(opts);
    tone({ type: 'sine', freq: 130, glideTo: 50, dur: 0.35, attack: 0.02, amp: 0.45, pitch: p });
    tone({ type: 'square', freq: 1600, glideTo: 350, dur: 0.30, attack: 0.01, amp: 0.3, pan: panOf(opts), pitch: p, delay: 0.02 });
  },
  shot_scatter(opts) {     // noisy burst blast (~200 ms)
    const p = pitchOf(opts);
    noiseBurst({ dur: 0.20, attack: 0.008, amp: 0.5, pan: panOf(opts), filt: { type: 'lowpass', from: 3000, to: 400 } });
    tone({ type: 'sine', freq: 180 * p, dur: 0.12, attack: 0.02, amp: 0.25, delay: 0.03 });
  },
  shot_arc(opts) {         // quick thin zap (~80 ms)
    const p = pitchOf(opts);
    tone({ type: 'sawtooth', freq: 1100, glideTo: 700, dur: 0.08, attack: 0.002, amp: 0.4, pan: panOf(opts), pitch: p });
  },
  shot_needle(opts) {      // tir sec et aigu (~70 ms)
    const p = pitchOf(opts);
    tone({ type: 'triangle', freq: 1900, glideTo: 900, dur: 0.07, attack: 0.002, amp: 0.45, pan: panOf(opts), pitch: p });
    noiseBurst({ dur: 0.03, attack: 0.001, amp: 0.12, pan: panOf(opts), filt: { type: 'highpass', from: 5000, to: 3000 } });
  },
  shot_echo(opts) {        // coup net suivi de son écho
    const p = pitchOf(opts);
    tone({ type: 'square', freq: 700, glideTo: 260, dur: 0.1, attack: 0.003, amp: 0.42, pan: panOf(opts), pitch: p });
    tone({ type: 'sine', freq: 520, glideTo: 240, dur: 0.14, attack: 0.01, amp: 0.14, pan: panOf(opts), pitch: p, delay: 0.07 });
  },
  shot_vortex(opts) {      // rafale très courte et grave (~45 ms)
    const p = pitchOf(opts);
    tone({ type: 'sawtooth', freq: 520, glideTo: 300, dur: 0.045, attack: 0.001, amp: 0.3, pan: panOf(opts), pitch: p });
    noiseBurst({ dur: 0.035, attack: 0.001, amp: 0.16, pan: panOf(opts), filt: { type: 'bandpass', from: 2200, to: 1200 } });
  },
  shot_nova(opts) {        // détonation lourde (~500 ms)
    const p = pitchOf(opts);
    tone({ type: 'sine', freq: 95, glideTo: 34, dur: 0.5, attack: 0.01, amp: 0.6, pitch: p });
    noiseBurst({ dur: 0.32, attack: 0.005, amp: 0.45, pan: panOf(opts), filt: { type: 'lowpass', from: 2400, to: 200 } });
    tone({ type: 'square', freq: 420, glideTo: 90, dur: 0.22, attack: 0.004, amp: 0.22, pan: panOf(opts), pitch: p, delay: 0.01 });
  },
  empty(opts) {            // dry click, out of ammo
    noiseBurst({ dur: 0.04, attack: 0.001, amp: 0.25 });
  },
  reload(opts) {           // two-part mechanical/energy recharge, rising (~500 ms)
    const p = pitchOf(opts);
    [90, 130, 190, 270, 380].forEach((f, i) => {
      tone({ type: 'sine', freq: f, dur: 0.16, attack: 0.02, amp: 0.22, pitch: p, delay: i * 0.095 });
    });
  },
  hit(opts) {              // confirmation tick, short high satisfying
    const p = pitchOf(opts);
    tone({ type: 'sine', freq: 1300, dur: 0.07, attack: 0.004, amp: 0.5, pan: panOf(opts), pitch: p });
  },
  headshot(opts) {         // brighter, two-note
    const p = pitchOf(opts);
    tone({ type: 'sine', freq: 1500, dur: 0.09, attack: 0.003, amp: 0.5, pan: panOf(opts), pitch: p });
    tone({ type: 'sine', freq: 2300, dur: 0.09, attack: 0.003, amp: 0.5, pan: panOf(opts), pitch: p, delay: 0.05 });
  },
  kill(opts) {             // short rising triumphant arpeggio (3 notes)
    const p = pitchOf(opts);
    [523, 659, 784].forEach((f, i) => {
      tone({ type: 'sine', freq: f, dur: 0.15, attack: 0.01, amp: 0.35, pitch: p, delay: i * 0.085 });
    });
  },
  hurt(opts) {             // low thud + distortion when taking damage
    const p = pitchOf(opts);
    tone({ type: 'sine', freq: 70, dur: 0.28, attack: 0.02, amp: 0.6, pitch: p });
    noiseBurst({ dur: 0.14, attack: 0.008, amp: 0.35 });
  },
  death(opts) {            // descending power-down (~700 ms)
    const p = pitchOf(opts);
    tone({ type: 'sawtooth', freq: 280, glideTo: 50, dur: 0.7, attack: 0.05, amp: 0.5, pitch: p });
    tone({ type: 'sine', freq: 90, glideTo: 35, dur: 0.7, attack: 0.05, amp: 0.3, pitch: p, delay: 0.05 });
  },
  respawn(opts) {          // ascending power-up (~500 ms)
    const p = pitchOf(opts);
    [200, 300, 450, 600].forEach((f, i) => {
      tone({ type: 'sine', freq: f, dur: 0.2, attack: 0.02, amp: 0.3, pitch: p, delay: i * 0.1 });
    });
  },
  shield(opts) {           // shimmering whoosh
    const p = pitchOf(opts);
    noiseBurst({ dur: 0.7, attack: 0.06, amp: 0.35, pan: panOf(opts), filt: { type: 'highpass', from: 700, to: 7000 } });
    tone({ type: 'sine', freq: 1700, dur: 0.7, attack: 0.06, amp: 0.14, pitch: p });
    tone({ type: 'sine', freq: 2550, dur: 0.7, attack: 0.06, amp: 0.1, pitch: p, delay: 0.03, pan: panOf(opts) });
  },
  overcharge(opts) {       // rising buzz
    const p = pitchOf(opts);
    tone({ type: 'sawtooth', freq: 120, glideTo: 1100, dur: 0.6, attack: 0.02, amp: 0.4, pan: panOf(opts), pitch: p });
  },
  medkit(opts) {           // soft two-note chime
    const p = pitchOf(opts);
    tone({ type: 'sine', freq: 523, dur: 0.32, attack: 0.06, amp: 0.28, pitch: p });
    tone({ type: 'sine', freq: 784, dur: 0.4, attack: 0.06, amp: 0.28, pitch: p, delay: 0.13 });
  },
  countdown(opts) {        // single beep
    const p = pitchOf(opts);
    tone({ type: 'sine', freq: 880, dur: 0.15, attack: 0.01, amp: 0.4, pan: panOf(opts), pitch: p });
  },
  go(opts) {               // higher, longer beep
    const p = pitchOf(opts);
    tone({ type: 'sine', freq: 1320, dur: 0.35, attack: 0.01, amp: 0.5, pan: panOf(opts), pitch: p });
  },
  wave(opts) {             // short fanfare for a new wave
    const p = pitchOf(opts);
    [523, 659, 784, 1047].forEach((f, i) => {
      tone({ type: 'sine', freq: f, dur: 0.2, attack: 0.02, amp: 0.3, pitch: p, delay: i * 0.075 });
    });
  },
  boss(opts) {             // ominous low alarm (2 pulses)
    const p = pitchOf(opts);
    [60, 60].forEach((f, i) => {
      tone({ type: 'sawtooth', freq: f, dur: 0.28, attack: 0.06, amp: 0.6, pitch: p, delay: i * 0.4 });
    });
  },
  enemy_shot(opts) {       // distant enemy zap, softer lower
    const p = pitchOf(opts);
    tone({ type: 'square', freq: 280, glideTo: 110, dur: 0.15, attack: 0.01, amp: 0.22, pan: panOf(opts), pitch: p });
  },
  explode(opts) {          // enemy destroyed: noise burst with falling filter
    noiseBurst({ dur: 0.5, attack: 0.008, amp: 0.6, filt: { type: 'lowpass', from: 4500, to: 60 } });
  },
  ui(opts) {               // subtle UI tap
    const p = pitchOf(opts);
    tone({ type: 'sine', freq: 1700, dur: 0.04, attack: 0.002, amp: 0.16, pan: panOf(opts), pitch: p });
  },
  win(opts) {              // cheerful 4-note jingle
    const p = pitchOf(opts);
    [523, 659, 784, 1047].forEach((f, i) => {
      tone({ type: 'sine', freq: f, dur: 0.24, attack: 0.02, amp: 0.3, pitch: p, delay: i * 0.14 });
    });
  },
  lose(opts) {             // sad 3-note descending jingle
    const p = pitchOf(opts);
    [698, 523, 349].forEach((f, i) => {
      tone({ type: 'sine', freq: f, dur: 0.32, attack: 0.02, amp: 0.3, pitch: p, delay: i * 0.16 });
    });
  },
  alarm(opts) {            // sentinel alert, two alternating tones (~400 ms)
    const p = pitchOf(opts);
    [900, 700, 900, 700].forEach((f, i) => {
      tone({ type: 'square', freq: f, dur: 0.095, attack: 0.004, amp: 0.45, pan: panOf(opts), pitch: p, delay: i * 0.105 });
    });
  },
};

export function play(name, opts = {}) {
  // Plays a named effect. Unknown names ignored. Never throws. No-op if never unlocked.
  try {
    if (!enabled || !ctx) return;
    if (typeof name !== 'string') return;
    const fn = effects[name];
    if (!fn) return;
    if (!canStart()) return;
    registerStart();
    fn(opts);
  } catch (e) {}
}
