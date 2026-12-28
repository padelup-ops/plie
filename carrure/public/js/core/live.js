// La série en plein écran : tout ce qui se calcule, sans rien dessiner.
//   le rythme      où en est le mouvement, et combien de répétitions sont faites, à un instant donné ;
//   l'effort       la couleur, la hauteur et le mot qui vont avec ce qu'il reste à faire ;
//   la charge      ce qu'on peut dire d'une charge avant de la soulever ;
//   la suite       plus léger, pareil ou plus lourd, avec les répétitions à viser.
// L'app n'a aucun capteur sur la barre : elle ne parle jamais de vitesse ni de pouls. Le compte vient du rythme
// que la personne suit, ou de son doigt, et il se corrige toujours après la série.

import { oneRepMax, performances } from './progression.js';

// Durée d'une répétition, en secondes. « tap » : pas de rythme imposé, un appui par répétition.
export const PACES = { slow: 4, normal: 3, fast: 2, tap: 0 };
export const READY = [3, 5, 10];             // temps pour se placer avant la première répétition

// Le mouvement commence en descendant (développé couché, squat…) ou en montant (soulevé de terre, tirages…).
const DOWN_FIRST = new Set(['push_h', 'chest_iso', 'squat', 'lunge']);
const DOWN_FIRST_ID = new Set(['romanian_deadlift', 'dumbbell_rdl', 'good_morning', 'single_leg_rdl', 'skull_crusher', 'close_grip_bench_press']);
const VERB = {
  push_h: 'push', push_v: 'push', triceps: 'push', squat: 'push', lunge: 'push', quad_iso: 'push', calf: 'push',
  pull_h: 'pull', pull_v: 'pull', rear_delt: 'pull', biceps: 'pull', ham_iso: 'pull',
  chest_iso: 'squeeze', core: 'squeeze', core_side: 'squeeze'
};
export const motionOf = ex => ({
  first: DOWN_FIRST.has(ex.pattern) || DOWN_FIRST_ID.has(ex.id) ? 'down' : 'up',
  verb: VERB[ex.pattern] || 'lift'
});

// La part de la répétition passée à monter : on pousse plus vite qu'on ne retient.
const UP = 0.42;
const smooth = k => (1 - Math.cos(Math.PI * Math.max(0, Math.min(1, k)))) / 2;

// Où en est la série après `sec` secondes, à `dur` secondes par répétition.
// pos : 0 en bas, 1 en haut. phase : 'up' ou 'down', k son avancement. count : répétitions faites (jusqu'à `goal`).
// Une répétition est comptée quand la charge arrive en haut.
export function repAt(sec, dur, first, goal = Infinity) {
  const down = first === 'down';
  const u = Math.max(0, sec) / dur;
  const top = down ? 1 : UP;                 // l'instant du haut dans la répétition
  const count = Math.min(goal, Math.floor(u - top + 1 + 1e-9));
  if (count >= goal) return { count: goal, pos: down ? 1 : 1 - smooth((u - (goal - 1) - UP) / (1 - UP)), phase: down ? 'up' : 'down', k: 1, over: true };
  const f = u - Math.floor(u);
  let phase, k;
  if (down) [phase, k] = f < 1 - UP ? ['down', f / (1 - UP)] : ['up', (f - (1 - UP)) / UP];
  else [phase, k] = f < UP ? ['up', f / UP] : ['down', (f - UP) / (1 - UP)];
  return { count, pos: phase === 'up' ? smooth(k) : 1 - smooth(k), phase, k, over: false };
}

// La couleur suit ce qu'il reste : bleu, vert à mi-chemin, jaune à deux de la fin, orange à une, rouge au bout.
export function effortColor(count, goal) {
  const left = goal - count;
  if (left <= 0) return 'red';
  if (count === 0) return 'blue';
  if (left === 1) return 'orange';
  if (left === 2) return 'yellow';
  return count >= goal / 2 ? 'green' : 'blue';
}

// Un maintien se compte en secondes : la couleur suit la part du temps tenue.
export function holdColor(sec, goal) {
  const k = sec / goal;
  return k >= 1 ? 'red' : k >= 0.8 ? 'orange' : k >= 0.6 ? 'yellow' : k >= 0.35 ? 'green' : 'blue';
}

// Hauteur de la couleur dans l'écran, de 0 (rien) à 1 (plein).
export const effortLevel = (count, goal) => 0.3 + 0.44 * Math.min(1, Math.max(0, count / goal));

// Le mot affiché sous le compte : une clé de texte (live.word.*).
export function wordFor(count, goal) {
  const left = goal - count;
  if (left <= 0) return 'done';
  if (count === 0) return 'go';
  if (left === 1) return 'last';
  if (left === 2) return 'two';
  if (left === 3) return 'three';
  if (count === Math.ceil(goal / 2)) return 'half';
  return 'steady';
}
export function holdWord(sec, goal) {
  const left = goal - sec;
  if (left <= 0) return 'bonus';
  if (left <= 5) return 'almost';
  if (sec >= goal / 2 && sec < goal / 2 + 4) return 'half';
  return sec < 4 ? 'hold' : 'breathe';
}

// La meilleure marque de l'exercice dans l'historique : { score, w, r }, ou null si jamais fait.
// score : force estimée (kg) pour un exercice chargé, répétitions ou secondes sinon.
export function bestMark(ex, history) {
  let best = null;
  for (const p of performances(history, ex.id, Infinity)) {
    for (const x of p.sets) {
      const score = scoreOf(ex, x);
      if (score > 0 && (!best || score > best.score)) best = { score, w: x.w ?? null, r: x.r };
    }
  }
  return best;
}
export const scoreOf = (ex, set) => (ex.unit === 'weight' ? oneRepMax(set.w, set.r) : set.r > 0 ? set.r : 0);

// La série est-elle un record ? Il faut une marque passée (une première fois n'est pas un record battu)
// et faire mieux que les séries déjà validées aujourd'hui.
export function recordOf(ex, set, history, earlier = []) {
  const best = bestMark(ex, history);
  if (!best) return null;
  const score = scoreOf(ex, set);
  if (!(score > best.score + 0.01)) return null;
  if (earlier.some(x => x.done && scoreOf(ex, x) >= score - 0.01)) return null;
  return { score, previous: best };
}

// Ce qu'on peut dire d'une charge avant de la soulever : une clé de texte (live.load.*).
//   first   jamais fait         record  battrait la meilleure marque      jump     beaucoup trop d'un coup
//   today   la charge conseillée        warm    échauffement               lighter / heavier  que le conseil
export function describeLoad(ex, { w, reps, suggested = null, best = null, step = 1 }) {
  if (!best) return 'first';
  const score = oneRepMax(w, reps);
  if (score > best.score * 1.12 && w > (suggested ?? best.w ?? 0) + 2 * step) return 'jump';
  if (score > best.score + 0.01) return 'record';
  if (suggested === null) return 'free';
  if (Math.abs(w - suggested) < 0.01) return 'today';
  if (w < suggested * 0.65) return 'warm';
  return w < suggested ? 'lighter' : 'heavier';
}

// Même chose pour un objectif de répétitions ou de secondes.
export function describeGoal({ goal, suggested = null, best = null }) {
  if (!best) return 'first';
  if (goal > best.score) return 'record';
  if (suggested === null || goal === suggested) return 'today';
  return goal < suggested ? 'lighter' : 'heavier';
}

// Après une série : trois façons de continuer. Les nombres sont dans l'unité affichée (kg ou lb), sur le pas `step`.
// Les répétitions à viser viennent de la force estimée sur la série qu'on vient de faire : jamais plus que faisable.
// Renvoie [{ id: 'down' | 'same' | 'up', w, r, best }] ; best marque le choix conseillé.
export function nextChoices(ex, target, { w, r }, { step = 1, advice = null } = {}) {
  const pick = advice === 'too_easy' ? 'up' : advice === 'too_heavy' ? 'down' : 'same';
  const mark = list => list.map(c => ({ ...c, best: c.id === pick }));
  if (ex.unit !== 'weight') {
    const s = ex.unit === 'time' ? 5 : 1;
    return mark([{ id: 'down', w: null, r: Math.max(s, r - 2 * s) }, { id: 'same', w: null, r }, { id: 'up', w: null, r: r + s }]
      .filter((c, i, all) => all.findIndex(x => x.r === c.r) === i || c.id === 'same').filter(c => c.id === 'same' || c.r !== r));
  }
  const max = oneRepMax(w, r);
  const feasible = load => Math.max(1, Math.floor(30 * (max / load - 1) + 0.25));
  const grid = v => Math.round((Math.round(v / step) * step) * 100) / 100;
  const out = [];
  const low = grid(Math.min(w * 0.9, w - step));
  if (low > 0 && low < w) out.push({ id: 'down', w: low, r: Math.min(target.repMax, feasible(low)) });
  out.push({ id: 'same', w, r });
  if (w > 0) { const high = grid(w + step); out.push({ id: 'up', w: high > w ? high : grid(w + 2 * step), r: Math.min(target.repMax, r, feasible(w + step)) }); }
  return mark(out);
}

// La respiration du repos : quatre secondes pour inspirer, six pour souffler. k : poumons vides (0) à pleins (1).
export function breathAt(sec) {
  const u = ((sec % 10) + 10) % 10;
  return u < 4 ? { phase: 'in', k: smooth(u / 4) } : { phase: 'out', k: 1 - smooth((u - 4) / 6) };
}
