// Pass Arène : l'achat unique du jeu.
//  - Dans l'app iOS, il passe par StoreKit (module natif « LumenStore »). Le jeton signé par Apple est
//    gardé sur l'appareil (le solo marche hors ligne) et présenté au serveur, qui le vérifie.
//  - Dans le navigateur, il n'y a pas d'achat : on joue au palier gratuit, ou dans la partie d'un hôte qui a le Pass.
import { settings, save } from './settings.js';
import { presentPass } from './net.js';

const cap = () => window.Capacitor;
const call = (method, opts = {}) => cap().nativePromise('LumenStore', method, opts);
const listeners = new Set();

export const pass = {
  owned: false,
  price: null,     // prix localisé donné par l'App Store, p. ex. « 4,99 € »
  canBuy: false,   // un achat est possible ici (app iOS avec le produit disponible)
};
// Jeton de développement (tests) : simule un achat sans App Store. Le serveur ne l'accepte que s'il est configuré pour.
const devToken = () => window.__LUMEN_PASS_DEV || null;
const inApp = () => !!(window.LUMEN_APP && cap()?.nativePromise);

function apply(owned, token) {
  const changed = pass.owned !== !!owned;
  pass.owned = !!owned;
  save({ passToken: owned ? token : null });
  presentPass(owned ? token : null);
  if (changed) for (const fn of listeners) { try { fn(pass.owned); } catch (e) { console.error(e); } }
}
export const onPass = (fn) => { listeners.add(fn); return () => listeners.delete(fn); };

export async function initPass() {
  // ce que l'appareil sait déjà (utile hors ligne), puis ce que dit l'App Store
  if (settings.passToken) { pass.owned = true; presentPass(settings.passToken); }
  if (devToken()) { pass.canBuy = true; pass.price = '4,99 €'; if (window.__LUMEN_PASS_OWNED) apply(true, devToken()); return; }
  if (!inApp()) return;
  try {
    cap().Plugins?.LumenStore?.addListener?.('pass', (e) => apply(e.owned, e.jws));
    const [ent, prod] = await Promise.all([call('entitlement'), call('product')]);
    pass.canBuy = !!prod.available; pass.price = prod.price || null;
    // l'App Store fait foi : achat remboursé -> retiré ; achat fait sur un autre appareil -> ajouté
    if (ent.owned || !ent.error) apply(ent.owned, ent.jws);
    for (const fn of listeners) fn(pass.owned);
  } catch (e) { console.warn('[lumen] boutique indisponible', e); }
}

// Résultat : 'owned' | 'cancelled' | 'pending' (achat à approuver, p. ex. par un parent) | 'error'
export async function buyPass() {
  if (devToken()) { apply(true, devToken()); return 'owned'; }
  if (!inApp()) return 'error';
  try {
    const r = await call('purchase');
    if (r.owned) { apply(true, r.jws); return 'owned'; }
    return r.cancelled ? 'cancelled' : r.pending ? 'pending' : 'error';
  } catch { return 'error'; }
}

// Résultat : 'owned' | 'none' | 'error'
export async function restorePass() {
  if (devToken()) return pass.owned ? 'owned' : 'none';
  if (!inApp()) return 'error';
  try {
    const r = await call('restore');
    apply(r.owned, r.jws);
    return r.owned ? 'owned' : 'none';
  } catch { return 'error'; }
}
