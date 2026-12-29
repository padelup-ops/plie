// La série en plein écran, filmée dans la vraie app, image par image (60 par seconde), pour le film.
// L'horloge de la page est tenue par ce script : elle avance d'une image, on photographie, et ainsi de suite.
// Seul le rythme est mis en scène : une répétition toutes les 0,5 s, sur la pulsation du film. Tout le reste
// (la charge, le compte, la couleur qui monte, le record) est ce que l'app affiche d'elle-même.
//
// Écrit <dossier>/live/NNNN.jpg et <dossier>/live/live.json : pour chaque image du film, la photo à montrer, et la
// couleur qui monte (hauteur, vague), que le film prolonge autour du téléphone.
import { mkdir, writeFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';

export const FPS = 60, REPS = 6;
// En secondes depuis la première image. Les mêmes instants que LIVE dans film.js.
export const PLAN = { from: -0.5, more: [0.45, 0.7], go: 1, set: 1.5, end: 5, until: 7.3 };

export async function liveFrames(page, out, problems) {
  const dir = `${out}live/`;
  await mkdir(dir, { recursive: true });
  await page.emulateMedia({ reducedMotion: 'no-preference' });
  await page.addStyleTag({ content: '#live { --safe-t: 26px; }' });      // sous les coins arrondis du téléphone dessiné
  await page.evaluate(async goal => {
    const { state } = await import('/js/store.js');
    (await import('/js/core/live.js')).PACES.fast = 0.5;
    state.live = { on: false, pace: 'fast', ready: 3, sound: false };
    for (const it of state.active.items) for (const x of it.sets) x.done = false;
    for (const x of state.active.items[0].sets) x.r = goal;
    state.active.cur = 0; state.active.rest = null;
    (await import('/js/ui/workout.js')).openWorkout();
  }, REPS);
  await page.click('[data-act="live"]');
  await page.waitForFunction(() => window.__carrure.live.phase() === 'load', null, { timeout: 15000 });
  await page.waitForTimeout(900);
  // Deux crans sous la première charge qui serait un record : on l'atteindra devant la caméra.
  for (let i = 0; i < 12 && !(await page.locator('.lv-say .is-record').count()); i++) await page.click('[data-act="live-more"]');
  await page.click('[data-act="live-less"]'); await page.click('[data-act="live-less"]');
  await page.waitForTimeout(1200);

  // À partir d'ici, plus rien n'avance tout seul : ni l'horloge, ni les transitions de la feuille de style.
  await page.clock.install({ time: await page.evaluate(() => Date.now()) });
  await page.clock.pauseAt(await page.evaluate(() => Date.now() + 1000));
  const press = sel => page.evaluate(sel => document.querySelector(sel)?.click(), sel);
  const wait = want => page.evaluate(want => window.__carrure.live.phase() === want, want);
  const todo = [
    ...PLAN.more.map(at => [at, '[data-act="live-more"]']),
    [PLAN.go, '[data-act="live-go"]'], [PLAN.set, '.lv-stage'], [PLAN.end, null]
  ];
  const seen = new Map(), frames = [];
  const total = Math.round((PLAN.until - PLAN.from) * FPS);
  let clock = 0;
  for (let f = 0; f < total; f++) {
    const t = PLAN.from + f / FPS;
    while (todo.length && t >= todo[0][0] - 1e-6) {
      const [at, sel] = todo.shift();
      if (sel) await press(sel);
      else if (!(await wait('result'))) await press('[data-act="live-end"]');      // « J'ai fini », si l'app n'a pas déjà conclu
    }
    const next = Math.round((f + 1) * 1000 / FPS);
    await page.clock.runFor(next - clock); clock = next;
    const info = await page.evaluate(ms => {
      for (const a of document.getAnimations()) {
        a.pause();
        a.film = (a.film || 0) + ms;
        const end = a.effect?.getComputedTiming().endTime;
        if (Number.isFinite(end) && a.film >= end) a.finish(); else a.currentTime = a.film;
      }
      const live = window.__carrure.live, s = live.scene(), r = v => Math.round((v || 0) * 1e4) / 1e4;
      return {
        phase: live.phase(), count: +(document.getElementById('live').dataset.count || 0),
        // De quoi retracer la même vague hors du téléphone (surface(), dans public/js/ui/scene.js).
        t: r(live.time.now()), vel: r(s.fig.vel), x: r(s.fig.x), r: r(s.fig.r),
        layers: s.layers.map(l => [l.color, r(l.level), r(l.seed)])
      };
    }, 1000 / FPS);
    const shot = await page.screenshot({ type: 'jpeg', quality: 88, animations: 'allow' });
    const key = createHash('md5').update(shot).digest('hex');
    if (!seen.has(key)) { seen.set(key, seen.size); await writeFile(`${dir}${String(seen.size - 1).padStart(4, '0')}.jpg`, shot); }
    frames.push({ img: seen.get(key), ...info });
  }
  const at = n => PLAN.from + frames.findIndex(x => x.count === n) / FPS;
  const hits = Array.from({ length: REPS }, (_, i) => Math.round(at(i + 1) * 100) / 100);
  if (frames.at(-1).phase !== 'result' || hits.some(x => !(x > 0))) problems.push(`série filmée incomplète : ${frames.at(-1).phase}, ${hits}`);
  await writeFile(`${dir}live.json`, JSON.stringify({ fps: FPS, from: PLAN.from, images: seen.size, hits, frames }));
  await page.emulateMedia({ reducedMotion: 'reduce' });
  return { images: seen.size, frames: frames.length, hits };
}
