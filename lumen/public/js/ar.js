// Suivi de la marche (app iOS uniquement).
//
// Dans le navigateur, on ne connaît que la rotation du téléphone : les ennemis restent à distance fixe.
// Dans l'app, le module natif « LumenAR » lance ARKit : il suit aussi la POSITION du téléphone dans la
// pièce et affiche lui-même l'image de la caméra, sous la page (rendue transparente à cet endroit).
// Ici on reçoit la pose de la caméra à chaque image et on la donne à orient.js.
//
// Pendant qu'ARKit tient la caméra, la page ne peut pas l'ouvrir : ce mode sert donc au solo et à
// l'invasion coop (ennemis virtuels). Les modes qui détectent des joueurs gardent la caméra de la page.
import { feedAR, endAR } from './orient.js';
import { settings } from './settings.js';

const cap = () => window.Capacitor;
const call = (method, opts = {}) => cap().nativePromise('LumenAR', method, opts);
let subs = [], supported = null;

export const ar = {
  active: false,   // ARKit affiche la caméra et donne la pose
  tracking: false, // la position est fiable en ce moment
  focal: 0,        // focale verticale en pixels CSS, pour la zone d'affichage
  light: 1000,     // estimation de la lumière ambiante (lumens ; ~1000 = pièce éclairée)
  onFail: null,    // appelé si ARKit s'arrête en cours de partie (main.js relance la caméra de la page)
};

export async function arSupported() {
  if (supported !== null) return supported;
  supported = false;
  if (!(window.LUMEN_APP && cap()?.nativePromise)) return false;
  try { supported = !!(await call('supported')).supported; } catch { /* module absent */ }
  return supported;
}
export const arWanted = async () => settings.walk !== 'off' && await arSupported();

const rectOf = (el) => { const r = el.getBoundingClientRect(); return { x: r.left, y: r.top, width: r.width, height: r.height }; };

// Au lancement de la page : si elle a été rechargée pendant une partie, la vue native tourne encore. On l'arrête.
export function resetAR() { if (window.LUMEN_APP && cap()?.nativePromise) call('stop').catch(() => {}); }

function unsubscribe() { for (const h of subs) { try { h.remove?.(); } catch { /* ignore */ } } subs = []; }

// el : l'élément sous lequel la caméra doit apparaître (la scène de jeu). Retourne true si ARKit a démarré.
export async function startAR(el) {
  if (ar.active) return true;
  // On s'abonne avant de démarrer, pour ne rater ni la première pose ni une panne immédiate.
  const P = cap().Plugins?.LumenAR;
  const add = async (evt, fn) => { try { const h = await P?.addListener?.(evt, fn); if (h) subs.push(h); } catch { /* ignore */ } };
  let first; const got = new Promise((ok) => { first = ok; });
  await add('pose', (e) => {
    ar.tracking = !!e.ok; ar.focal = e.f; ar.light = e.light ?? 1000;
    feedAR(e.t, e.r, ar.tracking);
    first(true);
  });
  await add('state', (e) => {
    if (!e.running) ar.tracking = false;
    // ARKit s'est arrêté pour de bon (erreur de session) : on rend la caméra à la page, la partie continue
    if (e.reason === 'failed') { const was = ar.active; stopAR().then(() => { if (was) ar.onFail?.(); }); first(false); }
  });
  let started = false;
  try { started = !!(await call('start', rectOf(el))).started; } catch { /* module absent */ }
  if (!started) { unsubscribe(); endAR(); return false; }
  ar.active = true;
  // On attend la première pose : le cap de départ de la partie doit être pris dans le repère d'ARKit.
  // Si rien n'arrive (module muet, caméra refusée), on rend la main à la caméra de la page.
  const okPose = await Promise.race([got, new Promise((ok) => setTimeout(() => ok(false), 3000))]);
  if (!okPose) { await stopAR(); return false; }
  document.documentElement.classList.add('ar-native');
  return true;
}

export function layoutAR(el) { if (ar.active) call('layout', rectOf(el)).catch(() => {}); }
export function zoomAR(value) { if (ar.active) call('zoom', { value }).catch(() => {}); }

export async function stopAR() {
  if (!ar.active) return;
  ar.active = false; ar.tracking = false; ar.focal = 0;
  unsubscribe();
  document.documentElement.classList.remove('ar-native');
  endAR();
  try { await call('stop'); } catch { /* ignore */ }
}
