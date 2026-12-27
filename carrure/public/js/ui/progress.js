// Les progrès : séances par semaine, records, poids du corps, historique complet. Tout cela est gratuit et sans limite.
// Deux analyses de confort font partie du Pass : l'équilibre musculaire et la projection des records.

import { h, put, icon, button, iconButton } from './dom.js';
import { openSheet, screenHead, section, card, confirmDialog, toast, pages } from './shell.js';
import { t, tn, L } from '../i18n.js';
import { state, update, today } from '../store.js';
import { EX, can, deleteWorkout } from '../app.js';
import { MUSCLES, MUSCLE_IDS } from '../data/schema.js';
import { weeklyStats, weekStreak, records, volume, setCount, exerciseSeries, muscleSets, forecast } from '../core/progression.js';
import { barChart, lineChart, rangeBars } from './charts.js';
import { weight, bigWeight, dateShort, dateLong, minutes, num, fromKg, toKg, unitLabel } from './format.js';
import { openExercise } from './library.js';
import { openPass, passTag } from './pass.js';

function tiles() {
  const week = weeklyStats(state.history, 1)[0];
  const streak = weekStreak(state.history);
  return h('div', { class: 'tiles three' },
    h('div', { class: 'tile' }, h('strong', { text: String(state.history.length) }), h('span', { text: tn('prog.sessions', state.history.length) })),
    h('div', { class: 'tile' }, h('strong', { text: String(streak) }), h('span', { text: tn('prog.streak', streak) })),
    h('div', { class: 'tile' }, h('strong', { text: week.volume ? bigWeight(week.volume) : '–' }), h('span', { text: t('prog.week_volume') })));
}

function weeksChart() {
  const weeks = weeklyStats(state.history, 8);
  const goal = state.profile?.days || 3;
  return section(t('prog.per_week'),
    card({}, barChart(weeks.map((w, i) => ({ label: dateShort(w.start).replace(/\.$/, ''), long: t('prog.week_of', { d: dateShort(w.start) }), v: w.sessions, current: i === weeks.length - 1 })),
      { fmt: v => tn('prog.n_sessions', v), goal: { value: goal, label: t('prog.goal', { n: goal }) },
        label: t('prog.per_week'), head: [t('chart.week'), t('chart.sessions')] })));
}

function recordsBlock() {
  const rec = [...records(state.history, EX).values()]
    .filter(r => r.e1rm > 0 || r.time > 0 || r.reps > 0)
    .sort((a, b) => new Date(b.date) - new Date(a.date)).slice(0, 8);
  return section(t('prog.records'),
    rec.length ? h('div', { class: 'list' }, rec.map(r => {
      const ex = EX.get(r.exId);
      const value = ex.unit === 'weight' ? `${weight(r.best.w)} × ${r.best.r}` : ex.unit === 'time' ? `${r.time} s` : tn('prog.reps', r.reps);
      return h('button', { type: 'button', class: 'row', 'data-ex': ex.id, onclick: () => openExercise(ex.id) },
        h('span', { class: 'row-main' }, h('strong', { text: L(ex.name) }), h('span', { class: 'row-sub', text: dateShort(r.date) })),
        h('span', { class: 'value', text: value }), icon('next', 18));
    })) : h('p', { class: 'empty', text: t('prog.records_none') }));
}

function bodyWeight() {
  const pts = state.weights.map(w => ({ t: new Date(w.d + 'T12:00:00').getTime(), v: fromKg(w.kg) }));
  const add = () => {
    const input = h('input', { type: 'number', inputmode: 'decimal', id: 'bw-input', step: 'any', min: '20', max: '400', placeholder: unitLabel(),
      value: state.weights.length ? String(fromKg(state.weights[state.weights.length - 1].kg)) : '', 'aria-label': t('prog.weight') });
    openSheet({
      title: t('prog.weight_add'), kind: 'dialog',
      build: close => [
        h('label', { class: 'field' }, h('span', { text: `${t('prog.weight')} (${unitLabel()})` }), input),
        h('div', { class: 'row-actions' },
          button(t('common.cancel'), close, { act: 'cancel' }),
          button(t('common.save'), () => {
            const kg = toKg(input.value);
            if (!(kg >= 20 && kg <= 400)) { toast(t('prog.weight_invalid')); return; }
            update(s => {
              s.weights = s.weights.filter(w => w.d !== today());
              s.weights.push({ d: today(), kg });
              s.weights.sort((a, b) => a.d.localeCompare(b.d));
              s.body.weight = Math.round(kg * 10) / 10;
            });
            close();
          }, { kind: 'primary', act: 'save' }))
      ]
    });
  };
  return section(t('prog.weight'),
    card({},
      lineChart(pts, { fmt: v => `${num(v, 1)} ${unitLabel()}`, fmtX: dateShort, fmtTick: v => num(v, 1), label: t('prog.weight'),
        head: [t('chart.date'), t('prog.weight')], empty: t('prog.weight_empty') }),
      button(t('prog.weight_add'), add, { icon: 'plus', act: 'add-weight' })));
}

function workoutDetail(w) {
  openSheet({
    title: L(w.name), id: 'workout-detail',
    build: close => [
      h('p', { class: 'lead', text: `${dateLong(w.end || w.start)} · ${minutes((new Date(w.end) - new Date(w.start)) / 1000)}` }),
      h('div', { class: 'list' }, w.items.map(it => {
        const ex = EX.get(it.exId);
        if (!ex) return null;
        return h('div', { class: 'row static' }, h('span', { class: 'row-main' }, h('strong', { text: L(ex.name) }),
          h('span', { class: 'row-sub', text: it.sets.map(x => ex.unit === 'weight' ? `${weight(x.w, false)} × ${x.r}` : ex.unit === 'time' ? `${x.r} s` : x.r).join('  ·  ') })));
      })),
      h('div', { class: 'row-actions' },
        button(t('hist.delete'), async () => {
          const ok = await confirmDialog({ title: t('hist.delete_title'), text: t('hist.delete_text'), yes: t('hist.delete'), danger: true });
          if (ok) { deleteWorkout(w.id); close(); }
        }, { icon: 'trash', kind: 'danger-ghost', act: 'delete' }),
        button(t('common.close'), close, { kind: 'primary', act: 'ok' }))
    ]
  });
}

function historyBlock() {
  const list = [...state.history].reverse();
  const row = w => {
    const v = volume(w);
    return h('button', { type: 'button', class: 'row', 'data-workout': w.id, onclick: () => workoutDetail(w) },
      h('span', { class: 'row-main' }, h('strong', { text: L(w.name) }),
        h('span', { class: 'row-sub', text: `${dateShort(w.end || w.start)} · ${tn('sum.sets_n', setCount(w))}${v ? ` · ${bigWeight(v)}` : ''}` })),
      icon('next', 18));
  };
  const all = () => openSheet({ title: t('hist.title'), id: 'history', build: () => h('div', { class: 'list' }, list.map(row)) });
  return section(t('hist.title'),
    list.length ? h('div', { class: 'list' }, list.slice(0, 5).map(row)) : h('p', { class: 'empty', text: t('hist.none') }),
    list.length > 5 ? button(tn('hist.all', list.length), all, { act: 'history-all' }) : null);
}

// Pass : équilibre musculaire (séries par muscle et par semaine, moyenne sur 4 semaines) et projection.
function passBlock() {
  const owned = can('balance');
  if (!owned) {
    return section(t('prog.extras'),
      h('button', { type: 'button', class: 'card row', 'data-act': 'balance', onclick: () => openPass('locked_feature') },
        h('span', { class: 'row-main' }, h('strong', {}, t('feat.balance'), passTag()), h('span', { class: 'row-sub', text: t('feat.balance.d') })), icon('next', 18)),
      h('button', { type: 'button', class: 'card row', 'data-act': 'forecast', onclick: () => openPass('locked_feature') },
        h('span', { class: 'row-main' }, h('strong', {}, t('feat.forecast'), passTag()), h('span', { class: 'row-sub', text: t('feat.forecast.d') })), icon('next', 18)));
  }
  const { sets } = muscleSets(state.history, EX, 4);
  const rows = MUSCLE_IDS.map(m => ({ label: L(MUSCLES[m]), v: Math.round(((sets[m] || []).reduce((a, b) => a + b, 0) / 4) * 10) / 10 }))
    .sort((a, b) => b.v - a.v);
  const best = [...records(state.history, EX).values()].filter(r => r.e1rm > 0).sort((a, b) => b.e1rm - a.e1rm).slice(0, 4)
    .map(r => ({ ex: EX.get(r.exId), f: forecast(exerciseSeries(state.history, EX.get(r.exId))) })).filter(x => x.f);
  return [
    section(t('feat.balance'),
      card({}, h('p', { class: 'fine', text: t('prog.balance_note') }),
        state.history.length ? rangeBars(rows, { range: [8, 20], fmt: v => num(v, 1),
          states: { low: t('prog.bal_low'), ok: t('prog.bal_ok'), high: t('prog.bal_high') } }) : h('p', { class: 'empty', text: t('hist.none') }))),
    section(t('feat.forecast'),
      best.length ? h('div', { class: 'list' }, best.map(x => h('div', { class: 'row static' },
        h('span', { class: 'row-main' }, h('strong', { text: L(x.ex.name) }),
          h('span', { class: 'row-sub', text: t('prog.forecast_line', { w: weight(x.f.value), n: x.f.weeks, d: weight(x.f.perWeek) }) })))))
        : h('p', { class: 'empty', text: t('prog.forecast_none') }),
      h('p', { class: 'fine', text: t('prog.forecast_note') }))
  ];
}

export function renderProgress(root) {
  put(root, pages(
    [screenHead(t('tab.progress'), t('prog.sub')),
    tiles(),
    weeksChart(),
    recordsBlock()],
    [bodyWeight(),
    historyBlock(),
    passBlock()]));
}
