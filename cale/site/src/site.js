// Cale : la démonstration (deux clips 3D, sans puis avec le patin) et l'envoi du formulaire d'inscription.
(() => {
  const demo = document.querySelector('[data-demo]');
  if (demo) {
    const stage = demo.querySelector('.demo-stage');
    const clips = [demo.querySelector('video[data-clip="0"]'), demo.querySelector('video[data-clip="1"]')];
    const status = demo.querySelector('[data-status]');
    const radios = demo.querySelectorAll('input[name="demo"]');
    const reduce = matchMedia('(prefers-reduced-motion: reduce)').matches;
    let on = false, auto = null;

    const setOn = (v) => {
      on = v;
      clips.forEach((c) => { c.pause(); c.currentTime = 0; });
      demo.dataset.on = v ? '1' : '0';
      radios.forEach((r) => { r.checked = (r.value === '1') === v; });
      status.textContent = demo.dataset.idle;
    };

    // Chaque appui rejoue le clip du mode choisi : sans le patin le téléphone bascule, avec il ne bouge pas.
    const tap = () => {
      status.textContent = on ? demo.dataset.steady : demo.dataset.rocks;
      if (reduce) return;
      const clip = clips[on ? 1 : 0];
      clip.currentTime = 0;
      const played = clip.play();
      if (played) played.catch(() => {});
    };

    const stopAuto = () => { if (auto) { auto.forEach(clearTimeout); auto = null; } };

    stage.addEventListener('pointerdown', () => { stopAuto(); tap(); });
    demo.querySelector('[data-tap]').addEventListener('click', () => { stopAuto(); tap(); });
    radios.forEach((r) => r.addEventListener('change', () => { stopAuto(); setOn(r.value === '1' && r.checked); }));

    setOn(false);
    if (reduce) {
      setOn(true);
    } else if ('IntersectionObserver' in window) {
      // Une seule fois, quand la démonstration arrive à l'écran : deux appuis sans le patin, puis deux avec.
      const io = new IntersectionObserver((entries) => {
        if (!entries.some((e) => e.isIntersecting)) return;
        io.disconnect();
        auto = [
          setTimeout(tap, 700),
          setTimeout(tap, 2400),
          setTimeout(() => setOn(true), 4200),
          setTimeout(tap, 5000),
          setTimeout(tap, 6600),
          setTimeout(() => { auto = null; }, 6700),
        ];
      }, { threshold: 0.6 });
      io.observe(stage);
    }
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
