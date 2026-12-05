// FOLDVIEW CLOCK : le site. Trois suites d'images filmées sur le modèle 3D, rejouées dans des <canvas> :
// le début défile avec la page, le regard suit le pointeur, la rotation suit le doigt.
(() => {
  'use strict';
  const BG = '#05070c';
  const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const pad = n => String(n).padStart(3, '0');
  const clamp = (x, a, b) => Math.max(a, Math.min(b, x));
  const smooth = (a, b, x) => { const t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };

  /** Une suite d'images dessinée dans un canvas. Les images se chargent de loin en loin d'abord, puis le reste. */
  class Sequence {
    constructor(canvas, urls, fit = 0.56) {
      this.canvas = canvas;
      this.context = canvas.getContext('2d');
      this.urls = urls;
      this.images = new Array(urls.length).fill(null);
      this.fit = fit;       // la part de la largeur de l'image qui doit toujours rester visible (l'appareil est au milieu)
      this.shown = -1;
      this.wanted = 0;
      this.started = false;
      this.dx = 0;          // décalage de l'image, en part de la largeur et de la hauteur du cadre
      this.dy = 0;
      this.zoom = 1;
      this.moved = false;
      new ResizeObserver(() => this.resize()).observe(canvas);
      this.resize();
    }

    /** Commence à charger : d'abord `first`, puis une image sur huit, sur quatre, sur deux, puis toutes. */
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
        image.onload = () => { this.images[index] = image; if (this.shown !== this.wanted) this.draw(this.wanted, true); more(); };
        image.onerror = more;
        image.src = this.urls[index];
      };
      for (let lane = 0; lane < 6; lane++) more();
    }

    resize() {
      const ratio = Math.min(devicePixelRatio || 1, 2);
      const w = Math.round(this.canvas.clientWidth * ratio), h = Math.round(this.canvas.clientHeight * ratio);
      if (!w || !h || (w === this.canvas.width && h === this.canvas.height)) return;
      this.canvas.width = w;
      this.canvas.height = h;
      this.draw(this.wanted, true);
    }

    /** Décale et agrandit l'image dans son cadre (pour laisser la place au texte). */
    place(dx, dy, zoom) {
      if (Math.abs(dx - this.dx) + Math.abs(dy - this.dy) + Math.abs(zoom - this.zoom) < 0.0005) return;
      this.dx = dx; this.dy = dy; this.zoom = zoom;
      this.moved = true;
    }

    /** L'image chargée la plus proche de celle qu'on veut. */
    nearest(index) {
      for (let d = 0; d < this.images.length; d++) {
        if (this.images[index - d]) return index - d;
        if (this.images[index + d]) return index + d;
      }
      return -1;
    }

    draw(index, force = false) {
      this.wanted = clamp(Math.round(index), 0, this.urls.length - 1);
      const have = this.nearest(this.wanted);
      if (have < 0 || (have === this.shown && !force && !this.moved)) return;
      this.shown = have;
      this.moved = false;
      const image = this.images[have], c = this.context, cw = this.canvas.width, ch = this.canvas.height;
      // L'image couvre le cadre ; sur un écran étroit, elle rétrécit pour que l'appareil reste entier.
      const scale = Math.min(Math.max(cw / image.width, ch / image.height), cw / (image.width * this.fit)) * this.zoom;
      const w = image.width * scale, h = image.height * scale, x = (cw - w) / 2 + this.dx * cw, y = (ch - h) / 2 + this.dy * ch;
      c.fillStyle = BG;
      c.fillRect(0, 0, cw, ch);
      c.drawImage(image, x, y, w, h);
      // Les bords de l'image se fondent dans le fond de la page.
      const fade = (x0, y0, x1, y1, rx, ry, rw, rh) => {
        const g = c.createLinearGradient(x0, y0, x1, y1);
        for (const [at, alpha] of [[0, 1], [0.2, 0.86], [0.4, 0.6], [0.6, 0.33], [0.8, 0.11], [1, 0]]) g.addColorStop(at, `rgba(5,7,12,${alpha})`);
        c.fillStyle = g;
        c.fillRect(rx, ry, rw, rh);
      };
      const m = Math.round(h * 0.2), n = Math.round(w * 0.2);
      if (y > 0.5) fade(0, y, 0, y + m, 0, y - 1, cw, m + 1);
      if (y + h < ch - 0.5) fade(0, y + h, 0, y + h - m, 0, y + h - m, cw, m + 1);
      if (x > 0.5) fade(x, 0, x + n, 0, x - 1, 0, n + 1, ch);
      if (x + w < cw - 0.5) fade(x + w, 0, x + w - n, 0, x + w - n, 0, n + 1, ch);
    }
  }

  const list = (name, count) => Array.from({ length: count }, (_, i) => `${ASSETS}seq/${name}-${pad(i)}.webp`);
  const ASSETS = document.currentScript.dataset.assets || 'assets/';

  // MARK: L'en-tête

  const top = document.querySelector('.top');
  const onScroll = () => top && top.classList.toggle('solid', scrollY > innerHeight * 0.6);

  // MARK: Le début : l'appareil se déplie pendant qu'on défile

  const hero = document.querySelector('.hero');
  let heroTick = () => {};
  if (hero) {
    const N = Number(hero.dataset.frames || 84);
    const sequence = new Sequence(hero.querySelector('canvas'), list('hero', N), 0.66);
    sequence.load(0);
    const beats = [...hero.querySelectorAll('.beat')];
    // Quand chaque texte apparaît et disparaît (en part du défilement).
    const windows = [[-1, 0.0, 0.10, 0.19], [0.24, 0.31, 0.46, 0.54], [0.64, 0.71, 2, 3]];
    const hint = hero.querySelector('.scrollhint');
    const readX = hero.querySelector('[data-read="x"]'), readA = hero.querySelector('[data-read="a"]');
    let current = -1;
    heroTick = () => {
      const span = hero.offsetHeight - innerHeight;
      const target = still ? 0.8 : clamp(-hero.getBoundingClientRect().top / span, 0, 1);
      current = current < 0 ? target : current + (target - current) * 0.16;
      if (Math.abs(target - current) < 0.0004) current = target;
      // L'appareil s'écarte du texte : à droite du titre, puis d'un côté et de l'autre ; sur un écran étroit, dessous.
      const seenAt = i => smooth(windows[i][0], windows[i][1], current) * (1 - smooth(windows[i][2], windows[i][3], current));
      const s0 = still ? 0 : seenAt(0), s1 = still ? 0 : seenAt(1), s2 = still ? 0 : seenAt(2);
      if (innerWidth > 960) sequence.place(0.20 * s0 + 0.15 * s1 - 0.15 * s2, 0.03 * s0, 1 - 0.16 * s0);
      else sequence.place(0, 0.19 * s0 - 0.10 * Math.max(s1, s2), 1 - 0.12 * s0);
      sequence.draw(current * (N - 1));
      beats.forEach((beat, i) => {
        const [a, b, c, d] = windows[i];
        const seen = still ? 1 : smooth(a, b, current) * (1 - smooth(c, d, current));
        beat.style.opacity = seen.toFixed(3);
        beat.style.transform = `translateY(${((1 - smooth(a, b, current)) * 26 - smooth(c, d, current) * 26).toFixed(1)}px)`;
      });
      if (hint) hint.style.opacity = current > 0.03 ? 0 : 1;
      // Les mesures affichées : l'angle de l'écran et la position de la tête, telles que le film les joue.
      if (readA) readA.textContent = String(Math.round(9 + 61 * smooth(0.10, 0.56, current))).padStart(2, '0') + '°';
      if (readX) {
        const sway = smooth(0.60, 0.70, current) * (1 - smooth(0.94, 1, current));
        const x = Math.round(21 * sway * Math.sin(Math.max(0, (current - 0.62) / 0.38) * 2 * Math.PI));
        readX.textContent = (x > 0 ? '+' : x < 0 ? '−' : ' ') + String(Math.abs(x)).padStart(2, '0') + ' cm';
      }
    };
  }

  // MARK: Le regard : le pointeur joue la tête

  const look = document.querySelector('.lab.look');
  let lookTick = () => {};
  if (look) {
    const NX = Number(look.dataset.columns || 25), NY = Number(look.dataset.rows || 3);
    // Une seule suite : les rangées (hauteur de la tête) à la file, chacune de NX images (de gauche à droite).
    const urls = [];
    for (let j = 0; j < NY; j++) for (let i = 0; i < NX; i++) urls.push(`${ASSETS}seq/look-${j}-${pad(i)}.webp`);
    const sequence = new Sequence(look.querySelector('canvas'), urls, 0.7);
    const cross = look.querySelector('.cross');
    const readX = look.querySelector('[data-read="x"]'), readY = look.querySelector('[data-read="y"]');
    let tx = 0, ty = 0, x = 0, y = 0, used = false;
    const point = event => {
      const box = look.getBoundingClientRect();
      tx = clamp((event.clientX - box.left) / box.width * 2 - 1, -1, 1);
      ty = clamp(1 - (event.clientY - box.top) / box.height * 2, -1, 1);
      if (!used) { used = true; look.classList.add('used'); }
      if (cross) { cross.style.left = `${event.clientX - box.left}px`; cross.style.top = `${event.clientY - box.top}px`; }
    };
    look.addEventListener('pointermove', point);
    look.addEventListener('pointerdown', point);
    lookTick = time => {
      // Tant que personne n'y touche, la tête se promène toute seule.
      if (!used && !still) { tx = Math.sin(time / 1900) * 0.85; ty = Math.sin(time / 2700) * 0.5; }
      x += (tx - x) * 0.12;
      y += (ty - y) * 0.12;
      const row = clamp(Math.round((1 - y) / 2 * (NY - 1)), 0, NY - 1), column = Math.round((x + 1) / 2 * (NX - 1));
      sequence.draw(row * NX + column);
      if (readX) readX.textContent = (x >= 0 ? '+' : '−') + String(Math.abs(Math.round(x * 23))).padStart(2, '0') + ' cm';
      if (readY) readY.textContent = (y >= 0 ? '+' : '−') + String(Math.abs(Math.round(y * 10))).padStart(2, '0') + ' cm';
    };
    look.sequence = sequence;
  }

  // MARK: La rotation : on fait tourner l'appareil du doigt

  const turn = document.querySelector('.lab.turn');
  let turnTick = () => {};
  if (turn) {
    const N = Number(turn.dataset.frames || 60);
    const sequence = new Sequence(turn.querySelector('canvas'), list('turn', N), 0.74);
    const read = turn.querySelector('[data-read="az"]');
    let angle = 0.09, speed = 0, held = false, lastX = 0, used = false;
    turn.addEventListener('pointerdown', event => {
      held = true; lastX = event.clientX; speed = 0;
      turn.setPointerCapture(event.pointerId);
      turn.classList.add('held', 'used');
      used = true;
    });
    turn.addEventListener('pointermove', event => {
      if (!held) return;
      const step = (event.clientX - lastX) / turn.clientWidth * 0.9;
      lastX = event.clientX;
      // Glisser vers la droite fait tourner l'appareil vers la droite : la caméra, elle, part à gauche.
      angle -= step;
      speed = -step;
    });
    const release = () => { held = false; turn.classList.remove('held'); };
    turn.addEventListener('pointerup', release);
    turn.addEventListener('pointercancel', release);
    turn.addEventListener('keydown', event => {
      if (event.key === 'ArrowLeft') { angle += 1 / N; used = true; }
      if (event.key === 'ArrowRight') { angle -= 1 / N; used = true; }
    });
    turnTick = () => {
      if (!held) {
        angle += speed;
        speed *= 0.94;
        if (!used && !still) angle += 0.0009;
      }
      const turnPart = ((angle % 1) + 1) % 1;
      sequence.draw(Math.round(turnPart * N) % N);
      if (read) read.textContent = String(Math.round(turnPart * 360) % 360).padStart(3, '0') + '°';
    };
    turn.sequence = sequence;
  }

  // MARK: Ce qui n'est pas encore à l'écran ne charge pas, et ne tourne pas

  const active = new Set();
  const watch = new IntersectionObserver(entries => {
    for (const entry of entries) {
      if (entry.isIntersecting) {
        active.add(entry.target);
        if (entry.target.sequence) entry.target.sequence.load(entry.target.sequence.urls.length >> 1);
      } else {
        active.delete(entry.target);
      }
    }
  }, { rootMargin: '60% 0px' });
  for (const element of [hero, look, turn]) if (element) watch.observe(element);

  const rise = new IntersectionObserver(entries => {
    for (const entry of entries) if (entry.isIntersecting) { entry.target.classList.add('in'); rise.unobserve(entry.target); }
  }, { rootMargin: '0px 0px -8% 0px' });
  document.querySelectorAll('.rise').forEach(element => rise.observe(element));

  const frame = time => {
    onScroll();
    if (hero && active.has(hero)) heroTick();
    if (look && active.has(look)) lookTick(time);
    if (turn && active.has(turn)) turnTick();
    requestAnimationFrame(frame);
  };
  requestAnimationFrame(frame);
})();
