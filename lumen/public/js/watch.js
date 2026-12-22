// Apple Watch : le radar au poignet. L'iPhone envoie à la montre, cinq fois par seconde, ce que montre le radar
// du jeu (où sont les ennemis par rapport au regard), la vie, le score et le temps ; et, à part, les coups reçus
// pour qu'elle les fasse sentir. Sans montre, sans app ouverte dessus ou sur le web, tout ceci ne fait rien.
//
// Module natif « LumenWatch » (ios/App/App/LumenWatchPlugin.swift) : status, update, event, idle ; évènement « state ».
const cap = () => window.Capacitor;
const call = (method, opts = {}) => cap().nativePromise('LumenWatch', method, opts);
const here = () => !!window.LUMEN_APP && !!cap()?.nativePromise;   // l'app iOS, comme pour les autres modules natifs

export const watch = {
  supported: false,  // l'app tourne sur un iPhone qui sait parler à une montre
  paired: false,     // une montre est jumelée
  installed: false,  // l'app Lumen Clash est installée dessus
  reachable: false,  // elle est ouverte au poignet : le radar passe
  onChange: null,
};
const PERIOD = 200;   // ms entre deux envois
const MAX = 24;       // points au plus : au-delà, le cadran est illisible et le message trop gros
const KIND = { drone: 0, crawler: 1, swarm: 2, boss: 3, bolt: 4, orb: 5 };
let lastAt = 0, started = false;

function apply(s) {
  if (!s) return;
  Object.assign(watch, { supported: !!s.supported, paired: !!s.paired, installed: !!s.installed, reachable: !!s.reachable });
  watch.onChange?.(watch);
}

export async function initWatch() {
  if (started || !here()) return watch;
  started = true;
  try {
    cap().Plugins?.LumenWatch?.addListener?.('state', apply);
    apply(await call('status'));
  } catch { /* module absent : ancienne version de l'app */ }
  return watch;
}

// Ce que la montre reçoit. Fonction pure (testée) : angles en degrés, 0 = droit devant, positif = à droite ;
// distances de 0 à 100 (bord du radar) ; les plus proches d'abord, et pas plus de MAX points.
export function packet({ mode = 'solo', things = [], viewYaw = 0, range = 11, hp = 0, hpMax = 100, score = '', left = -1, label = '', alive = true }) {
  const b = things
    .filter((e) => e && KIND[e.type] !== undefined && Number.isFinite(e.yaw) && Number.isFinite(e.dist))
    .sort((x, y) => x.dist - y.dist)
    .slice(0, MAX)
    .map((e) => {
      const a = Math.atan2(Math.sin(e.yaw - viewYaw), Math.cos(e.yaw - viewYaw));
      return [Math.round(a * 180 / Math.PI), Math.round(Math.max(0, Math.min(1, e.dist / range)) * 100), KIND[e.type], e.charge > 0 ? 1 : 0];
    });
  return {
    v: 1, s: 'game', m: mode,
    hp: Math.round(Math.max(0, Math.min(1, hpMax > 0 ? hp / hpMax : 0)) * 100),
    sc: String(score), t: left >= 0 ? Math.ceil(left) : -1, l: String(label), a: alive ? 1 : 0, b,
  };
}

// Appelé à chaque image par le mode de jeu : « make » ne construit le paquet que s'il part vraiment.
export function feed(make, now = performance.now()) {
  if (!watch.reachable || now - lastAt < PERIOD) return false;
  lastAt = now;
  call('update', { p: JSON.stringify(make()) }).catch(() => {});
  return true;
}

// Un coup au poignet : hit (touché), down (hors combat), kill, wave (nouvelle vague, départ), end (fin de partie).
export function pulse(name) {
  if (!watch.reachable) return;
  call('event', { name }).catch(() => {});
}

// Fin de partie, retour au menu : la montre repasse à l'écran d'attente.
export function idle() {
  if (!watch.supported || !watch.installed) return;
  lastAt = 0;
  call('idle').catch(() => {});
}
