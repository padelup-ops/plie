// Le jeu : écrans, gestes, déroulement d'une nuit.

import { Sim, DT, TICK } from './sim.js';
import { LEVELS, CHAPTERS } from './levels.js';
import { SOLUTIONS } from './solutions.js';
import { PALETTES } from './palettes.js';
import { Renderer } from './render.js';
import { Sound } from './audio.js';
import { store, countBits } from './store.js';
import { i18n, t, tr, num } from './i18n.js';
import { $, el, star, mini, ICONS, moonSvg, toast, copy } from './ui.js';
import { today, shiftDay, moonOn } from './moon.js';
import { dailyLevel, dailyDates } from './daily.js';
import { makePrint, savePrint, longDate } from './print.js';
import { Workshop } from './editor.js';

const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
const snd = new Sound();
let R;
try { R = new Renderer($('scene')); R.still = still; } catch (e) { console.error(e); }

const G = {
  screen: 'title', level: null, sim: null, coef: 1, phase: null, kind: 'level',
  run: false, acc: 0, replay: null, k: 0, aim: null, drag: null, used: false, endAt: 0, shot: null, keys: {},
};

// ───────────── Une nuit ─────────────

/** Installe un niveau. replay : gestes du gardien, ou null si le joueur tient la lune. */
function start(level, { kind = 'level', replay = null, coef = 1, phase = null, screen = 'play' } = {}) {
  Object.assign(G, { level, kind, coef, phase, replay, k: 0, acc: 0, run: true, drag: null, used: false, endAt: 0, shot: null, aim: null });
  G.sim = new Sim(level, coef);
  G.aim = [G.sim.mx, G.sim.ms];
  R.raised = screen === 'title' && innerHeight > innerWidth;
  R.foot = 0;
  R.load(level, level.ch, phase);
  snd.setChapter(level.ch);
  show(screen);
  $('end').hidden = true;
  if (screen !== 'play') return;
  const i = LEVELS.indexOf(level);
  $('p-num').textContent = i >= 0 ? i + 1 : '';
  $('p-name').textContent = nameOf();
  slots();
  hint(replay ? t('watching') : tr(level.hint), replay ? 1e9 : 9000);
  $('nudge').classList.toggle('on', i === 0 && !replay && !store.data.done.premiere);
}

const nameOf = () => (G.kind === 'daily' ? longDate(G.level.date) : G.kind === 'mine' ? t('mine') : tr(G.level.name));
const restart = () => start(G.level, { kind: G.kind, coef: G.coef, phase: G.phase });

function slots() {
  const old = record()?.s || 0;
  $('slots').innerHTML = [0, 1, 2].map((i) => star(old & (1 << i) ? 'old' : '')).join('');
  $('slots').hidden = !G.level.stars.length;
  slotLabel();
}
function slotLabel() { $('slots').setAttribute('aria-label', `${G.sim.got} ${t('of')} ${G.level.stars.length} ${t('stars')}`); }
const record = () => (G.kind === 'daily' ? store.data.daily[G.level.date] : G.kind === 'level' ? store.data.done[G.level.id] : null);
const bits = (sim) => sim.stars.reduce((a, s, i) => a | (s.got ? 1 << i : 0), 0);

let hintTimer;
function hint(text, ms) {
  clearTimeout(hintTimer);
  $('hint').textContent = text || '';
  $('hint').classList.toggle('on', !!text);
  if (text && ms < 1e8) hintTimer = setTimeout(() => $('hint').classList.remove('on'), ms);
}

/** Le temps du gardien laisse un peu de marge au joueur. */
export function keeperTime(level) {
  const s = level.sol || SOLUTIONS[level.id];
  return s ? Math.ceil(s.t * 1.25 * 2) / 2 : null;
}

function finish(result) {
  const sim = G.sim;
  if (G.replay) {
    setTimeout(() => { if (G.sim === sim) { if (G.screen === 'title') attract(); else restart(); } }, result === 'won' ? 2600 : 400);
    return;
  }
  if (G.screen !== 'play') return;
  $('nudge').classList.remove('on');
  hint('');
  const won = result === 'won';
  let rec = null;
  if (won && G.kind === 'level') rec = store.record('done', G.level.id, bits(sim), sim.t);
  if (won && G.kind === 'daily') rec = store.record('daily', G.level.date, bits(sim), sim.t);
  if (!won) { snd.play(result); G.drag = null; sim.aim(sim.mx, 0); }
  setTimeout(() => { if (G.sim === sim && G.screen === 'play') endSheet(result, rec); }, won ? 1500 : 1300);
}

function endSheet(result, rec) {
  const { sim, level } = G;
  const won = result === 'won';
  const open = level.ports.every((p) => p.open);
  $('e-title').textContent = won ? t(open ? 'wonOpen' : 'won') : t(result);
  const i = LEVELS.indexOf(level);
  const last = won && i === LEVELS.length - 1;
  $('e-text').textContent = won ? (last ? t('endText') : '') : t(`${result}Text`);
  $('e-stars').innerHTML = won ? [0, 1, 2].slice(0, level.stars.length).map((k) => star(sim.stars[k]?.got ? 'on pop' : '')).join('') : '';
  const par = keeperTime(level);
  const dl = $('e-times');
  dl.replaceChildren();
  const line = (a, b, cls = '') => dl.append(el('dt', { class: cls, textContent: a }), el('dd', { class: cls, textContent: b }));
  if (won) {
    line(t('time'), `${num(sim.t)} s`);
    if (rec && !rec.first) line(t('best'), `${num(rec.t)} s`);
    if (par) line(t('keeper'), `${num(par)} s`);
    if (par && sim.t <= par) line(t('beat'), '✓', 'seal');
  }
  dl.hidden = !won;
  const main = $('e-main'); const more = $('e-more');
  main.replaceChildren(); more.replaceChildren();
  const big = (label, fn, red) => main.append(el('button', { class: `slip${red ? ' main' : ''}`, textContent: label, onclick: click(fn) }));
  const small = (label, fn) => more.append(el('button', { textContent: label, onclick: click(fn) }));
  if (won && G.kind === 'level' && !last) big(t('next'), () => play(i + 1), true);
  if (G.kind === 'daily' && won) big(t('copy'), shareDaily, true);
  if (G.kind === 'mine') big(t('edit'), () => shop.open(), won);
  big(t(won ? 'again' : 'retry'), restart, !won);
  if (won && (G.shot || G.shotting)) small(t('print'), keepPrint);
  if (level.sol || SOLUTIONS[level.id]) small(t('watch'), watch);
  small(G.kind === 'daily' ? t('daily') : G.kind === 'mine' ? t('back') : t('menu'), leave);
  $('end').hidden = false;
  if (won) snd.play('stamp');
  main.querySelector('.main')?.focus({ preventScroll: true });
}

function watch() {
  const s = G.level.sol || SOLUTIONS[G.level.id];
  start(G.level, { kind: G.kind, coef: G.coef, phase: G.phase, replay: s.moves });
}

function leave() {
  if (G.kind === 'daily') return daily(G.level.date);
  if (G.kind === 'mine') return shop.open();
  return map();
}

async function keepPrint() {
  try {
    const pic = await G.shotting;
    const s = bits(G.sim);
    const blob = await makePrint(pic, { title: nameOf(), sub: `${num(G.sim.t)} s`, stars: s });
    await savePrint(blob, `estran-${G.level.id}.png`);
    toast(t('saved'));
  } catch (e) { console.warn(e); toast(t('notSaved')); }
}

function play(i) { start(LEVELS[i]); }

function playDaily(date) {
  const L = dailyLevel(date);
  start(L, { kind: 'daily', coef: L.coef, phase: L.moonPhase });
}

/** Derrière le titre, le gardien joue tout seul. */
let show0 = Math.floor(Math.random() * 6);
function attract() {
  const list = ['premiere', 'arches', 'cloche', 'paire', 'baleine', 'chateau', 'grain', 'syzygie'];
  const id = list[show0++ % list.length];
  const L = LEVELS.find((l) => l.id === id);
  start(L, { kind: 'show', replay: SOLUTIONS[L.id]?.moves || [], screen: 'title' });
}

// ───────────── Écrans ─────────────

function show(name) {
  G.screen = name;
  document.body.dataset.screen = name;
  for (const id of ['title', 'map', 'daily', 'shop']) $(id).hidden = id !== name;
  if (name !== 'play') { $('end').hidden = true; hint(''); $('nudge').classList.remove('on'); }
}

const isDone = (i) => i >= 0 && !!store.data.done[LEVELS[i]?.id];
/** Une nuit s'ouvre dès que l'une des deux précédentes est réussie : on peut en sauter une. */
const isOpen = (i) => i === 0 || isDone(i) || isDone(i - 1) || (i > 1 && isDone(i - 2));
const nextLevel = () => { const i = LEVELS.findIndex((_, k) => !isDone(k) && isOpen(k)); return i < 0 ? 0 : i; };
const total = () => LEVELS.reduce((a, l) => a + countBits(store.data.done[l.id]?.s || 0), 0);

function home() {
  attract();
  texts();
}

function texts() {
  for (const n of document.querySelectorAll('[data-t]')) n.textContent = t(n.dataset.t);
  for (const n of document.querySelectorAll('[data-label]')) { n.setAttribute('aria-label', t(n.dataset.label)); n.innerHTML = ICONS[n.dataset.label]; }
  const n = nextLevel();
  const any = Object.keys(store.data.done).length;
  $('b-play').firstElementChild.textContent = t(any ? 'resume' : 'play');
  $('play-sub').textContent = tr(LEVELS[n].name);
  $('map-sub').textContent = `${total()} / ${LEVELS.length * 3} ${t('stars')}`;
  const d = moonOn(today());
  $('daily-sub').textContent = `${t('coef')} ${d.coef}`;
  $('o-sound').textContent = `${t('sound')} : ${t(store.data.sound ? 'on' : 'off')}`;
  $('o-music').textContent = `${t('music')} : ${t(store.data.music ? 'on' : 'off')}`;
}

// La place des six nuits de chaque chapitre dans le ciel
const SKY = [
  [[7, 66], [23, 30], [42, 56], [58, 18], [77, 48], [93, 20]],
  [[7, 78], [22, 38], [40, 16], [60, 16], [78, 38], [93, 78]],
  [[7, 22], [26, 14], [42, 52], [58, 80], [76, 60], [93, 74]],
  [[7, 50], [26, 16], [33, 78], [55, 48], [74, 16], [92, 62]],
  [[7, 26], [20, 62], [40, 82], [62, 74], [80, 44], [93, 66]],
];
const rgb = (c) => `rgb(${c.map((v) => Math.round(v * 255)).join(',')})`;

function map(focus) {
  show('map');
  G.run = false;
  const now = nextLevel();
  $('map-count').textContent = `${total()} / ${LEVELS.length * 3} ${t('stars')}`;
  $('chapters').replaceChildren(...CHAPTERS.map((c, ci) => {
    const p = PALETTES[ci];
    const list = LEVELS.map((l, i) => [l, i]).filter(([l]) => l.ch === ci);
    const lines = list.slice(1).map(([, i], k) => { const [a, b] = [SKY[ci][k], SKY[ci][k + 1]]; return `<line x1="${a[0]}%" y1="${a[1]}%" x2="${b[0]}%" y2="${b[1]}%" class="${isDone(i) && isDone(i - 1) ? 'on' : ''}"/>`; }).join('');
    const nodes = list.map(([l, i], k) => {
      const r = store.data.done[l.id];
      const open = isOpen(i);
      const b = el('button', {
        class: `node ${r ? 'done' : open ? (i === now ? 'now' : '') : 'lock'}`,
        'aria-label': `${t('night')} ${i + 1}, ${tr(l.name)}, ${countBits(r?.s || 0)} ${t('of')} 3 ${t('stars')}`,
        onclick: click(() => (open ? play(i) : toast(t('locked')))),
      }, el('b', { textContent: i + 1 }), el('i', { html: open ? [0, 1, 2].map((q) => mini(r && r.s & (1 << q))).join('') : '' }), el('span', { textContent: tr(l.name) }));
      b.style.left = `${SKY[ci][k][0]}%`; b.style.top = `${SKY[ci][k][1]}%`;
      return b;
    });
    const s = el('section', { class: 'chap' }, el('div', {}, el('h3', { textContent: tr(c.name) }), el('p', { textContent: tr(c.note) })), el('div', { class: 'sky' }, el('div', { html: `<svg>${lines}</svg>` }), ...nodes));
    s.style.cssText = `--top:${rgb(p.top)};--mid:${rgb(p.mid)};--low:${rgb(p.low)};--sea:${rgb(p.surf)}`;
    return s;
  }));
  const target = focus ?? LEVELS[now].ch;
  $('chapters').children[target]?.scrollIntoView({ block: innerHeight < 600 ? 'start' : 'center' });
  if (!target) $('map').scrollTop = 0;
}

// ───────────── Marée du jour ─────────────

function streak(date) {
  let n = 0;
  let d = store.data.daily[date] ? date : shiftDay(date, -1);
  while (store.data.daily[d]) { n++; d = shiftDay(d, -1); }
  return n;
}

function daily(date = today()) {
  show('daily');
  G.run = false;
  const m = moonOn(date);
  const rec = store.data.daily[date];
  const s = streak(today());
  const body = $('daily-body');
  const days = dailyDates(today(), 14);
  const gauge = el('b', { textContent: m.coef });
  gauge.style.left = `${4 + ((m.coef - 20) / 100) * 92}%`;
  body.replaceChildren(
    el('div', { class: 'moonrise' },
      el('div', { html: moonSvg(m.signed) }),
      el('div', {}, el('h3', { textContent: longDate(date) }), el('p', { textContent: `${t('phases')[m.name]}, ${t('tides')[m.tide]}` }),
        el('p', { textContent: rec ? `${t('done')}, ${countBits(rec.s)} ${t('of')} 3 ${t('stars')}, ${num(rec.t)} s` : t('notYet') }))),
    el('div', {}, el('p', { class: 'note', textContent: t('coef') }), el('div', { class: 'gauge' }, gauge), el('p', { class: 'note', textContent: t('coefNote') })),
    el('p', { textContent: t('dailyText'), style: 'margin:0' }),
    el('div', { class: 'row' }, el('button', { class: 'slip main', id: 'd-play', onclick: click(() => playDaily(date)) }, el('span', { textContent: t('dailyPlay') }), s ? el('small', { textContent: `${s} ${t(s > 1 ? 'streak' : 'streak1')}` }) : null),
      rec ? el('button', { class: 'slip', textContent: t('copy'), onclick: click(() => shareText(date, rec)) }) : null),
    el('h3', { textContent: t('archive'), style: 'font-size:24px' }),
    el('div', { class: 'days' }, ...days.map((d) => {
      const r = store.data.daily[d]; const q = moonOn(d);
      const [, mo, da] = d.split('-').map(Number);
      return el('button', { class: d === date ? 'on' : '', 'aria-label': longDate(d), onclick: click(() => daily(d)) }, el('span', { textContent: i18n.lang === 'fr' ? `${da}/${String(mo).padStart(2, '0')}` : `${da} ${new Date(2020, mo - 1, 1).toLocaleDateString('en-GB', { month: 'short' })}` }), el('div', { html: moonSvg(q.signed, 'm') }), el('i', { html: r ? [0, 1, 2].map((k) => mini(r.s & (1 << k))).join('') : '' }));
    })),
  );
  $('daily').scrollTop = 0;
}

async function shareText(date, rec) {
  const m = moonOn(date);
  const moon = ['🌑', '🌒', '🌓', '🌔', '🌕', '🌖', '🌗', '🌘'][m.name];
  const stars = [0, 1, 2].map((k) => (rec.s & (1 << k) ? '★' : '☆')).join('');
  const ok = await copy(`${t('share')} ${longDate(date)}\n${moon} ${t('coef').toLowerCase()} ${m.coef}\n${stars} ${num(rec.t)} s`);
  toast(t(ok ? 'copied' : 'copyFail'));
}
const shareDaily = () => shareText(G.level.date, { s: bits(G.sim), t: G.sim.t });

// ───────────── Gestes ─────────────

const canvas = $('scene');
canvas.addEventListener('pointerdown', (e) => {
  snd.wake();
  if (G.screen === 'shop') return shop.down(e);
  if (G.screen !== 'play' || G.drag) return;
  if (G.replay) { restart(); return; }
  if (G.sim.state !== 'play') return;
  try { canvas.setPointerCapture(e.pointerId); } catch { /* pointeur déjà parti */ }
  const [x, y] = R.toWorld(e.clientX, e.clientY);
  const v = R.view;
  const my = R.heightAt(G.sim.ms);
  const onMoon = Math.hypot(x - G.sim.mx, y - my) < v.R * 1.9;
  // Sur la lune : on la prend où on l'a touchée. Dans le ciel : elle vient sous le doigt.
  // Plus bas : l'écran sert de pavé tactile, le doigt ne cache rien.
  const pad = !onMoon && y < v.low - 1.4;
  G.drag = { id: e.pointerId, x, y, dx: onMoon ? G.sim.mx - x : 0, dy: onMoon ? my - y : 0, pad, ax: G.aim[0], ay: R.heightAt(G.aim[1]) };
  G.used = true;
  $('nudge').classList.remove('on');
  if (!pad) steer(x, y);
});
canvas.addEventListener('pointermove', (e) => {
  if (G.screen === 'shop') return shop.move(e);
  if (!G.drag || G.drag.id !== e.pointerId || G.screen !== 'play') return;
  const [x, y] = R.toWorld(e.clientX, e.clientY);
  steer(x, y);
});
const release = (e) => { if (G.screen === 'shop') shop.up(e); if (G.drag?.id === e.pointerId) G.drag = null; };
canvas.addEventListener('pointerup', release);
canvas.addEventListener('pointercancel', release);
canvas.addEventListener('contextmenu', (e) => e.preventDefault());

function steer(x, y) {
  const d = G.drag;
  const wx = d.pad ? d.ax + (x - d.x) * 1.35 : x + d.dx;
  const wy = d.pad ? d.ay + (y - d.y) * 1.35 : y + d.dy;
  G.aim = [Math.max(0, Math.min(G.level.w, wx)), R.strengthAt(wy)];
}

addEventListener('keydown', (e) => {
  if (/^(INPUT|TEXTAREA)$/.test(e.target.tagName)) return;
  if (e.key === 'Escape') { if (G.screen === 'play') leave(); else if (G.screen !== 'title') home(); return; }
  if (G.screen !== 'play') return;
  if (e.key.startsWith('Arrow') && G.sim.state === 'play') {
    e.preventDefault();
    if (G.replay) { restart(); return; }
    G.keys[e.key] = true; $('nudge').classList.remove('on'); snd.wake();
  }
  if (e.key === 'r' || e.key === 'R') restart();
});
addEventListener('keyup', (e) => { G.keys[e.key] = false; });

function click(fn) { return (e) => { snd.wake(); snd.play('tick'); fn(e); }; }
const on = (id, fn) => $(id).addEventListener('click', click(fn));
on('b-play', () => play(nextLevel()));
on('b-map', () => map());
on('b-daily', () => daily());
on('b-shop', () => shop.open());
on('b-back', leave);
on('b-retry', restart);
on('o-lang', () => { i18n.set(i18n.lang === 'fr' ? 'en' : 'fr'); store.data.lang = i18n.lang; store.save(); texts(); });
on('o-sound', () => { store.data.sound = !store.data.sound; snd.setOn(store.data.sound); store.save(); texts(); });
on('o-music', () => { store.data.music = !store.data.music; snd.setMusic(store.data.music); store.save(); texts(); });
for (const b of document.querySelectorAll('[data-go=title]')) b.addEventListener('click', click(home));

// ───────────── Boucle ─────────────

let last = 0;
let whale = 6;
const pace = { n: 0, sum: 0 };

function advance(dt) {
  const { sim } = G;
  if (G.keys.ArrowLeft || G.keys.ArrowRight || G.keys.ArrowUp || G.keys.ArrowDown) {
    const kx = (G.keys.ArrowRight ? 1 : 0) - (G.keys.ArrowLeft ? 1 : 0);
    const ky = (G.keys.ArrowDown ? 1 : 0) - (G.keys.ArrowUp ? 1 : 0);
    G.aim = [Math.max(0, Math.min(G.level.w, G.aim[0] + kx * 7 * dt)), Math.max(0, Math.min(1, G.aim[1] + ky * 1.6 * dt))];
  }
  G.acc += dt;
  while (G.acc >= DT) {
    G.acc -= DT;
    // Les commandes ne changent qu'aux ticks : la partie reste rejouable à l'identique.
    if (sim.step % TICK === 0 && sim.state === 'play') {
      if (G.replay) {
        const tick = sim.step / TICK;
        while (G.k < G.replay.length && G.replay[G.k][0] <= tick) { sim.aim(G.replay[G.k][1], G.replay[G.k][2]); G.k++; }
      } else sim.aim(G.aim[0], G.aim[1]);
    }
    sim.advance();
    if (sim.events.length) {
      for (const e of sim.events.splice(0)) event(e);
      if (G.sim !== sim) return;
    }
  }
}

function event(e) {
  const quiet = G.screen !== 'play';
  if (e.type === 'star') {
    R.pulse(e.x, e.y);
    if (!quiet) {
      snd.play('star', e.n);
      const node = $('slots').children[e.i];
      slotLabel();
      if (node) { const b = node.getBoundingClientRect(); const lit = () => node.classList.add('on', 'pop'); if (still) lit(); else R.fly(e.x, e.y, b.left + b.width / 2, b.top + b.height / 2, lit); }
    }
  } else if (e.type === 'bell') { R.pulse(e.x, G.sim.bells.find((b) => b.x === e.x).y + 1.2, [1, 0.8, 0.4]); if (!quiet) snd.play('bell'); } else if (e.type === 'bump') { if (!quiet) snd.play('bump', e.v); } else if (e.type === 'home') { R.pulse(e.x, G.sim.surfaceAt(e.x) + 0.8, [0.7, 1, 0.75]); if (!quiet) snd.play(e.kind === 'baleine' ? 'whale' : 'home', 1); if (!quiet && e.kind === 'baleine') snd.play('home'); } else if (e.type === 'won') { G.wantShot = !quiet && !G.replay; finish('won'); } else if (e.type === 'dawn' || e.type === 'castle') finish(e.type);
}

function hud() {
  const { sim, level } = G;
  const f = Math.min(1, sim.t / level.night);
  $('arc-on').style.strokeDasharray = `${f * 100} 100`;
  // même courbe que le tracé : Q entre (6,19), (60,-9), (114,19)
  const a = (1 - f) ** 2; const b = 2 * f * (1 - f); const c = f * f;
  $('arc-dot').setAttribute('cx', a * 6 + b * 60 + c * 114);
  $('arc-dot').setAttribute('cy', a * 19 - b * 9 + c * 19);
  if ($('nudge').classList.contains('on')) {
    const [x, y] = R.toScreen(sim.mx, R.heightAt(sim.ms));
    $('nudge').style.transform = `translate(${x}px, ${y}px)`;
  }
}

function frame(ts) {
  requestAnimationFrame(frame);
  const dt = Math.min(0.05, (ts - last) / 1000 || 0);
  last = ts;
  if (document.hidden) return;
  if (G.screen === 'map' || G.screen === 'daily') { snd.update(0.1, 0.1, 0); return; }
  if (!G.sim) return;
  if (G.screen === 'shop') shop.tick(dt);
  else if (G.run && $('end').hidden) advance(dt);
  else if (G.run) { G.sim.aim(G.sim.mx, 0.05); for (G.acc += dt; G.acc >= DT; G.acc -= DT) G.sim.advance(); G.sim.events.length = 0; }
  const { sim } = G;
  R.draw(sim, dt, ts / 1000);
  if (G.wantShot && sim.boats.every((b) => b.home)) { G.wantShot = false; G.shotting = createImageBitmap(canvas).then((b) => (G.shot = b)).catch(() => null); }
  if (G.screen === 'play') hud();
  let e = 0; let xe = 0;
  for (let i = 0; i < sim.n; i += 4) { const q = Math.min(3, Math.abs(sim.u[i])) * Math.min(1, sim.h[i]); e += q; xe += q * i; }
  snd.update((e / sim.n) * 4, sim.power, e ? (xe / e / sim.n) * 2 - 1 : 0);
  if (G.screen === 'play' && sim.boats.some((b) => b.kind === 'baleine' && !b.home) && (whale -= dt) < 0) { whale = 9 + Math.random() * 8; snd.play('whale', Math.random()); }
  // Si l'appareil peine, on dessine un peu moins fin.
  pace.sum += dt; if (++pace.n === 90) { const ms = (pace.sum / 90) * 1000; pace.n = 0; pace.sum = 0; if (ms > 25 && R.quality > 0.55 && !window.__sharp) { R.quality -= 0.15; R.resize(); } }
}

document.addEventListener('visibilitychange', () => { snd.hush(document.hidden); G.keys = {}; G.drag = null; });
let rt;
new ResizeObserver(() => { clearTimeout(rt); rt = setTimeout(() => { if (R && G.level) { R.resize(); R.decor = null; } }, 60); }).observe(canvas);

const shop = new Workshop({ G, get R() { return R; }, snd, store, show, start, click });

function boot(saved) {
  store.load(() => { texts(); if (G.screen === 'map') map(); });
  i18n.set(store.data.lang || i18n.guess());
  snd.on = store.data.sound; snd.music = store.data.music;
  if (!R) { document.body.replaceChildren(el('p', { id: 'nogl', textContent: t('nogl') })); return; }
  home();
  const back = LEVELS.findIndex((l) => l.id === saved?.id);
  if (back >= 0) play(back);
  requestAnimationFrame(frame);
}
// Une mise à jour de la page pendant une nuit : on revient sur la même.
const hot = window.claude?.hot;
hot?.snapshot?.(() => ({ id: G.screen === 'play' && G.kind === 'level' ? G.level.id : null }));
if (hot?.ready) hot.ready(boot); else boot(hot?.data);

window.estran = { G, R, play, playDaily, map, daily, home, shop, advance, store, LEVELS }; // pour les essais automatiques
