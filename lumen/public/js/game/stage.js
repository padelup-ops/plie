// Scène AR : vidéo caméra + calque de dessin + viseur + effets.
// Ne suppose jamais une orientation : tout est recalculé à chaque changement
// de taille (rotation, pliage/dépliage, passage d'un écran à l'autre).
import { orient, updateOrient, dot, dragView, dirFrom } from '../orient.js';
import { settings, ecoMode, setRuntimeEco } from '../settings.js';
import { camera } from '../camera.js';
import { ar, layoutAR, zoomAR } from '../ar.js';

const HFOV = 62 * Math.PI / 180; // champ horizontal approx. du grand côté vidéo

export class Stage {
  constructor(el) {
    this.el = el;
    this.video = el.querySelector('video');
    this.canvas = el.querySelector('#fx');
    this.glCanvas = el.querySelector('#gl');
    this.gfx = undefined; // moteur 3D, chargé à la demande (null si indisponible)
    this.ctx = this.canvas.getContext('2d');
    this.w = 1; this.h = 1; this.dpr = 1;
    this.zoom = 1; this.zoomTarget = 1;
    this.reticle = { x: 0, y: 0 };
    this.aimOff = { x: 0, y: 0 };
    this.smFwd = [0, 1, 0];
    this.lookDrag = false; // true : glisser = tourner la vue (sans capteurs)
    this.particles = []; this.floaters = []; this.tracers = [];
    this.hurt = 0; this.flash = 0; this.shake = 0; this.hitmark = 0; this.hitmarkKind = 'hit';
    this.mode = null; this.running = false; this.last = 0; this.time = 0;
    this._raf = 0;
    this._ro = new ResizeObserver(() => this.resize());
    this._ro.observe(el);
    this._bindPointer();
    this.resize();
  }

  resize() {
    const r = this.el.getBoundingClientRect();
    this.w = Math.max(1, r.width); this.h = Math.max(1, r.height);
    this.dpr = Math.min(window.devicePixelRatio || 1, ecoMode() ? 1.5 : 2);
    this.canvas.width = Math.round(this.w * this.dpr);
    this.canvas.height = Math.round(this.h * this.dpr);
    this.ctx.setTransform(this.dpr, 0, 0, this.dpr, 0, 0);
    this.gfx?.resize(this.w, this.h, this.dpr);
    layoutAR(this.el); // la caméra native (suivi de la marche) suit la scène à chaque pliage ou rotation
  }

  // Charge le rendu 3D (armes et ennemis en volume). Sans WebGL : dessin 2D.
  async initGfx() {
    if (this.gfx !== undefined) return this.gfx;
    this.gfx = null;
    try {
      const { Gfx3D } = await import('./gfx3d.js');
      this.gfx = new Gfx3D(this.glCanvas, { eco: ecoMode() });
      this.gfx.resize(this.w, this.h, this.dpr);
    } catch (e) { console.warn('[lumen] rendu 3D indisponible', e); this.gfx = null; this.glCanvas.hidden = true; }
    return this.gfx;
  }

  // --- correspondance vidéo <-> écran (la vidéo remplit la scène, « cover ») ---
  get cover() {
    const vw = camera.w, vh = camera.h;
    const s = Math.max(this.w / vw, this.h / vh) * this.zoom;
    return { s, ox: (this.w - vw * s) / 2, oy: (this.h - vh * s) / 2 };
  }
  // Mode nuit : l'image de la caméra est éclaircie à l'écran (gamma < 1 = pièce sombre).
  setNight(gamma) { this.video.style.filter = gamma < 1 ? `brightness(${(1 + (1 - gamma) * 1.3).toFixed(2)})` : ''; }
  toVideo(x, y) { const c = this.cover; return { x: (x - c.ox) / c.s, y: (y - c.oy) / c.s }; }
  toScreen(x, y) { const c = this.cover; return { x: x * c.s + c.ox, y: y * c.s + c.oy }; }
  get focal() {
    // avec ARKit, la focale est celle de la vraie caméra, mesurée par l'appareil (plus de valeur approchée)
    if (ar.active && ar.focal > 0) return ar.focal * this.zoom;
    return (Math.max(camera.w, camera.h) * this.cover.s / 2) / Math.tan(HFOV / 2);
  }
  // Suivi de la marche : déplacement du joueur depuis le dernier appel, en mètres (repère du jeu), ou null.
  // Les sauts (reprise du suivi, recalage d'ARKit) sont ignorés plutôt que de téléporter les ennemis.
  walkDelta() {
    if (!orient.walk || !ar.tracking) { this._pos = null; return null; }
    const p = orient.pos, q = this._pos; this._pos = p.slice();
    if (!q) return null;
    const d = [p[0] - q[0], p[1] - q[1], p[2] - q[2]], n = Math.hypot(d[0], d[1], d[2]);
    return n < 1e-4 || n > 0.5 ? null : d;
  }
  get longSide() { return Math.max(camera.w, camera.h) * this.cover.s; }

  // Direction monde -> position écran. z <= 0 : derrière le joueur.
  project(d) {
    const z = dot(d, orient.fwd), x = dot(d, orient.right), y = dot(d, orient.up);
    const f = this.focal, zz = Math.max(z, 1e-4);
    return { x: this.w / 2 + (x / zz) * f, y: this.h / 2 - (y / zz) * f, z, vx: x, vy: y };
  }

  _bindPointer() {
    let id = null, lx = 0, ly = 0;
    const el = this.el;
    el.addEventListener('pointerdown', (e) => {
      if (e.target.closest('button, .sheet, a, input')) return;
      id = e.pointerId; lx = e.clientX; ly = e.clientY;
    });
    el.addEventListener('pointermove', (e) => {
      if (e.pointerId !== id) return;
      const dx = e.clientX - lx, dy = e.clientY - ly; lx = e.clientX; ly = e.clientY;
      if (this.lookDrag && orient.source !== 'sensor') {
        const f = this.focal;
        dragView(-dx / f * 1.2, dy / f * 1.2);
      } else if (settings.aim === 'touch') {
        this.aimOff.x += dx * settings.sensitivity; this.aimOff.y += dy * settings.sensitivity;
        this._clampAim();
      }
    });
    const end = (e) => { if (e.pointerId === id) id = null; };
    el.addEventListener('pointerup', end); el.addEventListener('pointercancel', end);
  }

  _clampAim() {
    const mx = this.w * 0.38, my = this.h * 0.32;
    this.aimOff.x = Math.max(-mx, Math.min(mx, this.aimOff.x));
    this.aimOff.y = Math.max(-my, Math.min(my, this.aimOff.y));
  }

  recenterAim() { this.aimOff.x = 0; this.aimOff.y = 0; this.smFwd = orient.fwd.slice(); }

  _updateReticle(dt) {
    if (settings.aim === 'gyro' && orient.source === 'sensor') {
      // Le viseur « flotte » : il anticipe les petits mouvements du poignet,
      // puis revient au centre quand le téléphone se stabilise.
      const k = 1 - Math.exp(-dt / 0.45), f = orient.fwd, s = this.smFwd;
      s[0] += (f[0] - s[0]) * k; s[1] += (f[1] - s[1]) * k; s[2] += (f[2] - s[2]) * k;
      const n = Math.hypot(s[0], s[1], s[2]) || 1; s[0] /= n; s[1] /= n; s[2] /= n;
      const g = 1.4 * settings.sensitivity * this.focal;
      this.aimOff.x = -g * dot(s, orient.right);
      this.aimOff.y = g * dot(s, orient.up);
      this._clampAim();
    } else if (settings.aim === 'fixed') { this.aimOff.x = 0; this.aimOff.y = 0; }
    this.reticle.x = this.w / 2 + this.aimOff.x;
    this.reticle.y = this.h * settings.reticleY + this.aimOff.y;
  }

  start(mode) {
    this.mode = mode;
    this.particles.length = 0; this.floaters.length = 0; this.tracers.length = 0;
    this.hurt = 0; this.flash = 0; this.shake = 0; this.zoom = 1; this.zoomTarget = 1;
    this.recenterAim();
    this.resize();
    this.resume();
  }

  // pause()/resume() : met la boucle en veille sans perdre la partie (Solo).
  resume() {
    if (!this.mode) return;
    this.running = true; this.last = performance.now();
    cancelAnimationFrame(this._raf);
    const loop = (now) => {
      if (!this.running) return;
      this._raf = requestAnimationFrame(loop);
      const dt = Math.min(0.05, (now - this.last) / 1000); this.last = now; this.time += dt;
      this.frame(dt, now);
    };
    this._raf = requestAnimationFrame(loop);
  }
  pause() { this.running = false; cancelAnimationFrame(this._raf); }

  stop() {
    this.pause(); this.mode = null; this.video.style.transform = '';
    this.gfx?.clear();
    this.ctx.clearRect(0, 0, this.w, this.h);
  }

  frame(dt, now) {
    // Garde-fou performances : moins de ~38 images/s pendant 3 s -> mode éco.
    this._slow = dt > 0.026 ? (this._slow || 0) + dt : Math.max(0, (this._slow || 0) - dt * 2);
    if (this._slow > 3 && settings.perf === 'auto' && !ecoMode()) { setRuntimeEco(true); this.resize(); if (this.mode) this.mode.eco = true; }
    updateOrient();
    this.zoom += (this.zoomTarget - this.zoom) * Math.min(1, dt * 12);
    this.video.style.transform = Math.abs(this.zoom - 1) > 0.005 ? `scale(${this.zoom.toFixed(3)})` : '';
    if (ar.active && Math.abs(this.zoom - (this._arZoom ?? 1)) > 0.01) { this._arZoom = this.zoom; zoomAR(this.zoom); }
    this._updateReticle(dt);
    this.mode?.update(dt, now);
    if (this.gfx) {
      const m = this.mode, gun = m?.gun;
      this.gfx.setWeapon(gun ? gun.w.id : null);
      this.gfx.render({
        dt, time: this.time, orient, focal: this.focal, hand: settings.hand, dirFrom,
        enemies: m?.enemies ?? [],
        holos: m?.holos?.(this),
        gun: gun && { reload: gun.reloadProgress(now), enabled: gun.enabled, zoomed: !!m.zoomed },
      });
    }
    const ctx = this.ctx;
    ctx.clearRect(0, 0, this.w, this.h);
    ctx.save();
    if (this.shake > 0.01) {
      ctx.translate((Math.random() - 0.5) * this.shake * 14, (Math.random() - 0.5) * this.shake * 14);
      this.shake *= Math.exp(-dt * 9);
    }
    this.mode?.draw(ctx, this);
    this._drawFx(ctx, dt);
    ctx.restore();
    this._drawOverlays(ctx, dt);
  }

  // --- effets ---------------------------------------------------------------
  tracer(color = '#ffd23f', wide = 1) {
    const left = settings.hand === 'left';
    this.gfx?.fire();
    // le tir part de la bouche du canon quand l'arme 3D est affichée
    const mz = this.gfx?.ok ? this.gfx.muzzleScreen() : null;
    const x0 = mz ? mz.x : this.w * (left ? 0.22 : 0.78), y0 = mz ? mz.y : this.h + 10;
    this.tracers.push({ x0, y0, x1: this.reticle.x, y1: this.reticle.y, t: 0, color, wide });
  }
  spark(x, y, color = '#fff', n = 8, power = 1) {
    if (ecoMode()) n = Math.ceil(n / 2);
    for (let i = 0; i < n; i++) {
      const a = Math.random() * Math.PI * 2, v = (60 + Math.random() * 220) * power;
      this.particles.push({ x, y, vx: Math.cos(a) * v, vy: Math.sin(a) * v, t: 0, life: 0.25 + Math.random() * 0.35, color, r: 1.5 + Math.random() * 2.5 });
    }
    if (this.particles.length > 260) this.particles.splice(0, this.particles.length - 260);
  }
  floater(x, y, text, color = '#fff', big = false) { this.floaters.push({ x, y, text, color, big, t: 0 }); }
  markHit(kind = 'hit') { this.hitmark = 1; this.hitmarkKind = kind; }
  takeHit(amount = 0.6) { this.hurt = Math.min(1, this.hurt + amount); this.shake = Math.min(1, this.shake + amount * 0.8); }
  whiteFlash(a = 0.5) { this.flash = settings.flashes ? Math.min(0.12, a * 0.25) : a; }

  _drawFx(ctx, dt) {
    ctx.globalCompositeOperation = 'lighter';
    for (let i = this.tracers.length - 1; i >= 0; i--) {
      const tr = this.tracers[i]; tr.t += dt;
      const a = 1 - tr.t / 0.12;
      if (a <= 0) { this.tracers.splice(i, 1); continue; }
      ctx.strokeStyle = tr.color; ctx.globalAlpha = a * 0.9; ctx.lineCap = 'round';
      ctx.lineWidth = 7 * tr.wide; ctx.beginPath(); ctx.moveTo(tr.x0, tr.y0); ctx.lineTo(tr.x1, tr.y1); ctx.stroke();
      ctx.strokeStyle = '#fff'; ctx.lineWidth = 2 * tr.wide; ctx.beginPath(); ctx.moveTo(tr.x0, tr.y0); ctx.lineTo(tr.x1, tr.y1); ctx.stroke();
    }
    for (let i = this.particles.length - 1; i >= 0; i--) {
      const p = this.particles[i]; p.t += dt;
      if (p.t >= p.life) { this.particles.splice(i, 1); continue; }
      p.x += p.vx * dt; p.y += p.vy * dt; p.vx *= 0.94; p.vy = p.vy * 0.94 + 260 * dt;
      ctx.globalAlpha = 1 - p.t / p.life; ctx.fillStyle = p.color;
      ctx.beginPath(); ctx.arc(p.x, p.y, p.r, 0, 6.283); ctx.fill();
    }
    ctx.globalCompositeOperation = 'source-over'; ctx.globalAlpha = 1;
    ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    for (let i = this.floaters.length - 1; i >= 0; i--) {
      const f = this.floaters[i]; f.t += dt;
      if (f.t > 0.9) { this.floaters.splice(i, 1); continue; }
      ctx.globalAlpha = Math.min(1, (0.9 - f.t) * 3);
      ctx.font = `800 ${f.big ? 26 : 18}px ui-rounded, system-ui, sans-serif`;
      ctx.lineWidth = 4; ctx.strokeStyle = 'rgba(0,0,0,.65)'; ctx.fillStyle = f.color;
      const y = f.y - f.t * 60;
      ctx.strokeText(f.text, f.x, y); ctx.fillText(f.text, f.x, y);
    }
    ctx.globalAlpha = 1;
  }

  _drawOverlays(ctx, dt) {
    const { w, h } = this;
    if (this.hurt > 0.01) {
      const g = ctx.createRadialGradient(w / 2, h / 2, Math.min(w, h) * 0.28, w / 2, h / 2, Math.max(w, h) * 0.75);
      g.addColorStop(0, 'rgba(255,60,40,0)'); g.addColorStop(1, `rgba(255,60,40,${0.75 * this.hurt})`);
      ctx.fillStyle = g; ctx.fillRect(0, 0, w, h);
      this.hurt *= Math.exp(-dt * 2.6);
    }
    if (this.flash > 0.01) {
      ctx.fillStyle = `rgba(255,255,255,${this.flash})`; ctx.fillRect(0, 0, w, h);
      this.flash *= Math.exp(-dt * 7);
    }
  }

  // Viseur : anneau de dispersion + croix + état (verrouillé, rechargement).
  drawReticle(ctx, { lock = false, weak = false, spread = 20, reload = -1, color = '#fff', disabled = false } = {}) {
    const { x, y } = this.reticle;
    const r = Math.max(12, spread);
    ctx.save();
    ctx.translate(x, y);
    ctx.globalAlpha = disabled ? 0.35 : 1;
    const c = weak ? '#ffd23f' : lock ? '#6dff9a' : color;
    ctx.lineWidth = 4; ctx.strokeStyle = 'rgba(0,0,0,.45)';
    ctx.beginPath(); ctx.arc(0, 0, r, 0, 6.283); ctx.stroke();
    ctx.lineWidth = 2; ctx.strokeStyle = c;
    if (lock) { ctx.beginPath(); ctx.arc(0, 0, r, 0, 6.283); ctx.stroke(); }
    else for (let i = 0; i < 4; i++) { ctx.beginPath(); ctx.arc(0, 0, r, i * 1.571 + 0.35, i * 1.571 + 1.22); ctx.stroke(); }
    ctx.fillStyle = c; ctx.beginPath(); ctx.arc(0, 0, 2.2, 0, 6.283); ctx.fill();
    if (weak) { // point faible sous le viseur : un losange autour du point central
      ctx.beginPath(); ctx.moveTo(0, -8); ctx.lineTo(8, 0); ctx.lineTo(0, 8); ctx.lineTo(-8, 0); ctx.closePath(); ctx.stroke();
    }
    ctx.lineCap = 'round';
    for (let i = 0; i < 4; i++) {
      const a = i * 1.571, c1 = Math.cos(a), s1 = Math.sin(a);
      ctx.beginPath(); ctx.moveTo(c1 * (r + 4), s1 * (r + 4)); ctx.lineTo(c1 * (r + 11), s1 * (r + 11)); ctx.stroke();
    }
    if (reload >= 0) {
      ctx.strokeStyle = '#ffd23f'; ctx.lineWidth = 3;
      ctx.beginPath(); ctx.arc(0, 0, r + 17, -1.571, -1.571 + 6.283 * reload); ctx.stroke();
    }
    if (this.hitmark > 0.02) {
      const k = this.hitmarkKind, big = k === 'headkill', m = 9 + (1 - this.hitmark) * (big ? 12 : 6);
      ctx.strokeStyle = k === 'kill' ? '#ff5a4a' : k === 'head' || big ? '#ffd23f' : '#fff';
      ctx.lineWidth = k === 'hit' ? 3 : big ? 5 : 4; ctx.globalAlpha = this.hitmark;
      for (const [sx, sy] of [[1, 1], [1, -1], [-1, 1], [-1, -1]]) {
        ctx.beginPath(); ctx.moveTo(sx * m, sy * m); ctx.lineTo(sx * (m + (big ? 14 : 9)), sy * (m + (big ? 14 : 9))); ctx.stroke();
      }
      this.hitmark *= 0.9;
    }
    ctx.restore();
  }

  // Flèche au bord de l'écran vers une cible hors champ.
  drawEdgeArrow(ctx, p, color, pulse = 0) {
    const { w, h } = this, cx = w / 2, cy = h / 2;
    let dx = p.vx, dy = -p.vy;
    if (p.z <= 0 && Math.abs(dx) < 0.05) dx = 0.05;
    const n = Math.hypot(dx, dy) || 1; dx /= n; dy /= n;
    const m = 34, k = Math.min((cx - m) / Math.abs(dx || 1e-6), (cy - m) / Math.abs(dy || 1e-6));
    const x = cx + dx * k, y = cy + dy * k;
    ctx.save(); ctx.translate(x, y); ctx.rotate(Math.atan2(dy, dx));
    const s = 1 + pulse * 0.35 * (0.5 + 0.5 * Math.sin(this.time * 12));
    ctx.scale(s, s);
    ctx.fillStyle = color; ctx.strokeStyle = 'rgba(0,0,0,.55)'; ctx.lineWidth = 2;
    ctx.beginPath(); ctx.moveTo(14, 0); ctx.lineTo(-8, -10); ctx.lineTo(-3, 0); ctx.lineTo(-8, 10); ctx.closePath();
    ctx.fill(); ctx.stroke(); ctx.restore();
  }
}
