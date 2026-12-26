// Le départ : une ouverture animée qui dit le prix d'abord, puis quatre questions, toutes facultatives,
// et le programme obtenu. Pas de compte, pas d'adresse e-mail, pas d'offre à la fin.
//
// Le fil conducteur est la barre : le « 0 » du prix est un disque, chaque réponse en ajoute un sur la
// petite barre d'en-tête, et chaque choix montre tout de suite ce qu'il change (vrais chiffres du programme).
// Les boutons sont actifs dès la première image : l'animation ne fait jamais attendre.

import { h, s, clear, button, iconButton } from './dom.js';
import { t, tn, lang, L } from '../i18n.js';
import { setProfile, skipOnboarding, EX, EXERCISES } from '../app.js';
import { PLACES, EQUIPMENT } from '../data/schema.js';
import { DEFAULT_PROFILE, DURATIONS, normalizeProfile, usable, prescribe, generateProgram, estimateMinutes, sessionMuscles } from '../core/program.js';
import { priceLabel, buzz, inApp } from '../native.js';
import { openPricing } from './pass.js';
import { bodyMap } from './bodymap.js';
import { clock, weekdayLetter } from './format.js';
import { player, seg, ease } from './motion.js';
import { buildIntro, INTRO, LAND } from './intro.js';
import { toneOf, plate } from './tones.js';

const HOME_GEAR = ['dumbbell', 'bench', 'pullup_bar', 'band', 'kettlebell', 'dip_bars'];
const QUESTIONS = 4;
// Exemple de semaine pour 2 à 6 séances (lundi = 0). Simple illustration : on s'entraîne quand on veut.
const WEEK = { 2: [0, 3], 3: [0, 2, 4], 4: [0, 1, 3, 4], 5: [0, 1, 2, 4, 5], 6: [0, 1, 2, 3, 4, 5] };
const MONDAY = Date.UTC(2024, 0, 1, 12);

let live = null;        // l'accueil affiché : un nouveau rendu de l'app ne le fait pas repartir de zéro
let introSeen = false;

// Texte dont seuls les caractères qui changent défilent (chiffres d'un compteur, d'une fourchette).
function roll(el, text) {
  const prev = el.dataset.v ?? null;
  if (prev === text) return;
  el.dataset.v = text;
  el.setAttribute('aria-label', text);
  clear(el);
  [...text].forEach((ch, i) => {
    const cell = h('span', { class: 'rc', 'aria-hidden': 'true' }, h('span', { class: 'rc-in', text: ch === ' ' ? '\u00a0' : ch }));
    const old = prev?.[i];
    if (prev !== null && old !== ch) {
      cell.classList.add('chg');
      cell.style.setProperty('--d', `${i * 28}ms`);
      if (old) cell.append(h('span', { class: 'rc-out', text: old === ' ' ? '\u00a0' : old }));
    }
    el.append(cell);
  });
}

// La progression : une petite barre qui se charge d'une paire de disques par question passée.
function stepBar(step, dir) {
  const svg = s('svg', { viewBox: '0 0 132 30', class: 'stepbar', role: 'img', 'aria-label': t('onb.step', { n: Math.min(step, QUESTIONS), total: QUESTIONS }) });
  svg.append(s('path', { d: 'M5 15H127', class: 'sb-bar' }));
  [24, 20, 16, 12].forEach((height, i) => {
    const state = i < step - 1 ? 'on' : i === step - 1 ? 'now' : 'off';
    const fresh = dir > 0 && i === step - 2;
    for (const side of [-1, 1]) {
      svg.append(s('rect', { x: 66 + side * (19 + i * 9) - 3, y: 15 - height / 2, width: 6, height, rx: 2.2,
        class: `sb-plate n${i} ${state} ${fresh ? `fresh ${side < 0 ? 'l' : 'r'}` : ''}`.trim() }));
    }
  });
  return svg;
}

// Repères colorés des choix : un disque par option, ou des barres pour le niveau.
const TONES = ['red', 'blue', 'yellow', 'green'];
const ring = tone => h('i', { class: `mark tone-${tone}`, 'aria-hidden': 'true' });
const bars = n => h('i', { class: 'mark bars tone-accent', 'aria-hidden': 'true' }, [1, 2, 3].map(k => h('i', { class: k <= n ? 'on' : '', style: `height:${10 + k * 8}px` })));

const tick = () => s('svg', { viewBox: '0 0 24 24', class: 'tick', 'aria-hidden': 'true' },
  s('circle', { cx: 12, cy: 12, r: 10 }), s('path', { d: 'M7.5 12.5l3 3 6-6.5' }));

// Choix unique en grandes lignes : la sélection se met à jour sur place, sans redessiner l'écran.
function optionList(items, get, set) {
  const list = h('div', { class: 'options', role: 'radiogroup' });
  const sync = () => [...list.children].forEach(b => {
    const on = b.dataset.v === String(get());
    b.classList.toggle('on', on);
    b.setAttribute('aria-checked', String(on));
  });
  for (const it of items) {
    list.append(h('button', { type: 'button', class: 'option', role: 'radio', 'data-v': String(it.value),
      onclick: () => { if (get() !== it.value) buzz(); set(it.value); sync(); } },
      it.mark || null,
      h('span', { class: 'option-text' }, h('strong', { text: it.label }), it.detail ? h('span', { text: it.detail }) : null),
      tick()));
  }
  sync();
  return list;
}

// Pastilles : `multi` pour cocher plusieurs valeurs, sinon une seule.
function chipList(items, isOn, pick, { big = false, multi = false } = {}) {
  const list = h('div', { class: `chips ${big ? 'big' : ''}`.trim() });
  const sync = () => [...list.children].forEach((b, i) => {
    const on = isOn(items[i].value);
    b.classList.toggle('on', on);
    b.setAttribute('aria-pressed', String(on));
  });
  for (const it of items) {
    list.append(h('button', { type: 'button', class: 'chip', 'data-v': String(it.value),
      onclick: () => { if (multi || !isOn(it.value)) buzz(); pick(it.value); sync(); } }, it.label));
  }
  sync();
  return list;
}

export function renderOnboarding(root, onDone) {
  if (live && root.contains(live.el)) { live.onDone = onDone; return; }

  const answers = { ...DEFAULT_PROFILE, equipment: [...DEFAULT_PROFILE.equipment] };
  const me = live = { el: null, onDone };
  let step = 0, dir = 1, intro = null;

  const leave = save => { intro?.stop(); live = null; save(); me.onDone(); };
  const finish = () => leave(() => setProfile(answers));
  const skipAll = () => leave(skipOnboarding);
  const go = to => { dir = to > step ? 1 : -1; step = to; draw(); };
  const show = el => { me.el = el; clear(root).append(el); root.scrollTop = 0; };

  // Ce que chaque réponse change, calculé avec les mêmes règles que le programme.
  const scheme = () => prescribe({ kind: 'compound', unit: 'weight' }, 'main', answers);
  const reach = () => EXERCISES.filter(e => usable(e, answers)).length;
  const preview = () => generateProgram(normalizeProfile(answers), EXERCISES, 0);

  function liveCard(update) {
    const big = h('strong', { class: 'roll' });
    const caption = h('span', { class: 'live-caption' });
    const extra = h('div', { class: 'live-extra' });
    const card = h('div', { class: 'onb-live iron' }, extra, big, caption);
    const refresh = () => update({ big: text => roll(big, text), caption: text => { caption.textContent = text; }, extra });
    refresh();
    return { card, refresh };
  }

  function question({ title, sub, card, content, nextLabel = t('common.continue') }) {
    show(h('div', { class: `onb step ${dir > 0 ? 'fwd' : 'back'}` },
      h('header', { class: 'onb-head' },
        iconButton('back', t('common.back'), () => go(step - 1), { act: 'back' }),
        stepBar(step, dir),
        h('button', { type: 'button', class: 'link', 'data-act': 'skip', onclick: () => go(step + 1) }, t('onb.skip'))),
      h('div', { class: 'onb-body' },
        h('div', { class: 'onb-title' }, h('h1', { text: title }), sub ? h('p', { class: 'lead', text: sub }) : null),
        card, content),
      h('footer', { class: 'onb-foot' },
        button(nextLabel, () => go(step + 1), { kind: 'primary', act: 'next', class: 'wide' }))));
  }

  function draw() {
    intro?.stop(); intro = null;
    if (step <= 0) return welcome();
    if (step > QUESTIONS) return ready();

    if (step === 1) {
      const { card, refresh } = liveCard(ui => {
        const p = scheme();
        ui.big(`${p.sets} × ${p.repMin}–${p.repMax}`);
        ui.caption(t('onb.live.goal', { rest: clock(p.rest) }));
      });
      return question({ title: t('onb.goal.title'), sub: t('onb.goal.sub'), card,
        content: optionList(['muscle', 'strength', 'fatloss', 'fitness'].map((g, i) => ({ value: g, label: t(`goal.${g}`), detail: t(`goal.${g}.d`), mark: ring(TONES[i]) })),
          () => answers.goal, g => { answers.goal = g; refresh(); }) });
    }

    if (step === 2) {
      const { card, refresh } = liveCard(ui => { ui.big(String(reach())); ui.caption(t('onb.live.count')); });
      return question({ title: t('onb.level.title'), sub: t('onb.level.sub'), card,
        content: optionList([1, 2, 3].map(l => ({ value: l, label: t(`level.${l}`), detail: t(`level.${l}.d`), mark: bars(l) })),
          () => answers.level, l => { answers.level = l; refresh(); }) });
    }

    if (step === 3) {
      const { card, refresh } = liveCard(ui => { ui.big(String(reach())); ui.caption(t('onb.live.gear')); });
      const gear = h('div', { class: 'gear' });
      const drawGear = () => {
        clear(gear);
        if (answers.place === 'gym') return;
        gear.append(
          h('p', { class: 'label', text: t('onb.place.gear') }),
          chipList(HOME_GEAR.map(q => ({ value: q, label: L(EQUIPMENT[q]) })), q => answers.equipment.includes(q), q => {
            answers.equipment = answers.equipment.includes(q) ? answers.equipment.filter(x => x !== q) : [...answers.equipment, q];
            refresh();
          }, { multi: true }),
          h('p', { class: 'fine', text: t('onb.place.none') }));
      };
      drawGear();
      return question({ title: t('onb.place.title'), sub: t('onb.place.sub'), card,
        content: h('div', { class: 'onb-stack' },
          optionList(Object.keys(PLACES).map((p, i) => ({ value: p, label: L(PLACES[p]), detail: t(`place.${p}.d`), mark: ring(TONES[(i + 1) % TONES.length]) })),
            () => answers.place, p => { answers.place = p; answers.equipment = [...PLACES[p].equipment]; drawGear(); refresh(); }),
          gear) });
    }

    // Le rythme : une semaine d'exemple s'allume, le découpage des séances s'écrit.
    const days = [0, 1, 2, 3, 4, 5, 6].map(i => h('span', { class: 'wk', style: `--i:${i}` }, h('i', {}), weekdayLetter(MONDAY + i * 864e5)));
    const { card, refresh } = liveCard(ui => {
      if (!ui.extra.firstChild) ui.extra.append(h('div', { class: 'week-row', 'aria-hidden': 'true' }, days));
      days.forEach((d, i) => d.classList.toggle('on', WEEK[answers.days].includes(i)));
      ui.big(`${answers.days} × ${answers.duration} min`);
      ui.caption(preview().sessions.map(x => L(x.name)).join(' · '));
    });
    return question({ title: t('onb.rhythm.title'), sub: t('onb.rhythm.sub'), card, nextLabel: t('onb.finish'),
      content: h('div', { class: 'onb-stack' },
        h('p', { class: 'label', text: t('onb.rhythm.days') }),
        chipList([2, 3, 4, 5, 6].map(d => ({ value: d, label: String(d) })), d => answers.days === d, d => { answers.days = d; refresh(); }, { big: true }),
        h('p', { class: 'label', text: t('onb.rhythm.duration') }),
        chipList(DURATIONS.map(d => ({ value: d, label: t('fmt.min', { n: d }) })), d => answers.duration === d, d => { answers.duration = d; refresh(); }, { big: true })) });
  }

  // L'ouverture : le prix d'abord. La scène se joue une fois ; un appui la termine (ou la rejoue).
  function welcome() {
    const price = priceLabel(lang());
    const sym = price.replace(/[\d\s.,\u00a0\u202f]/g, '') || '€';
    const symFirst = /^\D/.test(price.trim());
    const free = symFirst ? `${sym}0` : `0 ${sym}`;
    const up = text => text.toLocaleUpperCase(lang());
    const stage = buildIntro({ sym, symFirst, tail: up(t('intro.tail')), sign: up(t('intro.sign', { free })), label: t('intro.label', { free }) });

    const items = [1, 2, 3].map(i => h('li', { class: `p${i}` },
      h('i', { class: 'pm', 'aria-hidden': 'true' }),
      h('div', {}, h('strong', { text: t(`welcome.p${i}`) }), h('span', { text: t(`welcome.p${i}.d`, { price }) }))));
    const more = h('button', { type: 'button', class: 'link', 'data-act': 'pricing', onclick: openPricing }, t('welcome.pricing'));

    intro = player(time => {
      stage.render(time);
      items.forEach((li, i) => {
        const k = ease.out(seg(time, LAND[i], LAND[i] + 0.42));
        li.style.opacity = k;
        li.style.transform = k < 1 ? `translateY(${((1 - k) * 14).toFixed(1)}px)` : '';
      });
      more.style.opacity = seg(time, LAND[2] + 0.3, LAND[2] + 0.7);
    }, INTRO.duration, { cues: INTRO.cues, onCue: i => { if (inApp()) buzz(i === 0 ? 'MEDIUM' : 'LIGHT'); }, onEnd: () => { introSeen = true; } });
    stage.el.addEventListener('click', () => (intro.done ? intro.play(0) : intro.finish()));

    show(h('div', { class: 'onb welcome' },
      h('div', { class: 'onb-body' },
        h('h1', { class: 'sr-only', text: `Carrure. ${t('welcome.title')}` }),
        stage.el,
        h('ul', { class: 'promises' }, items),
        more),
      h('footer', { class: 'onb-foot' },
        button(t('welcome.start'), () => go(1), { kind: 'primary', act: 'start', class: 'wide' }),
        button(t('welcome.skip'), skipAll, { kind: 'ghost', act: 'skip-all', class: 'wide' }))));

    stage.measure();
    document.fonts?.ready.then(() => { stage.measure(); if (intro) intro.seek(intro.t); });
    intro.play(introSeen ? INTRO.duration : 0);
    (window.__carrure ||= {}).intro = intro;
  }

  // Le résultat : les séances de la semaine, et les muscles de la première qui s'allument un à un.
  function ready() {
    const program = preview();
    const first = program.sessions[0];
    const muscles = sessionMuscles(first.items, EX);
    const rank = new Map(muscles.map((m, i) => [m.muscle, i]));
    const strong = new Set(muscles.filter(m => m.load >= muscles[0].load * 0.5).map(m => m.muscle));
    const map = bodyMap({ classOf: m => (rank.has(m) ? (strong.has(m) ? 'hit' : 'hit2') : ''), label: t('onb.ready.map', { name: L(first.name) }) });
    map.querySelectorAll('.muscle').forEach(g => { if (rank.has(g.dataset.m)) g.style.setProperty('--d', `${450 + rank.get(g.dataset.m) * 90}ms`); });

    show(h('div', { class: 'onb step ready fwd' },
      h('header', { class: 'onb-head' },
        iconButton('back', t('common.back'), () => go(QUESTIONS), { act: 'back' }),
        stepBar(QUESTIONS + 1, dir),
        h('span', { class: 'onb-head-pad' })),
      h('div', { class: 'onb-body' },
        h('div', { class: 'onb-title' },
          h('h1', { text: t('onb.ready.title') }),
          h('p', { class: 'lead', text: tn('onb.ready.sub', program.sessions.length) })),
        h('div', { class: `ready-first iron tone-${toneOf(first.kind)}` },
          h('div', { class: 'ready-first-text' },
            h('span', { class: 'label', text: t('onb.ready.first') }),
            h('strong', { text: L(first.name) }),
            h('span', { class: 'row-sub', text: `${tn('plan.exercises', first.items.length)} · ${t('onb.ready.about', { n: estimateMinutes(first.items) })}` })),
          map),
        h('ol', { class: 'ready-week' }, program.sessions.map((session, i) => h('li', { style: `--i:${i}`, class: `tone-${toneOf(session.kind)}` },
          plate(i + 1, null, { small: true }),
          h('span', { class: 'row-main' }, h('strong', { text: L(session.name) }),
            h('span', { class: 'row-sub', text: `${tn('plan.exercises', session.items.length)} · ${t('onb.ready.about', { n: estimateMinutes(session.items) })}` })))))),
      h('footer', { class: 'onb-foot' },
        button(t('onb.ready.go'), finish, { kind: 'primary', act: 'next', class: 'wide' }),
        h('p', { class: 'fine center', text: t('onb.ready.note') }))));
  }

  draw();
}
