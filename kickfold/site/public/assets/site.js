// Kickfold : le peu de script du site. Sans lui, tout reste lisible et utilisable.
(function () {
  var calm = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  // Menu des langues : se referme quand on clique ailleurs ou qu'on appuie sur Échap.
  var langs = document.querySelector('.langs');
  if (langs) {
    document.addEventListener('click', function (ev) { if (!langs.contains(ev.target)) langs.removeAttribute('open'); });
    document.addEventListener('keydown', function (ev) { if (ev.key === 'Escape') langs.removeAttribute('open'); });
  }

  // Animation d'accueil : elle joue seule, sauf si la personne préfère moins de mouvement (alors : image fixe et commandes).
  var video = document.querySelector('[data-hero]');
  if (video) {
    if (calm) { video.controls = true; video.loop = false; }
    else { var p = video.play(); if (p && p.catch) p.catch(function () { video.controls = true; }); }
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
      if (buy && ev.target.getAttribute('data-href')) buy.href = ev.target.getAttribute('data-href');
    });
  }
})();
