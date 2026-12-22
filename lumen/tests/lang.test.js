// Langues du jeu : chaque fichier a exactement les clés du français (langue source), les mêmes
// emplacements à remplir ({name}, {n}…) et aucune valeur vide.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import fr from '../public/js/lang/fr.js';

const here = new URL('../public/js/', import.meta.url);
const declared = /export const LANGS = \[([^\]]+)\]/.exec(readFileSync(new URL('i18n.js', here), 'utf8'))[1].match(/[a-z]+/g);
const holes = (s) => (String(s).match(/\{[a-zA-Z0-9]+\}/g) || []).sort().join();

test('la liste des langues correspond aux fichiers', () => {
  const files = readdirSync(new URL('lang/', here)).filter((f) => f.endsWith('.js')).map((f) => f.slice(0, -3)).sort();
  assert.deepEqual([...declared].sort(), files);
  const names = /export const LANG_NAMES = \{([^}]+)\}/.exec(readFileSync(new URL('i18n.js', here), 'utf8'))[1];
  for (const c of declared) assert.ok(new RegExp(`\\b${c}:`).test(names), `nom affiché de ${c}`);
});

for (const code of declared.filter((c) => c !== 'fr')) {
  test(`${code} : mêmes clés et mêmes emplacements que le français`, async () => {
    const dict = (await import(`../public/js/lang/${code}.js`)).default;
    assert.deepEqual(Object.keys(dict).filter((k) => !(k in fr)), [], 'clés en trop');
    assert.deepEqual(Object.keys(fr).filter((k) => !(k in dict)), [], 'clés manquantes');
    for (const k of Object.keys(fr)) {
      assert.ok(String(dict[k]).trim(), `${k} est vide`);
      assert.equal(holes(dict[k]), holes(fr[k]), `emplacements de ${k}`);
    }
    assert.ok(dict._name && ['ltr', 'rtl'].includes(dict._dir));
  });
}
