// Traductions. Le français est la langue source, toujours chargée (repli).
import fr from './lang/fr.js';
import { settings, save } from './settings.js';

export const LANGS = ['fr', 'en', 'es', 'de', 'ru', 'ar', 'ja', 'zh', 'ko'];
export const LANG_NAMES = { fr: 'Français', en: 'English', es: 'Español', de: 'Deutsch', ru: 'Русский', ar: 'العربية', ja: '日本語', zh: '简体中文', ko: '한국어' };
const cache = { fr };
let current = fr;
let code = 'fr';

function detect() {
  const prefs = navigator.languages?.length ? navigator.languages : [navigator.language || 'fr'];
  for (const p of prefs) {
    const c = String(p).slice(0, 2).toLowerCase();
    if (LANGS.includes(c)) return c;
  }
  return 'en';
}

export async function initLang() {
  await setLang(settings.lang && LANGS.includes(settings.lang) ? settings.lang : detect(), false);
}

export async function setLang(c, persist = true) {
  if (!LANGS.includes(c)) c = 'fr';
  if (!cache[c]) {
    try { cache[c] = (await import(`./lang/${c}.js`)).default; } catch { cache[c] = fr; }
  }
  current = cache[c]; code = c;
  document.documentElement.lang = c;
  document.documentElement.dir = current._dir || 'ltr';
  if (persist) save({ lang: c });
  applyDom(document);
}

export const lang = () => code;

// Tablette (iPad…) : écran tactile dont le petit côté fait au moins 700 px. Un pliable déplié reste un téléphone.
const TABLET = navigator.maxTouchPoints > 0 && (/iPad/.test(navigator.userAgent) || Math.min(screen.width, screen.height) >= 700);
export const isTablet = () => TABLET;

export function t(key, vars) {
  // une clé « xxx.tablet » remplace « xxx » sur tablette (« ta tablette » au lieu de « ton téléphone »)
  const alt = TABLET ? key + '.tablet' : null;
  let s = (alt && (current[alt] ?? fr[alt])) ?? current[key] ?? fr[key] ?? key;
  if (vars) for (const k in vars) s = s.replaceAll(`{${k}}`, vars[k]);
  return s;
}

// <span data-i18n="clé">, <input data-i18n-ph="clé">, <button data-i18n-label="clé">
export function applyDom(root) {
  for (const el of root.querySelectorAll('[data-i18n]')) el.textContent = t(el.dataset.i18n);
  for (const el of root.querySelectorAll('[data-i18n-ph]')) el.placeholder = t(el.dataset.i18nPh);
  for (const el of root.querySelectorAll('[data-i18n-label]')) el.setAttribute('aria-label', t(el.dataset.i18nLabel));
}
