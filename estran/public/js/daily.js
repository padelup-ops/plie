// La marée du jour : graine vérifiée, vraie phase de lune, vrai coefficient estimé.
import { generate, seedOf } from './gen.js';
import { moonOn, pullOf, shiftDay } from './moon.js';
import { FIRST, DAYS } from './daily-data.js';

const dayIndex = (date) => Math.round((Date.parse(`${date}T00:00:00Z`) - Date.parse(`${FIRST}T00:00:00Z`)) / 86400000);

export function dailyLevel(date) {
  const i = dayIndex(date);
  const n = DAYS.length;
  // Hors de la période préparée, on reprend un jour déjà vérifié avec sa propre marée.
  const src = i >= 0 && i < n ? date : shiftDay(FIRST, ((i % n) + n) % n);
  const [k, t, got, ...flat] = DAYS[((i % n) + n) % n];
  const moves = [];
  let tick = 0;
  for (let j = 0; j < flat.length; j += 3) { tick += flat[j]; moves.push([tick, flat[j + 1] / 10, flat[j + 2] / 10]); }
  const L = generate(seedOf(src, k));
  return { ...L, id: `jour-${date}`, date, sol: { t: t / 100, got, moves }, coef: pullOf(moonOn(src).coef), moonPhase: moonOn(date).signed };
}

/** Les derniers jours, du plus récent au plus ancien. */
export function dailyDates(from, n) {
  return Array.from({ length: n }, (_, i) => shiftDay(from, -i));
}
