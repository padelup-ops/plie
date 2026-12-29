// Ce qui est gratuit, ce qui est payant, et quand l'app a le droit de parler d'argent.
//
// Tout part des avis laissés sur les apps de coaching du même genre : « 100 % payant et ce n'est pas clair »,
// « impossible à utiliser sans payer », « avant c'était gratuit », « un paywall en boucle impossible à fermer »,
// « des contre-offres sans fin ». Ce fichier écrit les réponses noir sur blanc, et tests/offer.test.js les verrouille :
// un changement qui ferait payer une fonction promise gratuite, ou qui afficherait l'offre sans qu'on la demande,
// fait échouer les tests.

// Le seul achat de l'app : un Pass, payé une fois. Ni abonnement, ni essai qui se transforme en prélèvement.
export const PASS = {
  productId: 'com.padelup.carrure.pass',
  kind: 'one-time',
  // Prix affiché tant que l'App Store n'a pas répondu (aperçu web, hors ligne). Dans l'app, c'est le prix de l'App Store qui s'affiche.
  fallbackPrice: { fr: '0,99 €', en: '€0.99' }
};

// Chaque fonction de l'app, du côté où elle se trouve.
export const FEATURES = {
  program:      'free',   // programme sur mesure, régénérable
  edit_program: 'free',   // modifier, remplacer, ajouter, retirer des exercices
  workout:      'free',   // séance guidée, séries, charges
  free_workout: 'free',   // séance libre
  timer:        'free',   // chrono de repos
  suggestions:  'free',   // charges conseillées d'une séance à l'autre
  library:      'free',   // tous les exercices, toutes les fiches
  moves:        'free',   // le geste animé des exercices du programme et de la séance
  history:      'free',   // historique complet, sans limite
  progress:     'free',   // courbes par exercice, records, poids du corps
  recovery:     'free',   // carte des muscles prêts ou fatigués
  checkin:      'free',   // forme du jour, séance allégée
  coach:        'free',   // conseils du coach
  nutrition:    'free',   // besoins du jour, repas, liste de courses
  export_data:  'free',   // sauvegarde et restauration de ses données
  languages:    'free',
  units:        'free',
  all_moves:    'pass',   // le geste animé des autres exercices du catalogue (dessin fixe sans le Pass)
  themes:       'pass',   // couleurs de l'app
  balance:      'pass',   // équilibre musculaire sur 8 semaines
  forecast:     'pass',   // projection des records
  focus:        'pass'    // programme accentué sur un muscle
};

// La promesse publique : ces fonctions sont gratuites aujourd'hui et le resteront.
// On peut allonger cette liste. On ne la raccourcit pas.
export const FREE_FOREVER = Object.freeze([
  'program', 'edit_program', 'workout', 'free_workout', 'timer', 'suggestions', 'library', 'moves', 'history',
  'progress', 'recovery', 'checkin', 'coach', 'nutrition', 'export_data', 'languages', 'units'
]);

export const PASS_FEATURES = Object.keys(FEATURES).filter(f => FEATURES[f] === 'pass');

export function allowed(feature, state) {
  const side = FEATURES[feature];
  if (!side) throw new Error(`Fonction inconnue : ${feature}`);
  return side === 'free' || !!state?.pass?.owned;
}

// Le geste d'un exercice est-il animé pour cette personne ? Toujours s'il est dans son programme ou dans la séance en
// cours : c'est ce qui sert à s'entraîner. Pour les autres, avec le Pass ; sans lui, le dessin est là, mais fixe.
export function moveAnimated(exId, state) {
  const mine = [...(state?.program?.sessions || []), state?.active];
  return mine.some(s => s?.items?.some(it => it.exId === exId)) || allowed('all_moves', state);
}

// Règles de l'écran du Pass. L'interface les lit ; les tests de bout en bout les vérifient sur l'écran réel.
export const PAYWALL = Object.freeze({
  auto: false,          // ne s'ouvre jamais tout seul
  closeDelayMs: 0,      // la croix est là tout de suite
  counterOffers: 0,     // fermer, c'est fermer : pas de « attends, -50 % »
  screens: 1,           // un seul écran, tout y est écrit
  remindAfterClose: false
});

// Les seuls gestes qui ouvrent l'écran du Pass : un appui de la personne sur quelque chose qui le dit.
export const PASS_TRIGGERS = Object.freeze(['settings', 'pricing', 'locked_feature']);

// Tout le reste est refusé, et en particulier les moments où les apps du genre aiment glisser leur offre.
export function mayOpenPass(trigger) {
  return PASS_TRIGGERS.includes(trigger);
}

// Ce qu'affiche la page « Gratuit / Payant » : la liste complète, sans astérisque.
export function pricingTable() {
  return {
    free: Object.keys(FEATURES).filter(f => FEATURES[f] === 'free'),
    pass: PASS_FEATURES
  };
}
