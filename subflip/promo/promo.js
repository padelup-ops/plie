/* Subflip — la vidéo de présentation (60 images par seconde), en deux formats : large (16:9,
 * 1920 × 1080) et carré (1080 × 1080, plus lisible dans un fil d'actualité sur téléphone).
 *
 * Tout tombe sur un tempo de 120 à la minute (un temps toutes les demi-secondes) :
 *   1. « Your subscriptions » en très grand, lettre à lettre ; les pièces pleuvent et s'entassent.
 *   2. « on one calendar » : le titre file à sa place, le téléphone arrive, les fils se tirent et chaque pièce
 *      saute du tas sur son jour.
 *   3. « See what's due next » : la caméra recule sur la liste.
 *   4. La première pièce de la liste grandit et prend toute l'image : son cadran file jusqu'à aujourd'hui.
 *   5. La nuit tombe en cercle ; le mois se pince et devient l'année : « a whole year at a glance ».
 *   6. Le jour revient sur un seul fil : le vert avance, les paiements passés tombent un à un et le montant
 *      descend jusqu'à ce qu'il reste à payer ce mois-ci.
 *   7. Les pièces glissent le long du fil et n'en font plus qu'une : c'est le signe de l'app, et le carton de fin.
 *
 * Chaque image est une fonction du temps : render(t) dessine l'instant t sans rien retenir de l'image d'avant.
 * Les pièces, les fils, le montant et le cadran sont ceux du site, donc de l'app (../site/assets/coins.js).
 * Ouvrir index.html montre la vidéo en boucle ; tools/promo.js l'enregistre. Le son est fait à part (sound.js), à
 * partir de la liste dressée ici de ce qui se passe à l'image, et quand.
 *
 * Dans l'adresse : ?format=square choisit le carré, ?date=2026-12-14 fixe le jour montré, ?cta=… change la
 * dernière ligne du carton de fin.
 */
(function () {
  'use strict';

  const K = window.SubflipKit;
  const { clamp01, lerp } = K;
  const { outExpo, outBack, inCubic, outCubic, inOutCubic } = K.ease;
  const canvas = document.querySelector('canvas');
  const g = canvas.getContext('2d');
  const query = new URLSearchParams(location.search);
  const FPS = 60, DURATION = 18, BEAT = 0.5;
  const L = K.LIGHT, N = K.DARK;
  const CTA = query.get('cta') || 'Coming soon on iPhone';
  const NOTICE = 'Names and logos belong to their owners. Subflip is not affiliated with any of these services.';

  // ---- Le temps : les instants de la vidéo, en secondes.
  const T = {
    your: -0.3, rain: -0.25, // « Your subscriptions » ; les pièces pleuvent
    dock: 1.75, phone: 2.05, onOne: 2.0, reveal: 2.2, fly: 2.5, // le titre se range, les pièces vont à leur jour
    roll: 3.6, // le montant du mois défile
    out: 4.75, due: 5.0, rows: 5.2, // la caméra recule, la liste arrive
    open: 6.75, sweep: 7.0, // la première pièce prend toute l'image, son cadran file
    night: 9.0, pinch: 10.0, // la nuit tombe, le mois devient l'année
    day: 12.0, thread: 12.1, pay: [13.0, 13.25, 13.5, 13.625, 13.875], // le jour, le fil, les paiements passés tombent
    gather: 15.0, end: 15.5, // tout se rassemble en une pièce : le carton de fin
  };
  const FLIGHT = 0.5, FLY_GAP = 0.115;

  // ---- Les deux formats : où va le texte, d'où la caméra regarde le téléphone.
  const FORMATS = {
    wide: {
      w: 1920, h: 1080, big: 232, coin: 118,
      text: { x: 130, y: 540, center: false, column: 860, head: 132 },
      near: { z: 1.72, x: 1130, y: -196 }, far: { z: 1.235, x: 1205, y: 54 }, night: { z: 1.235, x: 1205, y: 54 },
      dial: { k: 2.5, bottom: 1016, coin: 142, coinY: 226, name: 58, nameY: 452, sum: 210, sumY: 590, line: 46, lineY: 768 },
      say: { size: 104, y: 176 }, sum: { size: 250, y: 404 }, fil: 760, r: 58, edge: 118,
      final: { y: 330, z: 9.2, name: 610, size: 150, tag: 722, tagline: 54, cta: 836 },
    },
    square: {
      w: 1080, h: 1080, big: 156, coin: 92,
      text: { x: 540, y: 128, center: true, column: 960, head: 118 },
      near: { z: 1.28, x: 288.5, y: 284 }, far: { z: 1.06, x: 331.7, y: 262 }, night: { z: 1.06, x: 331.7, y: 262 },
      dial: { k: 2, bottom: 990, coin: 122, coinY: 232, name: 50, nameY: 426, sum: 176, sumY: 548, line: 40, lineY: 698 },
      say: { size: 84, y: 150 }, sum: { size: 200, y: 400 }, fil: 740, r: 37, edge: 70,
      final: { y: 330, z: 8, name: 590, size: 136, tag: 696, tagline: 48, cta: 806 },
    },
  };
  const F = FORMATS[query.get('format')] || FORMATS.wide;
  const W = F.w, H = F.h;
  canvas.width = W;
  canvas.height = H;
  const HEIGHT = 852; // la hauteur de l'écran du téléphone

  const span = (t, start, length) => clamp01((t - start) / length);
  const mixCamera = (a, b, u) => ({ z: lerp(a.z, b.z, u), x: lerp(a.x, b.x, u), y: lerp(a.y, b.y, u) });
  const cameraAt = (t) => mixCamera(F.near, F.far, inOutCubic(span(t, T.out, 0.95)));

  // ---- Les abonnements du mois, et ce que dit le montant.
  const month = K.monthOf(K.thisMonth), left = month.cents - month.paid;
  const year = month.year;
  const spots = K.coinSpots(K.SW, month);
  const next = K.upcoming(K.thisMonth).rows[0];

  // ---- La pluie de pièces : calculée d'avance, une position par image, pour que chaque instant se dessine seul.
  const pile = K.subs.map((sub) => ({ sub, look: sub.look, r: F.coin * sub.scale }));
  const track = []; // track[image][pièce] = [x, y, angle]
  const hits = []; // les chocs, pour le son
  {
    const quiet = new Map();
    let now = 0;
    const world = new K.Pile(pile, W, H, (coin, force) => {
      if (force < 260 || now - (quiet.get(coin) || -1) < 0.16) return;
      quiet.set(coin, now);
      hits.push({ at: now + T.rain, force, x: coin.x, r: coin.r });
    });
    world.g = 3400;
    world.drop(F === FORMATS.wide ? 21 : 5, 1.5);
    for (let i = 0; i < Math.round(FPS * 5); i++) {
      track.push(pile.map((c) => [c.x, c.y, c.a]));
      now = (i + 1) / FPS;
      world.step(1 / FPS);
    }
  }
  const pileAt = (t, i) => {
    const at = Math.max(0, (t - T.rain) * FPS), a = Math.min(track.length - 1, Math.floor(at)), b = Math.min(track.length - 1, a + 1);
    return track[a][i].map((v, n) => lerp(v, track[b][i][n], at - Math.floor(at)));
  };

  // Le vol de chaque pièce, du tas à son jour, dans l'ordre du mois. Amazon Prime se paie en juillet : elle s'en va.
  const flights = spots.map((spot, n) => ({
    spot, i: pile.findIndex((c) => c.sub === spot.sub), start: T.fly + n * FLY_GAP, land: T.fly + n * FLY_GAP + FLIGHT,
  }));
  const flightOf = new Map(flights.map((f) => [f.spot.sub, f]));
  const landed = (t) => (sub) => {
    const f = flightOf.get(sub);
    return !f || t < f.land ? 0 : 1 + 0.35 * Math.exp(-(t - f.land) * 9) * Math.sin((t - f.land) * 24);
  };

  // ---- L'écran de l'app à l'instant t, vu par la caméra.
  function drawPhone(t, P, cam, state, shade) {
    g.save();
    g.translate(cam.x, cam.y);
    g.scale(cam.z, cam.z);
    K.paintPhone(g, HEIGHT, shade || P, () => {
      K.paintStatus(g, P);
      K.paintMonthTab(g, P, { position: K.thisMonth, height: HEIGHT, ...state });
    });
    g.restore();
  }
  const monthState = (t) => ({
    amount: { from: 0, to: month.cents, v: t < T.roll ? 0 : span(t, T.roll, 0.95) },
    caption: { from: '', to: K.monthCaption(K.thisMonth), v: span(t, T.roll + 0.1, 0.5) },
    land: landed(t), reveal: inOutCubic(span(t, T.reveal, 1.9)),
    row: (i) => outExpo(span(t, T.rows + (i + 1) * 0.125, 0.55)),
  });

  // ---- Le texte.
  /** Le montant, dont les chiffres qui défilent s'arrêtent avant le texte d'au-dessus et d'en dessous. */
  function amount(from, to, v, x, cy, o) {
    g.save();
    g.beginPath();
    g.rect(-W, cy - o.size * 0.56, W * 3, o.size * 1.12);
    g.clip();
    K.paintAmount(g, from, to, v, x, cy, o);
    g.restore();
  }
  /** Un mot lettre à lettre : chacune se redresse en surgissant. */
  function letters(t, text, x, baseline, size, start, gap, color) {
    K.setFont(g, size, 700, -0.05 * size);
    g.textAlign = 'left';
    g.textBaseline = 'alphabetic';
    [...text].forEach((letter, n) => {
      const u = span(t, start + n * gap, 0.46);
      if (u <= 0) return;
      // Sa place dans le mot entier, l'approche avec la lettre d'avant comprise (« Yo »).
      const before = g.measureText(text.slice(0, n + 1)).width - g.measureText(letter).width;
      const grow = outBack(u);
      g.save();
      g.globalAlpha *= clamp01(u * 5);
      g.translate(x + before + size * 0.28, baseline + (1 - grow) * size * 0.62);
      g.rotate((1 - grow) * (n % 2 ? 0.3 : -0.3));
      g.scale(lerp(0.55, 1, grow), lerp(0.55, 1, grow));
      g.fillStyle = color;
      g.fillText(letter, -size * 0.28, 0);
      g.restore();
    });
  }
  const widthOf = (text, size) => K.textWidth(g, text, size, 700, -0.05 * size);
  /** La plus grande taille où ces lignes tiennent dans [width], sans dépasser [most]. */
  const fit = (lines, width, most) => Math.min(most, (100 * width) / Math.max(...lines.map((line) => widthOf(line, 100))));

  /** Des lignes dont les mots montent l'un après l'autre derrière un cache, puis repartent (o.out). */
  function lines(t, list, o) {
    const size = o.size, lead = o.lead || 1.02, tight = (o.tight == null ? -0.05 : o.tight) * size;
    const first = o.y - (((list.length - 1) * lead - 0.727) * size) / 2;
    const gone = o.out == null ? 0 : inCubic(span(t, o.out, 0.32));
    if (t < o.at || gone >= 1) return;
    let rank = 0;
    list.forEach((text, row) => {
      K.setFont(g, size, o.weight || 700, tight);
      g.textAlign = 'left';
      g.textBaseline = 'alphabetic';
      const width = g.measureText(text).width - tight, x = o.center ? o.x - width / 2 : o.x, base = first + row * size * lead;
      g.save();
      g.beginPath();
      g.rect(x - size * 0.2, base - size * 0.92, width + size * 0.5, size * 1.2);
      g.clip();
      let at = 0;
      for (const word of text.split(' ')) {
        const before = g.measureText(text.slice(0, at)).width;
        at += word.length + 1;
        const u = span(t, o.at + rank++ * (o.gap || 0.07), 0.62);
        g.globalAlpha = clamp01(u * 5) * (1 - gone);
        g.fillStyle = o.color || L.ink;
        g.fillText(word, x + before, base + (1 - outExpo(u)) * size * 1.12 - gone * size * 1.1);
      }
      g.restore();
    });
  }

  // Le titre : très grand au milieu, puis rangé ; la seconde ligne arrive avec le téléphone.
  const SMALL = F.text.center ? ['Your subscriptions', 'on one calendar'] : ['Your', 'subscriptions', 'on one calendar'];
  const DUE = F.text.center ? ['See what’s due next'] : ['See what’s', 'due next'];
  const YEAR = F.text.center ? ['A whole year at a glance'] : ['A whole', 'year at', 'a glance'];
  let docked = 100, dueSize = 100, yearSize = 100;
  function drawTitle(t) {
    if (t >= T.out + 0.4) return;
    const move = inOutCubic(span(t, T.dock, 0.5)), gone = inCubic(span(t, T.out, 0.32));
    const size = lerp(F.big, docked, move), rows = SMALL.length;
    const top = F.text.y - ((rows - 1) * docked) / 2 + docked * 0.36;
    g.save();
    g.globalAlpha = 1 - gone;
    g.translate(0, -gone * 110);
    // À chaque temps, le titre bat un peu.
    const beat = 1 + (t < T.dock ? Math.exp(-((t + 10) % BEAT) * 9) * 0.018 : 0);
    ['Your', 'subscriptions'].forEach((text, n) => {
      const bigX = W / 2 - widthOf(text, F.big) / 2, bigY = H * 0.4 + F.big * (n ? 0.74 : -0.22);
      let x, y;
      if (F.text.center) {
        // En carré les deux mots finissent sur la même ligne : ils s'écartent d'abord, « Your » descend ensuite.
        const aside = inOutCubic(span(t, T.dock, 0.38)), down = n ? 1 : inOutCubic(span(t, T.dock + 0.2, 0.26));
        const whole = widthOf(SMALL[0], docked);
        x = Math.min(W - 40 - widthOf(text, size), lerp(bigX, W / 2 - whole / 2 + (n ? widthOf('Your ', docked) : 0), aside));
        y = lerp(H * 0.4 + F.big * 0.74, top, move) - size * 0.96 * (1 - down);
      } else {
        x = lerp(bigX, F.text.x, move);
        y = lerp(bigY, top + n * docked, move);
      }
      g.save();
      g.translate(W / 2, H / 2);
      g.scale(beat, beat);
      g.translate(-W / 2, -H / 2);
      letters(t, text, x, y, size, T.your + n * 0.2, 0.026, L.ink);
      g.restore();
    });
    const last = SMALL[rows - 1];
    letters(t, last, F.text.center ? W / 2 - widthOf(last, docked) / 2 : F.text.x, top + (rows - 1) * docked, docked, T.onOne + (F.text.center ? 0.3 : 0), 0.022, L.green);
    g.restore();
  }

  // ---- 1 à 3 : la pluie, le mois, la liste.
  function drawMonth(t) {
    g.fillStyle = L.paper;
    g.fillRect(0, 0, W, H);
    const cam = cameraAt(t), enter = span(t, T.phone, 0.7);
    const rise = (1 - outExpo(enter)) * H * 1.05;
    if (enter > 0) drawPhone(t, L, { ...cam, y: cam.y + rise }, monthState(t));
    drawTitle(t);
    lines(t, DUE, { x: F.text.x, y: F.text.y, center: F.text.center, size: dueSize, at: T.due, out: T.open + 0.1 });

    // Les pièces du tas, puis en vol.
    pile.forEach((coin, i) => {
      const flight = flightOf.get(coin.sub);
      if (flight && t >= flight.land) return;
      let [x, y, a] = pileAt(t, i), r = coin.r, flip = 0;
      if (flight && t > flight.start) {
        const u = span(t, flight.start, FLIGHT), e = inOutCubic(u);
        const to = { x: cam.x + flight.spot.x * cam.z, y: cam.y + rise + (K.Y.calendar + flight.spot.y) * cam.z };
        x = lerp(x, to.x, e);
        y = lerp(y, to.y, e) - Math.sin(Math.PI * u) * H * 0.2;
        r = lerp(r, flight.spot.r * cam.z, e);
        a = lerp(a, Math.round(a / (Math.PI * 2)) * Math.PI * 2, e);
        flip = e * Math.PI * 2;
      } else if (!flight) {
        const u = inCubic(span(t, T.fly + 0.2, 0.6));
        y += u * (H * 0.5);
      }
      K.paintCoin(g, coin.look, x, y, r, { turn: a, flip });
    });
  }

  // ---- 4 : la fiche. Un rond de la couleur de la marque part de la pièce et remplit l'image.
  const dayBefore = new Date(next.date.getFullYear(), next.date.getMonth() - 1, next.date.getDate());
  const days = K.daysBetween(next.date, dayBefore), gone = K.daysBetween(K.today, dayBefore) / days;
  const brand = K.detailColor(next.sub.look), on = K.onColor(brand);
  const rowSpot = (() => {
    const y = K.Y.calendar + K.T.monthHeight(month.rows) + 18 + 61;
    return { x: F.far.x + (K.MARGIN + 22.5) * F.far.z, y: F.far.y + y * F.far.z, r: 22.5 * F.far.z };
  })();
  const sweepAt = (t) => gone * inOutCubic(span(t, T.sweep, 1.25));
  function drawDetail(t) {
    const D = F.dial, open = inOutCubic(span(t, T.open, 0.55)), fly = inOutCubic(span(t, T.open, 0.62));
    const reach = Math.hypot(W, H);
    g.save();
    if (open < 1) {
      g.beginPath();
      g.arc(rowSpot.x, rowSpot.y, lerp(rowSpot.r, reach, open), 0, Math.PI * 2);
      g.clip();
    }
    g.fillStyle = L.paper;
    g.fillRect(0, 0, W, H);
    // La tranche de la pièce géante remonte à sa place, et ses traits tournent en arrivant.
    const settle = outExpo(span(t, T.open + 0.25, 0.9));
    const at = sweepAt(t);
    const ends = K.paintDial(g, W, D.bottom + (1 - settle) * 420, brand, on, at, days, D.k, (1 - settle) * 9);
    const seen = clamp01(span(t, T.sweep + 0.35, 0.4));
    K.drawText(g, K.dayMonth(dayBefore), 15 * D.k, 500, L.caption, Math.max(30, ends.start.x - 60), ends.start.y + 34 * D.k, 0, 0, seen);
    K.drawText(g, K.dayMonth(next.date), 15 * D.k, 500, L.caption, Math.min(W - 30, ends.end.x + 60), ends.end.y + 34 * D.k, 1, 0, seen);

    const name = span(t, T.open + 0.35, 0.5), sum = span(t, T.open + 0.45, 0.5);
    K.drawText(g, next.sub.name, D.name, 600, on, W / 2, D.nameY + (1 - outExpo(name)) * 50, 0.5, -0.03 * D.name, clamp01(name * 3));
    g.save();
    g.globalAlpha *= clamp01(sum * 3);
    amount(0, next.sub.cents, span(t, T.open + 0.45, 0.95), W / 2, D.sumY + (1 - outExpo(sum)) * 60, {
      size: D.sum, color: on, soft: K.mix(brand, on, 0.72), ax: 0.5,
    });
    g.restore();
    // Le compte à rebours suit le bouton du cadran.
    const remaining = Math.round((1 - at) * days);
    const text = 'a month, renews in ' + remaining + (remaining === 1 ? ' day' : ' days');
    K.drawText(g, text, D.line, 600, on, W / 2, D.lineY, 0.5, -0.02 * D.line, span(t, T.sweep, 0.3));
    g.restore();

    // La pièce elle-même, de la liste jusqu'au milieu, en tournant sur sa tranche.
    const beat = 1 + 0.05 * Math.exp(-((t - T.open) % BEAT) * 9) * (fly >= 1 ? 1 : 0);
    K.paintCoin(g, next.sub.look, lerp(rowSpot.x, W / 2, fly), lerp(rowSpot.y, D.coinY, fly) - Math.sin(Math.PI * fly) * 60, lerp(rowSpot.r, D.coin, fly) * beat, { flip: fly * Math.PI * 4 });
  }

  // ---- 5 : la nuit, le mois qui se pince et l'année.
  function drawYear(t) {
    g.fillStyle = N.paper;
    g.fillRect(0, 0, W, H);
    const zoom = span(t, T.pinch, 0.8), all = K.yearCents(year);
    const cam = F.night, breathe = 1 + 0.02 * inOutCubic(span(t, T.night, 3.2));
    const cx = cam.x + (K.SW * cam.z) / 2, cy = cam.y + (HEIGHT * cam.z) / 2;
    g.save();
    g.translate(cx, cy);
    g.scale(breathe, breathe);
    g.translate(-cx, -cy);
    drawPhone(t, N, cam, {
      zoom: K.ease.inOut(zoom), year,
      amount: { from: month.cents, to: all, v: span(t, T.pinch + 0.15, 1.05) },
      caption: { from: K.monthCaption(K.thisMonth), to: K.yearCaption(year), v: span(t, T.pinch + 0.1, 0.5) },
    });
    // Les deux doigts qui pincent.
    const press = span(t, T.pinch - 0.35, 0.25) * (1 - span(t, T.pinch + 0.55, 0.25));
    if (press > 0) {
      const apart = lerp(118, 30, inOutCubic(span(t, T.pinch - 0.05, 0.6))) * cam.z;
      const mx = cam.x + K.SW * 0.55 * cam.z, my = cam.y + (K.Y.calendar + 170) * cam.z;
      for (const way of [-1, 1]) {
        const x = mx + way * apart * 0.62, y = my - way * apart;
        K.disc(g, x, y, 30 * cam.z * lerp(1.4, 1, press), '#ffffff', 0.2 * press);
        g.save();
        g.globalAlpha = 0.6 * press;
        g.lineWidth = 2.4;
        g.strokeStyle = '#ffffff';
        g.beginPath();
        g.arc(x, y, 30 * cam.z * lerp(1.4, 1, press), 0, Math.PI * 2);
        g.stroke();
        g.restore();
      }
    }
    g.restore();
    lines(t, YEAR, { x: F.text.x, y: F.text.y, center: F.text.center, size: yearSize, at: T.night + 0.35, color: N.ink, out: T.day - 0.05 });
  }

  // ---- 6 et 7 : un seul fil. Le vert avance, les paiements passés tombent, le reste se rassemble en une pièce.
  const string = month.all.map((o) => ({ ...o, past: o.date < K.today }));
  const pastCount = string.filter((o) => o.past).length;
  // Une place de plus que de pièces : aujourd'hui, entre les paiements passés et ceux qui arrivent.
  const slot = (i) => lerp(F.edge, W - F.edge, i / string.length);
  const beads = string.map((o, i) => ({ ...o, x: slot(i < pastCount ? i : i + 1), rank: i, pay: i < pastCount ? T.pay[i] : null }));
  const nowX = slot(pastCount);
  const steps = [{ at: -100, from: month.cents, to: month.cents }]; // le montant, à chaque paiement passé
  for (const bead of beads) if (bead.pay != null) steps.push({ at: bead.pay, from: steps[steps.length - 1].to, to: steps[steps.length - 1].to - bead.sub.cents });
  /** Où arrive le vert : il passe chaque pièce au moment où elle tombe, puis s'arrête à aujourd'hui. */
  function greenAt(t) {
    const stops = [[T.thread + 0.5, 0], ...beads.filter((b) => b.pay != null).map((b) => [b.pay, b.x]), [T.pay[T.pay.length - 1] + 0.35, nowX]];
    if (t <= stops[0][0]) return 0;
    for (let i = 1; i < stops.length; i++) if (t < stops[i][0]) return lerp(stops[i - 1][1], stops[i][1], (t - stops[i - 1][0]) / (stops[i][0] - stops[i - 1][0]));
    return nowX;
  }
  /** Le fil vibre là où une pièce vient de le quitter. */
  function sag(t, x) {
    let y = 0;
    for (const bead of beads) {
      if (bead.pay == null || t < bead.pay) continue;
      const u = t - bead.pay;
      y += Math.sin(u * 42) * Math.exp(-u * 5.5) * 30 * Math.exp(-Math.pow((x - bead.x) / (F.r * 3.4), 2));
    }
    return y;
  }
  function drawThread(t) {
    g.fillStyle = L.paper;
    g.fillRect(0, 0, W, H);
    const E = F.final, gather = inOutCubic(span(t, T.gather, 0.55));
    const line = F.fil, thick = lerp(5, 1.7 * E.z, gather);
    const y0 = lerp(line, E.y, gather);
    // Le fil : il entre par la gauche ; à la fin il se raccourcit jusqu'à celui du signe de l'app.
    const drawn = inOutCubic(span(t, T.thread, 0.7));
    const from = lerp(0, W / 2 - 13 * E.z, gather), to = lerp(W * drawn, W / 2 + 13 * E.z, gather);
    const green = gather > 0 ? lerp(nowX, to, gather) : greenAt(t);
    const stroke = (a, b, color) => {
      if (b <= a) return;
      g.beginPath();
      for (let x = a; ; x = Math.min(b, x + 8)) {
        x === a ? g.moveTo(x, y0 + sag(t, x)) : g.lineTo(x, y0 + sag(t, x));
        if (x >= b) break;
      }
      g.lineWidth = thick;
      g.strokeStyle = color;
      g.stroke();
    };
    stroke(Math.max(from, green), to, L.thread);
    stroke(from, Math.min(green, to), L.green);

    // Aujourd'hui, et les deux petits nœuds du signe.
    const today = outBack(span(t, T.pay[T.pay.length - 1] + 0.3, 0.35)) * (1 - gather);
    const pulse = 1 + 0.25 * Math.exp(-((t + 10) % BEAT) * 8);
    K.disc(g, lerp(nowX, W / 2, gather), y0, 15 * today * pulse, L.green);
    if (gather > 0) for (const way of [-1, 1]) K.disc(g, W / 2 + way * 11.44 * E.z, y0, 2.3 * E.z * outBack(span(t, T.end - 0.05, 0.35)), L.green);
    if (today > 0) K.drawText(g, 'Today', F.r * 0.62, 700, L.green, nowX, line + F.r * 1.75, 0.5, -0.5, today * (1 - gather * 3));

    for (const bead of beads) {
      const pop = outBack(span(t, T.thread + 0.15 + bead.rank * 0.05, 0.42));
      if (pop <= 0) continue;
      let x = bead.x, y = y0, r = F.r * pop, a = 0;
      if (bead.pay != null && t > bead.pay) {
        // Payée : elle saute, tourne et tombe.
        const u = t - bead.pay;
        x += (bead.rank % 2 ? 90 : -60) * u;
        y += -520 * u + 2300 * u * u;
        a = u * (bead.rank % 2 ? 5 : -5);
      } else {
        // Celles qui restent sautillent sur le temps, puis glissent le long du fil.
        const hopT = t - 14 - (bead.rank - pastCount) * 0.0625;
        if (hopT > 0 && bead.pay == null) y -= Math.abs(Math.sin((hopT * Math.PI) / BEAT)) * F.r * 0.62 * (1 - gather) * clamp01((T.gather - t) * 6 + 0.2);
        x = lerp(x, W / 2, gather);
        a = gather * (W / 2 - bead.x) / F.r;
        r *= lerp(1, 0.9, gather);
      }
      if (y > H + r * 2 || (gather >= 1)) continue;
      K.paintCoin(g, bead.sub.look, x, y, r, { turn: a });
      const label = pop * (bead.pay != null ? 1 - span(t, bead.pay, 0.2) : 1 - gather * 3);
      K.drawText(g, String(bead.date.getDate()), F.r * 0.62, 700, bead.pay != null ? L.grey : L.ink, bead.x, line + F.r * 1.75, 0.5, 0, label);
    }
    // La pièce noire du signe avale les autres.
    const black = span(t, T.gather + 0.3, 0.5);
    if (black > 0) K.disc(g, W / 2, y0, 6.4 * E.z * outBack(black), L.ink);

    // Le texte et le montant.
    const s = F.say;
    lines(t, F.text.center ? ['and what’s left', 'to pay this month'] : ['and what’s left to pay this month'], {
      x: W / 2, y: s.y, center: true, size: s.size, at: T.day + 0.15, gap: 0.055, out: T.gather - 0.1,
    });
    const show = span(t, T.day + 0.35, 0.5), away = inCubic(span(t, T.gather - 0.05, 0.3));
    if (show > 0 && away < 1) {
      let step = steps[0];
      for (const one of steps) if (t >= one.at) step = one;
      const since = t - step.at, punch = 1 + (step === steps[0] ? 0 : 0.06 * Math.exp(-since * 8));
      g.save();
      g.globalAlpha = clamp01(show * 3) * (1 - away);
      g.translate(W / 2, F.sum.y + (1 - outExpo(show)) * 90 - away * 120);
      g.scale(punch, punch);
      amount(step.from, step.to, clamp01(since / (step === steps[steps.length - 1] ? 0.7 : 0.24)), 0, 0, { size: F.sum.size, color: L.ink, soft: L.grey, ax: 0.5 });
      g.restore();
    }
    drawEnd(t);
  }

  /** Le carton de fin : le nom, la phrase d'accroche, et où trouver l'app. */
  function drawEnd(t) {
    if (t < T.end) return;
    const E = F.final;
    lines(t, ['Subflip'], { x: W / 2, y: E.name, size: E.size, center: true, at: T.end + 0.15 });
    lines(t, ['Your subscriptions on one calendar'], { x: W / 2, y: E.tag, size: E.tagline, weight: 600, tight: -0.03, center: true, at: T.end + 0.45, gap: 0.05 });
    const u = span(t, T.end + 1, 0.5);
    if (u > 0) {
      const width = K.textWidth(g, CTA, 32, 600, -0.4) + 72, y = E.cta + (1 - outExpo(u)) * 24;
      g.globalAlpha = clamp01(u * 3);
      K.rrect(g, W / 2 - width / 2, y - 36, width, 72, 36);
      g.fillStyle = L.ink;
      g.fill();
      K.drawText(g, CTA, 32, 600, '#ffffff', W / 2, y, 0.5, -0.4);
      g.globalAlpha = 1;
    }
    K.drawText(g, NOTICE, 19, 400, '#9a9a9d', W / 2, H - 52, 0.5, 0, span(t, T.end + 1.3, 0.6));
  }

  /** L'image d'après arrive dans un cercle qui part de (x, y). */
  function circle(t, start, x, y, draw) {
    const u = inOutCubic(span(t, start, 0.62));
    if (u <= 0) return;
    g.save();
    if (u < 1) {
      g.beginPath();
      g.arc(x, y, u * Math.hypot(Math.max(x, W - x), Math.max(y, H - y)), 0, Math.PI * 2);
      g.clip();
    }
    draw(t);
    g.restore();
  }

  /** Dessine l'instant t (en secondes). */
  function render(t) {
    g.setTransform(1, 0, 0, 1, 0, 0);
    g.globalAlpha = 1;
    if (t < T.open + 0.6) drawMonth(t);
    if (t >= T.open && t < T.night + 0.65) drawDetail(t);
    if (t >= T.night && t < T.day + 0.65) circle(t, T.night, W / 2, F.dial.coinY, drawYear);
    if (t >= T.day) circle(t, T.day, F.night.x + (K.SW * F.night.z) / 2, F.night.y + (K.Y.calendar + K.T.yearY(11)) * F.night.z, drawThread);
  }

  // ---- Le son : ce qui se passe à l'image, et quand. Rien ici ne fait de bruit : sound.js en tire la bande-son.
  const side = (x) => ((2 * x) / W - 1) * 0.35;
  const textSide = F.text.center ? 0 : side(F.text.x + F.text.column / 2);
  const phoneSide = side(F.far.x + (K.SW * F.far.z) / 2);
  const settles = (from, to, seconds) => K.settlesOf(from, to).map((v) => v * seconds);
  const beats = [];
  for (let at = 0; at < T.end; at += BEAT) {
    // Le rythme se tait sous la nuit qui tombe, puis juste avant le carton de fin.
    if ((at >= T.night && at < T.pinch) || at >= T.gather) continue;
    beats.push({ at, sound: 'beat', n: Math.round(at / BEAT), full: at >= T.onOne });
  }
  const loud = hits.filter((hit) => hit.at >= 0 && hit.at < T.dock + 0.3).sort((a, b) => b.force - a.force).slice(0, 22);
  const CUES = [
    // L'accord qui porte chaque moment de la vidéo.
    ...[0, T.onOne, 4.75, T.open, T.night, T.day, T.end].map((at, n) => ({ at, sound: 'chord', n })),
    ...beats,
    { at: 0, sound: 'line', seconds: 0.55, pan: 0 },
    ...loud.map((hit, n) => ({ at: hit.at, sound: 'clink', n, level: Math.min(1, hit.force / 1700), size: hit.r / F.coin, pan: side(hit.x) })),
    { at: T.dock, sound: 'line', seconds: 0.6, pan: textSide },
    { at: T.phone, sound: 'rise', seconds: 0.75, pan: phoneSide },
    ...flights.map((f, n) => ({ at: f.start, sound: 'fly', n, seconds: FLIGHT, pan: side(pileAt(T.fly, f.i)[0]), to: phoneSide })),
    ...flights.map((f, n) => ({ at: f.land, sound: 'land', n, pan: phoneSide })),
    { at: T.roll, sound: 'roll', settles: settles(0, month.cents, 0.95), ring: 'first', pan: phoneSide },
    { at: T.out, sound: 'zoom', seconds: 0.95, away: true, pan: phoneSide },
    { at: T.due, sound: 'line', seconds: 0.6, pan: textSide },
    ...[0, 1, 2].map((n) => ({ at: T.rows + 0.25 + n * 0.125, sound: 'row', n, pan: phoneSide })),
    { at: T.open, sound: 'open', seconds: 0.62 },
    { at: T.sweep, sound: 'dial', seconds: 1.25, ticks: Math.round(gone * days) },
    { at: T.open + 0.45, sound: 'roll', settles: settles(0, next.sub.cents, 0.95), ring: 'next', pan: 0 },
    { at: T.night, sound: 'night', seconds: 0.62 },
    { at: T.night + 0.35, sound: 'line', seconds: 0.6, pan: textSide },
    { at: T.pinch, sound: 'pinch', seconds: 0.8, pan: phoneSide },
    { at: T.pinch + 0.15, sound: 'roll', settles: settles(month.cents, K.yearCents(year), 1.05), ring: 'home', pan: phoneSide },
    { at: T.day, sound: 'dawn', seconds: 0.62 },
    { at: T.day + 0.15, sound: 'line', seconds: 0.6, pan: 0 },
    ...beads.filter((b) => b.rank % 2 === 0).map((b, n) => ({ at: T.thread + 0.2 + b.rank * 0.05, sound: 'row', n: 4 - (n % 5), pan: side(b.x) })),
    ...beads.filter((b) => b.pay != null).map((b, n) => ({ at: b.pay, sound: 'pluck', n, pan: side(b.x) })),
    { at: T.pay[T.pay.length - 1], sound: 'roll', settles: [0.7], ring: 'first', pan: 0 },
    ...beads.filter((b) => b.pay == null).map((b, n) => ({ at: 14.5 + n * 0.0625, sound: 'pop', n, pan: side(b.x) })),
    { at: T.gather, sound: 'gather', seconds: 0.55 },
    { at: T.end, sound: 'logo' },
    { at: T.end + 0.15, sound: 'line', seconds: 0.5, pan: 0 },
    { at: T.end + 0.45, sound: 'line', seconds: 0.7, pan: 0 },
    { at: T.end + 1, sound: 'pill' },
  ].sort((a, b) => a.at - b.at);

  // ---- Le départ : la police d'abord.
  const ready = K.fonts().then(() => {
    docked = fit(SMALL, F.text.column, F.text.head);
    dueSize = fit(DUE, F.text.column, F.text.center ? 100 : 158);
    yearSize = fit(YEAR, F.text.column, F.text.center ? 90 : 158);
  });

  const LOOP = DURATION + 0.6; // à l'écran, la vidéo reprend après un court silence
  let origin = 0; // le début de la boucle à l'écran
  window.promo = {
    width: W, height: H, fps: FPS, duration: DURATION, ready, render, cues: CUES,
    /** La durée d'un tour de boucle à l'écran, et de quoi la reprendre au début (pour y caler le son). */
    loop: LOOP,
    restart() {
      origin = performance.now();
    },
    /** Pour l'enregistrement : dessine l'instant t et rend l'image. */
    frame(t) {
      render(t);
      return canvas.toDataURL('image/png');
    },
  };

  // À l'écran, la vidéo tourne en boucle (sauf pendant l'enregistrement).
  if (!query.has('capture')) {
    ready.then(() => {
      origin = performance.now();
      const loop = (now) => {
        render(((now - origin) / 1000) % LOOP);
        requestAnimationFrame(loop);
      };
      requestAnimationFrame(loop);
    });
  }
})();
