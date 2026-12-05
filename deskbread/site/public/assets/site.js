// Deskbread : le testeur (clips 3D sans et avec le patin, bruit du téléphone qui tape la table, choix de la couleur),
// le menu des langues, l'apparition des sections, l'envoi de la précommande, le partage du lien, et le suivi publicitaire X (après accord).
(() => {
  const reduce = matchMedia('(prefers-reduced-motion: reduce)').matches;

  // Suivi des conversions X : pixel et événement « précommande enregistrée ».
  const X_PIXEL = 'rigcx';
  const X_PREORDER = 'tw-rigcx-rlt7n';
  // Code de base du pixel X, tel que fourni par X Ads. Il n'est exécuté qu'après accord du visiteur (bandeau ci-dessous).
  const loadPixel = () => {
    if (window.twq) return;
    !function(e,t,n,s,u,a){e.twq||(s=e.twq=function(){s.exe?s.exe.apply(s,arguments):s.queue.push(arguments);
    },s.version='1.1',s.queue=[],u=t.createElement(n),u.async=!0,u.src='https://static.ads-twitter.com/uwt.js',
    a=t.getElementsByTagName(n)[0],a.parentNode.insertBefore(u,a))}(window,document,'script');
    twq('config', X_PIXEL);
  };

  // Consentement : « yes » charge le pixel sur chaque page, « no » ne charge rien. Le choix reste modifiable depuis le pied de page.
  const KEY = 'deskbread-consent';
  const recall = () => { try { return localStorage.getItem(KEY); } catch (e) { return null; } };
  const remember = (v) => { try { localStorage.setItem(KEY, v); } catch (e) {} };
  const banner = document.querySelector('[data-consent]');
  if (banner) {
    const choose = (v) => { remember(v); banner.hidden = true; if (v === 'yes') loadPixel(); };
    banner.querySelector('[data-consent-yes]').addEventListener('click', () => choose('yes'));
    banner.querySelector('[data-consent-no]').addEventListener('click', () => choose('no'));
    document.querySelectorAll('[data-consent-open]').forEach((b) => b.addEventListener('click', () => { banner.hidden = false; banner.querySelector('[data-consent-yes]').focus(); }));
    const choice = recall();
    if (choice === 'yes') loadPixel(); else if (choice !== 'no') banner.hidden = false;
  }
  const MEDIA = '/assets/media/';

  // Vue 3D à 360° : la planche de 36 vues (6 × 6) défile au glisser, aux flèches du clavier, et tourne seule tant qu'on n'y a pas touché.
  const spinBox = document.querySelector('[data-spin]');
  if (spinBox) {
    const view = spinBox.querySelector('.spin-view');
    const N = 36, COLS = 6;
    let frame = 0, timer = null, idle = true, seen = false;
    const draw = () => {
      const f = ((Math.round(frame) % N) + N) % N;
      view.style.backgroundPosition = `${(f % COLS) * 20}% ${Math.floor(f / COLS) * 20}%`;
      view.setAttribute('aria-valuenow', String(f * 10)); view.setAttribute('aria-valuetext', `${f * 10}°`);
    };
    const load = (src) => {
      const img = new Image();
      img.onload = () => { view.style.backgroundImage = `url("${src}")`; view.classList.add('ready'); draw(); };
      img.src = src;
    };
    const stop = () => { idle = false; if (timer) { clearInterval(timer); timer = null; } };
    const play = () => { if (reduce || timer || !idle) return; timer = setInterval(() => { frame += 1; draw(); }, 90); };
    new IntersectionObserver((es) => es.forEach((en) => {
      if (en.isIntersecting) { if (!seen) { seen = true; load(view.dataset.sheet); } play(); }
      else if (timer) { clearInterval(timer); timer = null; }
    }), { rootMargin: '200px' }).observe(view);
    let x0 = null, f0 = 0;
    view.addEventListener('pointerdown', (ev) => { stop(); x0 = ev.clientX; f0 = frame; view.setPointerCapture(ev.pointerId); view.classList.add('grab'); });
    view.addEventListener('pointermove', (ev) => { if (x0 === null) return; frame = f0 - (ev.clientX - x0) / (view.clientWidth / N * 1.4); draw(); });
    const end = () => { x0 = null; view.classList.remove('grab'); };
    view.addEventListener('pointerup', end); view.addEventListener('pointercancel', end);
    view.addEventListener('keydown', (ev) => {
      const d = { ArrowRight: 1, ArrowUp: 1, ArrowLeft: -1, ArrowDown: -1 }[ev.key];
      if (!d) return; ev.preventDefault(); stop(); frame += d; draw();
    });
    spinBox.querySelectorAll('input[name="spin"]').forEach((r) => r.addEventListener('change', () => {
      const src = MEDIA + 'spin-' + r.value + '.webp'; view.dataset.sheet = src; seen = true; load(src);
    }));
  }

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

  // Partage après la précommande : la feuille de partage du téléphone quand elle existe, sinon les liens directs et la copie du lien.
  const share = document.querySelector('[data-share]');
  if (share) {
    const data = { title: document.title, text: share.dataset.text, url: share.dataset.url };
    const native = share.querySelector('[data-share-native]');
    if (navigator.share) {
      native.hidden = false;
      native.addEventListener('click', () => { navigator.share(data).catch(() => {}); });
    }
    const copy = share.querySelector('[data-share-copy]');
    const label = copy.textContent;
    copy.addEventListener('click', async () => {
      try {
        await navigator.clipboard.writeText(data.url);
      } catch (err) {
        const field = document.createElement('input');
        field.value = data.url; document.body.appendChild(field); field.select();
        try { document.execCommand('copy'); } catch (e) {}
        field.remove();
      }
      copy.textContent = copy.dataset.done;
      setTimeout(() => { copy.textContent = label; }, 2000);
    });
  }

  const box = document.querySelector('[data-form]');
  if (box) {
    const form = box.querySelector('form');
    const msg = box.querySelector('.msg');
    const button = form.querySelector('button[type="submit"]');

    // Total de la précommande : prix du pack, plus le supplément de la version aimantée.
    const total = () => {
      const sum = ['pack', 'fix'].reduce((n, name) => { const r = form.querySelector('input[name="' + name + '"]:checked'); return n + (r ? parseFloat(r.dataset.amount) : 0); }, 0);
      return Math.round(sum * 100) / 100;
    };
    const showTotal = () => { form.querySelector('[data-total]').textContent = box.dataset.pre + total().toFixed(2).replace('.', box.dataset.dec) + box.dataset.post; };
    form.querySelectorAll('input[name="pack"], input[name="fix"]').forEach((r) => r.addEventListener('change', showTotal));

    // Édition Noël : prix des fêtes sur les packs, et seulement la version à coller.
    const edition = (noel) => {
      form.querySelectorAll('input[data-amount-noel]').forEach((r) => { r.dataset.amount = noel ? r.dataset.amountNoel : r.dataset.amountStd; });
      form.querySelectorAll('[data-noel]').forEach((el) => { el.textContent = noel ? el.dataset.noel : el.dataset.std; });
      form.querySelectorAll('input[data-noel-off]').forEach((r) => {
        r.disabled = noel; r.closest('label').classList.toggle('off', noel);
        if (noel && r.checked) { r.checked = false; const glue = form.querySelector('input[name="fix"]:not([data-noel-off])'); if (glue) glue.checked = true; }
      });
      const note = form.querySelector('[data-noel-note]'); if (note) note.hidden = !noel;
      if (noel) box.dataset.edition = 'noel'; else delete box.dataset.edition;
      showTotal();
    };
    // Le bandeau de Noël : choisit l'édition Noël dans le testeur (même effet qu'un clic sur la pastille), puis descend au formulaire.
    document.querySelectorAll('[data-pick-noel]').forEach((a) => a.addEventListener('click', () => {
      const r = document.querySelector('input[name="tint"][value="noel"]');
      if (r && !r.checked) { r.checked = true; r.dispatchEvent(new Event('change', { bubbles: true })); }
    }));
    document.querySelectorAll('input[name="tint"]').forEach((r) => r.addEventListener('change', () => edition(r.value === 'noel')));
    const color = form.querySelector('input[name="color"]');
    edition(!!color && color.value === 'noel');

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
        // Conversion X : une fois par précommande enregistrée, jamais au chargement d'une page, et seulement si le pixel a été accepté.
        if (window.twq) {
          const data = new FormData(form), value = total();
          const id = window.crypto && crypto.randomUUID ? crypto.randomUUID() : Date.now().toString(36) + Math.random().toString(36).slice(2);
          twq('event', X_PREORDER, {
            value: value,
            currency: box.dataset.currency,
            contents: [{
              content_type: 'product',
              content_id: 'deskbread-' + data.get('pack') + '-' + data.get('fix'),
              content_name: 'Deskbread x' + data.get('pack') + ' ' + data.get('fix') + ' ' + data.get('color'),
              content_price: value,
              num_items: 1,
            }],
            status: 'completed',
            conversion_id: id,
          });
        }
      } catch (err) {
        msg.textContent = box.dataset.error;
        button.disabled = false;
      }
    });
  }
})();
