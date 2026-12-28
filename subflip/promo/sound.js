/* Subflip — la bande-son de la vidéo de présentation.
 *
 * Aucun son n'est enregistré ni emprunté : tout est fabriqué ici (Web Audio), à partir de la liste que promo.js
 * dresse de ce qui se passe à l'image (window.promo.cues). L'image et le son suivent donc la même chronologie.
 *
 * Ce qu'on entend : une nappe douce qui change d'accord à chaque moment de la vidéo ; une note de marimba pour
 * chaque abonnement qui surgit, puis qui se pose ; un souffle pour le texte, le bloc et la caméra ; un cliquetis
 * quand les chiffres du montant défilent, un coup net quand ils s'arrêtent, et une clochette ; du papier quand la
 * page tourne ; un rythme à 120 à la minute, qui se tait juste avant que la lame ne tranche l'image ; l'acier du
 * couteau, le coup sur la planche, les morceaux qui tombent ; l'accord de ré, égrené, au carton de fin.
 *
 * window.promo.sound() rend la bande-son ; window.promo.wav() la donne à l'enregistreur (tools/promo.js) en
 * PCM 16 bits. À l'écran, un clic sur la vidéo lance le son, calé sur l'image ; un autre le coupe.
 */
(function () {
  'use strict';

  const promo = window.promo;
  const RATE = 48000;
  const PEAK = 0.84; // le plus fort de la bande-son : 1,5 dB sous le maximum

  /** Un hasard qui se répète : d'un enregistrement à l'autre, la bande-son ne change pas (à l'arrondi près). */
  function dice(seed) {
    let a = seed >>> 0;
    return () => {
      a = (a + 0x6d2b79f5) >>> 0;
      let t = a;
      t = Math.imul(t ^ (t >>> 15), t | 1);
      t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }

  const STEPS = { C: -9, D: -7, E: -5, F: -4, G: -2, A: 0, B: 2 };
  /** « F#4 » → sa fréquence (la 4 = 440 Hz). */
  function hz(name) {
    const sharp = name[1] === '#' ? 1 : 0;
    return 440 * Math.pow(2, (STEPS[name[0]] + sharp + (Number(name.slice(1 + sharp)) - 4) * 12) / 12);
  }

  // Tout est en ré majeur. Un accord par moment de la vidéo : ré (les abonnements), sol (le calendrier),
  // si mineur (ce qui arrive), mi mineur (la planche), la (le second coup), sol (ce qu'il reste à payer),
  // ré (le carton de fin).
  const CHORDS = [
    { bass: 'D2', notes: ['D3', 'A3', 'E4', 'F#4'] },
    { bass: 'G2', notes: ['G3', 'B3', 'D4', 'A4'] },
    { bass: 'B2', notes: ['B3', 'D4', 'F#4', 'A4'] },
    { bass: 'E2', notes: ['E3', 'B3', 'D4', 'F#4', 'G4'] },
    { bass: 'A2', notes: ['A3', 'C#4', 'E4', 'B4'] },
    { bass: 'G2', notes: ['G3', 'B3', 'D4', 'F#4', 'A4'] },
    { bass: 'D2', notes: ['D3', 'A3', 'D4', 'F#4', 'A4', 'E5'] },
  ];
  const POPS = ['D4', 'E4', 'F#4', 'A4', 'B4', 'D5']; // les tuiles surgissent : la gamme monte
  const LANDS = ['D5', 'E5', 'G5', 'A5', 'B5', 'D6']; // elles se posent : plus haut, sur l'accord de sol
  const ROWS = ['F#5', 'D5', 'B4', 'A4', 'F#4']; // les lignes de la liste : la gamme redescend
  const RINGS = { first: ['B5', 'D6'], next: ['F#5'], home: ['C#6', 'E6'] }; // le montant s'arrête
  const LOGO = ['D4', 'A4', 'D5', 'F#5', 'A5']; // le carton de fin

  function noise(ctx, seconds, rnd) {
    const buffer = ctx.createBuffer(1, Math.round(seconds * RATE), RATE), data = buffer.getChannelData(0);
    for (let i = 0; i < data.length; i++) data[i] = rnd() * 2 - 1;
    return buffer;
  }

  /** Du papier froissé : une pluie serrée de petits craquements, de force inégale mais sans éclat isolé. */
  function crumple(ctx, rnd) {
    const buffer = ctx.createBuffer(1, RATE, RATE), data = buffer.getChannelData(0);
    let level = 0;
    for (let i = 0; i < data.length; i++) {
      if (rnd() < 0.012) level = Math.max(level, 0.25 + 0.45 * rnd() * rnd());
      data[i] = level * (rnd() * 2 - 1);
      level *= 0.975;
    }
    return buffer;
  }

  /** L'écho d'une pièce : du bruit qui s'éteint en une seconde et demie, de plus en plus sourd. */
  function echo(ctx) {
    const n = Math.round(1.6 * RATE), buffer = ctx.createBuffer(2, n, RATE);
    for (let channel = 0; channel < 2; channel++) {
      const data = buffer.getChannelData(channel), rnd = dice(77 + channel);
      let low = 0;
      for (let i = 0; i < n; i++) {
        const t = i / RATE;
        low += (0.06 + 0.5 * Math.exp(-t * 3)) * (rnd() * 2 - 1 - low);
        data[i] = t < 0.012 ? 0 : low * Math.exp(-(t - 0.012) * 4.6);
      }
    }
    return buffer;
  }

  /** Une courbe en cloche, de 0 à [level] puis à 0, la bosse à la fraction [peak] de la durée. */
  function bump(level, peak) {
    const n = 96, curve = new Float32Array(n), power = Math.log(0.5) / Math.log(peak);
    for (let i = 0; i < n; i++) curve[i] = level * Math.pow(Math.sin(Math.PI * Math.pow(i / (n - 1), power)), 2);
    return curve;
  }

  /** Branche dans [ctx] tout ce que disent les [cues] ; la vidéo dure [duration] secondes. */
  function score(ctx, cues, duration) {
    const rnd = dice(20261217);
    const master = ctx.createGain();
    // Les coups les plus forts sont un peu retenus : le reste peut monter, et s'entend sur un téléphone.
    const hold = ctx.createDynamicsCompressor();
    hold.threshold.value = -18;
    hold.knee.value = 8;
    hold.ratio.value = 3;
    hold.attack.value = 0.002;
    hold.release.value = 0.14;
    master.connect(hold).connect(ctx.destination);
    // Tout s'éteint avant la dernière image.
    master.gain.setValueAtTime(1, duration - 1.3);
    master.gain.linearRampToValueAtTime(0, duration - 0.04);

    const room = ctx.createConvolver();
    room.buffer = echo(ctx);
    const wet = ctx.createGain();
    wet.gain.value = 0.55;
    room.connect(wet).connect(master);
    const hiss = noise(ctx, 3, rnd);
    const crackle = crumple(ctx, rnd);

    /** Place un son à gauche ou à droite ([pan] de -1 à 1) et en envoie une part ([send]) dans la pièce. */
    function plug(node, pan, send) {
      const place = ctx.createStereoPanner();
      place.pan.value = pan || 0;
      node.connect(place).connect(master);
      if (send) {
        const tap = ctx.createGain();
        tap.gain.value = send;
        place.connect(tap).connect(room);
      }
      return place;
    }

    /** Une note pure qui s'éteint : [level] au plus fort, [fade] la constante de temps de l'extinction. */
    function tone(at, freq, level, fade, o = {}) {
      const osc = ctx.createOscillator(), gain = ctx.createGain(), attack = o.attack || 0.003;
      osc.type = o.type || 'sine';
      osc.frequency.setValueAtTime(freq, at);
      if (o.to) osc.frequency.exponentialRampToValueAtTime(o.to, at + o.glide);
      gain.gain.setValueAtTime(0, at);
      gain.gain.linearRampToValueAtTime(level, at + attack);
      gain.gain.setTargetAtTime(0, at + attack, fade);
      osc.connect(gain);
      plug(gain, o.pan, o.send);
      osc.start(at);
      osc.stop(at + attack + fade * 10);
    }

    /** Un petit coup sec : un grain de bruit, autour de [freq] hertz. */
    function tick(at, level, pan, freq, send) {
      const src = ctx.createBufferSource(), band = ctx.createBiquadFilter(), gain = ctx.createGain();
      src.buffer = hiss;
      band.type = 'bandpass';
      band.frequency.value = freq;
      band.Q.value = 1.6;
      gain.gain.setValueAtTime(0, at);
      gain.gain.linearRampToValueAtTime(level, at + 0.0015);
      gain.gain.setTargetAtTime(0, at + 0.0015, 0.007);
      src.connect(band).connect(gain);
      plug(gain, pan, send);
      src.start(at, rnd() * 2.5);
      src.stop(at + 0.09);
    }

    /** Une note de marimba : le corps de la lame, son harmonique claire, et le coup de la baguette. */
    function mallet(at, name, level, pan, send = 0.35) {
      const freq = hz(name);
      tone(at, freq, level, 0.14 + 30 / freq, { pan, send });
      tone(at, freq * 4, level * 0.2, 0.03, { pan, send });
      tick(at, level * 0.5, pan, Math.min(5200, freq * 6), send * 0.5);
    }

    /** Une clochette : des partiels qui ne sont pas des harmoniques, vite éteints. */
    function bell(at, name, level, pan) {
      const freq = hz(name);
      tone(at, freq, level, 0.38, { pan, send: 0.7 });
      tone(at, freq * 2.76, level * 0.16, 0.14, { pan, send: 0.7 });
      tone(at, freq * 5.4, level * 0.05, 0.06, { pan, send: 0.7 });
    }

    /** L'acier d'une lame : des partiels aigus, serrés, qui tiennent un instant. */
    function steel(at, level, pan, fade) {
      [2637, 3951, 5274, 6720, 8372].forEach((freq, n) => {
        tone(at, freq, level * [1, 0.7, 0.5, 0.36, 0.2][n], fade * (0.32 - n * 0.045), { attack: 0.006, pan: (pan || 0) + (n % 2 ? 0.15 : -0.15), send: 0.5 });
      });
    }

    /** Un coup sourd : quelque chose se pose. La seconde note le fait entendre sur un petit haut-parleur. */
    function thump(at, level, pan) {
      tone(at, 150, level, 0.085, { to: 58, glide: 0.13, attack: 0.004, pan, send: 0.12 });
      tone(at, 330, level * 0.28, 0.035, { to: 170, glide: 0.07, attack: 0.003, pan, send: 0.12 });
    }

    /** Un souffle : du bruit dont la couleur glisse de [from] à [to] hertz ; il peut passer d'un côté à l'autre. */
    function breath(at, seconds, level, from, to, o = {}) {
      const src = ctx.createBufferSource(), band = ctx.createBiquadFilter(), gain = ctx.createGain();
      src.buffer = hiss;
      src.loop = true;
      band.type = 'bandpass';
      band.Q.value = o.q || 0.8;
      band.frequency.setValueAtTime(from, at);
      band.frequency.exponentialRampToValueAtTime(to, at + seconds);
      gain.gain.value = 0;
      gain.gain.setValueCurveAtTime(bump(level, o.peak || 0.45), at, seconds);
      src.connect(band).connect(gain);
      const place = plug(gain, o.pan, o.send == null ? 0.25 : o.send);
      if (o.to != null) {
        place.pan.setValueAtTime(o.pan || 0, at);
        place.pan.linearRampToValueAtTime(o.to, at + seconds);
      }
      src.start(at, rnd() * 2);
      src.stop(at + seconds + 0.05);
    }

    /** La page qui tourne : le papier frotte l'air, craque en passant la reliure, et se pose quand il revient. */
    function paper(at, seconds, forward, pan) {
      // La force du frottement le long du mouvement, à l'aller ; au retour, la même à l'envers.
      const shape = [0, 0.3, 0.72, 0.95, 1, 0.82, 0.6, 0.74, 0.66, 0.4, 0.18, 0.05, 0];
      const points = forward ? shape : shape.slice().reverse();
      const n = 96, rub = new Float32Array(n), crack = new Float32Array(n);
      for (let i = 0; i < n; i++) {
        const x = (i / (n - 1)) * (points.length - 1), k = Math.min(points.length - 2, Math.floor(x));
        const force = points[k] + (points[k + 1] - points[k]) * (x - k);
        const moved = forward ? i / (n - 1) : 1 - i / (n - 1);
        rub[i] = 0.45 * force;
        // Le craquement : surtout quand la feuille passe par-dessus la reliure.
        crack[i] = 0.3 * force * (0.35 + 0.65 * Math.exp(-Math.pow((moved - 0.58) / 0.2, 2)));
      }
      const colours = forward ? [900, 3600, 2000] : [2000, 3600, 900];
      const turn = forward ? 0.55 : 0.45;

      const air = ctx.createBufferSource(), band = ctx.createBiquadFilter(), rubbing = ctx.createGain();
      air.buffer = hiss;
      air.loop = true;
      band.type = 'bandpass';
      band.Q.value = 0.7;
      band.frequency.setValueAtTime(colours[0], at);
      band.frequency.exponentialRampToValueAtTime(colours[1], at + seconds * turn);
      band.frequency.exponentialRampToValueAtTime(colours[2], at + seconds);
      rubbing.gain.value = 0;
      rubbing.gain.setValueCurveAtTime(rub, at, seconds);
      air.connect(band).connect(rubbing);
      plug(rubbing, pan, 0.18);
      air.start(at, rnd() * 2);
      air.stop(at + seconds + 0.05);

      const sheet = ctx.createBufferSource(), high = ctx.createBiquadFilter(), cracking = ctx.createGain();
      sheet.buffer = crackle;
      sheet.loop = true;
      high.type = 'highpass';
      high.frequency.value = 2800;
      cracking.gain.value = 0;
      cracking.gain.setValueCurveAtTime(crack, at, seconds);
      sheet.connect(high).connect(cracking);
      plug(cracking, pan, 0.1);
      sheet.start(at, rnd() * 0.5);
      sheet.stop(at + seconds + 0.05);

      // Le corps de la feuille : un battement plus grave, au plus vif du mouvement.
      breath(forward ? at + 0.04 : at + seconds - 0.44, 0.4, 0.3, forward ? 300 : 520, forward ? 520 : 300, { pan, peak: 0.4, q: 1, send: 0.1 });

      if (forward) {
        tick(at + 0.02, 0.06, pan, 2400, 0.1); // la feuille se décolle
      } else {
        tick(at + seconds - 0.04, 0.12, pan, 900, 0.1); // elle se repose sur le bloc
        tone(at + seconds - 0.04, 190, 0.08, 0.03, { to: 110, glide: 0.06, pan });
      }
    }

    /**
     * La nappe : chaque note de l'accord au milieu, doublée de chaque côté par une voix à peine désaccordée,
     * et la basse. Les voix de côté sont discrètes : sur un seul haut-parleur, la note ondule sans s'éteindre.
     * Un soupçon de la même note une octave plus haut : le haut-parleur d'un téléphone ne rend pas les graves.
     */
    function pad(at, until, chord, level) {
      const rise = at === 0 ? 1.4 : 0.7, fall = 0.9;
      const soft = ctx.createBiquadFilter(), swell = ctx.createGain();
      soft.type = 'lowpass';
      soft.Q.value = 0.4;
      soft.frequency.setValueAtTime(600, at);
      soft.frequency.linearRampToValueAtTime(1500, at + rise + 0.8);
      swell.gain.setValueAtTime(0, at);
      swell.gain.linearRampToValueAtTime(level / chord.notes.length, at + rise);
      swell.gain.setValueAtTime(level / chord.notes.length, Math.max(at + rise, until));
      swell.gain.linearRampToValueAtTime(0, Math.max(at + rise, until) + fall);
      const voice = (freq, type, cents, pan, gain) => {
        const osc = ctx.createOscillator(), place = ctx.createStereoPanner(), amount = ctx.createGain();
        osc.type = type;
        osc.frequency.value = freq;
        osc.detune.value = cents;
        place.pan.value = pan;
        amount.gain.value = gain;
        osc.connect(amount).connect(place).connect(soft);
        osc.start(at);
        osc.stop(Math.max(at + rise, until) + fall + 0.05);
      };
      chord.notes.forEach((name, n) => {
        voice(hz(name), 'triangle', 0, 0, 1);
        voice(hz(name), 'triangle', -5, -0.55, 0.3);
        voice(hz(name), 'triangle', 5, 0.55, 0.3);
        voice(hz(name) * 2, 'sine', 0, n % 2 ? 0.3 : -0.3, 0.12);
      });
      voice(hz(chord.bass), 'sine', 0, 0, 1.2);
      soft.connect(swell);
      swell.connect(master);
      const tap = ctx.createGain();
      tap.gain.value = 0.4;
      swell.connect(tap).connect(room);
    }

    const chords = cues.filter((cue) => cue.sound === 'chord');
    for (const cue of cues) {
      const at = Math.max(0, cue.at), pan = cue.pan || 0;
      switch (cue.sound) {
        case 'chord': {
          const next = chords[chords.indexOf(cue) + 1];
          pad(at, next ? next.at : duration - 1.4, CHORDS[cue.n % CHORDS.length], 0.2);
          break;
        }
        case 'line': // une ligne de texte monte
          breath(at, cue.seconds, 0.25, 700, 2600, { pan, peak: 0.3 });
          break;
        case 'pop': // une tuile surgit
          mallet(at, POPS[cue.n % POPS.length], 0.2, pan);
          tone(at, 380, 0.05, 0.03, { to: 760, glide: 0.06, pan });
          break;
        case 'rise': // le bloc monte et se pose
          breath(at, cue.seconds, 0.35, 240, 1500, { pan, peak: 0.27 });
          thump(at + 0.3, 0.3, pan);
          break;
        case 'fly': // une tuile file vers son jour
          breath(at, cue.seconds, 0.13, 1200, 3200, { pan, to: cue.to, peak: 0.5, q: 1.1 });
          break;
        case 'land': // elle s'y pose
          mallet(at, LANDS[cue.n % LANDS.length], 0.16, pan);
          tick(at, 0.1, pan, 3800, 0.1);
          break;
        case 'roll': { // le montant défile, chiffre par chiffre, puis s'arrête
          const last = cue.settles.length ? cue.settles[cue.settles.length - 1] : 0.35;
          for (let t = 0.03; t < (cue.settles[0] || 0.35) - 0.02; t += 0.045) tick(at + t, 0.06, pan, 4200, 0);
          cue.settles.forEach((t, n) => tick(at + t, 0.16, pan, 3000 + n * 250, 0.1));
          RINGS[cue.ring].forEach((name, n) => bell(at + last + 0.02 + n * 0.07, name, cue.ring === 'next' ? 0.08 : 0.13, pan));
          break;
        }
        case 'zoom': // la caméra recule, ou se rapproche
          breath(at, cue.seconds, 0.28, cue.away ? 1700 : 420, cue.away ? 420 : 1700, { pan, peak: 0.5 });
          break;
        case 'row': // une ligne de la liste arrive
          mallet(at, ROWS[cue.n % ROWS.length], 0.11, pan, 0.3);
          break;
        case 'flip':
          paper(at, cue.seconds, cue.forward, pan);
          break;
        case 'beat': // le temps : un coup sourd, un claquement un temps sur deux, une charleston entre les deux
          tone(at, 128, cue.full ? 0.3 : 0.16, 0.075, { to: 47, glide: 0.1, attack: 0.003 });
          tick(at, 0.05, 0, 1700, 0);
          if (cue.full) {
            if (cue.n % 2) {
              for (const late of [0, 0.011, 0.024]) tick(at + late, 0.13, 0.06, 1500, 0.35);
              breath(at + 0.02, 0.13, 0.07, 2100, 1500, { peak: 0.12, send: 0.3 });
            }
            tick(at + 0.25, 0.07, -0.18, 8200, 0.05);
            tick(at + 0.375, 0.028, 0.2, 9000, 0.05);
          }
          break;
        case 'draw': // le couteau arrive : l'acier chante
          breath(at, 0.4, 0.2, 2600, 6800, { pan, peak: 0.35, q: 2.4 });
          steel(at + 0.05, 0.05, pan, 0.5);
          break;
        case 'slash': // il tranche l'image
          breath(at - 0.06, 0.3, 0.95, 900, 7200, { pan: 0.7, to: -0.7, peak: 0.42, q: 0.7 });
          steel(at + 0.05, 0.11, 0, 0.9);
          thump(at + 0.05, 0.62, 0);
          for (let n = 0; n < 9; n++) tick(at + 0.05 + n * 0.012, 0.14, 0.5 - n * 0.12, 3600, 0.2);
          break;
        case 'swing': // la lame s'abat
          breath(at, 0.2, 0.32, 700, 4200, { pan, peak: 0.75 });
          break;
        case 'chop': // elle touche la planche : du bois, un éclat d'acier
          thump(at, 0.62, pan);
          tone(at, 270, 0.2, 0.03, { to: 180, glide: 0.04, pan, send: 0.2 });
          tick(at, 0.42, pan, 1100, 0.25);
          tick(at + 0.004, 0.22, pan, 3400, 0.2);
          steel(at, 0.045, pan, 0.35);
          break;
        case 'drop': // les morceaux tombent
          tone(at, 620, 0.055, cue.seconds * 0.3, { to: 130, glide: cue.seconds, attack: 0.05, pan, send: 0.2 });
          breath(at, cue.seconds, 0.12, 1500, 320, { pan, peak: 0.4 });
          break;
        case 'saved': // de l'argent en moins chaque année : une petite montée
          ['A4', 'C#5', 'E5', 'A5'].forEach((name, n) => mallet(at + n * 0.06, name, 0.16, pan, 0.45));
          bell(at + 0.24, 'E6', 0.09, pan);
          break;
        case 'leave': // tout s'efface devant le carton de fin
          breath(at, cue.seconds, 0.4, 1900, 380, { peak: 0.62 });
          break;
        case 'logo': // l'icône surgit
          thump(at, 0.3, 0);
          LOGO.forEach((name, n) => mallet(at + n * 0.024, name, 0.15, (n - 2) * 0.14, 0.5));
          bell(at + 0.05, 'D6', 0.06, 0.2);
          bell(at + 0.12, 'A6', 0.035, -0.2);
          break;
        case 'pill': // la dernière ligne
          mallet(at, 'A5', 0.11, 0, 0.4);
          tone(at, 420, 0.04, 0.03, { to: 800, glide: 0.06 });
          break;
        default:
          break;
      }
    }
  }

  /** De combien multiplier la bande-son pour que son plus fort instant soit à [PEAK]. */
  function gainOf(buffer) {
    let peak = 0;
    for (let channel = 0; channel < buffer.numberOfChannels; channel++) {
      const data = buffer.getChannelData(channel);
      for (let i = 0; i < data.length; i++) peak = Math.max(peak, Math.abs(data[i]));
    }
    return peak > 0 ? PEAK / peak : 1;
  }

  /** Rend la bande-son : [length] secondes (la durée de la vidéo par défaut ; un peu plus pour tourner en boucle). */
  promo.sound = function (length) {
    const ctx = new OfflineAudioContext(2, Math.round((length || promo.duration) * RATE), RATE);
    score(ctx, promo.cues, promo.duration);
    return ctx.startRendering();
  };

  /** Pour l'enregistrement : la bande-son en PCM 16 bits, les deux voies entrelacées, en base64. */
  promo.wav = async function () {
    const buffer = await promo.sound();
    const left = buffer.getChannelData(0), right = buffer.getChannelData(1), gain = gainOf(buffer);
    const pcm = new Int16Array(left.length * 2);
    for (let i = 0; i < left.length; i++) {
      pcm[2 * i] = Math.max(-32768, Math.min(32767, Math.round(left[i] * gain * 32767)));
      pcm[2 * i + 1] = Math.max(-32768, Math.min(32767, Math.round(right[i] * gain * 32767)));
    }
    const bytes = new Uint8Array(pcm.buffer);
    let text = '';
    for (let i = 0; i < bytes.length; i += 0x8000) text += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
    return { rate: RATE, channels: 2, gain, pcm: btoa(text) };
  };

  // À l'écran : un clic sur la vidéo lance le son, calé sur l'image ; un autre le coupe.
  if (!new URLSearchParams(location.search).has('capture')) {
    const canvas = document.querySelector('canvas');
    let live = null, track = null, player = null, busy = false;
    canvas.title = 'Click for sound';
    canvas.style.cursor = 'pointer';
    canvas.addEventListener('click', async () => {
      if (busy) return;
      if (player) {
        player.stop();
        player = null;
        return;
      }
      busy = true;
      try {
        live = live || new AudioContext();
        await live.resume();
        track = track || (await promo.sound(promo.loop));
        const volume = live.createGain();
        volume.gain.value = gainOf(track);
        player = live.createBufferSource();
        player.buffer = track;
        player.loop = true;
        player.connect(volume).connect(live.destination);
        promo.restart();
        player.start();
      } finally {
        busy = false;
      }
    });
  }
})();
