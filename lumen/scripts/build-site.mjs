// Construit le site vitrine autonome dans site-build/ (hébergement statique, p. ex. Netlify).
// Le site réutilise le présentoir 3D, les polices et les icônes du jeu : on les copie aux mêmes chemins.
// Les liens « Jouer » pointent vers le serveur du jeu (app.config.json, ou la variable LUMEN_SERVER).
import { cp, mkdir, readFile, rm, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const OUT = path.join(ROOT, 'site-build');
const cfg = JSON.parse(await readFile(path.join(ROOT, 'app.config.json'), 'utf8'));
const game = (process.env.LUMEN_SERVER || cfg.server).replace(/\/+$/, '');
const site = (process.env.SITE_URL || '').replace(/\/+$/, '');

await rm(OUT, { recursive: true, force: true });
await mkdir(OUT, { recursive: true });
await cp(path.join(ROOT, 'site'), OUT, { recursive: true });
for (const rel of ['vendor/fonts', 'vendor/three', 'icons', 'js/game/gfx3d.js', 'privacy.html']) {
  await cp(path.join(ROOT, 'public', rel), path.join(OUT, rel), { recursive: true });
}

let html = await readFile(path.join(OUT, 'index.html'), 'utf8');
html = html.replaceAll('data-play href="/"', `href="${game}/"`);
if (site) html = html.replace('content="img/og.jpg"', `content="${site}/img/og.jpg"`).replace('</title>', `</title>\n<link rel="canonical" href="${site}/">`);
await writeFile(path.join(OUT, 'index.html'), html);

// la page de confidentialité du jeu renvoie vers « / » : ici, c'est le site
await writeFile(path.join(OUT, '_headers'), [
  '/vendor/*', '  Cache-Control: public, max-age=604800, immutable',
  '/*', '  X-Content-Type-Options: nosniff', '  Referrer-Policy: strict-origin-when-cross-origin', '',
].join('\n'));
console.log(`site-build/ prêt (jeu : ${game})`);
