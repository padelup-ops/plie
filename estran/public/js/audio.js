// Tous les sons sont fabriqués ici : la mer, les cordes pincées, la cloche, la baleine.

// Un mode par chapitre, en demi-tons à partir de la tonique.
const MODES = [
  { root: 50, notes: [0, 2, 5, 7, 9, 12, 14, 17, 19, 21, 24] }, // ré, pentatonique claire
  { root: 45, notes: [0, 2, 3, 7, 8, 12, 14, 15, 19, 20, 24] }, // la, hirajoshi
  { root: 47, notes: [0, 3, 5, 7, 10, 12, 15, 17, 19, 22, 24] }, // si, mineure
  { root: 52, notes: [0, 2, 4, 7, 11, 12, 14, 16, 19, 23, 24] }, // mi, majeure rêveuse
  { root: 43, notes: [0, 2, 3, 5, 7, 9, 12, 14, 15, 19, 24] }, // sol, dorienne
];
const hz = (m) => 440 * 2 ** ((m - 69) / 12);

export class Sound {
  constructor() {
    this.ctx = null;
    this.on = true;
    this.music = true;
    this.mode = MODES[0];
    this.step = 5;
    this.next = 0;
    this.calm = 1;
  }

  /** À appeler depuis un geste : les navigateurs n'autorisent le son qu'à ce moment. */
  wake() {
    if (!this.ctx) {
      const AC = window.AudioContext || window.webkitAudioContext;
      if (!AC) return;
      try { this.build(new AC()); } catch { this.ctx = null; return; }
    }
    if (this.ctx.state !== 'running') this.ctx.resume().catch(() => {});
  }

  build(ctx) {
    this.ctx = ctx;
    const g = (v, to) => { const n = ctx.createGain(); n.gain.value = v; if (to) n.connect(to); return n; };
    const comp = ctx.createDynamicsCompressor();
    comp.threshold.value = -14; comp.ratio.value = 4;
    comp.connect(ctx.destination);
    this.master = g(this.on ? 0.8 : 0, comp);
    // Réverbération : une grotte, faite de bruit qui s'éteint
    const len = Math.floor(ctx.sampleRate * 2.8);
    const ir = ctx.createBuffer(2, len, ctx.sampleRate);
    for (let c = 0; c < 2; c++) { const d = ir.getChannelData(c); let lp = 0; for (let i = 0; i < len; i++) { const t = i / len; lp += (Math.random() * 2 - 1 - lp) * (0.6 - 0.45 * t); d[i] = lp * (1 - t) ** 3.2; } }
    this.room = ctx.createConvolver(); this.room.buffer = ir;
    this.room.connect(g(0.5, this.master));
    this.fx = g(0.8, this.master); this.fx.connect(g(0.5, this.room));
    this.mus = g(this.music ? 0.75 : 0, this.master); this.mus.connect(g(0.8, this.room));

    // La mer : un bruit brun filtré, dont l'ouverture suit la force des courants
    const nl = ctx.sampleRate * 5;
    const nb = ctx.createBuffer(2, nl, ctx.sampleRate);
    for (let c = 0; c < 2; c++) { const d = nb.getChannelData(c); let b = 0; for (let i = 0; i < nl; i++) { b = (b + 0.03 * (Math.random() * 2 - 1)) / 1.03; d[i] = b * 9; } const x = 4000; for (let i = 0; i < x; i++) { const t = i / x; d[i] = d[i] * t + d[nl - x + i] * (1 - t); } }
    this.noise = nb;
    const src = ctx.createBufferSource(); src.buffer = nb; src.loop = true; src.loopEnd = 5 - 4000 / ctx.sampleRate;
    this.seaLP = ctx.createBiquadFilter(); this.seaLP.type = 'lowpass'; this.seaLP.frequency.value = 380;
    this.seaPan = ctx.createStereoPanner ? ctx.createStereoPanner() : g(1);
    this.sea = g(0, this.master);
    // Les infra-graves ne s'entendent pas, mais ils mangent la place du reste.
    const cut = ctx.createBiquadFilter(); cut.type = 'highpass'; cut.frequency.value = 120; cut.Q.value = 0.5;
    src.connect(cut); cut.connect(this.seaLP); this.seaLP.connect(this.seaPan); this.seaPan.connect(this.sea); src.start();
    const hiss = ctx.createBiquadFilter(); hiss.type = 'highpass'; hiss.frequency.value = 1500;
    this.foam = g(0, this.sea); src.connect(hiss); hiss.connect(this.foam);

    // La lune : une nappe tenue
    this.padLP = ctx.createBiquadFilter(); this.padLP.type = 'lowpass'; this.padLP.frequency.value = 300; this.padLP.Q.value = 1.5;
    this.pad = g(0, this.mus); this.padLP.connect(this.pad);
    this.padOsc = [0, 7, 12, 19].map((iv, i) => { const o = ctx.createOscillator(); o.type = i % 2 ? 'triangle' : 'sawtooth'; o.detune.value = (i - 1.5) * 5; o.connect(g([0.16, 0.12, 0.08, 0.05][i], this.padLP)); o.start(); return { o, iv }; });
    this.setChapter(this.ch || 0);
    this.next = ctx.currentTime + 0.4;
  }

  setChapter(c) {
    this.ch = c;
    this.mode = MODES[c % MODES.length];
    if (this.ctx) for (const { o, iv } of this.padOsc) o.frequency.setTargetAtTime(hz(this.mode.root - 12 + iv), this.ctx.currentTime, 0.6);
  }

  setOn(v) { this.on = v; if (this.ctx) this.master.gain.setTargetAtTime(v ? 0.8 : 0, this.ctx.currentTime, 0.08); }
  setMusic(v) { this.music = v; if (this.ctx) this.mus.gain.setTargetAtTime(v ? 0.75 : 0, this.ctx.currentTime, 0.2); }
  hush(v) { if (this.ctx) (v ? this.ctx.suspend() : this.ctx.resume()).catch(() => {}); }

  /** Appelé à chaque image. energy : agitation de l'eau, moon : force, pan : -1..1. */
  update(energy, moon, pan) {
    const { ctx } = this;
    if (!ctx || ctx.state !== 'running') return;
    const t = ctx.currentTime;
    this.sea.gain.setTargetAtTime(0.2 + Math.min(0.5, energy * 0.5), t, 0.25);
    this.seaLP.frequency.setTargetAtTime(300 + Math.min(1500, energy * 1300), t, 0.2);
    this.foam.gain.setTargetAtTime(Math.min(0.5, energy * energy * 0.35), t, 0.2);
    if (this.seaPan.pan) this.seaPan.pan.setTargetAtTime(pan * 0.5, t, 0.3);
    this.pad.gain.setTargetAtTime(0.05 + 0.2 * moon, t, 0.5);
    this.padLP.frequency.setTargetAtTime(220 + 900 * moon * moon, t, 0.4);
    if (!this.music) { this.next = Math.max(this.next, t + 0.3); return; }
    if (this.next < t - 1) this.next = t + 0.1;
    while (this.next < t + 0.25) {
      // Une promenade sur la gamme : des silences, de petits pas, parfois un accord.
      if (Math.random() < 0.62) {
        this.step += Math.round((Math.random() * 2 - 1) * 2.4);
        this.step = Math.max(0, Math.min(this.mode.notes.length - 1, this.step));
        const v = 0.14 + Math.random() * 0.12;
        this.pluck(this.mode.root + 12 + this.mode.notes[this.step], this.next, v, this.mus);
        if (Math.random() < 0.2) this.pluck(this.mode.root + this.mode.notes[Math.max(0, this.step - 4)], this.next + 0.05, v * 0.8, this.mus);
      }
      if (Math.random() < 0.13) this.pluck(this.mode.root - 12, this.next, 0.22, this.mus);
      this.next += [0.55, 0.55, 1.1, 1.1, 1.65][Math.floor(Math.random() * 5)] * (1.15 - 0.35 * moon);
    }
  }

  /** Corde pincée (Karplus-Strong), gravée une fois par hauteur puis rejouée. */
  pluck(midi, when, vol, out = this.fx) {
    const { ctx } = this;
    if (!ctx) return;
    this.strings ||= new Map();
    let b = this.strings.get(midi);
    const N = Math.floor(ctx.sampleRate / hz(midi));
    if (!b) {
      const sr = ctx.sampleRate; const n = Math.floor(sr * 2.2);
      b = ctx.createBuffer(1, n, sr);
      const d = b.getChannelData(0); const line = new Float32Array(N);
      let lp = 0; for (let i = 0; i < N; i++) { lp += (Math.random() * 2 - 1 - lp) * 0.55; line[i] = lp; }
      let k = 0; const damp = 0.996 - Math.min(0.006, midi / 20000);
      for (let i = 0; i < n; i++) { const j = (k + 1) % N; d[i] = line[k]; line[k] = damp * 0.5 * (line[k] + line[j]); k = j; }
      let m = 0; for (let i = 0; i < n; i++) m = Math.max(m, Math.abs(d[i]));
      for (let i = 0; i < n; i++) d[i] *= (0.9 / m) * Math.min(1, (n - i) / (sr * 0.3));
      this.strings.set(midi, b);
    }
    const s = ctx.createBufferSource(); s.buffer = b;
    s.playbackRate.value = (hz(midi) * (N + 0.5)) / ctx.sampleRate; // la corde n'a qu'un nombre entier d'échantillons : on la réaccorde
    const g = ctx.createGain(); g.gain.value = vol;
    s.connect(g); g.connect(out); s.start(Math.max(when, ctx.currentTime));
  }

  tone(f, when, dur, vol, type = 'sine', to = this.fx, slide = 0) {
    const { ctx } = this;
    const o = ctx.createOscillator(); const g = ctx.createGain();
    o.type = type; o.frequency.setValueAtTime(f, when);
    if (slide) o.frequency.exponentialRampToValueAtTime(f * slide, when + dur);
    g.gain.setValueAtTime(0, when); g.gain.linearRampToValueAtTime(vol, when + 0.008); g.gain.exponentialRampToValueAtTime(0.0001, when + dur);
    o.connect(g); g.connect(to); o.start(when); o.stop(when + dur + 0.05);
    return o;
  }

  burst(when, dur, f, q, vol) {
    const { ctx } = this;
    const s = ctx.createBufferSource(); s.buffer = this.noise;
    const b = ctx.createBiquadFilter(); b.type = 'bandpass'; b.frequency.value = f; b.Q.value = q;
    const g = ctx.createGain(); g.gain.setValueAtTime(vol, when); g.gain.exponentialRampToValueAtTime(0.001, when + dur);
    s.connect(b); b.connect(g); g.connect(this.fx); s.start(when, Math.random() * 3); s.stop(when + dur);
  }

  play(name, a = 0) {
    if (!this.ctx || !this.on || this.ctx.state !== 'running') return;
    const t = this.ctx.currentTime;
    const m = this.mode;
    if (name === 'star') {
      const base = m.root + 24;
      [0, 4, 7].forEach((k, i) => this.pluck(base + m.notes[Math.min(10, k > 5 ? 5 : k) + 0] + (a - 1) * 2, t + i * 0.07, 0.4));
      this.tone(hz(base + 12 + m.notes[Math.min(5, a + 1)]), t + 0.12, 1.1, 0.07);
    } else if (name === 'bell') {
      for (const [r, v, d] of [[1, 0.2, 3.5], [2.02, 0.12, 2.6], [2.74, 0.1, 1.9], [5.4, 0.05, 1.1], [8.1, 0.03, 0.6]]) { this.tone(392 * r, t, d, v); this.tone(392 * r * 1.003, t + 0.62, d, v * 0.7); }
    } else if (name === 'bump') {
      const v = Math.min(0.5, 0.12 + a * 0.08);
      this.tone(120, t, 0.16, v, 'triangle', this.fx, 0.5); this.burst(t, 0.09, 700, 2, v * 1.2);
    } else if (name === 'home') {
      [0, 2, 3, 5, 7].forEach((k, i) => this.pluck(m.root + 12 + m.notes[k], t + i * 0.11, 0.42));
      this.tone(hz(m.root), t + 0.1, 2.6, 0.12, 'triangle');
    } else if (name === 'dawn') {
      [5, 3, 1, 0].forEach((k, i) => this.pluck(m.root + 12 + m.notes[k], t + i * 0.28, 0.34));
    } else if (name === 'castle') {
      this.burst(t, 0.9, 500, 0.7, 0.9); this.burst(t + 0.12, 1.2, 260, 0.8, 0.8);
      [3, 2, 0].forEach((k, i) => this.pluck(m.root + m.notes[k], t + 0.25 + i * 0.22, 0.32));
    } else if (name === 'whale') {
      const o = this.tone(210 + a * 60, t, 2.6, 0.13, 'sine', this.room, 0.55);
      const l = this.ctx.createOscillator(); const lg = this.ctx.createGain(); l.frequency.value = 5; lg.gain.value = 9; l.connect(lg); lg.connect(o.frequency); l.start(t); l.stop(t + 2.6);
      this.tone(420 + a * 90, t + 1.5, 1.8, 0.05, 'sine', this.room, 1.5);
    } else if (name === 'tick') {
      this.tone(880, t, 0.06, 0.09, 'triangle'); this.burst(t, 0.03, 2400, 3, 0.2);
    } else if (name === 'stamp') {
      this.tone(90, t, 0.22, 0.4, 'sine', this.fx, 0.5); this.burst(t, 0.07, 900, 1, 0.5);
    }
  }
}
