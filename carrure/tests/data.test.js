// Les données embarquées tiennent debout : chaque exercice est complet, traduit, et le catalogue
// permet de composer une séance quel que soit le matériel.
import test from 'node:test';
import assert from 'node:assert/strict';
import { MUSCLE_IDS, EQUIPMENT_IDS, PATTERN_IDS, UNITS, PLACES } from '../public/js/data/schema.js';
import { EXERCISES } from '../public/js/data/exercises.js';
import { MEALS } from '../public/js/data/meals.js';

const LANGS = ['fr', 'en'];

test('exercices : fiches complètes et cohérentes', () => {
  assert.ok(EXERCISES.length >= 100, `au moins 100 exercices (trouvé ${EXERCISES.length})`);
  const ids = new Set();
  for (const ex of EXERCISES) {
    const where = `exercice ${ex.id}`;
    assert.match(ex.id, /^[a-z][a-z0-9_]*$/, where);
    assert.ok(!ids.has(ex.id), `${where} : identifiant en double`);
    ids.add(ex.id);
    for (const l of LANGS) {
      assert.ok(ex.name?.[l]?.length >= 3, `${where} : nom ${l}`);
      assert.ok(Array.isArray(ex.steps?.[l]) && ex.steps[l].length >= 2 && ex.steps[l].length <= 4, `${where} : 2 à 4 étapes ${l}`);
      for (const s of ex.steps[l]) assert.ok(s.length >= 12 && s.length <= 170, `${where} : étape ${l} trop courte ou trop longue (${s.length})`);
      assert.ok(ex.tip?.[l]?.length >= 12 && ex.tip[l].length <= 170, `${where} : conseil ${l}`);
    }
    assert.equal(ex.steps.fr.length, ex.steps.en.length, `${where} : même nombre d'étapes dans les deux langues`);
    assert.ok(ex.primary.length >= 1 && ex.primary.length <= 2, `${where} : 1 ou 2 muscles principaux`);
    for (const m of [...ex.primary, ...ex.secondary]) assert.ok(MUSCLE_IDS.includes(m), `${where} : muscle inconnu ${m}`);
    assert.equal(new Set([...ex.primary, ...ex.secondary]).size, ex.primary.length + ex.secondary.length, `${where} : muscle cité deux fois`);
    for (const e of ex.equipment) assert.ok(EQUIPMENT_IDS.includes(e), `${where} : matériel inconnu ${e}`);
    assert.ok(PATTERN_IDS.includes(ex.pattern), `${where} : famille inconnue ${ex.pattern}`);
    assert.ok(['compound', 'isolation'].includes(ex.kind), `${where} : kind`);
    assert.ok([1, 2, 3].includes(ex.level), `${where} : level`);
    assert.ok([1, 2, 3].includes(ex.rank), `${where} : rank`);
    assert.ok(UNITS.includes(ex.unit), `${where} : unit`);
    if (ex.unit === 'weight') assert.ok(ex.equipment.length > 0, `${where} : une charge suppose du matériel`);
  }
});

test('exercices : noms uniques dans chaque langue', () => {
  for (const l of LANGS) {
    const seen = new Map();
    for (const ex of EXERCISES) {
      const k = ex.name[l].toLowerCase();
      assert.ok(!seen.has(k), `nom ${l} en double : « ${ex.name[l]} » (${ex.id} et ${seen.get(k)})`);
      seen.set(k, ex.id);
    }
  }
});

test('exercices : chaque muscle a de quoi travailler, partout', () => {
  for (const m of MUSCLE_IDS) {
    const n = EXERCISES.filter(e => e.primary.includes(m)).length;
    assert.ok(n >= 3, `muscle ${m} : au moins 3 exercices principaux (trouvé ${n})`);
  }
  // Sans aucun matériel, on doit quand même pouvoir remplir les grandes familles.
  const bare = EXERCISES.filter(e => e.equipment.length === 0);
  for (const p of ['push_h', 'push_v', 'pull_h', 'squat', 'hinge', 'lunge', 'glute', 'calf', 'core', 'core_side', 'cardio', 'back_ext']) {
    const n = bare.filter(e => e.pattern === p).length;
    assert.ok(n >= 2, `sans matériel, famille ${p} : au moins 2 exercices (trouvé ${n})`);
  }
  // Un débutant doit avoir un exercice de niveau 1 dans chaque famille, pour chaque lieu.
  for (const [place, def] of Object.entries(PLACES)) {
    const ok = EXERCISES.filter(e => e.level === 1 && e.equipment.every(q => def.equipment.includes(q)));
    for (const p of ['push_h', 'pull_h', 'squat', 'hinge', 'lunge', 'core']) {
      assert.ok(ok.some(e => e.pattern === p), `${place} : pas d'exercice débutant pour ${p}`);
    }
  }
  for (const p of PATTERN_IDS) {
    const all = EXERCISES.filter(e => e.pattern === p);
    assert.ok(all.length >= 3, `famille ${p} : au moins 3 exercices (trouvé ${all.length})`);
    if (p !== 'accessory') assert.ok(all.some(e => e.rank === 1), `famille ${p} : aucun exercice de base (rank 1)`);
  }
});

test('repas : fiches complètes, calories cohérentes avec les macros', () => {
  assert.ok(MEALS.length >= 24, `au moins 24 repas (trouvé ${MEALS.length})`);
  const ids = new Set();
  const slots = { breakfast: 0, lunch: 0, dinner: 0, snack: 0 };
  for (const m of MEALS) {
    const where = `repas ${m.id}`;
    assert.match(m.id, /^[a-z][a-z0-9_]*$/, where);
    assert.ok(!ids.has(m.id), `${where} : identifiant en double`);
    ids.add(m.id);
    assert.ok(m.slots.length >= 1, `${where} : au moins un moment`);
    for (const s of m.slots) { assert.ok(s in slots, `${where} : moment inconnu ${s}`); slots[s]++; }
    for (const l of LANGS) {
      assert.ok(m.name?.[l]?.length >= 3, `${where} : nom ${l}`);
      assert.ok(Array.isArray(m.steps?.[l]) && m.steps[l].length >= 2 && m.steps[l].length <= 5, `${where} : 2 à 5 étapes ${l}`);
    }
    assert.ok(m.minutes > 0 && m.minutes <= 60, `${where} : minutes`);
    assert.ok(m.ingredients.length >= 2, `${where} : ingrédients`);
    for (const i of m.ingredients) {
      for (const l of LANGS) assert.ok(i.name?.[l]?.length >= 2, `${where} : ingrédient ${l}`);
      assert.ok(i.qty > 0, `${where} : quantité`);
      assert.ok(['g', 'ml', 'pc', 'cs', 'cc'].includes(i.unit), `${where} : unité ${i.unit}`);
      assert.ok(['produce', 'protein', 'dairy', 'grocery', 'frozen'].includes(i.aisle), `${where} : rayon ${i.aisle}`);
    }
    const { kcal, protein, carbs, fat } = m;
    for (const v of [kcal, protein, carbs, fat]) assert.ok(Number.isFinite(v) && v >= 0, `${where} : macros`);
    const computed = protein * 4 + carbs * 4 + fat * 9;
    assert.ok(Math.abs(computed - kcal) / kcal < 0.08, `${where} : ${kcal} kcal annoncées, ${Math.round(computed)} d'après les macros`);
    assert.ok(typeof m.veg === 'boolean', `${where} : veg`);
  }
  for (const [s, n] of Object.entries(slots)) assert.ok(n >= 5, `moment ${s} : au moins 5 repas (trouvé ${n})`);
  assert.ok(MEALS.filter(m => m.veg).length >= 8, 'au moins 8 repas végétariens');
});
