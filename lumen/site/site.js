// Site vitrine : langue FR/EN, présentoir 3D des blasters (le même que dans le jeu).

const WEAPONS = {
  pulse: { dmg: 12, rate: 140, mag: 24, fr: ['Pulse', 'Automatique, polyvalent.'], en: ['Pulse', 'Automatic, versatile.'] },
  scatter: { dmg: 38, rate: 800, mag: 5, fr: ['Gerbe', 'Dévastateur de près, cône large.'], en: ['Scatter', 'Devastating up close, wide cone.'] },
  needle: { dmg: 20, rate: 240, mag: 10, tier: 'rank', fr: ['Aiguille', 'Pistolet précis, tête ×2,2.'], en: ['Needle', 'Precise pistol, head ×2.2.'] },
  lance: { dmg: 55, rate: 1100, mag: 4, tier: 'pass', fr: ['Lance', 'Précision longue portée, zoom ×2.'], en: ['Lance', 'Long-range precision, ×2 zoom.'] },
  arc: { dmg: 15, rate: 110, mag: 21, burst: 3, gap: 380, tier: 'pass', fr: ['Arc', 'Rafale de 3 tirs.'], en: ['Arc', 'Burst of 3 shots.'] },
  echo: { dmg: 26, rate: 130, mag: 16, burst: 2, gap: 520, tier: 'pass', fr: ['Écho', 'Double tir, lunette ×1,5.'], en: ['Echo', 'Double tap, ×1.5 scope.'] },
  vortex: { dmg: 6, rate: 65, mag: 60, tier: 'pass', fr: ['Vortex', 'Mitrailleuse, 60 coups.'], en: ['Vortex', 'Minigun, 60 rounds.'] },
  nova: { dmg: 85, rate: 1700, mag: 2, tier: 'pass', fr: ['Nova', 'Canon lourd, traverse tout.'], en: ['Nova', 'Heavy cannon, pierces all.'] },
};
const $ = (id) => document.getElementById(id);
let lang = 'fr', weapon = 'pulse', showcase = null;

// ── Langue ──────────────────────────────────────────────────────────────
// Le français est dans la page ; l'anglais est dans data-en.
function setLang(l) {
  lang = l;
  document.documentElement.lang = l;
  for (const el of document.querySelectorAll('[data-en]')) {
    el.dataset.fr ??= el.innerHTML;
    el.innerHTML = l === 'en' ? el.dataset.en : el.dataset.fr;
  }
  for (const s of document.querySelectorAll('#lang [data-l]')) s.classList.toggle('on', s.dataset.l === l);
  const tape = document.querySelector('.tape div');
  const words = l === 'en' ? ['No ads', 'No account', 'No waiting timer', 'No loot boxes', 'No scan of your room'] : ['Pas de pub', 'Pas de compte', 'Pas de minuteur', 'Pas de coffres', 'Pas de scan de ta pièce'];
  tape.innerHTML = [...words, ...words].map((w) => `<span>${w}</span>`).join('');
  $('showcase').setAttribute('aria-label', l === 'en' ? '3D blaster' : 'Blaster en 3D');
  showWeapon(weapon);
  try { localStorage.setItem('lumen-site-lang', l); } catch { /* navigation privée */ }
}

// ── Blasters ────────────────────────────────────────────────────────────
function showWeapon(id) {
  weapon = id;
  const w = WEAPONS[id], [name, desc] = w[lang];
  $('w-name').textContent = name; $('w-desc').textContent = desc; $('ghost').textContent = name;
  // cadence réelle : une rafale compte tous ses tirs, pause comprise
  const perSec = w.burst ? w.burst * 1000 / ((w.burst - 1) * w.rate + w.gap) : 1000 / w.rate;
  $('v-dmg').textContent = w.burst ? `${w.dmg}×${w.burst}` : w.dmg;
  $('v-rate').textContent = `${perSec.toFixed(1)}/s`;
  $('v-mag').textContent = w.mag;
  $('s-dmg').style.width = `${Math.min(100, (w.dmg * (w.burst || 1)) / 55 * 100)}%`;
  $('s-rate').style.width = `${Math.min(100, perSec / 7.2 * 100)}%`;
  $('s-mag').style.width = `${Math.min(100, w.mag / 24 * 100)}%`;
  $('w-tag').hidden = !w.tier;
  $('w-tag').textContent = w.tier === 'rank' ? (lang === 'en' ? 'Earned at rank 3' : 'Gagné au rang 3') : lang === 'en' ? 'Arena Pass' : 'Pass Arène';
  for (const b of $('tabs').children) { b.classList.toggle('on', b.dataset.w === id); b.setAttribute('aria-selected', b.dataset.w === id); }
  showcase?.setWeapon(id);
}
$('tabs').addEventListener('click', (e) => { const b = e.target.closest('[data-w]'); if (b) showWeapon(b.dataset.w); });
$('lang').addEventListener('click', () => setLang(lang === 'fr' ? 'en' : 'fr'));

let saved = null;
try { saved = localStorage.getItem('lumen-site-lang'); } catch { /* ignore */ }
setLang(saved || (navigator.language?.toLowerCase().startsWith('fr') ? 'fr' : 'en'));

// ── Présentoir 3D ───────────────────────────────────────────────────────
// Chargé après le texte : la page reste lisible sans WebGL (le présentoir est alors masqué).
async function start3d() {
  const canvas = $('showcase');
  try {
    const { WeaponShowcase } = await import('/js/game/gfx3d.js');
    showcase = new WeaponShowcase(canvas);
    showcase.setWeapon(weapon); showcase.resize();
    if (!matchMedia('(prefers-reduced-motion: reduce)').matches) showcase.start(); else showcase._frame(0);
    $('armory').classList.add('live');
    new ResizeObserver(() => showcase.resize()).observe(canvas);
    // on ne dessine que lorsque le présentoir est à l'écran
    new IntersectionObserver(([en]) => {
      if (matchMedia('(prefers-reduced-motion: reduce)').matches) return;
      if (en.isIntersecting) showcase.start(); else showcase.stop();
    }).observe(canvas);
    let last = null;
    canvas.addEventListener('pointerdown', (e) => { last = e.clientX; canvas.setPointerCapture(e.pointerId); });
    canvas.addEventListener('pointermove', (e) => { if (last === null) return; showcase.nudge(e.clientX - last); last = e.clientX; });
    const end = () => { last = null; };
    canvas.addEventListener('pointerup', end); canvas.addEventListener('pointercancel', end);
  } catch (e) {
    console.warn('[site] présentoir 3D indisponible', e);
    $('armory').classList.add('flat');
  }
}
start3d();

// ── Apparition des sections au défilement ───────────────────────────────
if ('IntersectionObserver' in window && !matchMedia('(prefers-reduced-motion: reduce)').matches) {
  const io = new IntersectionObserver((es) => { for (const e of es) if (e.isIntersecting) { e.target.classList.add('in'); io.unobserve(e.target); } }, { rootMargin: '0px 0px -8% 0px' });
  for (const el of document.querySelectorAll('.sec-head, .steps > li, .board > div, .duo > article, .price > *, .tablet, .faq > details')) { el.classList.add('rise'); io.observe(el); }
}
