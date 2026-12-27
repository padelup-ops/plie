/* Subflip — le calendrier de l'accueil.
 *
 * Le même dessin et le même mouvement de page que dans l'app (lib/calendar_page.dart, lib/flip.dart,
 * lib/rolling_amount.dart) : les mesures viennent de là. Il montre les abonnements d'exemple de l'app à la date
 * du jour ; les flèches, ou un balayage, tournent la page.
 *
 * Le fichier a deux moitiés : ce qui dessine (la page, les anneaux, la feuille qui tourne, le montant qui
 * défile), rangé dans window.SubflipKit et repris tel quel par la vidéo de présentation (promo/) ; puis le
 * calendrier de l'accueil, qui s'en sert.
 *
 * Pour les captures : ?date=2026-12-17 fixe le jour, ?still arrête les pages qui tournent toutes seules.
 */
(function () {
  'use strict';

  const demo = window.SUBFLIP_DEMO;
  if (!demo) return;

  const fr = (document.documentElement.lang || 'en').slice(0, 2) === 'fr';
  const query = new URLSearchParams(location.search);
  const still = query.has('still');
  const reduced = !!(window.matchMedia && matchMedia('(prefers-reduced-motion: reduce)').matches);

  // ---- Mesures de l'app (lib/design.dart), en points, pour un écran de 393 points de large.
  const D = {
    cardW: 344, cardH: 307.5, cardRadius: 22, headerY: 33.5, headerLeft: 20.5, headerSize: 18.25,
    prevX: 344 - 67.2, nextX: 344 - 26.5, weekdaysY: 64.9, weekdaysSize: 11.2, gridTop: 80.44, rowPitch: 42.22,
    colPitch: 44.95, gridInset: 14.7, daySize: 14.25, dayLift: -1.2, todaySize: 29.2, tileSize: 26.5,
    tileRadius: 0.27, badgeH: 15, badgeSize: 10.3, rings: 12, ringPitch: 24.96, ringTop: -8.8, ringBottom: 12.2,
    ringW: 6.4, listTile: 30.9, rowH: 45.7,
  };
  const INK = '#111111', PAPER = '#ffffff', CAPTION = '#747478', YEAR = '#9a9a9d', GREY_DAY = '#c9c9cc';
  const WEEKDAY = '#99989b', CHEVRON = '#808084', PRESSED = '#ecebf0', GREEN = '#1fa971';
  const CAP = 0.727; // hauteur des capitales d'Inter, en part de la taille du texte
  const FAMILY = 'Inter, system-ui, -apple-system, "Segoe UI", Roboto, sans-serif';

  // ---- L'écran : le montant et sa légende, le bloc à spirale, puis les premiers paiements de la liste.
  const SW = 393, TOP = 18, HEAD = 135;
  const PAGE_X = (SW - D.cardW) / 2, PAGE_Y = TOP + HEAD + 10;
  const LIST_Y = PAGE_Y + D.cardH + 52, ROWS = 3;
  const SH = 695;
  const M = 3; // marge transparente autour de l'image d'une feuille

  // ---- Les dates et les mots.
  const MONTHS = fr
    ? ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre']
    : ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  const SHORT = fr
    ? ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.']
    : ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  const DAYS = fr
    ? ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche']
    : ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  const capital = (s) => s[0].toUpperCase() + s.slice(1);
  const weekday = (date) => (date.getDay() + 6) % 7; // 0 = lundi
  const clamp = (x, a, b) => Math.min(b, Math.max(a, x));

  let today = new Date();
  today = new Date(today.getFullYear(), today.getMonth(), today.getDate());
  const asked = /^(\d{4})-(\d{2})-(\d{2})$/.exec(query.get('date') || '');
  if (asked) today = new Date(+asked[1], +asked[2] - 1, +asked[3]);

  const format = new Intl.NumberFormat(fr ? 'fr-FR' : 'en-US', { style: 'currency', currency: fr ? 'EUR' : 'USD' });
  const money = (cents) => format.format(cents / 100);
  const daysBetween = (a, b) => Math.round((a - b) / 86400000);

  /** Les paiements d'un mois, dans l'ordre : chaque abonnement d'exemple est prélevé une fois par mois. */
  function occurrences(year, month) {
    const last = new Date(year, month + 1, 0).getDate();
    return demo.subs
      .map((sub, index) => ({ sub, index, date: new Date(year, month, Math.min(sub.day, last)) }))
      .sort((a, b) => a.date - b.date || a.index - b.index);
  }

  /** Ce que l'écran dit d'un mois, compté depuis celui d'aujourd'hui : le montant, sa légende, la liste. */
  function view(offset) {
    const first = new Date(today.getFullYear(), today.getMonth() + offset, 1);
    const year = first.getFullYear(), month = first.getMonth();
    const all = occurrences(year, month);
    const list = offset === 0 ? all.filter((o) => o.date >= today) : all;
    const name = MONTHS[month] + (Math.abs(offset) >= 12 ? ' ' + year : '');
    let caption;
    if (offset === 0) caption = fr ? 'Reste à payer ce mois-ci' : 'Remaining this month';
    else if (offset > 0) caption = fr ? 'À payer en ' + name : 'Due in ' + name;
    else caption = fr ? 'Payé en ' + name : 'Paid in ' + name;
    return {
      offset, year, month, all, list, caption,
      amount: money(list.reduce((sum, o) => sum + o.sub.cents, 0)),
      title: offset < 0 ? (fr ? 'Payé' : 'Paid') : fr ? 'À venir' : 'Upcoming',
      empty: offset === 0
        ? (fr ? 'Plus rien à payer ce mois-ci.' : 'Nothing left to pay this month.')
        : fr ? 'Aucun paiement ce mois-là.' : 'No payment this month.',
    };
  }

  /** « Tomorrow, Dec 18 », « Monday, Dec 21 » : la date d'un paiement dans la liste. */
  function dueLine(date) {
    const days = daysBetween(date, today);
    if (fr) {
      const day = date.getDate() + ' ' + SHORT[date.getMonth()];
      if (days === 0) return 'Aujourd’hui, ' + day;
      if (days === 1) return 'Demain, ' + day;
      if (days === -1) return 'Hier, ' + day;
      return DAYS[weekday(date)] + ' ' + day;
    }
    const day = SHORT[date.getMonth()] + ' ' + date.getDate();
    if (days === 0) return 'Today, ' + day;
    if (days === 1) return 'Tomorrow, ' + day;
    if (days === -1) return 'Yesterday, ' + day;
    return DAYS[weekday(date)] + ', ' + day;
  }

  /** « Mon, Dec 28 » ou « lun. 28 déc. » : un jour en peu de place, dans le widget. */
  function dayShort(date) {
    const days = daysBetween(date, today);
    if (days === 0) return fr ? 'Aujourd’hui' : 'Today';
    if (days === 1) return fr ? 'Demain' : 'Tomorrow';
    const name = DAYS[weekday(date)].slice(0, 3);
    return fr
      ? name.toLowerCase() + '. ' + date.getDate() + ' ' + SHORT[date.getMonth()]
      : name + ', ' + SHORT[date.getMonth()] + ' ' + date.getDate();
  }

  // ---- Outils de dessin.
  const SPACED = 'letterSpacing' in document.createElement('canvas').getContext('2d');

  function setFont(g, size, weight, spacing) {
    g.font = weight + ' ' + size + 'px ' + FAMILY;
    if (SPACED) g.letterSpacing = (spacing || 0) + 'px';
  }

  function textWidth(g, text, size, weight, spacing) {
    setFont(g, size, weight, spacing);
    // L'espacement des lettres est aussi ajouté après la dernière : il ne compte pas dans la largeur visible.
    return g.measureText(text).width - (SPACED ? spacing || 0 : 0);
  }

  /** Écrit un texte : ses capitales et ses chiffres sont centrés en hauteur sur y ; ax place x dans sa largeur. */
  function drawText(g, text, size, weight, color, x, y, ax, spacing) {
    const width = textWidth(g, text, size, weight, spacing);
    g.fillStyle = color;
    g.textAlign = 'left';
    g.textBaseline = 'alphabetic';
    g.fillText(text, x - width * (ax == null ? 0.5 : ax), y + (size * CAP) / 2);
    return width;
  }

  function rrect(g, x, y, w, h, r) {
    g.beginPath();
    g.moveTo(x + r, y);
    g.arcTo(x + w, y, x + w, y + h, r);
    g.arcTo(x + w, y + h, x, y + h, r);
    g.arcTo(x, y + h, x, y, r);
    g.arcTo(x, y, x + w, y, r);
    g.closePath();
  }

  /** Une forme floue (une ombre) : on dessine la forme hors de l'image et on ne garde que son ombre portée. */
  function soft(g, sigma, color, path) {
    const FAR = 20000;
    const m = g.getTransform();
    g.save();
    g.setTransform(m.a, m.b, m.c, m.d, m.e - FAR, m.f);
    g.shadowColor = color;
    g.shadowBlur = sigma * 2 * Math.hypot(m.a, m.b);
    g.shadowOffsetX = FAR;
    g.shadowOffsetY = 0;
    g.fillStyle = '#000';
    path();
    g.fill();
    g.restore();
  }

  // ---- La tuile d'un service (lib/tile.dart).
  function paintTile(g, service, cx, cy, size, tilt, shadow) {
    const r = size * D.tileRadius;
    g.save();
    g.translate(cx, cy);
    if (tilt) g.rotate((tilt * Math.PI) / 180);
    if (shadow) soft(g, 2.6, 'rgba(0,0,0,0.18)', () => rrect(g, -size / 2, -size / 2 + 1.6, size, size, r));
    rrect(g, -size / 2, -size / 2, size, size, r);
    g.fillStyle = service.bg;
    g.fill();
    if (service.border) {
      rrect(g, -size / 2 + 0.25, -size / 2 + 0.25, size - 0.5, size - 0.5, r - 0.25);
      g.lineWidth = 0.5;
      g.strokeStyle = 'rgba(0,0,0,0.122)';
      g.stroke();
    }
    if (service.mono) {
      const many = service.mono.length > 1;
      drawText(g, service.mono, size * (many ? 0.4 : 0.52), 700, service.fg, 0, 0, 0.5, many ? -size * 0.01 : 0);
    } else {
      if (!service.paths) service.paths = service.layers.map((layer) => [layer[0], new Path2D(layer[1])]);
      const s = (size * service.scale) / 24;
      g.scale(s, s);
      g.translate(-12, -12);
      for (const [color, path] of service.paths) {
        g.fillStyle = color;
        g.fill(path);
      }
    }
    g.restore();
  }

  // ---- La page du calendrier (lib/calendar_page.dart). Origine : son coin haut gauche.
  const TILTS = [-6, 5, -7, 6, -5, 6];

  function paintPaper(g) {
    rrect(g, 0, 0, D.cardW, D.cardH, D.cardRadius);
    g.fillStyle = PAPER;
    g.fill();
    rrect(g, 0.5, 0.5, D.cardW - 1, D.cardH - 1, D.cardRadius - 0.5);
    g.lineWidth = 1;
    g.strokeStyle = 'rgba(0,0,0,0.086)';
    g.stroke();
    for (let i = 0; i < D.rings; i++) {
      const x = D.cardW / 2 + (i - (D.rings - 1) / 2) * D.ringPitch;
      soft(g, 1.0, 'rgba(0,0,0,0.4)', () => {
        g.beginPath();
        g.ellipse(x, 10.4, 4.4, 3.2, 0, 0, Math.PI * 2);
      });
    }
  }

  function chevron(g, x, direction, pressed) {
    if (pressed) {
      g.beginPath();
      g.arc(x, D.headerY, 15.5, 0, Math.PI * 2);
      g.fillStyle = PRESSED;
      g.fill();
    }
    g.beginPath();
    g.moveTo(x - direction * 2.95, D.headerY - 6.2);
    g.lineTo(x + direction * 2.95, D.headerY);
    g.lineTo(x - direction * 2.95, D.headerY + 6.2);
    g.lineWidth = 1.9;
    g.lineCap = 'round';
    g.lineJoin = 'round';
    g.strokeStyle = pressed ? '#2a2a2c' : CHEVRON;
    g.stroke();
  }

  function badge(g, cx, cy, number, paid, isToday) {
    const text = String(number);
    const tw = textWidth(g, text, D.badgeSize, 700, 0);
    const w = paid ? tw + 16.2 : Math.max(D.badgeH + 0.5, tw + 4.6);
    const left = cx + (paid ? 0 : 4.3) - (w > 20 && !paid ? 1.5 : 0);
    const top = cy + 2.9;
    soft(g, 1.7, 'rgba(0,0,0,0.169)', () => rrect(g, left, top + 0.7, w, D.badgeH, 5.6));
    rrect(g, left, top, w, D.badgeH, 5.6);
    g.fillStyle = isToday ? INK : PAPER;
    g.fill();
    const mid = top + D.badgeH / 2;
    drawText(g, text, D.badgeSize, 700, isToday ? PAPER : INK, left + w - (paid ? 3.4 : (w - tw) / 2), mid, 1, 0);
    if (paid) {
      const x = left + 3.6;
      g.beginPath();
      g.moveTo(x, mid + 0.4);
      g.lineTo(x + 2.5, mid + 2.8);
      g.lineTo(x + 6.8, mid - 2.7);
      g.lineWidth = 1.25;
      g.lineCap = 'round';
      g.lineJoin = 'round';
      g.strokeStyle = GREEN;
      g.stroke();
    }
  }

  /** La grille d'un mois : les jours des mois voisins qui complètent les semaines, et la place de chaque case. */
  function gridOf(v) {
    const lead = weekday(new Date(v.year, v.month, 1));
    const count = new Date(v.year, v.month + 1, 0).getDate();
    const rows = Math.ceil((lead + count) / 7);
    const pitch = (D.rowPitch * 5) / rows;
    return {
      rows,
      date: (i) => new Date(v.year, v.month, 1 - lead + i),
      x: (i) => D.gridInset + D.colPitch * ((i % 7) + 0.5),
      y: (i) => D.gridTop + pitch * (Math.floor(i / 7) + 0.5),
      index: (day) => lead + day - 1,
    };
  }

  /** Où tombent les paiements d'un mois sur sa page : la case, les paiements du jour, l'inclinaison de la tuile. */
  function cells(v) {
    const grid = gridOf(v);
    const days = [];
    for (const o of v.all) {
      const last = days[days.length - 1];
      if (last && last.date.getTime() === o.date.getTime()) last.due.push(o);
      else days.push({ date: o.date, due: [o] });
    }
    return days.map((day, rank) => {
      const i = grid.index(day.date.getDate());
      return { date: day.date, due: day.due, cx: grid.x(i), cy: grid.y(i), tilt: TILTS[rank % TILTS.length] };
    });
  }

  /** Une page du calendrier. [bare] : sans les paiements, les jours seuls. */
  function paintCalendarPage(g, v, bare) {
    paintPaper(g);

    // En-tête : le mois, l'année, les deux flèches.
    const title = capital(MONTHS[v.month]);
    const width = drawText(g, title, D.headerSize, 600, INK, D.headerLeft, D.headerY, 0, -0.7);
    drawText(g, String(v.year), D.headerSize, 500, YEAR, D.headerLeft + width + 4.3, D.headerY, 0, -0.6);
    chevron(g, D.prevX, -1, false);
    chevron(g, D.nextX, 1, false);

    // Jours de la semaine, à partir du lundi.
    for (let col = 0; col < 7; col++) {
      const x = D.gridInset + D.colPitch * (col + 0.5);
      drawText(g, DAYS[col].slice(0, 3), D.weekdaysSize, 400, WEEKDAY, x, D.weekdaysY, 0.5, 0);
    }

    // La grille : les jours du mois et ceux des mois voisins qui complètent les semaines.
    const grid = gridOf(v);
    let rank = 0;
    for (let i = 0; i < grid.rows * 7; i++) {
      const date = grid.date(i);
      const cx = grid.x(i), cy = grid.y(i);
      const inMonth = date.getMonth() === v.month && date.getFullYear() === v.year;
      const due = inMonth && !bare ? v.all.filter((o) => o.date.getTime() === date.getTime()) : [];
      const isToday = date.getTime() === today.getTime();
      if (due.length) {
        // La tuile du service prélevé ce jour-là, et le numéro du jour dans une pastille.
        const tilt = TILTS[rank % TILTS.length];
        rank++;
        const ax = cx - 1.5, ay = cy - 3.0;
        if (due.length > 1) {
          paintTile(g, demo.services[due[1].sub.service], ax + 5, ay - 4, D.tileSize * 0.86, -tilt * 1.6, true);
        }
        paintTile(g, demo.services[due[0].sub.service], ax, ay, D.tileSize, tilt, true);
        badge(g, cx, cy, date.getDate(), date < today, isToday);
      } else if (isToday) {
        g.beginPath();
        g.arc(cx, cy, D.todaySize / 2, 0, Math.PI * 2);
        g.fillStyle = INK;
        g.fill();
        drawText(g, String(date.getDate()), D.daySize, 500, PAPER, cx, cy + D.dayLift, 0.5, 0.15);
      } else {
        drawText(g, String(date.getDate()), D.daySize, 500, inMonth ? INK : GREY_DAY, cx, cy + D.dayLift, 0.5, 0.15);
      }
    }
  }

  /** Les anneaux de la reliure, par-dessus le haut de la page. */
  function paintRings(g) {
    for (let i = 0; i < D.rings; i++) {
      const x = D.cardW / 2 + (i - (D.rings - 1) / 2) * D.ringPitch;
      const left = x - D.ringW / 2, height = D.ringBottom - D.ringTop;
      const metal = g.createLinearGradient(left, 0, left + D.ringW, 0);
      [[0, '#74747a'], [0.18, '#bdbdc2'], [0.4, '#ffffff'], [0.62, '#d0d0d4'], [0.86, '#9e9ea4'], [1, '#6c6c72']]
        .forEach(([stop, color]) => metal.addColorStop(stop, color));
      rrect(g, left, D.ringTop, D.ringW, height, D.ringW / 2);
      g.fillStyle = metal;
      g.fill();
      // Le bas de l'anneau s'enfonce dans le trou : il s'assombrit.
      const dip = g.createLinearGradient(0, D.ringBottom - 7, 0, D.ringBottom);
      dip.addColorStop(0, 'rgba(0,0,0,0)');
      dip.addColorStop(1, 'rgba(0,0,0,0.278)');
      g.fillStyle = dip;
      g.fill();
      g.lineWidth = 0.4;
      g.strokeStyle = 'rgba(0,0,0,0.141)';
      g.stroke();
    }
  }

  /** Sous la page du dessus : l'ombre du bloc et la tranche des pages suivantes. */
  function paintPadBase(g) {
    soft(g, 11, 'rgba(0,0,0,0.102)', () => rrect(g, 4, 32, D.cardW - 8, D.cardH - 14, D.cardRadius));
    for (let n = 2; n >= 1; n--) {
      rrect(g, 0, n * 3.45, D.cardW, D.cardH, D.cardRadius);
      g.fillStyle = PAPER;
      g.fill();
      g.lineWidth = 0.8;
      g.strokeStyle = 'rgba(0,0,0,0.18)';
      g.stroke();
    }
  }

  // ---- La page qui tourne (lib/flip.dart) : la forme de la feuille, relevée image par image sur la vidéo.
  const FLIP = 0.767; // secondes
  const RINGS_FROM = 0.335, RINGS_UNTIL = 0.575; // entre les deux, la feuille passe par-dessus la reliure
  // temps (s), décollement, angle (°), rayon, vrille (°), repli, opacité
  const KEYS = [
    [0.0, 1.0, 0.0, 0.2, 0.0, 1.0, 1.0], [0.033, 0.72, 42.0, 0.2, 3.5, 1.0, 1.0],
    [0.067, 0.62, 50.0, 0.2, 5.0, 1.0, 1.0], [0.117, 0.47, 80.0, 0.2, 5.2, 1.0, 1.0],
    [0.167, 0.385, 95.0, 0.2, 5.2, 1.0, 1.0], [0.217, 0.28, 106.5, 0.2, 5.2, 1.0, 1.0],
    [0.267, 0.2, 115.0, 0.2, 5.0, 1.0, 1.0], [0.317, 0.126, 120.0, 0.2, 5.0, 1.0, 1.0],
    [0.367, 0.05, 128.5, 0.2, 3.8, 1.0, 1.0], [0.417, 0.0, 134.0, 0.18, 3.8, 1.0, 1.0],
    [0.467, 0.0, 134.0, 0.116, 3.0, 1.0, 1.0], [0.5, 0.0, 128.0, 0.072, 2.3, 1.0, 1.0],
    [0.533, 0.0, 128.0, 0.03, 2.0, 0.837, 1.0], [0.55, 0.0, 128.0, 0.025, 2.0, 0.807, 1.0],
    [0.567, 0.0, 128.0, 0.02, 2.0, 0.771, 1.0], [0.583, 0.0, 128.0, 0.02, 1.6, 0.734, 1.0],
    [0.6, 0.0, 128.0, 0.02, 1.2, 0.68, 1.0], [0.617, 0.0, 128.0, 0.02, 0.8, 0.623, 1.0],
    [0.633, 0.0, 128.0, 0.02, 0.4, 0.541, 1.0], [0.65, 0.0, 128.0, 0.02, 0.2, 0.449, 1.0],
    [0.667, 0.0, 128.0, 0.02, 0.0, 0.368, 1.0], [0.683, 0.0, 128.0, 0.02, 0.0, 0.286, 1.0],
    [0.7, 0.0, 128.0, 0.02, 0.0, 0.186, 1.0], [0.717, 0.0, 128.0, 0.02, 0.0, 0.119, 1.0],
    [0.733, 0.0, 128.0, 0.02, 0.0, 0.05, 0.85], [0.75, 0.0, 128.0, 0.02, 0.0, 0.016, 0.45],
    [0.767, 0.0, 128.0, 0.02, 0.0, 0.0, 0.0],
  ];

  function poseAt(t) {
    let a = KEYS[0], b = KEYS[0], u = 0;
    if (t >= KEYS[KEYS.length - 1][0]) {
      a = b = KEYS[KEYS.length - 1];
    } else if (t > 0) {
      for (let i = 1; i < KEYS.length; i++) {
        if (t <= KEYS[i][0]) {
          a = KEYS[i - 1];
          b = KEYS[i];
          u = (t - a[0]) / (b[0] - a[0]);
          break;
        }
      }
    }
    const mix = (n) => a[n] + (b[n] - a[n]) * u;
    return { lift: mix(1), angle: mix(2), radius: mix(3), twist: mix(4), fold: mix(5), alpha: mix(6) };
  }

  const CAMERA = 14; // distance de l'œil, en hauteurs de page
  const STRIPS = 96;

  /** Dessine la feuille en train de tourner, origine au coin haut gauche de la page au repos. */
  function paintFlip(g, front, back, t) {
    const pose = poseAt(t);
    if (pose.alpha <= 0) return;
    const length = D.cardH, width = D.cardW;
    const lift = pose.lift * length;
    const radius = Math.max(1, pose.radius * length);
    const angle = (pose.angle * Math.PI) / 180;
    const arc = radius * angle;
    const camera = CAMERA * length;

    // Le long de la feuille : à plat jusqu'au décollement, puis un arc, puis tout droit.
    const at = (s) => {
      if (s <= lift) return { s, y: s, z: 0, angle: 0 };
      if (s - lift <= arc) {
        const th = (s - lift) / radius;
        return { s, y: lift + radius * Math.sin(th), z: radius * (1 - Math.cos(th)), angle: th };
      }
      const rest = s - lift - arc;
      return {
        s,
        y: lift + radius * Math.sin(angle) + rest * Math.cos(angle),
        z: radius * (1 - Math.cos(angle)) + rest * Math.sin(angle),
        angle,
      };
    };

    // Le profil, de la reliure au bord libre, avec une rangée exactement là où la feuille se retourne.
    const turn = angle > Math.PI / 2 ? lift + (radius * Math.PI) / 2 : Infinity;
    const stops = [];
    for (let i = 0; i <= STRIPS; i++) stops.push((length * i) / STRIPS);
    stops.push(length + M * 0.6);
    if (turn < length) stops.push(turn);
    stops.sort((a, b) => a - b);
    const rows = stops.map(at);
    let zMax = 1e-6, silhouette = -Infinity;
    for (const row of rows) {
      row.y *= pose.fold;
      row.z *= pose.fold;
      zMax = Math.max(zMax, row.z);
      silhouette = Math.max(silhouette, row.y);
    }

    // L'ombre de la feuille sur la page du dessous, juste sous le pli.
    if (lift < length - 0.01) {
      const overhang = clamp(silhouette / (0.18 * length), 0, 1);
      const strength =
        Math.min(1, zMax / (0.12 * length)) * pose.alpha * (0.6 + 0.4 * overhang) * clamp(pose.fold / 0.5, 0, 1);
      const reach = 14 + 48 * overhang;
      const y = silhouette * (camera / (camera - radius));
      g.save();
      rrect(g, 0, 0, width, length, D.cardRadius);
      g.clip();
      const shade = g.createLinearGradient(0, y - 4, 0, y + reach);
      shade.addColorStop(0, 'rgba(0,0,0,' + 0.2 * strength + ')');
      shade.addColorStop(0.35, 'rgba(0,0,0,' + 0.12 * strength + ')');
      shade.addColorStop(0.7, 'rgba(0,0,0,' + 0.04 * strength + ')');
      shade.addColorStop(1, 'rgba(0,0,0,0)');
      g.fillStyle = shade;
      g.fillRect(0, Math.max(0, y - 4), width, reach + 8);
      g.restore();
    }

    const twist = Math.tan((pose.twist * Math.PI) / 180) * (zMax > 0.02 * length ? 1 : zMax / (0.02 * length));
    const px = front.image.width / (width + M * 2); // pixels de l'image par point

    // Des bandes, dans l'ordre : le long de la feuille on s'approche de l'œil, ce qui est devant recouvre donc
    // ce qui est derrière. Chaque bande est un morceau de l'image, posé par une transformation ; son
    // assombrissement est la même bande, en noir, par-dessus. Là où la feuille est vue par la tranche, plusieurs
    // rangées tiennent dans un pixel : elles sont réunies en une seule bande, sans quoi on verrait au travers.
    const strip = (part, sheet, shadeOf, last) => {
      if (part.length < 2) return;
      const wide = sheet.image.width, tall = sheet.image.height;
      const points = part.map((row) => {
        const scale = camera / (camera - row.z);
        const lean = twist * Math.pow(Math.min(1, row.z / zMax), 0.8);
        const half = (width / 2 + M) * scale;
        return {
          lx: width / 2 - half, ly: row.y * scale + lean * half,
          rx: width / 2 + half, ry: row.y * scale - lean * half,
          my: row.y * scale, v: (row.s + M) * px, dark: 1 - shadeOf(row),
        };
      });
      let i = 0;
      while (i < points.length - 1) {
        const a = points[i];
        let j = i + 1;
        while (j < points.length - 1 && Math.abs(points[j].my - a.my) * px < 2) j++;
        const b = points[j];
        i = j;
        const dv = b.v - a.v;
        if (dv <= 0) continue;
        const xx = (a.rx - a.lx) / wide, xy = (a.ry - a.ly) / wide;
        const yx = ((b.lx + b.rx) / 2 - (a.lx + a.rx) / 2) / dv;
        const yy = ((b.ly + b.ry) / 2 - (a.ly + a.ry) / 2) / dv;
        // Chaque bande déborde d'un petit pixel sur la suivante, qui la recouvre : pas de jour entre deux
        // bandes. La dernière ne déborde pas quand rien ne vient la recouvrir.
        const over = j === points.length - 1 && last ? 0 : Math.min(8, 0.8 / Math.max(1e-6, Math.hypot(yx, yy) * px));
        const h = Math.min(dv + over, tall - a.v);
        if (h <= 0) continue;
        g.save();
        g.transform(xx, xy, yx, yy, a.lx - yx * a.v, a.ly - yy * a.v);
        g.globalAlpha = pose.alpha;
        g.drawImage(sheet.image, 0, a.v, wide, h, 0, a.v, wide, h);
        const dark = ((a.dark + b.dark) / 2) * pose.alpha;
        if (dark > 0.004) {
          g.globalAlpha = dark;
          g.drawImage(sheet.dark, 0, a.v, wide, h, 0, a.v, wide, h);
        }
        g.restore();
      }
    };

    // Le devant : la page, un peu assombrie là où elle se cambre.
    strip(rows.filter((row) => row.s <= turn), front, (row) => {
      const bend = Math.min(1, row.angle / (Math.PI / 2));
      return 1 - 0.1 * bend * bend;
    }, turn < length);
    // Le dos : du papier nu, assombri près du pli et le long du bord libre.
    if (turn < length) {
      const endY = at(length).y * pose.fold;
      const collapse = clamp((1 - pose.fold) / 0.4, 0, 1);
      const crease = 0.215 * clamp((pose.fold - 0.4) / 0.4, 0, 1);
      const edge = 0.08 + 0.04 * collapse;
      const reach = 8 + 16 * collapse;
      strip(rows.filter((row) => row.s >= turn), back, (row) => {
        const fromCrease = Math.max(0, silhouette - row.y);
        const fromEdge = Math.max(0, row.y - endY);
        return 1 - crease * Math.exp(-fromCrease / 46) - edge * Math.exp(-fromEdge / reach);
      }, false);
    }
  }

  // ---- Les images des feuilles : une page est dessinée une fois, puis posée ou déformée.
  let k = 1; // pixels de l'image par point de l'écran
  let px = PAGE_X, py = PAGE_Y; // l'origine de la page, calée sur un pixel entier
  const sheets = new Map();
  let paperSheet = null;

  function makeSheet(paint, scale) {
    const image = document.createElement('canvas');
    image.width = Math.ceil((D.cardW + M * 2) * scale);
    image.height = Math.ceil((D.cardH + M * 2) * scale);
    const g = image.getContext('2d');
    g.scale(scale, scale);
    g.translate(M, M);
    paint(g);
    // La même feuille en noir : posée par-dessus, plus ou moins transparente, elle l'assombrit.
    const dark = document.createElement('canvas');
    dark.width = image.width;
    dark.height = image.height;
    const d = dark.getContext('2d');
    d.drawImage(image, 0, 0);
    d.globalCompositeOperation = 'source-in';
    d.fillStyle = '#000';
    d.fillRect(0, 0, dark.width, dark.height);
    return { image, dark };
  }

  function sheetFor(offset) {
    let sheet = sheets.get(offset);
    if (!sheet) {
      const v = view(offset);
      sheet = makeSheet((g) => paintCalendarPage(g, v), k);
      sheets.set(offset, sheet);
    }
    return sheet;
  }

  function paper() {
    if (!paperSheet) paperSheet = makeSheet(paintPaper, k);
    return paperSheet;
  }

  function putSheet(sheet) {
    ctx.drawImage(sheet.image, -M, -M, sheet.image.width / k, sheet.image.height / k);
  }

  // ---- Le montant dont les chiffres défilent (lib/rolling_amount.dart), et sa légende.
  const EACH = 0.35, STAGGER = 0.047, PITCH = 1.143, AMOUNT = 46;

  /** Une courbe de Bézier d'animation (x1, y1, x2, y2), comme en CSS. */
  function bezier(x1, y1, x2, y2) {
    const f = (a, b, s) => 3 * a * s * (1 - s) * (1 - s) + 3 * b * s * s * (1 - s) + s * s * s;
    return (x) => {
      if (x <= 0) return 0;
      if (x >= 1) return 1;
      let lo = 0, hi = 1;
      for (let i = 0; i < 24; i++) {
        const mid = (lo + hi) / 2;
        if (f(x1, x2, mid) < x) lo = mid;
        else hi = mid;
      }
      return f(y1, y2, (lo + hi) / 2);
    };
  }
  const rollEase = bezier(0.4, 0, 0.55, 1);
  const easeInOut = bezier(0.42, 0, 0.58, 1);
  const easeOut = bezier(0, 0, 0.58, 1);

  function glyphs(g, text) {
    setFont(g, AMOUNT, 600, -0.4);
    const chars = Array.from(text);
    const left = [];
    let before = '';
    for (const ch of chars) {
      left.push(g.measureText(before).width);
      before += ch;
    }
    return { chars, left, width: g.measureText(text).width - (SPACED ? -0.4 : 0) };
  }

  /** Met en regard les signes de deux montants : le symbole de monnaie par la gauche, le reste par la droite. */
  function slotsOf(a, b) {
    const digit = (c) => c >= '0' && c <= '9';
    let lead = 0;
    while (lead < a.length && lead < b.length && a[lead] === b[lead] && !digit(a[lead])) lead++;
    const slots = [];
    for (let i = 0; i < lead; i++) slots.push({ a: i, b: i, changes: false });
    const restA = a.length - lead, restB = b.length - lead;
    const count = Math.max(restA, restB);
    for (let n = 0; n < count; n++) {
      const ia = n - (count - restA), ib = n - (count - restB);
      const sa = ia >= 0 ? lead + ia : null, sb = ib >= 0 ? lead + ib : null;
      slots.push({ a: sa, b: sb, changes: sa === null || sb === null || a[sa] !== b[sb] });
    }
    return slots;
  }

  let layer = null; // la fenêtre aux bords fondus derrière laquelle passent les chiffres

  /**
   * Dessine un montant dont les chiffres défilent de [from] vers [to] ; rend vrai tant qu'il bouge.
   * (cx, cy) : le milieu du montant, à mi-hauteur de ses chiffres. [limit] : la largeur à ne pas dépasser.
   */
  function paintRolling(g, from, to, elapsed, cx, cy, limit) {
    const a = glyphs(g, from), b = glyphs(g, to);
    const slots = slotsOf(a.chars, b.chars);
    const changing = slots.filter((slot) => slot.changes).length;
    const seconds = EACH + STAGGER * Math.max(0, changing - 1);
    const rolling = changing > 0 && elapsed < seconds;
    const width = Math.max(a.width, b.width);
    const fit = width > limit ? limit / width : 1;
    const baseline = cy + (AMOUNT * CAP * fit) / 2;
    const bx = (width - b.width) / 2, ax = (width - a.width) / 2;
    const matrix = g.getTransform();

    const place = (target) => {
      target.translate(cx, baseline);
      target.scale(fit, fit);
      target.translate(-width / 2, 0);
      setFont(target, AMOUNT, 600, -0.4);
      target.fillStyle = INK;
      target.textAlign = 'left';
      target.textBaseline = 'alphabetic';
    };

    g.save();
    place(g);
    if (!rolling) {
      for (let i = 0; i < b.chars.length; i++) g.fillText(b.chars[i], bx + b.left[i], 0);
      g.restore();
      return false;
    }
    // La largeur passe de l'ancien montant au nouveau : les signes qui restent glissent à leur place.
    const slide = easeInOut(elapsed / seconds);
    const spot = (slot) => {
      const xa = slot.a !== null ? ax + a.left[slot.a] : bx + b.left[slot.b];
      const xb = slot.b !== null ? bx + b.left[slot.b] : ax + a.left[slot.a];
      return xa + (xb - xa) * slide;
    };
    for (const slot of slots) if (!slot.changes) g.fillText(b.chars[slot.b], spot(slot), 0);
    g.restore();

    if (!layer) layer = document.createElement('canvas');
    if (layer.width !== g.canvas.width || layer.height !== g.canvas.height) {
      layer.width = g.canvas.width;
      layer.height = g.canvas.height;
    }
    const l = layer.getContext('2d');
    l.setTransform(1, 0, 0, 1, 0, 0);
    l.globalCompositeOperation = 'source-over';
    l.clearRect(0, 0, layer.width, layer.height);
    l.setTransform(matrix.a, matrix.b, matrix.c, matrix.d, matrix.e, matrix.f);
    place(l);
    const travel = AMOUNT * PITCH;
    let order = 0;
    for (const slot of slots) {
      if (!slot.changes) continue;
      const moved = rollEase(clamp((elapsed - order * STAGGER) / EACH, 0, 1)) * travel;
      order++;
      const x = spot(slot);
      if (slot.a !== null) l.fillText(a.chars[slot.a], x, -moved);
      if (slot.b !== null) l.fillText(b.chars[slot.b], x, travel - moved);
    }
    // La fenêtre : opaque sur la hauteur d'un chiffre, fondue au-dessus et au-dessous.
    const fade = l.createLinearGradient(0, -1.023 * AMOUNT, 0, 0.239 * AMOUNT);
    fade.addColorStop(0, 'rgba(0,0,0,0)');
    fade.addColorStop(0.168, '#000');
    fade.addColorStop(0.821, '#000');
    fade.addColorStop(1, 'rgba(0,0,0,0)');
    l.globalCompositeOperation = 'destination-in';
    l.fillStyle = fade;
    l.fillRect(-4000, -4 * AMOUNT, 8000 + width, 8 * AMOUNT);
    g.save();
    g.setTransform(1, 0, 0, 1, 0, 0);
    g.drawImage(layer, 0, 0);
    g.restore();
    return true;
  }

  /** La légende sous le montant : l'ancienne s'efface, puis la nouvelle apparaît. Rend vrai tant qu'elle change. */
  function paintCaption(g, from, to, elapsed, cx, cy) {
    const u = elapsed / 0.354;
    const caption = (text, alpha) => {
      if (alpha <= 0) return;
      const before = g.globalAlpha;
      g.globalAlpha = before * alpha;
      drawText(g, text, 14.3, 500, CAPTION, cx, cy, 0.5, -0.4);
      g.globalAlpha = before;
    };
    if (u >= 1 || from === to) {
      caption(to, 1);
      return false;
    }
    caption(from, clamp((1 - u - 0.448) / (0.753 - 0.448), 0, 1));
    caption(to, easeOut(clamp((u - 0.621) / 0.379, 0, 1)));
    return true;
  }

  // ---- Les premiers paiements de la liste.
  function paintListTitle(g, v, alpha) {
    if (alpha <= 0) return;
    const before = g.globalAlpha;
    g.globalAlpha = before * alpha;
    drawText(g, v.title, 18.75, 600, INK, 26.9, LIST_Y, 0, -0.7);
    if (!v.list.length) drawText(g, v.empty, 14, 500, CAPTION, 26.9, LIST_Y + 42, 0, -0.2);
    g.globalAlpha = before;
  }

  /** Une ligne de la liste : la tuile, le nom et le jour, le prix. */
  function paintListRow(g, o, i, alpha) {
    if (alpha <= 0) return;
    const before = g.globalAlpha;
    g.globalAlpha = before * alpha;
    const cy = LIST_Y + 45 + i * D.rowH;
    paintTile(g, demo.services[o.sub.service], 26 + D.listTile / 2, cy + 0.9, D.listTile, 0, false);
    drawText(g, o.sub.name, 14, 600, INK, 67.2, cy - 5.8, 0, -0.15);
    drawText(g, dueLine(o.date), 11.3, 500, CAPTION, 67.2, cy + 9.6, 0, -0.2);
    drawText(g, money(o.sub.cents), 14.1, 600, INK, SW - 25.1, cy, 1, -0.1);
    g.globalAlpha = before;
  }

  function paintList(g, v, alpha) {
    paintListTitle(g, v, alpha);
    v.list.slice(0, ROWS).forEach((o, i) => paintListRow(g, o, i, alpha));
  }

  /** L'ancienne liste s'efface sous la nouvelle ; rend vrai tant qu'elles se croisent. */
  function paintLists(now) {
    const u = (now - head.start) / 360;
    if (u >= 1 || head.from.offset === head.to.offset) {
      paintList(ctx, head.to, 1);
      return false;
    }
    paintList(ctx, head.from, 1 - clamp(u / 0.55, 0, 1));
    paintList(ctx, head.to, clamp((u - 0.45) / 0.55, 0, 1));
    return true;
  }

  // Ce qui précède dessine ; la vidéo de présentation (promo/) s'en sert aussi.
  window.SubflipKit = {
    D, SW, SH, M, TOP, HEAD, PAGE_X, PAGE_Y, LIST_Y, ROWS, FLIP, RINGS_FROM, RINGS_UNTIL, INK, CAPTION, FAMILY,
    services: demo.services, today, view, money, cells, bezier, clamp, setFont, textWidth, drawText, rrect, soft,
    paintTile, badge, paintPaper, paintCalendarPage, paintRings, paintPadBase, paintFlip, makeSheet,
    paintRolling, paintCaption, paintListTitle, paintListRow,
  };

  // ---- Le calendrier de l'accueil.
  const stage = document.querySelector('[data-subflip]');
  if (!stage) return;
  const canvas = stage.querySelector('canvas');
  const ctx = canvas.getContext('2d');
  if (!ctx) return;

  let head = { from: view(0), to: view(0), start: -1e9 };

  /** Dessine le montant et sa légende ; rend vrai tant qu'ils bougent. */
  function paintHead(now) {
    const elapsed = (now - head.start) / 1000;
    const rolling = paintRolling(ctx, head.from.amount, head.to.amount, elapsed, SW / 2, TOP + 45.6, SW - 48);
    const fading = paintCaption(ctx, head.from.caption, head.to.caption, elapsed, SW / 2, TOP + 86.6);
    return rolling || fading;
  }

  // ---- L'état : le mois affiché, la page en train de tourner.
  let cur = 0; // le mois affiché, compté depuis celui d'aujourd'hui
  let flip = null; // { forward, sheet, under, start }
  let forced = null; // une image fixe d'une page qui tourne, pour les captures
  let pending = 0;
  let pressed = 0;
  let frame = 0;
  let ready = false;

  function draw(now) {
    ctx.setTransform(k, 0, 0, k, 0, 0);
    ctx.clearRect(0, 0, SW, SH);
    let busy = paintHead(now);
    busy = paintLists(now) || busy;

    ctx.save();
    ctx.translate(px, py);
    paintPadBase(ctx);
    const turning = forced || flip;
    if (!turning) {
      putSheet(sheetFor(cur));
      if (pressed) chevron(ctx, pressed < 0 ? D.prevX : D.nextX, pressed, true);
      paintRings(ctx);
    } else {
      // Vers l'avant le temps avance ; vers l'arrière, la même feuille refait le chemin à l'envers.
      let t, done = false;
      if (forced) {
        t = forced.t;
      } else {
        const progress = clamp((now - flip.start) / (FLIP * 1000), 0, 1);
        t = (flip.forward ? progress : 1 - progress) * FLIP;
        done = progress >= 1;
      }
      putSheet(sheetFor(turning.under));
      const ringsInFront = t < RINGS_FROM || t >= RINGS_UNTIL;
      if (!ringsInFront) paintRings(ctx);
      paintFlip(ctx, sheetFor(turning.sheet), paper(), t);
      if (ringsInFront) paintRings(ctx);
      if (!forced) {
        if (done) {
          cur = flip.forward ? flip.under : flip.sheet;
          flip = null;
          for (const offset of Array.from(sheets.keys())) if (Math.abs(offset - cur) > 2) sheets.delete(offset);
        } else {
          busy = true;
        }
      }
    }
    ctx.restore();
    return busy;
  }

  function tick(now) {
    frame = 0;
    const busy = draw(now);
    if (!flip && pending) {
      const direction = pending;
      pending = 0;
      turn(direction);
    } else if (busy) {
      redraw();
    }
  }

  function redraw() {
    if (ready && !frame) frame = requestAnimationFrame(tick);
  }

  /** Tourne la page : 1 vers le mois suivant, -1 vers le précédent. */
  function turn(direction) {
    if (!ready) return;
    if (flip) {
      pending = direction;
      return;
    }
    const target = cur + direction;
    const now = performance.now();
    if (reduced) {
      cur = target;
      head = { from: view(target), to: view(target), start: -1e9 };
    } else {
      flip = direction > 0
        ? { forward: true, sheet: cur, under: target, start: now }
        : { forward: false, sheet: target, under: cur, start: now };
      head = { from: head.to, to: view(target), start: now };
    }
    redraw();
  }

  // ---- La taille : l'image suit la largeur de son cadre et la finesse de l'écran.
  function resize() {
    const width = stage.clientWidth;
    if (!width) return;
    const scale = (width / SW) * Math.min(window.devicePixelRatio || 1, 3);
    const wide = Math.round(SW * scale), tall = Math.round(SH * scale);
    if (canvas.width === wide && canvas.height === tall && Math.abs(scale - k) < 1e-6) return;
    k = scale;
    canvas.width = wide;
    canvas.height = tall;
    px = Math.round((PAGE_X - M) * k) / k + M;
    py = Math.round((PAGE_Y - M) * k) / k + M;
    sheets.clear();
    paperSheet = null;
    redraw();
  }

  // ---- Les pages tournent toutes seules, entre ce mois-ci et les deux suivants, tant qu'on ne touche à rien.
  let timer = 0, visible = true, holdUntil = 0, heading = 1;

  function schedule(delay) {
    clearTimeout(timer);
    if (reduced || still) return;
    timer = setTimeout(auto, delay);
  }

  function auto() {
    const wait = holdUntil - performance.now();
    if (document.hidden || !visible) return schedule(1200);
    if (wait > 0) return schedule(wait);
    if (!flip && !forced) {
      if (cur >= 2) heading = -1;
      else if (cur <= 0) heading = 1;
      turn(heading);
    }
    schedule(2900);
  }

  function byHand(direction) {
    holdUntil = performance.now() + 9000;
    turn(direction);
  }

  // ---- Les flèches, le balayage.
  for (const button of stage.querySelectorAll('button[data-turn]')) {
    const direction = +button.dataset.turn;
    button.style.left = ((PAGE_X + (direction < 0 ? D.prevX : D.nextX)) / SW) * 100 + '%';
    button.style.top = ((PAGE_Y + D.headerY) / SH) * 100 + '%';
    button.addEventListener('click', () => byHand(direction));
    const press = (value) => () => {
      pressed = value;
      redraw();
    };
    button.addEventListener('pointerdown', press(direction));
    for (const name of ['pointerup', 'pointerleave', 'pointercancel', 'blur']) button.addEventListener(name, press(0));
  }

  let swipe = null;
  stage.addEventListener('pointerdown', (event) => {
    swipe = event.target === canvas ? { x: event.clientX, y: event.clientY } : null;
  });
  stage.addEventListener('pointerup', (event) => {
    if (!swipe) return;
    const dx = event.clientX - swipe.x, dy = event.clientY - swipe.y;
    swipe = null;
    if (Math.abs(dx) > 36 && Math.abs(dx) > Math.abs(dy) * 1.2) byHand(dx < 0 ? 1 : -1);
  });
  stage.addEventListener('pointercancel', () => {
    swipe = null;
  });

  // ---- Le widget de la section Subflip Pro : les vrais chiffres du jour.
  function fillWidget() {
    const widget = document.querySelector('[data-subflip-widget]');
    if (!widget) return;
    const amount = widget.querySelector('.w-amount');
    if (amount) amount.textContent = view(0).amount;
    const next = [];
    for (let offset = 0; offset < 4 && next.length < 3; offset++) {
      for (const o of view(offset).all) if (o.date >= today && next.length < 3) next.push(o);
    }
    const ratio = Math.min(window.devicePixelRatio || 1, 3);
    widget.querySelectorAll('.w-rows li').forEach((item, i) => {
      const o = next[i];
      if (!o) return;
      item.querySelector('.w-name').textContent = o.sub.name;
      item.querySelector('.w-when').textContent = dayShort(o.date);
      item.querySelector('.w-price').textContent = money(o.sub.cents);
      const tile = item.querySelector('.w-tile');
      const image = document.createElement('canvas');
      image.width = image.height = Math.round(28 * ratio);
      const g = image.getContext('2d');
      g.scale(ratio, ratio);
      paintTile(g, demo.services[o.sub.service], 14, 14, 28, 0, false);
      tile.textContent = '';
      tile.appendChild(image);
      tile.classList.add('drawn');
    });
  }

  // ---- Le départ, une fois la police prête.
  function start() {
    if (ready) return;
    ready = true;
    resize();
    redraw();
    fillWidget();
    stage.classList.add('ready');
    if (window.ResizeObserver) new ResizeObserver(resize).observe(stage);
    else window.addEventListener('resize', resize);
    if (window.IntersectionObserver) {
      new IntersectionObserver((entries) => {
        visible = entries[entries.length - 1].intersectionRatio >= 0.35;
      }, { threshold: [0, 0.35, 1] }).observe(stage);
    }
    schedule(2200);
  }

  const fonts = document.fonts;
  if (fonts && fonts.load) {
    Promise.all([400, 500, 600, 700].map((weight) => fonts.load(weight + ' 16px Inter'))).then(start, start);
    setTimeout(start, 2500);
    // Une police arrivée après coup : les pages sont redessinées avec elle.
    if (fonts.addEventListener) {
      fonts.addEventListener('loadingdone', () => {
        if (!ready) return;
        sheets.clear();
        paperSheet = null;
        redraw();
      });
    }
  } else {
    start();
  }

  // Pour les captures : une image fixe d'une page qui tourne, à un instant donné.
  window.subflipCalendar = {
    turn,
    freeze(direction, seconds) {
      forced = direction ? (direction > 0
        ? { sheet: cur, under: cur + 1, t: seconds }
        : { sheet: cur - 1, under: cur, t: seconds }) : null;
      redraw();
    },
  };
})();
