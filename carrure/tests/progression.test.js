// La progression : la charge proposée d'une séance à l'autre, les records, les semaines, les paliers.
// L'historique des tests a la forme de ce que l'app enregistre à la fin d'une séance (app.js, finishWorkout).
import test from 'node:test';
import assert from 'node:assert/strict';
import { EXERCISES } from '../public/js/data/exercises.js';
import {
  oneRepMax, stepFor, roundTo, performances, suggest, adjustAfterSet, volume, setCount, records, newRecords,
  exerciseSeries, weekStart, weeklyStats, weekStreak, plateau, muscleSets, forecast
} from '../public/js/core/progression.js';

const EX = new Map(EXERCISES.map(e => [e.id, e]));
const DAY = 86400000;

// Un mercredi à 19 h, heure locale : les semaines des tests ne dépendent pas du fuseau de la machine.
const NOW = new Date(2026, 5, 17, 19, 0, 0).getTime();
const ago = (days, hour = 19) => { const d = new Date(NOW); d.setDate(d.getDate() - days); d.setHours(hour, 0, 0, 0); return d; };

// Une séance terminée. items : [identifiant, [[charge, répétitions], …]] ; une série se note [kg, reps],
// [null, reps] au poids du corps, [null, secondes] à la durée.
let serial = 0;
function workout(when, items, extra = {}) {
  const end = new Date(when);
  return {
    id: `w${++serial}`, sessionId: null, name: { fr: 'Séance libre', en: 'Free workout' },
    start: new Date(end.getTime() - 50 * 60000).toISOString(), end: end.toISOString(), light: false,
    items: items.map(([exId, sets]) => ({ exId, sets: sets.map(([w, r]) => ({ w, r, done: true })) })),
    ...extra
  };
}
const same = (w, r, n = 3) => Array.from({ length: n }, () => [w, r]);

const BENCH = EX.get('bench_press');            // barre, pas de 2,5 kg
const SQUAT = EX.get('back_squat');             // barre, pas de 5 kg
const RAISE = EX.get('lateral_raise');          // haltères en isolation, pas de 1 kg
const DB_PRESS = EX.get('dumbbell_bench_press');// haltères en polyarticulaire, pas de 2 kg
const SWING = EX.get('kettlebell_swing');       // kettlebell, pas de 4 kg
const PUSH_UP = EX.get('push_up');              // poids du corps
const PLANK = EX.get('plank');                  // à la durée
const TARGET = { sets: 3, repMin: 8, repMax: 12, rest: 90 };

test('les exercices des tests sont bien ceux qu\'on croit', () => {
  assert.equal(new Date(NOW).getDay(), 3, 'NOW est un mercredi');
  for (const ex of [BENCH, SQUAT, RAISE, DB_PRESS, SWING]) assert.equal(ex.unit, 'weight');
  assert.equal(PUSH_UP.unit, 'bodyweight');
  assert.equal(PLANK.unit, 'time');
});

test('oneRepMax : formule d\'Epley, bornée', () => {
  assert.equal(oneRepMax(100, 1), 100, 'une répétition : la charge elle-même');
  assert.ok(Math.abs(oneRepMax(100, 10) - 133.333) < 0.01);
  assert.equal(oneRepMax(60, 5), 70);
  for (const [w, r] of [[0, 5], [-20, 5], [100, 0], [100, -1], [null, 8], [80, null], [undefined, undefined], [NaN, 5]]) {
    assert.equal(oneRepMax(w, r), 0, `oneRepMax(${w}, ${r})`);
  }
  // Plus de répétitions ou plus de charge : jamais moins. Au-delà de 15 répétitions, l'estimation plafonne.
  for (let r = 1; r < 15; r++) assert.ok(oneRepMax(100, r + 1) > oneRepMax(100, r), `${r + 1} répétitions`);
  assert.equal(oneRepMax(100, 30), oneRepMax(100, 15));
  assert.equal(oneRepMax(100, 15), 150);
  assert.ok(oneRepMax(102.5, 5) > oneRepMax(100, 5));
});

test('stepFor et roundTo : des charges qu\'on peut vraiment mettre sur la barre', () => {
  assert.equal(stepFor(SQUAT), 5);
  assert.equal(stepFor(EX.get('deadlift')), 5);
  assert.equal(stepFor(BENCH), 2.5);
  assert.equal(stepFor(DB_PRESS), 2);
  assert.equal(stepFor(RAISE), 1);
  assert.equal(stepFor(SWING), 4);
  assert.equal(stepFor(EX.get('leg_press')), 5);
  assert.equal(stepFor(PUSH_UP), 0);
  for (const ex of EXERCISES) {
    if (ex.unit === 'weight') assert.ok(stepFor(ex) > 0, `${ex.id} : une charge se règle par pas`);
  }
  assert.equal(roundTo(61, 2.5), 60);
  assert.equal(roundTo(62, 2.5), 62.5);
  assert.equal(roundTo(54, 5), 55);
  assert.equal(roundTo(1, 5), 5, 'jamais moins d\'un pas');
  assert.equal(roundTo(7.3, 0), 7.5, 'sans pas : au demi-kilo');
});

test('performances : les dernières fois, de la plus récente à la plus ancienne', () => {
  const history = [
    workout(ago(9), [['bench_press', same(50, 10)]]),
    workout(ago(6), [['back_squat', same(80, 8)]]),
    workout(ago(4), [['bench_press', [[55, 10], [55, 9]]], ['bench_press', [[55, 8]]]]),
    workout(ago(2), [['bench_press', same(57.5, 8)]])
  ];
  // Séries non validées ou sans répétitions : comme si elles n'existaient pas.
  history[3].items[0].sets.push({ w: 60, r: 5, done: false }, { w: 60, r: 0, done: true }, { w: 60, r: null, done: true });

  const all = performances(history, 'bench_press', 10);
  assert.deepEqual(all.map(p => p.date), [history[3].end, history[2].end, history[0].end]);
  assert.deepEqual(all[0].sets.map(s => [s.w, s.r]), same(57.5, 8));
  assert.equal(all[1].sets.length, 3, 'deux blocs du même exercice dans une séance : une seule performance');
  assert.equal(performances(history, 'bench_press').length, 3, 'trois par défaut');
  assert.equal(performances(history, 'bench_press', 1).length, 1);
  assert.deepEqual(performances(history, 'deadlift'), []);
  assert.deepEqual(performances([], 'bench_press'), []);
  // Une séance importée sans heure de fin : on prend l'heure de début.
  const noEnd = workout(ago(1), [['bench_press', same(60, 8)]], { end: undefined });
  assert.equal(performances([noEnd], 'bench_press')[0].date, noEnd.start);
});

test('suggest : première fois, à la personne de choisir', () => {
  assert.deepEqual(suggest(BENCH, TARGET, [], { now: NOW }), { weight: null, reps: 12, note: 'first' });
  const others = [workout(ago(3), [['back_squat', same(80, 8)]])];
  assert.deepEqual(suggest(BENCH, TARGET, others, { now: NOW }), { weight: null, reps: 12, note: 'first' });
  assert.equal(suggest(PUSH_UP, TARGET, [], { now: NOW }).note, 'first');
  assert.equal(suggest(PLANK, { sets: 3, repMin: 20, repMax: 40, rest: 45 }, [], { now: NOW }).reps, 40);
  // Exercice fait sans noter de charge : on ne peut rien proposer, on repart comme une première fois.
  const blank = [workout(ago(3), [['bench_press', same(null, 10)]])];
  assert.deepEqual(suggest(BENCH, TARGET, blank, { now: NOW }), { weight: null, reps: 12, note: 'first' });
  const zero = [workout(ago(3), [['bench_press', same(0, 10)]])];
  assert.equal(suggest(BENCH, TARGET, zero, { now: NOW }).note, 'first');
});

test('suggest : toutes les séries au maximum, la charge monte d\'un pas', () => {
  const up = (ex, w) => suggest(ex, TARGET, [workout(ago(3), [[ex.id, same(w, 12)]])], { now: NOW });
  assert.deepEqual(up(BENCH, 60), { weight: 62.5, reps: 8, note: 'up' });
  assert.deepEqual(up(SQUAT, 100), { weight: 105, reps: 8, note: 'up' });
  assert.deepEqual(up(RAISE, 6), { weight: 7, reps: 8, note: 'up' });
  assert.deepEqual(up(DB_PRESS, 20), { weight: 22, reps: 8, note: 'up' });
  assert.deepEqual(up(SWING, 16), { weight: 20, reps: 8, note: 'up' });
  // Au-dessus du maximum, c'est pareil.
  const over = [workout(ago(3), [['bench_press', [[60, 14], [60, 12], [60, 13]]]])];
  assert.equal(suggest(BENCH, TARGET, over, { now: NOW }).weight, 62.5);
  // Une charge saisie hors des pas habituels monte quand même.
  for (const w of [21, 23.4, 61, 99.5]) {
    const s = up(BENCH, w);
    assert.equal(s.note, 'up');
    assert.ok(s.weight > w && s.weight <= w + 5 && s.weight % 2.5 === 0, `${w} kg -> ${s.weight} kg`);
  }
  // Une seule série au maximum ne suffit pas (il en faut deux), sauf si la séance n'en prévoit qu'une.
  const single = [workout(ago(3), [['bench_press', [[60, 12]]]])];
  assert.equal(suggest(BENCH, TARGET, single, { now: NOW }).note, 'reps');
  assert.equal(suggest(BENCH, { ...TARGET, sets: 1 }, single, { now: NOW }).note, 'up');
  // Une série sous le maximum : pas encore.
  const almost = [workout(ago(3), [['bench_press', [[60, 12], [60, 12], [60, 11]]]])];
  assert.deepEqual(suggest(BENCH, TARGET, almost, { now: NOW }), { weight: 60, reps: 12, note: 'reps' });
  // Seule la dernière séance compte.
  const then = [workout(ago(6), [['bench_press', same(60, 12)]]), workout(ago(3), [['bench_press', same(62.5, 9)]])];
  assert.deepEqual(suggest(BENCH, TARGET, then, { now: NOW }), { weight: 62.5, reps: 10, note: 'reps' });
});

test('suggest : dans la fourchette, même charge et une répétition de plus', () => {
  const s = sets => suggest(BENCH, TARGET, [workout(ago(3), [['bench_press', sets]])], { now: NOW });
  assert.deepEqual(s(same(60, 9)), { weight: 60, reps: 10, note: 'reps' });
  assert.deepEqual(s([[60, 10], [60, 9], [60, 8]]), { weight: 60, reps: 10, note: 'reps' });
  assert.deepEqual(s([[60, 8], [60, 8], [60, 7]]), { weight: 60, reps: 9, note: 'reps' });
  // La charge de travail est celle qui revient le plus : les séries d'échauffement ne comptent pas.
  assert.equal(s([[40, 10], [60, 9], [60, 9], [60, 8]]).weight, 60);
  // À égalité, la plus lourde.
  assert.equal(s([[55, 9], [60, 9]]).weight, 60);
  // La cible reste toujours dans la fourchette.
  for (let r = 1; r <= 20; r++) {
    const out = s(same(60, r));
    assert.ok(out.reps >= TARGET.repMin && out.reps <= TARGET.repMax, `${r} répétitions -> cible ${out.reps}`);
  }
});

test('suggest : séance difficile, on garde la charge ; deux de suite, on allège', () => {
  const hard = same(60, 6);   // sous la fourchette 8–12
  const once = [workout(ago(3), [['bench_press', hard]])];
  assert.deepEqual(suggest(BENCH, TARGET, once, { now: NOW }), { weight: 60, reps: 8, note: 'hold' });
  // Juste sous le minimum (7,67 de moyenne) : ce n'est pas encore une séance ratée.
  const close = [workout(ago(3), [['bench_press', [[60, 8], [60, 8], [60, 7]]]])];
  assert.equal(suggest(BENCH, TARGET, close, { now: NOW }).note, 'reps');

  const twice = [workout(ago(6), [['bench_press', hard]]), workout(ago(3), [['bench_press', hard]])];
  assert.deepEqual(suggest(BENCH, TARGET, twice, { now: NOW }), { weight: 55, reps: 8, note: 'down' });
  const squat = [workout(ago(6), [['back_squat', same(100, 5)]]), workout(ago(3), [['back_squat', same(100, 5)]])];
  assert.deepEqual(suggest(SQUAT, TARGET, squat, { now: NOW }), { weight: 90, reps: 8, note: 'down' });

  // La fois d'avant était difficile mais plus légère (on venait de monter) : on laisse une chance.
  const justUp = [workout(ago(6), [['bench_press', same(57.5, 6)]]), workout(ago(3), [['bench_press', hard]])];
  assert.equal(suggest(BENCH, TARGET, justUp, { now: NOW }).note, 'hold');
  // La fois d'avant était réussie : on garde.
  const wasFine = [workout(ago(6), [['bench_press', same(60, 9)]]), workout(ago(3), [['bench_press', hard]])];
  assert.equal(suggest(BENCH, TARGET, wasFine, { now: NOW }).note, 'hold');
});

test('suggest : reprise après un arrêt, charge allégée', () => {
  const after = days => suggest(BENCH, TARGET, [workout(ago(days), [['bench_press', same(100, 12)]])], { now: NOW });
  assert.equal(after(13).note, 'up', '13 jours : pas encore une reprise');
  assert.deepEqual(after(14), { weight: 90, reps: 8, note: 'comeback' });
  assert.deepEqual(after(41), { weight: 90, reps: 8, note: 'comeback' });
  assert.deepEqual(after(42), { weight: 80, reps: 8, note: 'comeback' }, 'six semaines : 20 % de moins');
  assert.deepEqual(after(200), { weight: 80, reps: 8, note: 'comeback' });
  // La reprise passe avant la petite forme, et avant tout le reste.
  const old = [workout(ago(20), [['bench_press', same(100, 12)]])];
  assert.equal(suggest(BENCH, TARGET, old, { now: NOW, light: true }).note, 'comeback');
  // Sans date donnée, c'est l'heure qu'il est qui compte.
  const recent = [workout(new Date(Date.now() - 2 * DAY), [['bench_press', same(100, 9)]])];
  assert.equal(suggest(BENCH, TARGET, recent).note, 'reps');
  const longAgo = [workout(new Date(Date.now() - 30 * DAY), [['bench_press', same(100, 9)]])];
  assert.equal(suggest(BENCH, TARGET, longAgo).note, 'comeback');
});

test('suggest : jour de petite forme, 10 % de moins', () => {
  const light = (ex, sets) => suggest(ex, TARGET, [workout(ago(3), [[ex.id, sets]])], { now: NOW, light: true });
  assert.deepEqual(light(BENCH, same(100, 10)), { weight: 90, reps: 8, note: 'light' });
  assert.deepEqual(light(SQUAT, same(100, 10)), { weight: 90, reps: 8, note: 'light' });
  // Même quand la charge aurait dû monter.
  assert.deepEqual(light(BENCH, same(60, 12)), { weight: 55, reps: 8, note: 'light' });
  // Sans la petite forme : rien ne change.
  assert.equal(suggest(BENCH, TARGET, [workout(ago(3), [['bench_press', same(100, 10)]])], { now: NOW, light: false }).weight, 100);
});

test('suggest : alléger, c\'est toujours un cran de moins, même avec de petites charges', () => {
  // 10 % d'une petite charge est plus petit qu'un pas : on descend quand même d'un pas, sinon rien ne change
  // alors que l'app annonce une charge allégée.
  const cases = [[RAISE, 4, 3], [RAISE, 5, 4], [DB_PRESS, 8, 6], [DB_PRESS, 10, 8], [SWING, 16, 12], [BENCH, 12.5, 10], [SQUAT, 25, 20], [EX.get('leg_press'), 20, 15]];
  for (const [ex, w, expected] of cases) {
    const fine = [workout(ago(3), [[ex.id, same(w, 10)]])];
    assert.deepEqual(suggest(ex, TARGET, fine, { now: NOW, light: true }), { weight: expected, reps: 8, note: 'light' }, `${ex.id} ${w} kg, petite forme`);
    const old = [workout(ago(20), [[ex.id, same(w, 10)]])];
    assert.deepEqual(suggest(ex, TARGET, old, { now: NOW }), { weight: expected, reps: 8, note: 'comeback' }, `${ex.id} ${w} kg, reprise`);
    const hard = [workout(ago(6), [[ex.id, same(w, 5)]]), workout(ago(3), [[ex.id, same(w, 5)]])];
    assert.deepEqual(suggest(ex, TARGET, hard, { now: NOW }), { weight: expected, reps: 8, note: 'down' }, `${ex.id} ${w} kg, deux séances ratées`);
  }
  // Pour toutes les charges usuelles de tous les exercices : plus léger, mais jamais sous un pas ni de plus de 25 %
  // (au-delà de deux pas).
  for (const ex of EXERCISES.filter(e => e.unit === 'weight')) {
    const step = stepFor(ex);
    for (let k = 1; k <= 60; k++) {
      const w = k * step;
      const history = [workout(ago(3), [[ex.id, same(w, 10)]])];
      const s = suggest(ex, TARGET, history, { now: NOW, light: true });
      const where = `${ex.id} ${w} kg -> ${s.weight} kg`;
      if (k === 1) { assert.equal(s.weight, step, `${where} : déjà au plus bas`); continue; }
      assert.ok(s.weight < w, `${where} : pas allégé`);
      assert.ok(s.weight >= step && Math.abs(s.weight / step - Math.round(s.weight / step)) < 1e-9, `${where} : hors des pas`);
      if (k > 4) assert.ok(s.weight >= w * 0.8, `${where} : trop allégé`);
      if (k >= 10) assert.ok(Math.abs(s.weight - w * 0.9) <= step / 2 + 1e-9, `${where} : loin de 10 %`);
    }
  }
});

test('suggest : au poids du corps et à la durée, on progresse en répétitions ou en secondes', () => {
  const body = sets => suggest(PUSH_UP, { sets: 3, repMin: 8, repMax: 15, rest: 60 }, [workout(ago(3), [['push_up', sets]])], { now: NOW });
  assert.deepEqual(body([[null, 10], [null, 9], [null, 8]]), { weight: null, reps: 11, note: 'reps' });
  assert.deepEqual(body(same(null, 4)), { weight: null, reps: 8, note: 'reps' }, 'jamais sous le minimum');
  assert.deepEqual(body([[null, 15], [null, 15], [null, 14]]), { weight: null, reps: 15, note: 'reps' }, 'jamais au-dessus du maximum');
  assert.deepEqual(body(same(null, 15)), { weight: null, reps: 15, note: 'harder' }, 'fourchette dépassée : variante plus dure');

  const hold = { sets: 3, repMin: 20, repMax: 40, rest: 45 };
  const time = sets => suggest(PLANK, hold, [workout(ago(3), [['plank', sets]])], { now: NOW });
  assert.deepEqual(time([[null, 25], [null, 30], [null, 20]]), { weight: null, reps: 35, note: 'reps' }, 'cinq secondes de plus');
  assert.deepEqual(time(same(null, 40)), { weight: null, reps: 40, note: 'harder' });

  // Ni reprise ni petite forme ne proposent de charge : il n'y en a pas.
  const old = [workout(ago(60), [['push_up', same(null, 10)]])];
  assert.equal(suggest(PUSH_UP, TARGET, old, { now: NOW, light: true }).weight, null);
});

test('suggest : un exercice à charge sans pas connu progresse en répétitions', () => {
  const band = { id: 'essai_elastique', unit: 'weight', kind: 'isolation', pattern: 'biceps', equipment: ['band'] };
  assert.equal(stepFor(band), 0);
  const top = [workout(ago(3), [[band.id, same(10, 12)]])];
  assert.deepEqual(suggest(band, TARGET, top, { now: NOW }), { weight: 10, reps: 12, note: 'harder' });
  assert.equal(adjustAfterSet(band, TARGET, { w: 10, r: 20 }), null);
});

test('adjustAfterSet : la série qu\'on vient de finir corrige la suite', () => {
  // Trop facile : trois répétitions au-dessus du maximum.
  assert.deepEqual(adjustAfterSet(BENCH, TARGET, { w: 60, r: 15 }), { weight: 62.5, note: 'too_easy' });
  assert.deepEqual(adjustAfterSet(SQUAT, TARGET, { w: 100, r: 20 }), { weight: 105, note: 'too_easy' });
  assert.equal(adjustAfterSet(BENCH, TARGET, { w: 60, r: 14 }), null);
  // Trop lourd : deux répétitions sous le minimum.
  assert.deepEqual(adjustAfterSet(BENCH, TARGET, { w: 60, r: 6 }), { weight: 55, note: 'too_heavy' });
  assert.deepEqual(adjustAfterSet(BENCH, TARGET, { w: 100, r: 3 }), { weight: 90, note: 'too_heavy' });
  assert.deepEqual(adjustAfterSet(RAISE, TARGET, { w: 5, r: 4 }), { weight: 4, note: 'too_heavy' }, 'au moins un pas de moins');
  assert.equal(adjustAfterSet(BENCH, TARGET, { w: 60, r: 7 }), null);
  // Dans la fourchette : rien à dire.
  for (let r = 7; r <= 14; r++) assert.equal(adjustAfterSet(BENCH, TARGET, { w: 60, r }), null, `${r} répétitions`);
  // Déjà à la plus petite charge : on ne peut pas alléger.
  assert.equal(adjustAfterSet(RAISE, TARGET, { w: 1, r: 3 }), null);
  // Pas de charge, pas de conseil.
  assert.equal(adjustAfterSet(PUSH_UP, TARGET, { w: null, r: 30 }), null);
  assert.equal(adjustAfterSet(PLANK, TARGET, { w: null, r: 90 }), null);
  assert.equal(adjustAfterSet(BENCH, TARGET, { w: null, r: 20 }), null);
  assert.equal(adjustAfterSet(BENCH, TARGET, { w: 0, r: 20 }), null);
  assert.equal(adjustAfterSet(BENCH, TARGET, { w: 60, r: 0 }), null);
  // La charge proposée est toujours différente de celle de la série.
  for (const ex of [BENCH, SQUAT, RAISE, DB_PRESS, SWING]) {
    const step = stepFor(ex);
    for (let k = 2; k <= 40; k++) {
      const easy = adjustAfterSet(ex, TARGET, { w: k * step, r: 20 });
      const heavy = adjustAfterSet(ex, TARGET, { w: k * step, r: 2 });
      assert.equal(easy.weight, (k + 1) * step, `${ex.id} ${k * step} kg, trop facile`);
      assert.ok(heavy.weight < k * step && heavy.weight >= step, `${ex.id} ${k * step} kg, trop lourd -> ${heavy.weight}`);
    }
  }
});

test('volume et setCount : seules les séries validées comptent', () => {
  const w = workout(ago(1), [['bench_press', [[60, 10], [60, 8]]], ['push_up', same(null, 12)], ['plank', [[null, 40]]]]);
  w.items[0].sets.push({ w: 100, r: 5, done: false }, { w: 100, r: 0, done: true });
  assert.equal(volume(w), 60 * 10 + 60 * 8, 'charge × répétitions ; le poids du corps ne pèse rien');
  assert.equal(setCount(w), 2 + 3 + 1);
  assert.equal(volume({ items: [] }), 0);
  assert.equal(setCount({ items: [{ exId: 'bench_press' }] }), 0, 'un exercice sans série');
  assert.equal(volume(workout(ago(1), [['bench_press', [[42.5, 3]]]])), 128, 'arrondi au kilo');
});

test('records : meilleures marques par exercice', () => {
  const history = [
    workout(ago(20), [['bench_press', [[60, 10], [60, 8]]], ['push_up', [[null, 12], [null, 15]]], ['plank', [[null, 45]]]]),
    workout(ago(10), [['bench_press', [[80, 3], [70, 5]]], ['push_up', [[null, 14]]], ['plank', [[null, 60], [null, 50]]]]),
    workout(ago(3), [['bench_press', [[65, 8]]], ['exercice_supprime', [[10, 10]]]])
  ];
  const rec = records(history, EX);
  assert.deepEqual([...rec.keys()].sort(), ['bench_press', 'plank', 'push_up'], 'un exercice inconnu du catalogue est ignoré');

  const bench = rec.get('bench_press');
  // 60 × 10 = 80 de force estimée ; 80 × 3 = 88 ; 70 × 5 = 81,7 ; 65 × 8 = 82,3.
  assert.ok(Math.abs(bench.e1rm - 88) < 1e-9);
  assert.deepEqual(bench.best, { w: 80, r: 3 });
  assert.equal(bench.weight, 80, 'charge la plus lourde');
  assert.equal(bench.date, history[1].end, 'date du record, pas de la dernière séance');

  assert.equal(rec.get('push_up').reps, 15);
  assert.equal(rec.get('push_up').date, history[0].end);
  assert.equal(rec.get('push_up').e1rm, 0);
  assert.equal(rec.get('plank').time, 60);
  assert.equal(rec.get('plank').date, history[1].end);
  assert.equal(records([], EX).size, 0);
});

test('newRecords : seuls les records vraiment battus sont annoncés', () => {
  const before = [
    workout(ago(10), [['bench_press', same(60, 10)], ['push_up', same(null, 12)], ['plank', [[null, 45]]]])
  ];
  // Première fois sur un exercice : ce n'est pas un record battu.
  const first = workout(ago(1), [['back_squat', same(100, 5)]]);
  assert.deepEqual(newRecords(first, before, EX), []);
  assert.deepEqual(newRecords(workout(ago(1), [['bench_press', same(60, 10)]]), [], EX), []);
  // Même performance, ou moins bien : rien.
  assert.deepEqual(newRecords(workout(ago(1), [['bench_press', same(60, 10)], ['push_up', same(null, 12)], ['plank', [[null, 45]]]]), before, EX), []);
  assert.deepEqual(newRecords(workout(ago(1), [['bench_press', same(60, 9)], ['push_up', same(null, 8)], ['plank', [[null, 30]]]]), before, EX), []);

  // Mieux : un record par exercice, avec l'ancienne marque.
  const better = workout(ago(1), [['bench_press', [[60, 10], [62.5, 10]]], ['push_up', [[null, 13], [null, 16]]], ['plank', [[null, 50]]]]);
  const out = newRecords(better, before, EX);
  assert.deepEqual(out.map(r => [r.exId, r.type]), [['bench_press', 'e1rm'], ['push_up', 'reps'], ['plank', 'time']]);
  const bench = out[0];
  assert.deepEqual(bench.best, { w: 62.5, r: 10 });
  assert.ok(Math.abs(bench.value - oneRepMax(62.5, 10)) < 1e-9 && Math.abs(bench.previous - 80) < 1e-9);
  assert.deepEqual({ value: out[1].value, previous: out[1].previous }, { value: 16, previous: 12 });
  assert.deepEqual({ value: out[2].value, previous: out[2].previous }, { value: 50, previous: 45 });
  // Plus de répétitions à la même charge est un record aussi.
  assert.equal(newRecords(workout(ago(1), [['bench_press', same(60, 11)]]), before, EX).length, 1);
  // Un exercice fait jusque-là sans charge notée n'a pas d'ancienne marque à battre.
  const blank = [workout(ago(10), [['bench_press', same(null, 10)]])];
  assert.deepEqual(newRecords(workout(ago(1), [['bench_press', same(60, 10)]]), blank, EX), []);
});

test('exerciseSeries : un point par séance, la meilleure valeur du jour', () => {
  const history = [
    workout(ago(9), [['bench_press', [[60, 10], [60, 8]]], ['plank', [[null, 30], [null, 45]]]]),
    workout(ago(6), [['back_squat', same(80, 8)]]),
    workout(ago(2), [['bench_press', [[62.5, 9]]], ['plank', [[null, 40]]]])
  ];
  const bench = exerciseSeries(history, BENCH);
  assert.deepEqual(bench.map(p => p.v), [80, 81.3], 'force estimée, arrondie au dixième');
  assert.deepEqual(bench.map(p => p.t), [new Date(history[0].end).getTime(), new Date(history[2].end).getTime()]);
  assert.deepEqual(exerciseSeries(history, PLANK).map(p => p.v), [45, 40], 'secondes');
  assert.deepEqual(exerciseSeries(history, PUSH_UP), []);
});

test('weekStart : la semaine commence le lundi à minuit, heure locale', () => {
  const monday = new Date(2026, 5, 15, 0, 0, 0, 0).getTime();
  assert.equal(new Date(monday).getDay(), 1);
  assert.equal(weekStart(NOW), monday);
  assert.equal(weekStart(monday), monday, 'lundi 00:00 est dans sa propre semaine');
  assert.equal(weekStart(new Date(2026, 5, 21, 23, 59, 59)), monday, 'le dimanche soir appartient à la semaine du lundi d\'avant');
  assert.equal(weekStart(new Date(2026, 5, 14, 23, 59, 59)), new Date(2026, 5, 8).getTime(), 'la veille est dans la semaine précédente');
  assert.equal(weekStart(new Date(NOW).toISOString()), monday, 'accepte une date en texte');
  // Tous les jours d'une année : toujours le premier instant d'un lundi, jamais plus de 7 jours avant,
  // et le même pour tous les jours de la semaine.
  for (let i = 0; i < 366; i++) {
    const d = new Date(2026, 0, 1 + i, 15, 30);
    const start = new Date(weekStart(d));
    assert.equal(start.getDay(), 1, d.toDateString());
    assert.equal(start.getTime(), new Date(start.getFullYear(), start.getMonth(), start.getDate()).getTime(), d.toDateString());
    assert.ok(d - start >= 0 && d - start < 7 * DAY + 2 * 3600000, d.toDateString());
    assert.equal(weekStart(start), start.getTime(), d.toDateString());
    assert.equal(weekStart(new Date(2026, 0, 1 + i, 0, 0)), start.getTime(), `${d.toDateString()} à minuit`);
    assert.equal(weekStart(new Date(2026, 0, 1 + i, 23, 59)), start.getTime(), `${d.toDateString()} en fin de soirée`);
  }
});

test('weekStart : un changement d\'heure à minuit ne fait pas perdre une séance', t => {
  // Au Chili, l'heure d'été commence un dimanche à minuit : ce jour-là, 00:00 n'existe pas.
  // Une séance faite ce dimanche doit compter dans sa semaine comme les autres.
  const before = process.env.TZ;
  process.env.TZ = 'America/Santiago';
  try {
    let jump = null;
    for (let i = 0; i < 366 && !jump; i++) {
      const midnight = new Date(2026, 0, 1 + i, 0, 0);
      if (midnight.getHours() !== 0) jump = new Date(2026, 0, 1 + i, 15, 30);
    }
    if (!jump) { t.skip('fuseau America/Santiago indisponible sur cette machine'); return; }
    const monday = new Date(jump.getFullYear(), jump.getMonth(), jump.getDate() - ((jump.getDay() + 6) % 7));
    assert.equal(weekStart(jump), monday.getTime(), `séance du ${jump.toDateString()}`);
    const later = new Date(jump.getFullYear(), jump.getMonth(), jump.getDate() + 3, 19, 0).getTime();
    const history = [workout(jump, [[BENCH.id, same(60, 8)]])];
    const stats = weeklyStats(history, 4, later);
    assert.deepEqual(stats.map(w => w.sessions), [0, 0, 1, 0], 'la séance du dimanche est comptée dans sa semaine');
    assert.equal(weekStreak(history, later), 1);
    assert.equal(weekStreak([...history, workout(new Date(later - 3600000), [[BENCH.id, same(60, 8)]])], later), 2);
  } finally {
    if (before === undefined) delete process.env.TZ; else process.env.TZ = before;
  }
});

test('weeklyStats : séances, séries et volume rangés dans la bonne semaine', () => {
  const history = [
    workout(ago(70), [['bench_press', same(50, 10)]]),               // trop ancien pour 8 semaines
    workout(ago(15), [['bench_press', same(60, 10)]]),               // il y a deux semaines (mardi)
    workout(ago(9), [['bench_press', same(60, 10)]]),                // la semaine dernière (lundi)
    workout(ago(3), [['push_up', same(null, 12, 4)]]),               // la semaine dernière (dimanche)
    workout(ago(2), [['bench_press', [[60, 10], [70, 5]]]]),         // cette semaine (lundi)
    workout(ago(0, 8), [['plank', [[null, 40]]]])                    // ce matin
  ];
  const weeks = weeklyStats(history, 8, NOW);
  assert.equal(weeks.length, 8);
  assert.equal(weeks[7].start, weekStart(NOW), 'la dernière est la semaine en cours');
  for (let i = 1; i < 8; i++) {
    assert.equal(new Date(weeks[i].start).getDay(), 1);
    assert.equal(weekStart(weeks[i].start - 1), weeks[i - 1].start, 'semaines qui se suivent, la plus ancienne d\'abord');
  }
  assert.deepEqual(weeks.map(w => w.sessions), [0, 0, 0, 0, 0, 1, 2, 2]);
  assert.deepEqual(weeks.map(w => w.sets), [0, 0, 0, 0, 0, 3, 7, 3]);
  assert.deepEqual(weeks.map(w => w.volume), [0, 0, 0, 0, 0, 1800, 1800, 950]);
  // Une seule semaine : celle en cours.
  assert.deepEqual(weeklyStats(history, 1, NOW), [{ start: weekStart(NOW), sessions: 2, volume: 950, sets: 3 }]);
  assert.deepEqual(weeklyStats([], 3, NOW).map(w => w.sessions), [0, 0, 0]);
  // Une séance dans le futur (horloge déréglée, sauvegarde d'un autre fuseau) ne compte pas dans ces semaines.
  assert.equal(weeklyStats([workout(new Date(NOW + 8 * DAY), [['plank', [[null, 40]]]])], 4, NOW).reduce((n, w) => n + w.sessions, 0), 0);
});

test('weekStreak : semaines d\'affilée avec au moins une séance', () => {
  const at = days => workout(ago(days), [['plank', [[null, 40]]]]);
  assert.equal(weekStreak([], NOW), 0);
  assert.equal(weekStreak([at(0)], NOW), 1, 'une séance cette semaine');
  assert.equal(weekStreak([at(0), at(1), at(2)], NOW), 1, 'trois séances la même semaine : une seule semaine');
  assert.equal(weekStreak([at(15), at(8), at(1)], NOW), 3);
  // La semaine en cours ne casse pas la série tant qu'elle n'est pas finie.
  assert.equal(weekStreak([at(15), at(8)], NOW), 2);
  assert.equal(weekStreak([at(15), at(3)], NOW), 2, 'dimanche dernier compte pour la semaine dernière');
  // Une semaine vide casse la série.
  assert.equal(weekStreak([at(22), at(15), at(1)], NOW), 1);
  assert.equal(weekStreak([at(22), at(15)], NOW), 0, 'rien cette semaine ni la précédente');
  // Une longue série.
  assert.equal(weekStreak(Array.from({ length: 30 }, (_, i) => at(i * 7 + 1)), NOW), 30);
  // L'ordre de l'historique n'a pas d'importance.
  assert.equal(weekStreak([at(1), at(15), at(8)], NOW), 3);
});

test('plateau : la force estimée ne bouge plus depuis quatre séances', () => {
  const run = weights => weights.map((w, i) => workout(ago((weights.length - i) * 3), [['bench_press', same(w, 8)]]));
  assert.equal(plateau(run([60, 60, 60, 60]), BENCH), false, 'quatre séances : pas assez de recul');
  assert.equal(plateau(run([60, 60, 60, 60, 60]), BENCH), true);
  assert.equal(plateau(run([50, 55, 60, 60, 60, 60, 60]), BENCH), true);
  assert.equal(plateau(run([60, 62.5, 60, 57.5, 60, 62.5]), BENCH), true, 'revenir à son ancien niveau n\'est pas progresser');
  assert.equal(plateau(run([60, 60, 60, 60, 62.5]), BENCH), false, 'un progrès récent');
  assert.equal(plateau(run([50, 52.5, 55, 57.5, 60, 62.5]), BENCH), false);
  // Progresser en répétitions à charge égale, c'est progresser.
  const reps = [8, 8, 8, 8, 10].map((r, i) => workout(ago((5 - i) * 3), [['bench_press', same(60, r)]]));
  assert.equal(plateau(reps, BENCH), false);
  // Fenêtre réglable.
  assert.equal(plateau(run([60, 60, 60]), BENCH, 2), true);
  // Seulement pour les exercices à charge.
  const body = [1, 2, 3, 4, 5, 6].map(i => workout(ago(i * 3), [['push_up', same(null, 10)]]));
  assert.equal(plateau(body, PUSH_UP), false);
  assert.equal(plateau([], BENCH), false);
});

test('muscleSets : séries par muscle et par semaine', () => {
  const history = [
    workout(ago(9), [['bench_press', same(60, 10)]]),                         // semaine dernière
    workout(ago(1), [['bench_press', same(60, 10, 4)], ['lateral_raise', same(6, 12, 2)]]),
    workout(ago(40), [['bench_press', same(60, 10)]])                         // hors des 2 semaines
  ];
  const { starts, sets } = muscleSets(history, EX, 2, NOW);
  assert.deepEqual(starts, weeklyStats([], 2, NOW).map(w => w.start));
  assert.deepEqual(sets.chest, [3, 4], 'muscle principal : une série compte pour une');
  assert.deepEqual(sets.triceps, [1.5, 2], 'muscle secondaire : une demi-série');
  // Épaules : secondaires au développé (4 × 0,5), principales aux élévations (2).
  assert.deepEqual(sets.shoulders, [1.5, 4]);
  assert.equal(sets.quads, undefined);
});

test('forecast : une tendance prolongée, jamais une promesse irréaliste', () => {
  const WEEK = 7 * DAY;
  const points = values => values.map((v, i) => ({ t: NOW - (values.length - 1 - i) * WEEK, v }));
  assert.equal(forecast([]), null);
  assert.equal(forecast(points([80, 82, 84])), null, 'moins de quatre séances : pas de projection');
  // + 1 kg par semaine sur une force de 100 kg : sous le plafond de 2 %.
  assert.deepEqual(forecast(points([97, 98, 99, 100])), { perWeek: 1, value: 108, weeks: 8 });
  assert.deepEqual(forecast(points([97, 98, 99, 100]), 4), { perWeek: 1, value: 104, weeks: 4 });
  // + 10 kg par semaine : plafonné à 2 % de la dernière valeur par semaine.
  assert.deepEqual(forecast(points([70, 80, 90, 100])), { perWeek: 2, value: 116, weeks: 8 });
  // En baisse ou à plat : on n'annonce pas de recul, la valeur reste celle d'aujourd'hui.
  assert.deepEqual(forecast(points([100, 98, 96, 94])), { perWeek: 0, value: 94, weeks: 8 });
  assert.deepEqual(forecast(points([90, 90, 90, 90])), { perWeek: 0, value: 90, weeks: 8 });
  // Seules les huit dernières séances comptent : une vieille progression n'efface pas un palier récent.
  assert.equal(forecast(points([50, 60, 70, 80, 90, 90, 90, 90, 90, 90, 90, 90])).perWeek, 0);
  // Toutes les séances le même jour : pas de pente calculable.
  assert.equal(forecast([{ t: NOW, v: 80 }, { t: NOW, v: 82 }, { t: NOW, v: 84 }, { t: NOW, v: 86 }]), null);
  // Jamais au-dessus du plafond, jamais sous la valeur d'aujourd'hui.
  for (const values of [[60, 61, 63, 66, 70], [100, 101, 99, 102, 103, 104], [40, 40.5, 41, 41, 42, 43, 43.5, 44]]) {
    const f = forecast(points(values));
    const last = values[values.length - 1];
    assert.ok(f.perWeek >= 0 && f.perWeek <= last * 0.02 + 0.05, `pente ${f.perWeek}`);
    assert.ok(f.value >= last && f.value <= last * 1.16 + 0.05, `valeur ${f.value}`);
  }
});
