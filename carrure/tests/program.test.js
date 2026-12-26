// Le programme : quelles que soient les réponses de départ, une semaine de séances complète, faisable
// avec le matériel déclaré, et toujours la même pour les mêmes réponses.
import test from 'node:test';
import assert from 'node:assert/strict';
import { PLACES, MUSCLE_IDS } from '../public/js/data/schema.js';
import { EXERCISES } from '../public/js/data/exercises.js';
import {
  GOALS, DURATIONS, DEFAULT_PROFILE, SESSION_NAMES, normalizeProfile, usable, prescribe, prescribeFor,
  generateProgram, estimateMinutes, sessionMuscles, alternatives
} from '../public/js/core/program.js';

const EX = new Map(EXERCISES.map(e => [e.id, e]));
const LEVELS = [1, 2, 3];
const DAYS = [2, 3, 4, 5, 6];
// Les trois lieux de l'app, plus le cas « j'ai tout décoché » : aucun matériel.
const GEAR = {
  gym: { place: 'gym', equipment: PLACES.gym.equipment },
  home: { place: 'home', equipment: PLACES.home.equipment },
  street: { place: 'street', equipment: PLACES.street.equipment },
  none: { place: 'home', equipment: [] }
};
const COUNT = { 30: 4, 45: 5, 60: 6, 75: 7 };   // exercices visés selon la durée

// Toutes les combinaisons de réponses : 4 objectifs × 3 niveaux × 4 matériels × 5 rythmes × 4 durées.
function* profiles() {
  for (const goal of GOALS) for (const level of LEVELS) for (const [gear, g] of Object.entries(GEAR))
    for (const days of DAYS) for (const duration of DURATIONS) {
      yield { tag: `${goal}, niveau ${level}, ${gear}, ${days} j, ${duration} min`, gear, profile: { goal, level, ...g, days, duration } };
    }
}

const ids = program => program.sessions.map(s => s.items.map(it => it.exId));

test('programme : le bon nombre de séances, au moins 3 exercices chacune, pour toutes les réponses', () => {
  let n = 0;
  for (const { tag, gear, profile } of profiles()) {
    const program = generateProgram(profile, EXERCISES);
    n++;
    assert.equal(program.sessions.length, profile.days, `${tag} : nombre de séances`);
    assert.equal(new Set(program.sessions.map(s => s.id)).size, profile.days, `${tag} : séances toutes différentes`);
    for (const s of program.sessions) {
      const where = `${tag}, ${s.id}`;
      assert.deepEqual(s.name, SESSION_NAMES[s.kind], `${where} : nom`);
      assert.ok(s.name.fr && s.name.en, `${where} : nom dans les deux langues`);
      assert.ok(s.items.length >= 3, `${where} : au moins 3 exercices (trouvé ${s.items.length})`);
      assert.ok(s.items.length <= COUNT[profile.duration], `${where} : pas plus de ${COUNT[profile.duration]} exercices`);
      // Avec le matériel d'une salle ou de la maison, aucune case ne reste vide.
      if (gear === 'gym' || gear === 'home') assert.equal(s.items.length, COUNT[profile.duration], `${where} : séance complète`);
    }
  }
  assert.equal(n, 960);
});

test('programme : jamais deux fois le même exercice dans une séance', () => {
  for (const { tag, profile } of profiles()) {
    for (const seed of [0, 1, 7]) {
      for (const s of generateProgram(profile, EXERCISES, seed).sessions) {
        const list = s.items.map(it => it.exId);
        assert.equal(new Set(list).size, list.length, `${tag}, ${s.id}, graine ${seed} : doublon dans ${list.join(', ')}`);
      }
    }
  }
});

test('programme : uniquement des exercices du catalogue, faisables avec le matériel déclaré', () => {
  for (const { tag, gear, profile } of profiles()) {
    for (const seed of [0, 3]) {
      for (const s of generateProgram(profile, EXERCISES, seed).sessions) {
        for (const it of s.items) {
          const ex = EX.get(it.exId);
          const where = `${tag}, ${s.id}, ${it.exId}`;
          assert.ok(ex, `${where} : exercice inconnu`);
          for (const q of ex.equipment) assert.ok(profile.equipment.includes(q), `${where} : demande « ${q} » que la personne n'a pas`);
          if (gear === 'none') assert.equal(ex.equipment.length, 0, `${where} : sans matériel, tout se fait au poids du corps`);
          // Au pire un cran au-dessus du niveau déclaré, quand rien d'autre ne remplit la case.
          assert.ok(ex.level <= profile.level + 1, `${where} : niveau ${ex.level} pour un profil de niveau ${profile.level}`);
          assert.notEqual(ex.pattern, 'accessory', `${where} : un complément n'est jamais choisi d'office`);
          assert.ok(typeof it.slot === 'string' && it.slot.length > 0, `${where} : case d'origine`);
        }
      }
    }
  }
});

test('programme : séries, répétitions et repos plausibles', () => {
  for (const { tag, profile } of profiles()) {
    for (const s of generateProgram(profile, EXERCISES).sessions) {
      for (const it of s.items) {
        const where = `${tag}, ${s.id}, ${it.exId}`;
        assert.ok(Number.isInteger(it.sets) && it.sets >= 1 && it.sets <= 6, `${where} : ${it.sets} séries`);
        assert.ok(Number.isInteger(it.repMin) && it.repMin >= 1, `${where} : répétitions min ${it.repMin}`);
        assert.ok(Number.isInteger(it.repMax) && it.repMin <= it.repMax, `${where} : fourchette ${it.repMin}–${it.repMax}`);
        assert.ok(it.repMax <= (EX.get(it.exId).unit === 'time' ? 120 : 30), `${where} : maximum ${it.repMax}`);
        assert.ok(it.rest > 0 && it.rest <= 300, `${where} : repos ${it.rest} s`);
      }
    }
  }
});

test('programme : l\'objectif règle les séries, les répétitions et le repos', () => {
  const lift = { kind: 'compound', unit: 'weight' };
  const main = goal => prescribe(lift, 'main', normalizeProfile({ goal, level: 2 }));
  // Force : lourd et long. Perte de poids : séries longues, repos courts.
  assert.ok(main('strength').repMax < main('muscle').repMax && main('muscle').repMax < main('fatloss').repMax);
  assert.ok(main('strength').rest > main('muscle').rest && main('muscle').rest > main('fatloss').rest);
  // Un débutant ne fait pas plus de 3 séries sur un gros exercice ; un avancé en fait une de plus.
  for (const goal of GOALS) {
    const [l1, l2, l3] = LEVELS.map(level => prescribe(lift, 'main', normalizeProfile({ goal, level })).sets);
    assert.ok(l1 <= 3, `${goal} : ${l1} séries au niveau 1`);
    assert.equal(l3, l2 + 1, `${goal} : une série de plus au niveau 3`);
  }
  // Au poids du corps la fourchette s'élargit ; à la durée on compte des secondes.
  const body = prescribe({ kind: 'compound', unit: 'bodyweight' }, 'main', normalizeProfile({ goal: 'strength' }));
  assert.ok(body.repMax - body.repMin >= 6 && body.rest <= 90);
  const hold = prescribe({ kind: 'isolation', unit: 'time' }, 'core', normalizeProfile({ goal: 'muscle', level: 1 }));
  assert.deepEqual({ repMin: hold.repMin, repMax: hold.repMax }, { repMin: 20, repMax: 40 });
});

test('programme : la perte de poids finit par du cardio, les autres objectifs n\'en mettent pas', () => {
  for (const { tag, profile } of profiles()) {
    for (const s of generateProgram(profile, EXERCISES).sessions) {
      const patterns = s.items.map(it => EX.get(it.exId).pattern);
      if (profile.goal === 'fatloss') {
        assert.equal(patterns[patterns.length - 1], 'cardio', `${tag}, ${s.id} : final cardio`);
        assert.equal(patterns.filter(p => p === 'cardio').length, 1, `${tag}, ${s.id} : un seul exercice de cardio`);
      } else {
        assert.ok(!patterns.includes('cardio'), `${tag}, ${s.id} : pas de cardio`);
      }
    }
  }
});

test('programme : mêmes réponses et même graine, même programme', () => {
  const before = JSON.stringify(EXERCISES);
  for (const { tag, profile } of profiles()) {
    const frozen = JSON.stringify(profile);
    for (const seed of [0, 4]) {
      assert.deepEqual(generateProgram(profile, EXERCISES, seed), generateProgram(profile, EXERCISES, seed), `${tag}, graine ${seed}`);
    }
    assert.equal(JSON.stringify(profile), frozen, `${tag} : les réponses ne sont pas modifiées`);
  }
  assert.equal(JSON.stringify(EXERCISES), before, 'le catalogue n\'est pas modifié');
  // La graine et les réponses remises en ordre accompagnent le programme.
  const p = generateProgram({ goal: 'strength', days: 4 }, EXERCISES, 5);
  assert.equal(p.seed, 5);
  assert.deepEqual(p.profile, normalizeProfile({ goal: 'strength', days: 4 }));
  assert.equal(generateProgram(undefined, EXERCISES).seed, 0);
});

test('programme : une autre graine propose d\'autres exercices, dans les mêmes séances', () => {
  // Premier appui sur « Autres exercices » avec les réponses par défaut : quelque chose doit changer.
  assert.notDeepEqual(ids(generateProgram(DEFAULT_PROFILE, EXERCISES, 1)), ids(generateProgram(DEFAULT_PROFILE, EXERCISES, 0)));
  // En salle le choix est large : sur cinq graines, la plupart donnent un autre programme.
  for (const goal of GOALS) for (const level of LEVELS) for (const days of DAYS) for (const duration of DURATIONS) {
    const profile = { goal, level, ...GEAR.gym, days, duration };
    const tag = `${goal}, niveau ${level}, ${days} j, ${duration} min`;
    const base = generateProgram(profile, EXERCISES, 0);
    let changed = 0;
    for (const seed of [1, 2, 3, 4, 5]) {
      const other = generateProgram(profile, EXERCISES, seed);
      if (JSON.stringify(ids(other)) !== JSON.stringify(ids(base))) changed++;
      // Mêmes séances, mêmes cases, mêmes séries : seuls les exercices tournent.
      assert.deepEqual(other.sessions.map(s => s.id), base.sessions.map(s => s.id), `${tag}, graine ${seed} : mêmes séances`);
      assert.deepEqual(other.sessions.map(s => s.items.map(it => it.slot)), base.sessions.map(s => s.items.map(it => it.slot)), `${tag}, graine ${seed} : mêmes cases`);
    }
    assert.ok(changed >= 3, `${tag} : ${changed} graine(s) sur 5 changent le programme`);
  }
});

test('programme : une durée plus longue ne raccourcit jamais une séance', () => {
  for (const goal of GOALS) for (const level of LEVELS) for (const [gear, g] of Object.entries(GEAR)) for (const days of DAYS) {
    let prev = null;
    for (const duration of DURATIONS) {
      const cur = generateProgram({ goal, level, ...g, days, duration }, EXERCISES).sessions
        .map(s => ({ count: s.items.length, minutes: estimateMinutes(s.items) }));
      if (prev) {
        cur.forEach((c, i) => {
          const where = `${goal}, niveau ${level}, ${gear}, ${days} j, séance ${i + 1}, ${duration} min`;
          assert.ok(c.count >= prev[i].count, `${where} : ${c.count} exercices contre ${prev[i].count} pour la durée d'avant`);
          assert.ok(c.minutes >= prev[i].minutes, `${where} : ${c.minutes} min contre ${prev[i].minutes}`);
        });
      }
      prev = cur;
    }
  }
});

test('normalizeProfile : remet d\'aplomb des réponses abîmées', () => {
  const def = { goal: 'muscle', level: 1, place: 'gym', equipment: [...PLACES.gym.equipment], days: 3, duration: 60, focus: null };
  assert.deepEqual(normalizeProfile(), def);
  assert.deepEqual(normalizeProfile({}), def);
  assert.deepEqual(normalizeProfile(null), def, 'un profil absent (premier lancement, sauvegarde incomplète) donne les réponses par défaut');
  assert.deepEqual(normalizeProfile(DEFAULT_PROFILE), def);
  assert.deepEqual(normalizeProfile({ goal: 'x', level: 9, place: 'lune', equipment: 'haltères', days: 'beaucoup', duration: 50, focus: '' }), def);

  // Des réponses valables ne bougent pas.
  const ok = { goal: 'fatloss', level: 3, place: 'street', equipment: ['pullup_bar'], days: 5, duration: 45, focus: 'lats' };
  assert.deepEqual(normalizeProfile(ok), ok);

  // Nombre de jours : toujours un entier entre 2 et 6.
  const days = v => normalizeProfile({ days: v }).days;
  assert.deepEqual([1, 2, 6, 7, 99, -3, 2.4, 4.6, '5'].map(days), [2, 2, 6, 6, 6, 2, 2, 5, 5]);
  for (const v of [0, NaN, null, undefined, 'x', {}]) assert.equal(days(v), 3, `jours = ${String(v)}`);

  for (const v of [0, 4, '2', null, 1.5]) assert.equal(normalizeProfile({ level: v }).level, 1, `niveau = ${String(v)}`);
  for (const v of [0, 31, 90, '45', null]) assert.equal(normalizeProfile({ duration: v }).duration, 60, `durée = ${String(v)}`);
  for (const d of DURATIONS) assert.equal(normalizeProfile({ duration: d }).duration, d);

  // Matériel : sans liste, celui du lieu ; une liste vide reste vide (poids du corps) ; pas de doublon.
  assert.deepEqual(normalizeProfile({ place: 'home' }).equipment, PLACES.home.equipment);
  assert.deepEqual(normalizeProfile({ place: 'street', equipment: null }).equipment, PLACES.street.equipment);
  assert.deepEqual(normalizeProfile({ place: 'gym', equipment: [] }).equipment, []);
  assert.deepEqual(normalizeProfile({ equipment: ['band', 'band', 'bench'] }).equipment, ['band', 'bench']);
  // Le résultat est une copie : le modifier ne touche ni les réponses reçues ni les listes de référence.
  const given = ['dumbbell'];
  const out = normalizeProfile({ place: 'home', equipment: given });
  out.equipment.push('barbell');
  assert.deepEqual(given, ['dumbbell']);
  normalizeProfile({ place: 'gym' }).equipment.push('x');
  assert.ok(!PLACES.gym.equipment.includes('x'));

  // Accent : un muscle connu ou rien.
  for (const m of MUSCLE_IDS) assert.equal(normalizeProfile({ focus: m }).focus, m);
  for (const v of ['mollet gauche', 'toString', 42, undefined]) assert.equal(normalizeProfile({ focus: v }).focus, null, `accent = ${String(v)}`);

  // Des réponses abîmées donnent quand même un programme entier.
  const program = generateProgram({ goal: null, level: 'expert', place: 42, equipment: {}, days: 1e9, duration: -1 }, EXERCISES);
  assert.equal(program.sessions.length, 6);
  for (const s of program.sessions) assert.equal(s.items.length, 6);
});

test('usable : le matériel est une limite stricte, le niveau peut être dépassé d\'un cran sur demande', () => {
  const profile = normalizeProfile({ level: 1, place: 'home' });
  const press = EX.get('bench_press');   // barre + banc, niveau 2
  assert.ok(!usable(press, profile) && !usable(press, profile, 1), 'sans barre, pas de développé à la barre');
  const withBar = { ...profile, equipment: ['barbell', 'bench'] };
  assert.ok(!usable(press, withBar), 'niveau 2 refusé à un débutant');
  assert.ok(usable(press, withBar, 1), 'niveau 2 accepté avec un cran de marge');
  assert.ok(usable(EX.get('push_up'), { ...profile, equipment: [] }), 'un exercice sans matériel est toujours faisable');
});

test('alternatives : jamais l\'exercice lui-même ni un exercice exclu, toujours faisables', () => {
  for (const [gear, g] of Object.entries(GEAR)) for (const level of LEVELS) {
    const profile = { goal: 'muscle', level, ...g, days: 3, duration: 60 };
    for (const ex of EXERCISES) {
      const where = `${gear}, niveau ${level}, ${ex.id}`;
      const all = alternatives(ex.id, profile, EXERCISES);
      assert.ok(!all.some(a => a.id === ex.id), `${where} : se propose lui-même`);
      assert.equal(new Set(all.map(a => a.id)).size, all.length, `${where} : doublon`);
      for (const a of all) {
        assert.ok(a.equipment.every(q => profile.equipment.includes(q)), `${where} : ${a.id} demande du matériel absent`);
        assert.ok(a.level <= level + 1, `${where} : ${a.id} est de niveau ${a.level}`);
        assert.ok(a.pattern === ex.pattern || a.primary.some(m => ex.primary.includes(m)), `${where} : ${a.id} ne travaille pas la même chose`);
      }
      // La même famille d'abord, les familles voisines ensuite.
      const firstOther = all.findIndex(a => a.pattern !== ex.pattern);
      if (firstOther >= 0) assert.ok(all.slice(firstOther).every(a => a.pattern !== ex.pattern), `${where} : même famille en tête`);
      // Ce qui est exclu (les autres exercices de la séance) ne revient pas.
      const exclude = all.slice(0, 3).map(a => a.id);
      const rest = alternatives(ex.id, profile, EXERCISES, exclude);
      assert.ok(!rest.some(a => exclude.includes(a.id) || a.id === ex.id), `${where} : un exercice exclu est proposé`);
      assert.deepEqual(rest.map(a => a.id), all.map(a => a.id).filter(id => !exclude.includes(id)), `${where} : le reste de la liste ne change pas`);
    }
  }
  assert.deepEqual(alternatives('exercice_inconnu', DEFAULT_PROFILE, EXERCISES), []);
});

test('alternatives : chaque exercice d\'un programme en salle peut être remplacé', () => {
  for (const goal of GOALS) for (const level of LEVELS) for (const days of DAYS) {
    const profile = { goal, level, ...GEAR.gym, days, duration: 75 };
    for (const s of generateProgram(profile, EXERCISES).sessions) {
      const others = s.items.map(it => it.exId);
      for (const it of s.items) {
        const alt = alternatives(it.exId, profile, EXERCISES, others);
        assert.ok(alt.length >= 1, `${goal}, niveau ${level}, ${days} j, ${s.id} : rien pour remplacer ${it.exId}`);
        assert.ok(!alt.some(a => others.includes(a.id)), `${s.id} : propose un exercice déjà dans la séance`);
      }
    }
  }
});

test('estimateMinutes : la durée grandit avec le nombre d\'exercices, de séries et le repos', () => {
  assert.equal(estimateMinutes([]), 5, 'séance vide : l\'échauffement seul');
  const item = { sets: 3, repMin: 8, repMax: 12, rest: 90 };
  let prev = estimateMinutes([]);
  for (let n = 1; n <= 10; n++) {
    const cur = estimateMinutes(Array.from({ length: n }, () => item));
    assert.ok(cur > prev, `${n} exercices : ${cur} min contre ${prev}`);
    assert.equal(cur % 5, 0, 'arrondi à 5 minutes');
    prev = cur;
  }
  const four = change => Array.from({ length: 4 }, () => ({ ...item, ...change }));
  assert.ok(estimateMinutes(four({ sets: 5 })) > estimateMinutes(four()), 'plus de séries');
  assert.ok(estimateMinutes(four({ rest: 180 })) > estimateMinutes(four()), 'plus de repos');
  // Sur de vraies séances : retirer des exercices ne rallonge jamais.
  for (const { tag, profile } of profiles()) {
    for (const s of generateProgram(profile, EXERCISES).sessions) {
      const full = estimateMinutes(s.items);
      assert.ok(full >= 15 && full <= 120, `${tag}, ${s.id} : ${full} min`);
      for (let k = 0; k < s.items.length; k++) {
        assert.ok(estimateMinutes(s.items.slice(0, k)) <= estimateMinutes(s.items.slice(0, k + 1)), `${tag}, ${s.id}`);
      }
      assert.ok(estimateMinutes(s.items.slice(0, 1)) < full, `${tag}, ${s.id} : un exercice dure moins que la séance`);
    }
  }
});

test('sessionMuscles : du muscle le plus sollicité au moins sollicité', () => {
  const items = [{ exId: 'bench_press', sets: 4 }, { exId: 'lateral_raise', sets: 2 }, { exId: 'inconnu', sets: 9 }];
  const list = sessionMuscles(items, EX);
  assert.deepEqual(list[0], { muscle: 'chest', load: 4 });
  const load = Object.fromEntries(list.map(x => [x.muscle, x.load]));
  // Épaules : secondaires au développé (4 × 0,4), principales aux élévations (2).
  assert.ok(Math.abs(load.shoulders - 3.6) < 1e-9);
  assert.ok(Math.abs(load.triceps - 1.6) < 1e-9);
  for (let i = 1; i < list.length; i++) assert.ok(list[i - 1].load >= list[i].load);
  for (const x of list) assert.ok(MUSCLE_IDS.includes(x.muscle));
  assert.deepEqual(sessionMuscles([], EX), []);
});

test('prescribeFor : un exercice ajouté à la main reçoit des séries cohérentes', () => {
  for (const ex of EXERCISES) for (const goal of GOALS) for (const level of LEVELS) {
    const p = prescribeFor(ex, { goal, level });
    const where = `${ex.id}, ${goal}, niveau ${level}`;
    assert.deepEqual(Object.keys(p).sort(), ['repMax', 'repMin', 'rest', 'sets'], where);
    assert.ok(Number.isInteger(p.sets) && p.sets >= 1 && p.sets <= 6, `${where} : ${p.sets} séries`);
    assert.ok(p.repMin >= 1 && p.repMin <= p.repMax, `${where} : fourchette ${p.repMin}–${p.repMax}`);
    assert.ok(p.rest > 0 && p.rest <= 300, `${where} : repos ${p.rest}`);
  }
});

test('accent sur un muscle : plus de travail pour lui, sans doublon ni matériel manquant', () => {
  const setsOn = (program, m) => program.sessions.flatMap(s => s.items)
    .filter(it => EX.get(it.exId).primary.includes(m)).reduce((a, it) => a + it.sets, 0);
  for (const [gear, g] of Object.entries(GEAR)) for (const level of LEVELS) for (const days of DAYS) for (const goal of GOALS) {
    for (const focus of MUSCLE_IDS) {
      const profile = { goal, level, ...g, days, duration: 60 };
      const tag = `${goal}, niveau ${level}, ${gear}, ${days} j, accent ${focus}`;
      const plain = generateProgram(profile, EXERCISES);
      const program = generateProgram({ ...profile, focus }, EXERCISES);
      assert.equal(program.profile.focus, focus);
      assert.deepEqual(program.sessions.map(s => s.id), plain.sessions.map(s => s.id), `${tag} : mêmes séances`);
      const extras = [];
      program.sessions.forEach((s, i) => {
        const list = s.items.map(it => it.exId);
        assert.equal(new Set(list).size, list.length, `${tag}, ${s.id} : doublon`);
        // Rien n'est retiré : la séance de base est toujours là, dans le même ordre.
        assert.deepEqual(s.items.filter(it => !it.focus).map(it => it.exId), plain.sessions[i].items.map(it => it.exId), `${tag}, ${s.id}`);
        s.items.forEach((it, k) => {
          const ex = EX.get(it.exId);
          assert.ok(ex.equipment.every(q => profile.equipment.includes(q)), `${tag}, ${s.id} : ${it.exId} demande du matériel absent`);
          assert.ok(it.sets >= 1 && it.sets <= 6 && it.repMin <= it.repMax && it.rest > 0, `${tag}, ${s.id}, ${it.exId}`);
          if (!it.focus) return;
          extras.push(it);
          assert.ok(ex.primary.includes(focus), `${tag} : l'exercice ajouté (${it.exId}) ne cible pas le muscle`);
          assert.ok(ex.level <= level, `${tag} : l'exercice ajouté est au-dessus du niveau`);
          // Placé avant le gainage ou le cardio de fin de séance.
          assert.ok(s.items.slice(k + 1).every(x => ['core', 'core_side', 'cardio'].includes(x.slot)), `${tag}, ${s.id} : place de l'exercice ajouté`);
        });
      });
      assert.ok(extras.length <= 2, `${tag} : ${extras.length} exercices ajoutés`);
      assert.ok(setsOn(program, focus) >= setsOn(plain, focus), `${tag} : moins de séries qu'avant`);
      // En salle, tout muscle a de quoi faire : l'accent se voit toujours.
      if (gear === 'gym') {
        assert.ok(extras.length >= 1, `${tag} : aucun exercice ajouté`);
        assert.ok(setsOn(program, focus) > setsOn(plain, focus), `${tag} : pas de série en plus`);
      }
    }
  }
});
