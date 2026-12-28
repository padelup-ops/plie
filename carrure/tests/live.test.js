// La série en plein écran : le rythme, l'effort, ce qu'on dit d'une charge et la suite proposée.
import test from 'node:test';
import assert from 'node:assert/strict';
import { PACES, motionOf, repAt, effortColor, holdColor, effortLevel, wordFor, holdWord, bestMark, recordOf, describeLoad, describeGoal, nextChoices, breathAt } from '../public/js/core/live.js';
import { PLATES_LB, platesFor, BAR } from '../public/js/core/plates.js';
import { EXERCISES } from '../public/js/data/exercises.js';
import { FR } from '../public/js/lang/fr.js';
import { EN } from '../public/js/lang/en.js';

const EX = new Map(EXERCISES.map(e => [e.id, e]));
const bench = EX.get('bench_press'), plank = EXERCISES.find(e => e.unit === 'time'), body = EXERCISES.find(e => e.unit === 'bodyweight');
const target = { sets: 4, repMin: 6, repMax: 10, rest: 120 };
const past = (exId, sets, day = 1) => ({ start: `2026-01-0${day}T10:00:00Z`, end: `2026-01-0${day}T11:00:00Z`, items: [{ exId, sets: sets.map(([w, r]) => ({ w, r, done: true })) }] });

test('rythme : le compte monte de un à chaque répétition et s\'arrête à l\'objectif', () => {
  for (const first of ['down', 'up']) {
    for (const dur of [PACES.slow, PACES.normal, PACES.fast]) {
      let before = 0, seen = 0, prevPos = null;
      for (let ms = 0; ms <= (8 + 2) * dur * 1000; ms += 10) {
        const s = repAt(ms / 1000, dur, first, 8);
        assert.ok(s.count === before || s.count === before + 1, `${first} ${dur}s : saut de ${before} à ${s.count}`);
        if (s.count > before) { seen++; assert.ok(s.pos > 0.97, `comptée en haut (${s.pos})`); }
        assert.ok(s.pos >= -1e-9 && s.pos <= 1 + 1e-9);
        // Aucun à-coup : la charge ne se téléporte jamais d'une image à l'autre.
        if (prevPos !== null) assert.ok(Math.abs(s.pos - prevPos) < 0.03, `${first} ${dur}s à ${ms} ms : ${prevPos} puis ${s.pos}`);
        before = s.count; prevPos = s.pos;
      }
      assert.equal(seen, 8);
    }
  }
  assert.equal(repAt(0, 3, 'down', 8).pos, 1, 'le développé couché part bras tendus');
  assert.equal(repAt(0, 3, 'up', 8).pos, 0, 'le soulevé de terre part du sol');
  assert.equal(repAt(24, 3, 'down', 8).count, 8, 'huit répétitions de trois secondes font vingt-quatre secondes');
});

test('mouvement : le sens et le verbe de chaque exercice', () => {
  assert.deepEqual(motionOf(bench), { first: 'down', verb: 'push' });
  assert.deepEqual(motionOf(EX.get('deadlift')), { first: 'up', verb: 'lift' });
  assert.equal(motionOf(EX.get('romanian_deadlift')).first, 'down');
  assert.deepEqual(motionOf(EX.get('barbell_row')), { first: 'up', verb: 'pull' });
  for (const ex of EXERCISES) for (const dict of [FR, EN]) assert.ok(`live.move.${motionOf(ex).verb}` in dict, `${ex.id} : verbe sans texte`);
});

test('effort : la couleur, la hauteur et le mot suivent ce qu\'il reste', () => {
  assert.deepEqual([0, 1, 4, 5, 6, 7, 8].map(n => effortColor(n, 8)), ['blue', 'blue', 'green', 'green', 'yellow', 'orange', 'red']);
  assert.deepEqual([0, 1, 2, 3].map(n => effortColor(n, 3)), ['blue', 'yellow', 'orange', 'red']);
  assert.deepEqual([0, 1].map(n => effortColor(n, 1)), ['blue', 'red']);
  assert.deepEqual([0, 20, 40, 50, 60].map(n => holdColor(n, 60)), ['blue', 'blue', 'yellow', 'orange', 'red']);
  for (let n = 0; n < 12; n++) assert.ok(effortLevel(n + 1, 12) > effortLevel(n, 12));
  assert.ok(effortLevel(99, 12) < 0.8, 'la couleur ne recouvre jamais le haut de l\'écran');
  assert.deepEqual([0, 1, 4, 5, 6, 7, 8, 9].map(n => wordFor(n, 8)), ['go', 'steady', 'half', 'three', 'two', 'last', 'done', 'done']);
  for (const dict of [FR, EN]) {
    for (let goal = 1; goal <= 30; goal++) for (let n = 0; n <= goal; n++) assert.ok(`live.word.${wordFor(n, goal)}` in dict);
    for (let n = 0; n <= 90; n++) assert.ok(`live.word.${holdWord(n, 60)}` in dict);
  }
});

test('record : battre sa meilleure marque passée, une seule fois par séance', () => {
  const history = [past('bench_press', [[60, 8], [60, 7]])];
  assert.equal(recordOf(bench, { w: 60, r: 8 }, history), null, 'faire pareil n\'est pas un record');
  assert.equal(recordOf(bench, { w: 80, r: 5 }, []), null, 'une première fois n\'est pas un record battu');
  const rec = recordOf(bench, { w: 62.5, r: 8 }, history);
  assert.deepEqual([rec.previous.w, rec.previous.r], [60, 8]);
  assert.equal(recordOf(bench, { w: 62.5, r: 8 }, history, [{ w: 62.5, r: 8, done: true }]), null, 'déjà battu à la série d\'avant');
  assert.ok(recordOf(bench, { w: 65, r: 8 }, history, [{ w: 62.5, r: 8, done: true }]));
  const held = [past(plank.id, [[null, 45]])];
  assert.ok(recordOf(plank, { r: 50 }, held));
  assert.equal(recordOf(plank, { r: 45 }, held), null);
  assert.equal(bestMark(body, []), null);
});

test('charge : ce que l\'app en dit avant de la soulever', () => {
  const best = bestMark(bench, [past('bench_press', [[60, 10], [60, 9]])]);   // force estimée : 80 kg
  const say = (w, reps, suggested = 60) => describeLoad(bench, { w, reps, suggested, best, step: 2.5 });
  assert.equal(say(60, 10), 'today');
  assert.equal(say(30, 10), 'warm');
  assert.equal(say(50, 10), 'lighter');
  assert.equal(say(65, 6), 'heavier');
  assert.equal(say(65, 8), 'record');
  assert.equal(say(100, 6), 'jump');
  assert.equal(describeLoad(bench, { w: 40, reps: 10, best: null }), 'first');
  // Un seul cran de plus sur une petite charge n'est pas un saut déraisonnable, même s'il fait 25 %.
  const small = bestMark(EX.get('lateral_raise'), [past('lateral_raise', [[4, 12]])]);
  assert.equal(describeLoad(EX.get('lateral_raise'), { w: 5, reps: 12, suggested: 4, best: small, step: 1 }), 'record');
  assert.equal(describeGoal({ goal: 12, suggested: 12, best: { score: 14 } }), 'today');
  assert.equal(describeGoal({ goal: 15, suggested: 12, best: { score: 14 } }), 'record');
  for (const dict of [FR, EN]) for (const k of ['first', 'record', 'jump', 'free', 'today', 'warm', 'lighter', 'heavier']) {
    assert.ok(`live.load.${k}` in dict, k);
    if (k !== 'jump' && k !== 'warm' && k !== 'free') assert.ok(`live.goal.${k}` in dict, k);
  }
});

test('la suite : trois choix faisables, un seul conseillé', () => {
  const c = nextChoices(bench, target, { w: 60, r: 8 }, { step: 2.5 });
  assert.deepEqual(c.map(x => [x.id, x.w]), [['down', 55], ['same', 60], ['up', 62.5]]);
  assert.deepEqual(c.filter(x => x.best).map(x => x.id), ['same']);
  assert.ok(c[0].r >= 8 && c[0].r <= target.repMax && c[2].r < 8 && c[2].r >= 1, JSON.stringify(c));
  assert.equal(nextChoices(bench, target, { w: 60, r: 14 }, { step: 2.5, advice: 'too_easy' }).find(x => x.best).id, 'up');
  assert.equal(nextChoices(bench, target, { w: 60, r: 3 }, { step: 2.5, advice: 'too_heavy' }).find(x => x.best).id, 'down');
  // Une seule répétition : plus lourd ne descend jamais sous une.
  assert.ok(nextChoices(bench, target, { w: 100, r: 1 }, { step: 2.5 }).every(x => x.r >= 1));
  // La plus petite charge : pas de « plus léger » à zéro.
  assert.deepEqual(nextChoices(bench, target, { w: 2.5, r: 8 }, { step: 2.5 }).map(x => x.id), ['same', 'up']);
  // En livres, sur la grille des livres.
  assert.deepEqual(nextChoices(bench, target, { w: 135, r: 8 }, { step: 5 }).map(x => x.w), [120, 135, 140]);
  assert.deepEqual(nextChoices(body, target, { r: 10 }).map(x => x.r), [8, 10, 11]);
  assert.deepEqual(nextChoices(plank, target, { r: 45 }).map(x => x.r), [35, 45, 50]);
  assert.deepEqual(nextChoices(body, target, { r: 1 }).map(x => x.id), ['same', 'up']);
  // Toujours exactement un conseil, même quand un des choix manque.
  for (const advice of [null, 'too_easy', 'too_heavy']) for (const w of [2.5, 5, 20, 60]) {
    assert.ok(nextChoices(bench, target, { w, r: 8 }, { step: 2.5, advice }).filter(x => x.best).length <= 1);
  }
});

test('disques en livres : la barre de 45 et ses disques', () => {
  const side = lb => platesFor(lb, BAR.lb, PLATES_LB)?.perSide.map(p => [p.kg, p.n]);
  assert.deepEqual(side(135), [[45, 1]]);
  assert.deepEqual(side(225), [[45, 2]]);
  assert.deepEqual(side(185), [[45, 1], [25, 1]]);
  assert.deepEqual(side(45), []);
  assert.equal(platesFor(40, BAR.lb, PLATES_LB), null);
});

test('repos : une respiration continue', () => {
  let prev = breathAt(0).k;
  for (let s = 0; s < 30; s += 0.05) { const b = breathAt(s); assert.ok(Math.abs(b.k - prev) < 0.05); assert.ok(b.k >= 0 && b.k <= 1); prev = b.k; }
  assert.equal(breathAt(1).phase, 'in');
  assert.equal(breathAt(6).phase, 'out');
});
