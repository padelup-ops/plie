// L'atelier : dessiner son estran, l'essayer, le faire vérifier par le gardien, le partager.

import { Sim } from './sim.js';
import { encode, decode, toLevel, blankDesign, KINDS, STEP, POINTS } from './code.js';
import { Solver, polish } from './solver.js';
import { t, num } from './i18n.js';
import { $, el, toast, copy } from './ui.js';

const TOOLS = ['ground', 'boat', 'port', 'star', 'bridge', 'cloud', 'valve', 'castle', 'erase'];
const LISTS = { star: 'stars', bridge: 'bridges', cloud: 'clouds', valve: 'valves', castle: 'castles' };
const r1 = (v, q = 15) => Math.round(v * q) / q;
const clamp = (v, a, b) => Math.min(b, Math.max(a, v));

export class Workshop {
  constructor(app) {
    this.app = app;
    this.tool = 'ground';
    this.design = null;
    this.grab = null;
    const on = (id, fn) => $(id).addEventListener('click', app.click(fn));
    on('s-try', () => this.play());
    on('s-ask', () => this.ask());
    on('s-share', () => { $('s-out').value = encode(this.design); $('s-in').value = ''; $('s-in').placeholder = t('codeIn'); $('s-code').hidden = false; });
    on('s-close', () => { $('s-code').hidden = true; });
    on('s-copy', async () => toast(t((await copy($('s-out').value)) ? 'copied' : 'copyFail')));
    on('s-open', () => {
      const d = decode($('s-in').value);
      if (!d) { toast(t('badCode')); return; }
      this.design = d; $('s-code').hidden = true; this.changed(true);
    });
    on('s-sky', () => { this.design.ch = (this.design.ch + 1) % 5; this.changed(true); });
    on('s-reset', () => { this.design = blankDesign(); this.changed(true); });
    $('s-sea').addEventListener('input', () => { this.design.water = Number($('s-sea').value); this.changed(); });
  }

  open() {
    const { app } = this;
    this.design ||= decode(app.store.data.mine) || blankDesign();
    app.show('shop');
    app.G.run = false;
    app.G.kind = 'mine';
    $('s-code').hidden = true;
    this.bar();
    this.changed(true);
  }

  bar() {
    $('s-tools').replaceChildren(...TOOLS.map((k) => el('button', { textContent: t('tool')[k], 'aria-pressed': String(k === this.tool), onclick: this.app.click(() => { this.tool = k; this.bar(); }) })));
    $('s-hint').textContent = t('toolHint')[this.tool];
    $('s-sky').textContent = t('sky');
  }

  /** Le dessin a changé : on repose l'eau et les objets. full : le décor aussi. */
  changed(full) {
    const { G, R, snd, store } = this.app;
    const d = this.design;
    const level = toLevel(d);
    G.level = level;
    G.sim = new Sim(level);
    G.sim.ms = 0;
    $('s-sea').value = d.water;
    const sig = JSON.stringify([d.ch, d.bridges.length, d.clouds.length]);
    if (full || sig !== this.sig) { this.sig = sig; R.raised = false; R.foot = $('shop-bar').offsetHeight; R.load(level, d.ch); snd.setChapter(d.ch); } else { R.level = level; R.decor = null; R.first = true; }
    this.sol = null;
    this.stopWorker();
    store.data.mine = encode(d);
    clearTimeout(this.saver);
    this.saver = setTimeout(() => store.save(), 500);
  }

  tick() { /* la scène reste immobile pendant le dessin */ }

  play() {
    const { app } = this;
    const level = toLevel(this.design);
    if (this.sol) level.sol = this.sol;
    this.stopWorker();
    app.start(level, { kind: 'mine' });
  }

  stopWorker() {
    this.worker?.terminate();
    this.worker = null;
    $('s-ask').disabled = false;
    $('s-ask').textContent = t('ask');
  }

  ask() {
    this.stopWorker();
    const level = toLevel(this.design);
    $('s-ask').disabled = true;
    $('s-ask').textContent = t('asking');
    const done = (sol) => {
      this.stopWorker();
      this.sol = sol;
      $('s-hint').textContent = sol ? t('solved')(num(sol.t), sol.got) : t('unsolved');
    };
    // Certaines pages interdisent les tâches de fond : le gardien cherche alors entre deux images.
    const slow = () => {
      this.worker?.terminate();
      const s = new Solver(level, { seed: 3 });
      const end = performance.now() + 12000;
      let on = true;
      this.worker = { terminate: () => { on = false; } };
      const step = () => {
        if (!on) return;
        s.run(12);
        if (performance.now() < end && s.bestStars?.got !== level.stars.length) setTimeout(step, 4);
        else done(s.bestStars && polish(level, s.bestStars, { rounds: 20 }));
      };
      step();
    };
    try {
      this.worker = new Worker(new URL('./solve-worker.js', import.meta.url), { type: 'module' });
      this.worker.onmessage = (e) => done(e.data);
      this.worker.onerror = slow;
      this.worker.postMessage({ level, ms: 14000 });
    } catch { slow(); }
  }

  /** L'objet sous le doigt, s'il y en a un. */
  hit(x, y) {
    const { R, G } = this.app;
    const d = this.design;
    const near = (ox, oy, r) => Math.hypot(ox - x, oy - y) < r;
    const s = G.sim;
    const out = [];
    d.stars.forEach((o) => near(o.x, o.y, 0.6) && out.push(['star', o]));
    if (near(s.boats[0].x, s.boats[0].y + 0.4, 1)) out.push(['boat', d.boat]);
    if (near(d.port.x, s.surfaceAt(d.port.x) + 0.5, 0.8)) out.push(['port', d.port]);
    d.bridges.forEach((o) => Math.abs(o.x - x) < 1.1 && y > o.y - 0.3 && y < o.y + 2 && out.push(['bridge', o]));
    d.clouds.forEach((o) => Math.abs(o.x - x) < 2 && Math.abs(R.heightAt(o.s) - y) < Math.max(0.8, 0.33 * (R.view.high - R.view.low)) && out.push(['cloud', o]));
    d.valves.forEach((o) => Math.abs(o.x - x) < 0.6 && y > s.groundAt(o.x) - 0.3 && y < 7.6 && out.push(['valve', o]));
    d.castles.forEach((o) => near(o.x, s.groundAt(o.x) + 0.5, 0.8) && out.push(['castle', o]));
    return out;
  }

  down(e) {
    if (this.grab || !$('s-code').hidden) return;
    const { R } = this.app;
    const [x, y] = R.toWorld(e.clientX, e.clientY);
    const d = this.design;
    const hits = this.hit(x, y);
    if (this.tool === 'erase') {
      const h = hits.find(([k]) => LISTS[k]);
      if (h) { d[LISTS[h[0]]] = d[LISTS[h[0]]].filter((o) => o !== h[1]); this.changed(); }
      return;
    }
    if (this.tool === 'ground') { this.grab = { id: e.pointerId, x, y, kind: 'ground' }; this.sculpt(x, y, x, y); return; }
    const mine = hits.find(([k]) => k === this.tool);
    let o = mine?.[1];
    if (!o) {
      if (this.tool === 'boat') o = d.boat;
      else if (this.tool === 'port') o = d.port;
      else {
        const list = d[LISTS[this.tool]];
        o = this.tool === 'valve' ? { x, dir: 1 } : this.tool === 'cloud' ? { x, s: 0.7 } : { x, y };
        if (list.length >= 3) list.shift();
        list.push(o);
      }
    }
    this.grab = { id: e.pointerId, x, y, kind: this.tool, o, old: !!mine, moved: false, dx: mine ? o.x - x : 0 };
    if (!mine) this.place(x, y);
  }

  move(e) {
    const g = this.grab;
    if (!g || g.id !== e.pointerId) return;
    const [x, y] = this.app.R.toWorld(e.clientX, e.clientY);
    if (g.kind === 'ground') { this.sculpt(g.x, g.y, x, y); g.x = x; g.y = y; return; }
    if (!g.moved && Math.hypot(x - g.x, y - g.y) < 0.2) return;
    g.moved = true;
    this.place(x + g.dx, y);
  }

  up(e) {
    const g = this.grab;
    if (!g || g.id !== e.pointerId) return;
    this.grab = null;
    // Un simple appui sur un objet déjà posé le change.
    if (g.old && !g.moved) {
      if (g.kind === 'boat') { const d = this.design; d.boat.kind = KINDS[(KINDS.indexOf(d.boat.kind) + 1) % KINDS.length]; d.port.open = d.boat.kind === 'baleine'; }
      if (g.kind === 'valve') g.o.dir *= -1;
      this.changed();
    }
  }

  place(x, y) {
    const { o, kind } = this.grab;
    const { R } = this.app;
    o.x = r1(clamp(x, 0.9, 15.1));
    if (kind === 'star' || kind === 'bridge') o.y = r1(clamp(y, 0.6, 8), 25);
    if (kind === 'cloud') o.s = Math.round(clamp(R.strengthAt(y), 0.2, 1) * 100) / 100;
    this.changed();
  }

  sculpt(x0, y0, x1, y1) {
    const { z } = this.design;
    const n = Math.max(1, Math.ceil(Math.abs(x1 - x0) / (STEP * 0.5)));
    for (let k = 0; k <= n; k++) {
      const x = x0 + ((x1 - x0) * k) / n; const y = y0 + ((y1 - y0) * k) / n;
      const i = Math.round(x / STEP);
      if (i >= 0 && i < POINTS) z[i] = Math.round(clamp(y, 0.2, 7) * 25) / 25;
    }
    this.changed();
  }
}
