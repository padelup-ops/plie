// Aujourd'hui : la séance qui t'attend, la semaine en cours, la forme du jour, les conseils du coach
// et l'état de chaque muscle.

import { h, put, icon, button, iconButton } from './dom.js';
import { openSheet, screenHead, section, card, pages } from './shell.js';
import { t, tn, L } from '../i18n.js';
import { state, update, today } from '../store.js';
import { EX, app, nextSession, startWorkout, trainedToday, todayCheckin, isLightDay } from '../app.js';
import { MUSCLES, MUSCLE_IDS } from '../data/schema.js';
import { estimateMinutes, sessionMuscles } from '../core/program.js';
import { readiness, dayScore, LIGHT_BELOW } from '../core/recovery.js';
import { weekStart, weeklyStats, volume, setCount } from '../core/progression.js';
import { advise } from '../core/coach.js';
import { bodyMap } from './bodymap.js';
import { toneOf, plate } from './tones.js';
import { dateLong, weekdayLetter, weight, hoursLabel, minutes, bigWeight, repRange, num } from './format.js';
import { openWorkout } from './workout.js';

function weekStrip() {
  const start = weekStart(Date.now());
  const done = new Set(state.history.map(w => today(new Date(w.end || w.start))));
  const days = [];
  for (let i = 0; i < 7; i++) {
    const d = new Date(start); d.setDate(d.getDate() + i);
    const key = today(d);
    days.push(h('div', { class: `day ${done.has(key) ? 'done' : ''} ${key === today() ? 'now' : ''}` },
      h('span', { class: 'day-letter', text: weekdayLetter(d) }),
      h('span', { class: 'day-dot' }, done.has(key) ? icon('check', 14) : null)));
  }
  const n = weeklyStats(state.history, 1)[0].sessions;
  const goal = state.profile?.days || 3;
  return card({ class: 'week' },
    h('div', { class: 'week-days' }, days),
    h('p', { class: 'week-count' }, h('strong', { text: `${n} / ${goal}` }), ` ${t('today.week_sessions')}`));
}

function sessionCard() {
  const next = nextSession();
  if (!next) return null;
  const { session, index } = next;
  const done = trainedToday();
  const muscles = sessionMuscles(session.items, EX);
  const main = muscles.filter(m => m.load >= muscles[0].load * 0.5).map(m => m.muscle);
  const light = isLightDay();
  const body = [
    h('div', { class: 'session-top' },
      h('div', {},
        h('p', { class: 'eyebrow', text: done.length ? t('today.next') : t('today.session') }),
        h('h2', { class: 'session-name', text: L(session.name) }),
        h('p', { class: 'session-meta', text: `${tn('plan.exercises', session.items.length)} · ${main.slice(0, 3).map(m => L(MUSCLES[m])).join(', ')}` })),
      plate(estimateMinutes(session.items), 'min')),
    h('ol', { class: 'session-list' }, session.items.map(it => h('li', {},
      h('span', { text: L(EX.get(it.exId).name) }), h('span', { class: 'qty', text: `${it.sets} × ${repRange(it, EX.get(it.exId))}` })))),
    h('div', { class: 'row-actions stack' },
      button(light ? t('today.start_light') : t('today.start'), () => startWorkout({ index, light }), { kind: 'primary', icon: 'play', act: 'start', class: 'wide' }),
      h('div', { class: 'row-links' },
        h('button', { type: 'button', class: 'link', 'data-act': 'other', onclick: pickOther }, t('today.other')),
        h('button', { type: 'button', class: 'link', 'data-act': 'free', onclick: () => startWorkout({ exIds: [] }) }, t('today.free'))))
  ];
  return card({ class: `hero tone-${toneOf(session.kind)}` }, body);
}

function pickOther() {
  openSheet({
    title: t('today.other'),
    build: close => h('div', { class: 'list' }, state.program.sessions.map((sess, i) =>
      h('button', { type: 'button', class: 'row', 'data-session': String(i), onclick: () => { close(); startWorkout({ index: i, light: isLightDay() }); } },
        h('span', { class: 'row-main' }, h('strong', { text: L(sess.name) }),
          h('span', { class: 'row-sub', text: `${tn('plan.exercises', sess.items.length)} · ${t('fmt.about_min', { n: estimateMinutes(sess.items) })}` })),
        icon('play', 18))))
  });
}

function doneCard() {
  const done = trainedToday();
  if (!done.length) return null;
  const w = done[done.length - 1];
  const v = volume(w);
  return card({ class: 'done-card' },
    h('p', { class: 'state good' }, icon('check', 18), h('span', { text: t('today.done') })),
    h('p', { class: 'lead', text: `${L(w.name)} · ${tn('sum.sets_n', setCount(w))}${v ? ` · ${bigWeight(v)}` : ''} · ${minutes((new Date(w.end) - new Date(w.start)) / 1000)}` }));
}

function resumeBanner() {
  if (!state.active) return null;
  return h('button', { type: 'button', class: 'banner', 'data-act': 'resume', onclick: openWorkout },
    icon('timer', 20), h('span', {}, h('strong', { text: t('today.resume') }), h('span', { text: L(state.active.name) })), icon('next', 18));
}

function checkinCard() {
  const c = todayCheckin();
  const score = dayScore(c);
  const open = () => {
    const v = { sleep: c?.sleep ?? 7, energy: c?.energy ?? 3, soreness: c?.soreness ?? 2 };
    openSheet({
      title: t('checkin.title'), id: 'checkin',
      build: close => {
        const range = (key, min, max, step, label, fmt) => {
          const out = h('output', { for: `ci-${key}`, text: fmt(v[key]) });
          return h('label', { class: 'slider' }, h('span', { class: 'slider-top' }, h('span', { text: label }), out),
            h('input', { type: 'range', id: `ci-${key}`, min: String(min), max: String(max), step: String(step), value: String(v[key]),
              oninput: e => { v[key] = Number(e.target.value); out.textContent = fmt(v[key]); } }));
        };
        return [
          h('p', { class: 'lead', text: t('checkin.lead') }),
          range('sleep', 3, 10, 0.5, t('checkin.sleep'), x => t('checkin.hours', { n: num(x) })),
          range('energy', 1, 5, 1, t('checkin.energy'), x => t(`checkin.energy.${x}`)),
          range('soreness', 1, 5, 1, t('checkin.soreness'), x => t(`checkin.soreness.${x}`)),
          h('div', { class: 'row-actions' },
            button(t('common.cancel'), close, { act: 'cancel' }),
            button(t('common.save'), () => { update(s => { s.checkins[today()] = v; }); close(); }, { kind: 'primary', act: 'save' }))
        ];
      }
    });
  };
  if (score === null) {
    return h('button', { type: 'button', class: 'card row', 'data-act': 'checkin', onclick: open },
      h('span', { class: 'row-main' }, h('strong', { text: t('checkin.ask') }), h('span', { class: 'row-sub', text: t('checkin.ask.d') })), icon('next', 18));
  }
  const tone = score < LIGHT_BELOW ? 'care' : score < 70 ? 'ok' : 'good';
  return h('button', { type: 'button', class: 'card row', 'data-act': 'checkin', onclick: open },
    h('span', { class: `score ${tone}`, text: String(score) }),
    h('span', { class: 'row-main' }, h('strong', { text: t(`checkin.result.${tone}`) }), h('span', { class: 'row-sub', text: t(`checkin.result.${tone}.d`) })),
    icon('next', 18));
}

function coachCards() {
  const next = nextSession();
  const tips = advise({ history: state.history, program: state.program, nextIndex: next?.index ?? 0, checkin: todayCheckin(), byId: EX });
  if (!tips.length) return null;
  return section(t('coach.title'), h('div', { class: 'tips' }, tips.map(tip => {
    const p = { ...tip.params };
    if (p.exId) p.name = L(EX.get(p.exId).name);
    if (p.weight !== undefined) p.w = weight(p.weight);
    if (p.muscles) p.list = p.muscles.map(m => L(MUSCLES[m]).toLowerCase()).join(', ');
    const more = p.more > 0 ? ' ' + tn('coach.up_more', p.more) : '';
    return h('div', { class: `tip-card ${tip.tone}`, 'data-tip': tip.id },
      icon(tip.tone === 'go' ? 'up' : tip.tone === 'care' ? 'moon' : 'info', 20),
      h('p', { text: t(tip.key, p) + more }));
  })));
}

function recoveryBlock() {
  const state_ = readiness(state.history, EX);
  const sorted = MUSCLE_IDS.map(m => ({ m, ...state_[m] })).sort((a, b) => a.readiness - b.readiness);
  const busy = sorted.filter(x => x.state !== 'ready');
  const openDetail = () => openSheet({
    title: t('rec.title'), id: 'recovery',
    build: () => [
      h('p', { class: 'lead', text: t('rec.lead') }),
      h('ul', { class: 'rec-list' }, sorted.map(x => h('li', {},
        h('span', { class: `state-dot ${x.state}` }),
        h('span', { class: 'rec-name', text: L(MUSCLES[x.m]) }),
        h('span', { class: 'rec-state', text: x.state === 'ready' ? t('rec.ready') : `${t(`rec.${x.state}`)} · ${hoursLabel(x.hours)}` }))))
    ]
  });
  return section(t('rec.title'),
    card({ class: 'recovery' },
      bodyMap({ classOf: m => state_[m].state, label: t('rec.title'), captions: { front: t('rec.front'), back: t('rec.back') }, onPick: openDetail }),
      h('ul', { class: 'legend' },
        h('li', {}, h('span', { class: 'state-dot ready' }), t('rec.ready')),
        h('li', {}, h('span', { class: 'state-dot recovering' }), t('rec.recovering')),
        h('li', {}, h('span', { class: 'state-dot tired' }), t('rec.tired'))),
      h('p', { class: 'lead', text: !state.history.length ? t('rec.none')
        : busy.length ? t('rec.busy', { list: busy.slice(0, 4).map(x => L(MUSCLES[x.m]).toLowerCase()).join(', ') }) : t('rec.all_ready') }),
      button(t('rec.detail'), openDetail, { act: 'recovery-detail' })));
}

export function renderToday(root) {
  put(root, pages(
    [screenHead(t('tab.today'), dateLong(Date.now()),
      iconButton('gear', t('settings.title'), () => app.openSettings(), { act: 'settings' })),
    resumeBanner(),
    doneCard(),
    sessionCard()],
    [weekStrip(),
    checkinCard(),
    coachCards(),
    recoveryBlock()]));
}
