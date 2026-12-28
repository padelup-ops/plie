/* Subflip — la vidéo de présentation (60 images par seconde), en deux formats : large (16:9,
 * 1920 × 1080) et carré (1080 × 1080, plus lisible dans un fil d'actualité sur téléphone).
 *
 * Tout tombe sur un tempo de 120 à la minute (un temps toutes les demi-secondes) :
 *   1. « Your subscriptions » en très grand, lettre à lettre ; les abonnements surgissent autour, avec un visage.
 *   2. « on one calendar » : le titre file à sa place, le calendrier arrive, chacun se pose sur son jour.
 *   3. « See what's due next » : la caméra recule, la liste arrive, la page tourne.
 *   4. Le couteau tranche l'image elle-même : ses deux moitiés tombent et découvrent la planche. « Cut what you
 *      don't use » : deux abonnements y passent, le montant descend.
 *   5. « See what's left to pay this month » : le montant vient au centre, ceux qui restent sautent de joie.
 *   6. Le carton de fin.
 *
 * Chaque image est une fonction du temps : render(t) dessine l'instant t sans rien retenir de l'image d'avant.
 * Le calendrier, le montant qui défile et la page qui tourne sont ceux du site, donc de l'app
 * (../site/assets/calendar.js), les autocollants et le couteau aussi (stickers.js). Ouvrir index.html montre la vidéo en boucle ; tools/promo.js l'enregistre.
 * Le son est fait à part (sound.js), à partir de la liste dressée ici de ce qui se passe à l'image, et quand.
 *
 * Dans l'adresse : ?format=square choisit le carré, ?date=2026-12-17 fixe le jour montré, ?cta=… change la
 * dernière ligne du carton de fin.
 */
(function () {
  'use strict';

  const K = window.SubflipKit, S = window.SubflipStickers;
  const canvas = document.querySelector('canvas');
  const g = canvas.getContext('2d');
  const query = new URLSearchParams(location.search);
  const FPS = 60, DURATION = 17.5, BEAT = 0.5;
  const BACK = '#e6e1d6', TRAY = '#d9d2c4';
  const INK = '#111111', PILL = '#f1f1f4', PILL_TEXT = '#5b5b60', FAINT = '#9a9a9d';
  const CTA = query.get('cta') || 'Coming soon on iPhone and Android';
  const NOTICE = 'Service names and logos are trademarks of their respective owners.';

  // ---- Le temps : les instants de la vidéo, en secondes.
  const T = {
    your: -0.3, tiles: 0.5, // « Your subscriptions » ; les autocollants surgissent
    dock: 1.85, onOne: 2.0, pad: 1.95, fly: 2.5, // le titre se range, le bloc arrive, ils s'y posent
    roll: 3.75, // le montant défile de zéro à ce qui reste à payer
    headOut: 4.7, zoomOut: 4.75, due: 5.0, list: 5.2, // la caméra recule, la liste arrive
    flip: 6.25, // la page tourne : le mois suivant
    knife: 7.45, slash: 8.0, // le couteau arrive, puis tranche l'image
    cutText: 8.35, chops: [9.5, 10.5], saved: 11.0,
    left: 12.0, hop: 12.75, // le montant vient au centre
    out: 14.0, end: 14.5, // le blanc revient ; le carton de fin
  };
  const FLIGHT = 0.5, FLY_GAP = 0.125, SLASH = 0.16;

  // ---- Les deux formats : où va le texte, d'où la caméra regarde l'écran de l'app, où flottent les tuiles.
  const FORMATS = {
    wide: {
      w: 1920, h: 1080,
      mark: { x: 150, y: 70, size: 52 },
      text: { x: 150, y: 540, center: false, column: 880, head: 132, second: 96 },
      title: ['Your', 'subscriptions'], big: 226,
      near: { z: 1.85, x: 1116, y: 54 }, far: { z: 1.42, x: 1201, y: 22 },
      // x, y, échelle, inclinaison des autocollants autour du titre
      scatter: [
        [330, 250, 1.75, -9], [960, 186, 1.5, 5], [1600, 262, 1.75, 8],
        [1650, 940, 1.65, -7], [968, 966, 1.5, -4], [280, 936, 1.65, 8],
      ],
      // Où ils s'écartent quand le titre se range et que le calendrier arrive.
      aside: [[600, 236], [900, 200], [1800, 220], [1800, 900], [900, 960], [420, 950]],
      // La planche : le bac, les deux rangs d'autocollants, le texte et le montant.
      tray: [900, 70, 950, 940], grid: { x: [1072, 1375, 1678], y: [330, 780], scale: 2.25 },
      say: { x: 120, y: 330, size: 150, center: false }, sum: { x: 440, y: 700, z: 3.3 }, saved: { x: 440, y: 838, size: 38 },
      final: { say: 118, sayY: 208, x: 960, y: 520, z: 6.6, rowY: 905, rowScale: 1.75, gap: 330 },
      tagline: 54,
    },
    square: {
      w: 1080, h: 1080,
      mark: { x: 64, y: 52, size: 46 },
      text: { x: 540, y: 207, center: true, column: 930, head: 92, second: 66 },
      title: ['Your', 'subscriptions'], big: 152,
      // Le haut du montant reste à la même hauteur, de près comme de loin : il ne monte jamais dans le texte.
      near: { z: 1.5, x: 245.25, y: 313.5 }, far: { z: 1.033, x: 337, y: 335.4 },
      scatter: [
        [190, 236, 1.35, -9], [540, 168, 1.15, 5], [890, 240, 1.35, 8],
        [886, 900, 1.35, -7], [540, 960, 1.2, -4], [190, 896, 1.35, 8],
      ],
      aside: [[110, 500], [970, 690], [970, 480], [970, 910], [110, 720], [110, 930]],
      tray: [50, 340, 980, 690], grid: { x: [220, 540, 860], y: [525, 868], scale: 1.72 },
      say: { x: 540, y: 112, size: 88, center: true }, sum: { x: 300, y: 252, z: 2.2 }, saved: { x: 750, y: 252, size: 32 },
      final: { say: 78, sayY: 190, x: 540, y: 500, z: 4.5, rowY: 880, rowScale: 1.4, gap: 236 },
      tagline: 48,
    },
  };
  const F = FORMATS[query.get('format')] || FORMATS.wide;
  const W = F.w, H = F.h;
  canvas.width = W;
  canvas.height = H;

  const clamp01 = (x) => Math.min(1, Math.max(0, x));
  const span = (t, start, length) => clamp01((t - start) / length);
  const lerp = (a, b, u) => a + (b - a) * u;
  const outExpo = (u) => (u >= 1 ? 1 : 1 - Math.pow(2, -10 * u));
  const inCubic = (u) => u * u * u;
  const inOutCubic = (u) => (u < 0.5 ? 4 * u * u * u : 1 - Math.pow(-2 * u + 2, 3) / 2);
  const outBack = (u) => 1 + 2.70158 * Math.pow(u - 1, 3) + 1.70158 * Math.pow(u - 1, 2);
  const grey = (from, to, u) => {
    const v = Math.round(lerp(from, to, u));
    return 'rgb(' + v + ',' + v + ',' + v + ')';
  };

  // ---- La caméra sur l'écran de l'app : de près (le montant et le calendrier), de loin (avec la liste).
  const NEAR = { ...F.near }, FAR = { ...F.far };
  // La page tourne quand la caméra est arrêtée, loin puis près. L'image de la feuille doit alors se poser
  // exactement sur le dessin : l'origine de la page tombe sur un pixel entier aux deux arrêts.
  const PX = (Math.round(FAR.x + (K.PAGE_X - K.M) * FAR.z) - FAR.x) / FAR.z + K.M;
  const PY = (Math.round(FAR.y + (K.PAGE_Y - K.M) * FAR.z) - FAR.y) / FAR.z + K.M;
  NEAR.x = Math.round(NEAR.x + (PX - K.M) * NEAR.z) - (PX - K.M) * NEAR.z;
  NEAR.y = Math.round(NEAR.y + (PY - K.M) * NEAR.z) - (PY - K.M) * NEAR.z;
  function cameraAt(t) {
    const u = inOutCubic(span(t, T.zoomOut, 0.95));
    return { z: lerp(NEAR.z, FAR.z, u), x: lerp(NEAR.x, FAR.x, u), y: lerp(NEAR.y, FAR.y, u) };
  }

  const views = [K.view(0), K.view(1)];
  const zero = K.money(0);
  const sheets = new Map();
  const sheet = (name, scale, paint) => {
    const key = name + '@' + scale;
    if (!sheets.has(key)) sheets.set(key, K.makeSheet(paint, scale));
    return sheets.get(key);
  };

  // Ce que dit le haut de l'écran, et depuis quand : le montant défile et la légende change à ces instants.
  const HEADS = [
    { at: -100, from: views[0], to: views[0], a: zero, b: zero },
    { at: T.roll, from: views[0], to: views[0], a: zero, b: views[0].amount },
    { at: T.flip, from: views[0], to: views[1], a: views[0].amount, b: views[1].amount },
  ];
  // La page de ce mois-ci se lève et découvre le mois suivant.
  const FLIPS = [{ at: T.flip, forward: true, scale: FAR.z }];

  // Les abonnements en autocollants, du site vers la planche.
  const demo = window.SUBFLIP_DEMO.subs;
  const MONTH = K.today.toLocaleString('en-US', { month: 'short' }).toUpperCase();
  const NEXT = new Date(K.today.getFullYear(), K.today.getMonth() + 1, 1).toLocaleString('en-US', { month: 'short' }).toUpperCase();
  const stickers = {};

  // Les tuiles : éparpillées d'abord, puis posées chacune sur son jour.
  const SCATTER = F.scatter;
  const tiles = K.cells(views[0]).map((cell, i) => ({
    cell,
    service: K.services[cell.due[0].sub.service],
    from: SCATTER[i % SCATTER.length],
    aside: F.aside[i % F.aside.length],
    id: cell.due[0].sub.service,
    pop: T.tiles + i * 0.125,
    fly: T.fly + i * FLY_GAP,
    land: T.fly + i * FLY_GAP + FLIGHT,
    x: NEAR.x + NEAR.z * (PX + cell.cx - 1.5),
    y: NEAR.y + NEAR.z * (PY + cell.cy - 3.0),
  }));
  const LANDED = tiles[tiles.length - 1].land + 0.4; // toutes les tuiles sont posées, leurs pastilles aussi

  const screen = document.createElement('canvas');
  screen.width = W;
  screen.height = H;
  const sc = screen.getContext('2d');

  function paintTileAt(c, service, x, y, size, tilt) {
    c.save();
    c.translate(x, y);
    c.scale(size / K.D.tileSize, size / K.D.tileSize);
    K.paintTile(c, service, 0, 0, K.D.tileSize, tilt, true);
    c.restore();
  }

  /** L'écran de l'app à l'instant t, vu par la caméra. */
  function drawScreen(t) {
    const c = sc, cam = cameraAt(t);
    c.setTransform(1, 0, 0, 1, 0, 0);
    c.globalAlpha = 1;
    c.clearRect(0, 0, W, H);
    c.setTransform(cam.z, 0, 0, cam.z, cam.x, cam.y);

    // Le montant et sa légende.
    let head = HEADS[0];
    for (const h of HEADS) if (t >= h.at) head = h;
    K.paintRolling(c, head.a, head.b, t - head.at, K.SW / 2, K.TOP + 45.6, K.SW - 48);
    K.paintCaption(c, head.from.caption, head.to.caption, t - head.at, K.SW / 2, K.TOP + 86.6);

    // La liste : ses lignes montent une à une ; à la page tournée l'ancienne s'efface sous la nouvelle.
    const listAlpha = 1;
    if (t >= T.list) {
      const rows = (v, alpha, entering) => {
        K.paintListTitle(c, v, alpha * (entering ? span(t, T.list, 0.3) : 1));
        v.list.slice(0, K.ROWS).forEach((o, i) => {
          const u = entering ? span(t, T.list + 0.12 + i * 0.125, 0.5) : 1;
          c.save();
          c.translate(0, (1 - outExpo(u)) * 18);
          K.paintListRow(c, o, i, alpha * clamp01(u * 3));
          c.restore();
        });
      };
      const u = (t - head.at) / 0.36;
      if (head.at < T.flip) {
        rows(views[0], listAlpha, true);
      } else if (u >= 1) {
        rows(head.to, listAlpha, false);
      } else {
        rows(head.from, listAlpha * (1 - clamp01(u / 0.55)), false);
        rows(head.to, listAlpha * clamp01((u - 0.45) / 0.55), false);
      }
    }

    // Le bloc : la page, les anneaux, et la feuille qui tourne.
    c.save();
    c.translate(PX, PY);
    K.paintPadBase(c);
    const flip = FLIPS.find((f) => t >= f.at && t < f.at + K.FLIP);
    if (flip) {
      const progress = (t - flip.at) / K.FLIP;
      const time = (flip.forward ? progress : 1 - progress) * K.FLIP;
      K.paintCalendarPage(c, views[1]);
      const ringsInFront = time < K.RINGS_FROM || time >= K.RINGS_UNTIL;
      if (!ringsInFront) K.paintRings(c);
      const page = sheet('page', flip.scale, (p) => K.paintCalendarPage(p, views[0]));
      K.paintFlip(c, page, sheet('paper', flip.scale, K.paintPaper), time);
      if (ringsInFront) K.paintRings(c);
    } else if (t >= LANDED) {
      K.paintCalendarPage(c, views[t >= T.flip ? 1 : 0]);
      K.paintRings(c);
    } else {
      // Les jours seuls ; puis chaque tuile déjà posée, et la pastille de son jour qui surgit.
      K.paintCalendarPage(c, views[0], true);
      for (const tile of tiles) {
        if (t < tile.land) continue;
        const cell = tile.cell;
        K.paintTile(c, tile.service, cell.cx - 1.5, cell.cy - 3.0, K.D.tileSize, cell.tilt, true);
        const grow = outBack(span(t, tile.land, 0.32));
        c.save();
        c.translate(cell.cx + 12, cell.cy + 10.4);
        c.scale(grow, grow);
        c.translate(-(cell.cx + 12), -(cell.cy + 10.4));
        K.badge(c, cell.cx, cell.cy, cell.date.getDate(), cell.date < K.today, cell.date.getTime() === K.today.getTime());
        c.restore();
      }
      K.paintRings(c);
    }
    c.restore();
  }

  // ---- Le texte : des lignes dont les mots montent l'un après l'autre derrière un cache, puis repartent.
  function fit(lines, weight, tracking, width, most) {
    K.setFont(g, 100, weight, tracking * 100);
    const widest = Math.max(...lines.map((line) => g.measureText(line.text).width));
    return Math.min(most, (100 * width) / widest);
  }

  /**
   * Les lignes, centrées en hauteur sur o.y (ou la première posée sur o.top). o.count : le nombre de lignes
   * présentes, qui peut grandir en douceur : celles du dessus remontent quand une nouvelle arrive dessous.
   */
  function paintLines(t, lines, o) {
    const size = o.size, leading = o.leading || 1.03;
    const count = o.count == null ? lines.length : o.count;
    const first = o.top != null ? o.top : o.y - (((count - 1) * leading - 0.727) * size) / 2;
    K.setFont(g, size, o.weight || 700, (o.tracking || 0) * size);
    g.textAlign = 'left';
    g.textBaseline = 'alphabetic';
    lines.forEach((line, row) => {
      const baseline = first + row * size * leading;
      const width = g.measureText(line.text).width;
      const x = o.center ? o.x - width / 2 : o.x;
      // Une ligne déjà lue pâlit quand la suivante arrive.
      g.fillStyle = line.dim != null ? grey(17, 178, inOutCubic(span(t, line.dim, 0.45))) : o.color || INK;
      g.save();
      g.beginPath();
      g.rect(x - size * 0.2, baseline - size * 0.9, width + size * 0.6, size * 1.17);
      g.clip();
      let at = 0;
      line.text.split(' ').forEach((word, n) => {
        const left = g.measureText(line.text.slice(0, at)).width;
        at += word.length + 1;
        const gap = line.gap != null ? line.gap : o.gap == null ? 0.075 : o.gap;
        const u = span(t, line.at + n * gap, 0.62);
        let dy = (1 - outExpo(u)) * size * 1.12;
        let alpha = clamp01(u * 5);
        if (o.out != null) {
          const v = inCubic(span(t, o.out + row * 0.05, 0.36));
          dy -= v * size * 1.12;
          alpha *= 1 - clamp01(v * 1.4);
        }
        if (alpha <= 0) return;
        g.globalAlpha = alpha;
        g.fillText(word, x + left, baseline + dy);
      });
      g.restore();
    });
    g.globalAlpha = 1;
  }

  // ---- Le titre : en très grand au centre, lettre à lettre ; puis il se range et la seconde ligne arrive.
  let icon = null;
  let docked = 0;
  const SMALL = F.text.center ? ['Your subscriptions', 'on one calendar'] : ['Your', 'subscriptions', 'on one calendar'];
  function letters(t, text, x, baseline, size, start, gap, color) {
    K.setFont(g, size, 700, -0.05 * size);
    g.textAlign = 'left';
    g.textBaseline = 'alphabetic';
    [...text].forEach((letter, n) => {
      const u = span(t, start + n * gap, 0.46);
      if (u <= 0) return;
      // Sa place dans le mot entier, l'approche avec la lettre d'avant comprise (« Yo »).
      const left = g.measureText(text.slice(0, n + 1)).width - g.measureText(letter).width;
      const grow = outBack(u);
      g.save();
      g.globalAlpha *= clamp01(u * 5);
      g.translate(x + left + size * 0.28, baseline + (1 - grow) * size * 0.62);
      g.rotate((1 - grow) * (n % 2 ? 0.3 : -0.3));
      g.scale(lerp(0.55, 1, grow), lerp(0.55, 1, grow));
      g.fillStyle = color || INK;
      g.fillText(letter, -size * 0.28, 0);
      g.restore();
    });
  }
  const widthOf = (text, size) => K.textWidth(g, text, size, 700, -0.05 * size);

  function drawTitle(t) {
    if (t >= T.headOut + 0.5) return;
    const move = inOutCubic(span(t, T.dock, 0.55));
    const gone = inCubic(span(t, T.headOut, 0.34));
    g.save();
    g.globalAlpha = 1 - gone;
    g.translate(0, -gone * 120);
    const size = lerp(F.big, docked, move);
    const rows = SMALL.length;
    // Où finit chaque morceau : à gauche en large, au-dessus du calendrier en carré.
    const top = F.text.y - ((rows - 1) * docked * 1.0) / 2 + docked * 0.36;
    const words = F.title.map((text, n) => {
      const bigX = W / 2 - widthOf(text, F.big) / 2, bigY = H / 2 + F.big * (n ? 0.74 : -0.22);
      let x, y;
      if (F.text.center) {
        const whole = widthOf(SMALL[0], docked);
        x = W / 2 - whole / 2 + (n ? widthOf('Your ', docked) : 0);
        y = top;
      } else {
        x = F.text.x;
        y = top + n * docked;
      }
      if (F.text.center) {
        // En carré les deux mots finissent sur la même ligne : ils s'écartent d'abord, « Your » descend ensuite.
        const aside = inOutCubic(span(t, T.dock, 0.38)), down = n ? 1 : inOutCubic(span(t, T.dock + 0.2, 0.26));
        const under = lerp(H / 2 + F.big * 0.74, y, move);
        const edge = W - 40 - widthOf(text, size); // jamais hors du cadre
        return { text, x: Math.min(edge, lerp(bigX, x, aside)), y: under - size * 0.96 * (1 - down) };
      }
      return { text, x: lerp(bigX, x, move), y: lerp(bigY, y, move) };
    });
    words.forEach((word, n) => {
      // À chaque temps, le titre bat un peu.
      const beat = t < T.dock ? Math.exp(-((t + 10) % BEAT) * 9) * 0.018 : 0;
      g.save();
      g.translate(W / 2, H / 2);
      g.scale(1 + beat, 1 + beat);
      g.translate(-W / 2, -H / 2);
      letters(t, word.text, word.x, word.y, size, T.your + n * 0.2, 0.026);
      g.restore();
    });
    const last = SMALL[rows - 1];
    letters(t, last, F.text.center ? W / 2 - widthOf(last, docked) / 2 : F.text.x, top + (rows - 1) * docked, docked, T.onOne + (F.text.center ? 0.3 : 0), 0.022);
    g.restore();
  }

  const SECOND = [{ text: 'See what’s', at: T.due }, { text: 'due next', at: T.due + 0.14 }];
  const SECOND_WIDE = F.text.center ? [{ text: 'See what’s due next', at: T.due }] : SECOND;
  let secondSize = F.text.second;

  // ---- La planche : les mêmes six abonnements, deux y passent.
  const CUT = ['figma', 'dropbox'];
  const ORDER = ['netflix', 'figma', 'spotify', 'dropbox', 'notion', 'googleone'];
  const SLICE = (-22 * Math.PI) / 180;
  const board = [];
  const left = views[0].list.reduce((sum, o) => sum + o.sub.cents, 0);
  const cutCents = CUT.map((id) => demo.find((x) => x.service === id).cents);
  const sums = [left, left - cutCents[0], left - cutCents[0] - cutCents[1]].map((cents) => K.money(cents));
  const savedText = K.money((cutCents[0] + cutCents[1]) * 12) + ' less a year';
  function prepare() {
    for (const sub of demo) {
      const passed = sub.day < K.today.getDate();
      stickers[sub.service] = S.make({
        service: K.services[sub.service], name: sub.name, price: K.money(sub.cents), day: sub.day,
        month: passed ? NEXT : MONTH, soon: !passed && sub.day - K.today.getDate() <= 3,
      });
    }
    for (const tile of tiles) tile.sticker = stickers[tile.id];
    ORDER.forEach((id, i) => board.push({
      id, art: stickers[id], x: F.grid.x[i % 3], y: F.grid.y[Math.floor(i / 3)] + (i % 2 ? 22 : -14),
      tilt: ([-4, 3, 4, 3, -3, 4][i] * Math.PI) / 180, chop: CUT.includes(id) ? T.chops[CUT.indexOf(id)] : null,
    }));
    let n = 0;
    for (const s of board) if (s.chop == null) s.rank = n++;
  }

  /** Où est le couteau, son angle et sa taille ; null quand il n'est pas à l'image. */
  function knifeAt(t) {
    const z = F.grid.scale;
    if (t < T.knife || t > T.left + 0.5) return null;
    // Il arrive, prend son élan, puis traverse l'image d'un coup.
    const from = [W * 0.97, H * 0.16], to = [W * 0.03, H * 0.16 + W * 0.94 * Math.tan(-SLICE)];
    if (t < T.slash + SLASH) {
      const enter = outBack(span(t, T.knife, 0.32));
      const back = inOutCubic(span(t, T.slash - 0.2, 0.2)) * 60;
      const go = inCubic(span(t, T.slash, SLASH));
      return {
        x: lerp(from[0] + (1 - enter) * 500 + back, to[0] - 300, go), y: lerp(from[1] - back * 0.4, to[1] + 120, go),
        z: z * 1.9, a: SLICE - 0.12 * (1 - go) * enter, lift: 1 - go,
      };
    }
    const rest = [F.tray[0] + F.tray[2] / 2 + 10, F.tray[1] + 62];
    const spots = [{ at: T.slash + SLASH + 0.1, p: [W + 260, rest[1] - 60], a: 0.5 }, { at: T.slash + 0.75, p: rest, a: -0.14 }];
    for (const s of board.filter((b) => b.chop != null)) {
      spots.push({ at: s.chop - 0.17, p: [s.x + 66 * z, s.y - 46 * z], a: 0.36 });
      spots.push({ at: s.chop, p: [s.x - 50 * z, s.y + 17 * z], a: SLICE, hit: true });
      spots.push({ at: s.chop + 0.3, p: [s.x - 50 * z, s.y + 17 * z], a: SLICE });
    }
    spots.push({ at: T.saved + 0.35, p: rest, a: -0.14 }, { at: T.left - 0.1, p: rest, a: -0.14 }, { at: T.left + 0.4, p: [rest[0] + 200, -260], a: -0.8 });
    let i = 0;
    while (i < spots.length - 1 && t >= spots[i + 1].at) i++;
    const a = spots[i], b = spots[Math.min(i + 1, spots.length - 1)];
    // Entre deux coups il attend, puis repart au dernier moment.
    const lengthOf = b.hit ? b.at - a.at : Math.min(0.42, b.at - a.at);
    const u = b === a ? 1 : span(t, b.at - lengthOf, lengthOf);
    const e = b.hit ? inCubic(u) : inOutCubic(u);
    return { x: lerp(a.p[0], b.p[0], e), y: lerp(a.p[1], b.p[1], e), z, a: lerp(a.a, b.a, e), lift: b.hit ? 1 - e : 0.3 };
  }

  function lookAt(x, y, knife, t) {
    const target = knife || { x: F.final.x, y: F.final.y };
    const dx = target.x - x, dy = target.y - y, far = Math.max(200, Math.hypot(dx, dy));
    return t < 0 ? [0, 0] : [dx / far, dy / far];
  }
  const blinkAt = (t, i) => {
    const u = ((t + i * 0.83) % 2.7) / 0.18;
    return u < 1 ? Math.sin(Math.PI * u) : 0;
  };

  /** La planche à l'instant t, sous le couteau. */
  function drawBoard(t) {
    g.fillStyle = BACK;
    g.fillRect(0, 0, W, H);
    const focus = inOutCubic(span(t, T.left, 0.6)); // 0 : la planche ; 1 : le montant au centre
    const [x, y, w, h] = F.tray;
    if (focus < 1) {
      g.save();
      g.globalAlpha = 1 - focus;
      K.rrect(g, x, y, w, h, 60);
      g.fillStyle = TRAY;
      g.fill();
      g.clip();
      g.shadowColor = 'rgba(115,99,68,0.42)';
      g.shadowBlur = 34;
      g.shadowOffsetY = 12;
      g.lineWidth = 30;
      g.strokeStyle = TRAY;
      K.rrect(g, x - 15, y - 15, w + 30, h + 30, 74);
      g.stroke();
      g.restore();
    }

    // Le texte : « Cut what / you don't use » ; puis « See what's left to pay / this month ».
    const say = F.say;
    if (t < T.left + 0.4) {
      const lines = F.text.center
        ? [{ text: 'Cut what you don’t use', at: T.cutText }]
        : [{ text: 'Cut what', at: T.cutText }, { text: 'you don’t', at: T.cutText + 0.12 }, { text: 'use', at: T.cutText + 0.3 }];
      paintLines(t, lines, {
        x: say.x, y: say.y, center: say.center, size: say.size, tracking: -0.05, leading: 0.98, out: T.left - 0.1,
      });
    }
    paintLines(t, F.text.center
      ? [{ text: 'and what’s left', at: T.left + 0.15 }, { text: 'to pay this month', at: T.left + 0.3 }]
      : [{ text: 'and what’s left to pay this month', at: T.left + 0.15 }], {
      x: W / 2, y: F.final.sayY, center: true, size: F.final.say, tracking: -0.045, gap: 0.06,
    });

    // Le montant : il descend à chaque coup, puis vient au centre.
    const appear = outBack(span(t, T.cutText + 0.35, 0.45));
    if (appear > 0) {
      const [c1, c2] = T.chops;
      const step = t >= c2 ? 2 : t >= c1 ? 1 : 0;
      const since = t - (step === 2 ? c2 : step === 1 ? c1 : -100);
      const punch = 0.12 * Math.exp(-Math.max(0, since) * 7) * (step ? 1 : 0) + 0.05 * Math.exp(-Math.max(0, t - T.hop) * 6) * (t >= T.hop ? 1 : 0);
      const z = lerp(F.sum.z, F.final.z, outExpo(focus)) * lerp(0.6, 1, appear) * (1 + punch);
      g.save();
      g.globalAlpha = clamp01(span(t, T.cutText + 0.35, 0.12));
      g.translate(lerp(F.sum.x, F.final.x, focus), lerp(F.sum.y, F.final.y, focus));
      g.scale(z, z);
      K.paintRolling(g, sums[Math.max(0, step - 1)], sums[step], step ? since : 100, 0, 0, 1000);
      g.restore();
    }
    // Ce que cela fait en moins par an : une pastille verte.
    const pill = span(t, T.saved, 0.45);
    if (pill > 0 && focus < 1) {
      const grow = outBack(pill), size = F.saved.size;
      const width = K.textWidth(g, savedText, size, 700, -0.6) + size * 1.7;
      g.save();
      g.globalAlpha = clamp01(pill * 4) * (1 - focus);
      g.translate(F.saved.x, F.saved.y);
      g.scale(lerp(0.5, 1, grow), lerp(0.5, 1, grow));
      g.rotate(-0.035);
      K.rrect(g, -width / 2, -size, width, size * 2, size);
      g.fillStyle = '#12b76a';
      g.fill();
      K.drawText(g, savedText, size, 700, '#ffffff', 0, 0, 0.5, -0.6);
      g.restore();
    }

    // Les autocollants.
    const knife = knifeAt(t);
    const lastChop = T.chops.filter((c) => t >= c).pop();
    for (const [i, s] of board.entries()) {
      if (s.chop != null && t >= s.chop) continue;
      const kept = s.rank != null;
      const scared = s.chop != null && t > s.chop - 0.6;
      const wince = lastChop != null && t - lastChop < 0.42;
      const u = kept ? inOutCubic(span(t, T.left + s.rank * 0.05, 0.6)) : 0;
      const hopT = t - T.hop - (s.rank || 0) * 0.125;
      const hop = kept && hopT > 0 ? Math.abs(Math.sin((hopT * Math.PI) / BEAT)) * Math.exp(-hopT * 0.35) : 0;
      const px = lerp(s.x, W / 2 + (s.rank - 1.5) * F.final.gap, u) + (scared ? Math.sin(t * 95) * 3 : 0);
      const py = lerp(s.y, F.final.rowY, u) - Math.sin(Math.PI * u) * 60 - hop * 70;
      // Une secousse à chaque coup.
      const jolt = lastChop != null ? Math.exp(-(t - lastChop) * 12) * 9 : 0;
      S.paint(g, s.art, {
        x: kept || !scared ? (Number.isFinite(px) ? px : s.x) : s.x + Math.sin(t * 95) * 3, y: (kept ? py : s.y) + jolt,
        scale: lerp(F.grid.scale, F.final.rowScale, u), tilt: s.tilt + (hop ? Math.sin(hopT * 6) * 0.05 : 0),
        mood: scared ? 'scared' : wince ? 'wince' : hopT > 0 && kept ? 'happy' : 'calm',
        look: lookAt(s.x, s.y, knife, t), blink: blinkAt(t, i),
      });
    }
    // Les moitiés tombent.
    for (const s of board) {
      if (s.chop == null || t < s.chop || t > s.chop + 1.4) continue;
      for (const upper of [false, true]) {
        const v = Math.max(0, t - s.chop - (upper ? 0.1 : 0)), side = upper ? 1 : -1;
        S.paint(g, s.art, {
          x: s.x - side * -70 * v, y: s.y + 1500 * v * v - (upper ? 160 * v : 0), scale: F.grid.scale,
          tilt: s.tilt + side * 1.3 * v, mood: 'scared', clip: { angle: SLICE - s.tilt, upper },
        });
      }
    }
    return knife;
  }

  // ---- Le son : ce qui se passe à l'image, et quand. Rien ici ne fait de bruit : sound.js en tire la bande-son.
  // De quel côté vient le son : le texte à gauche et l'écran de l'app à droite en large, tout au milieu en carré.
  const side = (x) => ((2 * x) / W - 1) * 0.35;
  const textSide = F.text.center ? 0 : side(F.text.x + F.text.column / 2);
  const screenSide = side(NEAR.x + (K.SW * NEAR.z) / 2);
  // Les chiffres qui défilent d'un montant à l'autre s'arrêtent l'un après l'autre (0,35 s chacun, 0,047 s
  // d'écart : les réglages du montant dans calendar.js) ; un chiffre qui ne change pas ne défile pas.
  const settles = (a, b) => {
    const digit = (c) => c >= '0' && c <= '9';
    let lead = 0;
    while (lead < a.length && lead < b.length && a[lead] === b[lead] && !digit(a[lead])) lead++;
    const count = Math.max(a.length, b.length) - lead;
    const times = [];
    for (let n = 0; n < count; n++) {
      const ia = a.length - count + n, ib = b.length - count + n;
      if (ia < lead || ib < lead || a[ia] !== b[ib]) times.push(0.35 + 0.047 * times.length);
    }
    return times;
  };
  const boardSide = side(F.tray[0] + F.tray[2] / 2);
  const beats = [];
  for (let at = 0; at < T.end; at += BEAT) {
    // Le rythme se tait juste avant que la lame ne tranche l'image, puis repart avec elle.
    if (at < T.slash - 0.6 || at >= T.slash) beats.push({ at, sound: 'beat', n: Math.round(at / BEAT), full: at >= T.onOne });
  }
  const CUES = [
    // L'accord qui porte chaque moment de la vidéo.
    ...[0, T.onOne, 5, T.slash, 10, T.left, T.end].map((at, n) => ({ at, sound: 'chord', n })),
    ...beats,
    { at: 0, sound: 'line', seconds: 0.55, pan: 0 },
    ...tiles.map((tile, n) => ({ at: tile.pop, sound: 'pop', n, pan: side(tile.from[0]) })),
    { at: T.dock, sound: 'line', seconds: 0.6, pan: textSide },
    { at: T.pad, sound: 'rise', seconds: 0.75, pan: screenSide },
    ...tiles.map((tile) => ({ at: tile.fly, sound: 'fly', seconds: FLIGHT, pan: side(tile.from[0]), to: side(tile.x) })),
    ...tiles.map((tile, n) => ({ at: tile.land, sound: 'land', n, pan: side(tile.x) })),
    { at: T.roll, sound: 'roll', settles: settles(zero, views[0].amount), ring: 'first', pan: screenSide },
    { at: T.zoomOut, sound: 'zoom', seconds: 0.95, away: true, pan: screenSide },
    { at: T.due, sound: 'line', seconds: 0.6, pan: textSide },
    ...views[0].list.slice(0, K.ROWS).map((_, n) => ({ at: T.list + 0.12 + n * 0.125, sound: 'row', n, pan: screenSide })),
    { at: T.flip, sound: 'flip', seconds: K.FLIP, forward: true, pan: screenSide },
    { at: T.flip, sound: 'roll', settles: settles(views[0].amount, views[1].amount), ring: 'next', pan: screenSide },
    { at: T.knife, sound: 'draw', pan: 0.35 },
    { at: T.slash, sound: 'slash' },
    { at: T.slash + 0.12, sound: 'drop', seconds: 0.7, pan: 0 },
    { at: T.cutText, sound: 'line', seconds: 0.6, pan: textSide },
    ...T.chops.flatMap((at, n) => [
      { at: at - 0.17, sound: 'swing', pan: boardSide },
      { at, sound: 'chop', n, pan: boardSide },
      { at: at + 0.14, sound: 'drop', seconds: 0.6, pan: boardSide },
      { at: at + 0.02, sound: 'roll', settles: settles(sums[n], sums[n + 1]), ring: n ? 'first' : 'next', pan: textSide },
    ]),
    { at: T.saved, sound: 'saved', pan: textSide },
    { at: T.left, sound: 'zoom', seconds: 0.7, away: false, pan: 0 },
    { at: T.left + 0.15, sound: 'line', seconds: 0.6, pan: 0 },
    ...[0, 1, 2, 3].map((n) => ({ at: T.hop + n * 0.125, sound: 'pop', n: n + 2, pan: (n - 1.5) * 0.2 })),
    { at: T.out, sound: 'leave', seconds: 0.5 },
    { at: T.end, sound: 'logo' },
    { at: T.end + 0.2, sound: 'line', seconds: 0.5, pan: 0 },
    { at: T.end + 0.5, sound: 'line', seconds: 0.7, pan: 0 },
    { at: T.end + 1.15, sound: 'pill' },
  ].sort((a, b) => a.at - b.at);

  /** La marque, en haut à gauche, pendant toute la vidéo ; elle s'efface devant le carton de fin. */
  function drawMark(t) {
    const alpha = clamp01(span(t, T.onOne + 0.45, 0.35)) * (1 - span(t, T.left, 0.3));
    if (alpha <= 0) return;
    const m = F.mark;
    g.globalAlpha = alpha;
    if (icon) {
      g.save();
      K.rrect(g, m.x, m.y, m.size, m.size, m.size * 0.23);
      g.clip();
      g.drawImage(icon, m.x, m.y, m.size, m.size);
      g.restore();
    }
    K.drawText(g, 'Subflip', m.size * 0.615, 600, INK, m.x + m.size * 1.31, m.y + m.size / 2, 0, -0.6);
    g.globalAlpha = 1;
  }

  /** Le carton de fin : l'icône surgit, puis le nom, la phrase d'accroche, et où trouver l'app. */
  function drawEnd(t) {
    if (t < T.end) return;
    const pop = span(t, T.end, 0.5);
    const size = 208 * lerp(0.6, 1, outBack(pop));
    if (icon) {
      g.save();
      g.globalAlpha = clamp01(pop * 4);
      K.rrect(g, W / 2 - size / 2, 312 - size / 2, size, size, size * 0.2237);
      g.clip();
      g.drawImage(icon, W / 2 - size / 2, 312 - size / 2, size, size);
      g.restore();
    }
    paintLines(t, [{ text: 'Subflip', at: T.end + 0.2 }], { x: W / 2, top: 598, size: 136, tracking: -0.045, center: true });
    paintLines(t, [{ text: 'Your subscriptions on one calendar', at: T.end + 0.5 }], {
      x: W / 2, top: 704, size: F.tagline, weight: 600, tracking: -0.03, center: true, gap: 0.05,
    });
    const u = span(t, T.end + 1.15, 0.5);
    if (u > 0) {
      const width = K.textWidth(g, CTA, 30, 500, -0.3) + 64;
      const y = 812 + (1 - outExpo(u)) * 20;
      g.globalAlpha = clamp01(u * 3);
      K.rrect(g, W / 2 - width / 2, y - 32, width, 64, 32);
      g.fillStyle = PILL;
      g.fill();
      K.drawText(g, CTA, 30, 500, PILL_TEXT, W / 2, y, 0.5, -0.3);
      g.globalAlpha = 1;
    }
    const v = span(t, T.end + 1.5, 0.6);
    if (v > 0) {
      g.globalAlpha = v;
      K.drawText(g, NOTICE, 19, 400, FAINT, W / 2, H - 58, 0.5, 0);
      g.globalAlpha = 1;
    }
  }

  /** La première partie : le titre, le calendrier, la page qui tourne. */
  function drawCalendar(t) {
    g.fillStyle = '#ffffff';
    g.fillRect(0, 0, W, H);

    // L'écran de l'app, qui monte en place.
    const enter = span(t, T.pad, 0.6);
    if (enter > 0) {
      drawScreen(t);
      const rise = outExpo(enter);
      const cx = NEAR.x + (K.SW * NEAR.z) / 2, cy = NEAR.y + 262 * NEAR.z;
      const scale = lerp(0.9, 1, rise);
      g.save();
      g.globalAlpha = clamp01(enter * 2.4);
      g.translate(cx, cy + (1 - rise) * 260);
      g.scale(scale, scale);
      g.translate(-cx, -cy);
      g.drawImage(screen, 0, 0);
      g.restore();
    }
    drawTitle(t);
    paintLines(t, SECOND_WIDE, {
      x: F.text.x, y: F.text.y, center: F.text.center, size: secondSize, tracking: -0.045, leading: 1.02,
    });

    // Les autocollants : ils surgissent, regardent le titre, puis filent se poser sur leur jour, en tuiles.
    tiles.forEach((tile, i) => {
      if (t < tile.pop || t >= tile.land) return;
      const [, , z0, tilt0] = tile.from;
      const apart = inOutCubic(span(t, T.dock - 0.1, 0.5));
      const x0 = lerp(tile.from[0], tile.aside[0], apart), y0 = lerp(tile.from[1], tile.aside[1], apart);
      const grow = outBack(span(t, tile.pop, 0.45));
      const u = inOutCubic(span(t, tile.fly, FLIGHT));
      const beat = Math.abs(Math.sin(((t - T.tiles) * Math.PI) / BEAT)) * 13 * (1 - u);
      const small = (K.D.tileSize * NEAR.z) / 72; // l'échelle où sa tuile a la taille de celle du calendrier
      const z = lerp(z0 * grow, small, u);
      const tilt = lerp(tilt0 + Math.sin((t + i) * 3) * 2, tile.cell.tilt, u);
      const x = lerp(x0, tile.x, u), y = lerp(y0 - beat, tile.y, u) - Math.sin(Math.PI * u) * 90;
      const turn = (tilt * Math.PI) / 180;
      const swap = span(u, 0.55, 0.35);
      if (swap < 1) {
        // Le centre de la tuile de l'autocollant suit la même trajectoire que la tuile.
        const lift = 34 * z * u;
        S.paint(g, tile.sticker, {
          x: x - Math.sin(turn) * lift, y: y + Math.cos(turn) * lift, scale: z, tilt: turn, alpha: 1 - swap,
          mood: u > 0 ? 'happy' : 'calm', look: [clamp01((W / 2 - x) / 400 + 0.5) * 2 - 1, clamp01((H / 2 - y) / 300 + 0.5) * 2 - 1],
          blink: blinkAt(t, i),
        });
      }
      if (swap > 0) {
        g.globalAlpha = swap;
        paintTileAt(g, tile.service, x, y, 72 * z, tilt);
        g.globalAlpha = 1;
      }
    });
    drawMark(t);
  }

  /** L'image tranchée : ses deux moitiés tombent, chacune de son côté, et découvrent la planche. */
  const frozen = document.createElement('canvas');
  let frozenReady = false;
  function drawHalves(t) {
    if (!frozenReady) {
      frozen.width = W;
      frozen.height = H;
      drawCalendar(T.slash);
      frozen.getContext('2d').drawImage(canvas, 0, 0);
      frozenReady = true;
    }
    drawBoard(t);
    const v = Math.max(0, t - T.slash - SLASH * 0.6);
    const mid = [W * 0.5, H * 0.16 + W * 0.47 * Math.tan(-SLICE)];
    for (const upper of [false, true]) {
      const side = upper ? 1 : -1;
      const late = Math.max(0, v - (upper ? 0.05 : 0));
      g.save();
      g.translate(mid[0] + side * 160 * late, mid[1] + side * -8 * clamp01(v * 20) + 2600 * late * late - (upper ? 420 * late : 0));
      g.rotate(side * 0.55 * late);
      g.rotate(SLICE);
      g.shadowColor = 'rgba(58,48,32,0.35)';
      g.shadowBlur = 40;
      g.beginPath();
      g.rect(-2 * W, upper ? -2 * W : 0, 4 * W, 2 * W);
      g.save();
      g.clip();
      g.rotate(-SLICE);
      g.drawImage(frozen, -mid[0], -mid[1]);
      g.restore();
      g.restore();
    }
  }

  /** Dessine l'instant t (en secondes). */
  function render(t) {
    g.setTransform(1, 0, 0, 1, 0, 0);
    g.globalAlpha = 1;
    if (t < T.slash) {
      drawCalendar(t);
    } else if (t < T.slash + 1.1) {
      drawHalves(t);
    } else if (t < T.end) {
      drawBoard(t);
    }
    const knife = t < T.end ? knifeAt(t) : null;
    if (knife) S.knife(g, knife.x, knife.y, knife.z, knife.a, knife.lift);
    // L'éclair de la lame.
    const flash = span(t, T.slash, 0.3);
    if (flash > 0 && flash < 1) {
      g.save();
      g.translate(W / 2, H * 0.16 + W * 0.47 * Math.tan(-SLICE));
      g.rotate(SLICE);
      g.globalAlpha = 1 - flash;
      g.fillStyle = '#ffffff';
      const thick = 26 * (1 - flash);
      g.beginPath();
      g.moveTo(-W, 0);
      g.lineTo(0, -thick);
      g.lineTo(W, 0);
      g.lineTo(0, thick);
      g.fill();
      g.restore();
    }

    // Le blanc revient en cercle depuis le centre, et le carton de fin avec lui.
    const wipe = inOutCubic(span(t, T.out, 0.55));
    if (wipe > 0) {
      g.fillStyle = '#ffffff';
      g.beginPath();
      g.arc(W / 2, wipe < 1 ? lerp(F.final.y, 312, wipe) : H / 2, wipe * Math.hypot(W, H), 0, Math.PI * 2);
      g.fill();
    }
    drawEnd(t);
  }

  // ---- Le départ : la police et l'icône d'abord.
  const ready = Promise.all([
    Promise.all([400, 500, 600, 700].map((weight) => document.fonts.load(weight + ' 16px Inter'))),
    new Promise((resolve) => {
      const image = new Image();
      image.onload = () => {
        icon = image;
        resolve();
      };
      image.onerror = resolve;
      image.src = '../store/icon-1024.png';
    }),
  ]).then(() => {
    docked = fit(SMALL.map((text) => ({ text })), 700, -0.05, F.text.column, F.text.head);
    secondSize = fit(SECOND_WIDE, 700, -0.045, F.text.column, F.text.center ? 88 : 150);
    prepare();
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
