// AYAHDUO : le film de lancement. 28,5 secondes, 1920 × 1080, 60 images par seconde.
// Une seule règle visuelle : la lumière d'or. La petite lanterne est éteinte tant qu'elle est seule ; la grande
// arrive, et elle s'allume (« à deux »). Ensuite tout ce qui est su devient or : l'étoile que donne le parent sort
// du téléphone, la nuit du Ramadan se répand à partir d'elle, et les deux lanternes allumées signent le film.
// Chaque image est une fonction de son numéro : draw(f) ne dépend d'aucune image précédente.
// Les écrans du téléphone sont des captures de la vraie appli, prises sur le simulateur avec la famille d'exemple
// (film/shots). Les lanternes sont redessinées ici trait pour trait d'après Mascot.swift ; les appuis, les
// confettis et l'étoile sont dessinés par-dessus.

const W = 1920, H = 1080;
export const FPS = 60;
export const DURATION = 28.5;
export const FRAMES = Math.round(DURATION * FPS);
// Premières images de plans : aucune coupe franche, tout est raccordé par les lanternes et par l'étoile.
export const CUTS = [];

const C = {
  white: '#ffffff', ink: '#1b2250', ash: '#6f789a', line: '#e3e7f1', edge: '#cbd2e2',
  gold: '#ffc629', goldDeep: '#e5a300', shade: '#f5ae10', shine: '#ffe589', goldSoft: '#fff1c2',
  sky: '#2e9bff', skyDeep: '#1a7adb', coral: '#ff5e57', coralDeep: '#d93f39',
  violet: '#7c5cff', mint: '#17c3a6', pink: '#ff6fb5', orange: '#ff9838',
  night: '#141a4a', nightLift: '#1d2665', nightRing: '#2a3585', nightText: '#b4bdf2', nightEdge: '#0c1033'
};
const TITLE = 'Fredoka, sans-serif';
const TEXT = 'Nunito, sans-serif';
// La langue : ?lang=en dans l'adresse, ou l'attribut lang de la page (c'est ce que change build.sh).
const LANG = (new URLSearchParams(location.search).get('lang') || document.documentElement.lang) === 'en' ? 'en' : 'fr';
const COPY = {
  fr: { hook: 'Cinq minutes par jour', two: 'à deux.', lines: ['Un chemin de sourates courtes.', 'Écoute.', 'Répète, mot à mot.', 'Récite.', 'Le parent donne l’étoile.', 'Une étoile de plus.'],
        night: ['Pendant le Ramadan,', 'une lanterne par jour.'], sign: 'Les sourates courtes, ensemble.', small: 'Sans pub. Sans compte. Tout reste sur l’appareil.' },
  en: { hook: 'Five minutes a day', two: 'together.', lines: ['A path of short surahs.', 'Listen.', 'Repeat, word by word.', 'Recite.', 'The parent gives the star.', 'One more star.'],
        night: ['During Ramadan,', 'one lantern a day.'], sign: 'The short surahs, together.', small: 'No ads. No account. Everything stays on the device.' }
}[LANG];

// ——— Le temps, en secondes. Pulsation à 120 : un temps = 0,5 s, et chaque appui tombe sur un temps. ———
export const T = {
  line: 0.1,                       // la phrase monte, la petite lanterne attend, éteinte
  big: 1.5,                        // la grande lanterne arrive d'un bond
  lit: 2.0,                        // elle se pose : la petite s'allume, « à deux. »
  name: 3.5,                       // la phrase part, le nom s'écrit à sa place, au-dessus des lanternes
  phone: 5.0,                      // le téléphone monte, les lanternes vont se poser sous les phrases
  start: 7.5,                      // appui sur « Commencer »
  listen: 8.0,                     // l'écran « Écoute »
  words: 10.0,                     // l'écran « Mot à mot »
  next: 11.5,                      // appui sur « Suivant »
  mic: 12.0,                       // l'écran « Récite »
  rec: 12.5,                       // appui sur le micro
  parent: 14.0,                    // l'écran du parent
  star: 15.5,                      // appui sur « Donner l'étoile »
  bravo: 16.0,                     // l'écran « Bravo », les confettis
  fly: 17.5,                       // l'étoile sort du téléphone
  night: 18.5,                     // la nuit se répand à partir de l'étoile
  ramadan: 19.0,                   // l'écran du Ramadan
  day: 20.5,                       // appui sur la lanterne du jour
  light: 22.0,                     // appui sur « Allumer cette lanterne »
  lantern: 22.5,                   // la lanterne est allumée
  out: 24.0,                       // le téléphone s'en va, les deux lanternes viennent au centre
  end: 24.5,                       // le nom
  sign: 25.0                       // la signature, puis la promesse une demi-seconde après
};
// Les phrases de la partie téléphone : [début, fin].
const LINES = [[5.55, 8.0], [8.0, 10.0], [10.0, 12.0], [12.0, 14.0], [14.0, 16.0], [16.0, 17.75]];
// Les appuis, en parts de la capture (largeur, hauteur). À remesurer si les écrans changent.
const TAPS = { start: [0.606, 0.612], next: [0.655, 0.905], rec: [0.5, 0.79], star: [0.5, 0.858], day: [0.32, 0.455], light: [0.5, 0.815] };

const clamp01 = x => (x < 0 ? 0 : x > 1 ? 1 : x);
const lerp = (a, b, k) => a + (b - a) * k;
const seg = (t, a, b) => clamp01((t - a) / (b - a));
const ease = {
  in: k => k * k * k,
  out: k => 1 - (1 - k) ** 3,
  out5: k => 1 - (1 - k) ** 5,
  inOut: k => (k < 0.5 ? 4 * k ** 3 : 1 - ((-2 * k + 2) ** 3) / 2),
  back: k => { const c = 1.7; return 1 + (c + 1) * (k - 1) ** 3 + c * (k - 1) ** 2; }
};
// Un hasard toujours le même : les confettis et les étoiles ne bougent pas d'un rendu à l'autre.
const rand = n => { const x = Math.sin(n * 127.1 + 311.7) * 43758.5453; return x - Math.floor(x); };

export const canvas = document.getElementById('film');
canvas.width = W; canvas.height = H;
const g = canvas.getContext('2d', { alpha: false });
g.imageSmoothingQuality = 'high';

const NAMES = ['accueil', 'ecoute', 'mots', 'micro', 'parent', 'bravo', 'ramadan', 'jour', 'lanterne'];
const shots = {};
export const ready = (async () => {
  await Promise.all([
    ...NAMES.map(async name => { const img = new Image(); img.src = `shots/${LANG}/${name}.png`; await img.decode(); shots[name] = img; }),
    document.fonts.load(`600 100px Fredoka`, 'AyahDuo Àéèç’!'),
    document.fonts.load(`700 40px Nunito`, 'Sans pub. Àéè’'),
    document.fonts.load(`400 40px Nunito`, 'Sans pub. Àéè’')
  ]);
})();

// ——— Les lanternes, d'après Mascot.swift : une boîte de 200 sur 262, posée sur son pied (100, 242). ———
function lantern(x, y, w, o = {}) {
  const k = w / 200, cap = o.cap || C.sky, capDeep = o.capDeep || C.skyDeep;
  const lit = o.lit !== false, night = !!o.night;
  const glass = lit ? C.gold : night ? '#34409a' : '#d5dbea';
  const shade = lit ? C.shade : night ? '#2a3582' : '#bcc5db';
  const shine = lit ? C.shine : night ? '#4a57b5' : '#eef1f8';
  const dark = C.ink;
  g.save();
  g.translate(x, y);
  g.rotate(o.tilt || 0);
  g.scale(k * (o.sx || 1), k * (o.sy || 1));
  g.translate(-100, -242);
  if (o.glow) {
    // De l'or pâle sur le blanc ; sur la nuit, deux ronds de nuit plus claire.
    g.globalAlpha = o.glow;
    g.fillStyle = night ? C.nightLift : 'rgba(255,198,41,0.16)';
    g.beginPath(); g.arc(100, 150, 128, 0, 7); g.fill();
    g.fillStyle = night ? C.nightRing : 'rgba(255,198,41,0.16)';
    g.beginPath(); g.arc(100, 150, 98, 0, 7); g.fill();
    g.globalAlpha = 1;
  }
  g.lineCap = 'round';
  // L'anneau, les bras, le pied.
  g.strokeStyle = capDeep; g.lineWidth = 9;
  g.beginPath(); g.arc(100, 24, 15, 0, 7); g.stroke();
  g.lineWidth = 15;
  const arm = (a, b, c, d) => { g.beginPath(); g.moveTo(a, b); g.lineTo(c, d); g.stroke(); };
  // Les bras passent de la pose au repos (0) à la fête (1) ; « wave » ne lève que le droit.
  const up = o.cheer || 0, wave = o.wave || 0;
  arm(44, lerp(158, 150, up), lerp(26, 18, up), lerp(186, 112, up));
  const r = Math.max(up, wave);
  arm(156, lerp(158, 150, r), lerp(174, 183, r), lerp(186, 114, r));
  g.fillStyle = capDeep; g.beginPath(); g.roundRect(46, 214, 108, 28, 10); g.fill();
  // Le verre, son ombre, son reflet.
  g.fillStyle = glass;
  g.beginPath(); g.moveTo(50, 96); g.lineTo(150, 96); g.bezierCurveTo(176, 122, 178, 186, 146, 220); g.lineTo(54, 220);
  g.bezierCurveTo(22, 186, 24, 122, 50, 96); g.closePath(); g.fill();
  g.fillStyle = shade;
  g.beginPath(); g.moveTo(54, 220); g.bezierCurveTo(40, 205, 33, 186, 32, 168); g.bezierCurveTo(52, 196, 148, 196, 168, 168);
  g.bezierCurveTo(167, 186, 160, 205, 146, 220); g.closePath(); g.fill();
  g.strokeStyle = shine; g.lineWidth = 9;
  g.beginPath(); g.moveTo(58, 110); g.bezierCurveTo(46, 126, 42, 146, 44, 164); g.stroke();
  // Le chapeau et son bord.
  g.fillStyle = cap;
  g.beginPath(); g.moveTo(52, 92); g.bezierCurveTo(54, 52, 76, 40, 100, 40); g.bezierCurveTo(124, 40, 146, 52, 148, 92); g.closePath(); g.fill();
  g.fillStyle = capDeep; g.beginPath(); g.roundRect(40, 84, 120, 20, 10); g.fill();
  // Le visage.
  if (lit) {
    g.fillStyle = 'rgba(255,138,76,0.55)';
    g.beginPath(); g.arc(62, 170, 9, 0, 7); g.fill();
    g.beginPath(); g.arc(138, 170, 9, 0, 7); g.fill();
  }
  g.strokeStyle = dark; g.fillStyle = dark; g.lineWidth = 6;
  const eyes = o.eyes || 'open';
  const arc = (a, b, c, d, e, f) => { g.beginPath(); g.moveTo(a, b); g.quadraticCurveTo(c, d, e, f); g.stroke(); };
  if (eyes === 'open') {
    g.beginPath(); g.ellipse(79, 148, 9.5, 13, 0, 0, 7); g.fill();
    g.beginPath(); g.ellipse(121, 148, 9.5, 13, 0, 0, 7); g.fill();
    g.fillStyle = '#fff';
    g.beginPath(); g.arc(75.5, 142.5, 3.8, 0, 7); g.fill();
    g.beginPath(); g.arc(117.5, 142.5, 3.8, 0, 7); g.fill();
    g.fillStyle = dark;
  } else if (eyes === 'happy') {
    arc(68, 152, 79, 138, 90, 152); arc(110, 152, 121, 138, 132, 152);
  } else {
    arc(68, 148, 79, 158, 90, 148); arc(110, 148, 121, 158, 132, 148);
  }
  if (eyes === 'sleep') {
    g.beginPath(); g.ellipse(100, 176, 6, 5, 0, 0, 7); g.fill();
  } else if (up > 0.5) {
    g.beginPath(); g.moveTo(85, 168); g.quadraticCurveTo(100, 192, 115, 168); g.closePath(); g.fill();
  } else {
    arc(87, 170, 100, 183, 113, 170);
  }
  g.restore();
}

// Un bond : de (x0, y0) à (x1, y1) entre a et b, avec une bosse de `high` ; la lanterne s'étire en l'air et
// s'écrase un instant quand elle se pose.
function hop(t, a, b, x0, y0, x1, y1, high) {
  const k = seg(t, a, b), e = ease.inOut(k);
  const land = seg(t, b, b + 0.28);
  const squash = k >= 1 ? Math.sin(land * Math.PI) * (1 - land) * 0.5 : 0;
  const air = Math.sin(k * Math.PI);
  return { x: lerp(x0, x1, e), y: lerp(y0, y1, e) - air * high, sx: 1 + squash * 0.16 - air * 0.05, sy: 1 - squash * 0.16 + air * 0.07 };
}

function star(x, y, r, color, turn = 0) {
  g.save(); g.translate(x, y); g.rotate(turn);
  g.fillStyle = color; g.beginPath();
  for (let i = 0; i < 10; i++) {
    const a = -Math.PI / 2 + i * Math.PI / 5, q = i % 2 ? r * 0.47 : r;
    g[i ? 'lineTo' : 'moveTo'](Math.cos(a) * q, Math.sin(a) * q);
  }
  g.closePath(); g.lineJoin = 'round'; g.lineWidth = r * 0.22; g.strokeStyle = color; g.stroke(); g.fill();
  g.restore();
}

// Une ligne de texte qui monte et s'installe, puis repart vers le haut.
function line(text, x, y, size, color, t, a, b, o = {}) {
  const inn = ease.out5(seg(t, a, a + 0.5)), out = b == null ? 0 : ease.in(seg(t, b - 0.28, b));
  const alpha = clamp01(seg(t, a, a + 0.22)) * (1 - out);
  if (alpha <= 0) return 0;
  g.save();
  g.globalAlpha = alpha;
  g.font = `${o.weight || 600} ${size}px ${o.face || TITLE}`;
  g.textAlign = o.align || 'left'; g.textBaseline = 'alphabetic';
  g.fillStyle = color;
  g.fillText(text, x, y + (1 - inn) * 46 - out * 40);
  const width = g.measureText(text).width;
  g.restore();
  return width;
}

// ——— Le téléphone : son boîtier posé sur son chant, et l'écran (une capture, ou deux pendant un passage). ———
const PHONE = { w: 430, h: 935, r: 66, bezel: 13 };
function phone(cx, cy, t) {
  const { w, h, r, bezel } = PHONE, x = cx - w / 2, y = cy - h / 2;
  const night = t >= T.night + 0.3;
  g.fillStyle = night ? C.nightEdge : C.edge; g.beginPath(); g.roundRect(x - bezel, y - bezel + 12, w + 2 * bezel, h + 2 * bezel, r + bezel); g.fill();
  g.fillStyle = C.ink; g.beginPath(); g.roundRect(x - bezel, y - bezel, w + 2 * bezel, h + 2 * bezel, r + bezel); g.fill();
  g.save();
  g.beginPath(); g.roundRect(x, y, w, h, r); g.clip();
  // Les écrans : [capture, instant d'arrivée, sens de l'arrivée].
  const reel = [['accueil', -9, 0], ['ecoute', T.listen, 1], ['mots', T.words, 1], ['micro', T.mic, 1], ['parent', T.parent, 1], ['bravo', T.bravo, 2],
                ['ramadan', T.ramadan, 2], ['jour', T.day + 0.12, 3], ['lanterne', T.lantern, 2]];
  let at = 0;
  for (let i = 0; i < reel.length; i++) if (t >= reel[i][1]) at = i;
  const [name, when, how] = reel[at], k = ease.out5(seg(t, when, when + 0.42));
  const put = (n, dx, dy, alpha = 1) => { g.globalAlpha = alpha; g.drawImage(shots[n], x + dx, y + dy, w, h); g.globalAlpha = 1; };
  if (k < 1 && at > 0) {
    const before = reel[at - 1][0];
    if (how === 1) { put(before, -k * w * 0.35, 0); put(name, (1 - k) * w, 0); }          // l'écran suivant pousse par la droite
    else if (how === 2) { put(before, 0, 0); put(name, 0, (1 - k) * 40, k); }              // il se fond en montant
    else { put(before, 0, 0); put(name, 0, 0, k); }                                       // la feuille apparaît
  } else put(name, 0, 0);
  g.restore();
  return { x, y, w, h };
}
// Un appui : un rond qui s'écrase puis un anneau qui s'ouvre.
function tap(box, where, t, at) {
  const k = seg(t, at - 0.12, at + 0.5);
  if (k <= 0 || k >= 1) return;
  const x = box.x + where[0] * box.w, y = box.y + where[1] * box.h;
  const press = seg(t, at - 0.12, at), ring = seg(t, at, at + 0.5);
  g.save();
  g.globalAlpha = 0.34 * (1 - ring);
  g.fillStyle = C.ink;
  g.beginPath(); g.arc(x, y, lerp(34, 24, ease.out(press)), 0, 7); g.fill();
  if (ring > 0) {
    g.globalAlpha = 0.5 * (1 - ring);
    g.strokeStyle = C.ink; g.lineWidth = 5;
    g.beginPath(); g.arc(x, y, 24 + ease.out(ring) * 44, 0, 7); g.stroke();
  }
  g.restore();
}

// ——— La nuit : le fond, ses étoiles fixes, son croissant. ———
function stars(alpha) {
  g.save();
  for (let i = 0; i < 46; i++) {
    const x = rand(i) * W, y = rand(i + 90) * H, r = 1.6 + rand(i + 180) * 2.6;
    g.globalAlpha = alpha * (0.5 + 0.5 * rand(i + 270));
    g.fillStyle = i % 5 ? '#ffffff' : C.shine;
    g.beginPath(); g.arc(x, y, r, 0, 7); g.fill();
  }
  g.restore();
}

// ——— L'image ———
export function draw(frame) {
  const t = frame / FPS;

  // Le fond : le blanc du jour, puis la nuit qui part de l'étoile.
  g.fillStyle = C.white; g.fillRect(0, 0, W, H);
  const PX = 1440, PY = 540;                                   // le téléphone
  const flood = ease.inOut(seg(t, T.night, T.night + 0.9));
  const starAt = { x: lerp(PX, 560, ease.inOut(seg(t, T.fly, T.fly + 0.8))), y: lerp(PY - 110, 380, ease.inOut(seg(t, T.fly, T.fly + 0.8))) - Math.sin(seg(t, T.fly, T.fly + 0.8) * Math.PI) * 120 };
  if (flood > 0) {
    g.fillStyle = C.night;
    g.beginPath(); g.arc(starAt.x, starAt.y, flood * 2100, 0, 7); g.fill();
    stars(seg(t, T.night + 0.5, T.night + 1.2));
  }
  const night = flood > 0.5;

  // ——— 1. L'accroche : « Cinq minutes par jour », la petite lanterne éteinte, puis « à deux. » ———
  const hookOut = ease.in(seg(t, T.name - 0.35, T.name));
  if (t < T.name) {
    g.save();
    g.globalAlpha = 1 - hookOut;
    g.font = `600 112px ${TITLE}`;
    const w1 = g.measureText(COPY.hook + ' ').width, w2 = g.measureText(COPY.two).width;
    const wAlone = w1 - g.measureText(' ').width;
    const x0 = lerp((W - wAlone) / 2, (W - w1 - w2) / 2, ease.inOut(seg(t, T.big + 0.1, T.lit + 0.1))), y0 = 470 - hookOut * 60;
    g.restore();
    const a = 1 - hookOut;
    g.save(); g.globalAlpha = a;
    line(COPY.hook, x0, y0, 112, C.ink, t, T.line, null);
    // « à deux. » arrive avec la grande lanterne, dans la couleur de la lumière.
    const k2 = ease.back(seg(t, T.lit, T.lit + 0.42));
    if (k2 > 0) {
      g.globalAlpha = a * clamp01(k2 * 2);
      g.font = `600 112px ${TITLE}`; g.fillStyle = C.goldDeep; g.textAlign = 'left';
      g.fillText(COPY.two, x0 + w1, y0 + (1 - k2) * 30);
    }
    g.restore();
  }

  // ——— Les deux lanternes : toujours à l'image, elles raccordent tous les plans. ———
  // Leurs places : sous l'accroche puis sous le nom, sous les phrases du téléphone, puis au centre pour la fin.
  // La petite reste à gauche de la grande : elles ne se croisent jamais, et ne passent sur aucun mot.
  const spots = {
    hook: { small: [885, 820], big: [1040, 820], s: 1.0 },
    side: { small: [215, 930], big: [345, 930], s: 0.82 },
    end: { small: [838, 560], big: [990, 560], s: 1.0 }
  };
  const smallLit = t >= T.lit;
  let small, big, scale = 1;
  {
    // La petite : elle attend seule, puis suit la grande de place en place.
    const enter = ease.out5(seg(t, T.line + 0.2, T.line + 0.8));
    small = { x: spots.hook.small[0], y: spots.hook.small[1] + (1 - enter) * 400, sx: 1, sy: 1 };
    const wake = seg(t, T.lit, T.lit + 0.36);
    if (wake > 0 && wake < 1) { small.y -= Math.sin(wake * Math.PI) * 46; small.sy = 1 + Math.sin(wake * Math.PI) * 0.08; }
    // La grande : elle arrive d'un bond par la droite et se pose à côté.
    big = hop(t, T.big, T.lit, 2150, 800, spots.hook.big[0], spots.hook.big[1], 300);
    scale = spots.hook.s;
    const moves = [[T.phone - 0.1, T.phone + 0.5, 'hook', 'side', 0.6], [T.out, T.out + 0.6, 'side', 'end', 1]];
    for (const [a, b, from, to, high] of moves) {
      if (t < a) break;
      const A = spots[from], B = spots[to];
      // Celle qui est du côté où l'on va part la première.
      const right = B.big[0] > A.big[0], ds = right ? 0.08 : 0, db = right ? 0 : 0.08;
      small = hop(t, a + ds, b + ds, A.small[0], A.small[1], B.small[0], B.small[1], 150 * high);
      big = hop(t, a + db, b + db, A.big[0], A.big[1], B.big[0], B.big[1], 190 * high);
      scale = lerp(A.s, B.s, ease.inOut(seg(t, a, b)));
    }
  }
  // Elles fêtent l'étoile et la lanterne allumée, et battent la mesure pendant la partie téléphone.
  const cheer = Math.max(seg(t, T.bravo, T.bravo + 0.25) * (1 - seg(t, T.night - 0.3, T.night)), seg(t, T.lantern, T.lantern + 0.25) * (1 - seg(t, T.out - 0.2, T.out)),
                         seg(t, T.end + 0.3, T.end + 0.6));
  const beat = t > T.phone + 0.6 && t < T.out ? Math.abs(Math.sin((t * 2) * Math.PI)) * 6 : 0;
  const jump = (at, h) => { const k = seg(t, at, at + 0.42); return k > 0 && k < 1 ? Math.sin(k * Math.PI) * h : 0; };
  const joy = jump(T.name + 0.1, 44) + jump(T.bravo + 0.05, 70) + jump(T.lantern + 0.05, 70);

  // ——— 2. Le nom, à la place de l'accroche, au-dessus des lanternes. ———
  if (t >= T.name && t < T.phone + 0.3) {
    const out = ease.in(seg(t, T.phone - 0.3, T.phone));
    g.save(); g.globalAlpha = 1 - out;
    const word = 'AyahDuo';
    g.font = `600 190px ${TITLE}`; g.textBaseline = 'alphabetic'; g.textAlign = 'left';
    let x = (W - g.measureText(word).width) / 2;
    for (let i = 0; i < word.length; i++) {
      const k = ease.back(seg(t, T.name + 0.1 + i * 0.045, T.name + 0.48 + i * 0.045));
      const wch = g.measureText(word[i]).width;
      if (k > 0) {
        g.globalAlpha = (1 - out) * clamp01(k * 2.2);
        g.fillStyle = i < 4 ? C.ink : C.skyDeep;
        g.fillText(word[i], x, 480 + (1 - k) * 70 - out * 50);
      }
      x += wch;
    }
    g.restore();
  }

  // ——— 3. Le téléphone et ses phrases. ———
  const up = ease.out5(seg(t, T.phone, T.phone + 0.7)), away = ease.in(seg(t, T.out - 0.1, T.out + 0.45));
  let box = null;
  if (up > 0 && away < 1) {
    const cy = PY + (1 - up) * 1100 + away * 1150;
    box = phone(PX, cy, t);
    tap(box, TAPS.start, t, T.start); tap(box, TAPS.next, t, T.next); tap(box, TAPS.rec, t, T.rec);
    tap(box, TAPS.star, t, T.star); tap(box, TAPS.day, t, T.day); tap(box, TAPS.light, t, T.light);
    // Le micro écoute : des anneaux corail autour du bouton.
    if (t > T.rec && t < T.parent) {
      const x = box.x + TAPS.rec[0] * box.w, y = box.y + TAPS.rec[1] * box.h;
      for (let i = 0; i < 2; i++) {
        const k = ((t - T.rec) * 1.0 + i * 0.5) % 1;
        g.save(); g.globalAlpha = 0.5 * (1 - k); g.strokeStyle = C.coral; g.lineWidth = 6;
        g.beginPath(); g.arc(x, y, 44 + k * 60, 0, 7); g.stroke(); g.restore();
      }
    }
  }
  for (let i = 0; i < LINES.length; i++) {
    const [a, b] = LINES[i];
    if (t < a - 0.1 || t > b + 0.1) continue;
    line(COPY.lines[i], 150, 480, i === 0 || i === 4 ? 74 : 104, i === 5 ? C.goldDeep : C.ink, t, a, b);
  }
  if (t >= T.night + 0.55 && t < T.out + 0.2) {
    line(COPY.night[0], 150, 410, 84, C.white, t, T.night + 0.6, T.out);
    line(COPY.night[1], 150, 520, 84, C.gold, t, T.night + 0.95, T.out);
  }

  // Les confettis du « Bravo » : ils partent du téléphone.
  if (t >= T.bravo && t < T.bravo + 2.2) {
    const k = seg(t, T.bravo, T.bravo + 2.2), colors = [C.gold, C.sky, C.coral, C.mint, C.violet, C.pink];
    g.save();
    for (let i = 0; i < 64; i++) {
      const ang = -Math.PI / 2 + (rand(i) - 0.5) * 2.5, sp = 500 + rand(i + 50) * 900, tt = k * 2.2;
      // Ils restent autour du téléphone : ils ne passent pas sur la phrase.
      const x = PX + Math.cos(ang) * sp * tt * 0.3, y = PY - 260 + Math.sin(ang) * sp * tt * 0.62 + 520 * tt * tt;
      g.globalAlpha = clamp01(1.25 - k * 1.25);
      g.fillStyle = colors[i % 6];
      g.translate(x, y); g.rotate(rand(i + 9) * 6 + tt * (3 + rand(i + 3) * 5));
      g.beginPath(); g.roundRect(-12, -7, 24, 14, 4); g.fill();
      g.setTransform(1, 0, 0, 1, 0, 0);
    }
    g.restore();
  }

  // Les lanternes, par-dessus le fond et à côté du téléphone.
  const glow = seg(t, T.lit, T.lit + 0.4);
  const k1 = 210 * scale;
  lantern(big.x, big.y - beat - joy, k1, { sx: big.sx, sy: big.sy, lit: true, eyes: cheer > 0.5 ? 'happy' : 'open', cheer, wave: seg(t, T.lit - 0.1, T.lit + 0.15) * (1 - seg(t, T.name, T.name + 0.3)),
                                           glow: t >= T.end ? seg(t, T.end, T.end + 0.5) : 0, night });
  lantern(small.x, small.y - beat * 0.8 - joy * 0.8, k1 * 0.62, { sx: small.sx, sy: small.sy, cap: C.coral, capDeep: C.coralDeep, lit: smallLit, eyes: !smallLit ? 'sleep' : cheer > 0.5 ? 'happy' : 'open',
                                                                  cheer, glow: glow * (1 - seg(t, T.phone - 0.35, T.phone - 0.1)), night });

  // ——— 4. L'étoile : elle sort du téléphone, et la nuit part d'elle. ———
  if (t >= T.fly && t < T.night + 1.0) {
    const k = seg(t, T.fly, T.fly + 0.8), gone = seg(t, T.night + 0.1, T.night + 0.8);
    const r = lerp(34, 120, ease.out(k)) * (1 - ease.inOut(gone));
    if (r > 1) star(starAt.x, starAt.y, r, C.gold, k * Math.PI * 2 * 0.8 + gone * 1.2);
  }

  // ——— 5. La fin : les deux lanternes allumées, le nom, la signature. ———
  if (t >= T.end) {
    g.save();
    g.textAlign = 'center'; g.textBaseline = 'alphabetic';
    const k = ease.out5(seg(t, T.end, T.end + 0.6));
    g.globalAlpha = clamp01(seg(t, T.end, T.end + 0.3));
    g.font = `600 150px ${TITLE}`; g.fillStyle = C.white;
    g.fillText('AyahDuo', W / 2, 770 + (1 - k) * 50);
    g.restore();
    line(COPY.sign, W / 2, 860, 56, C.gold, t, T.sign, null, { align: 'center' });
    line(COPY.small, W / 2, 930, 32, C.nightText, t, T.sign + 0.5, null, { align: 'center', face: TEXT, weight: 700 });
  }
}
