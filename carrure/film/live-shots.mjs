// La série en plein écran, photographiée dans la vraie app pour le film et les affiches de la fiche App Store.
// La séance doit être ouverte sur un exercice à la barre qui a déjà un historique (film/seed.mjs).
// `take(nom)` prend la photo ; les noms : live-load, live-set, live-record, live-rest.
export async function liveShots(page, take, { goal = 6 } = {}) {
  await page.emulateMedia({ reducedMotion: 'no-preference' });       // la couleur ondule, comme sur un vrai iPhone
  await page.addStyleTag({ content: '#live { --safe-t: 26px; }' });  // sous les coins arrondis du téléphone dessiné
  const phase = want => page.waitForFunction(want => window.__carrure.live.phase() === want, want, { timeout: 15000 });
  const clock = (rate, held = false) => page.evaluate(([rate, held]) => {
    const { time } = window.__carrure.live;
    time.held = null; time.rate = rate;
    if (held) time.held = time.now();
  }, [rate, held]);
  // La séance reprise à zéro, sur son premier exercice.
  await page.evaluate(async goal => {
    const { state } = await import('/js/store.js');
    state.live = { on: false, pace: 'normal', ready: 3, sound: false };
    for (const it of state.active.items) for (const x of it.sets) x.done = false;
    for (const x of state.active.items[0].sets) x.r = goal;
    state.active.cur = 0; state.active.rest = null;
    (await import('/js/ui/workout.js')).openWorkout();
  }, goal);
  await page.click('[data-act="live"]');
  await phase('load');
  for (let i = 0; i < 8 && !(await page.locator('.lv-say .is-record').count()); i++) await page.click('[data-act="live-more"]');
  await page.waitForTimeout(900);
  await take('live-load');
  await page.click('[data-act="live-go"]'); await phase('ready');
  await page.click('.lv-stage'); await phase('set');
  await page.waitForFunction(n => +document.getElementById('live').dataset.count >= n, goal - 2, { timeout: 25000 });
  await page.waitForTimeout(900);
  await clock(1, true);                                              // l'instant est figé le temps de la photo
  await take('live-set');
  await clock(1);
  await phase('result');
  await page.waitForTimeout(1500);
  await take('live-record');
  await page.click('[data-act="live-rest"]'); await phase('rest');
  await page.waitForTimeout(1200);
  await take('live-rest');
  await page.click('[data-act="live-list"]');
  await page.emulateMedia({ reducedMotion: 'reduce' });
}
