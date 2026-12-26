// Mouvement dirigé par le temps : chaque image est une fonction de l'instant t (en secondes).
// On peut donc jouer une animation, la passer d'un geste, ou la figer à une image précise
// (tests, captures, film). Rien ne dépend de l'image précédente.

export const clamp01 = x => (x < 0 ? 0 : x > 1 ? 1 : x);
export const lerp = (a, b, k) => a + (b - a) * k;
// Avancement entre deux instants, borné à 0..1.
export const seg = (t, a, b) => clamp01((t - a) / (b - a));
// Un saut : part de 0, monte à `height` au milieu, revient à 0.
export const hop = (t, a, b, height) => { const u = seg(t, a, b); return height * 4 * u * (1 - u); };

export const ease = {
  in: k => k * k,
  out: k => 1 - (1 - k) ** 3,
  out4: k => 1 - (1 - k) ** 4,
  inOut: k => (k < 0.5 ? 4 * k ** 3 : 1 - ((-2 * k + 2) ** 3) / 2),
  // Dépasse un peu la cible avant de s'y poser.
  back: k => { const c = 1.70158; return 1 + (c + 1) * (k - 1) ** 3 + c * (k - 1) ** 2; }
};

export const reducedMotion = () => typeof matchMedia === 'function' && matchMedia('(prefers-reduced-motion: reduce)').matches;

// Joue render(t) de 0 à `duration`. `cues` : instants signalés une fois à onCue(i) (retour haptique).
// Avec « réduire les animations », on va droit à la dernière image.
export function player(render, duration, { cues = [], onCue, onEnd } = {}) {
  let raf = 0, at = 0, done = false, fired = -1;
  const api = {
    duration,
    get t() { return at; },
    get done() { return done; },
    seek(t) { at = Math.max(0, Math.min(duration, t)); render(at); return api; },
    play(from = 0) {
      cancelAnimationFrame(raf);
      if (reducedMotion() || from >= duration) return api.finish();
      done = false; fired = -1;
      const start = performance.now() - from * 1000;
      const tick = now => {
        const t = (now - start) / 1000;
        api.seek(t);
        cues.forEach((c, i) => { if (i > fired && t >= c) { fired = i; onCue?.(i); } });
        if (t >= duration) return api.finish();
        raf = requestAnimationFrame(tick);
      };
      api.seek(from);
      raf = requestAnimationFrame(tick);
      return api;
    },
    finish() { cancelAnimationFrame(raf); api.seek(duration); if (!done) { done = true; onEnd?.(); } return api; },
    stop() { cancelAnimationFrame(raf); return api; }
  };
  return api;
}
