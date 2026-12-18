// Kickfold : le peu de script du site. Sans lui, tout reste lisible et utilisable.
(function () {
  var calm = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  // Menu des langues : se referme quand on clique ailleurs ou qu'on appuie sur Échap.
  var langs = document.querySelector('.langs');
  if (langs) {
    document.addEventListener('click', function (ev) { if (!langs.contains(ev.target)) langs.removeAttribute('open'); });
    document.addEventListener('keydown', function (ev) { if (ev.key === 'Escape') langs.removeAttribute('open'); });
  }

  // Vue à 360° : 36 images par couleur, une tous les 10°, dessinées sur un canevas. Elle défile au glisser et aux flèches du clavier,
  // et tourne seule tant qu'on n'y a pas touché. Les images se chargent en arrière-plan ; en attendant, on montre la plus proche déjà arrivée.
  var view = document.querySelector('[data-spin]'), setColor = null;
  if (view) {
    var N = 36, canvas = view.querySelector('canvas'), ctx = canvas.getContext('2d'), base = view.getAttribute('data-base');
    var sets = {}, cur = null, frame = 0, timer = null, idle = true, onScreen = true, x0 = null, f0 = 0;
    var index = function () { return ((Math.round(frame) % N) + N) % N; };
    var draw = function () {
      var f = index(), d = 0, k = -1;
      for (; d <= N / 2 && k < 0; d++) { if (cur.ok[(f + d) % N]) k = (f + d) % N; else if (cur.ok[(f - d + N) % N]) k = (f - d + N) % N; }
      if (k < 0) return;
      ctx.clearRect(0, 0, canvas.width, canvas.height); ctx.drawImage(cur.imgs[k], 0, 0, canvas.width, canvas.height); view.classList.add('ready');
      view.setAttribute('aria-valuenow', String(f * 10)); view.setAttribute('aria-valuetext', f * 10 + '°');
    };
    var stop = function () { idle = false; if (timer) { clearInterval(timer); timer = null; } };
    var play = function () { if (calm || timer || !idle || !onScreen || !cur || cur.count < N) return; timer = setInterval(function () { frame += 1; draw(); }, 95); };
    var load = function (color) {
      if (sets[color]) return sets[color];
      var s = sets[color] = { imgs: [], ok: [], count: 0 };
      for (var i = 0; i < N; i++) (function (i) {
        var im = new Image();
        im.onload = function () { s.ok[i] = true; s.count += 1; if (s === cur) { draw(); play(); } };
        im.src = base + color + '-' + (i < 10 ? '0' : '') + i + '.webp'; s.imgs[i] = im;
      })(i);
      return s;
    };
    setColor = function (color) { if (timer) { clearInterval(timer); timer = null; } cur = load(color); draw(); play(); };
    setColor(view.getAttribute('data-color'));
    view.addEventListener('pointerdown', function (ev) { stop(); x0 = ev.clientX; f0 = frame; view.setPointerCapture(ev.pointerId); view.classList.add('grab'); });
    view.addEventListener('pointermove', function (ev) { if (x0 === null) return; frame = f0 - (ev.clientX - x0) / (view.clientWidth / N * 1.3); draw(); });
    var end = function () { x0 = null; view.classList.remove('grab'); };
    view.addEventListener('pointerup', end); view.addEventListener('pointercancel', end);
    view.addEventListener('keydown', function (ev) {
      var d = { ArrowRight: 1, ArrowUp: 1, ArrowLeft: -1, ArrowDown: -1 }[ev.key];
      if (!d) return; ev.preventDefault(); stop(); frame += d; draw();
    });
    if ('IntersectionObserver' in window) new IntersectionObserver(function (es) {
      es.forEach(function (x) { onScreen = x.isIntersecting; if (onScreen) play(); else if (timer) { clearInterval(timer); timer = null; } });
    }).observe(view);
  }

  // Animation (le stand se clipse et se déplie) : elle joue quand elle est à l'écran, sauf si la personne préfère moins de mouvement.
  var video = document.querySelector('[data-clip]');
  if (video) {
    if (calm || !('IntersectionObserver' in window)) video.controls = true;
    else new IntersectionObserver(function (es) {
      es.forEach(function (x) {
        if (!x.isIntersecting) { video.pause(); return; }
        var p = video.play(); if (p && p.catch) p.catch(function () { video.controls = true; });
      });
    }, { threshold: 0.3 }).observe(video);
  }

  // Le fil : il se remplit quand les étapes arrivent à l'écran.
  var thread = document.querySelector('[data-thread]');
  if (thread) {
    if (calm || !('IntersectionObserver' in window)) thread.classList.add('in');
    else {
      thread.classList.add('wait');
      new IntersectionObserver(function (es, o) {
        es.forEach(function (x) { if (x.isIntersecting) { thread.classList.add('in'); o.disconnect(); } });
      }, { threshold: 0.35 }).observe(thread);
    }
  }

  // Offre à durée limitée : passé la date de fin, on réaffiche le prix normal et les liens de paiement perdent le code.
  var until = document.documentElement.getAttribute('data-promo-until');
  if (until && Date.now() > Date.parse(until)) {
    document.querySelectorAll('[data-promo]').forEach(function (n) { n.hidden = true; });
    document.querySelectorAll('[data-full]').forEach(function (n) { n.hidden = false; });
    document.querySelectorAll('[data-href]').forEach(function (n) { n.setAttribute('data-href', n.getAttribute('data-href').split('?')[0]); });
    document.querySelectorAll('[data-buy]').forEach(function (n) { n.href = n.href.split('?')[0]; });
  }

  // Choix de la couleur : les images et le lien de paiement suivent.
  var colors = document.querySelector('[data-colors]');
  if (colors) {
    var buy = document.querySelector('[data-buy]');
    colors.addEventListener('change', function (ev) {
      var c = ev.target.value;
      document.querySelectorAll('[data-still]').forEach(function (img) {
        img.src = '/assets/media/' + img.getAttribute('data-still') + '-' + c + '.jpg';
      });
      if (setColor) setColor(c);
      if (buy && ev.target.getAttribute('data-href')) buy.href = ev.target.getAttribute('data-href');
    });
  }
})();
