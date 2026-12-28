// Ce que les captures (film, site, fiche App Store) mettent en scène autour de la vraie app :
// le pont natif tel que l'App Store répondra, et huit semaines d'entraînement fabriquées.
// Tout le reste est l'app telle quelle. Ces deux fonctions s'exécutent dans la page.

// L'app iPhone : le pont natif, avec la réponse que donnera l'App Store (Pass disponible, à son prix).
// C'est la seule chose mise en scène ; aucun achat n'est simulé.
export function fakeBridge(price) {
  window.CARRURE_APP = true;
  const replies = { entitlement: { owned: false }, product: { available: true, price } };
  window.Capacitor = {
    Plugins: { CarrureStore: { addListener() {} } },
    nativePromise: async (plugin, method) => (plugin === 'CarrureStore' && replies[method]) || {}
  };
}

// Le prix de l'App Store du pays (3,99 $ aux États-Unis).
export const priceFor = locale => ((locale || 'fr-FR').startsWith('fr') ? '4,99 €' : locale === 'en-US' ? '$3.99' : '€4.99');

// Huit semaines d'entraînement, quatre séances par semaine, jusqu'à hier : des charges qui montent un peu chaque semaine.
export const seedHistory = async () => {
  const store = await import('/js/store.js');
  const { EXERCISES } = await import('/js/data/exercises.js');
  const EX = new Map(EXERCISES.map(e => [e.id, e]));
  const KNOWN = { bench_press: 60, barbell_row: 50, overhead_press: 37.5, back_squat: 80, deadlift: 100, romanian_deadlift: 70, barbell_curl: 25, hip_thrust: 80, leg_press: 120 };
  const start = ex => {
    if (ex.unit !== 'weight') return null;
    if (KNOWN[ex.id]) return KNOWN[ex.id];
    const has = k => ex.equipment.includes(k);
    if (has('barbell')) return ex.kind === 'compound' ? 50 : 25;
    if (has('dumbbell')) return ex.kind === 'compound' ? 18 : 8;
    if (has('kettlebell')) return 16;
    return ex.kind === 'compound' ? 45 : 25;
  };
  const step = ex => (ex.equipment.includes('barbell') ? 2.5 : ex.equipment.includes('dumbbell') ? 1 : 2.5);
  const sessions = store.state.program.sessions;
  const now = new Date();
  const monday = new Date(now.getFullYear(), now.getMonth(), now.getDate() - ((now.getDay() + 6) % 7));
  const history = [];
  let n = 0;
  for (let week = 7; week >= 0; week--) {
    for (const day of [0, 1, 3, 4]) {
      const date = new Date(monday.getFullYear(), monday.getMonth(), monday.getDate() - week * 7 + day, 18, 30);
      if (date > now) continue;
      const session = sessions[n % sessions.length];
      const age = 7 - week;                        // 0 = première semaine
      history.push({
        id: 'film' + n, sessionId: session.id, name: session.name,
        start: date.toISOString(), end: new Date(date.getTime() + (52 + (n * 7) % 12) * 60000).toISOString(), light: false,
        items: session.items.map(it => {
          const ex = EX.get(it.exId);
          const base = start(ex);
          const w = base === null ? null : Math.round(base * (1 + 0.026 * age) / step(ex)) * step(ex);
          const span = it.repMax - it.repMin;
          return { exId: it.exId, sets: Array.from({ length: it.sets }, (_, i) => ({
            w, r: Math.max(it.repMin, Math.min(it.repMax, it.repMin + Math.round(span * ((age % 3) / 2)) - i)), done: true })) };
        })
      });
      n++;
    }
  }
  store.update(s => { s.history = history; s.next = n % sessions.length; s.active = null; });
  store.flush();
  return { sessions: history.length, next: n % sessions.length };
};
