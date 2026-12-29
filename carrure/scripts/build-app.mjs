// Prépare le dossier embarqué dans l'application iOS (app-build/) :
// les fichiers de l'app (public/), sans le service worker, et le repère qui dit à la page qu'elle tourne dans l'app.
//   node scripts/build-app.mjs
import { cpSync, rmSync, readFileSync, writeFileSync, existsSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..');
const OUT = path.join(ROOT, 'app-build');
const fail = (...why) => { console.error(...why); process.exit(1); };

rmSync(OUT, { recursive: true, force: true });
cpSync(path.join(ROOT, 'public'), OUT, { recursive: true });
rmSync(path.join(OUT, 'sw.js'), { force: true }); // pas de service worker dans l'app : tout est déjà embarqué

// Le repère est posé juste avant le script de l'app. Un script classique s'exécute avant un module :
// js/native.js le trouve donc à coup sûr. Sans lui, la page ne parle à aucun module natif (achat, vibrations).
const file = path.join(OUT, 'index.html');
let html = readFileSync(file, 'utf8');
const inject = '<script>window.CARRURE_APP=true;</script>';
const modules = html.match(/<script\b[^>]*\btype="module"[^>]*>/g) || [];
if (modules.length !== 1) fail('index.html : repère introuvable (un seul script de type module attendu, trouvé : ' + modules.length + ')');
if (/CARRURE_APP\s*=\s*true/.test(html)) fail('index.html : CARRURE_APP est déjà posé dans public/, il ne doit l\'être qu\'ici');
const src = /\bsrc="([^"]+)"/.exec(modules[0])?.[1];
if (!src || !existsSync(path.join(OUT, src))) fail('index.html : le script de l\'app est introuvable dans app-build :', src);
html = html.replace(modules[0], () => inject + '\n' + modules[0]);

// Une app ne se zoome pas comme une page : ni d'un double appui, ni en touchant un champ. Sur le site, le zoom à deux
// doigts reste possible ; dans l'app, l'iPhone garde son propre zoom (Réglages, Accessibilité).
const view = 'content="width=device-width, initial-scale=1, viewport-fit=cover"';
if (html.split(view).length !== 2 || !/<html\b/.test(html)) fail('index.html : la balise viewport a changé, le zoom resterait actif dans l\'app');
html = html.replace(view, view.slice(0, -1) + ', maximum-scale=1, user-scalable=no"').replace(/<html\b/, '<html data-app');
writeFileSync(file, html);
console.log('app-build prêt');
