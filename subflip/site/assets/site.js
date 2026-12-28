/* Subflip — l'accueil du site : le téléphone, le tas de pièces et le widget, avec le dessin de coins.js.
 *
 * Le téléphone montre l'écran de l'app à la date du jour. Il passe tout seul d'un mois à l'autre et se pince
 * sur l'année, jusqu'à ce qu'on y touche ; il ne bouge pas chez qui a demandé moins d'animations.
 * Pour une capture : ?date=2026-12-14 fixe le jour, ?still arrête tout, ?zoom=1 montre l'année.
 */
(function () {
  'use strict';

  const K = window.SubflipKit;
  if (!K) return;
  const { lerp, clamp01, clamp, ease } = K;
  const query = new URLSearchParams(location.search);
  const still = query.has('still');
  const reduced = !!(window.matchMedia && matchMedia('(prefers-reduced-motion: reduce)').matches);
  const density = () => Math.min(window.devicePixelRatio || 1, 3);

  /** Suit la place d'un élément à l'écran : rien ne tourne quand on ne le voit pas. */
  function watch(element, ratio, change) {
    if (!window.IntersectionObserver) return change(true);
    new IntersectionObserver((entries) => change(entries[entries.length - 1].intersectionRatio >= ratio), { threshold: [0, ratio, 1] }).observe(element);
    return null;
  }
  function onResize(element, action) {
    if (window.ResizeObserver) new ResizeObserver(action).observe(element);
    else window.addEventListener('resize', action);
  }

  // ---- Le téléphone.
  function phone(stage) {
    const canvas = stage.querySelector('canvas'), g = canvas.getContext('2d');
    const PAD = 38, HEIGHT = 852, W = K.SW + PAD * 2, H = 800;
    let k = 1, frame = 0, last = 0, visible = true, holdUntil = 0, timer = 0;
    const home = K.thisMonth;
    let position = home, velocity = 0, target = home; // le mois affiché, ramené par un ressort
    let zoom = query.get('zoom') === '1' ? 1 : 0, zoomTo = zoom;
    let drag = null;
    const text = () => (zoomTo ? K.yearCaption(Math.floor(target / 12)) : K.monthCaption(target));
    const total = () => (zoomTo ? K.yearCents(Math.floor(target / 12)) : K.monthOf(target).cents);
    let amount = { from: total(), to: total(), at: -1e9 }, caption = { from: text(), to: text(), at: -1e9 };

    function changed(now) {
      if (total() !== amount.to) amount = { from: amount.to, to: total(), at: now };
      if (text() !== caption.to) caption = { from: caption.to, to: text(), at: now };
      const button = stage.querySelector('[data-year]'), month = stage.querySelector('[data-month]');
      button.setAttribute('aria-pressed', String(!!zoomTo));
      month.setAttribute('aria-pressed', String(!zoomTo));
    }

    function draw(now) {
      const dt = Math.min(0.032, (now - last) / 1000 || 0.016);
      last = now;
      if (!drag) {
        for (let i = 0; i < 4; i++) {
          velocity += ((target - position) * 210 - velocity * 27) * (dt / 4);
          position += velocity * (dt / 4);
        }
        if (Math.abs(target - position) < 0.0006 && Math.abs(velocity) < 0.004) {
          position = target;
          velocity = 0;
        }
      }
      const step = dt / 0.62;
      zoom = zoom < zoomTo ? Math.min(zoomTo, zoom + step) : Math.max(zoomTo, zoom - step);
      const va = (now - amount.at) / 900, vc = (now - caption.at) / 300;
      g.setTransform(k, 0, 0, k, 0, 0);
      g.clearRect(0, 0, W, H);
      g.translate(PAD, 22);
      K.paintPhone(g, HEIGHT, K.LIGHT, () => {
        K.paintStatus(g, K.LIGHT);
        K.paintMonthTab(g, K.LIGHT, {
          position, zoom: ease.inOut(zoom), year: Math.floor(target / 12),
          amount: { from: amount.from, to: amount.to, v: clamp01(va) },
          caption: { from: caption.from, to: caption.to, v: clamp01(vc) },
        });
      });
      return !!drag || position !== target || zoom !== zoomTo || va < 1 || vc < 1;
    }
    function tick(now) {
      frame = 0;
      if (draw(now)) redraw();
    }
    function redraw() {
      if (!frame) frame = requestAnimationFrame(tick);
    }
    function go(to, year) {
      const now = performance.now();
      if (year) target = clamp(target + (to - target) * 12, home - 24, home + 24);
      else target = clamp(to, home - 24, home + 24);
      last = now;
      changed(now);
      if (reduced || year) {
        position = target;
        velocity = 0;
      }
      if (reduced) amount.at = caption.at = -1e9;
      redraw();
    }
    function pinch(open) {
      zoomTo = open ? 1 : 0;
      last = performance.now();
      changed(last);
      if (reduced) {
        zoom = zoomTo;
        amount.at = caption.at = -1e9;
      }
      redraw();
    }

    function resize() {
      const width = canvas.clientWidth;
      if (!width) return;
      k = (width / W) * density();
      canvas.width = Math.round(W * k);
      canvas.height = Math.round(H * k);
      draw(performance.now());
      redraw();
    }

    // Tout seul : le mois suivant, encore un, retour, puis l'année, et l'on recommence.
    const tour = [() => go(home + 1), () => go(home + 2), () => go(home), () => pinch(true), () => pinch(false)];
    let stop = 0;
    function auto() {
      const wait = holdUntil - performance.now();
      if (document.hidden || !visible) return again(1200);
      if (wait > 0) return again(wait);
      tour[stop % tour.length]();
      stop++;
      return again(stop % tour.length === 4 ? 3600 : 2700);
    }
    function again(delay) {
      clearTimeout(timer);
      if (!reduced && !still) timer = setTimeout(auto, delay);
    }
    const byHand = (action) => () => {
      holdUntil = performance.now() + 12000;
      stop = 0;
      action();
    };

    stage.querySelector('[data-month]').addEventListener('click', byHand(() => pinch(false)));
    stage.querySelector('[data-year]').addEventListener('click', byHand(() => pinch(true)));
    for (const button of stage.querySelectorAll('[data-turn]')) {
      button.addEventListener('click', byHand(() => go(target + +button.dataset.turn, !!zoomTo)));
    }
    canvas.addEventListener('pointerdown', (event) => {
      if (event.button) return;
      drag = { x: event.clientX, y: event.clientY, at: position, id: event.pointerId, moved: 0 };
      canvas.setPointerCapture(event.pointerId);
      holdUntil = performance.now() + 12000;
    });
    canvas.addEventListener('pointermove', (event) => {
      if (!drag || event.pointerId !== drag.id || zoomTo) return;
      drag.moved = event.clientX - drag.x;
      position = clamp(drag.at - drag.moved / (canvas.clientWidth * (K.SW / W)), home - 24, home + 24);
      redraw();
    });
    const drop = (event) => {
      if (!drag || event.pointerId !== drag.id) return;
      const { moved, at } = drag;
      const box = canvas.getBoundingClientRect(), y = ((event.clientY - box.top) / box.height) * H - 22;
      drag = null;
      if (event.type === 'pointerup' && Math.abs(moved) < 8 && Math.abs(event.clientY - box.top - box.height * ((K.Y.strip + 22) / H)) < box.height * 0.04) return pinch(!zoomTo);
      if (zoomTo) {
        // Un mois touché s'ouvre.
        const row = Math.round((y - K.Y.calendar - K.T.yearTop) / K.T.yearPitch);
        if (event.type === 'pointerup' && row >= 0 && row < 12) {
          position = Math.floor(target / 12) * 12 + row;
          velocity = 0;
          target = clamp(position, home - 24, home + 24);
          position = target;
          pinch(false);
        }
        return null;
      }
      go(Math.abs(moved) > 44 ? Math.round(at) - Math.sign(moved) : Math.round(at));
      return null;
    };
    canvas.addEventListener('pointerup', drop);
    canvas.addEventListener('pointercancel', drop);

    changed(performance.now());
    amount.at = caption.at = -1e9;
    resize();
    onResize(stage, resize);
    watch(stage, 0.3, (seen) => (visible = seen));
    stage.classList.add('ready');
    again(2400);
  }

  // ---- Le tas de pièces : ce que tout coûte par an, par mois ou par jour.
  function pile(panel) {
    const canvas = panel.querySelector('canvas'), g = canvas.getContext('2d');
    const button = panel.querySelector('button'), names = JSON.parse(panel.dataset.per);
    const year = K.subs.reduce((sum, sub) => sum + K.perYear(sub), 0);
    const totals = [year, Math.round(year / 12), Math.round(year / 365)];
    const coins = K.subs.map((sub) => ({ look: sub.look, scale: sub.scale, r: 10 }));
    const world = new K.Pile(coins, 1, 1);
    let k = 1, frame = 0, last = 0, started = false, unit = 0;
    let amount = { from: 0, to: totals[0], at: Infinity };

    function draw(now) {
      const dt = clamp((now - last) / 1000, 0.001, 1 / 30);
      last = now;
      if (started && !world.asleep) world.step(dt);
      g.setTransform(k, 0, 0, k, 0, 0);
      g.clearRect(0, 0, world.w, world.h);
      const v = clamp01((now - amount.at) / 1100), small = world.w < 620;
      K.paintAmount(g, amount.from, amount.to, v, small ? 24 : 44, small ? 96 : 128, { size: small ? 58 : 92, color: K.DARK.ink, soft: K.DARK.grey });
      if (started) for (const c of coins) K.paintCoin(g, c.look, c.x, c.y, c.r, { turn: c.a, dark: true });
      return (started && !world.asleep) || v < 1;
    }
    function tick(now) {
      frame = 0;
      if (draw(now)) redraw();
    }
    function redraw() {
      if (!frame) frame = requestAnimationFrame(tick);
    }
    function resize() {
      const w = panel.clientWidth, h = panel.clientHeight;
      if (!w) return;
      k = density();
      canvas.width = Math.round(w * k);
      canvas.height = Math.round(h * k);
      const grown = w / world.w;
      world.w = w;
      world.h = h;
      // Les pièces remplissent la moitié du bas, sur un téléphone comme sur un grand écran.
      const area = coins.reduce((sum, c) => sum + Math.PI * c.scale * c.scale, 0);
      const most = Math.min(w < 620 ? 56 : 92, Math.sqrt((w * h * 0.4) / area));
      for (const c of coins) {
        c.r = most * c.scale;
        if (started) c.x *= grown;
      }
      world.still = 0;
      last = performance.now();
      if (started && reduced) settle();
      draw(last);
      redraw();
    }
    function settle() {
      for (let i = 0; i < 700; i++) world.step(1 / 60);
    }
    function start() {
      if (started) return;
      started = true;
      last = performance.now();
      world.drop(7);
      amount.at = reduced ? -1e9 : last;
      if (reduced || still) settle();
      if (still) amount.at = -1e9;
      redraw();
    }

    button.addEventListener('click', () => {
      unit = (unit + 1) % 3;
      button.textContent = names[unit];
      amount = { from: amount.to, to: totals[unit], at: reduced ? -1e9 : performance.now() };
      last = performance.now();
      redraw();
    });

    // On attrape une pièce, on la lance ; ailleurs, le doigt fait défiler la page.
    const place = (event) => {
      const box = canvas.getBoundingClientRect();
      return [event.clientX - box.left, event.clientY - box.top];
    };
    let trail = [];
    canvas.addEventListener('pointerdown', (event) => {
      const [x, y] = place(event), coin = started && world.at(x, y);
      if (!coin) return;
      world.held = coin;
      world.hand = [x, y];
      trail = [[x, y, event.timeStamp]];
      canvas.setPointerCapture(event.pointerId);
      world.still = 0;
      last = performance.now();
      redraw();
    });
    canvas.addEventListener('pointermove', (event) => {
      const [x, y] = place(event);
      if (!world.held) {
        canvas.style.cursor = started && event.pointerType === 'mouse' && world.at(x, y) ? 'grab' : '';
        return;
      }
      world.hand = [x, y];
      trail = trail.concat([[x, y, event.timeStamp]]).filter((p) => event.timeStamp - p[2] < 90);
      redraw();
    });
    for (const name of ['pointerup', 'pointercancel']) {
      canvas.addEventListener(name, () => {
        if (!world.held) return;
        const a = trail[0], b = trail[trail.length - 1], t = Math.max(0.016, (b[2] - a[2]) / 1000);
        world.held.vx = clamp((b[0] - a[0]) / t, -2600, 2600);
        world.held.vy = clamp((b[1] - a[1]) / t, -2600, 2600);
        world.held = null;
        world.still = 0;
        redraw();
      });
    }
    canvas.addEventListener('touchstart', (event) => {
      const box = canvas.getBoundingClientRect(), touch = event.touches[0];
      if (started && world.at(touch.clientX - box.left, touch.clientY - box.top)) event.preventDefault();
    }, { passive: false });

    resize();
    onResize(panel, resize);
    watch(panel, 0.35, (seen) => seen && start());
  }

  // ---- Le widget de Subflip Pro : les vrais chiffres du jour.
  function widget(box) {
    const month = K.monthOf(K.thisMonth);
    box.querySelector('.w-amount').textContent = K.money(month.cents - month.paid);
    const next = K.nextPayments(3);
    box.querySelectorAll('.w-rows li').forEach((item, i) => {
      const o = next[i];
      if (!o) return;
      item.querySelector('.w-name').textContent = o.sub.name;
      item.querySelector('.w-when').textContent = K.dayShort(o.date);
      item.querySelector('.w-price').textContent = K.money(o.sub.cents);
      const image = document.createElement('canvas'), scale = density();
      image.width = image.height = Math.round(28 * scale);
      const g = image.getContext('2d');
      g.scale(scale, scale);
      K.paintTile(g, K.demo.services[o.sub.id], 14, 14, 28);
      const tile = item.querySelector('.w-tile');
      tile.textContent = '';
      tile.appendChild(image);
      tile.classList.add('drawn');
    });
  }

  // ---- Le départ, une fois la police prête.
  let begun = false;
  function begin() {
    if (begun) return;
    begun = true;
    const all = { '[data-phone]': phone, '[data-pile]': pile, '[data-widget]': widget };
    for (const [name, action] of Object.entries(all)) {
      const element = document.querySelector(name);
      if (element) action(element);
    }
  }
  K.fonts().then(begin, begin);
  setTimeout(begin, 2500);
})();
