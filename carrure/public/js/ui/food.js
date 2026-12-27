// La nutrition : besoins du jour, menu aux bonnes portions, recettes, liste de courses. Tout est gratuit.
// Des repères pour s'organiser, pas un avis médical.

import { h, put, icon, button, chip, segmented } from './dom.js';
import { openSheet, screenHead, section, card, toast, pages } from './shell.js';
import { t, tn, L, lang } from '../i18n.js';
import { state, update, today } from '../store.js';
import { MEAL, MEALS } from '../app.js';
import { targets, hasBody, planDay, totals, scaleQty, shoppingList, SLOTS } from '../core/nutrition.js';
import { meter } from './charts.js';
import { num, fromKg, toKg, unitLabel } from './format.js';

// Compté en jours pleins du calendrier (UTC) : un changement d'heure ne fait pas revenir le menu de la veille.
const dayIndex = (d = new Date()) => Math.floor(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()) / 86400000);

function todayFood() {
  return state.food[today()] || { plan: null, eaten: [], extra: [] };
}

function ensurePlan(target) {
  const f = todayFood();
  if (f.plan && f.veg === state.foodPrefs.veg && f.kcal === target.kcal) return f;
  const plan = planDay(target, MEALS, dayIndex(), state.foodPrefs);
  const next = { plan, eaten: (f.eaten || []).filter(id => plan.some(p => p.mealId === id)), extra: f.extra || [], veg: state.foodPrefs.veg, kcal: target.kcal };
  state.food[today()] = next;   // sans redessiner : on est déjà en train de dessiner
  return next;
}

function bodyForm(onSaved) {
  const b = { ...state.body };
  const field = (key, label, min, max, unit, value) => h('label', { class: 'field' }, h('span', { text: `${label} (${unit})` }),
    h('input', { type: 'number', inputmode: 'decimal', id: `body-${key}`, min: String(min), max: String(max), step: 'any', value: value ?? '',
      onchange: e => { b[key] = e.target.value === '' ? null : Number(e.target.value); } }));
  return [
    h('p', { class: 'lead', text: t('food.form.lead') }),
    h('p', { class: 'label', text: t('food.sex') }),
    segmented([{ value: 'f', label: t('food.sex.f') }, { value: 'm', label: t('food.sex.m') }, { value: null, label: t('food.sex.na') }],
      b.sex, v => { b.sex = v; document.querySelectorAll('#body-sex button').forEach(x => { const on = x.dataset.v === String(v); x.classList.toggle('on', on); x.setAttribute('aria-checked', String(on)); }); },
      { label: t('food.sex'), id: 'body-sex' }),
    h('div', { class: 'fields' },
      field('age', t('food.age'), 14, 99, t('food.years'), b.age),
      field('height', t('food.height'), 120, 230, 'cm', b.height),
      h('label', { class: 'field' }, h('span', { text: `${t('prog.weight')} (${unitLabel()})` }),
        h('input', { type: 'number', inputmode: 'decimal', id: 'body-weight', step: 'any', value: b.weight ? String(fromKg(b.weight)) : '',
          onchange: e => { b.weight = toKg(e.target.value); } }))),
    button(t('food.form.save'), () => {
      if (!(b.age >= 14 && b.age <= 99 && b.height >= 120 && b.height <= 230 && b.weight >= 30 && b.weight <= 300)) { toast(t('food.form.invalid')); return; }
      update(s => { s.body = { sex: b.sex ?? null, age: Math.round(b.age), height: Math.round(b.height), weight: Math.round(b.weight * 10) / 10 }; });
      onSaved?.();
    }, { kind: 'primary', act: 'save-body', class: 'wide' }),
    h('p', { class: 'fine', text: t('food.private') })
  ];
}

function qtyText(i, mult) {
  const q = scaleQty(i.qty, i.unit, mult);
  const unit = i.unit === 'pc' ? '' : i.unit === 'cs' ? t('food.unit.cs') : i.unit === 'cc' ? t('food.unit.cc') : i.unit;
  return `${num(q, 1)}${unit ? ' ' + unit : ''}`;
}

function recipe(entry) {
  const m = MEAL.get(entry.mealId);
  openSheet({
    title: L(m.name), id: 'recipe',
    build: close => [
      h('p', { class: 'lead', text: `${t('fmt.min', { n: m.minutes })} · ${Math.round(m.kcal * entry.mult)} kcal · ${Math.round(m.protein * entry.mult)} g ${t('food.protein').toLowerCase()}` }),
      entry.mult !== 1 ? h('p', { class: 'fine', text: t('food.portion', { x: num(entry.mult, 2) }) }) : null,
      h('h3', { text: t('food.ingredients') }),
      h('ul', { class: 'ingredients' }, m.ingredients.map(i => h('li', {}, h('span', { text: L(i.name) }), h('span', { class: 'qty', text: qtyText(i, entry.mult) })))),
      h('h3', { text: t('food.steps') }),
      h('ol', { class: 'steps' }, m.steps[lang()].map(st => h('li', { text: st }))),
      h('div', { class: 'row-actions' }, button(t('common.close'), close, { kind: 'primary', act: 'ok' }))
    ]
  });
}

function swapMeal(entry, target) {
  const used = new Set(todayFood().plan.map(p => p.mealId));
  const options = MEALS.filter(m => m.slots.includes(entry.slot) && !used.has(m.id) && (!state.foodPrefs.veg || m.veg));
  openSheet({
    title: t('food.swap'),
    build: close => h('div', { class: 'list' }, options.map(m => h('button', { type: 'button', class: 'row', 'data-meal': m.id, onclick: () => {
      update(s => {
        const f = s.food[today()];
        const p = f.plan.find(x => x.slot === entry.slot);
        const share = { breakfast: 0.25, lunch: 0.35, dinner: 0.3, snack: 0.1 }[entry.slot];
        f.eaten = f.eaten.filter(id => id !== p.mealId);
        p.mealId = m.id;
        p.mult = Math.max(0.5, Math.min(2, Math.round(((target.kcal * share) / m.kcal) * 4) / 4));
      });
      close();
    } }, h('span', { class: 'row-main' }, h('strong', { text: L(m.name) }),
      h('span', { class: 'row-sub', text: `${m.kcal} kcal · ${m.protein} g ${t('food.protein').toLowerCase()} · ${t('fmt.min', { n: m.minutes })}` })), icon('swap', 18))))
  });
}

function quickAdd() {
  const v = { label: '', kcal: null, protein: null };
  openSheet({
    title: t('food.add'), kind: 'dialog',
    build: close => [
      h('div', { class: 'fields' },
        h('label', { class: 'field wide' }, h('span', { text: t('food.add.label') }), h('input', { type: 'text', id: 'qa-label', maxlength: '40', oninput: e => { v.label = e.target.value; } })),
        h('label', { class: 'field' }, h('span', { text: 'kcal' }), h('input', { type: 'number', inputmode: 'numeric', id: 'qa-kcal', min: '0', oninput: e => { v.kcal = Number(e.target.value); } })),
        h('label', { class: 'field' }, h('span', { text: `${t('food.protein')} (g)` }), h('input', { type: 'number', inputmode: 'numeric', id: 'qa-protein', min: '0', oninput: e => { v.protein = Number(e.target.value); } }))),
      h('div', { class: 'row-actions' },
        button(t('common.cancel'), close, { act: 'cancel' }),
        button(t('common.add'), () => {
          if (!(v.kcal > 0) && !(v.protein > 0)) { toast(t('food.add.invalid')); return; }
          update(s => { (s.food[today()] ||= { plan: null, eaten: [], extra: [] }).extra.push({ label: v.label.trim() || t('food.add.default'), kcal: Math.round(v.kcal || 0), protein: Math.round(v.protein || 0) }); });
          close();
        }, { kind: 'primary', act: 'save' }))
    ]
  });
}

function shopping(target) {
  let days = 3;
  openSheet({
    title: t('food.shop'), id: 'shopping',
    build: () => {
      const box = h('div', {});
      const draw = () => {
        const plans = [];
        for (let i = 0; i < days; i++) plans.push(i === 0 ? todayFood().plan : planDay(target, MEALS, dayIndex() + i, state.foodPrefs));
        const groups = shoppingList(plans, MEAL, lang());
        const text = groups.map(g => `${t(`aisle.${g.aisle}`)}\n${g.items.map(i => `- ${i.name} : ${qtyText({ qty: i.qty, unit: i.unit }, 1)}`).join('\n')}`).join('\n\n');
        put(box,
          segmented([1, 3, 7].map(d => ({ value: d, label: tn('food.days', d) })), days, v => { days = v; draw(); }, { label: t('food.shop') }),
          groups.map(g => [h('h3', { text: t(`aisle.${g.aisle}`) }),
            h('ul', { class: 'ingredients' }, g.items.map(i => h('li', {}, h('span', { text: i.name }), h('span', { class: 'qty', text: qtyText({ qty: i.qty, unit: i.unit }, 1) }))))]),
          button(t('food.shop.copy'), async () => {
            try { await navigator.clipboard.writeText(text); toast(t('common.copied')); } catch { toast(t('common.copy_failed')); }
          }, { icon: 'copy', kind: 'primary', act: 'copy', class: 'wide' }));
      };
      draw();
      return box;
    }
  });
}

export function renderFood(root) {
  if (!hasBody(state.body)) {
    put(root, pages(screenHead(t('tab.food'), t('food.sub')), card({ class: 'form-card' }, bodyForm())));
    return;
  }
  const target = targets(state.body, state.profile);
  const f = ensurePlan(target);
  const eatenEntries = f.plan.filter(p => f.eaten.includes(p.mealId));
  const sum = totals(eatenEntries, MEAL, f.extra);
  const planned = totals(f.plan, MEAL);

  const mealRow = entry => {
    const m = MEAL.get(entry.mealId);
    const eaten = f.eaten.includes(m.id);
    return h('div', { class: `meal ${eaten ? 'eaten' : ''}`, 'data-slot': entry.slot },
      h('button', { type: 'button', class: 'meal-main', onclick: () => recipe(entry) },
        h('span', { class: 'eyebrow', text: t(`slot.${entry.slot}`) }),
        h('strong', { text: L(m.name) }),
        h('span', { class: 'row-sub', text: `${Math.round(m.kcal * entry.mult)} kcal · ${Math.round(m.protein * entry.mult)} g ${t('food.protein').toLowerCase()} · ${t('fmt.min', { n: m.minutes })}` })),
      h('div', { class: 'meal-actions' },
        h('button', { type: 'button', class: 'icon-btn', 'aria-label': t('food.swap'), title: t('food.swap'), 'data-act': 'swap-meal', onclick: () => swapMeal(entry, target) }, icon('swap', 18)),
        h('button', { type: 'button', class: `check small ${eaten ? 'on' : ''}`, 'aria-pressed': String(eaten), 'data-act': 'eat',
          'aria-label': t(eaten ? 'food.uneat' : 'food.eat', { name: L(m.name) }),
          onclick: () => update(s => { const x = s.food[today()]; x.eaten = eaten ? x.eaten.filter(id => id !== m.id) : [...x.eaten, m.id]; }) }, icon('check', 18))));
  };

  put(root, pages(
    [screenHead(t('tab.food'), t('food.sub')),
    card({ class: 'targets' },
      meter(t('food.kcal'), sum.kcal, target.kcal, 'kcal'),
      meter(t('food.protein'), sum.protein, target.protein, 'g'),
      h('p', { class: 'fine', text: t('food.targets', { c: target.carbs, f: target.fat, m: target.maintenance }) }))],
    [section(t('food.menu'),
      h('p', { class: 'fine', text: t('food.menu.note', { kcal: planned.kcal, p: planned.protein }) }),
      card({ class: 'meals' }, f.plan.map(mealRow)),
      f.extra.length ? h('ul', { class: 'plain extras' }, f.extra.map((x, i) => h('li', {},
        h('span', { text: `${x.label} · ${x.kcal} kcal · ${x.protein} g` }),
        h('button', { type: 'button', class: 'icon-btn', 'aria-label': t('w.remove'), onclick: () => update(s => { s.food[today()].extra.splice(i, 1); }) }, icon('close', 16))))) : null,
      h('div', { class: 'row-actions' },
        button(t('food.add'), quickAdd, { icon: 'plus', act: 'quick-add' }),
        button(t('food.shop'), () => shopping(target), { icon: 'list', act: 'shopping' }))),
    section(t('food.prefs'),
      h('div', { class: 'chips' },
        chip(t('food.veg'), state.foodPrefs.veg, () => update(s => { s.foodPrefs.veg = !s.foodPrefs.veg; }), { value: 'veg' })),
      button(t('food.edit_body'), () => openSheet({ title: t('food.edit_body'), id: 'body', build: close => bodyForm(close) }), { icon: 'gear', act: 'edit-body' })),
    h('p', { class: 'fine disclaimer', text: t('food.disclaimer') })]));
}
