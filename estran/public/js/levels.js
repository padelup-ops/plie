// Les 30 nuits d'Estran.
//
// w : largeur du monde ; ground : relief [x, hauteur] ; water : niveau de départ, unique
// ou par zones [x0, x1, niveau] ; night : durée de la nuit en secondes.
// Chaque niveau est prouvé faisable, étoiles comprises, par tools/check.mjs.

export const CHAPTERS = [
  { id: 'bleue', name: { fr: 'L’heure bleue', en: 'The blue hour' }, note: { fr: 'La mer suit la lune.', en: 'The sea follows the moon.' } },
  { id: 'claire', name: { fr: 'La nuit claire', en: 'The clear night' }, note: { fr: 'Des ponts trop bas, un château de sable.', en: 'Low bridges and a sandcastle.' } },
  { id: 'grains', name: { fr: 'Les grains', en: 'The squalls' }, note: { fr: 'Un nuage passe et la mer t’oublie.', en: 'A cloud drifts by and the sea forgets you.' } },
  { id: 'neige', name: { fr: 'La neige', en: 'The snow' }, note: { fr: 'Des clapets, et deux bateaux pour une lune.', en: 'One-way gates, and two boats for one moon.' } },
  { id: 'vives', name: { fr: 'Les vives-eaux', en: 'The spring tides' }, note: { fr: 'Une baleine s’est échouée.', en: 'A whale has run aground.' } },
];

const L = (id, ch, fr, en, o) => ({ id, ch, name: { fr, en }, w: 16, ...o });

export const LEVELS = [
  // ───────────── 1. L'heure bleue ─────────────
  L('premiere', 0, 'Première marée', 'First tide', {
    hint: { fr: 'Fais glisser la lune. La mer monte vers elle, et le bateau suit.', en: 'Drag the moon. The sea rises towards it, and the boat follows.' },
    night: 60, moon: [3.4, 0.1], water: 3,
    ground: [[0, 6.2], [0.9, 5.4], [1.7, 3.2], [2.6, 1.2], [5, 0.8], [8, 1.3], [11, 0.9], [13.6, 1.2], [14.6, 3.1], [15.3, 4.8], [16, 5.4]],
    boats: [{ kind: 'sardine', x: 3.4 }], ports: [{ x: 12.6 }],
    stars: [[5.6, 3.4], [8, 3.6], [10.4, 3.4]],
  }),
  L('hautfond', 0, 'Le haut-fond', 'The shoal', {
    hint: { fr: 'Plus la lune est basse, plus elle tire. Descends-la au-dessus du haut-fond.', en: 'The lower the moon, the harder it pulls. Bring it down over the shoal.' },
    night: 60, moon: [3, 0], water: 3,
    ground: [[0, 6], [0.8, 5.1], [1.6, 2.8], [2.4, 1.1], [5.4, 0.9], [6.8, 1.6], [7.7, 3.35], [8.4, 3.4], [9.2, 1.7], [10.4, 0.9], [13.4, 1], [14.4, 3], [15.2, 4.6], [16, 5.6]],
    boats: [{ kind: 'sardine', x: 3.3 }], ports: [{ x: 12.6 }],
    stars: [[1.9, 4.2], [8.05, 4.9], [10.6, 3.4]],
  }),
  L('mare', 0, 'La mare', 'The rock pool', {
    hint: { fr: 'Le bateau est à sec dans sa mare. Apporte-lui la mer.', en: 'The boat is dry in its pool. Bring it the sea.' },
    night: 75, moon: [12, 0], water: [[0, 5.2, 2.72], [5.2, 16, 2.9]],
    ground: [[0, 6.4], [0.9, 5.6], [1.6, 3.4], [2.3, 2.5], [4.2, 2.45], [4.9, 3.3], [5.5, 3.45], [6.3, 1.9], [7.6, 0.8], [11, 0.7], [13.4, 1.1], [14.4, 2.9], [15.3, 4.9], [16, 5.7]],
    boats: [{ kind: 'sardine', x: 3.1 }], ports: [{ x: 12.4 }],
    stars: [[2, 4.9], [5.3, 4.7], [8.6, 2.3]],
  }),
  L('marches', 0, 'Les marches', 'The steps', {
    hint: { fr: 'Certaines étoiles demandent une vague bien placée.', en: 'Some stars need a well-placed wave.' },
    night: 75, moon: [3, 0], water: 2.7,
    ground: [[0, 5.8], [0.8, 4.9], [1.5, 2.4], [2.2, 0.8], [4.4, 0.7], [5.3, 1.9], [5.8, 3.05], [6.5, 3.1], [7, 2], [8.2, 1.5], [9.3, 1.8], [10, 3.7], [10.8, 3.8], [11.5, 2.2], [12.4, 1.3], [14, 1.4], [14.8, 3.2], [15.4, 4.9], [16, 5.8]],
    boats: [{ kind: 'sardine', x: 3.2 }], ports: [{ x: 13.2 }],
    stars: [[6.1, 4.6], [8.3, 2.1], [10.4, 5.4]],
  }),
  L('elan', 0, 'L’élan', 'The swing', {
    hint: { fr: 'Balance la lune d’un bord à l’autre : la mer prend de l’élan.', en: 'Swing the moon from side to side: the sea gathers speed.' },
    night: 80, moon: [8, 0], water: 2.6,
    ground: [[0, 7], [0.7, 6.4], [1.4, 4.6], [2.4, 1.6], [4, 0.7], [7.6, 0.6], [8.8, 1.3], [9.7, 3.8], [10.2, 4.95], [10.8, 5], [11.4, 3.2], [12.2, 1.9], [14, 1.8], [14.7, 3.6], [15.3, 5.2], [16, 6]],
    boats: [{ kind: 'sardine', x: 5.4 }], ports: [{ x: 13.2 }],
    stars: [[2.5, 4.9], [6.8, 1.9], [10.5, 6.3]],
  }),
  L('raz', 0, 'Le raz', 'The race', {
    night: 90, moon: [2.6, 0], water: 2.75,
    ground: [[0, 5.6], [0.7, 4.8], [1.4, 2.6], [2, 1.4], [3.4, 1.3], [4.1, 2.9], [4.6, 3.35], [5.1, 2.7], [5.7, 1.5], [6.8, 1.6], [7.4, 3], [7.9, 3.75], [8.5, 2.8], [9.1, 1.4], [10.2, 1.3], [10.8, 3.2], [11.3, 4.1], [11.9, 3], [12.6, 1.3], [14.1, 1.3], [14.9, 3.3], [15.5, 5], [16, 5.8]],
    boats: [{ kind: 'sardine', x: 2.7 }], ports: [{ x: 13.4 }],
    stars: [[4.6, 4.5], [9.6, 2.1], [11.3, 5.6]],
  }),

  // ───────────── 2. La nuit claire ─────────────
  L('pont', 1, 'Le vieux pont', 'The old bridge', {
    hint: { fr: 'Le mât est trop haut. Attire l’eau ailleurs : elle baissera sous le pont.', en: 'The mast is too tall. Pull the water elsewhere and it will drop under the bridge.' },
    night: 75, moon: [3, 0], water: 3,
    ground: [[0, 6.2], [0.8, 5.4], [1.7, 3], [2.5, 1.2], [5.6, 0.9], [8, 1], [10.6, 0.9], [13.4, 1.1], [14.4, 3.1], [15.2, 4.9], [16, 5.8]],
    boats: [{ kind: 'sardine', x: 3.4 }], ports: [{ x: 12.8 }],
    bridges: [{ x0: 7.2, x1: 8.8, y: 3.95 }],
    stars: [[5.4, 3.6], [8, 2.9], [11, 4.6]],
  }),
  L('chateau', 1, 'Le château de sable', 'The sandcastle', {
    hint: { fr: 'Ne laisse pas la mer toucher le château de sable.', en: 'Don’t let the sea reach the sandcastle.' },
    night: 75, moon: [3, 0], water: 2.8,
    ground: [[0, 5.8], [0.8, 4.9], [1.6, 2.6], [2.4, 1], [5.2, 0.8], [6.4, 1.8], [7.2, 3.5], [7.9, 3.5], [8.6, 1.6], [9.6, 0.9], [12.2, 1], [12.9, 1.8], [13.4, 3.3], [14.9, 3.5], [15.5, 4.6], [16, 5.4]],
    boats: [{ kind: 'sardine', x: 3.4 }], ports: [{ x: 12.1 }],
    castles: [{ x: 14.1 }],
    stars: [[5, 1.9], [7.5, 5.1], [10, 3.2]],
  }),
  L('arches', 1, 'Deux arches', 'Two arches', {
    night: 85, moon: [2.6, 0], water: 2.9,
    ground: [[0, 6], [0.7, 5], [1.4, 2.6], [2, 1.1], [4.6, 0.9], [6.8, 1.1], [7.6, 2.9], [8.1, 3.4], [8.7, 2.8], [9.5, 1.1], [11.8, 0.9], [14.2, 1.1], [15, 3.2], [15.5, 4.8], [16, 5.6]],
    boats: [{ kind: 'sardine', x: 2.8 }], ports: [{ x: 13.6 }],
    bridges: [{ x0: 4.6, x1: 5.8, y: 3.8 }, { x0: 10.6, x1: 11.9, y: 3.7 }],
    stars: [[5.2, 2.7], [8.1, 5], [11.2, 2.6]],
  }),
  L('gue', 1, 'Le gué', 'The ford', {
    hint: { fr: 'Assez d’eau pour passer, pas assez pour heurter le pont.', en: 'Enough water to float across, not so much that you hit the bridge.' },
    night: 90, moon: [2.8, 0], water: 2.75,
    ground: [[0, 6], [0.7, 5], [1.5, 2.6], [2.3, 1], [5, 0.8], [6.3, 1.4], [7.1, 2.55], [8.7, 2.6], [9.5, 1.5], [10.8, 0.8], [13.4, 1], [14.4, 3], [15.2, 4.8], [16, 5.8]],
    boats: [{ kind: 'sardine', x: 3.2 }], ports: [{ x: 12.8 }],
    bridges: [{ x0: 7.2, x1: 8.7, y: 4.35 }],
    stars: [[2.1, 4.6], [7.95, 3.2], [10.8, 4.6]],
  }),
  L('basse', 1, 'Basse mer', 'Low water', {
    night: 95, moon: [8, 0], water: 1.6,
    ground: [[0, 5.4], [0.8, 4.4], [1.5, 2.3], [2.2, 1.35], [3.8, 1.3], [4.6, 1.95], [5.5, 0.7], [7.6, 0.4], [9, 0.8], [9.8, 2.2], [10.6, 2.35], [11.3, 1.25], [13.2, 1.1], [13.9, 2.1], [14.9, 2.3], [15.4, 4.2], [16, 5.2]],
    boats: [{ kind: 'sardine', x: 2.9 }], ports: [{ x: 12.7 }],
    castles: [{ x: 14.4 }],
    stars: [[4.6, 3.2], [7, 1.2], [10.2, 3.7]],
  }),
  L('chaussee', 1, 'La chaussée', 'The causeway', {
    night: 100, moon: [2.6, 0], water: 2.8,
    ground: [[0, 6.2], [0.7, 5.2], [1.4, 2.6], [2, 1], [4.4, 0.9], [5.2, 2.2], [5.8, 3.2], [6.5, 3.2], [7.2, 1.7], [8.2, 1.2], [9.4, 1.4], [10.2, 2.9], [10.8, 3.3], [11.5, 2.4], [12.3, 1.2], [13.9, 1.3], [14.6, 2.9], [15.1, 4.25], [16, 4.5]],
    boats: [{ kind: 'sardine', x: 2.9 }], ports: [{ x: 13.2 }],
    bridges: [{ x0: 7.7, x1: 9, y: 3.7 }], castles: [{ x: 15.5 }],
    stars: [[6.1, 4.6], [8.35, 2.7], [10.8, 4.7]],
  }),

  // ───────────── 3. Les grains ─────────────
  L('nuage', 2, 'Le nuage', 'The cloud', {
    hint: { fr: 'Derrière un nuage, la lune ne tire plus.', en: 'Behind a cloud, the moon stops pulling.' },
    night: 80, moon: [2.8, 0], water: 2.8,
    ground: [[0, 6], [0.7, 5], [1.5, 2.6], [2.3, 1], [5.4, 0.8], [6.8, 1.6], [7.6, 3.1], [8.4, 3.15], [9.2, 1.7], [10.4, 0.9], [13.4, 1], [14.4, 3], [15.2, 4.8], [16, 5.8]],
    boats: [{ kind: 'sardine', x: 3.2 }], ports: [{ x: 12.7 }],
    clouds: [{ x: 8, s: 0.75, w: 4.4, h: 0.7 }],
    stars: [[5.4, 1.9], [8, 4.7], [11, 4.4]],
  }),
  L('cloche', 2, 'La cloche', 'The bell', {
    hint: { fr: 'Fais monter l’eau jusqu’au flotteur : la cloche ouvre la porte.', en: 'Raise the water up to the float: the bell opens the gate.' },
    night: 90, moon: [8, 0], water: 2.7,
    ground: [[0, 6], [0.8, 4.9], [1.5, 3.3], [2.2, 3.2], [3, 3.1], [3.7, 1.9], [4.8, 0.9], [8.6, 0.8], [10.4, 1], [13.6, 1.1], [14.6, 3.2], [15.3, 5], [16, 5.8]],
    boats: [{ kind: 'sardine', x: 6.4 }], ports: [{ x: 12.9 }],
    bells: [{ x: 2.2, y: 3.75, gate: 10 }],
    stars: [[4.4, 3.9], [8.6, 3.2], [11.4, 3.7]],
  }),
  L('couvert', 2, 'Ciel couvert', 'Overcast', {
    night: 90, moon: [2.6, 0], water: 2.75,
    ground: [[0, 6], [0.7, 4.9], [1.4, 2.6], [2.1, 1.1], [4, 0.9], [4.9, 2.2], [5.5, 3.4], [6.1, 2.6], [6.8, 1.3], [8.8, 1.1], [9.6, 2.8], [10.2, 3.95], [10.9, 2.8], [11.6, 1.2], [13.8, 1.1], [14.6, 3], [15.3, 4.8], [16, 5.6]],
    boats: [{ kind: 'sardine', x: 2.9 }], ports: [{ x: 13 }],
    clouds: [{ x: 5, s: 0.72, w: 4, h: 0.8, drift: 2.4, period: 13 }, { x: 11, s: 0.75, w: 4.2, h: 0.74, drift: 2.2, period: 17 }],
    stars: [[2.3, 4.2], [7.8, 1.9], [10.2, 5.4]],
  }),
  L('deuxcloches', 2, 'Deux cloches', 'Two bells', {
    night: 110, moon: [6, 0], water: 2.6,
    ground: [[0, 6], [0.6, 4.9], [1.2, 3.1], [2.3, 3], [2.9, 2], [3.7, 1], [6, 0.8], [7.4, 1], [9.6, 0.9], [10.6, 1.9], [11.3, 3.3], [12, 3.35], [12.6, 2], [13.3, 1.3], [14.4, 1.4], [15, 2.8], [15.4, 4.6], [16, 5.6]],
    boats: [{ kind: 'sardine', x: 5 }], ports: [{ x: 13.8 }],
    bells: [{ x: 1.8, y: 3.5, gate: 7.2 }, { x: 11.7, y: 3.9, gate: 10.2 }],
    stars: [[3, 4.1], [8.7, 3.4], [11, 5]],
  }),
  L('eclaircie', 2, 'L’éclaircie', 'The clearing', {
    night: 100, moon: [3, 0], water: 2.7,
    ground: [[0, 6.2], [0.7, 5.2], [1.4, 2.7], [2.1, 1.1], [5, 0.8], [6.4, 1.3], [7.4, 3], [8.6, 3.05], [9.5, 1.4], [11, 0.9], [12.4, 1.2], [13.1, 2.9], [14.4, 3.1], [15.2, 4.9], [16, 5.8]],
    boats: [{ kind: 'sardine', x: 3 }], ports: [{ x: 11 }],
    clouds: [{ x: 3.6, s: 0.8, w: 5.6, h: 0.62 }, { x: 12.2, s: 0.8, w: 6, h: 0.62 }],
    bells: [{ x: 13.8, y: 3.5, gate: 9.4 }],
    stars: [[5.2, 3.6], [8, 4.4], [12.6, 4]],
  }),
  L('grain', 2, 'Le grain', 'The squall', {
    hint: { fr: 'Le vent repousse les voiles. Profite des accalmies.', en: 'The wind pushes the sails back. Use the lulls.' },
    night: 100, moon: [2.8, 0], water: 2.8,
    ground: [[0, 6], [0.7, 5], [1.4, 2.7], [2.1, 1], [4.4, 0.9], [5.4, 2.1], [6, 3.1], [6.8, 3.1], [7.5, 1.7], [9, 1], [10.6, 1.4], [11.3, 2.9], [11.8, 3.3], [12.4, 2.4], [13, 1.3], [14.2, 1.3], [14.9, 3.1], [15.4, 4.9], [16, 5.7]],
    boats: [{ kind: 'sardine', x: 3 }], ports: [{ x: 13.6 }],
    wind: { f: -1.1, period: 9 },
    clouds: [{ x: 9, s: 0.78, w: 4, h: 0.64, drift: 2, period: 15 }],
    stars: [[6.4, 4.4], [9, 1.9], [11.8, 5]],
  }),

  // ───────────── 4. La neige ─────────────
  L('clapet', 3, 'Le clapet', 'The flap gate', {
    hint: { fr: 'Le clapet s’ouvre dans un seul sens, celui de la flèche.', en: 'The flap opens one way only, the way the arrow points.' },
    night: 100, moon: [3, 0], water: 2.8,
    ground: [[0, 6], [0.8, 4.9], [1.6, 2.6], [2.4, 1], [5.4, 0.8], [8, 0.9], [9.2, 1.1], [10, 3.1], [10.6, 3.6], [11.2, 2.6], [11.9, 1.1], [13.6, 1], [14.4, 3], [15.2, 4.8], [16, 5.8]],
    boats: [{ kind: 'sardine', x: 5.2 }], ports: [{ x: 13 }],
    valves: [{ x: 8, dir: 1 }],
    stars: [[2.9, 4.1], [9.1, 2.3], [10.6, 5]],
  }),
  L('ecluse', 3, 'L’écluse', 'The lock', {
    hint: { fr: 'Chaque vague qui passe le clapet reste de l’autre côté.', en: 'Every wave that gets past the flap stays on the other side.' },
    night: 120, moon: [4, 0], water: [[0, 6.4, 2.7], [6.4, 11, 2.6], [11, 16, 2.75]],
    ground: [[0, 6.6], [0.7, 5.6], [1.4, 3], [2.1, 0.9], [4.6, 0.7], [6, 1.6], [6.6, 1.9], [9.8, 1.9], [10.6, 3.5], [11, 5.1], [11.7, 5.2], [12.3, 3.2], [13, 1.8], [14.3, 1.8], [15, 3.3], [15.5, 5], [16, 6.2]],
    boats: [{ kind: 'sardine', x: 3.4 }], ports: [{ x: 13.6 }],
    valves: [{ x: 6.6, dir: 1 }],
    stars: [[4.6, 1.8], [8.4, 4.9], [11.4, 6.4]],
  }),
  L('paire', 3, 'La paire', 'The pair', {
    hint: { fr: 'Une lune pour deux bateaux. Chacun a sa bouée.', en: 'One moon for two boats. Each has its own buoy.' },
    night: 100, moon: [2.6, 0], water: 2.8,
    ground: [[0, 6], [0.7, 4.9], [1.4, 2.6], [2.1, 1], [4.8, 0.8], [5.8, 1.9], [6.5, 3.45], [7.3, 3.5], [8.1, 1.8], [9.2, 0.9], [13.4, 1], [14.4, 3], [15.2, 4.8], [16, 5.8]],
    boats: [{ kind: 'sardine', x: 2.7, port: 0 }, { kind: 'papier', x: 4.4, port: 1 }],
    ports: [{ x: 9.4 }, { x: 13.3 }],
    stars: [[2, 4.4], [6.9, 5], [11.4, 2]],
  }),
  L('papier', 3, 'Le bateau de papier', 'The paper boat', {
    night: 100, moon: [3, 0], water: 2.4,
    ground: [[0, 6], [0.7, 4.8], [1.3, 2.4], [1.9, 1.3], [3.7, 1.2], [4.4, 2.3], [5, 3], [5.6, 2.2], [6.3, 1.3], [7.4, 1.3], [8, 2.7], [8.6, 3.4], [9.2, 2.6], [9.9, 1.3], [11, 1.2], [11.6, 2.9], [12.1, 3.7], [12.7, 2.6], [13.3, 1.4], [14.3, 1.4], [15, 3.1], [15.5, 4.9], [16, 5.7]],
    boats: [{ kind: 'papier', x: 2.7 }], ports: [{ x: 13.8 }],
    bridges: [{ x0: 6.2, x1: 7.4, y: 3 }],
    wind: { f: 0.6, period: 7 },
    stars: [[5, 4.4], [8.6, 4.9], [12.1, 5]],
  }),
  L('croise', 3, 'Chassé-croisé', 'Passing by', {
    night: 110, moon: [8, 0], water: 2.8,
    ground: [[0, 6], [0.7, 4.8], [1.5, 2.6], [2.3, 1.1], [5.2, 0.9], [6.6, 1.5], [7.5, 3.4], [8.5, 3.4], [9.4, 1.5], [10.8, 0.9], [13.7, 1.1], [14.5, 2.6], [15.3, 4.8], [16, 5.8]],
    boats: [{ kind: 'sardine', x: 3, port: 0 }, { kind: 'papier', x: 13, port: 1 }],
    ports: [{ x: 12.2 }, { x: 3.4 }],
    stars: [[5.4, 1.9], [8, 4.9], [10.6, 4.5]],
  }),
  L('riviere', 3, 'La rivière', 'The river', {
    hint: { fr: 'La rivière remplit le premier bassin, sans se presser.', en: 'The river fills the first basin, in its own time.' },
    night: 120, moon: [12, 0], water: [[0, 8, 2.2], [8, 16, 2.5]],
    ground: [[0, 6.6], [0.8, 5.8], [1.5, 4], [2.1, 2.3], [2.8, 1.5], [6.4, 1.4], [7.4, 2], [8, 3.6], [8.6, 3.7], [9.3, 1.9], [10.2, 0.9], [13.6, 0.9], [14.5, 2.9], [15.2, 4.8], [16, 5.8]],
    boats: [{ kind: 'sardine', x: 4, port: 0 }, { kind: 'papier', x: 6, port: 1 }],
    ports: [{ x: 13.1 }, { x: 10.6 }],
    springs: [{ x: 1.4, q: 0.16 }],
    valves: [{ x: 9.2, dir: 1 }],
    stars: [[3, 3.6], [8.3, 5], [12, 3.7]],
  }),

  // ───────────── 5. Les vives-eaux ─────────────
  L('baleine', 4, 'La baleine', 'The whale', {
    hint: { fr: 'Remets-la à flot, puis mène-la au large, à droite.', en: 'Float her again, then lead her out to sea, to the right.' },
    night: 100, moon: [12, 0], water: 2.9,
    ground: [[0, 6.4], [0.8, 5.3], [1.6, 3.5], [2.6, 2.95], [5, 2.7], [6.2, 2.4], [7.2, 1.2], [8.6, 1], [9.6, 2.4], [10.2, 2.95], [11, 2.9], [11.8, 1.5], [13, 0.7], [16, 0.4]],
    boats: [{ kind: 'baleine', x: 3.7 }], ports: [{ x: 14.7, r: 1, open: true }],
    stars: [[2.4, 4.6], [7.9, 2.2], [10.6, 4.8]],
  }),
  L('chalutier', 4, 'Le chalutier', 'The trawler', {
    night: 100, moon: [3, 0], water: 3,
    ground: [[0, 6.2], [0.7, 5.2], [1.5, 2.7], [2.3, 1], [4.8, 0.8], [6, 2], [6.7, 3.3], [7.5, 3.35], [8.3, 2], [9.4, 1.1], [10.8, 1.2], [13.6, 1.2], [14.5, 3.1], [15.2, 4.9], [16, 5.9]],
    boats: [{ kind: 'chalut', x: 3.3 }], ports: [{ x: 13 }],
    bridges: [{ x0: 9.6, x1: 11, y: 4.25 }],
    stars: [[5, 3.6], [7.1, 5.1], [10.3, 3]],
  }),
  L('ventdebout', 4, 'Vent debout', 'Headwind', {
    night: 110, moon: [3, 0], water: 2.8,
    ground: [[0, 6], [0.7, 4.9], [1.4, 2.6], [2.1, 1.1], [4.2, 0.9], [5, 2.4], [5.6, 3.2], [6.2, 2.5], [7, 1.2], [8.8, 1.1], [9.6, 2.7], [10.3, 3.6], [11, 2.7], [11.8, 1.2], [13.8, 1.2], [14.6, 3.1], [15.3, 4.9], [16, 5.7]],
    boats: [{ kind: 'sardine', x: 3 }], ports: [{ x: 13.1 }],
    wind: { f: -1.7, period: 11 },
    valves: [{ x: 7.8, dir: 1 }],
    stars: [[5.6, 4.6], [9, 3.8], [10.3, 5.1]],
  }),
  L('baleineau', 4, 'La baleine et l’enfant', 'The whale and the child', {
    hint: { fr: 'Un enfant a bâti son château tout près de la baleine.', en: 'A child built a castle right next to the whale.' },
    night: 110, moon: [9, 0], water: 2.85,
    ground: [[0, 5], [0.6, 4], [1, 3.7], [2, 3.65], [2.6, 3], [3.2, 2.7], [5.6, 2.55], [6.8, 2.2], [7.8, 1.2], [9, 1.1], [9.9, 2.2], [10.6, 2.8], [11.4, 2.5], [12.4, 1], [16, 0.5]],
    boats: [{ kind: 'baleine', x: 4 }], ports: [{ x: 14.7, r: 1, open: true }],
    castles: [{ x: 1.5 }],
    stars: [[2.3, 4.5], [8.4, 2.3], [10.7, 4.7]],
  }),
  L('passe', 4, 'La passe', 'The narrows', {
    night: 130, moon: [6, 0], water: 2.7,
    ground: [[0, 6.2], [0.6, 5], [1.2, 3.2], [2.2, 3.1], [2.8, 2.1], [3.6, 1], [6, 0.8], [7.6, 1], [9, 0.9], [10.2, 1.7], [10.9, 3.2], [11.6, 3.25], [12.3, 1.9], [13, 1.2], [14.3, 1.3], [15, 3], [15.4, 4.8], [16, 5.6]],
    boats: [{ kind: 'sardine', x: 4.8 }], ports: [{ x: 13.6 }],
    bells: [{ x: 1.7, y: 3.65, gate: 6.8 }], valves: [{ x: 10.2, dir: 1 }],
    bridges: [{ x0: 7.7, x1: 9, y: 3.75 }],
    clouds: [{ x: 12, s: 0.8, w: 4, h: 0.6, drift: 1.5, period: 16 }],
    stars: [[3.2, 4.2], [8.35, 2.7], [11.3, 4.7]],
  }),
  L('syzygie', 4, 'Syzygie', 'Syzygy', {
    hint: { fr: 'Le bateau, la cloche, la baleine. Prends ton temps, la nuit est longue.', en: 'The boat, the bell, the whale. Take your time, the night is long.' },
    night: 150, moon: [8, 0], water: 2.8, w: 18,
    ground: [[0, 6.2], [0.6, 5], [1.2, 3.35], [2.2, 3.3], [2.9, 2.2], [3.8, 1.1], [5.2, 1], [6.4, 2], [7, 3.1], [7.8, 3.1], [8.5, 2.6], [10.8, 2.55], [11.8, 1.8], [12.8, 1], [15, 0.7], [18, 0.4]],
    boats: [{ kind: 'sardine', x: 4.6, port: 0 }, { kind: 'baleine', x: 9.7, port: 1 }],
    ports: [{ x: 13.9 }, { x: 16.7, r: 1, open: true }],
    bells: [{ x: 1.7, y: 3.85, gate: 11.9 }],
    clouds: [{ x: 13, s: 0.8, w: 4, h: 0.6, drift: 2, period: 19 }],
    stars: [[3, 4.4], [7.4, 4.7], [13, 4.4]],
  }),
];

export const levelById = (id) => LEVELS.find((l) => l.id === id);
