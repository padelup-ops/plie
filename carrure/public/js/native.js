// Ce qui dépend de l'app iPhone : l'achat du Pass (StoreKit, module natif « CarrureStore ») et les vibrations.
// Dans un navigateur, il n'y a pas d'achat : tout le gratuit marche, le Pass s'achète dans l'app.

import { state, update } from './store.js';
import { PASS } from './core/offer.js';

const cap = () => window.Capacitor;
export const inApp = () => !!(window.CARRURE_APP && cap()?.nativePromise);
const call = (method, opts = {}) => cap().nativePromise('CarrureStore', method, opts);

export const store = {
  price: null,      // prix localisé donné par l'App Store
  canBuy: false     // un achat est possible ici
};

function setOwned(owned) {
  if (state.pass.owned !== !!owned) update(s => { s.pass.owned = !!owned; });
}

export async function initStore() {
  if (!inApp()) return;
  try {
    cap().Plugins?.CarrureStore?.addListener?.('pass', e => setOwned(e.owned));
    const [ent, prod] = await Promise.all([call('entitlement'), call('product')]);
    store.canBuy = !!prod.available;
    store.price = prod.price || null;
    // L'App Store fait foi : remboursé -> retiré ; acheté sur un autre appareil -> ajouté.
    if (ent.owned || !ent.error) setOwned(ent.owned);
  } catch (e) { console.warn('[carrure] boutique indisponible', e); }
}

// Résultat : 'owned' | 'cancelled' | 'pending' | 'error'
export async function buyPass() {
  if (!inApp()) return 'error';
  try {
    const r = await call('purchase');
    if (r.owned) { setOwned(true); return 'owned'; }
    return r.cancelled ? 'cancelled' : r.pending ? 'pending' : 'error';
  } catch { return 'error'; }
}

// Résultat : 'owned' | 'none' | 'error'
export async function restorePass() {
  if (!inApp()) return 'error';
  try {
    const r = await call('restore');
    setOwned(r.owned);
    return r.owned ? 'owned' : 'none';
  } catch { return 'error'; }
}

export function priceLabel(lang) {
  return store.price || PASS.fallbackPrice[lang] || PASS.fallbackPrice.fr;
}

// La charnière de l'iPhone Duo (module natif « Hinge ») : fermé, entrouvert ou ouvert, et l'angle.
// Sur un autre iPhone le module répond « none » ; dans un navigateur il n'existe pas. Dans les deux cas
// l'app se comporte comme à plat : seule la mise en page dépend de la charnière, jamais une fonction.
export async function watchHinge(onChange) {
  if (!inApp()) return;
  try {
    cap().Plugins?.Hinge?.addListener?.('change', onChange);
    onChange(await cap().nativePromise('Hinge', 'status', {}));
  } catch { /* pas de charnière, ou module absent */ }
}

// Petit coup dans la main à la fin d'un repos ou quand une série est validée.
export function buzz(style = 'LIGHT') {
  try {
    if (inApp()) cap().nativePromise('Haptics', 'impact', { style }).catch(() => {});
    else if (navigator.vibrate) navigator.vibrate(style === 'HEAVY' ? [60, 40, 60] : 15);
  } catch { /* pas de vibreur */ }
}

// L'heure et la batterie en clair ou en foncé : la série en plein écran est sur fond d'encre, même en mode clair.
// 'DARK' = fond foncé, 'LIGHT' = fond clair, 'DEFAULT' = comme le téléphone.
export function statusBar(style) {
  if (!inApp()) return;
  try { cap().nativePromise('SystemBars', 'setStyle', { style }).catch(() => {}); } catch { /* module absent */ }
}

export function hideSplash() {
  if (!inApp()) return;
  try { cap().nativePromise('SplashScreen', 'hide', { fadeOutDuration: 150 }).catch(() => {}); } catch { /* module absent */ }
}

// Garde l'écran allumé pendant une séance, là où le système le permet.
let lock = null;
export async function keepAwake(on) {
  try {
    if (on && !lock && navigator.wakeLock) lock = await navigator.wakeLock.request('screen');
    if (!on && lock) { await lock.release(); lock = null; }
  } catch { lock = null; }
}
