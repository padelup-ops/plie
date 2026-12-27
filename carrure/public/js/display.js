// Sur quel écran l'app tourne, et comment l'iPhone Duo est tenu.
//
// Le Duo a deux écrans presque carrés : l'extérieur (fermé, environ 466 × 678 points) et l'intérieur
// (ouvert, environ 951 × 669). La pliure passe au milieu de l'écran intérieur, parallèle à son petit côté :
// tenu en largeur, il s'ouvre comme un livre (pliure verticale) ; tenu en hauteur, il se pose comme un
// ordinateur portable (pliure horizontale). Un iPhone classique est bien plus allongé : la forme de la
// fenêtre suffit donc à reconnaître l'écran, sans rien demander au système.
//
// La posture (à plat ou à moitié plié) vient de la charnière, que seule l'app iPhone connaît (module natif
// « Hinge »). Sans elle, l'app considère l'appareil à plat : aucune fonction n'en dépend, seule la mise en page change.
//
// Ce module pose sur <html> : data-display, data-fold, data-posture, data-layout, data-rail.
// La feuille css/duo.css fait le reste.

// Entrouvert entre ces deux angles, l'appareil tient debout tout seul ; au-delà il est presque à plat.
export const HALF_MIN = 60;
export const HALF_MAX = 150;
// À partir de cette largeur, une marge latérale est la colonne du système (heure, batterie, caméra).
export const RAIL_MIN = 70;

// 'phone' | 'outer' (Duo fermé) | 'inner' (Duo ouvert) | 'pad' (grande fenêtre)
export function displayOf(w, h) {
  const short = Math.min(w, h), long = Math.max(w, h);
  if (!(short > 0)) return 'phone';
  const ratio = long / short;
  if (short >= 744) return 'pad';
  if (short >= 600 && ratio < 1.6) return 'inner';
  if (short >= 430 && ratio < 1.75) return 'outer';
  return 'phone';
}

// Sens de la pliure sur l'écran intérieur : 'v' (livre) ou 'h' (posé comme un portable). Ailleurs : null.
export function foldOf(display, w, h) {
  return display === 'inner' ? (w > h ? 'v' : 'h') : null;
}

// hinge : { status: 'closed' | 'partial' | 'open' | 'none', angle? (degrés) }, tel que le donne le module natif.
export function postureOf(hinge) {
  if (!hinge || hinge.status !== 'partial') return 'flat';
  const a = Number(hinge.angle);
  if (!Number.isFinite(a)) return 'half';
  return a >= HALF_MIN && a <= HALF_MAX ? 'half' : 'flat';
}

// La mise en page :
//   'one'   une colonne (iPhone, Duo fermé, Duo ouvert à plat tenu en hauteur)
//   'book'  deux pages côte à côte, la gouttière sur la pliure (Duo ouvert tenu en largeur)
//   'table' deux moitiés l'une au-dessus de l'autre (Duo ouvert, à moitié plié, posé sur une table)
//   'low'   écran bas et large (Duo fermé tourné en largeur, ou posé en tente)
export function layoutOf(display, fold, posture, w, h) {
  if (display === 'inner') return fold === 'v' ? 'book' : posture === 'half' ? 'table' : 'one';
  if (display === 'outer' && w > h) return 'low';
  return 'one';
}

// La colonne du système sur le Duo : les onglets s'y rangent à la verticale, comme dans les apps d'Apple.
export function railOf(display, insets) {
  if (display !== 'outer' && display !== 'inner') return null;
  const l = insets?.l || 0, r = insets?.r || 0;
  if (r >= RAIL_MIN && r >= l) return 'right';
  if (l >= RAIL_MIN) return 'left';
  return null;
}

export function describe({ w, h, hinge = null, insets = null }) {
  const display = displayOf(w, h);
  const fold = foldOf(display, w, h);
  const posture = display === 'inner' ? postureOf(hinge) : 'flat';
  return { display, fold, posture, layout: layoutOf(display, fold, posture, w, h), rail: railOf(display, insets) };
}

// ---------------------------------------------------------------------------------------------------------
// Côté page

let hinge = null;
let current = { display: 'phone', fold: null, posture: 'flat', layout: 'one', rail: null };
let probe = null;
const watchers = new Set();

// Les marges sûres, lues sur un élément témoin : env() ne se lit pas directement depuis le script.
function insets() {
  if (!probe) {
    probe = document.createElement('div');
    probe.setAttribute('aria-hidden', 'true');
    probe.style.cssText = 'position:fixed;left:0;top:0;width:0;height:0;visibility:hidden;pointer-events:none;' +
      'padding-left:var(--safe-l,0px);padding-right:var(--safe-r,0px)';
    document.documentElement.append(probe);
  }
  const cs = getComputedStyle(probe);
  return { l: parseFloat(cs.paddingLeft) || 0, r: parseFloat(cs.paddingRight) || 0 };
}

function same(a, b) {
  return a.display === b.display && a.fold === b.fold && a.posture === b.posture && a.layout === b.layout && a.rail === b.rail;
}

// Relit la fenêtre et met <html> à jour. Prévient les abonnés seulement si quelque chose a changé.
export function refreshDisplay() {
  const next = describe({ w: window.innerWidth, h: window.innerHeight, hinge, insets: insets() });
  const root = document.documentElement;
  for (const key of ['display', 'fold', 'posture', 'layout', 'rail']) {
    if (next[key]) root.dataset[key] = next[key]; else delete root.dataset[key];
  }
  const changed = !same(next, current);
  const before = current;
  current = next;
  if (changed) for (const fn of watchers) fn(next, before);
  return next;
}

// L'app iPhone annonce un mouvement de la charnière.
export function setHinge(next) {
  hinge = next && typeof next === 'object' ? { status: String(next.status || 'none'), angle: next.angle } : null;
  return refreshDisplay();
}

export const display = () => current;

export function onDisplayChange(fn) { watchers.add(fn); return () => watchers.delete(fn); }

export function initDisplay() {
  window.addEventListener('resize', refreshDisplay);
  window.addEventListener('orientationchange', refreshDisplay);
  window.visualViewport?.addEventListener?.('resize', refreshDisplay);
  return refreshDisplay();
}
