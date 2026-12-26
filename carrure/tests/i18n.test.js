// Les textes de l'app : le français et l'anglais disent la même chose, et chaque texte demandé par le code
// existe. Une clé absente s'afficherait telle quelle à l'écran (« w.validate_set ») : ces tests l'attrapent avant.
// Le module i18n.js lit le stockage du navigateur : on lit donc les dictionnaires directement.
import test from 'node:test';
import assert from 'node:assert/strict';
import { FR } from '../public/js/lang/fr.js';
import { EN } from '../public/js/lang/en.js';
import { PLACES } from '../public/js/data/schema.js';
import { MEALS } from '../public/js/data/meals.js';
import { GOALS } from '../public/js/core/program.js';
import { SLOTS } from '../public/js/core/nutrition.js';
import { FEATURES } from '../public/js/core/offer.js';
import { sourceFiles, readSource, stripComments, callsOf, parseCall, literal, stringsOf, importedFrom } from './source.js';

const DICTS = [['fr', FR], ['en', EN]];
const KEYS = Object.keys(FR);
const placeholders = text => [...new Set([...text.matchAll(/\{(\w+)\}/g)].map(m => m[1]))].sort();
const inBoth = key => key in FR && key in EN;
const escape = s => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

// ---- Les deux dictionnaires ------------------------------------------------------------------------

test('dictionnaires : exactement les mêmes clés en français et en anglais', () => {
  const onlyFr = KEYS.filter(k => !(k in EN));
  const onlyEn = Object.keys(EN).filter(k => !(k in FR));
  assert.deepEqual(onlyFr, [], `sans traduction anglaise : ${onlyFr.join(', ')}`);
  assert.deepEqual(onlyEn, [], `sans texte français : ${onlyEn.join(', ')}`);
  assert.ok(KEYS.length >= 300, `seulement ${KEYS.length} textes : le dictionnaire a-t-il été tronqué ?`);
});

test('dictionnaires : chaque texte est une vraie phrase, bien formée', () => {
  for (const [lang, dict] of DICTS) {
    for (const [key, text] of Object.entries(dict)) {
      const where = `${key} (${lang})`;
      assert.equal(typeof text, 'string', where);
      assert.ok(text.trim().length > 0, `${where} : texte vide`);
      assert.equal(text, text.trim(), `${where} : espace en trop au début ou à la fin`);
      assert.match(key, /^[a-z][a-z0-9_]*(\.[a-z0-9_]+)+$/, `${where} : nom de clé inhabituel`);
      // Les accolades ne servent qu'aux paramètres : {n}, {name}…
      assert.equal(text.replace(/\{\w+\}/g, '').search(/[{}]/), -1, `${where} : accolade mal fermée dans « ${text} »`);
      assert.ok(!/\$\{|undefined|\bNaN\b|\[object/.test(text), `${where} : « ${text} »`);
    }
  }
});

test('dictionnaires : les mêmes paramètres {x} dans les deux langues', () => {
  for (const key of KEYS.filter(k => k in EN)) {
    const fr = placeholders(FR[key]);
    const en = placeholders(EN[key]);
    for (const name of fr) assert.ok(en.includes(name), `${key} : {${name}} est dans le texte français, pas dans l'anglais`);
    for (const name of en) assert.ok(fr.includes(name), `${key} : {${name}} est dans le texte anglais, pas dans le français`);
  }
});

test('dictionnaires : chaque pluriel a ses deux formes', () => {
  for (const [lang, dict] of DICTS) {
    for (const key of Object.keys(dict)) {
      const m = /^(.*)\.(one|other)$/.exec(key);
      if (!m) continue;
      const twin = `${m[1]}.${m[2] === 'one' ? 'other' : 'one'}`;
      // « today.other » (une autre séance) n'est pas un pluriel : pas de clé jumelle, pas de {n}.
      if (!(twin in dict)) {
        assert.ok(m[2] === 'other' && !dict[key].includes('{n}'), `${key} (${lang}) : il manque ${twin}`);
        continue;
      }
      assert.deepEqual(placeholders(dict[key]).filter(p => p !== 'n'), placeholders(dict[twin]).filter(p => p !== 'n'), `${key} et ${twin} (${lang}) : mêmes paramètres`);
    }
  }
});

test('dictionnaires : un nombre n\'est jamais collé à un nom figé au singulier', () => {
  // « {n} séance sur {goal} » donne « 2 séance sur 3 » : il faut un pluriel (tn) ou une tournure sans accord.
  const nouns = {
    fr: 'séance|série|répétition|exercice|jour|semaine|seconde|minute|heure|record|repas|disque',
    en: 'workout|session|set|rep|exercise|day|week|second|minute|hour|record|meal|plate'
  };
  for (const [lang, dict] of DICTS) {
    const frozen = new RegExp(`\\{\\w+\\} (?:${nouns[lang]})(?![\\wé])`, 'i');
    for (const [key, text] of Object.entries(dict)) {
      if (/\.one$/.test(key)) continue;
      if (lang === 'fr' && /repas/.test(frozen.exec(text)?.[0] || '')) continue;   // « repas » ne change pas au pluriel
      assert.ok(!frozen.test(text), `${key} (${lang}) : « ${text} » sera faux dès que le nombre dépasse 1`);
    }
  }
  // Et les formes « un seul » ne portent pas de pluriel.
  for (const key of KEYS.filter(k => k.endsWith('.one') && `${k.slice(0, -4)}.other` in FR)) {
    assert.ok(!/\{n\} (séances|séries|répétitions|exercices|jours|semaines|records)\b/.test(FR[key]), `${key} (fr) : « ${FR[key]} »`);
    assert.ok(!/\{n\} (workouts|sets|reps|exercises|days|weeks|records)\b/.test(EN[key]), `${key} (en) : « ${EN[key]} »`);
  }
});

// ---- Les textes demandés par le code ---------------------------------------------------------------

// Tous les appels t(…) et tn(…) des fichiers qui importent ces fonctions de i18n.js.
function translationCalls() {
  const out = [];
  for (const file of sourceFiles()) {
    if (file === 'i18n.js' || file.startsWith('lang/')) continue;
    const code = stripComments(readSource(file));
    for (const { name, local } of importedFrom(code, 'i18n.js')) {
      if (name !== 't' && name !== 'tn') continue;
      for (const call of callsOf(code, local)) {
        if (/function\s+$/.test(call.before) || /\.\s*$/.test(call.before)) continue;   // déclaration, ou méthode d'un autre objet
        out.push({ file, fn: name, code, ...call, where: `${file}:${call.line}` });
      }
    }
  }
  return out;
}

// Les morceaux fixes d'un gabarit : `goal.${g}.d` -> ['goal.', '.d'] ; null si ce n'est pas un gabarit.
function templateParts(arg) {
  if (!/^`[^]*`$/.test(arg)) return null;
  const body = arg.slice(1, -1);
  const parts = [''];
  let depth = 0;
  for (let k = 0; k < body.length; k++) {
    if (depth === 0 && body[k] === '$' && body[k + 1] === '{') { depth = 1; k++; parts.push(''); continue; }
    if (depth > 0) { if (body[k] === '{') depth++; else if (body[k] === '}') depth--; continue; }
    parts[parts.length - 1] += body[k];
  }
  return parts;
}

// Ce qu'on sait de la clé demandée par un appel :
// { keys: [clés exactes] } | { pattern: RegExp } | { dynamic: true }.
function keyOf(call) {
  const arg = call.args[0] ?? '';
  const suffixes = call.fn === 'tn' ? ['.one', '.other'] : [''];
  const exact = literal(arg);
  if (exact !== null) return { keys: suffixes.map(s => exact + s), base: exact };
  const parts = templateParts(arg);
  if (parts && parts.length === 1) return { keys: suffixes.map(s => parts[0] + s), base: parts[0] };
  if (parts) {
    const tail = call.fn === 'tn' ? '\\.(?:one|other)' : '';
    return { pattern: new RegExp(`^${parts.map(escape).join('[^.]+')}${tail}$`), shown: arg };
  }
  // condition ? 'cle.a' : 'cle.b' : les textes des branches.
  if (arg.includes('?')) {
    const branches = stringsOf(arg).filter(s => /[?:]\s*$/.test(arg.slice(0, s.index)) && /^\s*(:|$)/.test(arg.slice(s.index + s.value.length + 2)));
    if (branches.length >= 2) return { keys: branches.flatMap(b => suffixes.map(s => b.value + s)) };
  }
  return { dynamic: true, shown: arg };
}

// Les noms de paramètres fournis par un objet littéral : { n, w: weight(x) } -> ['n', 'w'] ; null si on ne peut pas le dire.
function givenParams(arg) {
  if (arg === undefined || arg === '') return [];
  if (!/^\{[^]*\}$/.test(arg)) return null;
  const names = [];
  for (const part of parseCall(arg, 0).args) {
    if (part.startsWith('...')) return null;
    names.push(part.split(':')[0].trim().replace(/^['"]|['"]$/g, ''));
  }
  return names;
}

const CALLS = translationCalls();

test('code : le lecteur trouve bien les appels t(…) et tn(…)', () => {
  assert.ok(CALLS.length >= 300, `seulement ${CALLS.length} appels trouvés`);
  assert.ok(CALLS.some(c => c.fn === 'tn'), 'aucun appel tn(…) trouvé');
  const files = new Set(CALLS.map(c => c.file));
  for (const file of ['ui/today.js', 'ui/workout.js', 'ui/onboarding.js', 'ui/pass.js', 'ui/settings.js']) {
    assert.ok(files.has(file), `aucun texte trouvé dans ${file}`);
  }
  // Tout fichier qui utilise t('…') l'importe de i18n.js : sinon il échapperait à ces tests.
  for (const file of sourceFiles()) {
    if (file === 'i18n.js' || file.startsWith('lang/') || files.has(file)) continue;
    const code = stripComments(readSource(file));
    assert.ok(!/(?<![\w$.])tn?\(\s*['"`][a-z_]+\./.test(code), `${file} appelle t(…) sans l'importer de i18n.js`);
  }
});

test('code : chaque clé écrite en toutes lettres existe dans les deux langues', () => {
  let checked = 0;
  for (const call of CALLS) {
    const { keys } = keyOf(call);
    if (!keys) continue;
    for (const key of keys) {
      checked++;
      assert.ok(key in FR, `${call.where} : ${call.fn}(${call.args[0]}) — « ${key} » n'existe pas dans lang/fr.js`);
      assert.ok(key in EN, `${call.where} : ${call.fn}(${call.args[0]}) — « ${key} » n'existe pas dans lang/en.js`);
    }
  }
  assert.ok(checked >= 300, `seulement ${checked} clés vérifiées`);
});

test('code : chaque clé calculée correspond à au moins un texte', () => {
  let checked = 0;
  for (const call of CALLS) {
    const { pattern, shown } = keyOf(call);
    if (!pattern) continue;
    checked++;
    const matches = KEYS.filter(k => pattern.test(k));
    assert.ok(matches.length > 0, `${call.where} : ${call.fn}(${shown}) — aucun texte ne commence ainsi`);
    for (const key of matches) assert.ok(key in EN, `${call.where} : « ${key} » n'existe pas dans lang/en.js`);
  }
  assert.ok(checked >= 10, `seulement ${checked} clés calculées trouvées`);
});

test('code : les clés passées par une variable existent aussi (onglets, conseils)', t => {
  // t(tab.label), t(tip.key) : on retrouve les valeurs là où elles sont écrites — label: 'tab.today', key: 'coach.first'.
  const namespaces = new Set(KEYS.map(k => k.split('.')[0]));
  const sources = sourceFiles().filter(f => !f.startsWith('lang/')).map(f => [f, stripComments(readSource(f))]);
  const unknown = [];
  for (const call of CALLS) {
    const { dynamic, shown } = keyOf(call);
    if (!dynamic) continue;
    const prop = /^[\w$]+(?:\?)?\.([\w$]+)$/.exec(shown)?.[1];
    if (!prop) { unknown.push(`${call.where} ${call.fn}(${shown})`); continue; }
    const values = [];
    for (const [file, code] of sources) {
      for (const m of code.matchAll(new RegExp(`(?<![\\w$])${escape(prop)}:\\s*(['"])([^'"\\n]+)\\1`, 'g'))) {
        if (namespaces.has(m[2].split('.')[0]) && m[2].includes('.')) values.push([file, m[2]]);
      }
    }
    assert.ok(values.length > 0, `${call.where} : ${call.fn}(${shown}) — aucune valeur « ${prop}: '…' » trouvée dans le code`);
    for (const [file, key] of values) {
      assert.ok(inBoth(key), `${file} : ${prop}: '${key}' (affiché par ${call.where}) n'existe pas dans les deux langues`);
    }
  }
  if (unknown.length) t.diagnostic(`Clés calculées autrement, non vérifiées ici : ${unknown.join(' ; ')}`);
});

test('code : chaque paramètre {x} d\'un texte est fourni par l\'appel', () => {
  let checked = 0;
  for (const call of CALLS) {
    const { keys } = keyOf(call);
    if (!keys) continue;
    const given = givenParams(call.args[call.fn === 'tn' ? 2 : 1]);
    if (given === null) continue;   // paramètres passés par une variable : on ne peut pas le dire d'ici
    // Un texte découpé ou complété à la main juste après l'appel : t('…').replace('{x}', …).
    if (/^\s*\.(replace|replaceAll|split)\(/.test(call.code.slice(call.end))) continue;
    const have = new Set(call.fn === 'tn' ? ['n', ...given] : given);
    for (const key of keys.filter(inBoth)) {
      for (const [lang, dict] of DICTS) {
        for (const name of placeholders(dict[key])) {
          checked++;
          assert.ok(have.has(name), `${call.where} : « ${key} » (${lang}) attend {${name}}, que ${call.fn}(…) ne fournit pas — « ${dict[key]} »`);
        }
      }
    }
  }
  assert.ok(checked >= 50, `seulement ${checked} paramètres vérifiés`);
});

// ---- Les textes tirés des données --------------------------------------------------------------------

test('données : chaque valeur affichée par une clé calculée a son texte', () => {
  const need = [];
  for (const goal of GOALS) need.push(`goal.${goal}`, `goal.${goal}.d`);
  for (const level of [1, 2, 3]) need.push(`level.${level}`, `level.${level}.d`);
  for (const place of Object.keys(PLACES)) need.push(`place.${place}.d`);
  for (const slot of SLOTS) need.push(`slot.${slot}`);
  for (const aisle of new Set(MEALS.flatMap(m => m.ingredients.map(i => i.aisle)))) need.push(`aisle.${aisle}`);
  for (const feature of Object.keys(FEATURES)) need.push(`feat.${feature}`, `feat.${feature}.d`);
  // Les états de récupération d'un muscle, et les réponses de la forme du jour (curseurs de 1 à 5).
  for (const state of ['ready', 'recovering', 'tired']) need.push(`rec.${state}`);
  for (let x = 1; x <= 5; x++) need.push(`checkin.energy.${x}`, `checkin.soreness.${x}`);
  for (const key of need) {
    assert.ok(key in FR, `texte français manquant : ${key}`);
    assert.ok(key in EN, `texte anglais manquant : ${key}`);
  }
});

test('données : chaque conseil de charge a son explication', () => {
  // Les notes que la progression peut renvoyer, lues dans son code : note: 'up', note: 'too_heavy'…
  const progression = stripComments(readSource('core/progression.js'));
  const notes = [...new Set([...progression.matchAll(/note:\s*'([a-z_]+)'/g)].map(m => m[1]))];
  for (const note of ['first', 'up', 'reps', 'hold', 'down', 'comeback', 'light', 'harder', 'too_easy', 'too_heavy']) {
    assert.ok(notes.includes(note), `la progression ne renvoie plus la note « ${note} »`);
  }
  for (const note of notes) assert.ok(inBoth(`hint.${note}`), `texte manquant dans une des deux langues : hint.${note}`);
  // Les états que la récupération peut renvoyer.
  const recovery = stripComments(readSource('core/recovery.js'));
  const states = [...new Set([...recovery.matchAll(/'(ready|recovering|tired|[a-z]+)'\s*(?=[:;,)])/g)].map(m => m[1]))].filter(s => `rec.${s}` in FR);
  assert.deepEqual(states.sort(), ['ready', 'recovering', 'tired']);
});

// ---- Les textes qui ne servent plus -------------------------------------------------------------------

test('dictionnaires : textes qui ne semblent plus utilisés (simple note, pas une erreur)', t => {
  const used = new Set();
  const patterns = [];
  for (const call of CALLS) {
    const info = keyOf(call);
    for (const key of info.keys || []) used.add(key);
    if (info.pattern) patterns.push(info.pattern);
  }
  // Une clé écrite telle quelle quelque part dans le code (label: 'tab.today', key: 'coach.first') sert aussi.
  for (const file of sourceFiles()) {
    if (file.startsWith('lang/')) continue;
    for (const { value } of stringsOf(stripComments(readSource(file)))) {
      if (value in FR) used.add(value);
      for (const suffix of ['.one', '.other']) if (`${value}${suffix}` in FR) used.add(`${value}${suffix}`);
    }
  }
  const unused = KEYS.filter(k => !used.has(k) && !patterns.some(p => p.test(k)));
  if (unused.length) {
    t.diagnostic(`${unused.length} texte(s) du dictionnaire ne semblent plus utilisés : ${unused.join(', ')}`);
  } else {
    t.diagnostic('Tous les textes du dictionnaire sont utilisés.');
  }
  // Garde-fou : si presque rien n'est reconnu comme utilisé, c'est le lecteur de code qui est cassé.
  assert.ok(unused.length < KEYS.length / 4, `${unused.length} textes sur ${KEYS.length} paraissent inutilisés : le lecteur de code ne trouve plus les appels`);
});
