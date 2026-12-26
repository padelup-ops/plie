// La progression : quelle charge proposer aujourd'hui, quand monter, quand lever le pied, et les records.
// Tout est calculé sur l'appareil à partir de l'historique. Les charges sont stockées en kilos.

const DAY = 86400000;

// Force maximale estimée sur une répétition (formule d'Epley), fiable jusqu'à une douzaine de répétitions.
export function oneRepMax(w, r) {
  if (!(w > 0) || !(r > 0)) return 0;
  return r === 1 ? w : w * (1 + Math.min(r, 15) / 30);
}

// Le plus petit pas de charge raisonnable pour un exercice.
export function stepFor(ex) {
  if (ex.equipment.includes('barbell')) return ex.pattern === 'squat' || ex.pattern === 'hinge' ? 5 : 2.5;
  if (ex.equipment.includes('kettlebell')) return 4;
  if (ex.equipment.includes('dumbbell')) return ex.kind === 'compound' ? 2 : 1;
  if (ex.equipment.includes('machine') || ex.equipment.includes('cable')) return ex.pattern === 'squat' ? 5 : 2.5;
  return 0;   // élastique : on progresse en répétitions
}

export function roundTo(w, step) {
  if (!step) return Math.round(w * 2) / 2;
  return Math.max(step, Math.round(w / step) * step);
}

// Une charge allégée (reprise, petite forme, séances ratées) : la part demandée, et au moins un pas de moins.
// Sans cela, 10 % d'une petite charge s'arrondit à la même charge et rien ne change.
function lighter(w, part, step) {
  return roundTo(step ? Math.min(w * part, w - step) : w * part, step);
}

const doneSets = item => (item.sets || []).filter(s => s.done && s.r > 0);

// Les dernières fois où l'exercice a été fait, de la plus récente à la plus ancienne.
export function performances(history, exId, limit = 3) {
  const out = [];
  for (let i = history.length - 1; i >= 0 && out.length < limit; i--) {
    const w = history[i];
    const sets = [];
    for (const it of w.items) if (it.exId === exId) sets.push(...doneSets(it));
    if (sets.length) out.push({ date: w.end || w.start, sets });
  }
  return out;
}

// La charge de travail d'une séance passée : celle qui revient le plus souvent, sinon la plus lourde.
function workingWeight(sets) {
  const count = new Map();
  for (const s of sets) if (s.w > 0) count.set(s.w, (count.get(s.w) || 0) + 1);
  let best = 0, n = 0;
  for (const [w, c] of count) if (c > n || (c === n && w > best)) { best = w; n = c; }
  return best;
}

// Proposition pour aujourd'hui. Renvoie { weight (kg ou null), reps, note } ; note est une clé de texte.
//   first    : jamais fait, à la personne de choisir sa charge
//   up       : toutes les séries au maximum la dernière fois, on monte la charge
//   reps     : même charge, une répétition de plus
//   hold     : séance difficile la dernière fois, même charge
//   down     : deux séances de suite sous la fourchette, on allège
//   comeback : reprise après un arrêt, on allège pour repartir
//   light    : jour de petite forme, on allège
//   harder   : au poids du corps, fourchette dépassée, passer à une variante plus dure
export function suggest(ex, target, history, opts = {}) {
  const now = opts.now ?? Date.now();
  const perfs = performances(history, ex.id, 2);
  const last = perfs[0];
  if (!last) return { weight: null, reps: target.repMax, note: 'first' };

  const reps = last.sets.map(s => s.r);
  const allTop = last.sets.length >= Math.min(2, target.sets) && reps.every(r => r >= target.repMax);
  const avg = reps.reduce((a, b) => a + b, 0) / reps.length;
  const best = Math.max(...reps);

  if (ex.unit !== 'weight') {
    if (allTop) return { weight: null, reps: target.repMax, note: 'harder' };
    const stepUp = ex.unit === 'time' ? 5 : 1;
    return { weight: null, reps: Math.max(target.repMin, Math.min(target.repMax, best + stepUp)), note: 'reps' };
  }

  const step = stepFor(ex);
  const w = workingWeight(last.sets);
  if (!w) return { weight: null, reps: target.repMax, note: 'first' };

  const away = (now - new Date(last.date).getTime()) / DAY;
  if (away >= 14) {
    const cut = away >= 42 ? 0.8 : 0.9;
    return { weight: lighter(w, cut, step), reps: target.repMin, note: 'comeback' };
  }
  if (opts.light) return { weight: lighter(w, 0.9, step), reps: target.repMin, note: 'light' };

  if (allTop) {
    if (!step) return { weight: w, reps: target.repMax, note: 'harder' };
    return { weight: roundTo(w + step, step), reps: target.repMin, note: 'up' };
  }
  if (avg < target.repMin - 0.5) {
    const prev = perfs[1];
    const prevLow = prev && workingWeight(prev.sets) >= w &&
      prev.sets.reduce((a, s) => a + s.r, 0) / prev.sets.length < target.repMin - 0.5;
    if (prevLow) return { weight: lighter(w, 0.9, step), reps: target.repMin, note: 'down' };
    return { weight: w, reps: target.repMin, note: 'hold' };
  }
  return { weight: w, reps: Math.min(target.repMax, Math.max(target.repMin, Math.round(avg) + 1)), note: 'reps' };
}

// En cours de séance : la série qu'on vient de finir dit si la charge est mal réglée.
// Renvoie { weight, note: 'too_easy' | 'too_heavy' } ou null si tout va bien.
export function adjustAfterSet(ex, target, set) {
  if (ex.unit !== 'weight' || !(set.w > 0) || !(set.r > 0)) return null;
  const step = stepFor(ex);
  if (!step) return null;
  if (set.r >= target.repMax + 3) return { weight: roundTo(set.w + step, step), note: 'too_easy' };
  if (set.r <= target.repMin - 2) {
    const lighter = roundTo(Math.min(set.w - step, set.w * 0.9), step);
    if (lighter < set.w) return { weight: lighter, note: 'too_heavy' };
  }
  return null;
}

// Volume d'une séance : somme charge × répétitions, en kilos.
export function volume(workout) {
  let v = 0;
  for (const it of workout.items) for (const s of doneSets(it)) if (s.w > 0) v += s.w * s.r;
  return Math.round(v);
}

export function setCount(workout) {
  return workout.items.reduce((n, it) => n + doneSets(it).length, 0);
}

// Meilleures marques par exercice sur tout l'historique.
export function records(history, byId) {
  const rec = new Map();
  for (const w of history) {
    const date = w.end || w.start;
    for (const it of w.items) {
      const ex = byId.get(it.exId);
      if (!ex) continue;
      let r = rec.get(it.exId);
      if (!r) { r = { exId: it.exId, e1rm: 0, weight: 0, reps: 0, time: 0, date: null }; rec.set(it.exId, r); }
      for (const s of doneSets(it)) {
        if (ex.unit === 'weight') {
          const e = oneRepMax(s.w, s.r);
          if (e > r.e1rm) { r.e1rm = e; r.date = date; r.best = { w: s.w, r: s.r }; }
          if (s.w > r.weight) r.weight = s.w;
        } else if (ex.unit === 'time') {
          if (s.r > r.time) { r.time = s.r; r.date = date; }
        } else if (s.r > r.reps) { r.reps = s.r; r.date = date; }
      }
    }
  }
  return rec;
}

// Les records battus pendant une séance, par rapport à tout ce qui la précède.
export function newRecords(workout, historyBefore, byId) {
  const before = records(historyBefore, byId);
  const after = records([workout], byId);
  const out = [];
  for (const [exId, now] of after) {
    const ex = byId.get(exId);
    const old = before.get(exId);
    if (!old) continue;   // une première fois n'est pas un record battu
    if (ex.unit === 'weight' && now.e1rm > old.e1rm + 0.01 && old.e1rm > 0) out.push({ exId, type: 'e1rm', value: now.e1rm, previous: old.e1rm, best: now.best });
    else if (ex.unit === 'time' && now.time > old.time && old.time > 0) out.push({ exId, type: 'time', value: now.time, previous: old.time });
    else if (ex.unit === 'bodyweight' && now.reps > old.reps && old.reps > 0) out.push({ exId, type: 'reps', value: now.reps, previous: old.reps });
  }
  return out;
}

// Points de la courbe d'un exercice : une valeur par séance (force estimée, répétitions ou secondes).
export function exerciseSeries(history, ex) {
  const pts = [];
  for (const w of history) {
    let v = 0;
    for (const it of w.items) {
      if (it.exId !== ex.id) continue;
      for (const s of doneSets(it)) {
        const x = ex.unit === 'weight' ? oneRepMax(s.w, s.r) : s.r;
        if (x > v) v = x;
      }
    }
    if (v > 0) pts.push({ t: new Date(w.end || w.start).getTime(), v: Math.round(v * 10) / 10 });
  }
  return pts;
}

// Lundi 00:00 (heure locale) de la semaine d'une date.
// On recule au lundi avant de revenir à minuit : là où l'heure d'été commence à minuit (Chili, Liban…),
// 00:00 n'existe pas ce jour-là, et l'ordre inverse donnait « lundi 01:00 », une semaine que rien ne retrouvait.
export function weekStart(d) {
  const x = new Date(d);
  x.setDate(x.getDate() - ((x.getDay() + 6) % 7));
  x.setHours(0, 0, 0, 0);
  return x.getTime();
}

// Nombre de séances et volume pour chacune des `n` dernières semaines, la plus ancienne d'abord.
export function weeklyStats(history, n = 8, now = Date.now()) {
  const cur = weekStart(now);
  const weeks = [];
  for (let i = n - 1; i >= 0; i--) {
    const d = new Date(cur);
    d.setDate(d.getDate() - 7 * i);
    weeks.push({ start: d.getTime(), sessions: 0, volume: 0, sets: 0 });
  }
  const index = new Map(weeks.map((w, i) => [w.start, i]));
  for (const w of history) {
    const i = index.get(weekStart(w.end || w.start));
    if (i === undefined) continue;
    weeks[i].sessions++;
    weeks[i].volume += volume(w);
    weeks[i].sets += setCount(w);
  }
  return weeks;
}

// Nombre de semaines d'affilée avec au moins une séance. La semaine en cours ne casse pas la série
// tant qu'elle n'est pas finie.
export function weekStreak(history, now = Date.now()) {
  const have = new Set(history.map(w => weekStart(w.end || w.start)));
  const d = new Date(weekStart(now));
  let n = 0;
  if (have.has(d.getTime())) n++;
  for (;;) {
    d.setDate(d.getDate() - 7);
    if (!have.has(d.getTime())) break;
    n++;
  }
  return n;
}

// Un exercice stagne quand la force estimée n'a pas bougé sur les `span` dernières séances où il a été fait.
export function plateau(history, ex, span = 4) {
  if (ex.unit !== 'weight') return false;
  const pts = exerciseSeries(history, ex);
  if (pts.length < span + 1) return false;
  const recent = pts.slice(-span);
  const before = Math.max(...pts.slice(0, -span).map(p => p.v));
  return Math.max(...recent.map(p => p.v)) <= before * 1.005;
}

// Séries « dures » par muscle et par semaine (principal = 1, secondaire = 0,5), sur `n` semaines.
export function muscleSets(history, byId, n = 8, now = Date.now()) {
  const cur = weekStart(now);
  const starts = [];
  for (let i = n - 1; i >= 0; i--) { const d = new Date(cur); d.setDate(d.getDate() - 7 * i); starts.push(d.getTime()); }
  const index = new Map(starts.map((s, i) => [s, i]));
  const out = {};
  for (const w of history) {
    const i = index.get(weekStart(w.end || w.start));
    if (i === undefined) continue;
    for (const it of w.items) {
      const ex = byId.get(it.exId);
      if (!ex) continue;
      const k = doneSets(it).length;
      for (const m of ex.primary) (out[m] ||= new Array(n).fill(0))[i] += k;
      for (const m of ex.secondary) (out[m] ||= new Array(n).fill(0))[i] += k * 0.5;
    }
  }
  return { starts, sets: out };
}

// Projection simple d'un record : la pente des dernières séances prolongée de `weeks` semaines,
// bornée pour ne rien promettre d'irréaliste.
export function forecast(points, weeks = 8) {
  if (points.length < 4) return null;
  const pts = points.slice(-8);
  const t0 = pts[0].t;
  const xs = pts.map(p => (p.t - t0) / (7 * DAY));
  const ys = pts.map(p => p.v);
  const n = pts.length;
  const mx = xs.reduce((a, b) => a + b, 0) / n, my = ys.reduce((a, b) => a + b, 0) / n;
  let num = 0, den = 0;
  for (let i = 0; i < n; i++) { num += (xs[i] - mx) * (ys[i] - my); den += (xs[i] - mx) ** 2; }
  if (den === 0) return null;
  const slope = num / den;   // par semaine
  const last = ys[n - 1];
  const capped = Math.max(0, Math.min(slope, last * 0.02));   // au plus 2 % par semaine
  return { perWeek: Math.round(capped * 10) / 10, value: Math.round((last + capped * weeks) * 10) / 10, weeks };
}
