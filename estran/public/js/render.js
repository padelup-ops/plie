// Le graveur : transforme l'état de la simulation en image.

import { DX, MOON } from './sim.js';
import { PALETTES, DAWN } from './palettes.js';
import { buildAtlas } from './sprites.js';
import { rng } from './solver.js';
import { QUAD_VS, SKY_FS, SEA_FS, SPRITE_VS, SPRITE_FS, WEATHER_FS } from './shaders.js';

const HORIZON = 3.25;
const lerp = (a, b, t) => a + (b - a) * t;
const clamp = (v, a, b) => Math.min(b, Math.max(a, v));

function program(gl, vs, fs) {
  const p = gl.createProgram();
  for (const [type, src] of [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs]]) {
    const s = gl.createShader(type);
    gl.shaderSource(s, src);
    gl.compileShader(s);
    if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s));
    gl.attachShader(p, s);
  }
  gl.linkProgram(p);
  if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(p));
  const u = {};
  const n = gl.getProgramParameter(p, gl.ACTIVE_UNIFORMS);
  for (let i = 0; i < n; i++) { const name = gl.getActiveUniform(p, i).name; u[name] = gl.getUniformLocation(p, name); }
  return { p, u };
}

/** Bruit répétable : papier (R), nuages doux (G), fil du bois (B), hasard pur (A). */
function noiseTile() {
  const S = 256;
  const r = rng(1897);
  const octave = (cx, cy) => {
    const g = Float32Array.from({ length: cx * cy }, () => r());
    return (x, y) => {
      const u = (x / S) * cx; const v = (y / S) * cy;
      const i = Math.floor(u); const j = Math.floor(v);
      const s = (t) => t * t * (3 - 2 * t);
      const fu = s(u - i); const fv = s(v - j);
      const at = (a, b) => g[(b % cy) * cx + (a % cx)];
      return lerp(lerp(at(i, j), at(i + 1, j), fu), lerp(at(i, j + 1), at(i + 1, j + 1), fu), fv);
    };
  };
  const smooth = [octave(8, 8), octave(16, 16), octave(32, 32), octave(64, 64)];
  const wood = [octave(3, 24), octave(5, 64), octave(8, 128)];
  const fibre = [octave(128, 128), octave(40, 160)];
  const out = new Uint8Array(S * S * 4);
  const cl = (v) => clamp(Math.round(v * 255), 0, 255);
  for (let y = 0; y < S; y++) for (let x = 0; x < S; x++) {
    const k = (y * S + x) * 4;
    const w = r();
    out[k] = cl(0.4 * r() + 0.35 * fibre[0](x, y) + 0.25 * fibre[1](x, y));
    out[k + 1] = cl(0.5 + 1.15 * (0.5 * smooth[0](x, y) + 0.27 * smooth[1](x, y) + 0.15 * smooth[2](x, y) + 0.08 * smooth[3](x, y) - 0.5));
    out[k + 2] = cl(0.4 * wood[0](x, y) + 0.35 * wood[1](x, y) + 0.25 * wood[2](x, y));
    out[k + 3] = cl(w);
  }
  return { S, out };
}

export class Renderer {
  constructor(canvas) {
    this.canvas = canvas;
    const gl = canvas.getContext('webgl2', { alpha: false, antialias: true, powerPreference: 'high-performance' });
    if (!gl) throw new Error('webgl2');
    this.gl = gl;
    this.quality = 1;
    this.still = false; // mouvement réduit
    this.setup();
    canvas.addEventListener('webglcontextlost', (e) => { e.preventDefault(); this.lost = true; });
    canvas.addEventListener('webglcontextrestored', () => { this.lost = false; this.setup(); this.resize(); if (this.level) this.load(this.level, this.pal, this.phase); });
  }

  setup() {
    const { gl } = this;
    this.sky = program(gl, QUAD_VS, SKY_FS);
    this.sea = program(gl, QUAD_VS, SEA_FS);
    this.spr = program(gl, SPRITE_VS, SPRITE_FS);
    this.wea = program(gl, QUAD_VS, WEATHER_FS);
    this.quad = gl.createVertexArray();
    gl.bindVertexArray(this.quad);
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([0, 0, 1, 0, 0, 1, 1, 1]), gl.STATIC_DRAW);
    for (const pr of [this.sky, this.sea, this.wea]) {
      const l = gl.getAttribLocation(pr.p, 'p');
      gl.enableVertexAttribArray(l);
      gl.vertexAttribPointer(l, 2, gl.FLOAT, false, 0, 0);
    }
    this.vbo = gl.createBuffer();
    this.svao = gl.createVertexArray();
    gl.bindVertexArray(this.svao);
    gl.bindBuffer(gl.ARRAY_BUFFER, this.vbo);
    this.verts = new Float32Array(6 * 8 * 900);
    gl.bufferData(gl.ARRAY_BUFFER, this.verts.byteLength, gl.DYNAMIC_DRAW);
    [['aPos', 2, 0], ['aUv', 2, 8], ['aCol', 4, 16]].forEach(([n, c, o]) => {
      const l = gl.getAttribLocation(this.spr.p, n);
      gl.enableVertexAttribArray(l);
      gl.vertexAttribPointer(l, c, gl.FLOAT, false, 32, o);
    });
    gl.bindVertexArray(null);
    const { S, out } = noiseTile();
    this.noise = this.texture(gl.REPEAT, gl.LINEAR_MIPMAP_LINEAR);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, S, S, 0, gl.RGBA, gl.UNSIGNED_BYTE, out);
    gl.generateMipmap(gl.TEXTURE_2D);
    this.data = this.texture(gl.CLAMP_TO_EDGE, gl.NEAREST);
    this.atlasTex = this.texture(gl.CLAMP_TO_EDGE, gl.LINEAR);
    gl.disable(gl.DEPTH_TEST);
  }

  texture(wrap, min) {
    const { gl } = this;
    const t = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, t);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, wrap);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, wrap);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, min);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, min === gl.NEAREST ? gl.NEAREST : gl.LINEAR);
    return t;
  }

  /** Cadre la scène : le monde entier en largeur, et la hauteur qu'il reste pour le ciel. */
  resize() {
    const r = this.canvas.getBoundingClientRect();
    const W = Math.max(1, r.width);
    const H = Math.max(1, r.height);
    const dpr = Math.min(window.devicePixelRatio || 1, 2) * this.quality;
    this.canvas.width = Math.round(W * dpr);
    this.canvas.height = Math.round(H * dpr);
    const w = this.level ? this.level.w : 16;
    const need = 10.6;
    // En hauteur, on rogne un peu les falaises pour agrandir la scène.
    const trim = H > W ? 0.55 : 0;
    const foot = this.foot || 0; // pixels cachés en bas par une barre
    const s = Math.min(W / (w - trim * 2), (H - foot) / need);
    const tall = (H - foot) / s;
    // À l'accueil, la scène remonte pour laisser la place aux boutons.
    const y0 = this.raised ? Math.min(-0.75, 3 - tall * 0.56) : -0.75 - Math.min((tall - need) * 0.3, 6.5);
    const top = y0 + tall;
    const low = 7.1;
    const high = Math.min(top - 1.35, low + 9);
    const old = this.view;
    this.view = { W, H, dpr, s, x0: (w - W / s) / 2, y0: y0 - foot / s, top, low, high, R: clamp(0.62 + (high - low) * 0.075, 0.7, 1.35) };
    if (this.level && (!old || Math.abs(old.s * old.dpr - s * dpr) > 0.5 || Math.abs(old.high - high) > 0.2)) this.paint();
  }

  toWorld(cx, cy) {
    const r = this.canvas.getBoundingClientRect();
    const v = this.view;
    return [v.x0 + (cx - r.left) / v.s, v.y0 + (r.height - (cy - r.top)) / v.s];
  }

  toScreen(x, y) {
    const v = this.view;
    return [(x - v.x0) * v.s, v.H - (y - v.y0) * v.s];
  }

  /** Force de la lune <-> hauteur dans le ciel. */
  strengthAt(y) { return clamp((this.view.high - y) / (this.view.high - this.view.low), 0, 1); }
  heightAt(s) { return lerp(this.view.high, this.view.low, s); }

  load(level, pal, phase = null) {
    this.level = level;
    this.pal = pal;
    this.phase = phase;
    this.view = null;
    this.resize();
    this.paint();
    const n = Math.round(level.w / DX);
    this.n = n;
    this.foam = new Float32Array(n);
    this.tmp = new Float32Array(n);
    this.wet = new Float32Array(n);
    this.da = new Float32Array(n);
    this.db = new Float32Array(n);
    this.buf = new Float32Array(n * 2 * 4);
    this.parts = [];
    this.flights = [];
    this.flash = [];
    this.clock = 0;
    this.first = true;
    this.decor = null;
    const { gl } = this;
    gl.bindTexture(gl.TEXTURE_2D, this.data);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA32F, n, 2, 0, gl.RGBA, gl.FLOAT, null);
  }

  paint() {
    const { gl } = this;
    const v = this.view;
    const max = Math.min(4096, gl.getParameter(gl.MAX_TEXTURE_SIZE));
    const at = buildAtlas(PALETTES[this.pal], this.level, Math.max(24, v.s * v.dpr), max, v.high - v.low);
    this.map = at.map;
    gl.bindTexture(gl.TEXTURE_2D, this.atlasTex);
    gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, true);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, at.canvas);
    gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, false);
  }

  /** Petit décor posé sur les hauteurs : phare, maison, pins, menhirs. */
  dress(sim) {
    const L = this.level;
    const seed = L.seed || [...L.id].reduce((a, c) => a * 31 + c.charCodeAt(0), 7);
    const r = rng(seed);
    this.seed = (Math.abs(seed) % 97) * 0.37;
    const out = [];
    const { x0, W, s } = this.view;
    const x1 = x0 + W / s;
    const g = (x) => sim.groundAt(clamp(x, 0, L.w));
    const slope = (x) => Math.abs(g(x + 0.3) - g(x - 0.3)) / 0.6;
    const left = g(0) > 4; const right = g(L.w) > 4;
    const big = ['phare', 'maison', 'chapelle', 'pin', 'menhir'];
    const put = (name, x, k = 1) => { if (x > x0 - 1 && x < x1 + 1) out.push({ name, x, y: g(x) - 0.12, s: k, flip: r() < 0.5 ? -1 : 1 }); };
    const main = big[Math.floor(r() * 3)];
    const second = big[1 + Math.floor(r() * 4)];
    const a = left ? -0.05 : null; const b = right ? L.w + 0.05 : null;
    if (a !== null) { put(main, a - 0.1); put('pin', a - 1.9, 0.9); put(second === main ? 'menhir' : second, a - 3.4); put('ajonc', a - 0.9); put('pin', a - 5.2); put('maison', a - 7); }
    if (b !== null) { put(second === main ? 'pin' : second, b + 0.15, 0.95); put('ajonc', b + 1.1); put('pin', b + 2.1, 0.85); put('menhir', b + 3.5); put('pin', b + 5.4); put('chapelle', b + 7.2); }
    const busy = [...(L.castles || []), ...(L.bells || []), ...(L.valves || []), ...L.ports, ...(L.bells || []).map((q) => ({ x: q.gate }))].map((q) => q.x);
    const free = (x) => busy.every((q) => Math.abs(q - x) > 0.9);
    for (let i = 0; i < 26; i++) {
      const x = 0.4 + r() * (L.w - 0.8);
      if (!free(x) || slope(x) > 1.1) continue;
      const z = g(x);
      if (z > 4.6) put('ajonc', x, 0.8 + r() * 0.3);
      else if (z < 2.3 && r() < 0.7) out.push({ name: 'algue', x, y: z - 0.06, s: 0.55 + r() * 0.5, flip: r() < 0.5 ? -1 : 1, sway: r() * 6 });
    }
    // Trésors enfouis
    const buried = ['ammonite', 'ancre', 'amphore', 'coquille', 'arete', 'ammonite', 'coquille'];
    this.relics = [];
    for (let i = 0; i < 40 && buried.length; i++) {
      const x = x0 + 0.8 + r() * (x1 - x0 - 1.6);
      const y = this.view.y0 + 0.7 + r() * (g(x) - this.view.y0 - 2);
      if (g(x) - y < 1.15 || g(x - 0.8) - y < 1 || g(x + 0.8) - y < 1) continue;
      if (this.relics.some((q) => Math.hypot(q.x - x, q.y - y) < 2.6)) continue;
      this.relics.push({ name: buried.shift(), x, y, rot: (r() - 0.5) * 2.2, s: 0.6 + r() * 0.3 });
    }
    this.gulls = Array.from({ length: 3 }, () => ({ x: r() * L.w, y: 5.6 + r() * 1.6, p: r() * 9, v: 0.25 + r() * 0.3 }));
    this.deco = Array.from({ length: 3 }, (_, i) => ({ x: r() * 20 - 2, k: r(), i }));
    this.decor = out;
  }

  /** Données gravées dans la texture : sol, surface, courant, écume, trace mouillée. */
  water(sim, dt) {
    const { n, foam, tmp, wet, da, db, buf } = this;
    const { z, h, u } = sim;
    const T = 2.6;
    const old = this.clock;
    this.clock += dt;
    if (Math.floor(this.clock / T) !== Math.floor(old / T)) da.fill(0);
    if (Math.floor(this.clock / T + 0.5) !== Math.floor(old / T + 0.5)) db.fill(0);
    const ph = (this.clock / T) % 1;
    this.blend = Math.abs(ph * 2 - 1); // poids de B
    const k = dt / DX;
    for (let i = 0; i < n; i++) {
      const v = (u[i] + u[i + 1]) * 0.5;
      da[i] += v * dt; db[i] += v * dt;
      const p = clamp(i - v * k, 0, n - 1.001);
      const j = Math.floor(p);
      let f = lerp(foam[j], foam[j + 1], p - j);
      if (h[i] > 0.02) {
        const conv = (u[i] - u[i + 1]) / DX;
        const thin = clamp(1.3 - h[i], 0.15, 1);
        f += dt * (Math.max(0, Math.abs(v) - 1.5) * 0.7 * thin + Math.max(0, conv - 1.6) * 0.35);
        wet[i] = Math.min(1, wet[i] + dt * 6);
      } else wet[i] = Math.max(0, wet[i] - dt / 26);
      tmp[i] = clamp(f * Math.exp(-dt * 0.85), 0, 1.4);
    }
    foam.set(tmp);
    if (this.first) { for (let i = 0; i < n; i++) wet[i] = h[i] > 0.02 ? 1 : 0; this.first = false; }
    let last = -9; let lastE = 0;
    for (let i = 0; i < n; i++) {
      let e = z[i] + h[i];
      if (h[i] < 0.012) {
        // case sèche : on prolonge la surface voisine sous la roche
        e = z[i] - 0.6;
        if (i - last < 5 && lastE < z[i] + 0.05) e = Math.max(e, lastE);
        for (let j = i + 1; j < Math.min(n, i + 5); j++) if (h[j] >= 0.012) { const q = z[j] + h[j]; if (q < z[i] + 0.05) e = Math.max(e, q); break; }
      } else { last = i; lastE = e; }
      const a = i * 4; const b = (n + i) * 4;
      buf[a] = z[i]; buf[a + 1] = e; buf[a + 2] = (u[i] + u[i + 1]) * 0.5; buf[a + 3] = foam[i];
      buf[b] = wet[i]; buf[b + 1] = da[i]; buf[b + 2] = db[i]; buf[b + 3] = 0;
    }
  }

  put(name, x, y, o = {}) {
    const m = this.map[name];
    if (!m || this.count >= 890) return;
    const { rot = 0, sx = 1, sy = 1, col = this.tint, a = 1, cut = 0 } = o;
    const c = Math.cos(rot); const s = Math.sin(rot);
    const y0 = lerp(m.y0, m.y1, 0) * 1;
    // y0 : haut de l'image dans le repère du dessin ; ici y monte
    const top = -(-m.y1) * 0 + (m.y1);
    const bot = y0 + (top - y0) * cut;
    const v0 = lerp(m.v0, m.v1, cut);
    const P = [[m.x0, bot, m.u0, v0], [m.x1, bot, m.u1, v0], [m.x0, top, m.u0, m.v1], [m.x1, top, m.u1, m.v1]];
    const V = this.verts;
    let k = this.count++ * 48;
    for (const i of [0, 1, 2, 2, 1, 3]) {
      const [px, py, tu, tv] = P[i];
      const qx = px * sx; const qy = py * sy;
      V[k++] = x + qx * c - qy * s; V[k++] = y + qx * s + qy * c;
      V[k++] = tu; V[k++] = tv;
      V[k++] = col[0]; V[k++] = col[1]; V[k++] = col[2]; V[k++] = a;
    }
  }

  flush() {
    const { gl } = this;
    if (!this.count) return;
    this.use(this.spr);
    gl.activeTexture(gl.TEXTURE1);
    gl.bindTexture(gl.TEXTURE_2D, this.atlasTex);
    gl.uniform1i(this.spr.u.uAtlas, 1);
    gl.bindVertexArray(this.svao);
    gl.bindBuffer(gl.ARRAY_BUFFER, this.vbo);
    gl.bufferSubData(gl.ARRAY_BUFFER, 0, this.verts.subarray(0, this.count * 48));
    gl.drawArrays(gl.TRIANGLES, 0, this.count * 6);
    this.count = 0;
  }

  use(pr) {
    const { gl } = this;
    const v = this.view;
    const { u } = pr;
    const c = PALETTES[this.pal];
    gl.useProgram(pr.p);
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, this.noise);
    gl.uniform1i(u.uNoise, 0);
    gl.uniform2f(u.uRes, this.canvas.width, this.canvas.height);
    gl.uniform3f(u.uView, v.x0, v.y0, v.s * v.dpr);
    gl.uniform1f(u.uTime, this.still ? 0 : this.time % 3600);
    gl.uniform1f(u.uDawn, this.dawn);
    const m3 = (a, b) => a.map((q, i) => lerp(q, b[i], this.dawn));
    const set = (n, q) => u[n] && gl.uniform3fv(u[n], q);
    set('uTop', m3(c.top, DAWN.top)); set('uMid', m3(c.mid, DAWN.mid)); set('uLow', m3(c.low, DAWN.low));
    set('uFarsea', c.farsea); set('uSurf', c.surf); set('uDeep', c.deep); set('uRockA', c.rockA); set('uRockB', c.rockB);
    set('uSand', c.sand); set('uGrass', c.grass); set('uInk', c.ink); set('uMoonC', c.moon); set('uFoam', c.foam);
    gl.uniform4fv(u.uMoon, this.moon);
  }

  full() {
    this.gl.bindVertexArray(this.quad);
    this.gl.drawArrays(this.gl.TRIANGLE_STRIP, 0, 4);
  }

  spray(x, y, n, v, col) {
    if (this.still) return;
    for (let i = 0; i < n && this.parts.length < 260; i++) {
      const a = Math.PI * (0.15 + 0.7 * Math.random());
      const q = v * (0.4 + Math.random() * 0.8);
      this.parts.push({ x: x + (Math.random() - 0.5) * 0.4, y, vx: Math.cos(a) * q, vy: Math.sin(a) * q, t: 0, life: 0.5 + Math.random() * 0.5, s: 0.5 + Math.random(), col });
    }
  }

  /** Une étoile ramassée remonte vers sa place (coordonnées de page). */
  fly(x, y, cx, cy, done) { this.flights.push({ x, y, to: this.toWorld(cx, cy), t: 0, done }); }
  pulse(x, y, col = [1, 0.93, 0.7]) { this.flash.push({ x, y, t: 0, col }); }

  draw(sim, dt, time) {
    if (this.lost || !this.level) return;
    const { gl } = this;
    const v = this.view;
    const pal = PALETTES[this.pal];
    this.time = time;
    const L = this.level;
    if (!this.decor) this.dress(sim);
    const night = L.night || 90;
    const f = clamp(sim.t / night, 0, 1);
    this.dawn = sim.state === 'dawn' ? 1 : clamp((f - 0.62) / 0.38, 0, 1) ** 1.6 * 0.92;
    this.tint = pal.tint.map((c) => lerp(c, 1, this.dawn * 0.7));
    const my = this.heightAt(sim.ms);
    const R = v.R * (1 + 0.42 * sim.ms);
    this.moon = [sim.mx, my, R, sim.ms];
    this.water(sim, dt);
    this.count = 0;

    gl.viewport(0, 0, this.canvas.width, this.canvas.height);
    gl.disable(gl.BLEND);
    this.use(this.sky);
    const phase = this.phase === null ? 1 : this.phase;
    gl.uniform1f(this.sky.u.uHorizon, HORIZON);
    gl.uniform1f(this.sky.u.uPhase, phase);
    gl.uniform1f(this.sky.u.uShade, sim.shade);
    gl.uniform1f(this.sky.u.uStars, pal.night);
    gl.uniform2f(this.sky.u.uSpan, HORIZON, v.top);
    this.full();
    gl.enable(gl.BLEND);
    gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);

    this.behind(sim, time);
    this.flush();

    this.use(this.sea);
    gl.activeTexture(gl.TEXTURE1);
    gl.bindTexture(gl.TEXTURE_2D, this.data);
    gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, this.n, 2, gl.RGBA, gl.FLOAT, this.buf);
    gl.uniform1i(this.sea.u.uData, 1);
    gl.uniform1f(this.sea.u.uSeed, this.seed);
    gl.uniform4f(this.sea.u.uWorld, L.w, this.n, this.blend, pal.weather === 2 ? 1 : 0);
    gl.uniform1f(this.sea.u.uShade, sim.shade);
    this.full();

    this.front(sim, dt, time);
    this.flush();
    if (pal.weather) {
      this.use(this.wea);
      gl.uniform1f(this.wea.u.uKind, pal.weather);
      this.full();
    }
  }

  /** Tout ce qui se trouve derrière la première vague. */
  behind(sim, time) {
    const v = this.view;
    const pal = PALETTES[this.pal];
    const L = this.level;
    const t = this.still ? 0 : time;
    const w1 = v.x0 + v.W / v.s;
    for (const d of this.deco) {
      const span = v.W / v.s + 8;
      const x = v.x0 - 4 + ((((d.x + t * 0.05 * (1 + d.i * 0.4)) % span) + span) % span);
      // Jamais sur le chemin de la lune : on croirait qu'ils la cachent.
      const room = v.top - v.high > 5;
      const y = room && d.i ? lerp(v.high + 2.6, v.top - 1, d.k) : HORIZON + 0.9 + d.k * 0.7;
      const k = room && d.i ? 1 : 0.62;
      this.put(`deco${d.i}`, x, y, { sx: k, sy: k, a: 0.34, col: [1, 1, 1] });
    }
    this.put('far', (L.w - 26) / 2, HORIZON, { col: [1, 1, 1] });
    sim.clouds.forEach((c, i) => {
      this.put(`cloud${i}`, sim.cloudX(c), this.heightAt(c.s), { col: [1, 1, 1], a: 0.97 });
    });
    if (!this.still) for (const g of this.gulls) {
      const span = w1 - v.x0 + 4;
      const x = v.x0 - 2 + ((g.x + t * g.v) % span);
      this.put('mouette', x, g.y + Math.sin(t * 0.7 + g.p) * 0.3, { sx: 0.75, sy: 0.75 * (0.75 + 0.45 * Math.sin(t * 5 + g.p * 3)), col: [1, 1, 1], a: 0.85 * (1 - 0.6 * pal.night) });
    }
    for (const d of this.decor) if (d.name !== 'algue') {
      if (d.name === 'phare') {
        const a = Math.sin(t * 0.55) ;
        const s = Math.abs(a);
        this.put('beam', d.x, d.y + 2.94, { sx: a, sy: 0.35 + 0.65 * s, col: [1, 1, 1], a: -0.5 * s * (1 - this.dawn) });
        this.put('glow', d.x, d.y + 2.94, { sx: 0.7, sy: 0.7, col: [1, 0.8, 0.45], a: -(0.35 + 0.5 * (1 - s)) * (1 - this.dawn) });
      }
      this.put(d.name, d.x, d.y, { sx: d.s * d.flip, sy: d.s });
      if (d.name === 'maison' || d.name === 'chapelle') this.put('glow', d.x, d.y, { sx: 0.8, sy: 0.45, col: [1, 0.72, 0.35], a: -0.34 * (1 - this.dawn) });
    }
    const base = Array.isArray(L.water) ? L.water[L.water.length - 1][2] : L.water;
    sim.ports.forEach((p) => {
      if (p.open) return;
      const side = p.x > L.w / 2 ? 1 : -1;
      this.put('jetty', p.x + side * 1.35, base + 0.62, { sx: side });
      this.put('glow', p.x + side * 0.45, base + 1.78, { sx: 0.85, sy: 0.85, col: [1, 0.75, 0.35], a: -0.6 * (1 - this.dawn * 0.8) });
    });
    sim.bridges.forEach((b, i) => this.put(`piers${i}`, b.x0, b.y));
    for (const w of sim.walls) {
      this.put('portique', w.x, 0.25);
      this.put('vanne', w.x, 0.25, { cut: 0.9 * w.a });
      if (w.kind === 'valve') this.put('fleche', w.x, 6.9, { sx: w.dir, col: [1, 1, 1] });
      else this.put('bronze', w.x, 7.0, { sx: 0.8, sy: 0.8, col: w.on ? [1.25, 1.2, 1] : [0.72, 0.72, 0.8] });
    }
    sim.bells.forEach((b) => {
      const e = b.on ? sim.t - (b.at ??= sim.t) : 0;
      const swing = b.on ? Math.sin(e * 9) * 0.55 * Math.exp(-e * 0.8) : 0;
      this.put('potence', b.x - 0.42, b.y + 0.62);
      this.put('bronze', b.x, b.y + 1.58, { rot: swing, col: b.on ? [1.25, 1.2, 1] : [1, 1, 1] });
      const fy = Math.max(b.y, Math.min(sim.h[b.i] > 0.05 ? sim.z[b.i] + sim.h[b.i] : b.y, b.y + 0.55));
      this.put('drop', b.x, (b.y + 1 + fy) / 2, { sx: 0.16, sy: Math.max(0.1, (b.y + 1 - fy) * 6), col: pal.ink });
      this.put('flotteur', b.x, fy + 0.08);
      if (!b.on) this.put('glow', b.x, b.y + 0.08, { sx: 0.45 + 0.08 * Math.sin(t * 3), sy: 0.45 + 0.08 * Math.sin(t * 3), col: [1, 0.85, 0.5], a: -0.5 });
    });
    for (const c of sim.castles) {
      const y = sim.groundAt(c.x) - 0.08;
      const k = 1 - c.wet;
      if (!c.gone) this.put('chateau', c.x, y, { sx: 1 + c.wet * 0.25, sy: 0.35 + 0.65 * k });
      else this.put('chateau', c.x, y, { sx: 1.35, sy: 0.16 });
    }
    sim.ports.forEach((p, i) => {
      const y = sim.depthAt(p.x) > 0.05 ? sim.surfaceAt(p.x) : sim.groundAt(p.x) + 0.18;
      const tilt = clamp((sim.surfaceAt(p.x + 0.3) - sim.surfaceAt(p.x - 0.3)) * 0.8, -0.5, 0.5) + Math.sin(t * 1.3 + i) * 0.04;
      this.put(p.open ? 'large' : 'buoy', p.x, y, { rot: tilt });
      const home = sim.boats.every((b) => b.port !== i || b.home);
      this.put('glow', p.x, y + (p.open ? 1.3 : 0.83), { sx: 0.62, sy: 0.62, col: home ? [0.5, 1, 0.6] : [1, 0.75, 0.35], a: -0.75 });
      // Plusieurs bateaux : chaque bouée porte la silhouette de celui qu'elle attend.
      const due = sim.boats.length > 1 && sim.boats.find((b) => b.port === i && !b.home);
      if (due) this.put(due.kind, p.x, y + (p.open ? 2.1 : 1.85) + Math.sin(t * 1.6 + i) * 0.05, { sx: due.kind === 'baleine' ? 0.3 : 0.42, sy: due.kind === 'baleine' ? 0.3 : 0.42, a: 0.92 });
    });
    for (const b of sim.boats) {
      let { x, y, a } = b;
      let alpha = 1;
      if (b.home && sim.ports[b.port].open) {
        const e = sim.t - b.home + (b.gone = (b.gone || 0) + 0.016);
        x += e * 1.4; y -= e * 0.35; alpha = clamp(1.6 - e * 0.7, 0, 1);
      } else if (b.home) {
        y += (sim.surfaceAt(x) - b.surf) * 1; a = Math.sin(t * 1.4) * 0.05;
      }
      const flip = b.kind === 'baleine' ? 1 : 1;
      const breath = b.kind === 'baleine' ? 1 + 0.018 * Math.sin(t * 2.1) : 1;
      this.put(b.kind, x, y, { rot: a, sx: flip, sy: breath, a: alpha });
      if (b.kind === 'chalut') this.put('glow', x, y + 0.7, { sx: 0.6, sy: 0.4, col: [1, 0.75, 0.35], a: -0.4 });
    }
    sim.bridges.forEach((b, i) => {
      this.put(`deck${i}`, b.x0, b.y);
      this.put('glow', (b.x0 + b.x1) / 2, b.y + 1.3, { sx: (b.x1 - b.x0) * 0.55, sy: 0.5, col: [1, 0.7, 0.35], a: -0.35 * (1 - this.dawn) });
    });
    for (const d of this.decor) if (d.name === 'algue') this.put('algue', d.x, d.y, { sx: d.s * d.flip, sy: d.s, rot: Math.sin(t * 0.9 + d.sway) * 0.12 - clamp(sim.currentAt(d.x) * 0.25, -0.8, 0.8) });
  }

  /** Devant l'eau : étoiles, embruns, progression de l'amarrage. */
  front(sim, dt, time) {
    const t = this.still ? 0 : time;
    const pal = PALETTES[this.pal];
    for (const q of this.relics) this.put(q.name, q.x, q.y, { rot: q.rot, sx: q.s, sy: q.s, a: 0.62 });
    sim.stars.forEach((s, i) => {
      if (s.got) return;
      const k = 1 + 0.08 * Math.sin(t * 2.4 + i * 2);
      const y = s.y + Math.sin(t * 1.1 + i * 1.7) * 0.05;
      this.put('glow', s.x, y, { sx: 0.62 * k, sy: 0.62 * k, col: [1, 0.86, 0.5], a: -0.75 });
      this.put('star', s.x, y, { rot: Math.sin(t * 0.8 + i) * 0.14, sx: k, sy: k, col: [1.08, 1.06, 1] });
    });
    for (const b of sim.boats) if (!b.home && b.moor > 0.02) {
      const p = sim.ports[b.port];
      const y = sim.surfaceAt(p.x) + 0.83;
      this.put('ring', p.x, y, { sx: 0.9 - 0.62 * b.moor, sy: 0.9 - 0.62 * b.moor, col: [1, 0.9, 0.6], a: 0.35 + 0.65 * b.moor });
    }
    // embruns là où l'eau se jette
    if (!this.still && dt > 0) for (let i = 2; i < this.n - 2; i++) {
      const conv = (sim.u[i] - sim.u[i + 1]) / DX;
      if (sim.h[i] > 0.05 && conv > 7 && Math.random() < dt * 9) this.spray(i * DX, sim.z[i] + sim.h[i], 2, 1.4 + conv * 0.05, pal.foam);
    }
    this.parts = this.parts.filter((p) => (p.t += dt) < p.life);
    for (const p of this.parts) {
      p.vy -= 7 * dt; p.x += p.vx * dt; p.y += p.vy * dt;
      this.put('drop', p.x, p.y, { sx: p.s * 0.75, sy: p.s * 0.75, col: p.col || pal.foam, a: (1 - p.t / p.life) * 0.95 });
    }
    this.flash = this.flash.filter((p) => (p.t += dt) < 0.9);
    for (const p of this.flash) {
      const e = p.t / 0.9; const k = 0.3 + 1.5 * (1 - (1 - e) ** 3);
      this.put('ring', p.x, p.y, { sx: k, sy: k, col: p.col, a: (1 - e) * 0.8 });
      this.put('glow', p.x, p.y, { sx: k, sy: k, col: p.col, a: -(1 - e) });
    }
    this.flights = this.flights.filter((s) => {
      s.t += dt / 1.1;
      const e = Math.min(1, s.t); const q = e * e * (3 - 2 * e);
      const x = lerp(s.x, s.to[0], q) + Math.sin(e * Math.PI) * 0.8;
      const y = lerp(s.y, s.to[1], q) + Math.sin(e * Math.PI) * 0.5;
      const k = lerp(1.2, 0.6, q);
      this.put('glow', x, y, { sx: k, sy: k, col: [1, 0.9, 0.6], a: -1 });
      this.put('star', x, y, { rot: e * 6.28, sx: k, sy: k, col: [1.1, 1.08, 1] });
      if (e >= 1) { s.done?.(); return false; }
      return true;
    });
    if (sim.wind) {
      // le vent se lit à ses rubans
      const v = this.view; const span = v.W / v.s + 4;
      for (let i = 0; i < 7; i++) {
        const x = v.x0 - 2 + ((((i * 3.7 + time * sim.gust * 3.2) % span) + span) % span);
        this.put('drop', x, 4.6 + ((i * 1.37) % 2.4), { sx: 9 * Math.min(1, Math.abs(sim.gust)), sy: 0.22, col: pal.foam, a: 0.4 * Math.min(1, Math.abs(sim.gust)) });
      }
    }
  }
}
