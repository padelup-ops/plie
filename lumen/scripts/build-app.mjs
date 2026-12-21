// Prépare le dossier embarqué dans l'application iOS (app-build/) :
// les fichiers du jeu + shared/, et l'adresse du serveur de parties.
//   LUMEN_SERVER=https://mon-serveur.example node scripts/build-app.mjs
import { cpSync, rmSync, readFileSync, writeFileSync, existsSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..');
const OUT = path.join(ROOT, 'app-build');
const cfg = JSON.parse(readFileSync(path.join(ROOT, 'app.config.json'), 'utf8'));
const origin = (process.env.LUMEN_SERVER || cfg.server || '').replace(/\/+$/, '');
if (!/^https:\/\/[^/]+$/.test(origin)) { console.error('Adresse du serveur invalide (attendu : https://hôte) :', origin); process.exit(1); }

rmSync(OUT, { recursive: true, force: true });
cpSync(path.join(ROOT, 'public'), OUT, { recursive: true });
cpSync(path.join(ROOT, 'shared'), path.join(OUT, 'shared'), { recursive: true });
rmSync(path.join(OUT, 'sw.js'), { force: true }); // pas de service worker dans l'app : tout est déjà embarqué

const file = path.join(OUT, 'index.html');
let html = readFileSync(file, 'utf8');
const inject = `<script>window.LUMEN_ORIGIN=${JSON.stringify(origin)};window.LUMEN_SERVER=${JSON.stringify(origin.replace(/^http/, 'ws') + '/ws')};window.LUMEN_APP=true;</script>`;
if (!html.includes('<link rel="manifest"')) { console.error('index.html : repère introuvable'); process.exit(1); }
html = html.replace('<link rel="manifest" href="/manifest.webmanifest">', inject);
writeFileSync(file, html);
console.log('app-build prêt — serveur :', origin, existsSync(path.join(OUT, 'shared/config.js')) ? '' : '(shared manquant !)');
