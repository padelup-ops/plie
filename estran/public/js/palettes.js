// Une palette par chapitre, comme les tirages d'une même planche à des heures différentes.
const hex = (s) => [1, 3, 5].map((i) => parseInt(s.slice(i, i + 2), 16) / 255);
const P = (o) => Object.fromEntries(Object.entries(o).map(([k, v]) => [k, typeof v === 'string' && v[0] === '#' ? hex(v) : v]));

export const PALETTES = [
  P({ // L'heure bleue
    top: '#17365c', mid: '#5b8aa3', low: '#f3bd92', far: '#55738c', farsea: '#7fa3ad',
    surf: '#4a8b98', deep: '#123251', rockA: '#7a6468', rockB: '#352f42', sand: '#d3ac80', grass: '#4d6b52',
    ink: '#13202f', moon: '#fff4d6', foam: '#f6efe0', tint: '#e4e2ea', weather: 0, night: 0.35, cloud: '#c9c3cc',
  }),
  P({ // La nuit claire
    top: '#071630', mid: '#1b4a78', low: '#79a9b4', far: '#1f4767', farsea: '#3a6f8a',
    surf: '#2c7089', deep: '#061a33', rockA: '#4f5670', rockB: '#1b2036', sand: '#a29c9a', grass: '#2e4f52',
    ink: '#060f1f', moon: '#fff8e2', foam: '#e6eff0', tint: '#b9c6de', weather: 0, night: 1, cloud: '#7f97b0',
  }),
  P({ // Les grains
    top: '#19292c', mid: '#4d6a68', low: '#b9b796', far: '#45605f', farsea: '#6c8a81',
    surf: '#4b8076', deep: '#0f3031', rockA: '#66675c', rockB: '#272b2b', sand: '#ab9c7a', grass: '#4a6442',
    ink: '#0c1718', moon: '#f8f2cf', foam: '#ecefe0', tint: '#c3cdc2', weather: 1, night: 0.7, cloud: '#33474a',
  }),
  P({ // La neige
    top: '#1b2248', mid: '#5a6899', low: '#d6c6d2', far: '#5f6a97', farsea: '#8a93b8',
    surf: '#4a72a0', deep: '#121d46', rockA: '#6b6888', rockB: '#282642', sand: '#a9a3b8', grass: '#59638a',
    ink: '#101533', moon: '#fffbee', foam: '#f7f7fb', tint: '#ccd0e8', weather: 2, night: 0.8, cloud: '#aab0cf',
  }),
  P({ // Les vives-eaux
    top: '#24163f', mid: '#84406f', low: '#f79a76', far: '#6b3f6d', farsea: '#a9627a',
    surf: '#5a659b', deep: '#1a1740', rockA: '#7a4f66', rockB: '#2b1c39', sand: '#d59a86', grass: '#5b4a6d',
    ink: '#170d28', moon: '#fff1d2', foam: '#fdeee2', tint: '#e2cbd8', weather: 0, night: 0.6, cloud: '#c77f8c',
  }),
];

export const DAWN = P({ top: '#6f9fbd', mid: '#f0cfa6', low: '#fff0c4' });
