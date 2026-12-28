// La vraie lune : sa phase, et une estimation du coefficient de marée.
//
// Le coefficient est, à Brest, l'amplitude de la marée semi-diurne rapportée à 3,05 m.
// On l'approche ici avec les quatre ondes principales (M2, S2, N2, K2). C'est assez pour
// distinguer vives-eaux et mortes-eaux, pas pour naviguer.

const R = Math.PI / 180;

/** date : 'AAAA-MM-JJ'. Le calcul se fait à midi, temps universel. */
export function moonOn(date) {
  const [y, m, d] = date.split('-').map(Number);
  const T = (Date.UTC(y, m - 1, d, 12) / 86400000 + 2440587.5 - 2451545) / 36525;
  const D = (297.8501921 + 445267.1114034 * T) * R;
  const M = (357.5291092 + 35999.0502909 * T) * R;
  const Mm = (134.9633964 + 477198.8675055 * T) * R;
  const e = D / R + 6.289 * Math.sin(Mm) - 2.1 * Math.sin(M) + 1.274 * Math.sin(2 * D - Mm) + 0.658 * Math.sin(2 * D) + 0.214 * Math.sin(2 * Mm) + 0.11 * Math.sin(D);
  const age = (((e % 360) + 360) % 360) / 360; // 0 : nouvelle, 0,5 : pleine
  const lit = (1 - Math.cos(2 * Math.PI * age)) / 2;

  const s = 218.3164477 + 481267.88123421 * T;
  const h = 280.46646 + 36000.76983 * T;
  const p = 83.3532465 + 4069.0137287 * T;
  const N = (125.04452 - 1934.136261 * T) * R;
  const waves = [
    [2.05 * (1 - 0.037 * Math.cos(N)), 0],
    [0.75, 2 * s - 2 * h - 39 + 2.1 * Math.sin(N)],
    [0.42 * (1 - 0.037 * Math.cos(N)), p - s + 19],
    [0.21 * (1 + 0.286 * Math.cos(N)), 2 * s - 37 - 15.6 * Math.sin(N)],
  ];
  let a = 0; let b = 0;
  for (const [H, v] of waves) { a += H * Math.cos(v * R); b += H * Math.sin(v * R); }
  const coef = Math.max(20, Math.min(120, Math.round((100 * Math.hypot(a, b)) / 3.05)));
  return { age, lit, signed: age <= 0.5 ? lit : -lit, name: Math.floor(age * 8 + 0.5) % 8, coef, tide: coef < 48 ? 0 : coef < 72 ? 1 : coef < 98 ? 2 : 3 };
}

/** Force de la lune dans le jeu pour un coefficient donné : ±16 %. */
export const pullOf = (coef) => Math.round(840 + ((coef - 20) / 100) * 320) / 1000;

/** Date locale du joueur, au format AAAA-MM-JJ. */
export function today(d = new Date()) {
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
}
export function shiftDay(date, n) {
  const [y, m, d] = date.split('-').map(Number);
  return new Date(Date.UTC(y, m - 1, d + n)).toISOString().slice(0, 10);
}
