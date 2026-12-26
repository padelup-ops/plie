// La nutrition : besoins du jour, repas proposés avec des portions à la bonne taille, liste de courses.
// Des repères pour s'organiser, pas un avis médical.

const SLOT_SHARE = { breakfast: 0.25, lunch: 0.35, dinner: 0.3, snack: 0.1 };
export const SLOTS = Object.keys(SLOT_SHARE);

export function hasBody(body) {
  return !!(body && body.weight > 0 && body.height > 0 && body.age > 0);
}

// Besoins du jour. Dépense au repos par Mifflin-St Jeor, multipliée selon le nombre de séances par semaine,
// puis ajustée à l'objectif. Renvoie null tant que le poids, la taille et l'âge ne sont pas renseignés.
export function targets(body, profile) {
  if (!hasBody(body)) return null;
  const base = 10 * body.weight + 6.25 * body.height - 5 * body.age;
  const bmr = body.sex === 'm' ? base + 5 : body.sex === 'f' ? base - 161 : base - 78;
  const days = profile?.days ?? 3;
  const activity = days <= 2 ? 1.4 : days <= 4 ? 1.5 : 1.6;
  const maintenance = bmr * activity;
  const goal = profile?.goal ?? 'fitness';
  const shift = { muscle: 1.1, strength: 1.05, fatloss: 0.82, fitness: 1 }[goal];
  // Garde-fou : jamais sous la dépense au repos, même en perte de poids.
  const kcal = Math.round(Math.max(maintenance * shift, bmr * 1.05) / 10) * 10;
  const perKg = { muscle: 1.8, strength: 1.8, fatloss: 2, fitness: 1.6 }[goal];
  const protein = Math.round(body.weight * perKg);
  const fat = Math.round(Math.max(body.weight * 0.9, (kcal * 0.22) / 9));
  const carbs = Math.max(0, Math.round((kcal - protein * 4 - fat * 9) / 4));
  return { kcal, protein, carbs, fat, maintenance: Math.round(maintenance / 10) * 10, bmr: Math.round(bmr) };
}

const clampMult = x => Math.max(0.5, Math.min(2, Math.round(x * 4) / 4));

// Un repas par moment de la journée, portions réglées sur les besoins. `day` fait tourner les repas
// d'un jour à l'autre (mêmes réponses, même menu). Renvoie [{ slot, mealId, mult }].
export function planDay(target, meals, day = 0, prefs = {}) {
  const pool = meals.filter(m => !prefs.veg || m.veg);
  const plan = [];
  const used = new Set();
  for (const slot of SLOTS) {
    const cands = pool.filter(m => m.slots.includes(slot) && !used.has(m.id));
    if (!cands.length) continue;
    const offset = slot === 'dinner' ? 3 : slot === 'snack' ? 1 : 0;   // le soir ne répète pas le midi
    const meal = cands[(day * 2 + offset) % cands.length];
    used.add(meal.id);
    plan.push({ slot, mealId: meal.id, mult: clampMult((target.kcal * SLOT_SHARE[slot]) / meal.kcal) });
  }
  // Si les protéines manquent, on grossit la collation puis les plats, tant que le menu reste dans les calories
  // du jour (5 % de marge) : les protéines ne passent pas avant l'objectif, surtout en perte de poids.
  const byId = new Map(meals.map(m => [m.id, m]));
  const total = () => totals(plan, byId);
  for (const slot of ['snack', 'lunch', 'dinner']) {
    const p = plan.find(x => x.slot === slot);
    while (p && p.mult < 2 && total().protein < target.protein * 0.92 &&
      total().kcal + byId.get(p.mealId).kcal * 0.25 <= target.kcal * 1.05) p.mult = clampMult(p.mult + 0.25);
  }
  return plan;
}

// Somme des macros d'une liste [{ mealId, mult }] et d'ajouts libres [{ kcal, protein }].
export function totals(entries, byId, extra = []) {
  const t = { kcal: 0, protein: 0, carbs: 0, fat: 0 };
  for (const e of entries) {
    const m = byId.get(e.mealId);
    if (!m) continue;
    t.kcal += m.kcal * e.mult; t.protein += m.protein * e.mult; t.carbs += m.carbs * e.mult; t.fat += m.fat * e.mult;
  }
  for (const x of extra) { t.kcal += x.kcal || 0; t.protein += x.protein || 0; t.carbs += x.carbs || 0; t.fat += x.fat || 0; }
  for (const k of Object.keys(t)) t[k] = Math.round(t[k]);
  return t;
}

// Quantité d'un ingrédient pour une portion multipliée, arrondie à quelque chose qu'on peut peser ou compter.
export function scaleQty(qty, unit, mult) {
  const x = qty * mult;
  if (unit === 'g' || unit === 'ml') return x >= 100 ? Math.round(x / 10) * 10 : Math.max(5, Math.round(x / 5) * 5);
  if (unit === 'pc') return Math.max(0.5, Math.round(x * 2) / 2);
  return Math.max(0.5, Math.round(x * 2) / 2);
}

// Liste de courses pour une suite de menus : ingrédients regroupés par rayon, quantités additionnées.
export function shoppingList(plans, byId, lang = 'fr') {
  const acc = new Map();
  for (const plan of plans) {
    for (const p of plan) {
      const m = byId.get(p.mealId);
      if (!m) continue;
      for (const i of m.ingredients) {
        const key = i.name.fr.toLowerCase() + '|' + i.unit;
        const cur = acc.get(key) || { name: i.name[lang] || i.name.fr, unit: i.unit, aisle: i.aisle, qty: 0 };
        cur.qty += i.qty * p.mult;
        acc.set(key, cur);
      }
    }
  }
  const order = ['produce', 'protein', 'dairy', 'grocery', 'frozen'];
  const out = [];
  for (const aisle of order) {
    const items = [...acc.values()].filter(x => x.aisle === aisle)
      .map(x => ({ ...x, qty: scaleQty(x.qty, x.unit, 1) }))
      .sort((a, b) => a.name.localeCompare(b.name, lang));
    if (items.length) out.push({ aisle, items });
  }
  return out;
}
