// FOLDVIEW CLOCK : le site. Le film du début est une vidéo ; les deux démonstrations rejouent des suites d'images
// rendues sur le modèle 3D : le pointeur joue la tête (Fig. 2), le doigt fait tourner l'appareil (Fig. 3).
(() => {
  'use strict';
  const ASSETS = document.currentScript.dataset.assets || 'assets/';
  // L'empreinte du rendu : les images gardent leur nom, l'adresse change quand elles changent.
  const V = document.currentScript.dataset.version ? '?v=' + document.currentScript.dataset.version : '';
  const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const pad = n => String(n).padStart(3, '0');
  const clamp = (x, a, b) => Math.max(a, Math.min(b, x));

  // Le film : pas de mouvement pour qui n'en veut pas.
  const film = document.querySelector('.hero video');
  if (film && still) { film.removeAttribute('autoplay'); film.pause(); }

  /**
   * Une suite d'images dans un canvas. Rien n'est dessiné tant que l'image voulue ne change pas : un seul
   * drawImage par changement, dans un canvas à la taille des images.
   */
  class Sequence {
    constructor(canvas, urls) {
      this.canvas = canvas;
      this.context = canvas.getContext('2d');
      this.urls = urls;
      this.images = new Array(urls.length).fill(null);
      this.shown = -1;
      this.wanted = 0;
      this.started = false;
      new ResizeObserver(() => this.resize()).observe(canvas);
      this.resize();
    }

    /** Charge `first`, puis une image sur huit, sur quatre, sur deux, puis toutes : la suite est utilisable tout de suite. */
    load(first = 0) {
      if (this.started) return;
      this.started = true;
      const order = [first];
      for (const step of [8, 4, 2, 1]) for (let i = 0; i < this.urls.length; i += step) if (!order.includes(i)) order.push(i);
      let next = 0;
      const more = () => {
        if (next >= order.length) return;
        const index = order[next++];
        const image = new Image();
        image.decoding = 'async';
        image.src = this.urls[index];
        const done = () => { this.images[index] = image; if (this.shown !== this.wanted) this.draw(this.wanted); more(); };
        // Décodée d'avance : le dessin ne fait plus attendre.
        (image.decode ? image.decode() : Promise.reject()).then(done, () => { image.complete && image.naturalWidth ? done() : (image.onload = done, image.onerror = more); });
      };
      for (let lane = 0; lane < 6; lane++) more();
    }

    resize() {
      const ratio = Math.min(devicePixelRatio || 1, 2);
      const w = Math.min(Math.round(this.canvas.clientWidth * ratio), 1200);
      const h = Math.round(w * this.canvas.clientHeight / Math.max(1, this.canvas.clientWidth));
      if (!w || !h || (w === this.canvas.width && h === this.canvas.height)) return;
      this.canvas.width = w;
      this.canvas.height = h;
      this.shown = -1;
      this.draw(this.wanted);
    }

    /** L'image chargée la plus proche de celle qu'on veut. */
    nearest(index) {
      for (let d = 0; d < this.images.length; d++) {
        if (this.images[index - d]) return index - d;
        if (this.images[index + d]) return index + d;
      }
      return -1;
    }

    draw(index) {
      this.wanted = clamp(Math.round(index), 0, this.urls.length - 1);
      const have = this.nearest(this.wanted);
      if (have < 0 || have === this.shown) return;
      this.shown = have;
      const image = this.images[have], cw = this.canvas.width, ch = this.canvas.height;
      // L'image couvre la planche : on en coupe les côtés si la planche est moins large qu'elle.
      const scale = Math.max(cw / image.naturalWidth, ch / image.naturalHeight);
      const sw = cw / scale, sh = ch / scale;
      this.context.clearRect(0, 0, cw, ch);
      this.context.drawImage(image, (image.naturalWidth - sw) / 2, (image.naturalHeight - sh) / 2, sw, sh, 0, 0, cw, ch);
    }
  }

  const loops = [];

  // MARK: Fig. 2 : le pointeur joue la tête

  const look = document.querySelector('.lab.look');
  if (look) {
    const NX = Number(look.dataset.columns), NY = Number(look.dataset.rows);
    // Les rangées (hauteur de la tête) à la file, chacune de NX images (de gauche à droite).
    const urls = [];
    for (let j = 0; j < NY; j++) for (let i = 0; i < NX; i++) urls.push(`${ASSETS}seq/look-${j}-${pad(i)}.webp${V}`);
    const sequence = new Sequence(look.querySelector('canvas'), urls);
    const read = document.querySelector('[data-read="look"]');
    let tx = 0, ty = 0, x = 0, y = 0, used = false;
    const point = event => {
      const box = look.getBoundingClientRect();
      tx = clamp((event.clientX - box.left) / box.width * 2 - 1, -1, 1);
      ty = clamp(1 - (event.clientY - box.top) / box.height * 2, -1, 1);
      if (!used) { used = true; look.classList.add('used'); }
    };
    look.addEventListener('pointermove', point);
    look.addEventListener('pointerdown', point);
    const sign = v => (v > 0 ? '+' : v < 0 ? '−' : ' ') + String(Math.abs(v)).padStart(2, '0');
    loops.push({ element: look, sequence, first: (NY >> 1) * NX + (NX >> 1), tick: time => {
      // Tant que personne n'y touche, la tête se promène toute seule.
      if (!used && !still) { tx = Math.sin(time / 1700) * 0.8; ty = Math.sin(time / 2600) * 0.45; }
      x += (tx - x) * 0.2;
      y += (ty - y) * 0.2;
      const row = clamp(Math.round((1 - y) / 2 * (NY - 1)), 0, NY - 1), column = Math.round((x + 1) / 2 * (NX - 1));
      sequence.draw(row * NX + column);
      if (read) read.textContent = `x ${sign(Math.round(x * 23))} cm   y ${sign(Math.round(y * 10))} cm`;
    } });
  }

  // MARK: Fig. 3 : on fait tourner l'appareil du doigt

  const turn = document.querySelector('.lab.turn');
  if (turn) {
    const N = Number(turn.dataset.frames);
    const sequence = new Sequence(turn.querySelector('canvas'), Array.from({ length: N }, (_, i) => `${ASSETS}seq/turn-${pad(i)}.webp${V}`));
    const read = document.querySelector('[data-read="turn"]');
    let angle = 0.08, speed = 0, held = false, lastX = 0, used = false;
    turn.addEventListener('pointerdown', event => {
      held = true; lastX = event.clientX; speed = 0; used = true;
      turn.setPointerCapture(event.pointerId);
      turn.classList.add('held', 'used');
    });
    turn.addEventListener('pointermove', event => {
      if (!held) return;
      // Glisser vers la droite fait tourner l'appareil vers la droite : la caméra, elle, part à gauche.
      const step = (event.clientX - lastX) / turn.clientWidth * 0.8;
      lastX = event.clientX;
      angle -= step;
      speed = -step;
    });
    const release = () => { held = false; turn.classList.remove('held'); };
    turn.addEventListener('pointerup', release);
    turn.addEventListener('pointercancel', release);
    turn.addEventListener('keydown', event => {
      if (event.key === 'ArrowLeft') { angle += 1 / N; used = true; turn.classList.add('used'); }
      if (event.key === 'ArrowRight') { angle -= 1 / N; used = true; turn.classList.add('used'); }
    });
    loops.push({ element: turn, sequence, first: Math.round(0.08 * N), tick: () => {
      if (!held) {
        angle += speed;
        speed *= 0.95;
        if (!used && !still) angle += 0.0007;
      }
      const part = ((angle % 1) + 1) % 1;
      sequence.draw(Math.round(part * N) % N);
      if (read) read.textContent = String(Math.round(part * 360) % 360).padStart(3, '0') + '°';
    } });
  }

  // MARK: Ce qui n'est pas à l'écran ne charge pas et ne tourne pas

  const active = new Set();
  let running = false;
  const frame = time => {
    for (const loop of active) loop.tick(time);
    if (active.size) requestAnimationFrame(frame); else running = false;
  };
  const watch = new IntersectionObserver(entries => {
    for (const entry of entries) {
      const loop = loops.find(l => l.element === entry.target);
      if (entry.isIntersecting) { loop.sequence.load(loop.first); active.add(loop); } else active.delete(loop);
    }
    if (active.size && !running) { running = true; requestAnimationFrame(frame); }
  }, { rootMargin: '40% 0px' });
  for (const loop of loops) watch.observe(loop.element);
})();
