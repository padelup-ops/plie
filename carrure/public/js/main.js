// Démarrage : charge l'état, affiche l'accueil ou l'app, relie les écrans entre eux.
// Aucune offre n'est affichée ici, ni au lancement ni plus tard : l'écran du Pass ne s'ouvre que sur demande.

import { state, subscribe } from './store.js';
import { app } from './app.js';
import { initStore, hideSplash, inApp } from './native.js';
import { renderTabs, closeAllSheets, sheetCount } from './ui/shell.js';
import { renderOnboarding } from './ui/onboarding.js';
import { renderToday } from './ui/today.js';
import { renderPlan } from './ui/plan.js';
import { renderLibrary, openExercise } from './ui/library.js';
import { renderProgress } from './ui/progress.js';
import { renderFood } from './ui/food.js';
import { openWorkout, workoutOpen } from './ui/workout.js';
import { openSettings, applyLook } from './ui/settings.js';
import { openPass, openPricing } from './ui/pass.js';

const VIEWS = { today: renderToday, plan: renderPlan, library: renderLibrary, progress: renderProgress, food: renderFood };
let tab = 'today';

const view = () => document.getElementById('view');

function render() {
  applyLook();
  if (!state.onboarded || !state.program) {
    document.body.classList.add('onboarding');
    renderOnboarding(view(), () => { tab = 'today'; render(); });
    return;
  }
  document.body.classList.remove('onboarding');
  renderTabs(tab, go);
  const scroll = view().scrollTop;
  VIEWS[tab](view());
  view().scrollTop = scroll;
}

function go(next) {
  if (next === tab) { view().scrollTo({ top: 0 }); return; }
  tab = next;
  render();
  view().scrollTop = 0;
}

Object.assign(app, {
  render, go, openWorkout, openSettings, openPass, openPricing, openExercise,
  restart() { closeAllSheets(); tab = 'today'; render(); }
});

// Chaque changement de données redessine l'écran courant, sauf pendant une séance (elle se redessine elle-même).
subscribe(() => { if (!workoutOpen()) render(); });

render();
hideSplash();
initStore();

// Hors de l'app iPhone : la page fonctionne hors ligne après la première visite.
if (!inApp() && 'serviceWorker' in navigator && location.protocol === 'https:') {
  navigator.serviceWorker.register('sw.js').catch(() => {});
}

// Pour les tests de bout en bout : un état lisible de l'extérieur.
Object.assign(window.__carrure ||= {}, { state, sheetCount, tab: () => tab });
