// Mise en forme : charges (kg ou lb), dates, durées.
import { state } from '../store.js';
import { lang, t } from '../i18n.js';

const LB = 2.20462;

export const unitLabel = () => (state.units === 'lb' ? 'lb' : 'kg');

// Kilos stockés -> nombre affiché dans l'unité choisie.
export function fromKg(kg) {
  if (kg === null || kg === undefined) return null;
  if (state.units !== 'lb') return Math.round(kg * 100) / 100;
  return Math.round(kg * LB * 2) / 2;
}

// Nombre saisi dans l'unité choisie -> kilos.
export function toKg(v) {
  if (v === null || v === undefined || v === '' || Number.isNaN(Number(v))) return null;
  const n = Math.max(0, Number(v));
  return state.units === 'lb' ? Math.round((n / LB) * 100) / 100 : n;
}

export function num(v, digits = 1) {
  if (v === null || v === undefined) return '';
  return new Intl.NumberFormat(lang() === 'fr' ? 'fr-FR' : 'en-GB', { maximumFractionDigits: digits }).format(v);
}

export function weight(kg, withUnit = true) {
  if (kg === null || kg === undefined) return '';
  return num(fromKg(kg), 1) + (withUnit ? ' ' + unitLabel() : '');
}

// Gros volumes : 12 480 kg -> « 12,5 t » ; en livres, on reste en milliers.
export function bigWeight(kg) {
  if (state.units === 'lb') return num(Math.round(kg * LB), 0) + ' lb';
  return kg >= 10000 ? num(kg / 1000, 1) + ' t' : num(kg, 0) + ' kg';
}

const locale = () => (lang() === 'fr' ? 'fr-FR' : 'en-GB');

export function dateShort(ts) {
  return new Intl.DateTimeFormat(locale(), { day: 'numeric', month: 'short' }).format(new Date(ts));
}

export function dateLong(ts) {
  return new Intl.DateTimeFormat(locale(), { weekday: 'long', day: 'numeric', month: 'long' }).format(new Date(ts));
}

export function weekdayLetter(ts) {
  return new Intl.DateTimeFormat(locale(), { weekday: 'narrow' }).format(new Date(ts));
}

export function minutes(sec) {
  const m = Math.max(1, Math.round(sec / 60));
  if (m < 60) return t('fmt.min', { n: m });
  return t('fmt.hmin', { h: Math.floor(m / 60), m: String(m % 60).padStart(2, '0') });
}

export function clock(sec) {
  const s = Math.max(0, Math.round(sec));
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
}

// Combien de temps depuis une date : « aujourd'hui », « hier », « il y a 4 jours ».
export function ago(ts, now = Date.now()) {
  const a = new Date(ts); a.setHours(0, 0, 0, 0);
  const b = new Date(now); b.setHours(0, 0, 0, 0);
  const d = Math.round((b - a) / 86400000);
  if (d <= 0) return t('fmt.today');
  if (d === 1) return t('fmt.yesterday');
  return t('fmt.days_ago', { n: d });
}

// Cible d'une série : « 8 à 12 », « 30 à 60 s ».
export function repRange(item, ex) {
  const unit = ex?.unit === 'time' ? ' s' : '';
  return item.repMin === item.repMax ? `${item.repMin}${unit}` : `${item.repMin}–${item.repMax}${unit}`;
}

export function hoursLabel(hours) {
  if (hours <= 0) return t('rec.ready');
  if (hours < 24) return t('rec.in_hours', { n: hours });
  return t('rec.in_days', { n: Math.round(hours / 24) });
}
