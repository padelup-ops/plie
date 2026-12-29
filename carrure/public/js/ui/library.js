// Les exercices : tout le catalogue, la recherche, les filtres, et la fiche de chaque mouvement. Tout est gratuit,
// sauf l'animation des exercices qui ne sont pas dans le programme (le dessin, lui, est toujours là).

import { h, clear, icon, button, chip } from './dom.js';
import { openSheet, screenHead, toast, pages } from './shell.js';
import { t, tn, L, lang } from '../i18n.js';
import { state } from '../store.js';
import { EX, EXERCISES, app, startWorkout, addToSession, addToWorkout } from '../app.js';
import { MUSCLES, MUSCLE_IDS, EQUIPMENT, PATTERNS } from '../data/schema.js';
import { usable, normalizeProfile, DEFAULT_PROFILE } from '../core/program.js';
import { exerciseSeries, records, performances } from '../core/progression.js';
import { bodyMap, musclesClass } from './bodymap.js';
import { hasMove, moveFigure } from './moves.js';
import { moveAnimated } from '../core/offer.js';
import { openPass } from './pass.js';
import { lineChart } from './charts.js';
import { weight, dateShort, num, ago } from './format.js';

const view = { query: '', muscle: null, mine: false };

const fold = s => s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '');

export function gearLabel(ex) {
  return ex.equipment.length ? ex.equipment.map(q => L(EQUIPMENT[q])).join(' + ') : t('gear.none');
}

export function exerciseRow(ex, onclick, extra) {
  return h('button', { type: 'button', class: 'row ex-row', onclick, 'data-ex': ex.id },
    h('span', { class: 'row-main' },
      h('strong', { text: L(ex.name) }),
      h('span', { class: 'row-sub', text: `${ex.primary.map(m => L(MUSCLES[m])).join(', ')} · ${gearLabel(ex)}` })),
    extra || icon('next', 18));
}

// La fiche d'un exercice. opts.actions(close) : boutons propres au contexte (séance, programme…).
export function openExercise(exId, opts = {}) {
  const ex = EX.get(exId);
  if (!ex) return;
  openSheet({
    title: L(ex.name), id: 'exercise',
    build: close => {
      const series = exerciseSeries(state.history, ex);
      const rec = records(state.history, EX).get(ex.id);
      const last = performances(state.history, ex.id, 1)[0];
      const fmt = ex.unit === 'weight' ? v => weight(v) : ex.unit === 'time' ? v => `${num(v, 0)} s` : v => num(v, 0);
      const best = !rec ? null
        : ex.unit === 'weight' && rec.e1rm ? t('ex.best_weight', { w: weight(rec.best.w), r: rec.best.r, e: weight(Math.round(rec.e1rm)) })
        : ex.unit === 'time' && rec.time ? tn('ex.best_time', rec.time)
        : rec.reps ? tn('ex.best_reps', rec.reps) : null;
      const actions = opts.actions ? opts.actions(close) : [
        state.active ? button(t('ex.add_to_workout'), () => { addToWorkout(ex.id); close(); toast(t('ex.added')); }, { kind: 'primary', icon: 'plus', act: 'add-workout' })
          : button(t('ex.start_free'), () => { close(); startWorkout({ exIds: [ex.id] }); }, { kind: 'primary', icon: 'play', act: 'start-free' }),
        state.program ? button(t('ex.add_to_session'), () => pickSession(ex, close), { kind: 'ghost', icon: 'plus', act: 'add-session' }) : null
      ];
      const free = () => moveAnimated(ex.id, state);
      // En pleine séance, on ne propose jamais le Pass : le dessin fixe suffit pour choisir un remplaçant.
      const offer = state.active ? null : () => openPass('locked_feature');
      return [
        hasMove(ex.id) ? moveFigure(ex.id, { name: L(ex.name), free, offer }) : null,
        hasMove(ex.id) && offer && !free() ? h('p', { class: 'fine mv-note', text: t('move.locked_note') }) : null,
        h('div', { class: `ex-top ${hasMove(ex.id) ? 'with-move' : ''}` },
          bodyMap({ classOf: musclesClass(ex.primary, ex.secondary), class: 'small', label: t('ex.map_label') }),
          h('dl', { class: 'facts' },
            h('dt', { text: t('ex.primary') }), h('dd', { text: ex.primary.map(m => L(MUSCLES[m])).join(', ') }),
            ex.secondary.length ? h('dt', { text: t('ex.secondary') }) : null,
            ex.secondary.length ? h('dd', { text: ex.secondary.map(m => L(MUSCLES[m])).join(', ') }) : null,
            h('dt', { text: t('ex.gear') }), h('dd', { text: gearLabel(ex) }),
            h('dt', { text: t('ex.level') }), h('dd', { text: t(`level.${ex.level}`) }))),
        h('h3', { text: t('ex.how') }),
        h('ol', { class: 'steps' }, ex.steps[lang()].map(st => h('li', { text: st }))),
        h('p', { class: 'tip-box' }, icon('info', 18), h('span', { text: ex.tip[lang()] })),
        h('h3', { text: t('ex.yours') }),
        best ? h('p', { class: 'lead', text: best }) : null,
        last ? h('p', { class: 'fine', text: t('ex.last', { when: ago(last.date), sets: last.sets.map(x => ex.unit === 'weight' ? `${weight(x.w, false)}×${x.r}` : x.r).join(' · ') }) }) : null,
        lineChart(series, { fmt, fmtX: dateShort, fmtTick: v => num(v, 0), label: t('ex.chart_label', { name: L(ex.name) }),
          head: [t('chart.date'), ex.unit === 'weight' ? t('chart.e1rm') : ex.unit === 'time' ? t('chart.seconds') : t('chart.reps')],
          empty: t('ex.chart_empty') }),
        h('div', { class: 'row-actions stack' }, actions)
      ];
    }
  });
}

function pickSession(ex, closeParent) {
  openSheet({
    title: t('ex.pick_session'),
    build: close => h('div', { class: 'list' }, state.program.sessions.map((sess, i) =>
      h('button', { type: 'button', class: 'row', 'data-session': String(i), onclick: () => {
        addToSession(i, ex.id); close(); closeParent(); toast(t('ex.added_to', { name: L(sess.name) }));
      } }, h('span', { class: 'row-main' }, h('strong', { text: L(sess.name) }),
        h('span', { class: 'row-sub', text: tn('plan.exercises', sess.items.length) })), icon('plus', 18))))
  });
}

// Choisir un exercice dans une liste (remplacement, ajout). items : exercices ; onPick(ex).
export function pickExercise({ title, items, onPick, note }) {
  openSheet({
    title, id: 'picker',
    build: close => {
      const list = h('div', { class: 'list' });
      const draw = q => {
        clear(list);
        const shown = items.filter(e => !q || fold(L(e.name)).includes(fold(q)));
        if (!shown.length) list.append(h('p', { class: 'fine', text: t('lib.none') }));
        for (const ex of shown.slice(0, 60)) list.append(exerciseRow(ex, () => { close(); onPick(ex); }));
      };
      draw('');
      return [
        note ? h('p', { class: 'fine', text: note }) : null,
        items.length > 8 ? h('label', { class: 'search' }, icon('search', 18),
          h('input', { type: 'search', id: 'picker-search', placeholder: t('lib.search'), 'aria-label': t('lib.search'), oninput: e => draw(e.target.value) })) : null,
        list
      ];
    }
  });
}

export function renderLibrary(root) {
  const profile = normalizeProfile(state.profile || DEFAULT_PROFILE);
  const list = h('div', { class: 'list' });
  const count = h('p', { class: 'fine count' });

  const drawList = () => {
    clear(list);
    const q = fold(view.query.trim());
    const shown = EXERCISES.filter(e =>
      (!q || fold(L(e.name)).includes(q) || e.primary.some(m => fold(L(MUSCLES[m])).includes(q))) &&
      (!view.muscle || e.primary.includes(view.muscle) || e.secondary.includes(view.muscle)) &&
      (!view.mine || usable(e, { ...profile, level: 3 })));
    count.textContent = tn('lib.count', shown.length);
    if (!shown.length) { list.append(h('p', { class: 'empty', text: t('lib.none') })); return; }
    // Regroupés par famille de mouvement, dans l'ordre du catalogue.
    const groups = new Map();
    for (const ex of shown) (groups.get(ex.pattern) || groups.set(ex.pattern, []).get(ex.pattern)).push(ex);
    for (const [pattern, exs] of groups) {
      list.append(h('h3', { class: 'group-title', text: L(PATTERNS[pattern]) }));
      for (const ex of exs.sort((a, b) => a.rank - b.rank || L(a.name).localeCompare(L(b.name), lang()))) {
        list.append(exerciseRow(ex, () => openExercise(ex.id)));
      }
    }
  };

  const muscles = h('div', { class: 'chips scroll', role: 'group', 'aria-label': t('lib.by_muscle') });
  // Sur le Duo ouvert, la page de gauche a la place d'une carte du corps : toucher un muscle filtre la liste,
  // exactement comme les pastilles au-dessus. Ailleurs elle est masquée (css/duo.css).
  const figure = h('div', { class: 'lib-map wide-only' });
  const pick = m => { view.muscle = view.muscle === m ? null : m; drawChips(); drawList(); };
  const drawChips = () => {
    clear(muscles);
    muscles.append(chip(t('lib.all'), !view.muscle, () => { view.muscle = null; drawChips(); drawList(); }, { value: 'all' }));
    for (const m of MUSCLE_IDS) muscles.append(chip(L(MUSCLES[m]), view.muscle === m, () => pick(m), { value: m }));
    clear(figure).append(bodyMap({ classOf: m => (view.muscle === m ? 'hit' : ''), label: t('lib.by_muscle'), onPick: pick }));
  };

  const mine = chip(t('lib.mine'), view.mine, () => { view.mine = !view.mine; mine.classList.toggle('on', view.mine); mine.setAttribute('aria-pressed', String(view.mine)); drawList(); }, { value: 'mine' });

  clear(root).append(...pages(
    [screenHead(t('tab.library'), t('lib.sub', { n: EXERCISES.length })),
    h('label', { class: 'search' }, icon('search', 18),
      h('input', { type: 'search', id: 'lib-search', value: view.query, placeholder: t('lib.search'), 'aria-label': t('lib.search'),
        oninput: e => { view.query = e.target.value; drawList(); } })),
    muscles,
    h('div', { class: 'filter-line' }, mine, count),
    figure],
    list));
  drawChips();
  drawList();
}

export { app };
