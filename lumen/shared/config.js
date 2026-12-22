// Règles partagées entre le serveur (autorité) et le client (affichage, prédiction).

export const LIMITS = {
  maxPlayers: 12,
  maxSentinels: 2,
  nameMax: 14,
  roomIdleMs: 120_000, // salon vide conservé 2 min (le temps de revenir)
  spawnProtectMs: 2000,
  countdownMs: 4000,
};

// rate = intervalle mini entre deux tirs (ms) ; spread = tolérance de visée
// (fraction du grand côté de l'image) ; zoom = facteur optique.
// pierce : touche toutes les cibles sous le viseur ; near : dégâts qui chutent vite avec la distance ;
// tracer : épaisseur du trait de tir.
// tier : 'free' (toujours disponible), 'rank' (gagné en jouant, au rang indiqué), 'pass' (Pass Arène).
export const WEAPONS = {
  pulse:   { id: 'pulse',   dmg: 12, head: 1.5, rate: 140,  mag: 24, reload: 1400, auto: true,  spread: 0.035, zoom: 1, falloff: [0.05, 0.6], tracer: 1, tier: 'free' },
  scatter: { id: 'scatter', dmg: 38, head: 1.2, rate: 800,  mag: 5,  reload: 2000, auto: false, spread: 0.11,  zoom: 1, falloff: [0.2, 0.3], pierce: true, near: true, tracer: 1.4, tier: 'free' },
  needle:  { id: 'needle',  dmg: 20, head: 2.2, rate: 240,  mag: 10, reload: 900,  auto: false, spread: 0.02,  zoom: 1, falloff: [0.05, 0.6], tracer: 0.8, tier: 'rank', rank: 3 },
  lance:   { id: 'lance',   dmg: 55, head: 2.0, rate: 1100, mag: 4,  reload: 2200, auto: false, spread: 0.015, zoom: 2, falloff: null, pierce: true, tracer: 1.8, tier: 'pass' },
  arc:     { id: 'arc',     dmg: 15, head: 1.5, rate: 110,  mag: 21, reload: 1500, auto: false, spread: 0.03,  zoom: 1, falloff: [0.05, 0.6], burst: 3, burstGap: 380, tracer: 1, tier: 'pass' },
  echo:    { id: 'echo',    dmg: 26, head: 1.8, rate: 130,  mag: 16, reload: 1600, auto: false, spread: 0.022, zoom: 1.5, falloff: [0.04, 0.7], burst: 2, burstGap: 520, tracer: 1.2, tier: 'pass' },
  vortex:  { id: 'vortex',  dmg: 6,  head: 1.3, rate: 65,   mag: 60, reload: 2600, auto: true,  spread: 0.06,  zoom: 1, falloff: [0.1, 0.5], tracer: 0.7, tier: 'pass' },
  nova:    { id: 'nova',    dmg: 85, head: 1.3, rate: 1700, mag: 2,  reload: 2600, auto: false, spread: 0.075, zoom: 1, falloff: null, pierce: true, tracer: 2.4, tier: 'pass' },
};

// Palier gratuit et Pass Arène (achat unique dans l'app). En ligne, le serveur fait autorité :
// il suffit que l'hôte ait le Pass pour que toute la partie soit débloquée.
export const PASS = {
  productId: 'com.padelup.lumenclash.pass',
  freePlayers: 2,       // joueurs par partie sans Pass
  freeModes: ['ffa'],   // modes de jeu sans Pass
};
// Un blaster est-il utilisable ? pass : Pass du joueur ou de la partie ; rank : rang de carrière du joueur.
export function weaponUnlocked(id, { pass = false, rank = 0 } = {}) {
  const w = WEAPONS[id];
  if (!w) return false;
  return pass || w.tier === 'free' || (w.tier === 'rank' && rank >= w.rank);
}
// Tir automatique d'une Balise (téléphone posé).
export const SENTINEL = { dmg: 14, rate: 1300, warn: 500 };

export const GADGETS = {
  shield:     { id: 'shield',     cooldown: 30_000, duration: 3000 },
  overcharge: { id: 'overcharge', cooldown: 40_000, duration: 5000 },
  medkit:     { id: 'medkit',     cooldown: 45_000, heal: 40 },
};

export const ZONE_MUL = { head: null /* = arme.head */, body: 1, limb: 0.7 };

export const SETTING_CHOICES = {
  mode: ['ffa', 'teams', 'coop'],
  hp: [50, 100, 150, 200, 300],
  lives: [0, 1, 3, 5, 10], // 0 = illimitées
  duration: [3, 5, 8, 10, 15, 20], // minutes
  respawn: [3, 5, 10, 15], // secondes
  dmgMul: [0.5, 1, 1.5, 2],
};

export const DEFAULT_SETTINGS = {
  mode: 'ffa', hp: 100, lives: 0, duration: 5, respawn: 5, dmgMul: 1,
  friendlyFire: false, gadgets: true,
};

export function clampSettings(input, base = DEFAULT_SETTINGS) {
  const out = { ...base };
  if (!input || typeof input !== 'object') return out;
  for (const k of Object.keys(SETTING_CHOICES)) {
    if (SETTING_CHOICES[k].includes(input[k])) out[k] = input[k];
  }
  for (const k of ['friendlyFire', 'gadgets']) {
    if (typeof input[k] === 'boolean') out[k] = input[k];
  }
  return out;
}

// Couleurs de joueur (chacun pour soi) et d'équipe. Choisies pour rester
// lisibles sur une image caméra, y compris pour les daltoniens (teinte + clarté).
export const PLAYER_COLORS = [
  '#ffd23f', '#3fd0ff', '#ff6b4a', '#7dff8a', '#c58bff', '#ff8fd0',
  '#f4f4f4', '#ffa63f', '#4affd6', '#8aa8ff', '#d7ff4a', '#ff4a8a',
];
export const TEAM_COLORS = { A: '#ffc53d', B: '#4cc9ff' };

// --- Signature de tenue -----------------------------------------------------
// Histogramme de 11 cases : 8 teintes (pixels colorés) + 3 niveaux de gris
// (sombre / moyen / clair), normalisé à 1. Sert à savoir QUI est dans le viseur.
export const SIG_BINS = 11;

// Une signature de tenue : 11 valeurs pour le torse, suivies de 11 pour les jambes quand elles sont visibles.
export function validSig(s) {
  return Array.isArray(s) && (s.length === SIG_BINS || s.length === SIG_BINS * 2) && s.every((v) => typeof v === 'number' && v >= 0 && v <= 1.001);
}

// Distance entre deux signatures. 0 = identique, 2 = opposé. Le haut compte davantage que le bas
// (beaucoup de gens portent le même jean) ; sans jambes d'un côté ou de l'autre, seul le haut compte.
const LEGS_WEIGHT = 0.35;
export function sigDistance(a, b) {
  const top = zoneDistance(a, b, 0);
  if (a.length < SIG_BINS * 2 || b.length < SIG_BINS * 2) return top;
  return (1 - LEGS_WEIGHT) * top + LEGS_WEIGHT * zoneDistance(a, b, SIG_BINS);
}
// Distance L1 sur une zone, avec un léger lissage circulaire des teintes pour tolérer les changements d'éclairage.
function zoneDistance(a, b, at) {
  const sa = smoothHue(a.slice(at, at + SIG_BINS)), sb = smoothHue(b.slice(at, at + SIG_BINS));
  let d = 0;
  for (let i = 0; i < SIG_BINS; i++) d += Math.abs(sa[i] - sb[i]);
  return d;
}
// Deux joueurs dont les tenues scannées sont plus proches que ça seront confondus : le salon le signale.
export const SIG_TWIN = 0.3;
function smoothHue(s) {
  const o = s.slice();
  for (let i = 0; i < 8; i++) {
    o[i] = 0.6 * s[i] + 0.2 * s[(i + 7) % 8] + 0.2 * s[(i + 1) % 8];
  }
  // gris : lissage entre voisins (ombre <-> moyen <-> clair)
  o[8] = 0.75 * s[8] + 0.25 * s[9];
  o[9] = 0.6 * s[9] + 0.2 * s[8] + 0.2 * s[10];
  o[10] = 0.75 * s[10] + 0.25 * s[9];
  return o;
}

// Atténuation des dégâts avec la distance, estimée par la taille apparente
// de la cible (size = hauteur du torse / grand côté de l'image).
export function falloffMul(weapon, size) {
  const f = weapon.falloff;
  if (!f || typeof size !== 'number') return 1;
  const [full, min] = f;
  if (size >= full) return 1;
  const t = Math.max(0, size / full);
  return min + (1 - min) * t;
}

export function shotDamage(weaponId, zone, size, { dmgMul = 1, overcharged = false } = {}) {
  const w = WEAPONS[weaponId];
  if (!w) return 0;
  const zm = zone === 'head' ? w.head : zone === 'limb' ? ZONE_MUL.limb : 1;
  const d = w.dmg * zm * falloffMul(w, size) * dmgMul * (overcharged ? 2 : 1);
  return Math.max(1, Math.round(d));
}
