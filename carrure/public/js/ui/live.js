// La série en plein écran : charger la barre, faire la série, voir le résultat, se reposer, choisir la suite.
//
//   load    la charge se règle au doigt, les disques glissent sur la barre, l'app dit ce qu'elle en pense
//   ready   quelques secondes pour se placer
//   set     la barre pivote : on suit les disques de face, le compte monte, la couleur aussi
//   result  la série est validée, le repos a commencé ; record ou pas, on peut corriger le compte
//   rest    on respire, et on choisit : plus léger, pareil ou plus lourd
//
// Tout ce qui se fait ici se fait aussi dans la liste des séries (ui/workout.js) : c'est la même séance, les mêmes
// données. L'app ne prétend rien mesurer : elle compte au rythme choisi, ou au doigt, et le compte se corrige.

import { h, s, clear, icon, button, iconButton, segmented } from './dom.js';
import { openSheet, sheetCount } from './shell.js';
import { t, tn, L, lang } from '../i18n.js';
import { state, persist } from '../store.js';
import { EX } from '../app.js';
import { stepFor, exerciseSeries, oneRepMax } from '../core/progression.js';
import { platesFor, PLATES, PLATES_LB, BAR } from '../core/plates.js';
import { PACES, READY, motionOf, repAt, effortColor, holdColor, effortLevel, wordFor, holdWord, bestMark, recordOf, describeLoad, describeGoal, nextChoices, breathAt } from '../core/live.js';
import { buzz, statusBar } from '../native.js';
import { openExercise } from './library.js';
import { weight, fromKg, toKg, unitLabel, clock, num } from './format.js';
import { onDisplayChange } from '../display.js';
import { primeAudio, chime, beat } from './sound.js';
import { reducedMotion } from './motion.js';
import { createScene, TONES } from './scene.js';

// L'horloge de l'écran. Les tests et les captures peuvent l'accélérer ou la tenir à la main.
export const time = { rate: 1, held: null, now() { return this.held ?? (performance.now() / 1000) * this.rate; } };

let me = null;       // l'écran ouvert : { hooks, el, scene, phase, item, ex, set… }

export const liveOpen = () => !!me;

const prefs = () => {
  const p = state.live && typeof state.live === 'object' ? state.live : {};
  return { on: !!p.on, pace: p.pace in PACES ? p.pace : 'normal', ready: READY.includes(p.ready) ? p.ready : 5, sound: p.sound !== false };
};
const setPref = patch => { state.live = { ...prefs(), ...patch }; persist(); };
export const livePreferred = () => prefs().on;

const kindOf = ex => (ex.unit !== 'weight' ? 'disc'
  : ex.equipment.includes('barbell') ? 'bar'
  : ex.equipment.includes('dumbbell') ? 'dumbbell'
  : ex.equipment.includes('kettlebell') ? 'kettlebell' : 'stack');

const isLb = () => state.units === 'lb';
// Le pas de la réglette, dans l'unité affichée : le même que dans la liste des séries.
const stepOf = ex => (ex.unit === 'time' ? 5 : ex.unit !== 'weight' ? 1 : isLb() ? (ex.equipment.includes('barbell') ? 5 : 2.5) : stepFor(ex) || 1);
const shown = v => num(v, 2);

// ---- Ouvrir, fermer -------------------------------------------------------------------------------------

// Le prochain exercice à faire : celui-ci tant qu'il lui reste des séries, puis les suivants, puis ceux qu'on a sautés.
function upNext(a) {
  for (let k = 0; k < a.items.length; k++) {
    const i = (a.cur + k) % a.items.length;
    const set = a.items[i].sets.findIndex(x => !x.done);
    if (set >= 0) return { item: i, set };
  }
  return null;
}

// hooks : complete(item, set), revise(item, set, avant), skipRest(), shiftRest(s), finish(), closed()
export function openLive(hooks, { resume = false } = {}) {
  if (me || !state.active || !upNext(state.active)) return;
  const canvas = h('canvas', { class: 'lv-canvas', 'aria-hidden': 'true' });
  const el = h('div', { id: 'live', class: 'iron', role: 'dialog', 'aria-label': t('live.open') }, canvas,
    h('div', { class: 'lv-top' }), h('div', { class: 'lv-stage' }), h('div', { class: 'lv-panel' }),
    h('p', { class: 'visually-hidden', id: 'live-say', role: 'status', 'aria-live': 'assertive' }));
  document.getElementById('app').append(el);
  me = { hooks, el, scene: createScene(canvas), raf: 0, last: 0, phase: null, fresh: true };
  setPref({ on: true });
  primeAudio();
  statusBar('DARK');
  me.scene.resize();
  me.off = onDisplayChange(() => relayout());
  window.addEventListener('resize', relayout);
  window.addEventListener('keydown', onKey);
  document.addEventListener('visibilitychange', onVisibility);
  if (resume && state.active.rest) showRest(); else { if (state.active.rest) hooks.skipRest(); showLoad(); }
  // Les chiffres se mesurent avec la police de l'app : on refait la mise en place quand elle est prête.
  document.fonts?.load('900 100px "Big Shoulders Display"').then(() => { if (me) relayout(); }, () => {});
}

export function closeLive({ list = false } = {}) {
  if (!me) return;
  cancelAnimationFrame(me.raf);
  clearTimeout(me.nap);
  me.off();
  window.removeEventListener('resize', relayout);
  window.removeEventListener('keydown', onKey);
  document.removeEventListener('visibilitychange', onVisibility);
  me.el.remove();
  const { hooks } = me;
  me = null;
  statusBar('DEFAULT');
  if (list) setPref({ on: false });
  hooks.closed();
}

function onKey(e) {
  if (!me || sheetCount()) return;
  if (e.key === 'Escape') { e.stopPropagation(); closeLive({ list: true }); }
  else if ((e.key === ' ' || e.key === 'Enter') && !e.target.closest?.('button, input')) { e.preventDefault(); touchStage(); }
}

// Écran éteint ou app quittée en pleine série : le rythme s'arrête et reprend au même endroit.
// Un maintien, lui, se mesure en temps réel : la personne tient toujours la position.
function onVisibility() {
  if (!me) return;
  if (document.visibilityState === 'hidden') me.away = time.now();
  else if (me.away) {
    if (me.phase === 'ready' || (me.phase === 'set' && me.ex.unit !== 'time')) me.t0 += time.now() - me.away;
    me.away = 0; wake();
  }
}

// ---- La boucle ------------------------------------------------------------------------------------------

function wake() {
  if (!me || me.raf) return;
  clearTimeout(me.nap);
  me.last = 0;
  me.raf = requestAnimationFrame(loop);
}
function loop() {
  if (!me) return;
  me.raf = 0;
  const now = time.now();
  const dt = me.last ? Math.min(0.1, Math.max(0, now - me.last)) : 1 / 60;
  // Pendant le repos, trente images par seconde suffisent : la batterie dure la séance.
  if (me.phase === 'rest' && me.last && dt < 1 / 32 && time.held === null) { me.raf = requestAnimationFrame(loop); return; }
  me.last = now;
  const ticking = me.step?.(now, dt);
  if (!me) return;
  const moving = me.scene.frame(now, dt);
  if (moving || ticking === true) me.raf = requestAnimationFrame(loop);
  else if (ticking === 'slow') me.nap = setTimeout(wake, 200);       // plus rien ne bouge, sauf un chrono à la seconde
}

const slot = name => {
  const el = me.el.querySelector(`[data-slot="${name}"]`);
  if (!el) return null;
  const a = el.getBoundingClientRect(), b = me.el.getBoundingClientRect();
  return { left: a.left - b.left, top: a.top - b.top, width: a.width, height: a.height };
};

function relayout() {
  if (!me) return;
  me.scene.resize();
  me.layout?.();
  wake();
}

const say = text => { const el = document.getElementById('live-say'); if (el) el.textContent = text; };

// Change d'écran : la barre du haut, la scène, les commandes. L'objet et les chiffres glissent de l'un à l'autre.
function stage(phase, { top, scene = [], panel = [], layout, step = null, ground = '' }) {
  me.phase = phase;
  me.el.dataset.phase = phase;
  if (ground) me.el.dataset.ground = ground; else delete me.el.dataset.ground;
  clear(me.el.querySelector('.lv-top')).append(...top);
  const st = clear(me.el.querySelector('.lv-stage'));
  st.append(...scene.filter(Boolean));
  st.onclick = touchStage;
  // Au doigt, toute la scène est le bouton : elle se présente comme tel aux lecteurs d'écran.
  const tap = phase === 'ready' ? t('live.ready_skip') : phase === 'set' && me.tap ? t('live.tap_hint') : null;
  for (const [k, v] of [['role', 'button'], ['tabindex', '0'], ['aria-label', tap]]) if (tap) st.setAttribute(k, v); else st.removeAttribute(k);
  clear(me.el.querySelector('.lv-panel')).append(...panel.filter(Boolean));
  me.step = step;
  me.layout = layout;
  layout();
  wake();
}

const box = (name, ...children) => h('div', { class: `lv-${name}`, 'data-slot': name }, children);

const showHow = () => openExercise(me.ex.id, { actions: close => [button(t('common.close'), close, { kind: 'primary' })] });

function header(sub, asks = false) {
  return [
    iconButton('list', t('live.list'), () => closeLive({ list: true }), { act: 'live-list' }),
    // Toucher le nom montre le geste et les consignes. Pas pendant la série : là, on ne touche que le compte.
    h(asks ? 'button' : 'div', { class: 'lv-title', ...(asks ? { type: 'button', 'data-act': 'live-how', 'aria-label': `${L(me.ex.name)}. ${t('w.how')}`, onclick: showHow } : {}) },
      h('strong', { text: L(me.ex.name) }), h('span', {}, sub, asks ? icon('info', 15) : null)),
    iconButton('gear', t('live.settings'), openPace, { act: 'live-settings' })
  ];
}

const setLabel = () => t('live.set_of', { n: me.set + 1, total: me.item.sets.length });
const unitWord = n => tn(me.ex.unit === 'time' ? 'live.seconds_unit' : 'live.reps_unit', n);

// ---- 1. Charger -----------------------------------------------------------------------------------------

function pick() {
  const a = state.active, next = upNext(a);
  a.cur = next.item;
  me.item = a.items[next.item];
  me.set = next.set;
  me.ex = EX.get(me.item.exId);
  me.best = bestMark(me.ex, state.history);
  me.step0 = stepOf(me.ex);
  persist();
  return me.item.sets[me.set];
}

function figure() {
  const { ex, item } = me, set = item.sets[me.set];
  const kind = kindOf(ex);
  const load = fromKg(set.w) ?? 0;
  const top = fromKg(Math.max(me.best?.w || 0, ...item.sets.map(x => x.w || 0))) || 0;
  me.scene.figure({ kind, unit: unitLabel(), comma: lang() === 'fr', load, cap: Math.max(isLb() ? 200 : 90, top * 1.35), tone: 'yellow', label: kind === 'disc' ? 'CARRURE' : shown(load) });
}

function showLoad() {
  const set = pick(), { ex, item } = me;
  const weighted = ex.unit === 'weight';
  if (weighted && (set.w === null || set.w === undefined)) {
    // Première fois : on part d'une charge légère, la barre à vide ou le premier cran.
    const start = ex.equipment.includes('barbell') ? (isLb() ? BAR.lb : BAR.kg) : me.step0 * (ex.equipment.includes('machine') || ex.equipment.includes('cable') ? 4 : 2);
    set.w = toKg(start);
  }
  if (!(set.r > 0)) set.r = item.target.repMax;
  persist();

  const max = weighted ? (isLb() ? 900 : 400) : ex.unit === 'time' ? 600 : 100;
  const min = weighted ? 0 : me.step0;
  let value = weighted ? fromKg(set.w) : set.r;
  me.free = value;                                            // position de la réglette, entre deux crans pendant le geste
  const suggested = weighted ? item.hint?.weight ?? null : item.hint?.reps ?? null;

  const line1 = h('span', {}), line2 = h('em', {});
  const plates = h('p', { class: 'lv-plates' });
  const dial = h('div', { class: 'lv-ruler', 'data-slot': 'ruler', role: 'slider', tabindex: '0', id: 'live-dial',
    'aria-label': weighted ? t('live.weight') : t('live.goal_label'), 'aria-valuemin': String(min), 'aria-valuemax': String(max) });

  const talk = () => {
    const v = weighted ? weight(set.w) : `${set.r}`;
    const key = weighted
      ? describeLoad(ex, { w: set.w, reps: set.r, suggested, best: me.best, step: isLb() ? me.step0 / 2.20462 : me.step0 })
      : describeGoal({ goal: set.r, suggested, best: me.best });
    const text = weighted ? t(`live.load.${key}`, { w: v }) : t(`live.goal.${key}`, { n: ex.unit === 'time' ? `${v} s` : v });
    const [a, b] = text.split('|');
    line1.textContent = a; line2.textContent = b;
    line2.className = key === 'record' ? 'is-record' : key === 'jump' ? 'is-jump' : '';
    dial.setAttribute('aria-valuenow', String(value));
    dial.setAttribute('aria-valuetext', `${weighted ? v : `${v} ${unitWord(set.r)}`}, ${b}`);
    if (weighted && ex.equipment.includes('barbell')) {
      const p = platesFor(value, isLb() ? BAR.lb : BAR.kg, isLb() ? PLATES_LB : PLATES);
      plates.textContent = !p || p.rest > 0.01 ? '' : p.perSide.length
        ? t('live.per_side', { what: p.perSide.flatMap(x => Array(x.n).fill(shown(x.kg))).join(' + ') }) : t('live.bar_only');
    }
  };

  // Un cran de plus ou de moins : le chiffre roule, les disques glissent, un petit coup dans la main.
  let lastBuzz = 0;
  const put = (v, free = v) => {
    v = Math.max(min, Math.min(max, Math.round(v * 100) / 100));
    me.free = Math.max(min, Math.min(max, free));
    if (v !== value) {
      const up = v > value;
      value = v;
      if (weighted) {
        set.w = toKg(v);
        // La charge choisie vaut pour les séries qui restent, tant que la personne n'en change pas.
        for (const x of item.sets.slice(me.set + 1)) if (!x.done) x.w = set.w;
      } else set.r = v;
      persist(); figure(); talk();
      me.scene.number(shown(v), { unit: numberUnit(), box: slot('num'), up });
      const now = performance.now();
      if (now - lastBuzz > 45) { buzz('LIGHT'); lastBuzz = now; }
    }
    me.scene.ruler({ value: me.free });
    wake();
  };
  const snap = v => Math.round(v / me.step0) * me.step0;
  // Un appui sur − ou + va au cran suivant, même si la charge était entre deux crans.
  const nudge = d => put(d > 0 ? Math.floor(value / me.step0 + 1 + 1e-6) * me.step0 : Math.ceil(value / me.step0 - 1 - 1e-6) * me.step0);
  const numberUnit = () => (weighted ? unitLabel() : ex.unit === 'time' ? 's' : '');

  dragRuler(dial, { get: () => me.free, put, snap });
  dial.addEventListener('keydown', e => {
    const d = { ArrowRight: 1, ArrowUp: 1, ArrowLeft: -1, ArrowDown: -1 }[e.key];
    if (d) { e.preventDefault(); nudge(d); }
  });

  const reps = weighted ? repsRow(set, () => { talk(); persist(); }) : null;
  const marks = [
    { v: weighted ? fromKg(suggested) : suggested, tone: 'yellow', label: t('live.tip') },
    { v: me.best ? (weighted ? fromKg(me.best.w) : me.best.r) : null, tone: 'red', label: t('live.best') }
  ];
  // Conseil et record au même endroit : une seule marque.
  if (marks[0].v !== null && marks[1].v !== null && Math.abs(marks[0].v - marks[1].v) < me.step0 * 3) marks.pop();

  me.scene.drain();
  me.scene.ring(false);
  me.scene.lift(0.5, 0);
  figure(); talk();
  stage('load', {
    top: header(setLabel(), true),
    scene: [h('h2', { class: 'lv-say' }, line1, line2), box('fig'), weighted && ex.equipment.includes('barbell') ? plates : null, box('num')],
    panel: [
      h('div', { class: 'lv-dial' },
        iconButton('minus', t('live.less'), () => nudge(-1), { act: 'live-less' }), dial,
        iconButton('plus', t('live.more'), () => nudge(1), { act: 'live-more' })),
      reps,
      button(t('live.go'), startReady, { kind: 'primary', act: 'live-go', class: 'wide', icon: 'play' })],
    layout() {
      me.scene.ruler({ box: slot('ruler'), value: me.free, step: me.step0, min, max, marks });
      me.scene.number(shown(value), { unit: numberUnit(), box: slot('num') });
      me.scene.word('');
      me.scene.place(slot('fig'), { turn: weighted ? 0 : 1, snap: me.fresh, inset: 7 });
      me.fresh = false;
    },
    // Après un geste rapide, la réglette continue un peu sur sa lancée et s'arrête sur un cran.
    step(now, dt) {
      if (!me.fling) return false;
      me.fling *= Math.exp(-dt * 4.2);
      const free = me.free + me.fling * dt;
      if (Math.abs(me.fling) < me.step0 * 1.2 || free <= min || free >= max) { me.fling = 0; put(snap(free)); return true; }
      put(snap(free), free);
      return true;
    }
  });
  say(`${line1.textContent}, ${line2.textContent}`);
}

// Le geste sur la réglette : on tire l'échelle sous le repère.
function dragRuler(el, { get, put, snap }) {
  let from = null;
  const PX = 13;
  el.addEventListener('pointerdown', e => {
    me.fling = 0;
    from = { x: e.clientX, v: get(), id: e.pointerId, last: e.clientX, at: performance.now(), speed: 0 };
    el.setPointerCapture?.(e.pointerId);
  });
  el.addEventListener('pointermove', e => {
    if (!from || e.pointerId !== from.id) return;
    const now = performance.now(), dt = Math.max(1, now - from.at) / 1000;
    from.speed = from.speed * 0.6 + ((from.last - e.clientX) / dt) * 0.4;
    from.last = e.clientX; from.at = now;
    const free = from.v + ((from.x - e.clientX) / PX) * me.step0;
    put(snap(free), free);
  });
  const end = e => {
    if (!from || e.pointerId !== from.id) return;
    const still = performance.now() - from.at > 80;
    const speed = still ? 0 : (from.speed / PX) * me.step0;
    from = null;
    if (Math.abs(speed) > me.step0 * 6 && !reducedMotion()) { me.fling = Math.max(-me.step0 * 90, Math.min(me.step0 * 90, speed)); wake(); }
    else put(snap(get()));
  };
  el.addEventListener('pointerup', end);
  el.addEventListener('pointercancel', end);
}

function repsRow(set, changed) {
  const value = h('strong', { id: 'live-reps', text: String(set.r) });
  const word = h('span', { text: unitWord(set.r) });
  const bump = d => {
    set.r = Math.max(1, set.r + d);
    value.textContent = String(set.r);
    word.textContent = unitWord(set.r);
    changed();
  };
  return h('div', { class: 'lv-reps', role: 'group', 'aria-label': t('live.goal_label') },
    iconButton('minus', `${t('live.less')} ${unitWord(2)}`, () => bump(-1), { act: 'reps-less' }),
    h('p', {}, value, word),
    iconButton('plus', `${t('live.more')} ${unitWord(2)}`, () => bump(1), { act: 'reps-more' }));
}

// ---- 2. Se placer, puis la série ------------------------------------------------------------------------

function touchStage() {
  if (!me) return;
  if (me.phase === 'ready') startSet();
  else if (me.phase === 'set' && me.tap) countTap();
}

const goalLine = () => {
  const set = me.item.sets[me.set];
  return `${setLabel()} · ${me.ex.unit === 'weight' && set.w > 0 ? `${weight(set.w)} × ` : ''}${set.r}${me.ex.unit === 'time' ? ' s' : ''}`;
};
const TRAVEL = 0.15;
const placeLive = () => me.scene.place(slot('fig'), { turn: 1, travel: me.ex.unit === 'time' || reducedMotion() ? 0 : TRAVEL, inset: me.ex.unit === 'time' ? 27 : 0 });

function startReady() {
  primeAudio();
  buzz('MEDIUM');
  const p = prefs();
  me.t0 = time.now();
  me.motion = motionOf(me.ex);
  me.tap = p.pace === 'tap' && me.ex.unit !== 'time';
  let left = p.ready, first = true;
  const from = me.ex.unit === 'time' ? 0.5 : me.motion.first === 'down' ? 1 : 0;
  me.scene.ruler({ box: null });
  me.scene.pour('blue', effortLevel(0, 1));
  const layout = () => {
    placeLive();
    me.scene.number(String(left), { box: slot('num'), up: false });
    me.scene.word(t('live.ready').toUpperCase(), slot('word'));
  };
  me.el.style.setProperty('--lv-on', TONES.blue.on);
  stage('ready', {
    top: header(goalLine()),
    scene: [box('fig'), box('num'), box('word')],
    panel: [h('p', { class: 'lv-note', text: me.tap ? t('live.tap_hint') : t('live.ready_skip') }),
      button(t('common.cancel'), showLoad, { act: 'live-cancel', class: 'wide solid' })],
    layout,
    step(now, dt) {
      const pos = me.pos ?? 0.5;
      me.pos = pos + (from - pos) * (1 - Math.exp(-dt * 5));
      me.scene.lift(me.pos, 0);
      const n = Math.max(0, Math.ceil(p.ready - (now - me.t0)));
      if (n !== left || first) {
        first = false; left = n;
        if (n === 0) { startSet(); return true; }
        me.scene.number(String(n), { box: slot('num'), up: false });
        if (n <= 3) { beat(n === 1); buzz('LIGHT'); }
        say(String(n));
      }
      return true;
    }
  });
}

function startSet() {
  const set = me.item.sets[me.set];
  me.goal = set.r;
  me.count = 0;
  me.t0 = time.now();
  me.pos = me.motion.first === 'down' ? 1 : 0;
  me.taps = -9;
  buzz('MEDIUM');
  if (me.ex.unit === 'time') holdSet(); else repSet();
}

// Les répétitions : la charge monte et descend au rythme choisi, et chaque passage en haut compte.
function repSet() {
  const { motion, goal } = me;
  const p = prefs(), dur = PACES[p.pace], loud = p.sound;
  const dots = goal <= 16 ? Array.from({ length: goal }, () => h('i', {})) : null;
  const leftText = h('strong', { text: String(goal) });
  const verb = h('strong', { text: '' });
  const bars = [h('i', {}, h('b', {})), h('i', {}, h('b', {}))];       // les deux temps du mouvement, dans l'ordre
  const names = motion.first === 'down' ? ['down', 'up'] : ['up', 'down'];
  const label = phase => t(phase === 'up' ? `live.move.${motion.verb}` : 'live.move.hold');
  let phaseWas = null, overAt = 0;

  const show = pop => {
    const left = goal - me.count;
    const key = left < 0 ? 'bonus' : wordFor(me.count, goal);
    const color = effortColor(me.count, goal);
    me.scene.pour(color, effortLevel(me.count, goal));
    me.el.style.setProperty('--lv-on', TONES[color].on);
    me.scene.number(String(me.count), { box: slot('num'), pop });
    me.scene.word(t(`live.word.${key}`).toUpperCase(), slot('word'));
    dots?.forEach((d, i) => { d.className = i < left ? 'on' : ''; });
    leftText.textContent = String(Math.max(0, left));
    me.el.dataset.count = String(me.count);
    say(pop ? `${me.count}. ${t(`live.word.${key}`)}` : t(`live.word.${key}`));
  };
  me.counted = () => {
    const left = goal - me.count;
    if (loud) { if (left === 0) chime(); else beat(left <= 2); }
    buzz(left <= 0 ? 'HEAVY' : 'MEDIUM');
    show(true);
  };

  stage('set', {
    top: header(goalLine()),
    scene: [box('fig'), box('num'), box('word')],
    panel: [
      h('div', { class: 'lv-tiles' },
        me.tap
          ? h('div', { class: 'lv-tile' }, h('span', { text: t('live.pace') }), h('strong', { text: t('live.pace.tap') }))
          : h('div', { class: 'lv-tile' }, h('p', {}, h('span', { text: t('live.pace') }), verb), h('div', { class: 'lv-beats' }, bars)),
        h('div', { class: 'lv-tile' }, h('p', {}, h('span', { text: t('live.left') }), leftText), dots ? h('div', { class: 'lv-dots' }, dots) : null)),
      button(t('live.finish_set'), () => endSet(me.count), { act: 'live-end', class: 'wide solid', icon: 'check' })],
    layout() { placeLive(); show(false); },
    step(now, dt) {
      let pos, over = false;
      if (me.tap) {
        // Au doigt : la charge fait un aller-retour rapide à chaque appui.
        const u = (now - me.taps) / 0.5;
        const swing = u < 1 ? Math.sin(Math.PI * Math.max(0, u)) : 0;
        pos = motion.first === 'down' ? 1 - swing : swing;
      } else {
        const r = repAt(now - me.t0, dur, motion.first, goal);
        pos = r.pos; over = r.over;
        if (r.phase !== phaseWas) { phaseWas = r.phase; verb.textContent = label(r.phase); }
        const i = names.indexOf(r.phase);
        bars.forEach((b, j) => { b.firstChild.style.transform = `scaleX(${over || j < i ? 1 : j > i ? 0 : r.k})`; });
        if (r.count > me.count) { me.count = r.count; me.counted(); }
      }
      me.scene.lift(pos, dt > 0 ? Math.max(-2, Math.min(2, (pos - me.pos) / dt)) : 0);
      me.pos = pos;
      if (over) { overAt ||= now; if (now - overAt > 1.4) { endSet(goal); return true; } }
      return true;
    }
  });
}

function countTap() {
  if (time.now() - me.taps < 0.25) return;      // deux appuis collés n'en font qu'un
  me.taps = time.now();
  me.count++;
  me.counted();
  wake();
}

// Un maintien : les secondes réellement tenues, avec un cercle qui se remplit jusqu'à l'objectif.
function holdSet() {
  const goal = me.goal, loud = prefs().sound;
  const left = h('strong', { text: clock(goal) });
  let was = -1, key = '';
  const show = sec => {
    const color = holdColor(sec, goal), next = holdWord(sec, goal);
    me.scene.pour(color, effortLevel(sec, goal));
    me.el.style.setProperty('--lv-on', TONES[color].on);
    me.scene.number(sec < 100 ? String(sec) : clock(sec), { box: slot('num') });
    me.scene.word(t(`live.word.${next}`).toUpperCase(), slot('word'));
    left.textContent = clock(Math.max(0, goal - sec));
    me.el.dataset.count = String(sec);
    if (next !== key) { key = next; say(t(`live.word.${next}`)); }
  };
  stage('set', {
    top: header(goalLine()),
    scene: [box('fig'), box('num'), box('word')],
    panel: [
      h('div', { class: 'lv-tiles one' }, h('div', { class: 'lv-tile' }, h('p', {}, h('span', { text: t('live.left_sec') }), left))),
      button(t('live.finish_set'), () => endSet(me.count), { act: 'live-end', class: 'wide solid', icon: 'check' })],
    layout() { placeLive(); show(Math.max(0, was)); },
    step(now) {
      const sec = now - me.t0, whole = Math.min(3600, Math.floor(sec));
      me.scene.ring(true, sec / goal, TONES.yellow.main);
      me.scene.lift(0.5, 0);
      if (whole !== was) {
        was = me.count = whole;
        if (whole === goal) { if (loud) chime(); buzz('HEAVY'); } else if (whole > goal - 4 && whole < goal && loud) beat(true);
        show(whole);
      }
      return true;
    }
  });
}

// ---- 3. Le résultat -------------------------------------------------------------------------------------

function endSet(count) {
  delete me.el.dataset.count;
  if (!(count > 0)) { showLoad(); return; }          // rien de fait : rien à enregistrer
  const { item, ex, set: index } = me;
  const set = item.sets[index];
  me.rest0 = item.sets.map(x => ({ w: x.w, r: x.r }));   // les séries suivantes telles qu'elles étaient, pour pouvoir corriger
  set.r = count;
  me.hooks.complete(state.active.cur, index);
  if (prefs().sound && recordOf(ex, set, state.history, item.sets.slice(0, index))) chime();
  showResult();
}

function showResult() {
  const { item, ex, set: index } = me;
  const a = state.active, set = item.sets[index];
  const weighted = ex.unit === 'weight';
  const next = upNext(a);
  const other = next && a.items[next.item] !== item;

  const title = h('h2', { class: 'lv-verdict' }), before = h('p', { class: 'lv-before' }), curve = h('div', { class: 'lv-curve' });
  const go = button('', () => { if (next) showRest(); else { const { hooks } = me; closeLive(); hooks.finish(); } }, { kind: 'primary', act: 'live-rest', class: 'wide' });
  const goText = go.querySelector('span') || go.appendChild(h('span', {}));
  goText.id = 'live-rest-label';
  const goLabel = () => {
    const left = a.rest ? (a.rest.until - Date.now()) / 1000 : 0;
    const text = !next ? t('w.finish') : left > 0 ? `${t('live.to_rest')} ${clock(left)}` : other ? t('live.to_next') : t('w.next');
    if (goText.textContent !== text) goText.textContent = text;
  };

  let record = null;
  const judge = first => {
    record = recordOf(ex, set, state.history, item.sets.slice(0, index));
    me.el.style.setProperty('--lv-on', record ? TONES.yellow.on : TONES.red.on);
    if (record) me.el.dataset.ground = 'yellow'; else delete me.el.dataset.ground;
    title.textContent = t(record ? 'live.record' : 'live.result');
    before.textContent = record
      ? t('live.previous', { what: weighted ? `${weight(record.previous.w)} × ${record.previous.r}` : ex.unit === 'time' ? `${record.previous.r} s` : String(record.previous.r) })
      : t('live.fix');
    if (record) me.scene.pour('yellow', 1.12); else me.scene.drain();
    statusBar(record ? 'LIGHT' : 'DARK');
    clear(curve).append(...strengthCurve(ex, item));
    if (!first) wake();
    say(`${title.textContent}. ${weighted ? `${weight(set.w)} × ` : ''}${set.r}`);
  };
  const reps = repsRow(set, () => {
    // Le compte corrigé change ce que l'app conseille pour la suite : on repart de l'état d'avant la série.
    me.hooks.revise(a.cur, index, me.rest0);
    judge(false);
    me.scene.number(big(), { unit: bigUnit(), box: slot('num') });
  });
  const big = () => (weighted ? shown(fromKg(set.w)) : String(set.r));
  const bigUnit = () => (weighted ? unitLabel() : ex.unit === 'time' ? 's' : '');

  judge(true);
  me.scene.ring(false);
  stage('result', {
    top: header(setLabel()),
    scene: [title, box('fig'), box('num')],
    panel: [reps, before, curve, go],
    ground: record ? 'yellow' : '',
    layout() {
      me.scene.lift(0.5, 0);
      me.pos = 0.5;
      me.scene.place(slot('fig'), { turn: 1, inset: 5 });
      me.scene.word('');
      me.scene.number(big(), { unit: bigUnit(), box: slot('num') });
    },
    step() { goLabel(); return 'slow'; }
  });
  goLabel();
}

// La courbe de l'exercice, séance après séance, avec le point du jour au bout. Rien d'inventé : l'historique, et c'est tout.
function strengthCurve(ex, item) {
  const done = item.sets.filter(x => x.done && x.r > 0);
  const today = Math.max(0, ...done.map(x => (ex.unit === 'weight' ? oneRepMax(x.w, x.r) : x.r)));
  const pts = [...exerciseSeries(state.history, ex).slice(-7).map(p => p.v), today];
  if (pts.length < 2 || !(today > 0)) return [h('p', { class: 'lv-caption', text: t('live.curve.first') })];
  const W = 340, H = 92, padX = 14, lo = Math.min(...pts), hi = Math.max(...pts), span = hi - lo || 1;
  const X = i => padX + (i / (pts.length - 1)) * (W - 2 * padX);
  const Y = v => 74 - ((v - lo) / span) * 46;
  const show = v => (ex.unit === 'weight' ? weight(Math.round(v)) : ex.unit === 'time' ? `${v} s` : String(v));
  const caption = t(ex.unit === 'weight' ? 'live.curve.e1rm' : ex.unit === 'time' ? 'live.curve.time' : 'live.curve.reps');
  const d = pts.map((v, i) => `${i ? 'L' : 'M'}${X(i).toFixed(1)} ${Y(v).toFixed(1)}`).join('');
  const last = pts.length - 1;
  return [
    s('svg', { viewBox: `0 0 ${W} ${H}`, role: 'img', 'aria-label': `${caption}, ${pts.map(show).join(', ')}` },
      s('path', { d, class: 'c-line', pathLength: '1' }),
      pts.map((v, i) => s('circle', { cx: X(i), cy: Y(v), r: i === last ? 7 : 4, class: i === last ? 'c-now' : 'c-dot' })),
      s('text', { x: X(0) - 6, y: Y(pts[0]) - 11, class: 'c-text' }, show(pts[0])),
      s('text', { x: X(last) + 8, y: Y(today) - 14, class: 'c-text now', 'text-anchor': 'end' }, show(today))),
    h('p', { class: 'lv-caption', text: caption })
  ];
}

// ---- 4. Le repos, et la suite ---------------------------------------------------------------------------

function showRest() {
  const a = state.active;
  if (!a.rest) { showLoad(); return; }
  statusBar('DARK');
  // En revenant dans l'app pendant un repos, l'exercice de référence est le dernier où une série a été faite.
  if (!me.item) { me.item = a.items[a.cur]; me.ex = EX.get(me.item.exId); me.set = Math.max(0, me.item.sets.map(x => !!x.done).lastIndexOf(true)); me.step0 = stepOf(me.ex); figure(); }
  const { item, ex } = me;
  const next = upNext(a);
  const same = a.items[next.item] === item;
  const done = item.sets[me.set];
  const weighted = ex.unit === 'weight';
  me.el.style.setProperty('--lv-on', TONES.blue.on);

  let after;
  if (same && done?.done) {
    const following = item.sets[next.set];
    const advice = following && weighted && following.w !== null ? (following.w > done.w + 0.01 ? 'too_easy' : following.w < done.w - 0.01 ? 'too_heavy' : null) : null;
    const list = nextChoices(ex, item.target, { w: weighted ? fromKg(done.w) : null, r: done.r }, { step: me.step0, advice });
    const cards = h('div', { class: 'lv-cards', role: 'radiogroup', 'aria-label': t('live.next_title') });
    const choose = (c, el, quiet) => {
      for (const x of item.sets.slice(next.set)) if (!x.done) { if (weighted) x.w = toKg(c.w); x.r = c.r; }
      item.live = null;
      persist();
      for (const other of cards.children) other.setAttribute('aria-checked', String(other === el));
      if (!quiet) { buzz('LIGHT'); if (weighted) { me.scene.figure({ load: c.w, label: shown(c.w) }); wake(); } }
    };
    for (const c of list) {
      const name = t(!weighted && c.id !== 'same' ? `live.choice.${c.id}_reps` : `live.choice.${c.id}`);
      const el = h('button', { type: 'button', role: 'radio', class: 'lv-card', 'aria-checked': 'false', 'data-choice': c.id, onclick: () => choose(c, el) },
        h('span', { class: 'lv-card-name', text: name }),
        h('strong', { text: weighted ? shown(c.w) : String(c.r) }),
        h('span', { class: 'lv-card-reps', text: weighted ? `× ${c.r}` : unitWord(c.r) }),
        c.best ? h('em', { text: t('live.advised') }) : null);
      cards.append(el);
      if (c.best) choose(c, el, true);
    }
    after = [h('h3', { class: 'lv-next', text: t('live.next_title') }), cards];
  } else {
    const it = a.items[next.item], x = it.sets[next.set], nx = EX.get(it.exId);
    after = [h('div', { class: 'lv-upnext' },
      h('span', { text: t('live.next_ex') }), h('strong', { text: L(nx.name) }),
      h('p', { text: `${it.sets.filter(y => !y.done).length} × ${x.r ?? it.target.repMax}${nx.unit === 'time' ? ' s' : ''}${nx.unit === 'weight' && x.w ? ` · ${weight(x.w)}` : ''}` }))];
  }

  let shownPhase = '', high = false;
  const seconds = () => (a.rest ? Math.max(0, (a.rest.until - Date.now()) / 1000) : 0);
  const t0 = time.now();
  me.scene.pour('blue', 0.14);
  stage('rest', {
    top: header(t('rest.label')),
    scene: [box('word'), box('fig'), box('num')],
    panel: [...after,
      h('div', { class: 'lv-restrow' },
        button('−15 s', () => { me.hooks.shiftRest(-15); wake(); }, { act: 'live-rest-minus', class: 'solid' }),
        button('+15 s', () => { me.hooks.shiftRest(15); wake(); }, { act: 'live-rest-plus', class: 'solid' })),
      button(t('live.im_ready'), () => { me.hooks.skipRest(); showLoad(); }, { kind: 'primary', act: 'live-ready', class: 'wide' })],
    layout() {
      me.scene.lift(0.5, 0);
      me.scene.place(slot('fig'), { turn: 1, inset: 27 });
      me.scene.number(clock(seconds()), { box: slot('num'), up: false });
      me.scene.word(t(shownPhase === 'out' ? 'live.breathe_out' : 'live.breathe_in').toUpperCase(), slot('word'));
    },
    step(now) {
      if (!a.rest) { showLoad(); return true; }                    // le chrono est fini : retour à la charge
      const left = seconds(), b = breathAt(now - t0);
      me.scene.ring(true, left / a.rest.total, TONES.yellow.main);
      me.scene.number(clock(left), { box: slot('num'), up: false });
      if (b.phase !== shownPhase) { shownPhase = b.phase; me.scene.word(t(b.phase === 'in' ? 'live.breathe_in' : 'live.breathe_out').toUpperCase(), slot('word')); }
      if (!reducedMotion()) me.scene.pour('blue', 0.1 + 0.14 * b.k);
      if (left <= 3.2 && !high) { high = true; buzz('LIGHT'); }
      return true;
    }
  });
  say(`${t('rest.label')} ${clock(seconds())}`);
}

// ---- Les réglages ---------------------------------------------------------------------------------------

function openPace() {
  openSheet({
    title: t('live.pace_title'), id: 'pace',
    build: close => {
      const p = prefs();
      const paces = h('div', { class: 'options', role: 'radiogroup', 'aria-label': t('live.pace') },
        Object.keys(PACES).map(id => h('button', { type: 'button', role: 'radio', class: `option ${p.pace === id ? 'on' : ''}`, 'aria-checked': String(p.pace === id), 'data-v': id,
          onclick: e => { setPref({ pace: id }); for (const x of paces.children) { const on = x === e.currentTarget; x.classList.toggle('on', on); x.setAttribute('aria-checked', String(on)); } } },
          h('span', { class: 'option-text' }, h('strong', { text: t(`live.pace.${id}`) }), h('span', { text: t(`live.pace_d.${id}`) })))));
      const group = (label, options, key) => {
        const wrap = h('div', {});
        const paint = () => clear(wrap).append(segmented(options, prefs()[key], v => { setPref({ [key]: v }); paint(); }, { label }));
        paint();
        return h('div', { class: 'field' }, h('p', { class: 'label', text: label }), wrap);
      };
      return [
        h('p', { class: 'fine', text: t('live.pace_text') }), paces,
        group(t('live.ready_time'), READY.map(n => ({ value: n, label: `${n} s` })), 'ready'),
        group(t('live.sound'), [{ value: true, label: t('live.sound_on') }, { value: false, label: t('live.sound_off') }], 'sound'),
        button(t('common.close'), close, { kind: 'primary', act: 'ok', class: 'wide' })];
    }
  });
}

// Pour les tests et les captures : où en est l'écran, et son horloge.
Object.assign(window.__carrure ||= {}, { live: { time, phase: () => me?.phase ?? null, scene: () => me?.scene.state, wake } });
