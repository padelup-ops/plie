// Lecture du code de l'app pour les tests qui vérifient le code lui-même (clés de texte, écran du Pass).
// Aucune dépendance : un petit lecteur qui sait ignorer les commentaires, les chaînes et les expressions
// régulières, et retrouver les appels d'une fonction avec leurs arguments.
// Ce fichier n'est pas un test : `npm test` ne lance que les fichiers *.test.js.
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join, relative, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

export const ROOT = fileURLToPath(new URL('../public/js/', import.meta.url));

// Tous les fichiers .js de public/js, en chemins relatifs (« ui/pass.js »).
export function sourceFiles(dir = ROOT) {
  const out = [];
  for (const name of readdirSync(dir).sort()) {
    const full = join(dir, name);
    if (statSync(full).isDirectory()) out.push(...sourceFiles(full));
    else if (name.endsWith('.js')) out.push(relative(ROOT, full).split(sep).join('/'));
  }
  return out;
}

export const readSource = file => readFileSync(join(ROOT, file), 'utf8');

// Après quoi une barre oblique ouvre une expression régulière plutôt qu'une division.
const REGEX_AFTER = new Set(['(', ',', '=', ':', '[', '!', '&', '|', '?', '{', '}', ';', '+', '-', '*', '%', '<', '>', '~', '^']);
const REGEX_AFTER_WORD = /(?:^|[^\w$.])(?:return|typeof|case|in|of|delete|void|throw|new|else|do)$/;

// Remplace par des espaces ce qui n'est pas du code : les commentaires, et avec `strings` le contenu des
// chaînes, des gabarits (hors ${…}) et des expressions régulières. Les positions et les numéros de ligne
// restent ceux du fichier.
function blank(src, { strings = false } = {}) {
  const out = src.split('');
  const erase = (from, to) => { for (let k = from; k < to; k++) if (out[k] !== '\n') out[k] = ' '; };
  const stack = [];          // contextes ouverts : 'tpl' (gabarit) ou '{' (accolade de code, dont ${ … })
  let prev = '';             // dernier caractère de code utile, pour reconnaître une expression régulière
  let prevAt = -1;
  let i = 0;
  const n = src.length;

  const skipString = quote => {
    const start = i + 1;
    i++;
    while (i < n && src[i] !== quote && src[i] !== '\n') { if (src[i] === '\\') i++; i++; }
    if (strings) erase(start, Math.min(i, n));
    i++;
  };
  const skipRegex = () => {
    const start = i + 1;
    i++;
    let inClass = false;
    while (i < n && src[i] !== '\n') {
      const c = src[i];
      if (c === '\\') { i += 2; continue; }
      if (c === '[') inClass = true;
      else if (c === ']') inClass = false;
      else if (c === '/' && !inClass) break;
      i++;
    }
    if (strings) erase(start, Math.min(i, n));
    i++;
    while (i < n && /[a-z]/i.test(src[i])) i++;
  };
  // Texte d'un gabarit, de `i` jusqu'à sa fin ou jusqu'au prochain ${.
  const skipTemplateText = () => {
    const start = i;
    while (i < n) {
      const c = src[i];
      if (c === '\\') { i += 2; continue; }
      if (c === '`') { if (strings) erase(start, i); i++; stack.pop(); return; }
      if (c === '$' && src[i + 1] === '{') { if (strings) erase(start, i); i += 2; stack.push('{'); return; }
      i++;
    }
  };

  while (i < n) {
    const c = src[i];
    const d = src[i + 1];
    if (c === '/' && d === '/') { const s = i; while (i < n && src[i] !== '\n') i++; erase(s, i); continue; }
    if (c === '/' && d === '*') { const s = i; const e = src.indexOf('*/', i + 2); i = e < 0 ? n : e + 2; erase(s, i); continue; }
    if (c === '\'' || c === '"') { skipString(c); prev = '"'; prevAt = i - 1; continue; }
    if (c === '`') { i++; stack.push('tpl'); skipTemplateText(); prev = '"'; prevAt = i - 1; continue; }
    if (c === '{') { stack.push('{'); prev = c; prevAt = i; i++; continue; }
    if (c === '}') {
      stack.pop();
      i++;
      if (stack[stack.length - 1] === 'tpl') { skipTemplateText(); prev = '"'; prevAt = i - 1; } else { prev = c; prevAt = i - 1; }
      continue;
    }
    if (c === '/') {
      const word = REGEX_AFTER_WORD.test(src.slice(Math.max(0, prevAt - 12), prevAt + 1));
      if (prev === '' || REGEX_AFTER.has(prev) || word) { skipRegex(); prev = '"'; prevAt = i - 1; continue; }
    }
    if (!/\s/.test(c)) { prev = c; prevAt = i; }
    i++;
  }
  return out.join('');
}

// Le code sans ses commentaires (chaînes intactes).
export const stripComments = src => blank(src);

// Le squelette du code : ni commentaires ni contenu de chaînes. Pour compter des accolades sans se tromper.
export const skeleton = src => blank(src, { strings: true });

export const lineOf = (src, index) => src.slice(0, index).split('\n').length;

// Profondeur d'imbrication (accolades, parenthèses, crochets) juste avant `index`, dans un squelette.
export function depthAt(skel, index) {
  let depth = 0;
  for (let k = 0; k < index; k++) {
    const c = skel[k];
    if (c === '{' || c === '(' || c === '[') depth++;
    else if (c === '}' || c === ')' || c === ']') depth--;
  }
  return depth;
}

// Début de l'instruction de premier niveau (hors de toute accolade ou parenthèse) qui contient `index`.
export function topLevelStart(skel, index) {
  let depth = 0;
  let start = 0;
  for (let k = 0; k < index; k++) {
    const c = skel[k];
    if (c === '{' || c === '(' || c === '[') depth++;
    else if (c === '}' || c === ')' || c === ']') { depth--; if (depth === 0 && c === '}') start = k + 1; }
    else if (c === ';' && depth === 0) start = k + 1;
  }
  return start;
}

// Fin d'une chaîne ou d'un gabarit qui commence à `i` (indice du guillemet ouvrant) : indice après la fermeture.
function endOfQuoted(code, i) {
  const quote = code[i];
  let k = i + 1;
  let depth = 0;
  while (k < code.length) {
    const c = code[k];
    if (c === '\\') { k += 2; continue; }
    if (quote === '`' && depth === 0 && c === '$' && code[k + 1] === '{') { depth = 1; k += 2; continue; }
    if (quote === '`' && depth > 0) {
      if (c === '{') depth++;
      else if (c === '}') depth--;
      else if (c === '\'' || c === '"' || c === '`') { k = endOfQuoted(code, k); continue; }
      k++;
      continue;
    }
    if (c === quote) return k + 1;
    k++;
  }
  return code.length;
}

// L'appel dont la parenthèse ouvrante est à l'indice `open` : ses arguments, découpés aux virgules de premier
// niveau, et l'indice juste après la parenthèse fermante. Marche aussi pour un objet ou un tableau littéral.
export function parseCall(code, open) {
  const args = [];
  let depth = 0;
  let start = open + 1;
  let k = open + 1;
  while (k < code.length) {
    const c = code[k];
    if (c === '\'' || c === '"' || c === '`') { k = endOfQuoted(code, k); continue; }
    if (c === '(' || c === '[' || c === '{') depth++;
    else if (c === ')' || c === ']' || c === '}') {
      if (depth === 0) { const last = code.slice(start, k).trim(); if (last || args.length) args.push(last); return { args, end: k + 1 }; }
      depth--;
    } else if (c === ',' && depth === 0) { args.push(code.slice(start, k).trim()); start = k + 1; }
    k++;
  }
  return { args, end: code.length };
}

export const argsAt = (code, open) => parseCall(code, open).args;

// Tous les appels `nom(…)` ou `nom?.(…)` d'un code sans commentaires : [{ index, end, line, args, before }].
// `nom` peut être précédé d'un point (app.nom) ; `before` est le texte juste avant, pour reconnaître
// une déclaration (« function nom( ») d'un appel ; `end` est l'indice juste après la parenthèse fermante.
export function callsOf(code, name) {
  const re = new RegExp(`(?<![\\w$])${name.replace(/[.$]/g, '\\$&')}\\s*(?:\\?\\.)?\\(`, 'g');
  const out = [];
  for (const m of code.matchAll(re)) {
    const open = m.index + m[0].length - 1;
    const { args, end } = parseCall(code, open);
    out.push({ index: m.index, end, line: lineOf(code, m.index), args, before: code.slice(Math.max(0, m.index - 40), m.index) });
  }
  return out;
}

// Une chaîne littérale simple ('…' ou "…", sans concaténation) : sa valeur, sinon null.
export function literal(arg) {
  const m = /^(['"])((?:\\.|(?!\1)[^\\])*)\1$/.exec(arg || '');
  return m ? m[2].replace(/\\(.)/g, '$1') : null;
}

// Toutes les chaînes littérales simples d'un code ('…' ou "…") : [{ value, index }].
export function stringsOf(code) {
  const out = [];
  for (const m of code.matchAll(/(['"])((?:\\.|(?!\1)[^\\\n])*)\1/g)) out.push({ value: m[2].replace(/\\(.)/g, '$1'), index: m.index });
  return out;
}

// Ce qu'un fichier importe d'un module dont le chemin finit par `suffix` (« i18n.js ») :
// [{ name, local }] — `local` est le nom utilisé dans le fichier (import { t as tr }).
export function importedFrom(code, suffix) {
  const names = [];
  const re = /import\s*\{([^}]*)\}\s*from\s*(['"])([^'"]+)\2/g;
  for (const m of code.matchAll(re)) {
    if (!m[3].endsWith(suffix)) continue;
    for (const part of m[1].split(',')) {
      const [name, local] = part.trim().split(/\s+as\s+/);
      if (name) names.push({ name, local: local || name });
    }
  }
  return names;
}
