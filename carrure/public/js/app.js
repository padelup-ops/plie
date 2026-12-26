// Le cœur partagé par tous les écrans : catalogue, programme, séance en cours, et les actions qui les modifient.

import { state, update, persist, today } from './store.js';
import { EXERCISES } from './data/exercises.js';
import { MEALS } from './data/meals.js';
import { generateProgram, normalizeProfile, DEFAULT_PROFILE, prescribeFor } from './core/program.js';
import { suggest, newRecords, volume, setCount } from './core/progression.js';
import { dayScore, LIGHT_BELOW } from './core/recovery.js';
import { allowed } from './core/offer.js';

export const EX = new Map(EXERCISES.map(e => [e.id, e]));
export const MEAL = new Map(MEALS.map(m => [m.id, m]));
export { EXERCISES, MEALS };

// Rempli par main.js : render(), go(onglet), openWorkout(), openPass(déclencheur), openPricing(), openExercise(id, options)…
export const app = {};

export const can = feature => allowed(feature, state);

// Programme ---------------------------------------------------------------------------------------

export function setProfile(profileIn, { keepSeed = false } = {}) {
  const profile = normalizeProfile(profileIn);
  if (!can('focus')) profile.focus = null;
  const seed = keepSeed ? (state.program?.seed || 0) : 0;
  update(s => {
    s.profile = profile;
    s.program = generateProgram(profile, EXERCISES, seed);
    s.next = 0;
    s.onboarded = true;
  });
}

export function skipOnboarding() {
  setProfile({ ...DEFAULT_PROFILE });
}

// Autres exercices de même valeur : même réponses, autre tirage.
export function regenerateProgram() {
  update(s => {
    // Avec peu de matériel, le tirage suivant peut redonner les mêmes séances : on avance jusqu'à ce que ça change.
    const before = JSON.stringify(s.program?.sessions.map(x => x.items.map(it => it.exId)));
    let seed = s.program?.seed || 0, next;
    for (let tries = 0; tries < 12; tries++) {
      next = generateProgram(s.profile, EXERCISES, ++seed);
      if (JSON.stringify(next.sessions.map(x => x.items.map(it => it.exId))) !== before) break;
    }
    s.program = next;
    s.next = Math.min(s.next, s.program.sessions.length - 1);
  });
}

export function nextSession() {
  const sessions = state.program?.sessions || [];
  if (!sessions.length) return null;
  const i = Math.min(state.next, sessions.length - 1);
  return { index: i, session: sessions[i] };
}

export function editSession(index, fn) {
  update(s => { fn(s.program.sessions[index]); });
}

export function addToSession(index, exId) {
  const ex = EX.get(exId);
  editSession(index, session => {
    if (session.items.some(it => it.exId === exId)) return;
    session.items.push({ exId, slot: ex.pattern, ...prescribeFor(ex, state.profile) });
  });
}

// Forme du jour -----------------------------------------------------------------------------------

export const todayCheckin = () => state.checkins[today()] || null;
export const isLightDay = () => {
  const score = dayScore(todayCheckin());
  return score !== null && score < LIGHT_BELOW;
};

// Séance ------------------------------------------------------------------------------------------

function buildItem(planned, light) {
  const ex = EX.get(planned.exId);
  const target = { sets: planned.sets, repMin: planned.repMin, repMax: planned.repMax, rest: planned.rest };
  if (light && target.sets >= 3) target.sets -= 1;
  const hint = suggest(ex, target, state.history, { light });
  const sets = [];
  for (let i = 0; i < target.sets; i++) sets.push({ w: hint.weight, r: hint.reps, done: false });
  return { exId: ex.id, target, hint, sets };
}

// Démarre une séance du programme (index) ou une séance libre (liste d'identifiants d'exercices).
export function startWorkout({ index = null, exIds = null, light = false } = {}) {
  const session = index !== null ? state.program.sessions[index] : null;
  const planned = session
    ? session.items
    : (exIds || []).map(id => ({ exId: id, ...prescribeFor(EX.get(id), state.profile || DEFAULT_PROFILE) }));
  update(s => {
    s.active = {
      id: 'w' + Date.now(),
      sessionId: session ? session.id : null,
      sessionIndex: session ? index : null,
      name: session ? session.name : { fr: 'Séance libre', en: 'Free workout' },
      start: new Date().toISOString(),
      light,
      cur: 0,
      rest: null,
      items: planned.filter(p => EX.has(p.exId)).map(p => buildItem(p, light))
    };
  });
  app.openWorkout?.();
}

export function addToWorkout(exId) {
  const ex = EX.get(exId);
  update(s => {
    if (!s.active || s.active.items.some(it => it.exId === exId)) return;
    s.active.items.push(buildItem({ exId, ...prescribeFor(ex, s.profile || DEFAULT_PROFILE) }, s.active.light));
  });
}

export function swapInWorkout(itemIndex, exId) {
  const ex = EX.get(exId);
  update(s => {
    const old = s.active.items[itemIndex];
    const planned = { exId, ...prescribeFor(ex, s.profile || DEFAULT_PROFILE), sets: old.target.sets };
    s.active.items[itemIndex] = buildItem(planned, s.active.light);
  });
}

export function discardWorkout() {
  update(s => { s.active = null; });
}

// Termine la séance : ne garde que les séries validées. Renvoie le bilan, ou null s'il n'y a rien à enregistrer.
export function finishWorkout() {
  const a = state.active;
  if (!a) return null;
  const items = a.items
    .map(it => ({ exId: it.exId, sets: it.sets.filter(x => x.done && x.r > 0).map(x => ({ w: x.w ?? null, r: x.r, done: true })) }))
    .filter(it => it.sets.length);
  if (!items.length) { discardWorkout(); return null; }
  const workout = { id: a.id, sessionId: a.sessionId, name: a.name, start: a.start, end: new Date().toISOString(), light: a.light, items };
  const records = newRecords(workout, state.history, EX);
  update(s => {
    s.history.push(workout);
    s.active = null;
    const n = s.program?.sessions.length || 0;
    if (a.sessionIndex !== null && n) s.next = (a.sessionIndex + 1) % n;
  });
  return {
    workout, records,
    seconds: Math.max(60, (new Date(workout.end) - new Date(workout.start)) / 1000),
    volume: volume(workout),
    sets: setCount(workout)
  };
}

export function deleteWorkout(id) {
  update(s => { s.history = s.history.filter(w => w.id !== id); });
}

export function trainedToday() {
  const d = today();
  return state.history.filter(w => today(new Date(w.end || w.start)) === d);
}

export { persist };
