// Mise en page adaptative, écrans pliables compris (iPhone Duo déplié, iPad).
//
// Trois sources, de la plus précise à la plus robuste :
//  1. Viewport Segments (window.viewport.segments / visualViewport.segments) :
//     position exacte de la pliure. Sur Safari 27.1 c'est encore derrière un
//     réglage expérimental, donc on ne s'y fie jamais exclusivement.
//  2. Device Posture (navigator.devicePosture) : « folded » = téléphone plié
//     à mi-course (posé comme un mini-portable), « continuous » = à plat.
//  3. Repli géométrique : une fenêtre large et presque carrée (rapport <= 1,62
//     et petit côté >= 540 px CSS) est traitée comme deux panneaux. L'écran
//     interne du Duo (rapport ~1,42) y entre, l'écran externe non.
import { settings, onSettings } from './settings.js';

const listeners = new Set();
let state = { mode: 'single', posture: 'continuous', segments: null, w: 0, h: 0 };

function readSegments() {
  const segs = window.viewport?.segments ?? window.visualViewport?.segments;
  if (!segs || segs.length !== 2) return null;
  return [...segs].map((r) => ({ left: r.left, top: r.top, width: r.width, height: r.height }));
}

function compute() {
  const w = window.innerWidth, h = window.innerHeight;
  const segments = readSegments();
  const posture = navigator.devicePosture?.type === 'folded'
    || window.matchMedia?.('(device-posture: folded)').matches ? 'folded' : 'continuous';
  let mode = 'single';
  const short = Math.min(w, h), long = Math.max(w, h);
  const roomy = short >= 540 && long / short <= 1.62;
  if (settings.duo === 'dual' || (settings.duo === 'auto' && (segments || roomy))) {
    if (segments) mode = segments[0].left !== segments[1].left ? 'dual-h' : 'dual-v';
    else mode = w >= h ? 'dual-h' : 'dual-v';
  }
  return { mode, posture, segments, w, h };
}

function apply() {
  const next = compute();
  const changed = next.mode !== state.mode || next.posture !== state.posture
    || next.w !== state.w || next.h !== state.h;
  state = next;
  const b = document.body;
  b.dataset.layout = state.mode;
  b.dataset.posture = state.posture;
  b.dataset.duoSide = settings.duoSide;
  // Tailles des deux panneaux : celles des segments si connues, sinon moitié-moitié.
  const st = document.documentElement.style;
  if (state.segments && state.mode !== 'single') {
    const [a, c] = state.segments;
    const horiz = state.mode === 'dual-h';
    const sizeA = horiz ? a.width : a.height;
    const gap = horiz ? c.left - (a.left + a.width) : c.top - (a.top + a.height);
    st.setProperty('--pane-a', `${sizeA}px`);
    st.setProperty('--pane-gap', `${Math.max(0, gap)}px`);
  } else {
    st.setProperty('--pane-a', '1fr');
    st.setProperty('--pane-gap', '0px');
  }
  if (changed) for (const fn of listeners) fn(state);
}

export function initLayout() {
  apply();
  addEventListener('resize', apply);
  addEventListener('orientationchange', () => setTimeout(apply, 60));
  window.visualViewport?.addEventListener('resize', apply);
  screen.orientation?.addEventListener?.('change', apply);
  navigator.devicePosture?.addEventListener?.('change', apply);
  window.matchMedia?.('(device-posture: folded)').addEventListener?.('change', apply);
  onSettings(apply);
}

export const layout = () => state;
export function onLayout(fn) { listeners.add(fn); return () => listeners.delete(fn); }
export const isDual = () => state.mode !== 'single';
// Téléphone plié à mi-course : posture idéale pour le mode Balise.
export const isTabletop = () => state.posture === 'folded';
