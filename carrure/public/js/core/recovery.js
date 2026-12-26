// La récupération : chaque muscle va de « fatigué » à « prêt » selon ce qu'il a encaissé et le temps passé.
// Modèle volontairement simple et lisible : une séance ajoute de la fatigue (séries sur le muscle),
// la fatigue s'efface de façon régulière, plus lentement pour les gros muscles.

import { MUSCLES, MUSCLE_IDS } from '../data/schema.js';

const HOUR = 3600000;
const FULL_SETS = 9;        // séries directes qui « vident » un muscle
const SECONDARY = 0.4;      // part d'une série pour un muscle secondaire
export const READY_AT = 0.85;

// Fatigue (0 à 1) de chaque muscle à l'instant `now`.
export function fatigue(history, byId, now = Date.now()) {
  const f = Object.fromEntries(MUSCLE_IDS.map(m => [m, 0]));
  const last = Object.fromEntries(MUSCLE_IDS.map(m => [m, null]));
  const sorted = [...history].sort((a, b) => new Date(a.end || a.start) - new Date(b.end || b.start));
  let clock = null;
  const decayTo = t => {
    if (clock !== null) {
      const dt = (t - clock) / HOUR;
      for (const m of MUSCLE_IDS) f[m] = Math.max(0, f[m] - dt / MUSCLES[m].recovery);
    }
    clock = t;
  };
  for (const w of sorted) {
    const t = new Date(w.end || w.start).getTime();
    if (t > now) continue;
    if (now - t > 7 * 24 * HOUR) continue;   // au-delà d'une semaine, plus rien ne pèse
    decayTo(t);
    for (const it of w.items) {
      const ex = byId.get(it.exId);
      if (!ex) continue;
      const n = (it.sets || []).filter(s => s.done).length;
      if (!n) continue;
      for (const m of ex.primary) { f[m] = Math.min(1, f[m] + n / FULL_SETS); last[m] = t; }
      for (const m of ex.secondary) { f[m] = Math.min(1, f[m] + (n * SECONDARY) / FULL_SETS); last[m] = t; }
    }
  }
  decayTo(now);
  return { fatigue: f, last };
}

// État de chaque muscle : readiness (0 à 1), état, heures avant d'être prêt.
export function readiness(history, byId, now = Date.now()) {
  const { fatigue: f, last } = fatigue(history, byId, now);
  const out = {};
  for (const m of MUSCLE_IDS) {
    const r = 1 - f[m];
    const hours = r >= READY_AT ? 0 : Math.ceil((f[m] - (1 - READY_AT)) * MUSCLES[m].recovery);
    out[m] = {
      readiness: Math.round(r * 100) / 100,
      state: r >= READY_AT ? 'ready' : r >= 0.5 ? 'recovering' : 'tired',
      hours,
      last: last[m]
    };
  }
  return out;
}

// Une séance est-elle une bonne idée maintenant ? Regarde les muscles principaux de ses exercices.
export function sessionReadiness(items, byId, state) {
  const load = new Map();
  for (const it of items) {
    const ex = byId.get(it.exId);
    if (!ex) continue;
    for (const m of ex.primary) load.set(m, (load.get(m) || 0) + it.sets);
  }
  let total = 0, sum = 0;
  const tired = [];
  for (const [m, n] of load) {
    total += n;
    sum += n * state[m].readiness;
    if (state[m].state === 'tired') tired.push(m);
  }
  return { score: total ? sum / total : 1, tired };
}

// Forme du jour (facultatif) : sommeil en heures, énergie et courbatures de 1 à 5. Renvoie 0 à 100.
export function dayScore(checkin) {
  if (!checkin) return null;
  const sleep = Math.max(0, Math.min(1, (checkin.sleep - 4) / 4));          // 4 h = 0, 8 h et plus = 1
  const energy = (Math.max(1, Math.min(5, checkin.energy)) - 1) / 4;
  const fresh = 1 - (Math.max(1, Math.min(5, checkin.soreness)) - 1) / 4;
  return Math.round((sleep * 0.4 + energy * 0.35 + fresh * 0.25) * 100);
}

export const LIGHT_BELOW = 45;   // sous ce score, l'app propose une séance allégée (jamais imposée)
