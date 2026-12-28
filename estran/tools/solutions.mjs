// Calcule la traversée du gardien pour chaque niveau et l'écrit dans public/js/solutions.js.
//   node tools/solutions.mjs [secondes par niveau] [id...]
import { readFile, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { LEVELS } from '../public/js/levels.js';
import { judge } from '../public/js/solver.js';
import { pool } from './pool.mjs';
import { pack } from './pack.mjs';

const [sec = '20', ...ids] = process.argv.slice(2);
const out = fileURLToPath(new URL('../public/js/solutions.js', import.meta.url));
let old = {};
try { old = (await import(out)).RAW; } catch { /* premier passage */ }
const keep = {};
for (const l of LEVELS) if (old[l.id]) { // une ancienne solution qui marche encore reste candidate
  const [, , ...f] = old[l.id]; const m = []; let t = 0;
  for (let i = 0; i < f.length; i += 3) { t += f[i]; m.push([t, f[i + 1] / 10, f[i + 2] / 10]); }
  const j = judge(l, m); if (j.state === 'won') keep[l.id] = { ...j, moves: m };
}
const list = LEVELS.filter((l) => (ids.length ? ids.includes(l.id) : true));
const res = await pool(fileURLToPath(new URL('./solve-worker.mjs', import.meta.url)), list.map((level) => ({ level, ms: sec * 1000, polishRounds: 250, seed: Math.floor(Math.random() * 1e9) })));
res.forEach((r) => { const k = keep[r.id]; const s = r.stars; if (s && (!k || s.got > k.got || (s.got === k.got && s.t < k.t))) keep[r.id] = s; });
const lines = LEVELS.filter((l) => keep[l.id]).map((l) => { const s = keep[l.id]; const j = judge(l, s.moves); if (j.state !== 'won' || j.got !== s.got) throw new Error(`${l.id} : la solution ne rejoue pas`); return `  ${JSON.stringify(l.id)}: [${[Math.round(j.t * 100), j.got, ...pack(s.moves)].join(',')}],`; });
await writeFile(out, `// Écrit par tools/solutions.mjs : les traversées du gardien, étoiles comprises.
// [temps × 100, étoiles, puis des gestes : écart de ticks, x × 10, force × 10]
export const RAW = {
${lines.join('\n')}
};

const read = ([t, got, ...f]) => {
  const moves = [];
  let tick = 0;
  for (let i = 0; i < f.length; i += 3) { tick += f[i]; moves.push([tick, f[i + 1] / 10, f[i + 2] / 10]); }
  return { t: t / 100, got, moves };
};
export const SOLUTIONS = Object.fromEntries(Object.entries(RAW).map(([id, r]) => [id, read(r)]));
`);
for (const l of list) console.log(l.id.padEnd(12), keep[l.id] ? `${keep[l.id].t.toFixed(1)} s, ${keep[l.id].got} étoiles, ${keep[l.id].moves.length} gestes` : 'AUCUNE SOLUTION');
