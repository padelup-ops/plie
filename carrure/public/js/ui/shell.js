// Le cadre de l'app : onglets, panneaux qui montent du bas, confirmations, messages brefs.
// Les boîtes de dialogue sont dessinées par l'app (pas de alert/confirm du navigateur).

import { h, clear, icon, iconButton, button } from './dom.js';
import { t } from '../i18n.js';

const root = () => document.getElementById('sheets');
const stack = [];

// Ouvre un panneau. `build(close)` renvoie son contenu. La croix est toujours là, tout de suite ;
// l'arrière-plan et la touche Échap ferment aussi. Renvoie la fonction qui le ferme.
export function openSheet({ title, build, onClose, kind = '', id = null }) {
  const previous = document.activeElement;
  let closed = false;
  const close = () => {
    if (closed) return;
    closed = true;
    wrap.remove();
    stack.splice(stack.indexOf(entry), 1);
    if (!stack.length) document.body.classList.remove('sheet-open');
    onClose?.();
    try { previous?.focus?.({ preventScroll: true }); } catch { /* l'élément n'existe plus */ }
  };
  const body = h('div', { class: 'sheet-body' });
  const sheet = h('section', { class: `sheet ${kind}`.trim(), role: 'dialog', 'aria-modal': 'true', 'aria-label': title, tabindex: '-1', id },
    h('header', { class: 'sheet-head' },
      h('h2', { text: title }),
      iconButton('close', t('common.close'), close, { class: 'sheet-close', act: 'close' })),
    body);
  const wrap = h('div', { class: 'sheet-wrap' },
    h('div', { class: 'backdrop', onclick: close }), sheet);
  const entry = { close, sheet };
  stack.push(entry);
  body.append(...[build(close)].flat().filter(Boolean));
  root().append(wrap);
  document.body.classList.add('sheet-open');
  sheet.focus({ preventScroll: true });
  return close;
}

export function closeAllSheets() {
  for (const e of [...stack].reverse()) e.close();
}

export const sheetCount = () => stack.length;

document.addEventListener('keydown', e => {
  if (e.key === 'Escape' && stack.length) { e.preventDefault(); stack[stack.length - 1].close(); }
});

// Question à deux réponses. Renvoie une promesse : true si la personne confirme.
export function confirmDialog({ title, text, yes, no, danger = false }) {
  return new Promise(resolve => {
    let answer = false;
    openSheet({
      title, kind: 'dialog', onClose: () => resolve(answer),
      build: close => [
        text ? h('p', { class: 'lead', text }) : null,
        h('div', { class: 'row-actions' },
          button(no || t('common.cancel'), close, { kind: 'ghost', act: 'no' }),
          button(yes || t('common.ok'), () => { answer = true; close(); }, { kind: danger ? 'danger' : 'primary', act: 'yes' }))
      ]
    });
  });
}

let toastTimer = null;
export function toast(text) {
  const el = document.getElementById('toast');
  el.textContent = text;
  el.classList.add('on');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => el.classList.remove('on'), 2600);
}

export const TABS = [
  { id: 'today', icon: 'today', label: 'tab.today' },
  { id: 'plan', icon: 'plan', label: 'tab.plan' },
  { id: 'library', icon: 'library', label: 'tab.library' },
  { id: 'progress', icon: 'progress', label: 'tab.progress' },
  { id: 'food', icon: 'food', label: 'tab.food' }
];

export function renderTabs(current, onPick) {
  const nav = clear(document.getElementById('tabs'));
  for (const tab of TABS) {
    nav.append(h('button', { type: 'button', class: tab.id === current ? 'on' : '', 'data-tab': tab.id,
      'aria-current': tab.id === current ? 'page' : null, onclick: () => onPick(tab.id) },
      icon(tab.icon, 24), h('span', { text: t(tab.label) })));
  }
}

// En-tête d'un écran : titre, sous-titre facultatif, actions à droite.
export function screenHead(title, sub, ...actions) {
  return h('header', { class: 'screen-head' },
    h('div', {}, h('h1', { text: title }), sub ? h('p', { class: 'sub', text: sub }) : null),
    actions.length ? h('div', { class: 'head-actions' }, actions) : null);
}

// Un écran en deux pages : côte à côte sur l'iPhone Duo ouvert (la gouttière tombe sur la pliure),
// l'une au-dessus de l'autre quand il est posé à moitié plié, et simplement à la suite partout ailleurs.
// Le découpage est fait par css/duo.css : sur un iPhone, ces deux enveloppes ne changent rien.
export function pages(first, second) {
  return [h('div', { class: 'page a' }, first), h('div', { class: 'page b' }, second)];
}

export function section(title, ...children) {
  return h('section', { class: 'block' }, title ? h('h2', { class: 'block-title', text: title }) : null, children);
}

export function card(props, ...children) {
  return h('div', { ...props, class: `card ${props?.class || ''}`.trim() }, children);
}
