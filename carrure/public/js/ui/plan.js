// Le programme : les séances de la semaine, modifiables à volonté. Remplacer, ajouter, retirer,
// changer les séries : tout est gratuit. Seul « l'accent sur un muscle » fait partie du Pass.

import { toneOf, plate } from './tones.js';
import { h, put, icon, button, iconButton, chip, segmented } from './dom.js';
import { openSheet, screenHead, card, confirmDialog, toast, pages } from './shell.js';
import { t, tn, L } from '../i18n.js';
import { state } from '../store.js';
import { EX, EXERCISES, app, can, setProfile, regenerateProgram, editSession, startWorkout, isLightDay } from '../app.js';
import { MUSCLES, MUSCLE_IDS, PLACES, EQUIPMENT } from '../data/schema.js';
import { alternatives, usable, estimateMinutes, normalizeProfile, prescribeFor, DURATIONS } from '../core/program.js';
import { clock, repRange } from './format.js';
import { openExercise, pickExercise } from './library.js';
import { openPass, passTag } from './pass.js';

const open = new Set([0]);
const HOME_GEAR = ['dumbbell', 'bench', 'pullup_bar', 'band', 'kettlebell', 'dip_bars', 'barbell', 'cable', 'machine'];

function editItem(sIndex, iIndex) {
  const item = state.program.sessions[sIndex].items[iIndex];
  const ex = EX.get(item.exId);
  const v = { sets: item.sets, repMin: item.repMin, repMax: item.repMax, rest: item.rest };
  openSheet({
    title: L(ex.name), id: 'edit-item',
    build: close => {
      const field = (key, label, min, max, step) => h('label', { class: 'field' }, h('span', { text: label }),
        h('input', { type: 'number', inputmode: 'numeric', id: `ei-${key}`, min: String(min), max: String(max), step: String(step), value: String(v[key]),
          onchange: e => { v[key] = Math.max(min, Math.min(max, Math.round(Number(e.target.value) || min))); e.target.value = v[key]; } }));
      return [
        h('div', { class: 'fields' },
          field('sets', t('plan.sets'), 1, 8, 1),
          field('repMin', ex.unit === 'time' ? t('plan.sec_min') : t('plan.rep_min'), 1, 300, 1),
          field('repMax', ex.unit === 'time' ? t('plan.sec_max') : t('plan.rep_max'), 1, 300, 1),
          field('rest', t('plan.rest_s'), 0, 600, 5)),
        h('div', { class: 'row-actions' },
          button(t('common.cancel'), close, { act: 'cancel' }),
          button(t('common.save'), () => {
            if (v.repMax < v.repMin) v.repMax = v.repMin;
            editSession(sIndex, s => Object.assign(s.items[iIndex], v));
            close();
          }, { kind: 'primary', act: 'save' }))
      ];
    }
  });
}

function itemRow(session, sIndex, item, iIndex) {
  const ex = EX.get(item.exId);
  if (!ex) return null;
  const move = d => editSession(sIndex, s => { const [x] = s.items.splice(iIndex, 1); s.items.splice(iIndex + d, 0, x); });
  const see = () => openExercise(ex.id, { actions: close => [button(t('common.close'), close, { kind: 'primary' })] });
  const swap = () => {
    const others = session.items.map(it => it.exId);
    pickExercise({ title: t('w.swap_title'), note: t('w.swap_note'), items: alternatives(ex.id, state.profile, EXERCISES, others),
      onPick: alt => editSession(sIndex, s => { s.items[iIndex] = { exId: alt.id, slot: item.slot, ...prescribeFor(alt, state.profile), sets: item.sets }; }) });
  };
  // Toutes les actions sur un exercice du programme, dans un seul panneau.
  const actions = () => openSheet({
    title: L(ex.name), id: 'item-actions',
    build: close => {
      const act = (label, name, fn, show = true) => show ? h('button', { type: 'button', class: 'row', 'data-act': name, onclick: () => { close(); fn(); } },
        icon({ see: 'info', swap: 'swap', edit: 'list', up: 'up', down: 'down', remove: 'trash' }[name], 20), h('span', { class: 'row-main' }, h('strong', { text: label }))) : null;
      return h('div', { class: 'list' },
        act(t('plan.see'), 'see', see),
        act(t('w.swap'), 'swap', swap),
        act(t('plan.edit_sets'), 'edit', () => editItem(sIndex, iIndex)),
        act(t('plan.move_up'), 'up', () => move(-1), iIndex > 0),
        act(t('plan.move_down'), 'down', () => move(1), iIndex < session.items.length - 1),
        act(t('w.remove'), 'remove', () => editSession(sIndex, s => { s.items.splice(iIndex, 1); })));
    }
  });
  return h('li', { class: 'plan-item', 'data-ex': ex.id },
    h('button', { type: 'button', class: 'plan-item-main', onclick: see },
      h('strong', { text: L(ex.name) }),
      h('span', { class: 'row-sub', text: `${item.sets} × ${repRange(item, ex)} · ${t('w.rest', { t: clock(item.rest) })}` })),
    iconButton('more', t('plan.actions', { name: L(ex.name) }), actions, { act: 'item-actions' }));
}

function sessionCard(session, i) {
  const isOpen = open.has(i);
  const isNext = i === Math.min(state.next, state.program.sessions.length - 1);
  return card({ class: `plan-session tone-${toneOf(session.kind)} ${isOpen ? 'open' : ''}`, 'data-session': String(i) },
    h('button', { type: 'button', class: 'plan-head', 'aria-expanded': String(isOpen), onclick: () => { isOpen ? open.delete(i) : open.add(i); app.render(); } },
      plate(i + 1, null, { small: true }),
      h('span', { class: 'row-main' },
        h('strong', { text: L(session.name) }),
        h('span', { class: 'row-sub', text: `${tn('plan.exercises', session.items.length)} · ${t('fmt.about_min', { n: estimateMinutes(session.items) })}` })),
      isNext ? h('span', { class: 'tag', text: t('plan.next') }) : null,
      icon(isOpen ? 'up' : 'down', 18)),
    isOpen ? h('div', { class: 'plan-body' },
      h('ol', { class: 'plan-items' }, session.items.map((it, k) => itemRow(session, i, it, k))),
      h('div', { class: 'row-actions' },
        button(t('plan.add'), () => {
          const have = new Set(session.items.map(it => it.exId));
          const profile = normalizeProfile(state.profile);
          pickExercise({ title: t('w.add_exercise'), items: EXERCISES.filter(e => !have.has(e.id) && usable(e, { ...profile, level: 3 })),
            onPick: ex => editSession(i, s => { s.items.push({ exId: ex.id, slot: ex.pattern, ...prescribeFor(ex, state.profile) }); }) });
        }, { icon: 'plus', act: 'add-exercise' }),
        button(t('today.start'), () => startWorkout({ index: i, light: isLightDay() }), { kind: 'primary', icon: 'play', act: 'start' }))) : null);
}

// Modifier ses réponses : le programme est refait à partir des nouvelles.
function editProfile() {
  const v = { ...state.profile, equipment: [...state.profile.equipment] };
  openSheet({
    title: t('plan.edit_title'), id: 'edit-profile',
    build: close => {
      const box = h('div', { class: 'form' });
      const draw = () => put(box,
        h('p', { class: 'label', text: t('onb.goal.title') }),
        h('div', { class: 'chips' }, ['muscle', 'strength', 'fatloss', 'fitness'].map(g => chip(t(`goal.${g}`), v.goal === g, () => { v.goal = g; draw(); }, { value: g }))),
        h('p', { class: 'label', text: t('onb.level.title') }),
        segmented([1, 2, 3].map(l => ({ value: l, label: t(`level.${l}`) })), v.level, x => { v.level = x; draw(); }, { label: t('onb.level.title') }),
        h('p', { class: 'label', text: t('onb.place.title') }),
        segmented(Object.keys(PLACES).map(p => ({ value: p, label: L(PLACES[p]) })), v.place, x => { v.place = x; v.equipment = [...PLACES[x].equipment]; draw(); }, { label: t('onb.place.title') }),
        v.place !== 'gym' ? h('div', { class: 'chips' }, HOME_GEAR.map(q => chip(L(EQUIPMENT[q]), v.equipment.includes(q), () => {
          v.equipment = v.equipment.includes(q) ? v.equipment.filter(x => x !== q) : [...v.equipment, q]; draw();
        }, { value: q }))) : null,
        h('p', { class: 'label', text: t('onb.rhythm.days') }),
        h('div', { class: 'chips big' }, [2, 3, 4, 5, 6].map(d => chip(String(d), v.days === d, () => { v.days = d; draw(); }, { value: d }))),
        h('p', { class: 'label', text: t('onb.rhythm.duration') }),
        h('div', { class: 'chips big' }, DURATIONS.map(d => chip(t('fmt.min', { n: d }), v.duration === d, () => { v.duration = d; draw(); }, { value: d }))));
      draw();
      return [box,
        h('p', { class: 'fine', text: t('plan.edit_note') }),
        h('div', { class: 'row-actions' },
          button(t('common.cancel'), close, { act: 'cancel' }),
          button(t('plan.rebuild'), () => { setProfile(v); open.clear(); open.add(0); close(); toast(t('plan.rebuilt')); }, { kind: 'primary', act: 'save' }))];
    }
  });
}

// Accent sur un muscle : fonction du Pass. Sans le Pass, un appui ouvre l'écran du Pass, et rien d'autre.
function focusRow() {
  const owned = can('focus');
  const current = state.profile.focus;
  const pick = () => {
    if (!owned) { openPass('locked_feature'); return; }
    openSheet({
      title: t('plan.focus'), id: 'focus',
      build: close => [
        h('p', { class: 'lead', text: t('plan.focus.d') }),
        h('div', { class: 'chips' },
          chip(t('plan.focus.none'), !current, () => { setProfile({ ...state.profile, focus: null }, { keepSeed: true }); close(); }, { value: 'none' }),
          MUSCLE_IDS.map(m => chip(L(MUSCLES[m]), current === m, () => { setProfile({ ...state.profile, focus: m }, { keepSeed: true }); close(); }, { value: m })))
      ]
    });
  };
  return h('button', { type: 'button', class: 'card row', 'data-act': 'focus', onclick: pick },
    h('span', { class: 'row-main' },
      h('strong', {}, t('plan.focus'), owned ? null : passTag()),
      h('span', { class: 'row-sub', text: current ? L(MUSCLES[current]) : t('plan.focus.sub') })),
    icon('next', 18));
}

export function renderPlan(root) {
  const p = state.profile;
  const summary = [t(`goal.${p.goal}`), t(`level.${p.level}`), L(PLACES[p.place]), tn('plan.days', p.days), t('fmt.min', { n: p.duration })].join(' · ');
  // Les séances se partagent entre les deux pages ; sur un iPhone elles se suivent comme avant.
  const cards = state.program.sessions.map((s, i) => sessionCard(s, i));
  const half = Math.ceil(cards.length / 2);
  put(root, pages(
    [screenHead(t('tab.plan'), summary),
    h('div', { class: 'row-actions' },
      button(t('plan.edit'), editProfile, { icon: 'gear', act: 'edit-profile' }),
      button(t('plan.regen'), async () => {
        const ok = await confirmDialog({ title: t('plan.regen_title'), text: t('plan.regen_text'), yes: t('plan.regen') });
        if (ok) { regenerateProgram(); toast(t('plan.rebuilt')); }
      }, { icon: 'swap', act: 'regen' })),
    cards.slice(0, half)],
    [cards.slice(half),
    focusRow()]));
}
