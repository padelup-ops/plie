// La page d'accueil de Carrure.

// Le lien de l'app dans l'App Store : Apple renvoie chacun vers la fiche de son pays.
// Vide, les boutons ouvriraient l'app dans le navigateur (elle y marche en entier, gratuitement).
const APP_STORE_URL = 'https://apps.apple.com/app/id6852574260';
// Une adresse de contact à afficher en bas de page (facultatif), par exemple 'bonjour@exemple.fr'.
const CONTACT_EMAIL = '';

const TEXT = {
  fr: { open: 'Ouvrir l\'app', store: 'Télécharger sur l\'App Store', short: 'Télécharger', live: 'Pour iPhone. Gratuit, sans compte ni abonnement.' },
  en: { open: 'Open the app', store: 'Download on the App Store', short: 'Download', live: 'For iPhone. Free, no account, no subscription.' }
};

// ——— Langue : français par défaut, anglais pour les autres, et un bouton pour changer ———
const stored = (() => { try { return localStorage.getItem('carrure.site.lang'); } catch { return null; } })();
let lang = stored || ((navigator.language || 'fr').toLowerCase().startsWith('fr') ? 'fr' : 'en');

function applyLang() {
  document.documentElement.lang = lang;
  for (const el of document.querySelectorAll('[data-en]')) {
    if (!el.dataset.fr) el.dataset.fr = el.textContent;
    el.textContent = lang === 'en' ? el.dataset.en : el.dataset.fr;
  }
  for (const img of document.querySelectorAll('[data-en-alt]')) {
    if (!img.dataset.frAlt) img.dataset.frAlt = img.alt;
    img.alt = lang === 'en' ? img.dataset.enAlt : img.dataset.frAlt;
  }
  document.getElementById('lang').textContent = lang === 'en' ? 'FR' : 'EN';
  // Le bouton principal : l'App Store dès que le lien existe, sinon l'app dans le navigateur.
  for (const a of document.querySelectorAll('[data-store]')) {
    a.href = APP_STORE_URL || 'app/';
    const label = a.querySelector('[data-store-label]');
    if (label) label.textContent = TEXT[lang][APP_STORE_URL ? label.dataset.storeLabel || 'store' : 'open'];
  }
  const note = document.querySelector('[data-store-note]');
  if (note && APP_STORE_URL) note.textContent = TEXT[lang].live;
  const contact = document.querySelector('[data-contact]');
  if (contact && CONTACT_EMAIL) { contact.hidden = false; contact.href = `mailto:${CONTACT_EMAIL}`; }
}
applyLang();
document.getElementById('lang').addEventListener('click', () => {
  lang = lang === 'en' ? 'fr' : 'en';
  try { localStorage.setItem('carrure.site.lang', lang); } catch { /* navigation privée */ }
  applyLang();
  startStage();
});

// ——— L'ouverture animée : la vraie scène de l'app, rejouée d'un appui ———
let player = null;
async function startStage() {
  const host = document.getElementById('stage');
  try {
    const [{ buildIntro, INTRO }, motion] = await Promise.all([import('./app/js/ui/intro.js'), import('./app/js/ui/motion.js')]);
    await document.fonts.load('800 100px "Big Shoulders Display"');
    player?.stop();
    const fr = lang === 'fr';
    const intro = buildIntro({
      sym: '€', symFirst: !fr,
      tail: fr ? 'POUR T\'ENTRAÎNER. POUR DE BON.' : 'TO TRAIN. FOR GOOD.',
      sign: fr ? '0 € POUR T\'ENTRAÎNER. POUR DE BON.' : '€0 TO TRAIN. FOR GOOD.',
      word: 'CARRURE'
    });
    host.replaceChildren(intro.el);
    intro.measure();
    player = motion.player(intro.render, INTRO.duration);
    player.play(0);
    intro.el.addEventListener('click', () => (player.done ? player.play(0) : player.finish()));
  } catch {
    // Sans la scène (vieux navigateur, fichier manquant), le nom suffit.
    host.textContent = 'CARRURE';
    host.classList.add('plain');
  }
}
startStage();
