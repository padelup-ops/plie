// Réglages locaux (aucun compte : tout reste sur l'appareil).
const KEY = 'lumen.settings.v1';

export const DEFAULTS = {
  lang: null,
  name: '',
  weapon: 'pulse',
  aim: 'fixed',        // fixed | gyro | touch
  reticleY: 0.45,      // hauteur du viseur (0 = haut, 1 = bas)
  sensitivity: 1,
  hand: 'right',       // côté du bouton de tir
  autoReload: true,
  haptics: true,
  sound: true,
  music: true,
  flashes: false,      // true = réduire les flashs
  perf: 'auto',        // auto | eco | high
  duo: 'auto',         // auto | single | dual
  duoSide: 'end',      // côté du panneau tactique
  viewRot: 0,          // correction manuelle d'orientation AR (0/90/180/270)
  walk: 'auto',        // suivi de la marche dans l'app (ARKit) : auto | off
  headTips: 0,         // nombre de parties où le conseil « vise la tête » a déjà été affiché
  zone: null,          // zone de jeu en solo : front (devant moi) | around (tout autour) ; null = pas encore choisi
  safetySeen: false,
  onboarded: false,    // introduction déjà vue
  passToken: null,     // preuve d'achat du Pass Arène (signée par Apple), gardée pour jouer hors ligne
  best: { wave: 0, score: 0 },
};

function load() {
  try {
    const raw = JSON.parse(localStorage.getItem(KEY) || '{}');
    return { ...DEFAULTS, ...raw, best: { ...DEFAULTS.best, ...(raw.best || {}) } };
  } catch { return { ...DEFAULTS }; }
}

export const settings = load();
const listeners = new Set();

export function save(patch) {
  if (patch) Object.assign(settings, patch);
  try { localStorage.setItem(KEY, JSON.stringify(settings)); } catch { /* navigation privée */ }
  for (const fn of listeners) fn(settings);
}

export function onSettings(fn) { listeners.add(fn); return () => listeners.delete(fn); }

export function resetSettings() {
  const keep = { name: settings.name, best: settings.best, safetySeen: settings.safetySeen, onboarded: settings.onboarded, lang: settings.lang, passToken: settings.passToken, zone: settings.zone };
  save({ ...DEFAULTS, ...keep });
}

// Jeton de session par partie (pour reprendre son siège après une coupure).
export function roomToken(code, value) {
  const k = `lumen.token.${code}`;
  try {
    if (value === undefined) return sessionStorage.getItem(k) || localStorage.getItem(k);
    if (value === null) { sessionStorage.removeItem(k); localStorage.removeItem(k); return null; }
    sessionStorage.setItem(k, value); localStorage.setItem(k, value);
  } catch { /* ignore */ }
  return value;
}

// Mode éco : image caméra plus petite, moins d'effets, détection moins fréquente.
// Automatique sur les petits appareils, et déclenché en cours de partie si
// l'affichage rame (voir Stage) : c'est la parade aux plantages sur anciens iPhone.
let runtimeEco = false;
export function setRuntimeEco(v) { runtimeEco = v; }
export function ecoMode() {
  if (settings.perf === 'eco') return true;
  if (settings.perf === 'high') return false;
  if (runtimeEco) return true;
  const mem = navigator.deviceMemory;
  const smallScreen = Math.min(screen.width, screen.height) * (window.devicePixelRatio || 1) < 900;
  return (mem && mem <= 3) || smallScreen;
}
