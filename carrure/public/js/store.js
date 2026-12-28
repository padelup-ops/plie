// L'état de l'app, gardé sur l'appareil (localStorage). Pas de compte, pas de serveur.
// Si le stockage est indisponible (navigation privée, cadre restreint), l'app marche quand même
// le temps de la visite.

const KEY = 'carrure.v1';

function defaults() {
  return {
    v: 1,
    lang: null,            // null = langue du téléphone
    units: 'kg',
    appearance: 'auto',    // auto | light | dark
    theme: 'gold',
    onboarded: false,
    profile: null,         // réponses de départ (objectif, niveau, lieu, matériel, jours, durée, accent)
    program: null,         // séances générées, modifiables
    next: 0,               // index de la prochaine séance dans la rotation
    history: [],           // séances terminées
    active: null,          // séance en cours
    body: { sex: null, age: null, height: null, weight: null },
    weights: [],           // [{ d: 'AAAA-MM-JJ', kg }]
    checkins: {},          // { 'AAAA-MM-JJ': { sleep, energy, soreness } }
    food: {},              // { 'AAAA-MM-JJ': { plan, eaten: [mealId], extra: [{ label, kcal, protein }] } }
    foodPrefs: { veg: false },
    live: { on: false, pace: 'normal', ready: 5, sound: true },   // la série en plein écran : ouverte d'office, rythme, temps pour se placer, son
    pass: { owned: false }
  };
}

function read() {
  try {
    const raw = localStorage.getItem(KEY);
    if (!raw) return defaults();
    const data = JSON.parse(raw);
    return { ...defaults(), ...data, body: { ...defaults().body, ...(data.body || {}) }, pass: { owned: !!data.pass?.owned } };
  } catch {
    return defaults();
  }
}

export const state = read();
const listeners = new Set();
let timer = null;

function write() {
  timer = null;
  try { localStorage.setItem(KEY, JSON.stringify(state)); } catch { /* stockage plein ou refusé : on continue en mémoire */ }
}

// Enregistre sans redessiner (saisie dans un champ, chrono).
export function persist() {
  if (!timer) timer = setTimeout(write, 150);
}

export function flush() {
  if (timer) { clearTimeout(timer); write(); }
}

// Modifie l'état, enregistre, puis prévient l'interface.
export function update(fn) {
  fn(state);
  persist();
  for (const l of listeners) l(state);
}

export function subscribe(fn) {
  listeners.add(fn);
  return () => listeners.delete(fn);
}

// Sauvegarde : tout ce que la personne a créé, dans un fichier lisible.
export function exportData() {
  return JSON.stringify({ app: 'carrure', exported: new Date().toISOString(), data: { ...state, active: null, pass: undefined } }, null, 1);
}

// Un fichier modifié à la main ne doit pas casser l'app : on ne garde que ce qui a la forme attendue.
function clean(data) {
  const base = defaults();
  const obj = v => v && typeof v === 'object' && !Array.isArray(v);
  const number = v => typeof v === 'number' && Number.isFinite(v);
  const out = {};
  for (const k of ['lang', 'units', 'appearance', 'theme']) if (typeof data[k] === 'string') out[k] = data[k];
  out.onboarded = !!data.onboarded;
  if (obj(data.profile)) out.profile = data.profile;
  if (obj(data.program) && Array.isArray(data.program.sessions) && data.program.sessions.every(s => obj(s) && Array.isArray(s.items))) out.program = data.program;
  out.onboarded = out.onboarded && !!out.profile && !!out.program;
  out.history = data.history
    .filter(w => obj(w) && Array.isArray(w.items) && !Number.isNaN(Date.parse(w.end || w.start)))
    .map(w => ({ ...w, items: w.items.filter(it => obj(it) && typeof it.exId === 'string' && Array.isArray(it.sets))
      .map(it => ({ ...it, sets: it.sets.filter(x => obj(x) && number(x.r) && (x.w === null || x.w === undefined || number(x.w))) })) }));
  if (number(data.next) && out.program) out.next = Math.max(0, Math.min(out.program.sessions.length - 1, Math.floor(data.next)));
  out.body = { ...base.body, ...(obj(data.body) ? data.body : {}) };
  if (Array.isArray(data.weights)) out.weights = data.weights.filter(w => obj(w) && typeof w.d === 'string' && number(w.kg));
  if (obj(data.checkins)) {
    out.checkins = Object.fromEntries(Object.entries(data.checkins)
      .filter(([, c]) => obj(c) && number(c.sleep) && number(c.energy) && number(c.soreness)));
  }
  if (obj(data.food)) out.food = Object.fromEntries(Object.entries(data.food).filter(([, f]) => obj(f)));
  if (obj(data.foodPrefs)) out.foodPrefs = { veg: !!data.foodPrefs.veg };
  if (obj(data.live)) out.live = { ...base.live, ...data.live };   // les valeurs inconnues sont ignorées à la lecture (ui/live.js)
  return out;
}

// Restauration. Renvoie false si le texte n'est pas une sauvegarde Carrure.
export function importData(text) {
  let parsed;
  try { parsed = JSON.parse(text); } catch { return false; }
  const data = parsed?.app === 'carrure' ? parsed.data : null;
  if (!data || typeof data !== 'object' || !Array.isArray(data.history)) return false;
  const owned = state.pass.owned;   // l'achat vient de l'App Store, jamais d'un fichier
  const fresh = { ...defaults(), ...clean(data), active: null, pass: { owned } };
  for (const k of Object.keys(state)) delete state[k];
  Object.assign(state, fresh);
  persist();
  for (const l of listeners) l(state);
  return true;
}

export function resetAll() {
  const owned = state.pass.owned;
  for (const k of Object.keys(state)) delete state[k];
  Object.assign(state, defaults(), { pass: { owned } });
  persist();
  for (const l of listeners) l(state);
}

export const today = (d = new Date()) => {
  const x = new Date(d);
  return `${x.getFullYear()}-${String(x.getMonth() + 1).padStart(2, '0')}-${String(x.getDate()).padStart(2, '0')}`;
};

if (typeof addEventListener === 'function') {
  addEventListener('pagehide', flush);
  addEventListener('visibilitychange', () => { if (document.visibilityState === 'hidden') flush(); });
}
