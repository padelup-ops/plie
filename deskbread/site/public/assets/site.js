// Deskbread : le testeur (clips 3D sans et avec le patin, bruit du téléphone qui tape la table, choix de la couleur),
// le menu des langues, l'apparition des sections et l'envoi de la précommande.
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
    const mute = tester.querySelector('[data-sound]');
    let on = false, auto = null, swap = 0;

    // Le son est fabriqué sur place (pas de fichier) : un claquement sec, un « toc » et un coup sourd pour chaque choc.
    // Sans le patin, le coin tape la table puis le téléphone retombe ; avec le patin, rien ne bouge, donc aucun bruit.
    const HITS = [[0.26, 1, 1], [0.42, 0.3, 1.08], [0.94, 0.8, 0.86], [1.12, 0.22, 0.92]]; // [instant dans le clip, force, hauteur]
    let ctx = null, noise = null, bus = null, sound = true;
    const wake = () => {
      const AC = window.AudioContext || window.webkitAudioContext;
      if (!AC) return;
      if (!ctx) {
        ctx = new AC();
        noise = ctx.createBuffer(1, Math.round(ctx.sampleRate * 0.08), ctx.sampleRate);
        const d = noise.getChannelData(0);
        for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
      }
      if (ctx.state === 'suspended') ctx.resume();
    };
    const hush = () => {
      if (!bus) return;
      bus.gain.cancelScheduledValues(ctx.currentTime);
      bus.gain.setTargetAtTime(0, ctx.currentTime, 0.01);
      bus = null;
    };
    const hit = (t, force, pitch) => {
      const env = (peak, len) => { const g = ctx.createGain(); g.gain.setValueAtTime(peak * force, t); g.gain.exponentialRampToValueAtTime(0.0001, t + len); g.connect(bus); return g; };
      const click = ctx.createBufferSource(); click.buffer = noise;
      const band = ctx.createBiquadFilter(); band.type = 'bandpass'; band.frequency.value = 2200 * pitch; band.Q.value = 0.8;
      click.connect(band); band.connect(env(0.9, 0.04)); click.start(t); click.stop(t + 0.06);
      const tok = ctx.createOscillator(); tok.type = 'triangle';
      tok.frequency.setValueAtTime(700 * pitch, t); tok.frequency.exponentialRampToValueAtTime(350 * pitch, t + 0.06);
      tok.connect(env(0.5, 0.07)); tok.start(t); tok.stop(t + 0.09);
      const thump = ctx.createOscillator(); thump.type = 'sine';
      thump.frequency.setValueAtTime(130 * pitch, t); thump.frequency.exponentialRampToValueAtTime(70 * pitch, t + 0.09);
      thump.connect(env(0.8, 0.11)); thump.start(t); thump.stop(t + 0.13);
    };
    const clack = () => {
      hush();
      if (!sound || !ctx || ctx.state !== 'running') return;
      bus = ctx.createGain(); bus.gain.value = 0.5; bus.connect(ctx.destination);
      const t0 = ctx.currentTime + 0.02;
      HITS.forEach(([at, force, pitch]) => hit(t0 + at, force, pitch));
    };

    const replay = (el, cls) => { el.classList.remove(cls); void el.offsetWidth; el.classList.add(cls); };

    const setOn = (v) => {
      on = v;
      clips.forEach((c) => { c.pause(); try { c.currentTime = 0; } catch (e) {} });
      tester.dataset.on = v ? '1' : '0';
      modes.forEach((r) => { r.checked = (r.value === '1') === v; });
      status.textContent = '';
      hush();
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
      if (on) hush(); else clack();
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

    // Un navigateur ne laisse jouer du son qu'après un geste : la démonstration automatique reste donc muette.
    const used = () => {
      if (auto) { auto.forEach(clearTimeout); auto = null; }
      tester.dataset.used = '1';
      if (sound) wake();
    };

    mute.addEventListener('click', () => {
      sound = !sound;
      mute.setAttribute('aria-pressed', sound ? 'true' : 'false');
      if (sound) wake(); else hush();
    });
    stage.addEventListener('pointerdown', (e) => { if (e.target.closest('.hint, .mute')) return; used(); tap(); });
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

  // Menu des langues : il se referme quand on clique ailleurs ou qu'on appuie sur Échap.
  const langs = document.querySelector('.langs');
  if (langs) {
    document.addEventListener('click', (e) => { if (langs.open && !langs.contains(e.target)) langs.open = false; });
    document.addEventListener('keydown', (e) => { if (e.key === 'Escape' && langs.open) { langs.open = false; langs.querySelector('summary').focus(); } });
  }

  // Les blocs sous la ligne de flottaison apparaissent en douceur quand ils entrent à l'écran.
  if (!reduce && 'IntersectionObserver' in window) {
    const items = document.querySelectorAll('.join h2, .join .intro, .join .form, .sec h2, .steps li, .faq details');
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
