// Le contrat de l'app. Carrure existe parce que les apps du même genre font tout payer et affichent un écran
// d'offre qu'on ne peut pas fermer. Ces tests verrouillent l'inverse : ce qui est promis gratuit le reste,
// et l'écran du Pass ne s'ouvre que si la personne le demande. Si l'un d'eux échoue, ce n'est pas le test
// qu'il faut changer.
import test from 'node:test';
import assert from 'node:assert/strict';
import {
  PASS, FEATURES, FREE_FOREVER, PASS_FEATURES, allowed, PAYWALL, PASS_TRIGGERS, mayOpenPass, pricingTable, moveAnimated
} from '../public/js/core/offer.js';
import { FR } from '../public/js/lang/fr.js';
import { EN } from '../public/js/lang/en.js';
import { sourceFiles, readSource, stripComments, skeleton, depthAt, topLevelStart, callsOf, literal } from './source.js';

// La promesse publique, recopiée ici mot pour mot. On peut y ajouter une ligne (ici et dans offer.js) ;
// en retirer une fait échouer ce test, et c'est voulu.
const PROMISED_FREE = [
  'program', 'edit_program', 'workout', 'free_workout', 'timer', 'suggestions', 'library', 'moves', 'history',
  'progress', 'recovery', 'checkin', 'coach', 'nutrition', 'export_data', 'languages', 'units'
];
// Les seuls extras payants.
const PASS_ONLY = ['all_moves', 'themes', 'balance', 'forecast', 'focus'];
// Les seuls gestes qui ouvrent l'écran du Pass.
const USER_ACTIONS = ['settings', 'pricing', 'locked_feature'];

// Tous les états possibles d'une app sans achat : neuve, données abîmées, Pass explicitement absent.
const NO_PASS = [{ pass: { owned: false } }, { pass: {} }, { pass: null }, {}, null, undefined];
const WITH_PASS = { pass: { owned: true } };

test('offre : la liste des fonctions gratuites pour toujours n\'a pas raccourci', () => {
  for (const feature of PROMISED_FREE) {
    assert.ok(FREE_FOREVER.includes(feature), `« ${feature} » a été retiré de FREE_FOREVER : une fonction promise gratuite ne se retire pas`);
  }
  assert.deepEqual([...FREE_FOREVER], PROMISED_FREE, 'FREE_FOREVER a changé : si la liste s\'allonge, recopie la nouvelle ligne dans ce test');
  assert.equal(new Set(FREE_FOREVER).size, FREE_FOREVER.length);
  // La liste ne se modifie pas en cours de route.
  assert.ok(Object.isFrozen(FREE_FOREVER));
  assert.throws(() => FREE_FOREVER.pop(), TypeError);
  assert.throws(() => { FREE_FOREVER[0] = 'themes'; }, TypeError);
  assert.equal(FREE_FOREVER.length, PROMISED_FREE.length);
});

test('offre : tout ce qui est promis gratuit s\'utilise sans le Pass', () => {
  for (const feature of PROMISED_FREE) {
    assert.equal(FEATURES[feature], 'free', `« ${feature} » n'est plus du côté gratuit`);
    assert.equal(allowed(feature, { pass: { owned: false } }), true, `« ${feature} » est refusé sans le Pass`);
    for (const state of NO_PASS) assert.equal(allowed(feature, state), true, `« ${feature} » refusé avec l'état ${JSON.stringify(state)}`);
    assert.equal(allowed(feature, WITH_PASS), true, `« ${feature} » refusé avec le Pass`);
  }
});

test('offre : seules les fonctions du Pass sont refusées sans le Pass, et le Pass les ouvre toutes', () => {
  assert.deepEqual(PASS_FEATURES, PASS_ONLY, 'la liste des extras payants a changé');
  for (const [feature, side] of Object.entries(FEATURES)) {
    assert.ok(side === 'free' || side === 'pass', `« ${feature} » : côté inconnu « ${side} »`);
    const paid = PASS_ONLY.includes(feature);
    assert.equal(side, paid ? 'pass' : 'free', `« ${feature} » a changé de côté`);
    for (const state of NO_PASS) {
      assert.equal(allowed(feature, state), !paid, `« ${feature} » sans le Pass (${JSON.stringify(state)})`);
    }
    assert.equal(allowed(feature, WITH_PASS), true, `« ${feature} » avec le Pass`);
  }
  // Chaque fonction est soit promise gratuite, soit dans le Pass : pas de troisième catégorie, pas de zone grise.
  assert.deepEqual(Object.keys(FEATURES).sort(), [...PROMISED_FREE, ...PASS_ONLY].sort());
  for (const feature of PASS_ONLY) assert.ok(!FREE_FOREVER.includes(feature));
  // Une fonction qui n'existe pas est une erreur de code, pas une fonction payante de plus.
  for (const state of [...NO_PASS, WITH_PASS]) {
    assert.throws(() => allowed('fonction_inconnue', state), /inconnue/);
    assert.throws(() => allowed(undefined, state));
    assert.throws(() => allowed('', state));
  }
});

test('offre : le geste des exercices du programme et de la séance s\'anime sans le Pass, les autres avec', () => {
  const program = { sessions: [{ items: [{ exId: 'bench_press' }, { exId: 'pull_up' }] }, { items: [{ exId: 'back_squat' }] }] };
  const active = { items: [{ exId: 'push_up' }] };
  for (const pass of [{ owned: false }, {}, null, undefined]) {
    for (const id of ['bench_press', 'pull_up', 'back_squat']) assert.equal(moveAnimated(id, { pass, program, active: null }), true, `${id}, dans le programme`);
    assert.equal(moveAnimated('push_up', { pass, program, active }), true, 'dans la séance en cours');
    assert.equal(moveAnimated('push_up', { pass, program, active: null }), false, 'hors programme, sans le Pass');
    assert.equal(moveAnimated('push_up', { pass, program: null, active: null }), false, 'sans programme');
  }
  assert.equal(moveAnimated('push_up', { ...WITH_PASS, program: null, active: null }), true);
  for (const state of [null, undefined, {}]) assert.equal(moveAnimated('push_up', state), false);
  // En pleine séance, la fiche d'un autre exercice ne propose rien : pas d'offre entre deux séries.
  assert.match(CODE.get('ui/library.js'), /const offer = state\.active \? null : \(\) => openPass\('locked_feature'\);/);
  // Et la séance ne demande jamais la permission d'animer : ses exercices sont toujours gratuits.
  assert.ok(!/moveAnimated|offer\s*:/.test(CODE.get('ui/workout.js')));
});

test('offre : la page « Gratuit / Payant » dit tout, dans les deux langues', () => {
  const table = pricingTable();
  assert.deepEqual(table.free, PROMISED_FREE);
  assert.deepEqual(table.pass, PASS_ONLY);
  assert.deepEqual([...table.free, ...table.pass].sort(), Object.keys(FEATURES).sort(), 'chaque fonction apparaît une fois et une seule');
  // Chaque ligne de la page a son titre et son explication.
  for (const feature of Object.keys(FEATURES)) {
    for (const [lang, dict] of [['fr', FR], ['en', EN]]) {
      assert.ok(dict[`feat.${feature}`]?.length >= 3, `texte ${lang} manquant : feat.${feature}`);
      assert.ok(dict[`feat.${feature}.d`]?.length >= 3, `texte ${lang} manquant : feat.${feature}.d`);
    }
  }
});

test('offre : un seul achat, payé une fois', () => {
  assert.equal(PASS.kind, 'one-time', 'le Pass n\'est ni un abonnement ni un essai');
  assert.ok(typeof PASS.productId === 'string' && PASS.productId.length > 0);
  assert.ok(PASS.fallbackPrice.fr && PASS.fallbackPrice.en, 'un prix affichable dans les deux langues');
  for (const key of Object.keys(PASS)) {
    assert.ok(!/trial|essai|period|renew|subscri|abonn|weekly|monthly|yearly|annual/i.test(key), `PASS.${key} ressemble à un abonnement`);
  }
  // Le prix n'est écrit qu'à un endroit (offer.js, puis l'App Store) : les textes utilisent {price}.
  for (const [lang, dict] of [['fr', FR], ['en', EN]]) {
    for (const [key, text] of Object.entries(dict)) {
      assert.ok(!/\d[,.]\d\d\s?(€|\$|£)|(€|\$|£)\s?\d/.test(text), `${key} (${lang}) contient un prix en dur : ${text}`);
    }
  }
});

test('offre : les règles de l\'écran du Pass', () => {
  assert.deepEqual(PAYWALL, { auto: false, closeDelayMs: 0, counterOffers: 0, screens: 1, remindAfterClose: false });
  assert.ok(Object.isFrozen(PAYWALL));
  assert.throws(() => { PAYWALL.auto = true; }, TypeError);
  assert.throws(() => { PAYWALL.closeDelayMs = 3000; }, TypeError);
  // Une par une, pour un message clair si l'une d'elles bouge.
  assert.equal(PAYWALL.auto, false, 'l\'écran ne s\'ouvre jamais tout seul');
  assert.equal(PAYWALL.closeDelayMs, 0, 'la croix est là tout de suite');
  assert.equal(PAYWALL.counterOffers, 0, 'fermer ne déclenche pas de contre-offre');
  assert.equal(PAYWALL.screens, 1, 'un seul écran');
  assert.equal(PAYWALL.remindAfterClose, false, 'pas de rappel après fermeture');
});

test('offre : seul un geste de la personne ouvre l\'écran du Pass', () => {
  assert.deepEqual([...PASS_TRIGGERS], USER_ACTIONS, 'la liste des déclencheurs a changé');
  assert.ok(Object.isFrozen(PASS_TRIGGERS));
  assert.throws(() => PASS_TRIGGERS.push('launch'), TypeError);
  for (const trigger of USER_ACTIONS) assert.equal(mayOpenPass(trigger), true, trigger);

  // Les moments où les apps du genre glissent leur offre : tous refusés.
  const refused = [
    'launch', 'timer', 'after_workout', 'onboarding', 'startup', 'boot', 'resume', 'workout_end', 'summary', 'rest',
    'record', 'streak', 'reminder', 'notification', 'auto', 'interval', 'close', 'back', 'tab', 'welcome', 'day_3', 'paywall',
    '', ' ', 'Settings', 'SETTINGS', ' settings', 'settings ', 'locked', 'locked_feature_auto', 'pricing2'
  ];
  for (const trigger of refused) assert.equal(mayOpenPass(trigger), false, `déclencheur « ${trigger} »`);
  // Ce qu'un appel distrait ou un gestionnaire d'événement passerait.
  const junk = [undefined, null, 0, 1, true, false, NaN, {}, [], ['settings'], { trigger: 'settings' }, new String('settings'),
    { toString: () => 'settings' }, () => 'settings', Symbol('settings')];
  for (const trigger of junk) assert.equal(mayOpenPass(trigger), false, `déclencheur ${String(typeof trigger)}`);
  assert.equal(mayOpenPass(), false, 'sans déclencheur');
});

// ---- Le code de l'app lui-même --------------------------------------------------------------------

const FILES = sourceFiles();
const CODE = new Map(FILES.map(f => [f, stripComments(readSource(f))]));
const SKELETON = new Map(FILES.map(f => [f, skeleton(readSource(f))]));

// Chaque appel openPass(…) ou app.openPass(…) du code, hors déclaration de la fonction.
function passCalls() {
  const out = [];
  for (const [file, code] of CODE) {
    for (const call of callsOf(code, 'openPass')) {
      if (/function\s+$/.test(call.before)) continue;
      out.push({ file, ...call });
    }
  }
  return out;
}

test('code : le lecteur de code des tests s\'y retrouve dans tous les fichiers', () => {
  assert.ok(FILES.length >= 30, `seulement ${FILES.length} fichiers trouvés dans public/js`);
  for (const file of ['main.js', 'app.js', 'core/offer.js', 'ui/pass.js', 'ui/onboarding.js', 'ui/settings.js']) {
    assert.ok(FILES.includes(file), `${file} introuvable`);
  }
  for (const [file, skel] of SKELETON) {
    assert.equal(skel.length, readSource(file).length, file);
    assert.equal(depthAt(skel, skel.length), 0, `${file} : accolades ou parenthèses mal comptées`);
  }
  // Un commentaire qui cite openPass(…) n'est pas un appel ; une chaîne qui contient « // » n'est pas un commentaire.
  const sample = stripComments('const a = \'http://x\'; // openPass(\'launch\')\n/* openPass() */ const b = `${a}//` + /[/"]\\//.source;');
  assert.ok(!sample.includes('openPass'));
  assert.ok(sample.includes('\'http://x\'') && sample.includes('`${a}//`') && sample.includes('/[/"]\\//.source'));
});

test('code : openPass n\'est appelé qu\'avec un déclencheur autorisé, écrit en toutes lettres', () => {
  const calls = passCalls();
  assert.ok(calls.length >= 3, `seulement ${calls.length} appel(s) trouvé(s) : le lecteur de code est peut-être cassé`);
  for (const call of calls) {
    const where = `${call.file}:${call.line}`;
    assert.equal(call.args.length, 1, `${where} : openPass(${call.args.join(', ')}) doit recevoir un déclencheur, et rien d'autre`);
    const trigger = literal(call.args[0]);
    assert.notEqual(trigger, null, `${where} : openPass(${call.args[0]}) — le déclencheur doit être une chaîne écrite en dur, pas une variable`);
    assert.ok(USER_ACTIONS.includes(trigger), `${where} : openPass('${trigger}') n'est pas un geste de la personne`);
    assert.ok(mayOpenPass(trigger), `${where} : « ${trigger} » serait refusé par mayOpenPass`);
  }
  // Chaque déclencheur autorisé sert vraiment à quelque chose.
  for (const trigger of USER_ACTIONS) {
    assert.ok(calls.some(c => literal(c.args[0]) === trigger), `aucun bouton n'ouvre le Pass avec « ${trigger} »`);
  }
});

test('code : ni le démarrage, ni l\'accueil, ni la séance n\'ouvrent l\'écran du Pass', () => {
  // Fichiers où l'offre n'a rien à faire : le lancement, les questions de départ, la séance et son bilan,
  // l'écran du jour, la logique partagée.
  const never = ['main.js', 'app.js', 'store.js', 'native.js', 'i18n.js', 'ui/onboarding.js', 'ui/intro.js', 'ui/workout.js', 'ui/today.js', 'ui/shell.js'];
  for (const file of never) {
    if (!CODE.has(file)) continue;
    const calls = callsOf(CODE.get(file), 'openPass').filter(c => !/function\s+$/.test(c.before));
    assert.deepEqual(calls.map(c => `${file}:${c.line}`), [], `${file} ouvre l'écran du Pass`);
  }
  assert.ok(CODE.has('main.js') && CODE.has('ui/onboarding.js'));
  for (const file of FILES.filter(f => f.startsWith('core/') || f.startsWith('data/') || f.startsWith('lang/'))) {
    assert.ok(!/(?<![\w$])openPass(?![\w$])/.test(CODE.get(file)), `${file} n'a pas à connaître l'écran du Pass`);
  }
  // L'accueil et les questions de départ ne connaissent même pas la fonction.
  for (const file of ['ui/onboarding.js', 'ui/intro.js']) {
    if (CODE.has(file)) assert.ok(!/(?<![\w$])openPass(?![\w$])/.test(CODE.get(file)), `${file} importe ou cite openPass`);
  }
});

test('code : openPass n\'est jamais lancé au chargement, par une minuterie ou passé comme rappel', () => {
  for (const call of passCalls()) {
    const skel = SKELETON.get(call.file);
    const where = `${call.file}:${call.line}`;
    // L'appel est à l'intérieur d'une fonction : il ne s'exécute pas quand le fichier est chargé.
    assert.ok(depthAt(skel, call.index) > 0, `${where} : appel au premier niveau du fichier, donc au lancement`);
    const statement = skel.slice(topLevelStart(skel, call.index), call.index);
    assert.ok(/=>|\bfunction\b/.test(statement), `${where} : appel hors de toute fonction`);
  }
  // Aucune minuterie, aucun événement du système ne mène à openPass.
  const timers = ['setTimeout', 'setInterval', 'requestAnimationFrame', 'requestIdleCallback', 'queueMicrotask', 'addEventListener', 'subscribe'];
  for (const [file, code] of CODE) {
    for (const timer of timers) {
      for (const call of callsOf(code, timer)) {
        assert.ok(!/(?<![\w$])openPass(?![\w$])/.test(call.args.join(',')), `${file}:${call.line} : ${timer}(…) ouvre l'écran du Pass`);
      }
    }
  }
  // Partout ailleurs, openPass n'apparaît que dans un import, dans sa déclaration, ou dans la table
  // des écrans de main.js. Le passer tel quel comme rappel (onclick: openPass) contournerait le déclencheur.
  for (const [file, code] of CODE) {
    for (const m of code.matchAll(/(?<![\w$])openPass(?![\w$])/g)) {
      const after = code.slice(m.index + 'openPass'.length);
      if (/^\s*(\?\.)?\(/.test(after)) {
        const declared = /function\s+$/.test(code.slice(Math.max(0, m.index - 20), m.index));
        if (declared) assert.equal(file, 'ui/pass.js', `${file} redéfinit openPass`);
        continue;
      }
      const statement = code.slice(topLevelStart(SKELETON.get(file), m.index), m.index);
      const inImport = /^\s*import\s*\{[^}]*$/.test(statement);
      const inRegistry = file === 'main.js' && /^\s*Object\.assign\(app,\s*\{[^}]*$/.test(statement);
      const line = code.slice(0, m.index).split('\n').length;
      assert.ok(inImport || inRegistry, `${file}:${line} : openPass est transmis sans déclencheur`);
    }
  }
});

test('code : l\'écran du Pass vérifie le déclencheur avant de s\'afficher', () => {
  const code = CODE.get('ui/pass.js');
  const start = code.search(/export\s+function\s+openPass\s*\(/);
  assert.ok(start >= 0, 'ui/pass.js n\'exporte plus openPass');
  const body = code.slice(start);
  const guard = body.indexOf('mayOpenPass(');
  const refuse = body.indexOf('return false');
  const show = body.indexOf('openSheet(');
  assert.ok(guard >= 0, 'openPass ne consulte plus mayOpenPass');
  assert.ok(show >= 0, 'openPass n\'affiche plus rien');
  assert.ok(guard < refuse && refuse < show, 'le refus doit venir avant l\'affichage');
  assert.match(body.slice(0, show), /PAYWALL\.auto/, 'openPass ne tient plus compte de PAYWALL.auto');
  // Une seule fonction affiche cet écran, et elle est déclarée une seule fois.
  let declarations = 0;
  for (const c of CODE.values()) declarations += [...c.matchAll(/function\s+openPass\s*\(/g)].length;
  assert.equal(declarations, 1);
});

test('code : l\'achat ne part que de l\'écran du Pass', () => {
  for (const [file, code] of CODE) {
    const buys = callsOf(code, 'buyPass').filter(c => !/function\s+$/.test(c.before));
    if (file !== 'ui/pass.js') assert.deepEqual(buys.map(c => `${file}:${c.line}`), [], `${file} lance un achat`);
    // L'appel à l'App Store lui-même ne vit que dans native.js.
    if (file !== 'native.js') assert.ok(!/['"]purchase['"]/.test(code), `${file} parle directement à l'App Store`);
  }
  assert.equal(callsOf(CODE.get('ui/pass.js'), 'buyPass').length, 1, 'un seul bouton d\'achat');
});
