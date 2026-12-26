// La récupération : la fatigue d'un muscle monte avec les séries et s'efface avec le temps ;
// la forme du jour reste entre 0 et 100, et la séance allégée n'est proposée que sous le seuil.
import test from 'node:test';
import assert from 'node:assert/strict';
import { MUSCLES, MUSCLE_IDS } from '../public/js/data/schema.js';
import { EXERCISES } from '../public/js/data/exercises.js';
import { fatigue, readiness, sessionReadiness, dayScore, READY_AT, LIGHT_BELOW } from '../public/js/core/recovery.js';

const EX = new Map(EXERCISES.map(e => [e.id, e]));
const HOUR = 3600000;
const NOW = new Date(2026, 5, 17, 19, 0, 0).getTime();

// Une séance terminée il y a `hours` heures, telle que l'app l'enregistre. items : [identifiant, nombre de séries].
function workout(hours, items) {
  const end = new Date(NOW - hours * HOUR);
  return {
    id: `w${hours}`, sessionId: null, name: { fr: 'Séance libre', en: 'Free workout' },
    start: new Date(end.getTime() - 3000000).toISOString(), end: end.toISOString(), light: false,
    items: items.map(([exId, n]) => ({ exId, sets: Array.from({ length: n }, () => ({ w: 60, r: 10, done: true })) }))
  };
}
const near = (a, b, msg) => assert.ok(Math.abs(a - b) < 1e-9, `${msg ?? ''} (${a} au lieu de ${b})`);

// Développé couché : pectoraux en principal ; triceps et épaules en secondaire.
const BENCH = EX.get('bench_press');

test('fatigue : nulle sans séance, entre 0 et 1 pour chaque muscle', () => {
  assert.deepEqual(BENCH.primary, ['chest']);
  assert.deepEqual(BENCH.secondary, ['triceps', 'shoulders']);
  const { fatigue: f, last } = fatigue([], EX, NOW);
  assert.deepEqual(Object.keys(f), MUSCLE_IDS);
  for (const m of MUSCLE_IDS) { assert.equal(f[m], 0); assert.equal(last[m], null); }
});

test('fatigue : une séance charge les muscles principaux, moins les secondaires', () => {
  const { fatigue: f, last } = fatigue([workout(0, [['bench_press', 3]])], EX, NOW);
  near(f.chest, 3 / 9, 'trois séries directes sur neuf');
  near(f.triceps, (3 * 0.4) / 9, 'secondaire : 40 % d\'une série');
  near(f.shoulders, (3 * 0.4) / 9);
  assert.equal(f.quads, 0, 'un muscle qui n\'a pas travaillé');
  assert.equal(last.chest, NOW);
  assert.equal(last.triceps, NOW);
  assert.equal(last.quads, null);
  // Plus de séries, plus de fatigue, sans jamais dépasser 1.
  let prev = 0;
  for (const n of [1, 3, 6, 9]) {
    const cur = fatigue([workout(0, [['bench_press', n]])], EX, NOW).fatigue.chest;
    assert.ok(cur > prev, `${n} séries`);
    prev = cur;
  }
  assert.equal(fatigue([workout(0, [['bench_press', 9]])], EX, NOW).fatigue.chest, 1);
  assert.equal(fatigue([workout(0, [['bench_press', 30]])], EX, NOW).fatigue.chest, 1);
  // Deux exercices pour le même muscle s'additionnent.
  const both = fatigue([workout(0, [['bench_press', 3], ['dumbbell_bench_press', 3]])], EX, NOW).fatigue.chest;
  near(both, 6 / 9);
});

test('fatigue : elle s\'efface avec le temps, plus vite pour les petits muscles', () => {
  const history = [workout(0, [['bench_press', 9]])];
  assert.equal(MUSCLES.chest.recovery, 72);
  near(fatigue(history, EX, NOW + 18 * HOUR).fatigue.chest, 0.75);
  near(fatigue(history, EX, NOW + 36 * HOUR).fatigue.chest, 0.5, 'à mi-récupération');
  near(fatigue(history, EX, NOW + 72 * HOUR).fatigue.chest, 0, 'trois jours après une grosse séance');
  assert.equal(fatigue(history, EX, NOW + 100 * HOUR).fatigue.chest, 0, 'jamais négative');
  // Heure après heure : jamais plus fatigué sans nouvelle séance.
  let prev = fatigue(history, EX, NOW).fatigue;
  for (let h = 1; h <= 96; h++) {
    const cur = fatigue(history, EX, NOW + h * HOUR).fatigue;
    for (const m of MUSCLE_IDS) {
      assert.ok(cur[m] <= prev[m] && cur[m] >= 0 && cur[m] <= 1, `${m} à +${h} h`);
    }
    prev = cur;
  }
  // Même charge de départ : les abdominaux (48 h) récupèrent avant les pectoraux (72 h).
  assert.ok(MUSCLES.abs.recovery < MUSCLES.chest.recovery);
  const abs = EXERCISES.find(e => e.primary.length === 1 && e.primary[0] === 'abs');
  const mixed = [workout(0, [['bench_press', 6], [abs.id, 6]])];
  const later = fatigue(mixed, EX, NOW + 24 * HOUR).fatigue;
  near(fatigue(mixed, EX, NOW).fatigue.abs, fatigue(mixed, EX, NOW).fatigue.chest);
  assert.ok(later.abs < later.chest, 'après un jour, les abdominaux sont plus frais');
});

test('fatigue : les séances s\'additionnent, dans l\'ordre du temps', () => {
  // Hier 6 séries (reste 6/9 − 24/72 = 1/3), aujourd'hui 3 séries de plus.
  const two = [workout(24, [['bench_press', 6]]), workout(0, [['bench_press', 3]])];
  near(fatigue(two, EX, NOW).fatigue.chest, 1 / 3 + 3 / 9);
  // L'ordre de l'historique ne change rien.
  assert.deepEqual(fatigue([...two].reverse(), EX, NOW), fatigue(two, EX, NOW));
  // Le plafond s'applique au moment de la séance : 9 séries puis 9 séries une heure après ne font pas 2.
  const heavy = [workout(1, [['bench_press', 9]]), workout(0, [['bench_press', 9]])];
  assert.equal(fatigue(heavy, EX, NOW).fatigue.chest, 1);
  assert.equal(fatigue(heavy, EX, NOW).last.chest, NOW, 'date de la dernière séance qui a touché le muscle');
});

test('fatigue : ce qui ne compte pas', () => {
  const fresh = fatigue([], EX, NOW);
  // Une séance datée du futur, une séance de plus d'une semaine, un exercice inconnu du catalogue.
  assert.deepEqual(fatigue([workout(-5, [['bench_press', 9]])], EX, NOW), fresh);
  assert.deepEqual(fatigue([workout(7 * 24 + 1, [['bench_press', 9]])], EX, NOW), fresh);
  assert.deepEqual(fatigue([workout(1, [['exercice_supprime', 9]])], EX, NOW), fresh);
  // Des séries non validées.
  const skipped = workout(1, [['bench_press', 4]]);
  for (const s of skipped.items[0].sets) s.done = false;
  assert.deepEqual(fatigue([skipped], EX, NOW), fresh);
  // Un exercice sans série enregistrée.
  assert.deepEqual(fatigue([{ ...workout(1, []), items: [{ exId: 'bench_press' }] }], EX, NOW), fresh);
});

test('readiness : prêt, en récupération, fatigué', () => {
  const all = readiness([], EX, NOW);
  assert.deepEqual(Object.keys(all), MUSCLE_IDS);
  for (const m of MUSCLE_IDS) assert.deepEqual(all[m], { readiness: 1, state: 'ready', hours: 0, last: null });

  const state = n => readiness([workout(0, [['bench_press', n]])], EX, NOW).chest;
  assert.equal(state(1).state, 'ready', 'une série : 0,89 de forme');
  assert.equal(state(2).state, 'recovering');
  assert.equal(state(4).state, 'recovering', 'quatre séries : 0,56');
  assert.equal(state(5).state, 'tired', 'cinq séries : 0,44');
  assert.equal(state(9).state, 'tired');
  assert.equal(state(9).readiness, 0);
  assert.equal(state(3).readiness, 0.67, 'arrondi au centième');
  assert.equal(state(3).last, NOW);
  // Les muscles secondaires d'une grosse séance récupèrent sans être « fatigués ».
  assert.equal(readiness([workout(0, [['bench_press', 9]])], EX, NOW).triceps.state, 'recovering');

  // Les seuils : prêt à partir de READY_AT, fatigué sous la moitié.
  assert.ok(READY_AT > 0.5 && READY_AT < 1);
  for (let n = 0; n <= 12; n++) {
    for (const h of [0, 6, 12, 24, 36, 48, 60, 72]) {
      const r = readiness([workout(h, [['bench_press', n]])], EX, NOW).chest;
      const raw = 1 - fatigue([workout(h, [['bench_press', n]])], EX, NOW).fatigue.chest;
      const expected = raw >= READY_AT ? 'ready' : raw >= 0.5 ? 'recovering' : 'tired';
      assert.equal(r.state, expected, `${n} séries, ${h} h après`);
      assert.ok(r.readiness >= 0 && r.readiness <= 1);
      assert.ok(Number.isInteger(r.hours) && r.hours >= 0);
      assert.equal(r.hours === 0, r.state === 'ready', `${n} séries, ${h} h après : heures restantes ${r.hours}`);
    }
  }
});

test('readiness : « prêt dans N heures » tient parole', () => {
  for (const exId of ['bench_press', 'back_squat', 'plank', 'pull_up', 'lateral_raise']) {
    for (const n of [2, 3, 5, 7, 9, 12]) {
      const history = [workout(0, [[exId, n]])];
      const now = readiness(history, EX, NOW);
      for (const m of MUSCLE_IDS) {
        const { hours, state } = now[m];
        const where = `${exId} × ${n}, ${m}`;
        assert.ok(hours <= MUSCLES[m].recovery, `${where} : ${hours} h, plus que la récupération complète`);
        if (state === 'ready') continue;
        // À l'heure dite le muscle est prêt ; une heure plus tôt (deux, pour l'arrondi), pas encore.
        assert.equal(readiness(history, EX, NOW + hours * HOUR)[m].state, 'ready', `${where} : pas prêt après ${hours} h`);
        if (hours > 2) assert.notEqual(readiness(history, EX, NOW + (hours - 2) * HOUR)[m].state, 'ready', `${where} : prêt bien avant ${hours} h`);
      }
    }
  }
});

test('sessionReadiness : une séance est-elle une bonne idée maintenant ?', () => {
  const items = [{ exId: 'bench_press', sets: 4 }, { exId: 'back_squat', sets: 2 }, { exId: 'inconnu', sets: 5 }];
  // Tout est frais.
  assert.deepEqual(sessionReadiness(items, EX, readiness([], EX, NOW)), { score: 1, tired: [] });
  assert.deepEqual(sessionReadiness([], EX, readiness([], EX, NOW)), { score: 1, tired: [] }, 'séance vide');
  // Pectoraux vidés il y a une heure : la séance qui les vise est déconseillée.
  const state = readiness([workout(1, [['bench_press', 9]])], EX, NOW);
  const out = sessionReadiness(items, EX, state);
  assert.deepEqual(out.tired, ['chest']);
  assert.ok(out.score > 0 && out.score < 1);
  // Moyenne pondérée par les séries, sur les muscles principaux : pectoraux 4 séries, quadriceps et fessiers 2 chacun.
  const expected = (4 * state.chest.readiness + 2 * state.quads.readiness + 2 * state.glutes.readiness) / 8;
  near(out.score, expected);
  // Une séance de jambes n'est pas concernée.
  assert.deepEqual(sessionReadiness([{ exId: 'back_squat', sets: 4 }], EX, state), { score: 1, tired: [] });
});

test('dayScore : toujours entre 0 et 100', () => {
  assert.equal(dayScore(null), null, 'pas de forme du jour : pas de note');
  assert.equal(dayScore(undefined), null);
  // Toutes les positions des curseurs de l'app, et des valeurs hors bornes.
  const sleeps = [-2, 0, 3, 3.5, 4, 4.5, 5, 5.5, 6, 6.5, 7, 7.5, 8, 8.5, 9, 9.5, 10, 14, 24];
  const marks = [-1, 0, 1, 2, 3, 4, 5, 6, 10];
  for (const sleep of sleeps) for (const energy of marks) for (const soreness of marks) {
    const score = dayScore({ sleep, energy, soreness });
    assert.ok(Number.isInteger(score) && score >= 0 && score <= 100, `sommeil ${sleep}, énergie ${energy}, courbatures ${soreness} : ${score}`);
  }
  assert.equal(dayScore({ sleep: 4, energy: 1, soreness: 5 }), 0, 'le pire jour');
  assert.equal(dayScore({ sleep: 2, energy: 1, soreness: 5 }), 0);
  assert.equal(dayScore({ sleep: 8, energy: 5, soreness: 1 }), 100, 'le meilleur jour');
  assert.equal(dayScore({ sleep: 11, energy: 5, soreness: 1 }), 100, 'dormir plus de 8 h ne rapporte pas plus');
  assert.equal(dayScore({ sleep: 6, energy: 3, soreness: 3 }), 50, 'tout au milieu');
  // Sommeil 40 %, énergie 35 %, fraîcheur 25 %.
  assert.equal(dayScore({ sleep: 8, energy: 1, soreness: 5 }), 40);
  assert.equal(dayScore({ sleep: 4, energy: 5, soreness: 5 }), 35);
  assert.equal(dayScore({ sleep: 4, energy: 1, soreness: 1 }), 25);
});

test('dayScore : mieux dormir ou avoir plus d\'énergie ne fait jamais baisser la note', () => {
  for (let energy = 1; energy <= 5; energy++) for (let soreness = 1; soreness <= 5; soreness++) {
    for (let sleep = 3; sleep < 10; sleep += 0.5) {
      assert.ok(dayScore({ sleep: sleep + 0.5, energy, soreness }) >= dayScore({ sleep, energy, soreness }));
    }
  }
  for (let sleep = 3; sleep <= 10; sleep += 0.5) for (let x = 1; x < 5; x++) for (let y = 1; y <= 5; y++) {
    assert.ok(dayScore({ sleep, energy: x + 1, soreness: y }) > dayScore({ sleep, energy: x, soreness: y }), 'plus d\'énergie');
    assert.ok(dayScore({ sleep, energy: y, soreness: x + 1 }) < dayScore({ sleep, energy: y, soreness: x }), 'plus de courbatures');
  }
});

test('LIGHT_BELOW : la séance allégée n\'est proposée que les jours de petite forme', () => {
  assert.ok(Number.isFinite(LIGHT_BELOW) && LIGHT_BELOW > 0 && LIGHT_BELOW < 100);
  const light = checkin => dayScore(checkin) < LIGHT_BELOW;   // la règle de l'app (app.js, isLightDay)
  // Les curseurs tels qu'ils s'ouvrent (7 h, énergie 3, courbatures 2) : une journée normale.
  assert.equal(light({ sleep: 7, energy: 3, soreness: 2 }), false);
  assert.equal(light({ sleep: 8, energy: 4, soreness: 1 }), false);
  assert.equal(light({ sleep: 6, energy: 3, soreness: 3 }), false, 'tout au milieu (50) : séance normale');
  // Mal dormi, à plat, courbaturé.
  assert.equal(light({ sleep: 5, energy: 2, soreness: 4 }), true);
  assert.equal(light({ sleep: 4, energy: 1, soreness: 5 }), true);
  // Une seule mauvaise réponse ne suffit pas quand le reste va bien.
  assert.equal(light({ sleep: 5, energy: 4, soreness: 2 }), false, 'mal dormi mais en forme');
  assert.equal(light({ sleep: 8, energy: 4, soreness: 5 }), false, 'très courbaturé mais reposé');
  const scores = new Set();
  for (let sleep = 3; sleep <= 10; sleep += 0.5) for (let e = 1; e <= 5; e++) for (let s = 1; s <= 5; s++) scores.add(dayScore({ sleep, energy: e, soreness: s }));
  assert.ok([...scores].some(x => x < LIGHT_BELOW) && [...scores].some(x => x >= LIGHT_BELOW), 'le seuil sépare vraiment des journées');
  // La plupart des réponses possibles donnent une séance normale : l'allégée reste l'exception.
  let lightDays = 0, days = 0;
  for (let sleep = 3; sleep <= 10; sleep += 0.5) for (let e = 1; e <= 5; e++) for (let s = 1; s <= 5; s++) { days++; if (light({ sleep, energy: e, soreness: s })) lightDays++; }
  assert.ok(lightDays > 0 && lightDays < days / 2, `${lightDays} réponses sur ${days} donnent une séance allégée`);
  // Pas de forme du jour saisie : rien n'est allégé (null n'est pas « sous le seuil » pour l'app).
  assert.equal(dayScore(null), null);
});
