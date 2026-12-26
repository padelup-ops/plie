// Textes de l'interface, en français et en anglais.
import { state } from './store.js';
import { FR } from './lang/fr.js';
import { EN } from './lang/en.js';

const DICT = { fr: FR, en: EN };

export function lang() {
  if (state.lang === 'fr' || state.lang === 'en') return state.lang;
  const nav = (typeof navigator !== 'undefined' && navigator.language) || 'fr';
  return nav.toLowerCase().startsWith('fr') ? 'fr' : 'en';
}

// t('cle', { n: 3 }) : remplace {n} dans le texte. Une clé absente s'affiche telle quelle, pour être repérée.
export function t(key, params) {
  let text = DICT[lang()][key] ?? DICT.fr[key] ?? key;
  if (params) for (const [k, v] of Object.entries(params)) text = text.replaceAll(`{${k}}`, String(v));
  return text;
}

// Pluriel : cle.one pour 0 ou 1 en français, 1 en anglais ; cle.other sinon.
export function tn(key, n, params) {
  const one = lang() === 'fr' ? n < 2 : n === 1;
  return t(`${key}.${one ? 'one' : 'other'}`, { n, ...params });
}

// Texte d'une donnée bilingue ({ fr, en }).
export const L = obj => (obj && (obj[lang()] ?? obj.fr)) || '';
