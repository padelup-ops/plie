// Vocabulaire commun à toute l'app : muscles, matériel, familles de mouvements.
// Les exercices (exercises.js), le programme, la récupération et la carte du corps s'appuient dessus.

// Les 15 groupes musculaires. `recovery` : heures pour récupérer d'une séance complète.
// `side` : face(s) de la carte du corps où le muscle se voit.
export const MUSCLES = {
  chest:      { fr: 'Pectoraux',     en: 'Chest',       recovery: 72, side: 'front' },
  shoulders:  { fr: 'Épaules',       en: 'Shoulders',   recovery: 60, side: 'both' },
  triceps:    { fr: 'Triceps',       en: 'Triceps',     recovery: 60, side: 'back' },
  biceps:     { fr: 'Biceps',        en: 'Biceps',      recovery: 60, side: 'front' },
  forearms:   { fr: 'Avant-bras',    en: 'Forearms',    recovery: 48, side: 'both' },
  lats:       { fr: 'Dorsaux',       en: 'Lats',        recovery: 72, side: 'back' },
  upper_back: { fr: 'Haut du dos',   en: 'Upper back',  recovery: 60, side: 'back' },
  lower_back: { fr: 'Lombaires',     en: 'Lower back',  recovery: 72, side: 'back' },
  abs:        { fr: 'Abdominaux',    en: 'Abs',         recovery: 48, side: 'front' },
  obliques:   { fr: 'Obliques',      en: 'Obliques',    recovery: 48, side: 'front' },
  glutes:     { fr: 'Fessiers',      en: 'Glutes',      recovery: 72, side: 'back' },
  quads:      { fr: 'Quadriceps',    en: 'Quads',       recovery: 72, side: 'front' },
  hamstrings: { fr: 'Ischios',       en: 'Hamstrings',  recovery: 72, side: 'back' },
  adductors:  { fr: 'Adducteurs',    en: 'Adductors',   recovery: 60, side: 'front' },
  calves:     { fr: 'Mollets',       en: 'Calves',      recovery: 48, side: 'back' }
};
export const MUSCLE_IDS = Object.keys(MUSCLES);

// Matériel. Un exercice liste ce qu'il exige ; une liste vide = poids du corps, rien à prévoir.
export const EQUIPMENT = {
  barbell:    { fr: 'Barre',              en: 'Barbell' },
  dumbbell:   { fr: 'Haltères',           en: 'Dumbbells' },
  bench:      { fr: 'Banc',               en: 'Bench' },
  machine:    { fr: 'Machines',           en: 'Machines' },
  cable:      { fr: 'Poulie',             en: 'Cable' },
  pullup_bar: { fr: 'Barre de traction',  en: 'Pull-up bar' },
  dip_bars:   { fr: 'Barres parallèles',  en: 'Dip bars' },
  kettlebell: { fr: 'Kettlebell',         en: 'Kettlebell' },
  band:       { fr: 'Élastique',          en: 'Resistance band' }
};
export const EQUIPMENT_IDS = Object.keys(EQUIPMENT);

// Ce qu'on trouve par défaut selon le lieu d'entraînement.
export const PLACES = {
  gym:    { fr: 'En salle',       en: 'Gym',            equipment: EQUIPMENT_IDS },
  home:   { fr: 'À la maison',    en: 'At home',        equipment: ['dumbbell', 'bench'] },
  street: { fr: 'Street workout', en: 'Street workout', equipment: ['pullup_bar', 'dip_bars'] }
};

// Familles de mouvements : une séance est une suite de cases « famille », remplies selon le matériel.
export const PATTERNS = {
  push_h:       { fr: 'Poussée horizontale', en: 'Horizontal push' },   // développés, pompes
  push_v:       { fr: 'Poussée verticale',   en: 'Vertical push' },     // développés épaules
  pull_h:       { fr: 'Tirage horizontal',   en: 'Horizontal pull' },   // rowings
  pull_v:       { fr: 'Tirage vertical',     en: 'Vertical pull' },     // tractions, tirages hauts
  squat:        { fr: 'Squat',               en: 'Squat' },             // dominante genoux, bilatéral
  hinge:        { fr: 'Charnière de hanche', en: 'Hip hinge' },         // soulevés de terre
  lunge:        { fr: 'Fente',               en: 'Lunge' },             // jambes en unilatéral
  glute:        { fr: 'Fessiers',            en: 'Glutes' },            // hip thrust, pont
  chest_iso:    { fr: 'Isolation pectoraux', en: 'Chest isolation' },   // écartés
  shoulder_iso: { fr: 'Isolation épaules',   en: 'Shoulder isolation' },// élévations latérales
  rear_delt:    { fr: 'Arrière d\'épaule',   en: 'Rear delts' },        // face pull, oiseau
  biceps:       { fr: 'Biceps',              en: 'Biceps' },
  triceps:      { fr: 'Triceps',             en: 'Triceps' },
  quad_iso:     { fr: 'Isolation quadriceps',en: 'Quad isolation' },
  ham_iso:      { fr: 'Isolation ischios',   en: 'Hamstring isolation' },
  calf:         { fr: 'Mollets',             en: 'Calves' },
  back_ext:     { fr: 'Lombaires',           en: 'Lower back' },
  core:         { fr: 'Gainage et abdos',    en: 'Core' },
  core_side:    { fr: 'Obliques',            en: 'Obliques' },
  cardio:       { fr: 'Cardio',              en: 'Cardio' },            // au poids du corps, en fin de séance
  accessory:    { fr: 'Complément',          en: 'Accessory' }          // jamais choisi d'office : shrugs, avant-bras, adducteurs…
};
export const PATTERN_IDS = Object.keys(PATTERNS);

// Comment une série se note : charge × répétitions, répétitions seules, ou secondes tenues.
export const UNITS = ['weight', 'bodyweight', 'time'];
