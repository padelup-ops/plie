// Kickfold : le peu de script du site. Sans lui, tout reste lisible et utilisable.
(function () {
  var calm = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  // Menu des langues : se referme quand on clique ailleurs ou qu'on appuie sur Échap.
  var langs = document.querySelector('.langs');
  if (langs) {
    document.addEventListener('click', function (ev) { if (!langs.contains(ev.target)) langs.removeAttribute('open'); });
    document.addEventListener('keydown', function (ev) { if (ev.key === 'Escape') langs.removeAttribute('open'); });
  }

  // Vue à 360° : la planche de 36 vues (6 × 6) défile au glisser et aux flèches du clavier ; elle tourne seule tant qu'on n'y a pas touché.
  var view = document.querySelector('[data-spin]'), loadSheet = null;
  if (view) {
    var N = 36, COLS = 6, frame = 0, timer = null, idle = true, x0 = null, f0 = 0;
    var draw = function () {
      var f = ((Math.round(frame) % N) + N) % N;
      view.style.backgroundPosition = (f % COLS) * 20 + '% ' + Math.floor(f / COLS) * 20 + '%';
      view.setAttribute('aria-valuenow', String(f * 10)); view.setAttribute('aria-valuetext', f * 10 + '°');
    };
    var stop = function () { idle = false; if (timer) { clearInterval(timer); timer = null; } };
    var play = function () { if (calm || timer || !idle) return; timer = setInterval(function () { frame += 1; draw(); }, 95); };
    loadSheet = function (src) {
      var img = new Image();
      img.onload = function () { view.style.backgroundImage = 'url("' + src + '")'; view.classList.add('ready'); draw(); play(); };
      img.src = src;
    };
    loadSheet(view.getAttribute('data-sheet'));
    view.addEventListener('pointerdown', function (ev) { stop(); x0 = ev.clientX; f0 = frame; view.setPointerCapture(ev.pointerId); view.classList.add('grab'); });
    view.addEventListener('pointermove', function (ev) { if (x0 === null) return; frame = f0 - (ev.clientX - x0) / (view.clientWidth / N * 1.3); draw(); });
    var end = function () { x0 = null; view.classList.remove('grab'); };
    view.addEventListener('pointerup', end); view.addEventListener('pointercancel', end);
    view.addEventListener('keydown', function (ev) {
      var d = { ArrowRight: 1, ArrowUp: 1, ArrowLeft: -1, ArrowDown: -1 }[ev.key];
      if (!d) return; ev.preventDefault(); stop(); frame += d; draw();
    });
    if ('IntersectionObserver' in window) new IntersectionObserver(function (es) {
      es.forEach(function (x) { if (x.isIntersecting) play(); else if (timer) { clearInterval(timer); timer = null; } });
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

  // Choix de la couleur : les images et le lien de paiement suivent.
  var colors = document.querySelector('[data-colors]');
  if (colors) {
    var buy = document.querySelector('[data-buy]');
    colors.addEventListener('change', function (ev) {
      var c = ev.target.value;
      document.querySelectorAll('[data-still]').forEach(function (img) {
        img.src = '/assets/media/' + img.getAttribute('data-still') + '-' + c + '.jpg';
      });
      if (loadSheet) loadSheet('/assets/media/spin-' + c + '.webp');
      if (buy && ev.target.getAttribute('data-href')) buy.href = ev.target.getAttribute('data-href');
    });
  }
})();
