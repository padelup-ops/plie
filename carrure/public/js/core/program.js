// Le programme : une semaine de séances construite à partir de l'objectif, du niveau, du matériel,
// du nombre de jours et de la durée voulue. Aucune part de hasard cachée : mêmes réponses, même programme
// (le bouton « Régénérer » change la graine pour proposer d'autres exercices de même valeur).

import { PLACES, MUSCLE_IDS } from '../data/schema.js';

export const GOALS = ['muscle', 'strength', 'fatloss', 'fitness'];
export const DURATIONS = [30, 45, 60, 75];
const COUNT_BY_DURATION = { 30: 4, 45: 5, 60: 6, 75: 7 };

export const DEFAULT_PROFILE = Object.freeze({
  goal: 'muscle', level: 1, place: 'gym', equipment: PLACES.gym.equipment, days: 3, duration: 60, focus: null
});

// Une case : [famille, priorité]. Priorité 1 = toujours gardée ; plus le chiffre monte, plus tôt la case saute
// quand la séance doit être courte. L'ordre de la liste est l'ordre d'exécution (les gros mouvements d'abord).
const TEMPLATES = {
  full_a:  [['squat', 1], ['push_h', 1], ['pull_h', 1], ['hinge', 2], ['shoulder_iso', 4], ['biceps', 5], ['core', 3]],
  full_b:  [['hinge', 1], ['push_v', 1], ['pull_v', 1], ['lunge', 2], ['chest_iso', 5], ['triceps', 4], ['core_side', 3]],
  full_c:  [['lunge', 1], ['push_h', 1], ['pull_h', 1], ['glute', 2], ['rear_delt', 4], ['calf', 5], ['core', 3]],
  upper_a: [['push_h', 1], ['pull_h', 1], ['push_v', 1], ['pull_v', 2], ['triceps', 3], ['biceps', 3], ['rear_delt', 5]],
  upper_b: [['push_v', 1], ['pull_v', 1], ['push_h', 1], ['pull_h', 2], ['shoulder_iso', 3], ['biceps', 4], ['triceps', 4]],
  lower_a: [['squat', 1], ['hinge', 1], ['lunge', 2], ['ham_iso', 3], ['calf', 4], ['core', 3], ['glute', 5]],
  lower_b: [['hinge', 1], ['squat', 1], ['glute', 2], ['quad_iso', 3], ['calf', 4], ['core_side', 3], ['ham_iso', 5]],
  push_a:  [['push_h', 1], ['push_v', 1], ['push_h', 2], ['shoulder_iso', 2], ['triceps', 3], ['chest_iso', 4], ['triceps', 5]],
  push_b:  [['push_v', 1], ['push_h', 1], ['chest_iso', 2], ['shoulder_iso', 2], ['triceps', 3], ['push_h', 4], ['triceps', 5]],
  pull_a:  [['pull_v', 1], ['pull_h', 1], ['pull_h', 2], ['rear_delt', 2], ['biceps', 3], ['biceps', 4], ['back_ext', 5]],
  pull_b:  [['pull_h', 1], ['pull_v', 1], ['rear_delt', 2], ['pull_v', 2], ['biceps', 3], ['back_ext', 4], ['biceps', 5]],
  legs_a:  [['squat', 1], ['hinge', 1], ['lunge', 2], ['quad_iso', 3], ['ham_iso', 3], ['calf', 4], ['core', 4]],
  legs_b:  [['hinge', 1], ['squat', 1], ['glute', 2], ['ham_iso', 3], ['quad_iso', 3], ['calf', 4], ['core_side', 4]]
};

const SPLITS = {
  2: ['full_a', 'full_b'],
  3: ['full_a', 'full_b', 'full_c'],
  4: ['upper_a', 'lower_a', 'upper_b', 'lower_b'],
  5: ['push_a', 'pull_a', 'legs_a', 'upper_b', 'lower_b'],
  6: ['push_a', 'pull_a', 'legs_a', 'push_b', 'pull_b', 'legs_b']
};

export const SESSION_NAMES = {
  full_a:  { fr: 'Corps entier A', en: 'Full body A' },
  full_b:  { fr: 'Corps entier B', en: 'Full body B' },
  full_c:  { fr: 'Corps entier C', en: 'Full body C' },
  upper_a: { fr: 'Haut du corps A', en: 'Upper body A' },
  upper_b: { fr: 'Haut du corps B', en: 'Upper body B' },
  lower_a: { fr: 'Bas du corps A', en: 'Lower body A' },
  lower_b: { fr: 'Bas du corps B', en: 'Lower body B' },
  push_a:  { fr: 'Push A', en: 'Push A' },
  push_b:  { fr: 'Push B', en: 'Push B' },
  pull_a:  { fr: 'Pull A', en: 'Pull A' },
  pull_b:  { fr: 'Pull B', en: 'Pull B' },
  legs_a:  { fr: 'Jambes A', en: 'Legs A' },
  legs_b:  { fr: 'Jambes B', en: 'Legs B' }
};

// Quand le matériel ne permet pas une famille, on se rabat sur la plus proche.
const FALLBACK = {
  pull_v: ['pull_h', 'back_ext'],
  pull_h: ['pull_v', 'back_ext'],
  push_v: ['shoulder_iso', 'push_h'],
  push_h: ['chest_iso', 'push_v'],
  squat: ['lunge', 'quad_iso'],
  hinge: ['glute', 'ham_iso', 'back_ext'],
  lunge: ['squat', 'glute'],
  glute: ['hinge', 'lunge'],
  chest_iso: ['push_h'],
  shoulder_iso: ['push_v'],
  rear_delt: ['pull_h', 'back_ext'],
  biceps: ['pull_v', 'pull_h'],
  triceps: ['push_h'],
  quad_iso: ['lunge', 'squat'],
  ham_iso: ['hinge', 'glute'],
  calf: [],
  back_ext: ['hinge', 'core'],
  core: ['core_side'],
  core_side: ['core'],
  cardio: ['core']
};

const BIG = new Set(['push_h', 'push_v', 'pull_h', 'pull_v', 'squat', 'hinge']);
const SMALL = new Set(['chest_iso', 'shoulder_iso', 'rear_delt', 'biceps', 'triceps', 'quad_iso', 'ham_iso', 'calf', 'back_ext', 'accessory']);
const NO_GEAR_OK = new Set(['core', 'core_side', 'cardio', 'back_ext']);

// [séries, répétitions min, répétitions max, repos en secondes]
const SCHEME = {
  muscle:   { main: [3, 6, 10, 120], second: [3, 8, 12, 90],  iso: [3, 10, 15, 60], core: [3, 10, 15, 45] },
  strength: { main: [4, 3, 6, 180],  second: [3, 6, 8, 120],  iso: [3, 8, 12, 75],  core: [3, 8, 12, 60] },
  fatloss:  { main: [3, 10, 15, 75], second: [3, 12, 15, 60], iso: [2, 12, 20, 45], core: [3, 12, 20, 30] },
  fitness:  { main: [3, 8, 12, 90],  second: [2, 10, 15, 75], iso: [2, 12, 15, 60], core: [2, 10, 15, 45] }
};

// Petit générateur déterministe : un nombre entre 0 et 1 pour (graine, texte).
function hash01(seed, text) {
  let h = 2166136261 ^ seed;
  for (let i = 0; i < text.length; i++) { h ^= text.charCodeAt(i); h = Math.imul(h, 16777619); }
  return ((h >>> 0) % 1000) / 1000;
}

export function normalizeProfile(p) {
  if (!p || typeof p !== 'object') p = {};   // profil absent (null) : réponses par défaut
  const goal = GOALS.includes(p.goal) ? p.goal : DEFAULT_PROFILE.goal;
  const level = [1, 2, 3].includes(p.level) ? p.level : DEFAULT_PROFILE.level;
  const place = PLACES[p.place] ? p.place : DEFAULT_PROFILE.place;
  const equipment = Array.isArray(p.equipment) ? [...new Set(p.equipment)] : [...PLACES[place].equipment];
  const days = Math.min(6, Math.max(2, Math.round(p.days) || DEFAULT_PROFILE.days));
  const duration = DURATIONS.includes(p.duration) ? p.duration : DEFAULT_PROFILE.duration;
  return { goal, level, place, equipment, days, duration, focus: MUSCLE_IDS.includes(p.focus) ? p.focus : null };
}

export function usable(ex, profile, slack = 0) {
  return ex.level <= profile.level + slack && ex.equipment.every(q => profile.equipment.includes(q));
}

function score(ex, profile, role, used, inSession, seed) {
  let s = (4 - ex.rank) * 10;
  s -= 25 * (used.get(ex.id) || 0);
  if (inSession.has(ex.id)) s -= 200;
  s += ex.level === profile.level ? 6 : ex.level < profile.level ? 6 - 3 * (profile.level - ex.level) : -4;
  const bare = ex.equipment.length === 0;
  const hasGear = profile.equipment.length > 0;
  if (bare && hasGear && !NO_GEAR_OK.has(ex.pattern)) s -= profile.place === 'gym' ? 12 : 6;
  if (role === 'main') {
    if (ex.kind === 'compound') s += 8;
    if (profile.level >= 2 && ex.equipment.includes('barbell')) s += profile.goal === 'strength' ? 7 : 3;
    if (profile.level === 1 && (ex.equipment.includes('machine') || ex.equipment.includes('dumbbell'))) s += 3;
  }
  if (ex.unit === 'time' && role !== 'core') s -= 5;
  if (seed) s += hash01(seed, ex.id) * 12;
  return s;
}

function roleOf(pattern, prio) {
  if (pattern === 'cardio') return 'cardio';
  if (pattern === 'core' || pattern === 'core_side') return 'core';
  if (BIG.has(pattern)) return prio === 1 ? 'main' : 'second';
  if (SMALL.has(pattern)) return 'iso';
  return 'second';   // fentes, fessiers
}

// Séries, répétitions et repos d'un exercice selon son rôle dans la séance.
export function prescribe(ex, role, profile) {
  if (role === 'cardio') {
    return ex.unit === 'time'
      ? { sets: 3, repMin: 30, repMax: 40, rest: 30 }
      : { sets: 3, repMin: 12, repMax: 20, rest: 30 };
  }
  if (role === 'main' && ex.kind === 'isolation') role = 'second';
  let [sets, repMin, repMax, rest] = SCHEME[profile.goal][role];
  if (role === 'main') {
    if (profile.level === 1) sets = Math.min(sets, 3);
    if (profile.level === 3) sets += 1;
  }
  if (ex.unit === 'time') {
    const long = profile.level >= 2;
    return { sets, repMin: long ? 30 : 20, repMax: long ? 60 : 40, rest: Math.min(rest, 60) };
  }
  if (ex.unit === 'bodyweight') {
    // Sans charge à régler, la fourchette s'élargit vers le haut.
    repMin = Math.max(repMin, profile.goal === 'strength' ? 5 : 8);
    repMax = Math.max(repMax + 5, repMin + 6);
    rest = Math.min(rest, 90);
  }
  return { sets, repMin, repMax, rest };
}

function pick(pattern, role, profile, exercises, used, inSession, seed) {
  for (const slack of [0, 1]) {
    for (const p of [pattern, ...(FALLBACK[pattern] || [])]) {
      const cands = exercises.filter(e => e.pattern === p && usable(e, profile, slack) && !inSession.has(e.id));
      if (!cands.length) continue;
      let best = null, bestScore = -Infinity;
      for (const ex of cands) {
        const s = score(ex, profile, p === pattern ? role : 'second', used, inSession, seed);
        if (s > bestScore || (s === bestScore && ex.id < best.id)) { best = ex; bestScore = s; }
      }
      return best;
    }
  }
  return null;
}

function buildSession(kind, profile, exercises, used, seed) {
  const want = COUNT_BY_DURATION[profile.duration];
  let slots = TEMPLATES[kind].map(([pattern, prio], i) => ({ pattern, prio, i }));
  // On garde les cases les plus importantes, dans l'ordre d'exécution.
  const keep = [...slots].sort((a, b) => a.prio - b.prio || a.i - b.i).slice(0, want).map(s => s.i);
  slots = slots.filter(s => keep.includes(s.i));
  if (profile.goal === 'fatloss') {
    // Perte de poids : la dernière case devient un final cardio.
    slots[slots.length - 1] = { pattern: 'cardio', prio: 9, i: 99 };
  }
  const inSession = new Set();
  const items = [];
  for (const slot of slots) {
    const role = roleOf(slot.pattern, slot.prio);
    const ex = pick(slot.pattern, role, profile, exercises, used, inSession, seed);
    if (!ex) continue;
    inSession.add(ex.id);
    used.set(ex.id, (used.get(ex.id) || 0) + 1);
    const realRole = ex.pattern === slot.pattern ? role : roleOf(ex.pattern, 2);
    items.push({ exId: ex.id, slot: slot.pattern, ...prescribe(ex, realRole, profile) });
  }
  return { id: kind, kind, name: SESSION_NAMES[kind], items };
}

// Accent sur un muscle (Pass) : une série de plus sur ce qui le travaille déjà, et un exercice dédié
// dans deux séances de la semaine.
function applyFocus(sessions, profile, exercises, seed) {
  const m = profile.focus;
  const byId = new Map(exercises.map(e => [e.id, e]));
  let added = 0;
  for (const s of sessions) {
    let touches = false;
    for (const it of s.items) {
      if (byId.get(it.exId).primary.includes(m)) { touches = true; it.sets = Math.min(5, it.sets + 1); }
    }
    if (added >= 2) continue;
    const here = new Set(s.items.map(it => it.exId));
    const cands = exercises
      .filter(e => e.primary.includes(m) && usable(e, profile) && !here.has(e.id) && e.pattern !== 'cardio')
      .sort((a, b) => (a.rank - b.rank) || (hash01(seed + 7, a.id) - hash01(seed + 7, b.id)) || a.id.localeCompare(b.id));
    const extra = cands.find(e => !sessions.some(o => o.items.some(it => it.exId === e.id))) || cands[0];
    if (!extra || (!touches && added > 0)) continue;
    const role = extra.pattern === 'core' || extra.pattern === 'core_side' ? 'core' : 'iso';
    const item = { exId: extra.id, slot: extra.pattern, ...prescribe(extra, role, profile), focus: true };
    // Avant le gainage ou le cardio de fin de séance.
    let at = s.items.length;
    while (at > 0 && ['core', 'core_side', 'cardio'].includes(s.items[at - 1].slot)) at--;
    s.items.splice(at, 0, item);
    added++;
  }
}

export function generateProgram(profileIn, exercises, seed = 0) {
  const profile = normalizeProfile(profileIn);
  const used = new Map();
  const sessions = SPLITS[profile.days].map(kind => buildSession(kind, profile, exercises, used, seed));
  if (profile.focus) applyFocus(sessions, profile, exercises, seed);
  return { seed, profile, sessions };
}

// Durée estimée d'une séance, échauffement compris.
export function estimateMinutes(items) {
  let sec = 5 * 60;
  for (const it of items) sec += it.sets * (40 + it.rest) + 90;
  return Math.round(sec / 60 / 5) * 5;
}

// Les muscles qu'une séance fait travailler, du plus sollicité au moins sollicité.
export function sessionMuscles(items, byId) {
  const load = new Map();
  for (const it of items) {
    const ex = byId.get(it.exId);
    if (!ex) continue;
    for (const m of ex.primary) load.set(m, (load.get(m) || 0) + it.sets);
    for (const m of ex.secondary) load.set(m, (load.get(m) || 0) + it.sets * 0.4);
  }
  return [...load.entries()].sort((a, b) => b[1] - a[1]).map(([m, v]) => ({ muscle: m, load: v }));
}

// De quoi remplacer un exercice : même famille d'abord, familles voisines ensuite.
export function alternatives(exId, profileIn, exercises, exclude = []) {
  const profile = normalizeProfile(profileIn);
  const cur = exercises.find(e => e.id === exId);
  if (!cur) return [];
  const skip = new Set([exId, ...exclude]);
  const out = [];
  const seen = new Set();
  const add = list => {
    for (const e of list.sort((a, b) => a.rank - b.rank || a.level - b.level || a.id.localeCompare(b.id))) {
      if (!seen.has(e.id)) { seen.add(e.id); out.push(e); }
    }
  };
  add(exercises.filter(e => e.pattern === cur.pattern && !skip.has(e.id) && usable(e, profile, 1)));
  add(exercises.filter(e => !skip.has(e.id) && usable(e, profile, 1) && e.pattern !== 'cardio' &&
    e.primary.some(m => cur.primary.includes(m))));
  return out;
}

// Un exercice ajouté à la main dans une séance reçoit des séries cohérentes avec l'objectif.
export function prescribeFor(ex, profileIn) {
  const profile = normalizeProfile(profileIn);
  const role = ex.pattern === 'cardio' ? 'cardio'
    : (ex.pattern === 'core' || ex.pattern === 'core_side') ? 'core'
    : ex.kind === 'compound' ? 'second' : 'iso';
  return prescribe(ex, role, profile);
}
