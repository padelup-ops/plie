// Les sons de la séance, fabriqués dans l'app : la fin du repos, et le battement des répétitions.
// Ils se mélangent à la musique de la personne au lieu de la couper, et se taisent avec le bouton silencieux.

let audio = null;

function context() {
  if (!audio) {
    try { if (navigator.audioSession) navigator.audioSession.type = 'ambient'; } catch { /* ancien système : réglage par défaut */ }
    audio = new (window.AudioContext || window.webkitAudioContext)();
  }
  audio.resume();
  return audio;
}

function tone(f, at, length, gain, type = 'sine') {
  const o = audio.createOscillator(), g = audio.createGain();
  o.frequency.value = f; o.type = type;
  g.gain.setValueAtTime(0.0001, at);
  g.gain.exponentialRampToValueAtTime(gain, at + 0.012);
  g.gain.exponentialRampToValueAtTime(0.0001, at + length);
  o.connect(g).connect(audio.destination);
  o.start(at); o.stop(at + length + 0.02);
}

const play = fn => { try { fn(context().currentTime); } catch { /* pas de son : la vibration et l'écran suffisent */ } };

// Le son doit être réveillé par un appui : on le fait au premier geste de la séance.
export const primeAudio = () => play(() => {});

// Fin du repos, fin d'une série.
export const chime = () => play(now => { tone(660, now, 0.14, 0.25); tone(880, now + 0.16, 0.14, 0.25); });

// Un battement : grave en cours de série, plus haut sur les dernières répétitions et le compte à rebours.
export const beat = (high = false) => play(now => tone(high ? 520 : 260, now, 0.09, 0.22, 'triangle'));
