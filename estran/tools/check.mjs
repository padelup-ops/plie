// Vérification rapide pendant la conception : node tools/check.mjs [secondes] [id...]
import { fileURLToPath } from 'node:url';
import { LEVELS } from '../public/js/levels.js';
import { pool } from './pool.mjs';

const [sec = '6', ...ids] = process.argv.slice(2);
const list = LEVELS.filter((l) => !ids.length || ids.includes(l.id));
const file = fileURLToPath(new URL('./solve-worker.mjs', import.meta.url));
const f = (v) => (v ? v.t.toFixed(1).padStart(5) + 's ' + v.got + '★ ' + String(v.moves.length).padStart(2) + ' gestes' : '      aucune solution').padEnd(24);
const res = await pool(file, list.map((level) => ({ level, ms: sec * 1000 })));
res.forEach((r, i) => console.log(String(LEVELS.indexOf(list[i]) + 1).padStart(2), r.id.padEnd(12), 'vite', f(r.best), '| étoiles', f(r.stars), '| 1re', String(r.first).padStart(5), ' 3★', String(r.firstStars).padStart(5), ' essais', r.tries));
