// La nutrition : des besoins plausibles, un menu qui respecte les préférences et les calories du jour,
// une liste de courses où chaque ingrédient n'apparaît qu'une fois.
import test from 'node:test';
import assert from 'node:assert/strict';
import { MEALS } from '../public/js/data/meals.js';
import { SLOTS, hasBody, targets, planDay, totals, scaleQty, shoppingList } from '../public/js/core/nutrition.js';

const MEAL = new Map(MEALS.map(m => [m.id, m]));
const GOALS = ['muscle', 'strength', 'fatloss', 'fitness'];

// Des personnes ordinaires, de gabarits variés.
const BODIES = [
  { sex: 'f', age: 28, height: 165, weight: 58 },
  { sex: 'm', age: 35, height: 180, weight: 78 },
  { sex: null, age: 45, height: 172, weight: 68 },
  { sex: 'f', age: 52, height: 160, weight: 85 },
  { sex: 'm', age: 24, height: 185, weight: 95 },
  { sex: 'm', age: 61, height: 170, weight: 70 }
];
const tag = b => `${b.sex ?? 'non précisé'}, ${b.age} ans, ${b.height} cm, ${b.weight} kg`;

test('targets : rien tant que l\'âge, la taille ou le poids manquent', () => {
  assert.equal(hasBody({ sex: 'f', age: 30, height: 165, weight: 60 }), true);
  assert.equal(hasBody({ age: 30, height: 165, weight: 60 }), true, 'le sexe est facultatif');
  for (const body of [null, undefined, {}, { sex: 'm', age: null, height: null, weight: null },
    { age: 30, height: 165 }, { age: 30, weight: 60 }, { height: 165, weight: 60 }, { age: 0, height: 165, weight: 60 }, { age: 30, height: 165, weight: -5 }]) {
    assert.equal(hasBody(body), false, JSON.stringify(body));
    assert.equal(targets(body, { goal: 'muscle', days: 3 }), null, JSON.stringify(body));
  }
});

test('targets : la formule de Mifflin-St Jeor, au chiffre près', () => {
  // Homme, 80 kg, 180 cm, 30 ans : 10 × 80 + 6,25 × 180 − 5 × 30 + 5 = 1780 kcal au repos.
  const man = targets({ sex: 'm', age: 30, height: 180, weight: 80 }, { goal: 'fitness', days: 3 });
  assert.equal(man.bmr, 1780);
  assert.equal(man.maintenance, 2670, '3 séances par semaine : × 1,5');
  assert.equal(man.kcal, 2670, 'rester en forme : on mange son entretien');
  assert.equal(man.protein, 128, '1,6 g par kilo');
  // Femme, mêmes mesures : 166 kcal de moins au repos.
  assert.equal(targets({ sex: 'f', age: 30, height: 180, weight: 80 }, { goal: 'fitness', days: 3 }).bmr, 1614);
  // Sexe non précisé : entre les deux.
  assert.equal(targets({ sex: null, age: 30, height: 180, weight: 80 }, { goal: 'fitness', days: 3 }).bmr, 1697);
  // Sans programme : entretien pour trois séances.
  assert.deepEqual(targets({ sex: 'm', age: 30, height: 180, weight: 80 }), man);
});

test('targets : des besoins positifs et plausibles pour tout le monde', () => {
  for (const body of BODIES) for (const goal of GOALS) for (const days of [2, 3, 4, 5, 6]) {
    const t = targets(body, { goal, days });
    const where = `${tag(body)}, ${goal}, ${days} j`;
    for (const k of ['kcal', 'protein', 'carbs', 'fat', 'maintenance', 'bmr']) {
      assert.ok(Number.isFinite(t[k]) && t[k] > 0, `${where} : ${k} = ${t[k]}`);
    }
    assert.ok(t.bmr >= 1000 && t.bmr <= 2500, `${where} : repos ${t.bmr} kcal`);
    assert.ok(t.maintenance > t.bmr * 1.3 && t.maintenance < t.bmr * 1.7, `${where} : entretien ${t.maintenance} kcal`);
    assert.ok(t.kcal >= 1200 && t.kcal <= 4500, `${where} : ${t.kcal} kcal`);
    assert.equal(t.kcal % 10, 0, `${where} : arrondi à la dizaine`);
    // Garde-fou : jamais sous la dépense au repos, même en perte de poids.
    assert.ok(t.kcal >= t.bmr, `${where} : ${t.kcal} kcal pour ${t.bmr} au repos`);
    // Protéines : 1,6 à 2 g par kilo, pas un régime d'ascète ni de culturiste.
    const perKg = t.protein / body.weight;
    assert.ok(perKg >= 1.55 && perKg <= 2.05, `${where} : ${perKg.toFixed(2)} g de protéines par kilo`);
    assert.ok(t.fat >= body.weight * 0.85, `${where} : assez de lipides`);
    // Les trois macros redonnent les calories (aux arrondis près).
    const sum = t.protein * 4 + t.carbs * 4 + t.fat * 9;
    assert.ok(Math.abs(sum - t.kcal) <= 15, `${where} : ${sum} kcal d'après les macros, ${t.kcal} annoncées`);
  }
});

test('targets : l\'objectif et le rythme déplacent les calories dans le bon sens', () => {
  for (const body of BODIES) {
    const kcal = (goal, days = 3) => targets(body, { goal, days }).kcal;
    assert.ok(kcal('fatloss') < kcal('fitness'), `${tag(body)} : perte de poids sous l'entretien`);
    assert.ok(kcal('fitness') < kcal('strength'), `${tag(body)} : force au-dessus de l'entretien`);
    assert.ok(kcal('strength') < kcal('muscle'), `${tag(body)} : prise de muscle au-dessus de la force`);
    assert.ok(kcal('fatloss') < kcal('muscle') - 300, `${tag(body)} : un vrai écart entre perdre et prendre`);
    assert.equal(kcal('fitness'), targets(body, { goal: 'fitness', days: 3 }).maintenance);
    // Le déficit reste raisonnable : au plus 20 % sous l'entretien.
    assert.ok(kcal('fatloss') >= targets(body, { goal: 'fatloss', days: 3 }).maintenance * 0.8 - 10);
    // Plus de séances : jamais moins de calories.
    for (const goal of GOALS) {
      for (let d = 2; d < 6; d++) assert.ok(kcal(goal, d + 1) >= kcal(goal, d), `${tag(body)}, ${goal} : ${d + 1} séances contre ${d}`);
      assert.ok(kcal(goal, 6) > kcal(goal, 2));
    }
    // Plus de protéines par kilo en perte de poids qu'en entretien.
    assert.ok(targets(body, { goal: 'fatloss' }).protein > targets(body, { goal: 'fitness' }).protein);
  }
  // À mesures égales : un homme dépense plus qu'une femme ; plus lourd ou plus jeune, plus aussi.
  const base = { age: 40, height: 170, weight: 70 };
  const k = body => targets(body, { goal: 'fitness', days: 3 }).kcal;
  assert.ok(k({ ...base, sex: 'm' }) > k({ ...base, sex: null }) && k({ ...base, sex: null }) > k({ ...base, sex: 'f' }));
  assert.ok(k({ ...base, sex: 'f', weight: 80 }) > k({ ...base, sex: 'f' }));
  assert.ok(k({ ...base, sex: 'f', age: 25 }) > k({ ...base, sex: 'f' }));
  // Petit gabarit en perte de poids : le garde-fou tient (au moins 5 % au-dessus du repos).
  const small = targets({ sex: 'f', age: 60, height: 150, weight: 45 }, { goal: 'fatloss', days: 2 });
  assert.ok(small.kcal >= small.bmr * 1.05 - 5, `${small.kcal} kcal pour ${small.bmr} au repos`);
});

test('planDay : un repas par moment de la journée, sans doublon', () => {
  const target = targets(BODIES[1], { goal: 'muscle', days: 3 });
  for (let day = 0; day < 40; day++) for (const veg of [false, true]) {
    const plan = planDay(target, MEALS, day, { veg });
    const where = `jour ${day}${veg ? ', végétarien' : ''}`;
    assert.deepEqual(plan.map(p => p.slot), SLOTS, `${where} : petit-déjeuner, déjeuner, dîner, collation`);
    assert.equal(new Set(plan.map(p => p.mealId)).size, 4, `${where} : le même plat deux fois`);
    for (const p of plan) {
      const meal = MEAL.get(p.mealId);
      assert.ok(meal, `${where} : repas inconnu ${p.mealId}`);
      assert.ok(meal.slots.includes(p.slot), `${where} : ${p.mealId} n'est pas un plat pour « ${p.slot} »`);
      assert.ok(p.mult >= 0.5 && p.mult <= 2 && Number.isInteger(p.mult * 4), `${where} : portion × ${p.mult}`);
      assert.deepEqual(Object.keys(p).sort(), ['mealId', 'mult', 'slot']);
    }
  }
});

test('planDay : la préférence végétarienne est respectée, tous les jours', () => {
  assert.ok(MEALS.some(m => !m.veg), 'le catalogue contient de la viande ou du poisson');
  for (const body of BODIES) for (const goal of GOALS) {
    const target = targets(body, { goal, days: 4 });
    let meaty = 0;
    for (let day = 0; day < 60; day++) {
      for (const p of planDay(target, MEALS, day, { veg: true })) {
        assert.equal(MEAL.get(p.mealId).veg, true, `${tag(body)}, ${goal}, jour ${day} : ${p.mealId} n'est pas végétarien`);
      }
      if (planDay(target, MEALS, day, { veg: false }).some(p => !MEAL.get(p.mealId).veg)) meaty++;
      if (day === 0) assert.deepEqual(planDay(target, MEALS, day), planDay(target, MEALS, day, { veg: false }), 'sans préférence : tout le catalogue');
    }
    assert.ok(meaty > 0, 'sans la préférence, les plats non végétariens sont proposés');
  }
  // S'il n'existe aucun plat végétarien pour un moment de la journée, ce moment saute : on ne triche pas.
  const noVegSnack = MEALS.filter(m => !(m.veg && m.slots.includes('snack')));
  const plan = planDay({ kcal: 2200, protein: 110 }, noVegSnack, 0, { veg: true });
  assert.deepEqual(plan.map(p => p.slot), ['breakfast', 'lunch', 'dinner']);
});

test('planDay : mêmes réponses, même menu ; le menu tourne d\'un jour à l\'autre', () => {
  const target = targets(BODIES[0], { goal: 'fitness', days: 3 });
  const before = JSON.stringify(MEALS);
  const seen = new Set();
  let changes = 0;
  for (let day = 20000; day < 20030; day++) {
    const plan = planDay(target, MEALS, day, {});
    assert.deepEqual(planDay(target, MEALS, day, {}), plan, `jour ${day}`);
    const next = planDay(target, MEALS, day + 1, {});
    if (plan.some((p, i) => p.mealId !== next[i].mealId)) changes++;
    for (const p of plan) seen.add(p.mealId);
  }
  assert.equal(changes, 30, 'le menu change chaque jour');
  assert.ok(seen.size >= 16, `30 jours ne font tourner que ${seen.size} plats`);
  assert.equal(JSON.stringify(MEALS), before, 'le catalogue n\'est pas modifié');
});

test('planDay : le menu tombe près des calories du jour, quel que soit l\'objectif', () => {
  for (const body of BODIES) for (const goal of GOALS) for (const days of [3, 5]) for (const veg of [false, true]) {
    const target = targets(body, { goal, days });
    const where = `${tag(body)}, ${goal}, ${days} j${veg ? ', végétarien' : ''}`;
    let sum = 0;
    for (let day = 0; day < 14; day++) {
      const plan = planDay(target, MEALS, day, { veg });
      const t = totals(plan, MEAL);
      const gap = t.kcal / target.kcal - 1;
      // Un jour donné : à 20 % près (les portions vont par quarts, entre une demie et deux).
      assert.ok(gap <= 0.2, `${where}, jour ${day} : ${t.kcal} kcal pour un objectif de ${target.kcal} (+${Math.round(gap * 100)} %)`);
      assert.ok(gap >= -0.2, `${where}, jour ${day} : ${t.kcal} kcal pour un objectif de ${target.kcal} (${Math.round(gap * 100)} %)`);
      // Quand les protéines du menu sont sous l'objectif, ce n'est jamais faute d'avoir essayé :
      // soit les portions sont au maximum, soit en ajouter ferait dépasser les calories du jour.
      if (t.protein < target.protein * 0.92) {
        for (const slot of ['snack', 'lunch', 'dinner']) {
          const p = plan.find(x => x.slot === slot);
          assert.ok(p.mult === 2 || t.kcal + MEAL.get(p.mealId).kcal * 0.25 > target.kcal * 1.05,
            `${where}, jour ${day} : il restait de la place pour plus de ${p.mealId}`);
        }
      }
      sum += gap;
    }
    // Sur deux semaines, les écarts se compensent.
    assert.ok(Math.abs(sum / 14) <= 0.08, `${where} : ${Math.round((sum / 14) * 100)} % d'écart moyen sur 14 jours`);
  }
});

// Quatre repas d'essai taillés pour 2000 kcal : chaque portion tombe juste (× 1).
const lab = snackProtein => [
  { id: 'matin', slots: ['breakfast'], veg: true, kcal: 500, protein: 10, carbs: 70, fat: 20, ingredients: [] },
  { id: 'midi', slots: ['lunch'], veg: true, kcal: 700, protein: 20, carbs: 100, fat: 24, ingredients: [] },
  { id: 'soir', slots: ['dinner'], veg: true, kcal: 600, protein: 20, carbs: 85, fat: 20, ingredients: [] },
  { id: 'encas', slots: ['snack'], veg: true, kcal: 200, protein: snackProtein, carbs: 20, fat: 5, ingredients: [] }
];

test('planDay : les protéines ne passent jamais avant les calories', () => {
  const meals = lab(5);
  const byId = new Map(meals.map(m => [m.id, m]));
  // Protéines atteintes : les portions tombent juste, rien à ajouter.
  assert.deepEqual(planDay({ kcal: 2000, protein: 55 }, meals).map(p => p.mult), [1, 1, 1, 1]);
  // Objectif de protéines hors de portée avec ces plats : le menu ne double pas pour autant.
  const plan = planDay({ kcal: 2000, protein: 150 }, meals);
  const t = totals(plan, byId);
  assert.ok(t.kcal <= 2000 * 1.05, `${t.kcal} kcal proposées pour un objectif de 2000`);
  assert.deepEqual(plan.map(p => [p.mealId, p.mult]), [['matin', 1], ['midi', 1], ['soir', 1], ['encas', 1.5]],
    'seule la collation grossit, tant qu\'elle tient dans la marge de 5 %');
  // Même chose à tous les niveaux de calories : jamais plus de 5 % au-dessus de ce que donnent les portions de base.
  for (let kcal = 1200; kcal <= 3600; kcal += 100) {
    const base = totals(planDay({ kcal, protein: 0 }, meals), byId).kcal;
    const pushed = totals(planDay({ kcal, protein: 400 }, meals), byId).kcal;
    assert.ok(pushed <= Math.max(base, kcal * 1.05), `${kcal} kcal visées : ${pushed} kcal avec le rattrapage de protéines (${base} sans)`);
  }
});

test('planDay : quand il reste de la place, la collation puis les plats rattrapent les protéines', () => {
  // Collation riche en protéines : 80 g au départ pour 100 g visés (seuil : 92 g).
  const meals = lab(30);
  const byId = new Map(meals.map(m => [m.id, m]));
  const plan = planDay({ kcal: 2000, protein: 100 }, meals);
  assert.deepEqual(plan.map(p => [p.mealId, p.mult]), [['matin', 1], ['midi', 1], ['soir', 1], ['encas', 1.5]]);
  assert.ok(totals(plan, byId).protein >= 92);
  // Elle s'arrête dès que le compte y est.
  assert.equal(planDay({ kcal: 2000, protein: 90 }, meals).find(p => p.slot === 'snack').mult, 1.25);
  // Les portions de base sont réglées sur les calories : la part de chaque repas dans la journée.
  const big = planDay({ kcal: 3000, protein: 0 }, meals);
  assert.deepEqual(big.map(p => p.mult), [1.5, 1.5, 1.5, 1.5]);
  const tiny = planDay({ kcal: 800, protein: 0 }, meals);
  assert.deepEqual(tiny.map(p => p.mult), [0.5, 0.5, 0.5, 0.5], 'jamais moins d\'une demi-portion');
  assert.deepEqual(planDay({ kcal: 9000, protein: 0 }, meals).map(p => p.mult), [2, 2, 2, 2], 'jamais plus de deux portions');
});

test('totals : la somme des repas mangés et des ajouts libres', () => {
  const byId = new Map(lab(5).map(m => [m.id, m]));
  assert.deepEqual(totals([], byId), { kcal: 0, protein: 0, carbs: 0, fat: 0 });
  assert.deepEqual(totals([{ mealId: 'matin', mult: 1 }, { mealId: 'encas', mult: 1.5 }], byId), { kcal: 800, protein: 18, carbs: 100, fat: 28 });
  // Un repas retiré du catalogue ne casse rien ; les ajouts libres n'ont pas forcément toutes les valeurs.
  assert.deepEqual(totals([{ mealId: 'disparu', mult: 2 }, { mealId: 'midi', mult: 0.5 }], byId, [{ label: 'Yaourt', kcal: 95, protein: 9 }, { kcal: 40 }, {}]),
    { kcal: 485, protein: 19, carbs: 50, fat: 12 });
  // Valeurs entières à l'arrivée.
  const t = totals([{ mealId: 'encas', mult: 1.25 }, { mealId: 'encas', mult: 0.75 }], byId, [{ kcal: 0.4, protein: 0.4 }]);
  for (const v of Object.values(t)) assert.ok(Number.isInteger(v));
});

test('scaleQty : des quantités qu\'on peut peser ou compter', () => {
  // Grammes et millilitres : à 10 près à partir de 100, à 5 près en dessous, jamais moins de 5.
  assert.equal(scaleQty(120, 'g', 1.25), 150);
  assert.equal(scaleQty(125, 'g', 1), 130);
  assert.equal(scaleQty(250, 'ml', 0.75), 190);
  assert.equal(scaleQty(60, 'g', 1.25), 75);
  assert.equal(scaleQty(60, 'g', 0.75), 45);
  assert.equal(scaleQty(42, 'g', 1), 40);
  assert.equal(scaleQty(3, 'g', 0.5), 5);
  assert.equal(scaleQty(96, 'g', 1), 95);
  assert.equal(scaleQty(99, 'g', 1), 100);
  // Pièces et cuillères : à la demie près, jamais moins d'une demie.
  assert.equal(scaleQty(3, 'pc', 1.25), 4);
  assert.equal(scaleQty(3, 'pc', 1.5), 4.5);
  assert.equal(scaleQty(1, 'pc', 0.5), 0.5);
  assert.equal(scaleQty(1, 'pc', 0.1), 0.5);
  assert.equal(scaleQty(1, 'cs', 1.75), 2);
  assert.equal(scaleQty(2, 'cc', 0.75), 1.5);
  assert.equal(scaleQty(1, 'cc', 0.5), 0.5);
  // Une portion de base ne change pas ce qui est déjà rond ; une portion plus grosse ne donne jamais moins.
  for (const m of MEALS) for (const i of m.ingredients) {
    let prev = 0;
    for (const mult of [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2]) {
      const q = scaleQty(i.qty, i.unit, mult);
      assert.ok(q > 0 && q >= prev, `${m.id}, ${i.name.fr} × ${mult} : ${q}`);
      // L'arrondi reste proche de la quantité exacte.
      const exact = i.qty * mult;
      const slack = i.unit === 'g' || i.unit === 'ml' ? (exact >= 100 ? 5 : Math.max(2.5, 5 - exact)) : Math.max(0.25, 0.5 - exact);
      assert.ok(Math.abs(q - exact) <= slack + 1e-9, `${m.id}, ${i.name.fr} × ${mult} : ${q} pour ${exact}`);
      prev = q;
    }
  }
});

test('shoppingList : chaque ingrédient une seule fois, quantités additionnées', () => {
  const oeufs = { name: { fr: 'Œufs', en: 'Eggs' }, unit: 'pc', aisle: 'protein' };
  const riz = { name: { fr: 'Riz basmati', en: 'Basmati rice' }, unit: 'g', aisle: 'grocery' };
  const huile = { name: { fr: 'Huile d\'olive', en: 'Olive oil' }, unit: 'cs', aisle: 'grocery' };
  const meals = [
    { id: 'a', ingredients: [{ ...oeufs, qty: 3 }, { ...riz, qty: 60 }, { name: { fr: 'Épinards frais', en: 'Fresh spinach' }, qty: 80, unit: 'g', aisle: 'produce' }] },
    { id: 'b', ingredients: [{ ...riz, qty: 70 }, { ...huile, qty: 1 }, { ...oeufs, name: { fr: 'œufs', en: 'Eggs' }, qty: 2 }] },
    { id: 'c', ingredients: [{ name: { fr: 'Huile d\'olive', en: 'Olive oil' }, qty: 10, unit: 'ml', aisle: 'grocery' }, { name: { fr: 'Skyr', en: 'Skyr' }, qty: 150, unit: 'g', aisle: 'dairy' }] }
  ];
  const byId = new Map(meals.map(m => [m.id, m]));
  const day1 = [{ slot: 'breakfast', mealId: 'a', mult: 1 }, { slot: 'lunch', mealId: 'b', mult: 1.5 }];
  const day2 = [{ slot: 'breakfast', mealId: 'a', mult: 1 }, { slot: 'dinner', mealId: 'c', mult: 2 }, { slot: 'snack', mealId: 'disparu', mult: 1 }];
  const list = shoppingList([day1, day2], byId, 'fr');

  // Rayons dans l'ordre du magasin, sans rayon vide.
  assert.deepEqual(list.map(g => g.aisle), ['produce', 'protein', 'dairy', 'grocery']);
  const flat = list.flatMap(g => g.items);
  assert.equal(flat.filter(i => i.name.toLowerCase() === 'œufs').length, 1, 'les œufs des deux plats sur une seule ligne');
  const line = (name, unit) => flat.find(i => i.name === name && i.unit === unit);
  assert.equal(line('Œufs', 'pc').qty, 9, '3 + 3 + 2 × 1,5');
  assert.equal(line('Riz basmati', 'g').qty, 230, '60 + 60 + 70 × 1,5 = 225, arrondi à la dizaine');
  assert.equal(line('Épinards frais', 'g').qty, 160);
  assert.equal(line('Skyr', 'g').qty, 300);
  // Deux unités différentes ne s'additionnent pas : une ligne en cuillères, une en millilitres.
  assert.equal(line('Huile d\'olive', 'cs').qty, 1.5);
  assert.equal(line('Huile d\'olive', 'ml').qty, 20);
  assert.equal(flat.length, 6);
  // Dans chaque rayon : ordre alphabétique.
  assert.deepEqual(list.find(g => g.aisle === 'grocery').items.map(i => i.name), ['Huile d\'olive', 'Huile d\'olive', 'Riz basmati']);
  // En anglais : mêmes lignes, noms anglais.
  const en = shoppingList([day1, day2], byId, 'en').flatMap(g => g.items);
  assert.deepEqual(en.map(i => i.name).sort(), ['Basmati rice', 'Eggs', 'Fresh spinach', 'Olive oil', 'Olive oil', 'Skyr']);
  assert.deepEqual(shoppingList([], byId), []);
  assert.deepEqual(shoppingList([[]], byId), []);
});

test('shoppingList : sur une vraie semaine de menus', () => {
  const target = targets(BODIES[1], { goal: 'muscle', days: 4 });
  for (const lang of ['fr', 'en']) for (const veg of [false, true]) {
    const plans = Array.from({ length: 7 }, (_, d) => planDay(target, MEALS, 20600 + d, { veg }));
    const list = shoppingList(plans, MEAL, lang);
    const order = ['produce', 'protein', 'dairy', 'grocery', 'frozen'];
    assert.deepEqual(list.map(g => g.aisle), order.filter(a => list.some(g => g.aisle === a)), 'rayons dans l\'ordre');
    const seen = new Set();
    // Ce qu'il faut vraiment, ingrédient par ingrédient.
    const need = new Map();
    for (const plan of plans) for (const p of plan) for (const i of MEAL.get(p.mealId).ingredients) {
      const key = `${i.name[lang]}|${i.unit}`;
      need.set(key, (need.get(key) || 0) + i.qty * p.mult);
    }
    for (const g of list) {
      assert.ok(g.items.length > 0);
      for (const it of g.items) {
        const key = `${it.name}|${it.unit}`;
        assert.ok(!seen.has(key), `${key} apparaît deux fois`);
        seen.add(key);
        assert.equal(it.aisle, g.aisle);
        assert.ok(need.has(key), `${key} n'est dans aucun menu`);
        const exact = need.get(key);
        const slack = it.unit === 'g' || it.unit === 'ml' ? 5 : 0.5;
        assert.ok(Math.abs(it.qty - exact) <= slack + 1e-9, `${key} : ${it.qty} dans la liste, ${exact} dans les menus`);
      }
    }
    assert.equal(seen.size, need.size, 'aucun ingrédient oublié');
  }
});
