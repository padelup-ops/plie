// Assemble le site à publier : la page d'accueil à la racine, l'app web dans /app/.
//   node scripts/build-site.mjs   → site-build/
// Le dossier obtenu se publie tel quel sur un hébergeur de fichiers statiques.
import { cp, rm, mkdir, access } from 'node:fs/promises';

const root = new URL('../', import.meta.url);
const out = new URL('site-build/', root);
await rm(out, { recursive: true, force: true });
await mkdir(out, { recursive: true });
await cp(new URL('site/', root), out, { recursive: true });
await cp(new URL('public/', root), new URL('app/', out), { recursive: true });
for (const needed of ['index.html', 'app/index.html', 'app/privacy.html', 'img/today.webp', 'media/carrure-film.mp4']) {
  await access(new URL(needed, out)).catch(() => { console.error(`manque : ${needed}`); process.exitCode = 1; });
}
console.log('site assemblé dans site-build/');
