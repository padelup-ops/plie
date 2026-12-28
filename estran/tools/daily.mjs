// Prépare les marées du jour et les écrit dans public/js/daily-data.js.
//   node tools/daily.mjs [nombre de jours] [combien en calculer cette fois]
// Reprend là où le fichier s'arrête : les jours déjà prêts ne changent jamais.
import { writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { FIRST, DAYS } from '../public/js/daily-data.js';
import { generate, seedOf } from '../public/js/gen.js';
import { judge } from '../public/js/solver.js';
import { moonOn, pullOf, shiftDay } from '../public/js/moon.js';
import { pool } from './pool.mjs';

const total = Number(process.argv[2] || 400);
const batch = Number(process.argv[3] || total);
const out = fileURLToPath(new URL('../public/js/daily-data.js', import.meta.url));
const save = () => writeFile(out, `// Écrit par tools/daily.mjs : une ligne par jour à partir de FIRST.
// [graine retenue, temps × 100, étoiles, puis les gestes du gardien : écart de ticks, x × 10, force × 10]
export const FIRST = '${FIRST}';
export const DAYS = [
${DAYS.map((d) => `  [${d.join(',')}],`).join('\n')}
];
`);
const replays = (date, [k, t, got, ...f]) => {
  const m = []; let tick = 0;
  for (let i = 0; i < f.length; i += 3) { tick += f[i]; m.push([tick, f[i + 1] / 10, f[i + 2] / 10]); }
  const j = judge(generate(seedOf(date, k)), m, pullOf(moonOn(date).coef));
  return j.state === 'won' && j.got === got && Math.abs(j.t * 100 - t) < 1;
};
const end = Math.min(total, DAYS.length + batch);
while (DAYS.length < end) {
  const from = DAYS.length;
  const dates = Array.from({ length: Math.min(32, end - from) }, (_, i) => shiftDay(FIRST, from + i));
  const res = await pool(fileURLToPath(new URL('./daily-worker.mjs', import.meta.url)), dates.map((date) => ({ date })));
  for (const r of res) {
    if (r.k < 0 || !replays(r.date, r.row)) throw new Error(`${r.date} : aucun estran retenu`);
    DAYS.push(r.row);
  }
  await save();
  console.log(`${DAYS.length}/${total}  jusqu’au ${dates.at(-1)}  essais par jour ${(res.reduce((a, r) => a + r.k + 1, 0) / res.length).toFixed(1)}  temps moyen ${(res.reduce((a, r) => a + r.row[1], 0) / res.length / 100).toFixed(1)} s`);
}
