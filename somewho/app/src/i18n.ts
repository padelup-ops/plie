import { getLocales } from 'expo-localization';
import { COUNTRY_NAMES } from './countries';
import { fr } from './locales/fr';
import { en } from './locales/en';
import { es } from './locales/es';
import { pt } from './locales/pt';
import { de } from './locales/de';
import { it } from './locales/it';
import { ru } from './locales/ru';
import { ar } from './locales/ar';
import { hi } from './locales/hi';
import { zh } from './locales/zh';
import { ja } from './locales/ja';
import { ko } from './locales/ko';
import { id } from './locales/id';
import { tr } from './locales/tr';
import type { Strings } from './locales/fr';

/** Every language the app is written in. Anything else falls back to English. */
const LANGUAGES = { fr, en, es, pt, de, it, ru, ar, hi, zh, ja, ko, id, tr } satisfies Record<string, Strings>;
export type Lang = keyof typeof LANGUAGES;
/** Each language under its own name, as shown on its lounge. */
export const LANGUAGE_NAMES: Record<Lang, string> = {
  fr: 'Français', en: 'English', es: 'Español', pt: 'Português', de: 'Deutsch', it: 'Italiano', ru: 'Русский',
  ar: 'العربية', hi: 'हिन्दी', zh: '中文', ja: '日本語', ko: '한국어', id: 'Indonesia', tr: 'Türkçe',
};

const locale = getLocales()[0];
const code = locale?.languageCode ?? 'en';
export const lang: Lang = code in LANGUAGES ? (code as Lang) : 'en';
export const t: Strings = LANGUAGES[lang];
/** The phone's own regional variant (fr-CA, pt-PT…), for numbers and dates. */
const tag = locale?.languageTag || lang;

export type ReportReason = keyof Strings['reasons'];

export function formatCount(n: number): string {
  try {
    return new Intl.NumberFormat(tag).format(n);
  } catch {
    return String(n);
  }
}

export function formatDateTime(ts: number): string {
  const d = new Date(ts);
  try {
    return new Intl.DateTimeFormat(tag, { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }).format(d);
  } catch {
    const pad = (n: number) => String(n).padStart(2, '0');
    return `${pad(d.getDate())}/${pad(d.getMonth() + 1)} ${pad(d.getHours())}:${pad(d.getMinutes())}`;
  }
}

/** The flag emoji for a country code, or a white flag when it is unknown. */
export function flagOf(code: string | null): string {
  if (!code || !/^[A-Z]{2}$/.test(code)) return '🏳️';
  return String.fromCodePoint(...[...code].map((c) => 0x1f1e6 + c.charCodeAt(0) - 65));
}

/** "France" for a country code, or a neutral label when it is unknown. */
export function placeName(code: string | null): string {
  if (!code || !/^[A-Z]{2}$/.test(code)) return t.unknownPlace.replace(/^\S+\s/, '');
  return COUNTRY_NAMES[lang][code] ?? code;
}

/** "🇫🇷 France" for a country code, or a neutral label when it is unknown. */
export function placeLabel(code: string | null): string {
  if (!code || !/^[A-Z]{2}$/.test(code)) return t.unknownPlace;
  return `${flagOf(code)} ${COUNTRY_NAMES[lang][code] ?? code}`;
}

/** "11 déc." this year, "11 déc. 2025" otherwise. */
export function formatDay(ts: number): string {
  const d = new Date(ts);
  const sameYear = d.getFullYear() === new Date().getFullYear();
  try {
    return new Intl.DateTimeFormat(tag, { day: 'numeric', month: 'short', ...(sameYear ? {} : { year: 'numeric' }) }).format(d);
  } catch {
    const pad = (n: number) => String(n).padStart(2, '0');
    return `${pad(d.getDate())}/${pad(d.getMonth() + 1)}${sameYear ? '' : `/${d.getFullYear()}`}`;
  }
}
