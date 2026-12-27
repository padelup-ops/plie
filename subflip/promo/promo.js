/* Subflip — la vidéo de présentation (60 images par seconde), en deux formats : large (16:9,
 * 1920 × 1080) et carré (1080 × 1080, plus lisible dans un fil d'actualité sur téléphone).
 *
 * La phrase d'accroche arrive mot à mot (à gauche en large, en haut en carré) ; l'écran de l'app la joue : les abonnements se
 * posent sur le calendrier, le montant défile, la liste arrive, la page tourne vers le mois suivant puis revient.
 * La caméra recule pour montrer la liste, puis se rapproche du montant.
 *
 * Chaque image est une fonction du temps : render(t) dessine l'instant t sans rien retenir de l'image d'avant.
 * Le calendrier, le montant qui défile et la page qui tourne sont ceux du site, donc de l'app
 * (../site/assets/calendar.js). Ouvrir index.html montre la vidéo en boucle ; tools/promo.js l'enregistre.
 * Le son est fait à part (sound.js), à partir de la liste dressée ici de ce qui se passe à l'image, et quand.
 *
 * Dans l'adresse : ?format=square choisit le carré, ?date=2026-12-17 fixe le jour montré, ?cta=… change la
 * dernière ligne du carton de fin.
 */
(function () {
  'use strict';

  const K = window.SubflipKit;
  const canvas = document.querySelector('canvas');
  const g = canvas.getContext('2d');
  const query = new URLSearchParams(location.search);
  const FPS = 60, DURATION = 14;
  const INK = '#111111', PILL = '#f1f1f4', PILL_TEXT = '#5b5b60', FAINT = '#9a9a9d';
  const CTA = query.get('cta') || 'Coming soon on iPhone and Android';
  const NOTICE = 'Service names and logos are trademarks of their respective owners.';

  // ---- Le temps : les instants de la vidéo, en secondes.
  const T = {
    your: -0.7, subs: 0.05, tiles: 0.45, // « Your subscriptions » ; les tuiles surgissent
    onOne: 1.75, pad: 1.7, fly: 2.3, // « on one calendar » : le bloc arrive, les tuiles s'y posent
    roll: 3.4, // le montant défile de zéro à ce qui reste à payer
    headOut: 4.45, zoomOut: 4.5, due: 4.8, list: 5.0, // « See what's due next » : la caméra recule, la liste arrive
    flip1: 6.0, // la page tourne : le mois suivant
    left: 7.4, zoomIn: 7.45, // « and what's left to pay this month » : la caméra se rapproche du montant
    flip2: 8.3, // la page revient : ce mois-ci
    out: 10.15, end: 10.55, // tout s'efface ; le carton de fin
  };
  const FLIGHT = 0.62, FLY_GAP = 0.085;

  // ---- Les deux formats : où va le texte, d'où la caméra regarde l'écran de l'app, où flottent les tuiles.
  const FORMATS = {
    wide: {
      w: 1920, h: 1080,
      mark: { x: 150, y: 70, size: 52 },
      text: { x: 150, y: 540, center: false, column: 880, head: 132, second: 96 },
      headline: [
        { text: 'Your', at: T.your },
        { text: 'subscriptions', at: T.subs },
        { text: 'on one calendar', at: T.onOne + 0.08 },
      ],
      near: { z: 1.85, x: 1116, y: 54 }, far: { z: 1.42, x: 1201, y: 22 },
      // x, y, taille, inclinaison
      scatter: [
        [1258, 270, 150, -10], [1694, 228, 132, 8], [1768, 508, 140, 12],
        [1612, 806, 150, -7], [1298, 764, 132, 9], [1496, 506, 172, -4],
      ],
      tagline: 54,
    },
    square: {
      w: 1080, h: 1080,
      mark: { x: 64, y: 52, size: 46 },
      text: { x: 540, y: 207, center: true, column: 930, head: 92, second: 66 },
      headline: [
        { text: 'Your subscriptions', at: T.your, gap: T.subs - T.your },
        { text: 'on one calendar', at: T.onOne + 0.08 },
      ],
      // Le haut du montant reste à la même hauteur, de près comme de loin : il ne monte jamais dans le texte.
      near: { z: 1.5, x: 245.25, y: 313.5 }, far: { z: 1.033, x: 337, y: 335.4 },
      scatter: [
        [330, 480, 122, -10], [746, 462, 108, 8], [846, 700, 116, 12],
        [682, 936, 122, -7], [370, 906, 108, 9], [546, 700, 142, -4],
      ],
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
    const u = inOutCubic(span(t, T.zoomOut, 0.95)) - inOutCubic(span(t, T.zoomIn, 0.8));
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
    { at: T.flip1, from: views[0], to: views[1], a: views[0].amount, b: views[1].amount },
    { at: T.flip2, from: views[1], to: views[0], a: views[1].amount, b: views[0].amount },
  ];
  // La page de ce mois-ci se lève et découvre le mois suivant ; puis la même feuille revient se poser.
  const FLIPS = [{ at: T.flip1, forward: true, scale: FAR.z }, { at: T.flip2, forward: false, scale: NEAR.z }];

  // Les tuiles : éparpillées d'abord, puis posées chacune sur son jour.
  const SCATTER = F.scatter;
  const tiles = K.cells(views[0]).map((cell, i) => ({
    cell,
    service: K.services[cell.due[0].sub.service],
    from: SCATTER[i % SCATTER.length],
    pop: T.tiles + i * 0.09,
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

    // La liste : ses lignes montent une à une ; à chaque page tournée l'ancienne s'efface sous la nouvelle ;
    // elle s'efface quand la caméra se rapproche du montant.
    const listAlpha = 1 - inOutCubic(span(t, T.zoomIn, 0.5));
    if (t >= T.list && listAlpha > 0) {
      const rows = (v, alpha, entering) => {
        K.paintListTitle(c, v, alpha * (entering ? span(t, T.list, 0.3) : 1));
        v.list.slice(0, K.ROWS).forEach((o, i) => {
          const u = entering ? span(t, T.list + 0.12 + i * 0.13, 0.5) : 1;
          c.save();
          c.translate(0, (1 - outExpo(u)) * 18);
          K.paintListRow(c, o, i, alpha * clamp01(u * 3));
          c.restore();
        });
      };
      const u = (t - head.at) / 0.36;
      if (head.at < T.flip1) {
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
      K.paintCalendarPage(c, views[t >= T.flip1 && t < T.flip2 ? 1 : 0]);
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

  const HEADLINE = F.headline;
  const SECOND = [
    { text: 'See what’s due next', at: T.due, dim: T.left },
    { text: 'and what’s left to pay', at: T.left + 0.16 },
    { text: 'this month', at: T.left + 0.41 },
  ];
  let headlineSize = F.text.head, secondSize = F.text.second, icon = null;

  // ---- Le son : ce qui se passe à l'image, et quand. Rien ici ne fait de bruit : sound.js en tire la bande-son.
  // De quel côté vient le son : le texte à gauche et l'écran de l'app à droite en large, tout au milieu en carré.
  const side = (x) => ((2 * x) / W - 1) * 0.35;
  const textSide = F.text.center ? 0 : side(F.text.x + F.text.column / 2);
  const screenSide = side(NEAR.x + (K.SW * NEAR.z) / 2);
  // Une ligne de texte : un seul souffle, du premier mot qui monte au dernier.
  const said = (line, gap) => {
    const times = line.text.split(' ').map((_, n) => line.at + n * (line.gap != null ? line.gap : gap)).filter((at) => at >= 0);
    return times.length ? [{ at: times[0], sound: 'line', seconds: times[times.length - 1] - times[0] + 0.5, pan: textSide }] : [];
  };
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
  const CUES = [
    // L'accord qui porte chaque moment de la vidéo.
    ...[0, T.pad, T.zoomOut, T.left, T.end].map((at, n) => ({ at, sound: 'chord', n })),
    ...HEADLINE.flatMap((line) => said(line, 0.075)),
    ...tiles.map((tile, n) => ({ at: tile.pop, sound: 'pop', n, pan: side(tile.from[0]) })),
    { at: T.pad, sound: 'rise', seconds: 0.75, pan: screenSide },
    ...tiles.map((tile) => ({ at: tile.fly, sound: 'fly', seconds: FLIGHT, pan: side(tile.from[0]), to: side(tile.x) })),
    ...tiles.map((tile, n) => ({ at: tile.land, sound: 'land', n, pan: side(tile.x) })),
    { at: T.roll, sound: 'roll', settles: settles(zero, views[0].amount), ring: 'first', pan: screenSide },
    { at: T.zoomOut, sound: 'zoom', seconds: 0.95, away: true, pan: screenSide },
    ...said(SECOND[0], 0.075),
    ...views[0].list.slice(0, K.ROWS).map((_, n) => ({ at: T.list + 0.12 + n * 0.13, sound: 'row', n, pan: screenSide })),
    { at: T.flip1, sound: 'flip', seconds: K.FLIP, forward: true, pan: screenSide },
    { at: T.flip1, sound: 'roll', settles: settles(views[0].amount, views[1].amount), ring: 'next', pan: screenSide },
    ...said(SECOND[1], 0.075), ...said(SECOND[2], 0.075),
    { at: T.zoomIn, sound: 'zoom', seconds: 0.8, away: false, pan: screenSide },
    { at: T.flip2, sound: 'flip', seconds: K.FLIP, forward: false, pan: screenSide },
    { at: T.flip2, sound: 'roll', settles: settles(views[1].amount, views[0].amount), ring: 'home', pan: screenSide },
    { at: T.out, sound: 'leave', seconds: 0.42 },
    { at: T.end, sound: 'logo' },
    { at: T.end + 0.2, sound: 'line', seconds: 0.5, pan: 0 },
    { at: T.end + 0.5, sound: 'line', seconds: 0.7, pan: 0 },
    { at: T.end + 1.15, sound: 'pill' },
  ].sort((a, b) => a.at - b.at);

  /** La marque, en haut à gauche, pendant toute la vidéo ; elle s'efface devant le carton de fin. */
  function drawMark(t) {
    const alpha = 1 - span(t, T.out, 0.3);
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

  /** Dessine l'instant t (en secondes). */
  function render(t) {
    g.setTransform(1, 0, 0, 1, 0, 0);
    g.globalAlpha = 1;
    g.fillStyle = '#ffffff';
    g.fillRect(0, 0, W, H);
    drawMark(t);

    // La phrase d'accroche, puis sa seconde moitié.
    const text = F.text;
    paintLines(t, HEADLINE, {
      x: text.x, y: text.y, center: text.center, size: headlineSize, tracking: -0.045, out: T.headOut,
      count: HEADLINE.length - 1 + outExpo(span(t, T.onOne, 0.6)),
    });
    paintLines(t, SECOND, {
      x: text.x, y: text.y, center: text.center, size: secondSize, tracking: -0.04, leading: 1.08, out: T.out,
      count: 1 + 2 * outExpo(span(t, T.left, 0.6)),
    });

    // L'écran de l'app, qui monte en place, puis s'efface devant le carton de fin.
    const enter = span(t, T.pad, 0.75), leave = span(t, T.out, 0.42);
    if (enter > 0 && leave < 1) {
      drawScreen(t);
      const rise = outExpo(enter);
      const scale = lerp(0.955, 1, rise) * (1 - 0.04 * inCubic(leave));
      const cx = NEAR.x + (K.SW * NEAR.z) / 2, cy = NEAR.y + 262 * NEAR.z;
      g.save();
      g.globalAlpha = clamp01(enter * 2.4) * (1 - inCubic(leave));
      g.translate(cx, cy + (1 - rise) * 150 - inCubic(leave) * 36);
      g.scale(scale, scale);
      g.translate(-cx, -cy);
      g.drawImage(screen, 0, 0);
      g.restore();
    }

    // Les tuiles : elles surgissent, flottent, puis filent se poser sur leur jour.
    tiles.forEach((tile, i) => {
      if (t < tile.pop || t >= tile.land) return;
      const [x0, y0, size0, tilt0] = tile.from;
      const grow = outBack(span(t, tile.pop, 0.5));
      const sway = Math.sin((t + i * 0.7) * 1.9) * 7;
      const u = inOutCubic(span(t, tile.fly, FLIGHT));
      const x = lerp(x0, tile.x, u);
      const y = lerp(y0 + sway, tile.y, u) - Math.sin(Math.PI * u) * 80;
      const size = lerp(size0 * grow, K.D.tileSize * NEAR.z, u);
      const tilt = lerp(tilt0 + Math.sin((t + i) * 1.3) * 2.5, tile.cell.tilt, u);
      g.globalAlpha = clamp01(span(t, tile.pop, 0.12));
      paintTileAt(g, tile.service, x, y, size, tilt);
      g.globalAlpha = 1;
    });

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
    headlineSize = fit(HEADLINE, 700, -0.045, F.text.column, F.text.head);
    secondSize = fit(SECOND, 700, -0.04, F.text.column, F.text.second);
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
