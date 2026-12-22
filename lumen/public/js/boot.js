// Ouverture de l'app. Première image = l'écran de lancement (logo centré sur fond noir), puis :
// le viseur verrouille, tire, le titre sort du faisceau, et l'écran s'ouvre le long du tir.
// Règles : uniquement transform et opacity (l'animation continue pendant que le jeu charge), chaque mouvement
// sous 350 ms, courbe « sortie forte », un toucher passe tout, et une simple fondue si l'utilisateur a demandé
// moins d'animations. La version complète ne se joue qu'à la première ouverture du jour ; ensuite c'est la courte.
const EASE = 'cubic-bezier(0.23, 1, 0.32, 1)';
const SEEN_KEY = 'lumen.boot.v1';
const TAGS = {
  fr: 'Laser game en réalité augmentée', en: 'Augmented reality laser tag', es: 'Laser tag en realidad aumentada',
  de: 'Lasertag in Augmented Reality', ru: 'Лазертаг в дополненной реальности', ar: 'ليزر تاغ بالواقع المعزّز',
  ja: 'ARレーザータグ', zh: 'AR 激光对战', ko: 'AR 레이저 태그',
};

const el = typeof document === 'undefined' ? null : document.getElementById('boot');
let markReady; const ready = new Promise((r) => { markReady = r; });
let markDone; /** Résolue quand l'ouverture a quitté l'écran. */
export const bootDone = new Promise((r) => { markDone = r; });
/** À appeler quand le premier écran est prêt : l'ouverture ne s'efface jamais sur un écran à moitié chargé. */
export function bootReady() { markReady(); }

const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const frame = () => new Promise((r) => requestAnimationFrame(r));
const store = (fn) => { try { return fn(); } catch { return null; } };
const today = () => window.__LUMEN_DAY ?? new Date().toLocaleDateString('sv');

function stored() { return store(() => JSON.parse(localStorage.getItem('lumen.settings.v1') || '{}')) || {}; }

/** 'still' (moins d'animations), 'full' (première ouverture du jour) ou 'short'. */
export function bootVariant() {
  const q = new URLSearchParams(location.search);
  if (matchMedia('(prefers-reduced-motion: reduce)').matches) return 'still';
  if (q.get('intro') === 'full' || q.get('intro') === 'short') return q.get('intro');
  if (q.get('join')) return 'short'; // on arrive par un lien d'invitation : droit au salon
  return store(() => localStorage.getItem(SEEN_KEY)) === today() ? 'short' : 'full';
}

function tagline() { // même choix de langue que le reste de l'app : le réglage, sinon la première langue connue du téléphone
  const prefs = [stored().lang, ...(navigator.languages?.length ? navigator.languages : [navigator.language || 'fr'])];
  for (const p of prefs) { const c = String(p ?? '').slice(0, 2).toLowerCase(); if (TAGS[c]) return TAGS[c]; }
  return TAGS.en;
}

// L'app iOS garde son écran de lancement par-dessus la page jusqu'ici : même logo, même place, donc aucune coupure.
async function hideNativeSplash() {
  const cap = window.Capacitor;
  if (!window.LUMEN_APP || !cap?.nativePromise) return;
  try { cap.nativePromise('SplashScreen', 'hide', { fadeOutDuration: 120 }).catch(() => {}); } catch { return; }
  await wait(140);
}

function tick() { // une seule vibration, au moment du tir
  const cap = window.Capacitor;
  if (!window.LUMEN_APP || !cap?.nativePromise || stored().haptics === false) return;
  try { cap.nativePromise('Haptics', 'impact', { style: 'LIGHT' }).catch(() => {}); } catch { /* module absent */ }
}

async function run() {
  const $ = (s) => el.querySelector(s);
  const mark = $('.boot-mark'), beam = $('.boot-beam'), top = $('.boot-half.top'), bot = $('.boot-half.bot');
  const brackets = [...el.querySelectorAll('.boot-br')], words = [...el.querySelectorAll('.boot-word span')], tag = $('.boot-tag');
  const kind = bootVariant();
  el.dataset.variant = kind;
  el.classList.add('live'); // la page vit : on coupe le filet de sécurité CSS
  tag.textContent = tagline();

  let skipped = false, opening = false, skip; const skipP = new Promise((r) => { skip = r; });
  const anims = [], ends = [], used = new Set();
  // Toute la séquence est programmée d'un coup, avec des retards : elle se déroule ensuite sans dépendre du fil
  // principal, occupé à charger le jeu. Une 2e animation sur le même élément n'agit qu'à partir de son départ.
  const play = (node, frames, opts) => {
    const a = node.animate(frames, { easing: EASE, fill: used.has(node) ? 'forwards' : 'both', ...opts });
    used.add(node);
    const end = a.finished.catch(() => {});
    anims.push(a); ends.push(end);
    return end;
  };
  // un toucher passe tout : on saute droit à l'ouverture de l'écran
  el.addEventListener('pointerdown', () => { if (!skipped && !opening) { skipped = true; skip(); } });

  await frame(); await frame(); // la première image est à l'écran
  await hideNativeSplash();
  const started = performance.now();
  // le premier écran est prêt, ou 4 s se sont écoulées (on n'enferme jamais personne derrière l'ouverture)
  const screenReady = () => Promise.race([ready, wait(Math.max(0, 4000 - (performance.now() - started)))]);

  if (kind === 'still') {
    await Promise.all([screenReady(), Promise.race([wait(350), skipP])]);
    opening = true;
    await play(el, [{ opacity: 1 }, { opacity: 0 }], { duration: 200, easing: 'linear' });
    return;
  }
  const full = kind === 'full';
  if (full) await Promise.race([document.fonts?.load?.('italic 700 80px Oswald', 'LUMEN') ?? null, wait(900), skipP]);

  // position des équerres : rangées aux coins de l'écran par la feuille de style, amenées autour du viseur par transform
  const m = mark.getBoundingClientRect(), gap = m.width * 0.12;
  const lock = brackets.map((b) => {
    const r = b.getBoundingClientRect(), left = b.matches('.tl, .bl'), up = b.matches('.tl, .tr');
    const x = (left ? m.left - gap : m.right + gap - r.width) - r.left, y = (up ? m.top - gap : m.bottom + gap - r.height) - r.top;
    return { x, y, ox: left ? -30 : 30, oy: up ? -30 : 30 };
  });
  const at = (p, dx = 0, dy = 0, sc = 1) => `translate(${p.x + dx}px, ${p.y + dy}px) scale(${sc})`;
  const SHOT = full ? 400 : 210, TITLE = SHOT + 150, END = full ? TITLE + 1050 : SHOT + 360;
  const t0 = performance.now();

  if (!skipped) {
    // 1. Verrouillage : les quatre équerres se referment sur le viseur, comme sur une cible en jeu…
    brackets.forEach((b, i) => play(b, [{ transform: at(lock[i], lock[i].ox, lock[i].oy, 1.3), opacity: 0 }, { transform: at(lock[i]), opacity: 1 }], { duration: 220 }));
    play(mark, [{ transform: 'scale(1)' }, { transform: 'scale(.94)' }, { transform: 'scale(1)' }], { duration: 240 });
    // … et clignent une fois : cible verrouillée.
    if (full) brackets.forEach((b) => play(b, [{ opacity: 1 }, { opacity: 0.2 }, { opacity: 1 }], { duration: 110, delay: 250, easing: 'linear' }));
    // 2. Tir : le viseur s'écrase en un trait, le faisceau traverse l'écran, les équerres partent cadrer l'image.
    play(mark, [{ transform: 'scale(1)', opacity: 1 }, { transform: 'scale(2.4, .04)', opacity: 1, offset: 0.7 }, { transform: 'scale(3.2, .02)', opacity: 0 }], { duration: 170, delay: SHOT });
    play(beam, [{ transform: 'scaleX(0) scaleY(5)' }, { transform: 'scaleX(1) scaleY(1)' }], { duration: 260, delay: SHOT + 50 });
    brackets.forEach((b, i) => play(b, [{ transform: at(lock[i]), opacity: 1 }, { transform: 'translate(0px, 0px) scale(1)', opacity: 1 }], { duration: 320, delay: SHOT + 40 }));
    // une seule vibration, sur l'image du tir (abandonnée si le téléphone est en retard : jamais de vibration à contretemps)
    setTimeout(() => { if (!skipped && Math.abs(performance.now() - t0 - SHOT) < 80) tick(); }, SHOT);
    if (full) {
      // 3. Titre : les deux mots sortent du faisceau, l'un vers le haut, l'autre vers le bas.
      play(words[0], [{ transform: 'translateY(112%)' }, { transform: 'translateY(0)' }], { duration: 320, delay: TITLE });
      play(words[1], [{ transform: 'translateY(-112%)' }, { transform: 'translateY(0)' }], { duration: 320, delay: TITLE + 60 });
      play(tag, [{ opacity: 0, transform: 'translateY(6px)' }, { opacity: 1, transform: 'translateY(0)' }], { duration: 240, delay: TITLE + 240 });
    }
    await Promise.race([wait(END), skipP]); // version complète : le temps de lire deux mots
  }

  // Même état de départ pour l'ouverture, qu'on ait tout regardé ou touché l'écran en route :
  // faisceau tendu, viseur parti, équerres aux coins, titre en place s'il avait commencé à sortir.
  const titled = full && performance.now() - t0 >= TITLE;
  if (skipped) { for (const a of anims) { try { a.cancel(); } catch { /* déjà finie */ } } } else await Promise.all(ends);
  mark.style.opacity = '0'; beam.style.transform = 'none';
  for (const b of brackets) { b.style.opacity = '1'; b.style.transform = 'none'; }
  if (titled) { for (const w of words) w.style.transform = 'none'; tag.style.opacity = '1'; }
  await screenReady();
  opening = true;

  // 4. Ouverture : l'écran se fend le long du faisceau ; chaque moitié emporte son arête jaune.
  el.classList.add('split');
  await Promise.all([
    play(top, [{ transform: 'translateY(0)' }, { transform: 'translateY(-101%)' }], { duration: 340 }),
    play(bot, [{ transform: 'translateY(0)' }, { transform: 'translateY(101%)' }], { duration: 340 }),
  ]);
}

if (el) {
  run().catch((e) => console.error('[lumen] ouverture', e)).finally(() => {
    if (el.dataset.variant === 'full') store(() => localStorage.setItem(SEEN_KEY, today()));
    el.remove();
    markDone();
  });
} else markDone?.();
