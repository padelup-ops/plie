/* Subflip — l'app redessinée pour le navigateur : les pièces, le mois sur ses fils, l'année, le montant qui
 * défile, le tas de pièces, le cadran d'un abonnement.
 *
 * Les mesures et les mouvements viennent de l'app : lib/design.dart, coin.dart, threads.dart, month_tab.dart,
 * amount.dart, pile.dart, detail_page.dart. Ce fichier ne fait que dessiner, en points d'un écran de 393 de
 * large ; site.js en fait l'accueil du site, promo/promo.js la vidéo de présentation. Les abonnements d'exemple
 * viennent de demo.js, écrit par tools/site.py.
 *
 * Dans l'adresse : ?date=2026-12-14 fixe le jour montré.
 */
(function () {
  'use strict';

  const demo = window.SUBFLIP_DEMO;
  if (!demo) return;
  const fr = (document.documentElement.lang || 'en').slice(0, 2) === 'fr';
  const query = new URLSearchParams(location.search);

  // ---- Les couleurs de l'app, en clair et en sombre.
  const LIGHT = {
    dark: false, paper: '#ffffff', ink: '#0a0a0b', grey: '#8c8c91', caption: '#6a6a6f', greyLight: '#c9c9cc',
    thread: '#e1e1e3', line: '#e6e6e8', icon: '#55555a', green: '#0a7a55',
  };
  const DARK = {
    dark: true, paper: '#08080a', ink: '#fafafa', grey: '#85858b', caption: '#a2a2a8', greyLight: '#3c3c41',
    thread: '#2b2b2f', line: '#232327', icon: '#b4b4ba', green: '#34d399',
  };
  const CAP = 0.727; // la hauteur des capitales d'Inter, en part de la taille du texte
  const FAMILY = 'Inter, system-ui, -apple-system, "Segoe UI", Roboto, sans-serif';
  const SW = 393, MARGIN = 21;

  // ---- Les nombres et les courbes.
  const clamp = (x, a, b) => Math.min(b, Math.max(a, x));
  const clamp01 = (x) => clamp(x, 0, 1);
  const lerp = (a, b, u) => a + (b - a) * u;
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
  const ease = {
    inOut: bezier(0.42, 0, 0.58, 1), out: bezier(0, 0, 0.58, 1),
    inOutCubic: (u) => (u < 0.5 ? 4 * u * u * u : 1 - Math.pow(-2 * u + 2, 3) / 2),
    outCubic: (u) => 1 - Math.pow(1 - u, 3), inCubic: (u) => u * u * u,
    outExpo: (u) => (u >= 1 ? 1 : 1 - Math.pow(2, -10 * u)),
    outBack: (u) => 1 + 2.70158 * Math.pow(u - 1, 3) + 1.70158 * Math.pow(u - 1, 2),
  };

  const rgb = (hex) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16));
  const hex = (c) => '#' + c.map((v) => Math.round(v).toString(16).padStart(2, '0')).join('');
  const mix = (a, b, u) => {
    const x = rgb(a), y = rgb(b);
    return hex(x.map((v, i) => lerp(v, y[i], u)));
  };
  const luminance = (color) => {
    const [r, g, b] = rgb(color).map((v) => {
      const c = v / 255;
      return c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
    });
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
  };
  const onColor = (color) => (luminance(color) > 0.48 ? '#111113' : '#ffffff');

  // ---- Les dates et les mots.
  const MONTHS = fr
    ? ['Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin', 'Juillet', 'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre']
    : ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  const SHORT = fr
    ? ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.']
    : ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  const INITIALS = fr ? 'LMMJVSD' : 'MTWTFSS';
  const DAYS = fr ? ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'] : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const weekday = (date) => (date.getDay() + 6) % 7; // 0 = lundi
  const daysIn = (year, month) => new Date(year, month + 1, 0).getDate();
  const daysBetween = (a, b) => Math.round((a - b) / 86400000);
  const dayMonth = (date) => (fr ? date.getDate() + ' ' + SHORT[date.getMonth()] : SHORT[date.getMonth()] + ' ' + date.getDate());

  let today = new Date();
  today = new Date(today.getFullYear(), today.getMonth(), today.getDate());
  const asked = /^(\d{4})-(\d{2})-(\d{2})$/.exec(query.get('date') || '');
  if (asked) today = new Date(+asked[1], +asked[2] - 1, +asked[3]);
  const thisMonth = today.getFullYear() * 12 + today.getMonth();

  function inDays(date) {
    const n = daysBetween(date, today);
    if (n === 0) return fr ? 'aujourd’hui' : 'today';
    if (n === 1) return fr ? 'demain' : 'tomorrow';
    if (n === -1) return fr ? 'hier' : 'yesterday';
    if (n < 0) return fr ? 'il y a ' + -n + ' jours' : -n + ' days ago';
    return fr ? 'dans ' + n + ' jours' : 'in ' + n + ' days';
  }
  /** « Mon, Dec 28 » ou « lun. 28 déc. » : un jour en peu de place, dans le widget. */
  function dayShort(date) {
    const n = daysBetween(date, today);
    if (n === 0) return fr ? 'Aujourd’hui' : 'Today';
    if (n === 1) return fr ? 'Demain' : 'Tomorrow';
    return DAYS[weekday(date)] + (fr ? ' ' : ', ') + dayMonth(date);
  }

  // ---- L'argent.
  const format = new Intl.NumberFormat(fr ? 'fr-FR' : 'en-US', { style: 'currency', currency: fr ? 'EUR' : 'USD' });
  const money = (cents) => format.format(cents / 100);
  /** Le montant en morceaux : la partie entière avec ses séparateurs, les centimes, le signe et sa place. */
  function parts(cents) {
    const all = format.formatToParts(cents / 100);
    const pick = (...types) => all.filter((p) => types.includes(p.type)).map((p) => p.value).join('');
    return { whole: pick('integer', 'group'), fraction: pick('fraction'), point: pick('decimal'), symbol: pick('currency') };
  }
  const symbolFirst = format.formatToParts(1)[0].type === 'currency';
  /** Le même montant sans les centimes quand ils sont nuls. */
  const brief = (cents) => {
    const p = parts(cents);
    return /[1-9]/.test(p.fraction) ? money(cents) : money(cents).replace(p.point + p.fraction, '');
  };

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
  function drawText(g, text, size, weight, color, x, y, ax, spacing, alpha) {
    const width = textWidth(g, text, size, weight, spacing);
    if (alpha != null && alpha <= 0) return width;
    const before = g.globalAlpha;
    if (alpha != null) g.globalAlpha = before * Math.min(1, alpha);
    g.fillStyle = color;
    g.textAlign = 'left';
    g.textBaseline = 'alphabetic';
    g.fillText(text, x - width * (ax == null ? 0.5 : ax), y + (size * CAP) / 2);
    g.globalAlpha = before;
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
  function disc(g, x, y, r, color, alpha) {
    if (r <= 0 || alpha <= 0) return;
    const before = g.globalAlpha;
    if (alpha != null) g.globalAlpha = before * alpha;
    g.beginPath();
    g.arc(x, y, r, 0, Math.PI * 2);
    g.fillStyle = color;
    g.fill();
    g.globalAlpha = before;
  }
  function line(g, x1, x2, y, width, color, alpha) {
    if (x2 <= x1 || alpha <= 0) return;
    const before = g.globalAlpha;
    if (alpha != null) g.globalAlpha = before * alpha;
    g.beginPath();
    g.moveTo(x1, y);
    g.lineTo(x2, y);
    g.lineCap = 'butt';
    g.lineWidth = width;
    g.strokeStyle = color;
    g.stroke();
    g.globalAlpha = before;
  }

  // ---- Les pièces (lib/coin.dart).
  function vivid(color) {
    const [r, g, b] = rgb(color), most = Math.max(r, g, b), least = Math.min(r, g, b);
    return most > 0 && (most - least) / most > 0.28 && most / 255 > 0.25;
  }
  /** L'apparence d'un service en pièce : son disque prend la couleur de la marque, ou une teinte très pâle du logo. */
  function lookOf(service) {
    if (service.look) return service.look;
    const colors = (service.layers || []).map((layer) => layer[0]).concat(service.fg);
    const hue = vivid(service.bg) ? null : colors.find(vivid);
    const brand = vivid(service.bg) ? service.bg : hue || (luminance(service.bg) > 0.5 ? '#111113' : service.bg);
    return (service.look = { service, disc: hue ? mix('#ffffff', hue, 0.12) : service.bg, brand });
  }
  /** La couleur de la marque, lisible sur le fond de l'écran. */
  function dotOf(look, dark) {
    const l = luminance(look.brand);
    if (dark && l < 0.02) return '#f4f4f5';
    return !dark && l > 0.85 ? '#111113' : look.brand;
  }

  /** Le logo seul (ou les lettres), centré sur l'origine, comme sur une tuile de côté [size]. */
  function paintLogo(g, service, size) {
    if (service.mono) {
      const many = service.mono.length > 1;
      drawText(g, service.mono, size * (many ? 0.4 : 0.52), 700, service.fg, 0, 0, 0.5, many ? -size * 0.01 : 0);
      return;
    }
    if (!service.paths) service.paths = service.layers.map((layer) => [layer[0], new Path2D(layer[1])]);
    const s = (size * service.scale) / 24;
    g.save();
    g.scale(s, s);
    g.translate(-12, -12);
    for (const [color, path] of service.paths) {
      g.fillStyle = color;
      g.fill(path);
    }
    g.restore();
  }

  function face(g, look, r, dark) {
    const color = dark && luminance(look.disc) < 0.012 ? '#2b2b30' : look.disc;
    disc(g, 0, 0, r, color);
    const before = g.globalAlpha;
    g.globalAlpha = before * 0.55;
    g.beginPath();
    g.arc(0, 0, Math.max(0.1, r - 0.4), 0, Math.PI * 2);
    g.lineWidth = Math.max(0.6, r * 0.018);
    g.strokeStyle = mix(color, look.brand, 0.35);
    g.stroke();
    g.globalAlpha = before;
    paintLogo(g, look.service, r * 1.42);
    return color;
  }

  // Une pièce à demi effacée s'efface d'un bloc : on la dessine à part, puis on pose l'image.
  const faded = document.createElement('canvas');
  /** Une pièce. turn : sa rotation à plat ; flip : sa rotation sur la tranche ; opacity. En radians. */
  function paintCoin(g, look, x, y, r, o) {
    const { turn = 0, flip = 0, opacity = 1, dark = false } = o || {};
    if (r <= 0 || opacity <= 0) return;
    if (opacity < 1) {
      const m = g.getTransform(), scale = Math.hypot(m.a, m.b);
      const half = Math.ceil(r * scale) + 3;
      if (faded.width < half * 2) faded.width = faded.height = half * 2;
      const f = faded.getContext('2d');
      f.setTransform(1, 0, 0, 1, 0, 0);
      f.clearRect(0, 0, faded.width, faded.height);
      f.setTransform(scale, 0, 0, scale, half, half);
      paintCoin(f, look, 0, 0, r, { turn, flip, dark });
      const before = g.globalAlpha;
      g.globalAlpha = before * opacity;
      g.drawImage(faded, 0, 0, half * 2, half * 2, x - half / scale, y - half / scale, (half * 2) / scale, (half * 2) / scale);
      g.globalAlpha = before;
      return;
    }
    g.save();
    g.translate(x, y);
    if (flip) {
      // La tranche, du côté qui s'éloigne.
      const squash = clamp(Math.abs(Math.cos(flip)), 0.02, 1);
      g.beginPath();
      g.ellipse(Math.sin(flip) * r * 0.1, 0, r * squash, r, 0, 0, Math.PI * 2);
      g.fillStyle = mix(look.disc, '#000000', 0.35);
      g.fill();
      g.scale(squash, 1);
    }
    if (turn) g.rotate(turn);
    face(g, look, r, dark);
    g.restore();
  }

  /** La tuile carrée d'un service, celle des widgets (lib/tile.dart). */
  function paintTile(g, service, cx, cy, size) {
    g.save();
    g.translate(cx, cy);
    rrect(g, -size / 2, -size / 2, size, size, size * 0.27);
    g.fillStyle = service.bg;
    g.fill();
    if (service.border) {
      rrect(g, -size / 2 + 0.25, -size / 2 + 0.25, size - 0.5, size - 0.5, size * 0.27 - 0.25);
      g.lineWidth = 0.5;
      g.strokeStyle = 'rgba(0,0,0,0.122)';
      g.stroke();
    }
    paintLogo(g, service, size);
    g.restore();
  }

  // ---- Les abonnements d'exemple, mois par mois.
  const subs = demo.subs.map((sub) => {
    const [y, m, d] = sub.start.split('-').map(Number);
    return { ...sub, look: lookOf(demo.services[sub.id]), from: new Date(y, m - 1, d) };
  });
  const perYear = (sub) => sub.cents * (sub.yearly ? 1 : 12);
  /** Le rayon d'une pièce d'après ce que l'abonnement coûte, de 0,42 à 1. */
  const most = Math.max(...subs.map(perYear));
  for (const sub of subs) sub.scale = 0.42 + 0.58 * Math.sqrt(perYear(sub) / most);

  const cache = new Map();
  /** Le mois d'un rang (année × 12 + mois) : ses paiements, jour par jour. */
  function monthOf(index) {
    if (cache.has(index)) return cache.get(index);
    const year = Math.floor(index / 12), month = index - year * 12, days = daysIn(year, month);
    const all = subs
      .filter((sub) => !sub.yearly || sub.from.getMonth() === month)
      .map((sub) => ({ sub, date: new Date(year, month, Math.min(sub.from.getDate(), days)) }))
      .filter((o) => o.date >= o.sub.from)
      .sort((a, b) => a.date - b.date || a.sub.name.localeCompare(b.sub.name));
    const byDay = new Map();
    for (const o of all) byDay.set(o.date.getDate(), (byDay.get(o.date.getDate()) || []).concat(o.sub));
    const lead = weekday(new Date(year, month, 1));
    const data = {
      index, year, month, days, all, byDay, lead, rows: Math.ceil((lead + days) / 7),
      cents: all.reduce((sum, o) => sum + o.sub.cents, 0),
      done: index < thisMonth ? 99 : index > thisMonth ? 0 : today.getDate(),
    };
    data.paid = all.filter((o) => o.date < today).reduce((sum, o) => sum + o.sub.cents, 0);
    cache.set(index, data);
    return data;
  }
  const yearCents = (year) => Array.from({ length: 12 }, (_, m) => monthOf(year * 12 + m).cents).reduce((a, b) => a + b, 0);
  const payments = (n) => n + (fr ? (n < 2 ? ' paiement' : ' paiements') : n === 1 ? ' payment' : ' payments');
  function monthCaption(index) {
    const m = monthOf(index), n = payments(m.all.length);
    if (index > thisMonth) return (fr ? 'Prévu en ' : 'Expected in ') + n;
    if (index < thisMonth) return (fr ? 'Payé en ' : 'Paid in ') + n;
    return fr ? brief(m.paid) + ' payés, ' + brief(m.cents - m.paid) + ' à venir' : brief(m.paid) + ' paid, ' + brief(m.cents - m.paid) + ' to go';
  }
  function yearCaption(year) {
    let n = 0;
    for (let m = 0; m < 12; m++) n += monthOf(year * 12 + m).all.length;
    const each = brief(Math.round(yearCents(year) / 1200) * 100);
    return payments(n) + (fr ? ', environ ' + each + ' par mois' : ', about ' + each + ' a month');
  }
  /** Les prochains paiements, de mois en mois. */
  function nextPayments(count) {
    const out = [];
    for (let i = thisMonth; out.length < count && i < thisMonth + 14; i++) {
      for (const o of monthOf(i).all) if (o.date >= today && out.length < count) out.push(o);
    }
    return out;
  }

  // ---- Le calendrier de fils (lib/threads.dart). Son origine est le haut des initiales des jours.
  const T = {
    weekdaysY: 12, firstLine: 47, rowPitch: 65, numberDrop: 32, coin: 15.5, yearTop: 22, yearPitch: 38,
    colX: (w, col) => w * (0.102 + 0.1327 * col),
    lineY: (row) => 47 + 65 * row,
    monthHeight: (rows) => 47 + 65 * (rows - 1) + 46,
    yearHeight: 22 + 38 * 11 + 24,
    yearX: (w, d) => 62 + ((w - 62 - 88) * (d - 1)) / 30,
    yearY: (month) => 22 + 38 * month,
  };
  const dayAt = (w, m, d) => {
    const i = m.lead + d - 1;
    return { x: T.colX(w, i % 7), y: T.lineY(Math.floor(i / 7)) };
  };
  /** Où se posent les pièces d'un mois, et leur rayon : dans l'ordre des paiements. */
  function coinSpots(w, m) {
    const out = [];
    for (const [d, list] of m.byDay) {
      const p = dayAt(w, m, d);
      list.slice(0, 2).forEach((sub, i) => {
        const off = i ? [8, -5] : list.length > 1 ? [-2.5, 1.5] : [0, 0];
        out.push({ sub, day: d, x: p.x + off[0], y: p.y + off[1], r: i ? T.coin * 0.92 : T.coin, past: d < m.done, second: i > 0 });
      });
    }
    return out;
  }

  /**
   * Le mois sur ses fils ; en pinçant (zoom de 0 à 1), il se replie sur sa ligne et l'année apparaît.
   * o.land(sub) : 0 tant que la pièce n'est pas posée, 1 quand elle l'est ; o.reveal : la part du mois déjà
   * tracée (la vidéo tire les fils au fur et à mesure).
   */
  function paintThreads(g, w, o) {
    const { P, position, zoom = 0 } = o;
    const land = o.land || (() => 1), reveal = o.reveal == null ? 1 : o.reveal;
    const solid = clamp01(1 - zoom * 2.4);
    if (zoom < 1) {
      const first = Math.floor(position), f = position - first;
      for (let c = 0; c < 7; c++) drawText(g, INITIALS[c], 11, 500, P.grey, T.colX(w, c), T.weekdaysY, 0.5, 0, solid * clamp01(reveal * 6));
      for (let i = 0; i < (f ? 2 : 1); i++) {
        g.save();
        g.translate((i - f) * w, 0);
        month(monthOf(first + i));
        g.restore();
      }
    }
    if (zoom > 0) {
      const y = o.year == null ? Math.floor(Math.round(position) / 12) : o.year;
      const first = Math.floor(y), f = y - first;
      for (let i = 0; i < (f ? 2 : 1); i++) {
        g.save();
        g.translate((i - f) * w, 0);
        year(first + i);
        g.restore();
      }
    }

    function month(m) {
      const done = m.done, shown = reveal * (m.days + 1);
      if (solid > 0) {
        for (let row = 0; row < m.rows; row++) {
          const y = T.lineY(row);
          const first = Math.max(1, row * 7 - m.lead + 1), last = Math.min(m.days, row * 7 - m.lead + 7);
          let from = first === 1 ? dayAt(w, m, 1).x : 0;
          for (let d = first; d <= last + 1; d++) {
            const end = d > last ? (last === m.days ? null : w) : dayAt(w, m, d).x;
            if (end == null) break;
            const due = d <= last ? m.byDay.get(d) : null;
            const gap = due ? Math.max(...due.map((sub) => clamp01(land(sub)))) * (T.coin + 3.5) : 0;
            const u = clamp01(shown - d + 1); // le fil arrive jusqu'ici, ou s'arrête en chemin
            const to = lerp(from, end - gap, u);
            const paid = d <= done;
            if (u > 0) line(g, from, to, y, paid ? 1.7 : 1.6, paid ? P.green : P.thread, solid);
            from = end + gap;
          }
        }
        for (let d = 1; d <= m.days; d++) {
          const seen = clamp01((shown - d + 0.3) * 2);
          if (seen <= 0) continue;
          const p = dayAt(w, m, d), now = done !== 99 && d === done, due = m.byDay.get(d);
          const gone = due ? Math.max(...due.map((sub) => clamp01(land(sub)))) : 0;
          if (gone < 1) disc(g, p.x, p.y, (now ? 6 : 2.3) * seen * (1 - gone), d <= done ? P.green : P.thread, solid);
          drawText(g, String(d), 11.8, now || (due && d >= done) ? 700 : 500, now ? P.green : due && d > done ? P.ink : P.grey,
            p.x, p.y + T.numberDrop, 0.5, 0, solid * seen);
          if (now && due && gone > 0) {
            g.save();
            g.globalAlpha *= solid * gone;
            g.beginPath();
            g.arc(p.x, p.y, T.coin + 3.4, 0, Math.PI * 2);
            g.lineWidth = 1.8;
            g.strokeStyle = P.green;
            g.stroke();
            g.restore();
          }
        }
      }
      // Les pièces : en se repliant, elles rapetissent jusqu'à leur place sur la ligne du mois.
      const t = ease.inOutCubic(zoom);
      const spots = coinSpots(w, m);
      for (const s of spots.filter((x) => x.second).concat(spots.filter((x) => !x.second))) {
        const there = land(s.sub);
        if (there <= 0) continue;
        const line = [T.yearX(w, s.day), T.yearY(m.month)], c = dayAt(w, m, s.day);
        const x = lerp(c.x, line[0], t) + (s.x - c.x) * (1 - t), y = lerp(c.y, line[1], t) + (s.y - c.y) * (1 - t);
        const r = lerp(T.coin, 3.2, t);
        if (t > 0.85) disc(g, x, y, r, dotOf(s.sub.look, P.dark));
        else paintCoin(g, s.sub.look, x, y, (s.second ? r * 0.92 : r) * there, { opacity: s.past ? lerp(0.42, 1, t) : 1, dark: P.dark });
      }
      if (t < 0.5) {
        for (const [d, list] of m.byDay) {
          const there = Math.min(...list.map((sub) => clamp01(land(sub))));
          if (list.length < 2 || there <= 0) continue;
          const c = dayAt(w, m, d), x = lerp(c.x, T.yearX(w, d), t) + 9, y = lerp(c.y, T.yearY(m.month), t) + 12;
          disc(g, x, y, 8.6 * there, P.paper, 1 - t * 2);
          disc(g, x, y, 7.3 * there, P.ink, 1 - t * 2);
          drawText(g, String(list.length), 9.5 * there, 700, P.paper, x, y, 0.5, 0, 1 - t * 2);
        }
      }
    }

    function year(y) {
      const seen = ease.out(clamp01((zoom - 0.25) / 0.75));
      if (!seen) return;
      const near = Math.round(position), center = near % 12;
      for (let n = 0; n < 12; n++) {
        const m = monthOf(y * 12 + n), mine = m.index === near;
        // Les lignes arrivent de plus loin quand elles sont loin du mois replié.
        const cy = T.yearY(n) + (n - center) * 26 * (1 - seen);
        const now = m.done > 0 && m.done !== 99;
        drawText(g, SHORT[n], 12.5, now ? 700 : 500, now ? P.green : P.ink, MARGIN, cy, 0, 0, seen);
        drawText(g, brief(m.cents), 12.5, now ? 700 : 500, now ? P.ink : P.caption, w - MARGIN, cy, 1, 0, seen);
        const a = T.yearX(w, 1) - 6, b = T.yearX(w, m.days) + 6;
        line(g, a, b, cy, 1.5, P.thread, seen);
        if (m.done > 0) {
          const to = T.yearX(w, Math.min(m.done, m.days));
          line(g, a, now ? to : b, cy, 1.6, P.green, seen * (now ? 1 : 0.45));
          if (now) disc(g, to, cy, 2.6, P.green, seen);
        }
        if (mine && zoom < 1) continue;
        for (const [d, list] of m.byDay) {
          list.slice(0, 2).forEach((sub, i) => disc(g, T.yearX(w, d) + i * 3.2, cy, 3.2, dotOf(sub.look, P.dark), seen));
        }
      }
    }
  }

  // ---- La bande des mois : celui qu'on regarde en noir, les suivants en gris clair (lib/month_tab.dart).
  function paintStrip(g, w, y, P, position, years, alpha) {
    const label = (i) => (years ? String(i) : MONTHS[((i % 12) + 12) % 12]);
    const advance = (i) => textWidth(g, label(i), 34, 700, -1.3) + (years ? 16 : textWidth(g, String(Math.floor(i / 12)), 12.5, 500, 0) + 19);
    const first = Math.floor(position);
    let x = MARGIN - (position - first) * advance(first);
    for (let i = first, n = 0; x < w && n < 5; i++, n++) {
      const far = clamp01(Math.abs(i - position)), gone = i < position ? 1 - far : 1;
      const width = drawText(g, label(i), 34, 700, mix(P.ink, P.greyLight, far), x, y, 0, -1.3, alpha * gone);
      if (!years && far < 1) drawText(g, String(Math.floor(i / 12)), 12.5, 500, P.caption, x + width + 3, y - 8, 0, 0, (1 - far) * alpha);
      x += advance(i);
    }
  }

  // ---- Le montant dont les chiffres défilent comme sur un compteur (lib/amount.dart).
  const isDigit = (c) => c >= '0' && c <= '9';
  function cells(a, b) {
    const n = Math.max(a.length, b.length), pa = a.padStart(n, ' '), pb = b.padStart(n, ' ');
    let order = 0;
    return Array.from({ length: n }, (_, i) => {
      if (isDigit(pa[i]) || isDigit(pb[i])) {
        return { a: +pa[i] || 0, b: +pb[i] || 0, order: order++, fades: !isDigit(pa[i]) ? 1 : !isDigit(pb[i]) ? -1 : 0 };
      }
      return { sign: pb[i] === ' ' ? pa[i] : pb[i], fades: pa[i] === ' ' ? 1 : pb[i] === ' ' ? -1 : 0 };
    });
  }
  /**
   * Dessine un montant centré en hauteur sur cy, qui va de [from] à [to] centimes ; v : où il en est, de 0 à 1.
   * o.size, o.color, o.soft (le signe et les centimes), o.ax (0 : x est à gauche, 0,5 : au milieu). Rend sa largeur.
   */
  function paintAmount(g, from, to, v, x0, cy, o) {
    const size = o.size, color = o.color, soft = o.soft;
    const A = parts(from), B = parts(to), list = cells(A.whole, B.whole);
    const keep = (p) => (/[1-9]/.test(p.fraction) ? p.point + p.fraction : '');
    const ca = keep(A), cb = keep(B), u = ease.inOut(clamp01(v));
    const small = size * 0.42, gap = size * 0.045, tight = -0.035;
    const wide = (text, s, weight) => textWidth(g, text, s, weight, s * tight);
    const centsWidth = (text) => (text ? wide(text, small, 600) + gap : 0);
    const shownOf = (cell) => (cell.fades === 0 ? 1 : cell.fades > 0 ? u : 1 - u);
    const cellWidth = (cell) => {
      const inner = cell.sign != null ? wide(cell.sign, size, 700) : lerp(wide(String(cell.a), size, 700), wide(String(cell.b), size, 700), u);
      return (inner + size * tight) * shownOf(cell);
    };
    const widths = list.map(cellWidth);
    const cents = lerp(centsWidth(ca), centsWidth(cb), u);
    const total = wide(B.symbol, small, 600) + gap * 1.6 + widths.reduce((a, b) => a + b, 0) + cents;
    const top = cy - (size * CAP) / 2 + (small * CAP) / 2;
    let x = x0 - total * (o.ax || 0);
    if (symbolFirst) x += drawText(g, B.symbol, small, 600, soft, x, top, 0, small * tight) + gap * 1.6;
    list.forEach((cell, i) => {
      const shown = shownOf(cell), center = x + (widths[i] - size * tight * shown) / 2;
      if (cell.sign != null) drawText(g, cell.sign, size, 700, color, center, cy, 0.5, size * tight, shown);
      else digit(cell, center, shown);
      x += widths[i];
    });
    const fraction = (text, alpha) => text && drawText(g, text, small, 600, soft, x + gap, top, 0, small * tight, alpha);
    if (ca === cb) fraction(cb, 1);
    else {
      fraction(ca, 1 - Math.min(1, u * 2));
      fraction(cb, Math.max(0, u * 2 - 1));
    }
    if (!symbolFirst) drawText(g, B.symbol, small, 600, soft, x + cents + gap * 1.6, top, 0, small * tight);
    return total;

    function digit(cell, cx, shown) {
      // Les chiffres partent l'un après l'autre, de gauche à droite, dans le sens du changement.
      const start = Math.min(0.35, cell.order * 0.07);
      const p = ease.inOutCubic(clamp01((v - start) / (1 - start)));
      let steps = cell.b - cell.a;
      const way = Math.sign(to - from);
      if (steps !== 0 && Math.sign(steps) !== way) steps += way * 10;
      const moved = steps * p;
      const write = (n, s, weight, dy, alpha) => drawText(g, String(n), s, weight, color, cx, cy + dy, 0.5, s * tight, alpha);
      if (moved === steps || v >= 1) return write(cell.b, size, 700, 0, shown);
      if (moved === 0) return write(cell.a, size, 700, 0, shown);
      const pitch = size * 0.86;
      for (let i = Math.floor(moved) - 1; i <= Math.floor(moved) + 2; i++) {
        const off = (i - moved) * pitch, far = Math.abs(off) / pitch;
        if (far > 0.95) continue;
        const settled = clamp01(1 - far * 2.2) * (Math.abs(steps - moved) < 0.5 || Math.abs(moved) < 0.5 ? 1 : 0.4);
        const weight = settled > 0.75 ? 700 : settled > 0.45 ? 600 : settled > 0.2 ? 500 : 400;
        write((((cell.a + i) % 10) + 10) % 10, size * (1 - 0.06 * far), weight, off, Math.pow(clamp01(1 - far / 0.95), 1.4) * shown);
      }
      return null;
    }
  }
  /** Quand les chiffres s'arrêtent, de 0 à 1 : pour le son de la vidéo. */
  function settlesOf(from, to) {
    const list = cells(parts(from).whole, parts(to).whole).filter((c) => c.sign == null && c.a !== c.b);
    return list.length ? list.map((c) => 0.86 + 0.14 * (c.order / 4)) : [1];
  }

  // ---- L'écran de l'app : l'en-tête, le mois, la suite, les onglets.
  const TOP = 59; // la marge du haut du téléphone
  const Y = { head: TOP + 26, strip: TOP + 74, amount: TOP + 129.6, caption: TOP + 181, calendar: TOP + 209 };
  const GEAR = 'M19.43 12.98c.04-.32.07-.64.07-.98 0-.34-.03-.66-.07-.98l2.11-1.65c.19-.15.24-.42.12-.64l-2-3.46c-.09-.16-.26-.25-.44-.25-.06 0-.12.01-.17.03l-2.49 1c-.52-.4-1.08-.73-1.69-.98l-.38-2.65C14.46 2.18 14.25 2 14 2h-4c-.25 0-.46.18-.49.42l-.38 2.65c-.61.25-1.17.59-1.69.98l-2.49-1c-.06-.02-.12-.03-.18-.03-.17 0-.34.09-.43.25l-2 3.46c-.13.22-.07.49.12.64l2.11 1.65c-.04.32-.07.65-.07.98 0 .33.03.66.07.98l-2.11 1.65c-.19.15-.24.42-.12.64l2 3.46c.09.16.26.25.44.25.06 0 .12-.01.17-.03l2.49-1c.52.4 1.08.73 1.69.98l.38 2.65c.03.24.24.42.49.42h4c.25 0 .46-.18.49-.42l.38-2.65c.61-.25 1.17-.59 1.69-.98l2.49 1c.06.02.12.03.18.03.17 0 .34-.09.43-.25l2-3.46c.12-.22.07-.49-.12-.64l-2.11-1.65zm-1.98-1.71c.04.31.05.52.05.73 0 .21-.02.43-.05.73l-.14 1.13.89.7 1.08.84-.7 1.21-1.27-.51-1.04-.42-.9.68c-.43.32-.84.56-1.25.73l-1.06.43-.16 1.13-.2 1.35h-1.4l-.19-1.35-.16-1.13-1.06-.43c-.43-.18-.83-.41-1.23-.71l-.91-.7-1.06.43-1.27.51-.7-1.21 1.08-.84.89-.7-.14-1.13c-.03-.31-.05-.54-.05-.74s.02-.43.05-.73l.14-1.13-.89-.7-1.08-.84.7-1.21 1.27.51 1.04.42.9-.68c.43-.32.84-.56 1.25-.73l1.06-.43.16-1.13.2-1.35h1.39l.19 1.35.16 1.13 1.06.43c.43.18.83.41 1.23.71l.91.7 1.06-.43 1.27-.51.7 1.21-1.07.85-.89.7.14 1.13zM12 8c-2.21 0-4 1.79-4 4s1.79 4 4 4 4-1.79 4-4-1.79-4-4-4zm0 6c-1.1 0-2-.9-2-2s.9-2 2-2 2 .9 2 2-.9 2-2 2z';
  const gear = new Path2D(GEAR);

  /** Le signe de l'app : une pièce sur un fil. x : son bord gauche ; s : sa taille (1 dans l'app, 26 de large). */
  function paintMark(g, x, y, s, P) {
    g.save();
    g.translate(x, y);
    g.scale(s, s);
    line(g, 0, 26, 0, 1.7, P.green);
    disc(g, 1.56, 0, 2.3, P.green);
    disc(g, 24.44, 0, 2.3, P.green);
    disc(g, 13, 0, 6.4, P.ink);
    g.restore();
  }

  function paintStatus(g, P) {
    drawText(g, '9:41', 17, 600, P.ink, 61, 31, 0.5, -0.3);
    g.save();
    g.translate(-13, 0);
    g.fillStyle = P.ink;
    for (let i = 0; i < 4; i++) {
      rrect(g, 305 + i * 5.1, 36 - 4.4 - i * 2.5, 3.3, 4.4 + i * 2.5, 0.9);
      g.fill();
    }
    g.strokeStyle = P.ink;
    g.lineWidth = 2.3;
    g.lineCap = 'butt';
    for (const r of [7, 11]) {
      g.beginPath();
      g.arc(337, 36, r, -Math.PI * 0.75, -Math.PI * 0.25);
      g.stroke();
    }
    g.beginPath();
    g.moveTo(337, 36.4);
    g.arc(337, 36.4, 4.2, -Math.PI * 0.75, -Math.PI * 0.25);
    g.fill();
    g.save();
    g.globalAlpha *= 0.4;
    g.lineWidth = 1.1;
    rrect(g, 351.5, 24.5, 25, 12, 3.8);
    g.stroke();
    rrect(g, 377.8, 28.4, 1.6, 4.4, 0.8);
    g.fill();
    g.restore();
    rrect(g, 353.4, 26.4, 21.2, 8.2, 2.3);
    g.fill();
    g.restore();
    g.fillStyle = '#000000';
    rrect(g, SW / 2 - 62, 12, 124, 36, 18);
    g.fill();
  }

  /** Une ligne de la liste : la pièce, le nom, le jour, le prix. y : son milieu. */
  function paintRow(g, o, y, P, alpha) {
    if (alpha <= 0) return;
    const before = g.globalAlpha;
    g.globalAlpha = before * (alpha == null ? 1 : alpha);
    paintCoin(g, o.sub.look, MARGIN + 22.5, y, 22.5, { dark: P.dark });
    drawText(g, o.sub.name, 16, 500, P.ink, 82, y - 9.6, 0, -0.2);
    drawText(g, dayMonth(o.date) + ', ' + inDays(o.date), 13.5, 400, P.caption, 82, y + 11.4, 0, 0);
    drawText(g, brief(o.sub.cents), 16, 500, P.ink, SW - MARGIN, y, 1, -0.2);
    g.globalAlpha = before;
  }

  /** Les lignes sous le calendrier d'un mois, et leur titre. */
  function upcoming(index) {
    const m = monthOf(index);
    if (index !== thisMonth) return { title: MONTHS[m.month], rows: m.all };
    const left = m.all.filter((o) => o.date >= today);
    return { title: fr ? 'À venir' : 'Next up', rows: left.length ? left : monthOf(index + 1).all };
  }

  /**
   * L'onglet du mois en entier. s.position, s.zoom, s.year ; s.amount { from, to, v } ; s.caption { from, to, v } ;
   * s.land, s.reveal (voir paintThreads) ; s.row(i) : l'arrivée de la ligne i, de 0 à 1 ; s.height : la hauteur
   * de l'écran, onglets compris (sans elle, ni fond ni onglets).
   */
  function paintMonthTab(g, P, s) {
    const zoom = s.zoom || 0, near = Math.round(s.position);
    paintMark(g, MARGIN, Y.head, 1, P);
    drawText(g, 'Subflip', 14, 600, P.grey, MARGIN + 33, Y.head, 0, -0.3);
    g.save();
    g.translate(SW - 32 - 11, Y.head - 11);
    g.scale(22 / 24, 22 / 24);
    g.fillStyle = P.icon;
    g.fill(gear);
    g.restore();

    const a = clamp01(1 - zoom * 2), b = clamp01(zoom * 2 - 1);
    if (a > 0) paintStrip(g, SW, Y.strip, P, s.position, false, a);
    if (b > 0) paintStrip(g, SW, Y.strip, P, s.year == null ? Math.floor(near / 12) : s.year, true, b);
    paintAmount(g, s.amount.from, s.amount.to, s.amount.v, MARGIN, Y.amount, { size: 58, color: P.ink, soft: P.grey });
    const c = s.caption;
    if (c.from !== c.to && c.v < 1) drawText(g, c.from, 14.5, 400, P.caption, MARGIN, Y.caption, 0, -0.1, 1 - c.v * 2);
    drawText(g, c.to, 14.5, 400, P.caption, MARGIN, Y.caption, 0, -0.1, c.from === c.to ? 1 : c.v * 2 - 1);

    g.save();
    g.translate(0, Y.calendar);
    paintThreads(g, SW, { ...s, P });
    g.restore();

    const first = Math.floor(s.position), f = s.position - first;
    const tall = lerp(T.monthHeight(monthOf(first).rows), T.monthHeight(monthOf(first + 1).rows), f);
    const seen = clamp01(1 - zoom * 2) * (f ? Math.pow(Math.abs(0.5 - f) * 2, 1.5) : 1);
    if (seen > 0) {
      const next = upcoming(near), top = Y.calendar + tall + 18;
      const row = s.row || (() => 1);
      drawText(g, next.title, 17.5, 600, P.ink, MARGIN, top + 13, 0, -0.5, seen * clamp01(row(-1)));
      next.rows.slice(0, 8).forEach((o, i) => {
        const u = row(i);
        paintRow(g, o, top + 61 + i * 63 + (1 - u) * 22, P, seen * clamp01(u));
      });
    }

    if (!s.height) return;
    const floor = s.height;
    const fade = g.createLinearGradient(0, floor - 130, 0, floor - 62);
    const clear = P.dark ? 'rgba(8,8,10,0)' : 'rgba(255,255,255,0)';
    fade.addColorStop(0, clear);
    fade.addColorStop(1, P.paper);
    g.fillStyle = fade;
    g.fillRect(0, floor - 130, SW, 131);
    let x = MARGIN;
    (fr ? ['Mois', 'Tous', 'Statistiques'] : ['Month', 'All', 'Insights']).forEach((name, i) => {
      x += drawText(g, name, 16.5, i ? 500 : 600, i ? P.caption : P.ink, x, floor - 62, 0, -0.3) + 22;
    });
    disc(g, SW - MARGIN - 27, floor - 66, 27, P.ink);
    line(g, SW - MARGIN - 34, SW - MARGIN - 20, floor - 66, 2, P.paper);
    g.fillStyle = P.paper;
    g.fillRect(SW - MARGIN - 28, floor - 73, 2, 14);
    g.fillStyle = P.ink;
    rrect(g, SW / 2 - 70, floor - 13, 140, 5, 2.5);
    g.fill();
  }

  /** Le téléphone autour de l'écran (SW × h) ; draw dessine l'écran dans ses bords ronds. */
  function paintPhone(g, h, P, draw) {
    const edge = 11, r = 56;
    g.save();
    g.shadowColor = P.dark ? 'rgba(0,0,0,0.55)' : 'rgba(18,18,32,0.22)';
    g.shadowBlur = 28 * Math.hypot(g.getTransform().a, g.getTransform().b);
    g.shadowOffsetY = 8 * Math.hypot(g.getTransform().a, g.getTransform().b);
    rrect(g, -edge, -edge, SW + edge * 2, h + edge * 2, r + edge);
    g.fillStyle = '#0b0b0d';
    g.fill();
    g.restore();
    rrect(g, -edge + 0.7, -edge + 0.7, SW + edge * 2 - 1.4, h + edge * 2 - 1.4, r + edge - 0.7);
    g.lineWidth = 1.4;
    g.strokeStyle = P.dark ? '#4a4a50' : '#2c2c30';
    g.stroke();
    g.save();
    rrect(g, 0, 0, SW, h, r);
    g.clip();
    g.fillStyle = P.paper;
    g.fillRect(0, 0, SW, h);
    draw();
    g.restore();
  }

  // ---- Le tas de pièces (lib/pile.dart) : elles tombent, roulent et s'entassent.
  class Pile {
    /** coins : [{ look, r, … }] ; onHit(coin, force) : une pièce en touche une autre, ou un bord. */
    constructor(coins, w, h, onHit) {
      Object.assign(this, { coins, w, h, onHit, held: null, hand: [0, 0], gravity: [0, 1], g: 2300, still: 0 });
    }
    drop(seed, spread) {
      const dice = dicer(seed);
      let y = -40;
      for (const c of this.coins) {
        y -= c.r * (spread || 1.25);
        Object.assign(c, { x: c.r + dice() * Math.max(1, this.w - 2 * c.r), y, vx: (dice() - 0.5) * 120, vy: 0, a: (dice() - 0.5) * 1.6, spin: 0 });
      }
      this.still = 0;
    }
    get asleep() {
      return this.still > 40 && !this.held;
    }
    at(x, y) {
      return this.coins.slice().reverse().find((c) => Math.hypot(c.x - x, c.y - y) <= Math.max(c.r, 22)) || null;
    }
    step(dt) {
      const SUB = 6, h = dt / SUB;
      for (let s = 0; s < SUB; s++) {
        for (const c of this.coins) {
          if (c === this.held) {
            c.vx = ((this.hand[0] - c.x) / h) * 0.22;
            c.vy = ((this.hand[1] - c.y) / h) * 0.22;
          } else {
            c.vx += this.gravity[0] * this.g * h;
            c.vy += this.gravity[1] * this.g * h;
          }
          const drag = 1 - 0.25 * h;
          c.vx *= drag;
          c.vy *= drag;
          c.x += c.vx * h;
          c.y += c.vy * h;
          c.a += c.spin * h;
          c.spin *= 1 - 0.6 * h;
        }
        for (let pass = 0; pass < 3; pass++) {
          for (let i = 0; i < this.coins.length; i++) {
            for (let j = i + 1; j < this.coins.length; j++) this.touch(this.coins[i], this.coins[j], pass === 0);
            this.walls(this.coins[i], pass === 0);
          }
        }
      }
      const fastest = Math.max(0, ...this.coins.map((c) => Math.hypot(c.vx, c.vy)));
      this.still = fastest < 26 ? this.still + 1 : 0;
      if (this.asleep) for (const c of this.coins) c.vx = c.vy = c.spin = 0;
    }
    walls(c, bounce) {
      const hit = (nx, ny, depth) => {
        c.x += nx * depth;
        c.y += ny * depth;
        const into = c.vx * nx + c.vy * ny;
        if (!bounce || into >= 0) return;
        if (this.onHit) this.onHit(c, -into);
        const along = c.vx * -ny + c.vy * nx, back = into < -90 ? -into * 0.28 : 0;
        c.vx = nx * back - ny * along * 0.985;
        c.vy = ny * back + nx * along * 0.985;
        c.spin += (along / c.r - c.spin) * 0.25;
      };
      if (c.x < c.r) hit(1, 0, c.r - c.x);
      if (c.x > this.w - c.r) hit(-1, 0, c.x - this.w + c.r);
      if (c.y > this.h - c.r) hit(0, -1, c.y - this.h + c.r);
      if (this.gravity[1] < 0 && c.y < c.r) hit(0, 1, c.r - c.y);
    }
    touch(a, b, bounce) {
      const dx = b.x - a.x, dy = b.y - a.y, far = Math.hypot(dx, dy), need = a.r + b.r;
      if (far >= need || far === 0) return;
      const nx = dx / far, ny = dy / far;
      const wa = a === this.held ? 0 : 1 / (a.r * a.r), wb = b === this.held ? 0 : 1 / (b.r * b.r);
      if (wa + wb === 0) return;
      const push = ((need - far) * 0.85) / (wa + wb);
      a.x -= nx * push * wa;
      a.y -= ny * push * wa;
      b.x += nx * push * wb;
      b.y += ny * push * wb;
      if (!bounce) return;
      const rx = b.vx - a.vx, ry = b.vy - a.vy, into = rx * nx + ry * ny;
      if (into >= 0) return;
      if (this.onHit) this.onHit(a.r > b.r ? b : a, -into);
      const j = (-(1 + (into < -90 ? 0.22 : 0)) * into) / (wa + wb);
      a.vx -= nx * j * wa;
      a.vy -= ny * j * wa;
      b.vx += nx * j * wb;
      b.vy += ny * j * wb;
      const slide = rx * -ny + ry * nx;
      a.spin += (slide / a.r) * 0.04;
      b.spin += (slide / b.r) * 0.04;
    }
  }
  /** Un hasard qui se répète d'une fois à l'autre. */
  function dicer(seed) {
    let a = seed >>> 0;
    return () => {
      a = (a + 0x6d2b79f5) >>> 0;
      let t = a;
      t = Math.imul(t ^ (t >>> 15), t | 1);
      t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }

  // ---- Le cadran d'un abonnement (lib/detail_page.dart) : la tranche d'une pièce géante, un trait par demi-jour.
  /** Le fond de la fiche : plus sombre que la pièce quand elle est de la même couleur. */
  const detailColor = (look) => (look.disc !== look.brand ? look.brand : mix(look.brand, '#000000', 0.3));
  /**
   * Remplit de [color] le haut d'un cadre de w de large jusqu'à la tranche, dont le bas est à [bottom] au milieu.
   * at : où est le bouton (0 à 1) ; k : la taille des traits. Rend la place du bouton et des deux bouts.
   */
  function paintDial(g, w, bottom, color, on, at, days, k, turn) {
    const half = w / 2, sag = half * (w > 800 ? 0.2 : 0.297), r = (half * half + sag * sag) / (2 * sag);
    const cx = half, cy = bottom - r, reach = Math.asin(half / r) * 0.8, edge = Math.asin(half / r);
    g.save();
    g.beginPath();
    g.rect(-w, -4000, w * 3, 4000 + bottom + 60 * k);
    g.clip();
    g.fillStyle = color;
    g.fillRect(-w, -4000, w * 3, 4000 + Math.max(0, bottom - sag * 2));
    disc(g, cx, cy, r, color);
    g.restore();
    const put = (a, inset) => ({ x: cx + Math.sin(a) * (r - inset), y: cy + Math.cos(a) * (r - inset) });
    g.save();
    g.strokeStyle = on;
    g.globalAlpha *= 0.25;
    g.lineWidth = 0.8 * k;
    g.beginPath();
    g.arc(cx, cy, r - 17 * k, Math.PI / 2 - edge - 0.05, Math.PI / 2 + edge + 0.05);
    g.stroke();
    g.restore();
    const marks = days * 2, step = (2 * reach) / marks, shift = turn || 0;
    for (let i = -Math.ceil((edge - reach) / step) - 1; -reach + i * step <= edge + step; i++) {
      const a = -reach + i * step + shift * step;
      const inside = i >= 0 && i <= marks, passed = inside && i / marks <= at, long = i === 0 || i === marks;
      const p = put(a, 3 * k), q = put(a, (long ? 17 : 11.5) * k);
      g.save();
      g.globalAlpha *= passed ? 0.95 : inside ? 0.5 : 0.22;
      g.lineWidth = (passed ? 1.7 : 1.1) * k;
      g.strokeStyle = on;
      g.beginPath();
      g.moveTo(p.x, p.y);
      g.lineTo(q.x, q.y);
      g.stroke();
      g.restore();
    }
    const knob = put(-reach + 2 * reach * at, 8 * k);
    disc(g, knob.x, knob.y, 15.5 * k, color);
    disc(g, knob.x, knob.y, 11.5 * k, on);
    disc(g, knob.x, knob.y - 3.4 * k, 2.6 * k, color);
    return { knob, start: put(-reach, 0), end: put(reach, 0) };
  }

  /** Les polices, avant de dessiner. */
  const fonts = () =>
    document.fonts && document.fonts.load
      ? Promise.all([400, 500, 600, 700].map((weight) => document.fonts.load(weight + ' 16px Inter')))
      : Promise.resolve();

  window.SubflipKit = {
    LIGHT, DARK, CAP, SW, MARGIN, T, Y, fr, demo, subs, today, thisMonth, MONTHS, SHORT,
    clamp, clamp01, lerp, ease, mix, onColor, dicer, daysBetween, dayMonth, inDays, dayShort, money, brief, parts,
    setFont, textWidth, drawText, rrect, disc, line, lookOf, dotOf, paintCoin, paintTile, perYear, monthOf, yearCents,
    monthCaption, yearCaption, nextPayments, dayAt, coinSpots, paintThreads, paintStrip, paintAmount, settlesOf,
    paintMark, paintStatus, paintRow, upcoming, paintMonthTab, paintPhone, Pile, detailColor, paintDial, fonts,
  };
})();
