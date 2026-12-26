// Le coach : trois conseils au plus, tirés de l'historique, chacun avec un texte qui existe dans les deux langues.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { EXERCISES } from '../public/js/data/exercises.js';
import { MUSCLE_IDS } from '../public/js/data/schema.js';
import { FR } from '../public/js/lang/fr.js';
import { EN } from '../public/js/lang/en.js';
import { advise } from '../public/js/core/coach.js';
import { dayScore, LIGHT_BELOW } from '../public/js/core/recovery.js';
import { normalizeProfile, generateProgram } from '../public/js/core/program.js';

const EX = new Map(EXERCISES.map(e => [e.id, e]));
const HOUR = 3600000;
// Un mercredi à 19 h, heure locale.
const NOW = new Date(2026, 5, 17, 19, 0, 0).getTime();
const ago = (days, hours = 0) => { const d = new Date(NOW - hours * HOUR); d.setDate(d.getDate() - days); return d; };

// Une séance terminée, telle que l'app l'enregistre. items : [identifiant, [[charge, répétitions], …]].
let serial = 0;
function workout(when, items) {
  const end = new Date(when);
  return {
    id: `w${++serial}`, sessionId: null, name: { fr: 'Séance libre', en: 'Free workout' },
    start: new Date(end.getTime() - 50 * 60000).toISOString(), end: end.toISOString(), light: false,
    items: items.map(([exId, sets]) => ({ exId, sets: sets.map(([w, r]) => ({ w, r, done: true })) }))
  };
}
const same = (w, r, n = 3) => Array.from({ length: n }, () => [w, r]);
const item = (exId, sets, repMin, repMax, rest = 90) => ({ exId, slot: EX.get(exId).pattern, sets, repMin, repMax, rest });

// Un programme de trois séances par semaine ; la prochaine séance est la première.
const PROGRAM = {
  seed: 0,
  profile: normalizeProfile({ days: 3 }),
  sessions: [
    { id: 'full_a', kind: 'full_a', name: { fr: 'Corps entier A', en: 'Full body A' },
      items: [item('bench_press', 3, 8, 12), item('back_squat', 3, 6, 10), item('plank', 3, 20, 40, 45)] },
    { id: 'full_b', kind: 'full_b', name: { fr: 'Corps entier B', en: 'Full body B' },
      items: [item('deadlift', 3, 6, 10), item('pull_up', 3, 5, 11)] }
  ]
};
const ask = (history, more = {}) => advise({ history, program: PROGRAM, nextIndex: 0, checkin: null, byId: EX, now: NOW, ...more });

// Ce que l'écran d'accueil ajoute aux paramètres avant d'écrire le texte (ui/today.js) :
// exId -> {name}, weight -> {w}, muscles -> {list}.
function available(params = {}) {
  const keys = new Set(Object.keys(params));
  if ('exId' in params) keys.add('name');
  if ('weight' in params) keys.add('w');
  if ('muscles' in params) keys.add('list');
  return keys;
}
const placeholders = text => [...text.matchAll(/\{(\w+)\}/g)].map(m => m[1]);

// Ce que tout conseil doit respecter.
function check(tips) {
  assert.ok(Array.isArray(tips));
  assert.ok(tips.length <= 3, `${tips.length} conseils d'un coup`);
  assert.equal(new Set(tips.map(t => t.id)).size, tips.length, 'un même conseil deux fois');
  for (let i = 1; i < tips.length; i++) assert.ok(tips[i - 1].prio >= tips[i].prio, 'du plus utile au moins utile');
  for (const tip of tips) {
    assert.ok(typeof tip.id === 'string' && tip.id.length > 0);
    assert.ok(['go', 'care', 'info'].includes(tip.tone), `${tip.id} : ton « ${tip.tone} »`);
    for (const [lang, dict] of [['fr', FR], ['en', EN]]) {
      assert.ok(typeof dict[tip.key] === 'string' && dict[tip.key].length > 0, `${tip.id} : texte manquant (${lang}) pour « ${tip.key} »`);
      const have = available(tip.params);
      for (const name of placeholders(dict[tip.key])) {
        assert.ok(have.has(name), `${tip.id} (${lang}) : {${name}} n'est jamais renseigné`);
      }
    }
    if (tip.params?.exId) assert.ok(EX.has(tip.params.exId), `${tip.id} : exercice inconnu`);
    for (const m of tip.params?.muscles || []) assert.ok(MUSCLE_IDS.includes(m), `${tip.id} : muscle inconnu ${m}`);
  }
  return tips;
}
const byId = (tips, id) => tips.find(t => t.id === id);

test('coach : avant la première séance, un seul conseil de bienvenue', () => {
  for (const program of [PROGRAM, null, undefined]) {
    const tips = check(advise({ history: [], program, nextIndex: 0, checkin: null, byId: EX, now: NOW }));
    assert.deepEqual(tips.map(t => [t.id, t.key, t.tone]), [['welcome', 'coach.first', 'info']]);
  }
  // Même un jour de petite forme : rien d'autre tant qu'il n'y a pas d'historique.
  assert.equal(ask([], { checkin: { sleep: 4, energy: 1, soreness: 5 } }).length, 1);
});

test('coach : reprise après deux semaines, relance après six jours', () => {
  const lastAt = days => check(ask([workout(ago(days), [['plank', [[null, 30]]]])]));
  assert.equal(byId(lastAt(5), 'gap'), undefined, 'cinq jours : rien à signaler');
  assert.deepEqual(byId(lastAt(6), 'gap').params, { days: 6 });
  assert.equal(byId(lastAt(13), 'gap').tone, 'info');
  assert.equal(byId(lastAt(13), 'comeback'), undefined);
  const back = lastAt(14);
  assert.equal(byId(back, 'gap'), undefined, 'jamais les deux à la fois');
  assert.deepEqual(byId(back, 'comeback').params, { days: 14 });
  assert.equal(byId(back, 'comeback').tone, 'care');
  assert.equal(back[0].id, 'comeback', 'la reprise passe en premier');
  // Trois mois plus tôt, à l'heure près (un changement d'heure entre-temps ne compte pas pour un jour).
  const longAgo = check(ask([workout(new Date(NOW - 90 * 24 * HOUR), [['plank', [[null, 30]]]])]));
  assert.equal(byId(longAgo, 'comeback').params.days, 90);
  // C'est la dernière séance de l'historique qui compte.
  const two = check(ask([workout(ago(40), [['plank', [[null, 30]]]]), workout(ago(2), [['plank', [[null, 30]]]])]));
  assert.equal(byId(two, 'comeback'), undefined);
  assert.equal(byId(two, 'gap'), undefined);
});

test('coach : petite forme, uniquement sous le seuil', () => {
  const history = [workout(ago(2), [['plank', [[null, 30]]]])];
  assert.equal(byId(check(ask(history)), 'light'), undefined, 'pas de forme du jour saisie');
  assert.equal(byId(check(ask(history, { checkin: { sleep: 7, energy: 3, soreness: 2 } })), 'light'), undefined);
  const low = byId(check(ask(history, { checkin: { sleep: 4.5, energy: 2, soreness: 4 } })), 'light');
  assert.deepEqual(low.params, { score: dayScore({ sleep: 4.5, energy: 2, soreness: 4 }) });
  assert.equal(low.tone, 'care');
  // Toutes les positions des curseurs : le conseil apparaît si et seulement si la note est sous le seuil.
  let below = 0, atOrAbove = 0, exact = 0;
  for (let sleep = 3; sleep <= 10; sleep += 0.5) for (let energy = 1; energy <= 5; energy++) for (let soreness = 1; soreness <= 5; soreness++) {
    const checkin = { sleep, energy, soreness };
    const score = dayScore(checkin);
    const shown = !!byId(ask(history, { checkin }), 'light');
    assert.equal(shown, score < LIGHT_BELOW, `note ${score}`);
    if (shown) below++; else atOrAbove++;
    if (score === LIGHT_BELOW) exact++;
  }
  assert.ok(below > 0 && atOrAbove > 0);
  assert.ok(exact > 0, 'au moins une réponse tombe pile sur le seuil : elle donne une séance normale');
});

test('coach : muscles encore fatigués pour la prochaine séance', () => {
  // Neuf séries de développé couché il y a une heure : les pectoraux sont vidés, et la séance A commence par là.
  const history = [workout(ago(0, 1), [['bench_press', same(60, 8, 9)]])];
  const tired = byId(check(ask(history)), 'tired');
  assert.deepEqual(tired.params, { muscles: ['chest'] });
  assert.equal(tired.tone, 'care');
  // La séance B (soulevé de terre, tractions) ne vise pas les pectoraux.
  assert.equal(byId(check(ask(history, { nextIndex: 1 })), 'tired'), undefined);
  // Trois jours plus tard, tout est prêt.
  assert.equal(byId(check(ask(history, { now: NOW + 80 * HOUR })), 'tired'), undefined);
  // Jamais plus de trois muscles cités.
  const all = [workout(ago(0, 1), [['bench_press', same(60, 8, 9)], ['back_squat', same(80, 8, 9)], ['plank', same(null, 30, 9)]])];
  const many = byId(check(ask(all)), 'tired');
  assert.ok(many.params.muscles.length >= 2 && many.params.muscles.length <= 3);
});

test('coach : la charge monte quand toutes les séries étaient au maximum', () => {
  const bench = [workout(ago(3), [['bench_press', same(60, 12)]])];
  const up = byId(check(ask(bench)), 'up');
  assert.deepEqual(up.params, { exId: 'bench_press', weight: 62.5, more: 0 });
  assert.equal(up.tone, 'go');
  // Deux exercices de la séance montent : le premier est nommé, l'autre compté.
  const both = [workout(ago(3), [['bench_press', same(60, 12)], ['back_squat', same(100, 10)]])];
  assert.deepEqual(byId(check(ask(both)), 'up').params, { exId: 'bench_press', weight: 62.5, more: 1 });
  // Pas au maximum : pas de conseil. Exercice d'une autre séance : pas de conseil non plus.
  assert.equal(byId(check(ask([workout(ago(3), [['bench_press', same(60, 10)]])])), 'up'), undefined);
  assert.equal(byId(check(ask([workout(ago(3), [['deadlift', same(100, 10)]])])), 'up'), undefined);
  assert.equal(byId(check(ask([workout(ago(3), [['deadlift', same(100, 10)]])], { nextIndex: 1 })), 'up').params.exId, 'deadlift');
});

test('coach : un exercice qui ne progresse plus', () => {
  const flat = [15, 12, 9, 6, 3].map(d => workout(ago(d), [['bench_press', same(60, 9)]]));
  const tip = byId(check(ask(flat)), 'plateau');
  assert.deepEqual(tip.params, { exId: 'bench_press' });
  const rising = [15, 12, 9, 6, 3].map((d, i) => workout(ago(d), [['bench_press', same(50 + i * 2.5, 9)]]));
  assert.equal(byId(check(ask(rising)), 'plateau'), undefined);
});

test('coach : le compte de la semaine', () => {
  const at = days => workout(ago(days), [['plank', [[null, 30]]]]);
  // Mercredi : lundi et mardi sont dans la semaine en cours, dimanche non.
  assert.deepEqual(byId(check(ask([at(1)])), 'week').params, { n: 1, goal: 3 });
  assert.deepEqual(byId(check(ask([at(2), at(1)])), 'week').params, { n: 2, goal: 3 });
  const done = check(ask([at(2), at(1), at(0)]));
  assert.deepEqual(byId(done, 'week_done').params, { n: 3 });
  assert.equal(byId(done, 'week_done').tone, 'go');
  assert.equal(byId(done, 'week'), undefined);
  const none = check(ask([at(3)]));
  assert.equal(byId(none, 'week'), undefined, 'aucune séance cette semaine : pas de compte à afficher');
  assert.equal(byId(none, 'week_done'), undefined);
  // Sans programme, pas d'objectif de la semaine.
  assert.deepEqual(advise({ history: [at(1)], program: null, nextIndex: 0, checkin: null, byId: EX, now: NOW }), []);
});

test('coach : un exercice du programme délaissé depuis trois semaines', () => {
  const filler = [10, 8, 6, 4, 2].map(d => workout(ago(d), [['bench_press', same(60, 9)]]));
  const history = [workout(ago(25), [['deadlift', same(100, 8)]]), ...filler];
  assert.deepEqual(byId(check(ask(history)), 'stale').params, { exId: 'deadlift' });
  // Moins de six séances au total : trop tôt pour le dire.
  assert.equal(byId(check(ask(history.slice(0, 5))), 'stale'), undefined);
  // Fait il y a moins de trois semaines : rien.
  const recent = [workout(ago(20), [['deadlift', same(100, 8)]]), ...filler];
  assert.equal(byId(check(ask(recent)), 'stale'), undefined);
  // Un exercice jamais fait n'est pas « délaissé ».
  assert.equal(byId(check(ask([...filler, workout(ago(1), [['bench_press', same(60, 9)]])])), 'stale'), undefined);
});

test('coach : jamais plus de trois conseils, les plus utiles d\'abord', () => {
  // Tout à la fois : petite forme, pectoraux fatigués, squat qui monte, développé qui stagne,
  // semaine entamée, soulevé de terre délaissé.
  const history = [
    workout(ago(30), [['deadlift', same(100, 8)]]),
    ...[16, 13, 10, 7].map(d => workout(ago(d), [['bench_press', same(60, 9)]])),
    workout(ago(4), [['back_squat', same(100, 10)]]),
    workout(ago(0, 1), [['bench_press', same(60, 9, 9)]])
  ];
  const checkin = { sleep: 4, energy: 1, soreness: 5 };
  const tips = check(ask(history, { checkin }));
  assert.deepEqual(tips.map(t => t.id), ['light', 'tired', 'up']);
  assert.equal(byId(tips, 'light').params.score, 0);
  // Deux jours plus tard, sans petite forme ni fatigue : les suivants remontent, toujours par trois.
  const rested = check(ask(history, { now: NOW + 48 * HOUR }));
  assert.deepEqual(rested.map(t => t.id), ['up', 'plateau', 'week']);
  // Le dernier candidat (exercice délaissé) sort à son tour dès que la place se libère.
  const before = check(ask(history.slice(0, 6)));
  assert.deepEqual(before.map(t => t.id), ['up', 'stale']);
  // L'ordre est celui de l'utilité, pas celui où le coach les trouve : la petite forme passe avant la relance.
  const late = check(ask([workout(ago(7), [['bench_press', same(60, 12)]])], { checkin }));
  assert.deepEqual(late.map(t => t.id), ['light', 'up', 'gap']);
});

test('coach : jamais d\'erreur, quel que soit l\'état de l\'app', () => {
  const history = [workout(ago(3), [['bench_press', same(60, 12)], ['exercice_supprime', same(10, 10)]])];
  // Programme absent, index hors limites, séance vide, exercice inconnu dans le programme.
  check(advise({ history, program: null, nextIndex: 0, checkin: null, byId: EX, now: NOW }));
  check(advise({ history, program: PROGRAM, nextIndex: 7, checkin: null, byId: EX, now: NOW }));
  check(advise({ history, program: { profile: {}, sessions: [] }, nextIndex: 0, checkin: undefined, byId: EX, now: NOW }));
  const odd = { ...PROGRAM, sessions: [{ id: 'x', items: [] }, { id: 'y', items: [item('bench_press', 3, 8, 12), { exId: 'inconnu', sets: 3, repMin: 8, repMax: 12, rest: 60 }] }] };
  check(advise({ history, program: odd, nextIndex: 0, checkin: null, byId: EX, now: NOW }));
  assert.equal(byId(check(advise({ history, program: odd, nextIndex: 1, checkin: null, byId: EX, now: NOW })), 'up').params.exId, 'bench_press');
  // Sans date donnée : l'heure qu'il est.
  check(advise({ history: [workout(new Date(Date.now() - HOUR), [['bench_press', same(60, 12)]])], program: PROGRAM, nextIndex: 0, checkin: null, byId: EX }));
});

test('coach : sur de vrais programmes et un historique fourni, toujours trois conseils valables au plus', () => {
  for (const goal of ['muscle', 'strength', 'fatloss', 'fitness']) for (const days of [2, 4, 6]) {
    const program = generateProgram({ goal, level: 2, days, duration: 60 }, EXERCISES);
    // Six semaines d'entraînement : chaque séance du programme, tour à tour, tous les deux jours.
    const history = [];
    for (let k = 20; k >= 0; k--) {
      const session = program.sessions[(20 - k) % program.sessions.length];
      history.push(workout(ago(k * 2), session.items.map(it => [it.exId, same(EX.get(it.exId).unit === 'weight' ? 40 : null, it.repMax, it.sets)])));
    }
    for (let next = 0; next < program.sessions.length; next++) {
      for (const checkin of [null, { sleep: 5, energy: 2, soreness: 4 }]) {
        const tips = check(advise({ history, program, nextIndex: next, checkin, byId: EX, now: NOW }));
        assert.ok(tips.length >= 1, `${goal}, ${days} j, séance ${next + 1}`);
      }
    }
  }
});

test('coach : chaque texte de conseil existe dans les deux langues et ne vend rien', () => {
  // Toutes les clés que le coach peut renvoyer, lues dans son code.
  const source = readFileSync(new URL('../public/js/core/coach.js', import.meta.url), 'utf8');
  const keys = [...source.matchAll(/key:\s*'([^']+)'/g)].map(m => m[1]);
  assert.ok(keys.length >= 10, `seulement ${keys.length} clés trouvées dans coach.js`);
  for (const key of keys) {
    assert.ok(key in FR, `texte français manquant : ${key}`);
    assert.ok(key in EN, `texte anglais manquant : ${key}`);
    assert.deepEqual(placeholders(FR[key]).sort(), placeholders(EN[key]).sort(), `${key} : mêmes paramètres dans les deux langues`);
  }
  // Et dans l'autre sens : pas de texte de conseil que le coach ne sait plus produire
  // (le titre du bloc et la phrase « et N autres » sont écrits par l'écran).
  const screen = ['coach.title', 'coach.up_more.one', 'coach.up_more.other'];
  for (const key of Object.keys(FR).filter(k => k.startsWith('coach.'))) {
    assert.ok(keys.includes(key) || screen.includes(key), `${key} n'est renvoyé par aucun conseil`);
  }
  // « Aucun conseil ne pousse à acheter quoi que ce soit. »
  const selling = /pass\b|€|\$|prix|price|achat|achète|buy|purchase|abonnement|subscri|premium|offre|upgrade/i;
  for (const key of Object.keys(FR).filter(k => k.startsWith('coach.'))) {
    assert.ok(!selling.test(FR[key]), `${key} (fr) parle d'argent : ${FR[key]}`);
    assert.ok(!selling.test(EN[key]), `${key} (en) parle d'argent : ${EN[key]}`);
  }
});
