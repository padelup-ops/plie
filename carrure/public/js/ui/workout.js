// La séance guidée : un exercice à la fois, ses séries, la charge conseillée, le chrono de repos.
// Tout ce qui est saisi est enregistré au fur et à mesure : fermer l'app ne fait rien perdre.

import { h, clear, icon, button, iconButton } from './dom.js';
import { openSheet, confirmDialog, toast, closeAllSheets } from './shell.js';
import { t, tn, L } from '../i18n.js';
import { state, update, persist } from '../store.js';
import { EX, EXERCISES, app, finishWorkout, discardWorkout, addToWorkout, swapInWorkout } from '../app.js';
import { MUSCLES } from '../data/schema.js';
import { alternatives, usable, normalizeProfile, DEFAULT_PROFILE } from '../core/program.js';
import { adjustAfterSet, stepFor, performances } from '../core/progression.js';
import { platesFor, PLATES_LB, BAR } from '../core/plates.js';
import { buzz, keepAwake } from '../native.js';
import { weight, fromKg, toKg, unitLabel, clock, repRange, minutes, bigWeight, ago, num } from './format.js';
import { openExercise, pickExercise } from './library.js';
import { hasMove, moveFigure } from './moves.js';
import { bodyMap, musclesClass } from './bodymap.js';
import { chime, primeAudio } from './sound.js';
import { openLive, closeLive, liveOpen, livePreferred } from './live.js';

const el = () => document.getElementById('workout');
let ticker = null;

export function workoutOpen() { return !el().hidden; }

export function openWorkout() {
  if (!state.active) return;
  el().hidden = false;
  document.body.classList.add('in-workout');
  keepAwake(true);
  draw();
  clearInterval(ticker);
  ticker = setInterval(tick, 250);
  // La personne s'entraîne en plein écran : sa séance s'ouvre directement ainsi.
  if (livePreferred()) goLive({ resume: true });
}

// La série en plein écran (ui/live.js) : même séance, mêmes règles ; seul l'écran change.
function goLive(options) {
  openLive({
    complete(itemIndex, setIndex) { validate(itemIndex, setIndex); draw(); },
    revise(itemIndex, setIndex, before) {
      const item = state.active.items[itemIndex];
      item.sets.forEach((x, i) => { if (i > setIndex && before[i]) Object.assign(x, before[i]); });
      settle(item, setIndex);
      persist(); draw();
    },
    skipRest() { state.active.rest = null; persist(); tick(); },
    shiftRest,
    finish,
    closed: () => { if (state.active && workoutOpen()) draw(); }
  }, options);
}

// Réduit la séance : elle reste en cours, un bandeau permet d'y revenir.
export function minimizeWorkout() {
  closeLive();
  el().hidden = true;
  document.body.classList.remove('in-workout');
  clearInterval(ticker);
  keepAwake(false);
  app.render();
}

function hintText(item, ex) {
  const hnt = item.hint;
  if (!hnt) return '';
  const p = { w: hnt.weight !== null ? weight(hnt.weight) : '', r: hnt.reps, max: item.target.repMax };
  if (ex.unit !== 'weight' && hnt.note === 'reps') return t(ex.unit === 'time' ? 'hint.seconds' : 'hint.reps_only', p);
  if (ex.unit !== 'weight' && hnt.note === 'first') return t(ex.unit === 'time' ? 'hint.first_time' : 'hint.first_body', p);
  return t(`hint.${hnt.note}`, p);
}

function restRemaining() {
  const r = state.active?.rest;
  return r ? (r.until - Date.now()) / 1000 : 0;
}

function tick() {
  const a = state.active;
  if (!a) return;
  const elapsed = document.getElementById('w-elapsed');
  if (elapsed) elapsed.textContent = clock((Date.now() - new Date(a.start).getTime()) / 1000);
  const boardTime = document.getElementById('b-elapsed');
  if (boardTime) boardTime.textContent = elapsed?.textContent || '';
  const dock = document.getElementById('rest-dock');
  if (!dock) return;
  const board = document.getElementById('w-board');
  if (!a.rest) { dock.hidden = true; board?.classList.remove('resting'); return; }
  const left = restRemaining();
  if (left <= 0) {
    a.rest = null; persist();
    dock.hidden = true;
    board?.classList.remove('resting');
    buzz('HEAVY'); chime();
    if (!liveOpen()) toast(t('rest.done'));
    return;
  }
  const share = `${Math.max(0, Math.min(100, (left / a.rest.total) * 100))}%`;
  dock.hidden = false;
  dock.querySelector('.rest-time').textContent = clock(left);
  dock.querySelector('.rest-bar span').style.width = share;
  if (board) {
    board.classList.add('resting');
    board.querySelector('.b-clock').textContent = clock(left);
    board.querySelector('.b-bar span').style.width = share;
  }
}

function startRest(seconds) {
  state.active.rest = { until: Date.now() + seconds * 1000, total: seconds };
  persist();
  tick();
}

function shiftRest(delta) {
  const r = state.active.rest;
  if (!r) return;
  r.until += delta * 1000;
  r.total = Math.max(r.total, restRemaining());
  persist(); tick();
}

function stepper(value, step, min, onchange, label, id, decimals) {
  const input = h('input', { type: 'number', inputmode: decimals ? 'decimal' : 'numeric', id, class: 'num', value: value ?? '',
    min: String(min), step: 'any', 'aria-label': label, placeholder: '–',
    onchange: e => { const v = e.target.value === '' ? null : Math.max(min, Number(e.target.value)); onchange(v); },
    onfocus: e => e.target.select() });
  const bump = d => {
    const cur = input.value === '' ? 0 : Number(input.value);
    const next = Math.max(min, Math.round((cur + d) * 100) / 100);
    input.value = next;
    onchange(next);
  };
  return h('div', { class: 'stepper' },
    iconButton('minus', `${label} −`, () => bump(-step), { size: 18, class: 'step' }),
    input,
    iconButton('plus', `${label} +`, () => bump(step), { size: 18, class: 'step' }));
}

function platesLine(ex, kg) {
  if (!ex.equipment.includes('barbell') || !(kg > 0)) return null;
  const p = state.units === 'lb' ? platesFor(fromKg(kg), BAR.lb, PLATES_LB) : platesFor(kg);
  if (!p || !p.perSide.length || p.rest > 0.01) return null;
  return h('p', { class: 'plates', 'aria-label': t('w.plates') },
    h('span', { class: 'plates-label', text: t('w.plates') }),
    p.perSide.flatMap(x => Array.from({ length: x.n }, () => h('span', { class: `plate ${x.color}`, text: num(x.kg, 2) }))));
}

// Le tableau d'affichage : ce qui se lit de loin (l'exercice, la série à faire, le chrono de repos).
// Il ne s'affiche que lorsque l'écran se partage en deux : iPhone Duo posé à moitié plié (la moitié debout
// devient le tableau, la moitié à plat garde les commandes) ou écran bas et large. Ailleurs, l'en-tête de
// l'exercice dit la même chose : aucune information ni aucun bouton ne dépend de la façon de tenir l'appareil.
function board(a, item, ex) {
  const n = item.sets.findIndex(x => !x.done);
  const set = n >= 0 ? item.sets[n] : null;
  const reps = repRange(item.target, ex);
  const goal = set
    ? (ex.unit === 'weight' && set.w !== null && set.w !== undefined ? `${weight(set.w)} × ${reps}` : `${reps}${ex.unit === 'time' ? '' : ` ${t('w.reps').toLowerCase()}`}`)
    : '';
  const after = a.items[a.cur + 1];
  const big = set ? t('board.set', { n: n + 1, total: item.sets.length }) : t('board.done');
  const sub = set ? goal : after ? t('board.then', { what: L(EX.get(after.exId).name) }) : t('board.last');
  return h('section', { class: 'w-board iron', id: 'w-board', 'aria-label': t('board.label') },
    h('p', { class: 'b-top' },
      h('span', { text: t('w.position', { n: a.cur + 1, total: a.items.length }) }),
      h('span', { id: 'b-elapsed', class: 'b-elapsed', text: '0:00' })),
    h('h2', { class: 'b-name', text: L(ex.name) }),
    h('div', { class: 'b-now' },
      h('strong', { class: 'b-big', text: big }),
      h('span', { class: 'b-sub', text: sub })),
    h('div', { class: 'b-rest', role: 'timer', 'aria-label': t('rest.label') },
      h('span', { class: 'b-rest-label', text: t('rest.label') }),
      h('strong', { class: 'b-clock', text: '0:00' }),
      h('div', { class: 'b-bar' }, h('span', {})),
      set ? h('span', { class: 'b-sub', text: t('board.then', { what: `${t('board.set', { n: n + 1, total: item.sets.length }).toLowerCase()} · ${goal}` }) }) : null));
}

function draw() {
  const a = state.active;
  const root = clear(el());
  if (!a) { minimizeWorkout(); return; }
  if (!a.items.length) {
    root.classList.add('empty-workout');
    root.append(topBar(a), h('div', { class: 'w-body' },
      h('p', { class: 'empty', text: t('w.empty') }),
      button(t('w.add_exercise'), addExercise, { kind: 'primary', icon: 'plus', act: 'add-exercise' })));
    return;
  }
  root.classList.remove('empty-workout');
  a.cur = Math.max(0, Math.min(a.cur, a.items.length - 1));
  const item = a.items[a.cur];
  const ex = EX.get(item.exId);
  const isLast = a.cur === a.items.length - 1;
  const allDone = item.sets.length > 0 && item.sets.every(x => x.done);

  const pills = h('div', { class: 'w-pills', role: 'tablist', 'aria-label': t('w.exercises') },
    a.items.map((it, i) => {
      const done = it.sets.length && it.sets.every(x => x.done);
      const part = it.sets.some(x => x.done);
      return h('button', { type: 'button', role: 'tab', 'aria-selected': String(i === a.cur), 'data-i': String(i),
        class: `pill ${i === a.cur ? 'on' : ''} ${done ? 'done' : part ? 'part' : ''}`, title: L(EX.get(it.exId).name),
        onclick: () => { a.cur = i; persist(); draw(); } }, done ? icon('check', 14) : String(i + 1));
    }),
    h('button', { type: 'button', class: 'pill add', 'aria-label': t('w.add_exercise'), 'data-act': 'add-exercise', onclick: addExercise }, icon('plus', 14)));

  const last = performances(state.history, ex.id, 1)[0];
  const head = h('div', { class: 'w-ex-head' },
    h('div', { class: 'w-ex-top' },
      h('div', { class: 'w-ex-id' },
        h('p', { class: 'eyebrow', text: t('w.position', { n: a.cur + 1, total: a.items.length }) }),
        h('h2', { text: L(ex.name) }),
        h('p', { class: 'row-sub', text: ex.primary.map(m => L(MUSCLES[m])).join(', ') }),
        h('p', { class: 'target' },
          h('strong', { text: `${item.target.sets} × ${repRange(item.target, ex)}` }),
          h('span', { text: t('w.rest', { t: clock(item.target.rest) }) }))),
      hasMove(ex.id) ? moveFigure(ex.id, { name: L(ex.name), small: true }) : null),
    h('p', { class: 'hint', id: 'w-hint' }, icon('info', 16), h('span', { text: item.live || hintText(item, ex) })),
    last ? h('p', { class: 'fine', text: t('ex.last', { when: ago(last.date),
      sets: last.sets.map(x => ex.unit === 'weight' ? `${weight(x.w, false)}×${x.r}` : x.r).join(' · ') }) }) : null,
    h('div', { class: 'w-ex-actions' },
      button(t('w.how'), () => openExercise(ex.id, { actions: close => [button(t('common.close'), close, { kind: 'primary' })] }), { icon: 'info', act: 'how' }),
      button(t('w.swap'), () => swap(a.cur), { icon: 'swap', act: 'swap' }),
      button(t('w.remove'), () => removeItem(a.cur), { icon: 'trash', act: 'remove' })));

  const step = ex.unit === 'weight' ? (state.units === 'lb' ? (ex.equipment.includes('barbell') ? 5 : 2.5) : (stepFor(ex) || 1)) : 0;
  const rows = h('div', { class: 'sets', role: 'list' },
    h('div', { class: 'set-row head', 'aria-hidden': 'true' },
      h('span', { text: t('w.set') }),
      ex.unit === 'weight' ? h('span', { text: unitLabel() }) : null,
      h('span', { text: ex.unit === 'time' ? t('w.seconds') : t('w.reps') }), h('span', {})),
    item.sets.map((set, i) => {
      const row = h('div', { class: `set-row ${set.done ? 'done' : ''}`, role: 'listitem', 'data-set': String(i) },
        h('span', { class: 'set-n', text: String(i + 1) }),
        ex.unit === 'weight' ? stepper(fromKg(set.w), step, 0, v => { set.w = toKg(v); persist(); refreshPlates(); }, t('w.weight_n', { n: i + 1 }), `w-${a.cur}-${i}`, true) : null,
        stepper(set.r, ex.unit === 'time' ? 5 : 1, 0, v => { set.r = v === null ? null : Math.round(v); persist(); }, t('w.reps_n', { n: i + 1 }), `r-${a.cur}-${i}`, false),
        h('button', { type: 'button', class: `check ${set.done ? 'on' : ''}`, 'aria-pressed': String(!!set.done), 'data-act': 'check',
          'aria-label': t(set.done ? 'w.undo_set' : 'w.validate_set', { n: i + 1 }), onclick: () => toggleSet(a.cur, i) }, icon('check', 22)));
      return row;
    }));

  const platesBox = h('div', { id: 'w-plates' });
  const refreshPlates = () => {
    const next = item.sets.find(x => !x.done) || item.sets[item.sets.length - 1];
    clear(platesBox);
    const line = next ? platesLine(ex, next.w) : null;
    if (line) platesBox.append(line);
  };
  refreshPlates();

  // Tant qu'il reste une série, le grand bouton la lance en plein écran ; précédent et suivant l'encadrent.
  const todo = item.sets.findIndex(x => !x.done);
  const side = todo >= 0 ? 'side' : '';
  const foot = h('div', { class: 'w-foot' },
    button(side ? '' : t('w.prev'), () => { a.cur--; persist(); draw(); }, { icon: 'back', act: 'prev', disabled: a.cur === 0, class: side, aria: t('w.prev') }),
    side ? button(t('live.start', { n: todo + 1 }), () => goLive(), { kind: 'primary', icon: 'play', act: 'live' }) : null,
    isLast
      ? button(side ? '' : t('w.finish'), finish, { kind: allDone ? 'primary' : 'ghost', icon: 'check', act: 'finish', class: side, aria: t('w.finish') })
      : button(side ? '' : t('w.next'), () => { a.cur++; persist(); draw(); }, { kind: allDone ? 'primary' : 'ghost', icon: 'next', act: 'next', class: `icon-right ${side}`, aria: t('w.next') }));

  const dock = h('div', { class: 'rest-dock', id: 'rest-dock', hidden: !a.rest, role: 'timer', 'aria-label': t('rest.label') },
    h('div', { class: 'rest-bar' }, h('span', {})),
    h('div', { class: 'rest-row' },
      h('div', {}, h('span', { class: 'rest-label', text: t('rest.label') }), h('strong', { class: 'rest-time', text: '0:00' })),
      h('div', { class: 'rest-actions' },
        button('−15 s', () => shiftRest(-15), { act: 'rest-minus' }),
        button('+15 s', () => shiftRest(15), { act: 'rest-plus' }),
        button(t('rest.skip'), () => { a.rest = null; persist(); tick(); }, { kind: 'primary', act: 'rest-skip' }))));

  // L'exercice d'un côté, les séries de l'autre : deux pages sur le Duo ouvert, une seule colonne ailleurs.
  root.append(board(a, item, ex), topBar(a), pills, h('div', { class: 'w-body' },
    h('div', { class: 'w-page a' }, head),
    h('div', { class: 'w-page b' }, rows,
      h('div', { class: 'w-set-actions' },
        button(t('w.add_set'), () => { const prev = item.sets[item.sets.length - 1]; item.sets.push({ w: prev?.w ?? null, r: prev?.r ?? item.target.repMax, done: false }); persist(); draw(); }, { icon: 'plus', act: 'add-set' }),
        item.sets.length > 1 ? button(t('w.remove_set'), () => { item.sets.pop(); persist(); draw(); }, { icon: 'minus', act: 'remove-set' }) : null),
      platesBox)), foot, dock);
  tick();
}

function topBar(a) {
  return h('header', { class: 'w-top' },
    iconButton('down', t('w.minimize'), minimizeWorkout, { act: 'minimize' }),
    h('div', { class: 'w-title' },
      h('strong', { text: L(a.name) + (a.light ? ` · ${t('w.light')}` : '') }),
      h('span', { id: 'w-elapsed', class: 'elapsed', text: '0:00' })),
    button(t('w.end'), finish, { kind: 'ghost', act: 'end' }));
}

function toggleSet(itemIndex, setIndex) {
  primeAudio();
  const a = state.active;
  const item = a.items[itemIndex];
  const ex = EX.get(item.exId);
  const set = item.sets[setIndex];
  if (set.done) { set.done = false; persist(); draw(); return; }
  if (!(set.r > 0)) { toast(t(ex.unit === 'time' ? 'w.need_seconds' : 'w.need_reps')); document.getElementById(`r-${itemIndex}-${setIndex}`)?.focus(); return; }
  if (ex.unit === 'weight' && (set.w === null || set.w === undefined)) { toast(t('w.need_weight')); document.getElementById(`w-${itemIndex}-${setIndex}`)?.focus(); return; }
  buzz();
  validate(itemIndex, setIndex);
  draw();
}

// Valide une série : ce qu'elle change pour les suivantes, puis le repos.
function validate(itemIndex, setIndex) {
  const a = state.active, item = a.items[itemIndex];
  item.sets[setIndex].done = true;
  settle(item, setIndex);
  const lastOfAll = itemIndex === a.items.length - 1 && item.sets.every(x => x.done);
  if (!lastOfAll) startRest(item.target.rest);
  persist();
}

function settle(item, setIndex) {
  const ex = EX.get(item.exId), set = item.sets[setIndex];
  // La charge validée devient celle des séries suivantes encore vides.
  for (const next of item.sets.slice(setIndex + 1)) if (!next.done && (next.w === null || next.w === undefined)) next.w = set.w;
  // Série bien trop facile ou trop dure : on ajuste la suite.
  const adj = adjustAfterSet(ex, item.target, set);
  item.live = null;
  if (adj) {
    let changed = false;
    for (const next of item.sets.slice(setIndex + 1)) if (!next.done) { next.w = adj.weight; changed = true; }
    if (changed) item.live = t(`hint.${adj.note}`, { w: weight(adj.weight) });
  }
}

function swap(itemIndex) {
  const a = state.active;
  const cur = a.items[itemIndex];
  const others = a.items.map(it => it.exId);
  const list = alternatives(cur.exId, state.profile || DEFAULT_PROFILE, EXERCISES, others);
  pickExercise({ title: t('w.swap_title'), note: t('w.swap_note'), items: list, onPick: ex => { swapInWorkout(itemIndex, ex.id); draw(); } });
}

function addExercise() {
  const a = state.active;
  const have = new Set(a.items.map(it => it.exId));
  const profile = normalizeProfile(state.profile || DEFAULT_PROFILE);
  const list = EXERCISES.filter(e => !have.has(e.id) && usable(e, { ...profile, level: 3 }));
  pickExercise({ title: t('w.add_exercise'), items: list, onPick: ex => { addToWorkout(ex.id); state.active.cur = state.active.items.length - 1; persist(); draw(); } });
}

async function removeItem(itemIndex) {
  const a = state.active;
  const ex = EX.get(a.items[itemIndex].exId);
  if (a.items[itemIndex].sets.some(x => x.done)) {
    const ok = await confirmDialog({ title: t('w.remove_title'), text: t('w.remove_text', { name: L(ex.name) }), yes: t('w.remove'), danger: true });
    if (!ok) return;
  }
  update(s => { s.active.items.splice(itemIndex, 1); s.active.cur = Math.max(0, Math.min(s.active.cur, s.active.items.length - 1)); });
  draw();
}

async function finish() {
  const a = state.active;
  const done = a.items.reduce((n, it) => n + it.sets.filter(x => x.done).length, 0);
  const total = a.items.reduce((n, it) => n + it.sets.length, 0);
  if (!done) {
    const ok = await confirmDialog({ title: t('w.quit_title'), text: t('w.quit_text'), yes: t('w.quit_yes'), no: t('w.quit_no'), danger: true });
    if (!ok) return;
    discardWorkout(); closeAllSheets(); minimizeWorkout();
    return;
  }
  if (done < total) {
    const ok = await confirmDialog({ title: t('w.finish_title'), text: tn('w.finish_text', total - done), yes: t('w.finish'), no: t('w.continue') });
    if (!ok) return;
  }
  const result = finishWorkout();
  minimizeWorkout();
  if (result) summary(result);
}

// Le bilan : ce qui a été fait, les records, les muscles travaillés. Rien à vendre ici.
function summary({ workout, records, seconds, volume, sets }) {
  const primary = new Set(), secondary = new Set();
  for (const it of workout.items) {
    const ex = EX.get(it.exId);
    ex.primary.forEach(m => primary.add(m));
    ex.secondary.forEach(m => { if (!primary.has(m)) secondary.add(m); });
  }
  openSheet({
    title: t('sum.title'), id: 'summary',
    build: close => [
      h('div', { class: 'tiles three' },
        h('div', { class: 'tile' }, h('strong', { text: minutes(seconds) }), h('span', { text: t('sum.duration') })),
        h('div', { class: 'tile' }, h('strong', { text: String(sets) }), h('span', { text: tn('sum.sets', sets) })),
        h('div', { class: 'tile' }, h('strong', { text: volume ? bigWeight(volume) : '–' }), h('span', { text: t('sum.volume') }))),
      records.length ? h('div', { class: 'records' },
        h('h3', { text: tn('sum.records', records.length) }),
        h('ul', { class: 'plain' }, records.map(r => h('li', {}, icon('star', 16),
          h('span', { text: `${L(EX.get(r.exId).name)} : ${r.type === 'e1rm' ? t('sum.rec_e1rm', { w: weight(r.best.w), r: r.best.r }) : r.type === 'time' ? tn('sum.rec_time', r.value) : tn('sum.rec_reps', r.value)}` }))))) : null,
      h('h3', { text: t('sum.muscles') }),
      bodyMap({ classOf: musclesClass([...primary], [...secondary]), class: 'small', label: t('sum.muscles') }),
      h('p', { class: 'fine', text: [...primary].map(m => L(MUSCLES[m])).join(', ') }),
      h('div', { class: 'row-actions' }, button(t('sum.done'), close, { kind: 'primary', act: 'ok', class: 'wide' }))
    ]
  });
}
