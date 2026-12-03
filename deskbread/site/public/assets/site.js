// Deskbread : le testeur (clips 3D sans et avec le patin, choix de la couleur), l'apparition des sections et l'envoi du formulaire.
(() => {
  const reduce = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const MEDIA = '/assets/media/';

  const tester = document.querySelector('[data-demo]');
  if (tester) {
    const stage = tester.querySelector('.stage');
    const clips = [tester.querySelector('video[data-clip="0"]'), tester.querySelector('video[data-clip="1"]')];
    const loupe = tester.querySelector('.loupe');
    const status = tester.querySelector('[data-status]');
    const modes = tester.querySelectorAll('input[name="demo"]');
    const tints = tester.querySelectorAll('input[name="tint"]');
    const colorField = document.querySelector('input[name="color"]');
    const picked = document.querySelector('[data-picked]');
    let on = false, auto = null, swap = 0;

    const replay = (el, cls) => { el.classList.remove(cls); void el.offsetWidth; el.classList.add(cls); };

    const setOn = (v) => {
      on = v;
      clips.forEach((c) => { c.pause(); try { c.currentTime = 0; } catch (e) {} });
      tester.dataset.on = v ? '1' : '0';
      modes.forEach((r) => { r.checked = (r.value === '1') === v; });
      status.textContent = '';
    };

    // Chaque appui rejoue le clip du mode choisi : sans le patin le téléphone bascule, avec il ne bouge pas.
    const tap = () => {
      status.textContent = on ? tester.dataset.steady : tester.dataset.rocks;
      replay(status, 'show');
      if (reduce) return;
      const clip = clips[on ? 1 : 0];
      try { clip.currentTime = 0; } catch (e) {}
      const played = clip.play();
      if (played) played.catch(() => {});
    };

    // Changer de couleur : on attend l'image fixe de la nouvelle teinte pour éviter un trou, puis on passe en mode « avec » et on teste.
    const setTint = (input) => {
      const v = input.value;
      if (colorField) colorField.value = v;
      if (picked) picked.textContent = input.dataset.label;
      const mine = ++swap;
      const still = new Image();
      still.onload = still.onerror = () => {
        if (mine !== swap) return;
        clips[1].poster = still.src;
        clips[1].src = MEDIA + 'steady-' + v + '.mp4';
        clips[1].load();
        loupe.src = MEDIA + 'loupe-' + v + '.jpg';
        setOn(true);
        replay(loupe, 'pop');
        tap();
      };
      still.src = MEDIA + 'steady-' + v + '.jpg';
    };

    const used = () => {
      if (auto) { auto.forEach(clearTimeout); auto = null; }
      tester.dataset.used = '1';
    };

    stage.addEventListener('pointerdown', (e) => { if (e.target.closest('.hint')) return; used(); tap(); });
    tester.querySelector('[data-tap]').addEventListener('click', () => { used(); tap(); });
    modes.forEach((r) => r.addEventListener('change', () => { used(); setOn(r.value === '1'); tap(); }));
    tints.forEach((r) => r.addEventListener('change', () => { used(); setTint(r); }));

    setOn(false);
    if (!reduce && 'IntersectionObserver' in window) {
      // Une seule fois, quand le testeur arrive à l'écran : deux appuis sans le patin, puis un avec.
      const io = new IntersectionObserver((entries) => {
        if (!entries.some((e) => e.isIntersecting)) return;
        io.disconnect();
        auto = [
          setTimeout(tap, 900),
          setTimeout(tap, 2700),
          setTimeout(() => { setOn(true); }, 4500),
          setTimeout(tap, 5100),
          setTimeout(() => { auto = null; }, 5200),
        ];
      }, { threshold: 0.5 });
      io.observe(stage);
    }
  }

  // Les blocs sous la ligne de flottaison apparaissent en douceur quand ils entrent à l'écran.
  if (!reduce && 'IntersectionObserver' in window) {
    const items = document.querySelectorAll('.join .wrap > *, .sec h2, .steps li, .faq details');
    const io = new IntersectionObserver((entries) => {
      entries.forEach((e) => {
        if (!e.isIntersecting) return;
        e.target.dataset.reveal = 'in';
        io.unobserve(e.target);
      });
    }, { rootMargin: '0px 0px -8% 0px' });
    items.forEach((el, i) => {
      if (el.getBoundingClientRect().top < innerHeight) return;
      const n = el.parentElement ? Array.prototype.indexOf.call(el.parentElement.children, el) : 0;
      el.style.setProperty('--d', Math.min(n, 4) * 70 + 'ms');
      el.dataset.reveal = '';
      io.observe(el);
    });
  }

  const box = document.querySelector('[data-form]');
  if (box) {
    const form = box.querySelector('form');
    const msg = box.querySelector('.msg');
    const button = form.querySelector('button[type="submit"]');
    form.addEventListener('submit', async (e) => {
      e.preventDefault();
      msg.textContent = '';
      button.disabled = true;
      try {
        const res = await fetch(form.getAttribute('action') || '/', {
          method: 'POST',
          headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
          body: new URLSearchParams(new FormData(form)).toString(),
        });
        if (!res.ok) throw new Error(String(res.status));
        box.dataset.sent = '1';
        box.querySelector('.done').focus();
      } catch (err) {
        msg.textContent = box.dataset.error;
        button.disabled = false;
      }
    });
  }
})();
