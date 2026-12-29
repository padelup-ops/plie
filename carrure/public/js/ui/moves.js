// Les mouvements dessinés : le geste de l'exercice, en boucle, à l'encre et en aplats, muscles qui travaillent en couleur.
//
// Les fichiers de public/anim ne contiennent que des contours (tools/animations/convertir.py). L'app les remplit
// elle-même avec ses propres couleurs : net sur tous les écrans, juste dans les deux modes, et sans réseau.
// Mouvements : free-exercise-3d (domaine public, CC0) pour une partie, dessinés ici pour les autres.

import { h, icon } from './dom.js';
import { MOVES } from '../data/moves.js';
import { paintMove, readMove } from '../move-file.js';
import { reducedMotion } from './motion.js';
import { t } from '../i18n.js';
import { subscribe } from '../store.js';

export const hasMove = id => MOVES.has(id);

const cache = new Map();
function loadMove(id) {
  if (!cache.has(id)) {
    if (cache.size > 7) cache.delete(cache.keys().next().value);       // une séance en garde quelques-uns, pas tout le catalogue
    const wait = fetch(`anim/${id}.bin`).then(r => { if (!r.ok) throw new Error(String(r.status)); return r.arrayBuffer(); }).then(readMove);
    wait.catch(() => cache.delete(id));
    cache.set(id, wait);
  }
  return cache.get(id);
}

// Une seule horloge pour tous les dessins : redessiner un écran (cocher une série) ne relance pas le geste du début.
const born = performance.now();

// Le dessin animé d'un exercice. Il se charge seul, tourne tant qu'il est à l'écran, et s'arrête d'un toucher.
// opts : name (nom affiché de l'exercice), small (vignette). Si le fichier ne se lit pas, le cadre disparaît.
// free() dit si le geste peut tourner (core/offer.js). Sinon le dessin est fixe : offer(), s'il existe, est ce que fait
// un appui sur l'étiquette « Pass » ; sans lui (en pleine séance), c'est une simple image, et on ne vend rien.
export function moveFigure(id, { name, small = false, free = () => true, offer = null }) {
  const label = t('move.label', { name });
  const canvas = h('canvas', { 'aria-hidden': 'true' });
  let locked = !free();
  const badge = h('span', { class: 'mv-badge' }, icon('play', small ? 14 : 20));
  const btn = h(locked && !offer ? 'div' : 'button', { ...(locked && !offer ? { role: 'img' } : { type: 'button' }), class: `mv ${small ? 'small' : ''}`, 'data-move': id }, canvas,
    locked && !offer ? null : badge);
  let move = null, playing = !locked && !reducedMotion(), shown = -1, lag = 0, stopped = 0, nap = 0;

  const draw = f => {
    const w = canvas.clientWidth, hh = canvas.clientHeight, dpr = Math.min(3, window.devicePixelRatio || 1);
    if (!w || !hh) return;
    const W = Math.round(w * dpr), H = Math.round(hh * dpr);
    if (canvas.width !== W || canvas.height !== H) { canvas.width = W; canvas.height = H; }
    const g = canvas.getContext('2d'), css = getComputedStyle(btn), color = k => css.getPropertyValue(`--mv-${k}`).trim();
    const [x0, y0, x1, y1] = move.box, pad = small ? 16 : 34;
    const k = Math.min(W / (x1 - x0 + pad * 2), H / (y1 - y0 + pad * 2));
    g.setTransform(1, 0, 0, 1, 0, 0);
    g.clearRect(0, 0, W, H);
    g.setTransform(k, 0, 0, k, W / 2 - ((x0 + x1) / 2) * k, H / 2 - ((y0 + y1) / 2) * k);
    paintMove(g, move, f, color, ((small ? 1.1 : 1.6) * dpr) / k);
    shown = f;
    btn.dataset.frame = String(f);
  };

  const tick = () => {
    if (!btn.isConnected || !move || !playing) return;      // une image déjà demandée ne passe pas après la pause
    const f = Math.floor(((performance.now() - born - lag) / 1000) * move.fps) % move.frames.length;
    if (f !== shown) draw(f);
    if (playing) nap = setTimeout(() => requestAnimationFrame(tick), 500 / move.fps);
  };
  const run = on => {
    clearTimeout(nap);
    if (on && stopped) lag += performance.now() - stopped;
    stopped = on ? 0 : performance.now();
    playing = on;
    btn.classList.toggle('paused', !on);
    btn.classList.toggle('locked', locked);
    btn.setAttribute('aria-label', locked ? `${t('move.still', { name })}${offer ? `. ${t('move.unlock')}` : ''}` : `${label}. ${t(on ? 'move.pause' : 'move.play')}`);
    if (on) tick();
  };
  if (locked && offer) badge.append(h('b', { text: t('pass.tag') }));
  btn.addEventListener('click', () => { if (!locked) run(!playing); else offer?.(); });
  run(playing);
  if (locked) {
    // Le Pass vient d'être acheté, ou l'exercice d'entrer dans le programme : le dessin s'anime sur place.
    const off = subscribe(() => {
      if (!btn.isConnected) return off();
      if (!free()) return;
      off(); locked = false;
      badge.querySelector('b')?.remove();
      run(!reducedMotion());
    });
  }

  loadMove(id).then(m => {
    if (!btn.isConnected) return;
    move = m;
    if (playing) tick();
    else {
      // Sans animation, on montre le milieu du geste : c'est là qu'on le reconnaît. Le relancer repart de là.
      const f = Math.floor(m.frames.length * 0.4);
      draw(f);
      stopped = performance.now();
      lag = stopped - born - (f / m.fps) * 1000 - 1;
    }
    new ResizeObserver(() => { if (btn.isConnected && shown >= 0) draw(shown); }).observe(canvas);
  }).catch(() => btn.remove());
  return btn;
}
