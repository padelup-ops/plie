// SAVEGIF : le film de lancement. 24,5 secondes, 1920 × 1080, 60 images par seconde.
// Une seule règle visuelle : la pastille « GIF » du nom EST le GIF. Elle file hors d'une phrase (le GIF qu'on
// a vu passer), revient s'amarrer à « Save » (le nom), entre dans l'app comme un lien collé, s'ouvre en GIF,
// se coupe, s'accélère, part dans une conversation, puis redevient la pastille du nom.
// Chaque image est une fonction de son numéro : draw(f) ne dépend d'aucune image précédente.
// Les écrans du téléphone sont des captures de la vraie app, prises sur le simulateur avec les seuls GIFs de
// démonstration (film/shots). Le GIF « Bravo » est redessiné ici d'après le fichier exporté par l'app, pour
// rester net et animé ; les appuis, la poignée de coupe et les puces choisies sont dessinés par-dessus.

const W = 1920, H = 1080;
export const FPS = 60;
export const DURATION = 24.5;
export const FRAMES = Math.round(DURATION * FPS);
// Premières images de plans : aucune coupe franche, tout est raccordé par la pastille.
export const CUTS = [];

const C = { lime: '#9fe870', forest: '#163300', mist: '#f2f2f2', white: '#ffffff', gif: '#1b4001', dot: '#b2f67f', grey: '#737373', key: '#a3a3a3' };
const FACE = '"Inter Display", Inter, sans-serif';
const UI = 'Inter, sans-serif';
// La langue : « ?lang=en » dans le lecteur, ou l'attribut lang de la page (en.html, que build.sh fabrique pour le rendu).
const LANG = (new URLSearchParams(location.search).get('lang') || document.documentElement.lang) === 'en' ? 'en' : 'fr';
const COPY = {
  fr: { hook: ['Tu as vu passer un', '.'], lines: ['Colle le lien.', 'Garde-le.', 'À la bonne taille.', 'Coupe.', 'Accélère.', 'Dans ton clavier.'],
        sign: 'Ne le laisse plus passer.', sizes: ['Sans limite', 'Discord · 10 MB', 'X · 15 MB'], chips: [[36, 332], [351, 735], [754, 1016]] },
  en: { hook: ['You saw a', 'go by.'], lines: ['Paste the link.', 'Keep it.', 'The right size.', 'Trim it.', 'Speed it up.', 'Right in your keyboard.'],
        sign: 'Don’t let it go by again.', sizes: ['No limit', 'Discord · 10 MB', 'X · 15 MB'], chips: [[36, 268], [287, 671], [690, 952]] }
}[LANG];

// ——— Le temps, en secondes. Pulsation à 120 : un temps = 0,5 s, et chaque appui tombe sur un temps. ———
export const T = {
  line: 0.05,                      // la phrase monte
  pop: 0.5,                        // la pastille se pose dans la phrase
  pass: 1.5,                       // elle file vers la droite
  fall: 2.0,                       // ce qui reste de la phrase tombe
  back: 2.45, dock: 3.0,           // elle revient par la gauche, découvre « Save » et s'amarre
  flood: 4.25,                     // le vert clair part de la pastille
  phone: 4.6,                      // le téléphone monte
  paste: 5.5,                      // appui sur « Coller »
  detail: 6.0,                     // l'écran du GIF
  keep: 7.5,                       // appui sur « Enregistrer dans Photos »
  sizes: [9.5, 10.5],              // Discord, puis X
  edit: 11.5,                      // appui sur « Éditer »
  trim: [12.5, 13.1],              // la poignée droite glisse
  speed: 14.0,                     // appui sur 1.5×
  chat: 15.5,                      // la conversation, avec le clavier SaveGIF
  touch: 16.5, field: 17.0, send: 17.5,
  out: 18.5,                       // le GIF sort du téléphone, vient au centre et joue seul
  pill: 20.0,                      // il redevient la pastille
  night: 20.45,                    // le vert sombre revient
  name: 21.0,                      // le nom
  sign: 22.0                       // la signature
};
// Les phrases de la partie téléphone : [début, fin].
const LINES = [[5.0, 7.0], [7.0, 9.0], [9.0, 11.6], [11.8, 14.0], [14.0, 15.5], [15.75, 18.6]];

const clamp01 = x => (x < 0 ? 0 : x > 1 ? 1 : x);
const lerp = (a, b, k) => a + (b - a) * k;
const seg = (t, a, b) => clamp01((t - a) / (b - a));
const ease = {
  in: k => k * k * k,
  out: k => 1 - (1 - k) ** 3,
  out5: k => 1 - (1 - k) ** 5,
  inOut: k => (k < 0.5 ? 4 * k ** 3 : 1 - ((-2 * k + 2) ** 3) / 2),
  back: k => { const c = 1.9; return 1 + (c + 1) * (k - 1) ** 3 + c * (k - 1) ** 2; }
};

export const canvas = document.getElementById('film');
canvas.width = W; canvas.height = H;
const g = canvas.getContext('2d', { alpha: false });
g.imageSmoothingQuality = 'high';

const shots = {};
export const ready = (async () => {
  await Promise.all([
    ...['home', 'detail', 'editor', 'keyboard'].map(async name => {
      const img = new Image(); img.src = `shots/${LANG}/${name}.png`; await img.decode(); shots[name] = img;
    }),
    ...[500, 600, 800].map(w => document.fonts.load(`${w} 100px "Inter Display"`, 'SaveGIF BRAVO Àéè’')),
    ...[500, 600].map(w => document.fonts.load(`${w} 40px Inter`, 'Discord · 10 MB 1.5×'))
  ]);
})();

// ——— Outils de dessin ———
function setFont(size, weight, face = FACE, track = -0.02) {
  g.font = `${weight} ${size}px ${face}`;
  g.letterSpacing = `${track * size}px`;
}
function widthOf(str, size, weight, face = FACE, track = -0.02) {
  setFont(size, weight, face, track);
  return g.measureText(str).width;
}
function type(str, x, y, { size, weight = 600, color = C.forest, align = 'left', alpha = 1, face = FACE, track = -0.02 }) {
  if (alpha <= 0) return;
  setFont(size, weight, face, track);
  g.textAlign = align; g.textBaseline = 'alphabetic';
  g.globalAlpha = alpha; g.fillStyle = color;
  g.fillText(str, x, y);
  g.globalAlpha = 1;
}
function rounded(x, y, w, h, r, color, alpha = 1) {
  g.globalAlpha = alpha; g.fillStyle = color;
  g.beginPath(); g.roundRect(x, y, w, h, Math.max(0, Math.min(r, w / 2, h / 2))); g.fill();
  g.globalAlpha = 1;
}
const CAP = 0.727;                 // hauteur de capitale d'Inter, en cadratins

// La pastille du nom : un cartouche arrondi, « GIF » dedans. `size` est le corps du mot.
function pillBox(size) {
  return { w: widthOf('GIF', size, 800) + 0.4 * size, h: 1.13 * size, r: 0.3 * size };
}
function pill(cx, cy, size, { fill = C.lime, ink = C.forest, alpha = 1, stretch = 1, inkAlpha = 1 } = {}) {
  if (alpha <= 0 || size <= 0) return;
  const { w, h, r } = pillBox(size);
  g.save();
  g.translate(cx, cy); g.scale(stretch, 1 / Math.sqrt(stretch));
  rounded(-w / 2, -h / 2, w, h, r, fill, alpha);
  type('GIF', 0, CAP * size / 2, { size, weight: 800, color: ink, align: 'center', alpha: alpha * inkAlpha });
  g.restore();
}
// Le nom : « Save » puis la pastille. Rend la géométrie pour que la pastille puisse y revenir.
function nameBox(cx, cy, size) {
  const ws = widthOf('Save', size, 800), gap = 0.1 * size, p = pillBox(size);
  const x0 = cx - (ws + gap + p.w) / 2;
  return { saveX: x0, base: cy + CAP * size / 2, pillX: x0 + ws + gap + p.w / 2, pillY: cy, ws, p };
}

// Le GIF de démonstration « Bravo », redessiné d'après le fichier que l'app exporte (480 × 480, 2 s) :
// la pastille claire balance de droite à gauche. `phase` va de 0 à 1 sur une boucle.
function bravo(x, y, side, phase, { radius = 0, alpha = 1, fade = 1 } = {}) {
  g.save();
  g.globalAlpha = alpha;
  g.beginPath(); g.roundRect(x, y, side, side, radius); g.clip();
  g.fillStyle = C.gif; g.fillRect(x, y, side, side);
  if (fade > 0) {
    const size = 0.212 * side, wide = widthOf('BRAVO', size, 800, FACE, 0);
    g.save();
    g.translate(x + side / 2, y + 0.377 * side); g.scale((0.733 * side) / wide, 1);
    type('BRAVO', 0, 0, { size, weight: 800, color: C.white, align: 'center', track: 0, alpha: alpha * fade });
    g.restore();
    const s = Math.sin(2 * Math.PI * phase);
    g.globalAlpha = alpha * fade; g.fillStyle = C.dot;
    g.beginPath(); g.arc(x + (0.5 + 0.3 * s) * side, y + (0.818 - 0.2495 * Math.abs(s)) * side, 0.092 * side, 0, 7); g.fill();
  }
  g.restore();
}
const loop = t => (t / 2) % 1;     // le GIF tourne en 2 s, sur l'horloge du film

// Un appui : un point qui s'efface et un anneau qui s'ouvre. Coordonnées du repère courant.
function tap(x, y, t, at, { color = C.forest, scale = 1 } = {}) {
  const k = (t - at) / 0.45;
  if (k < 0 || k > 1) return;
  g.save();
  g.globalAlpha = 0.34 * (1 - seg(k, 0.25, 0.7)); g.fillStyle = color;
  g.beginPath(); g.arc(x, y, 42 * scale * (0.8 + 0.2 * ease.out(seg(k, 0, 0.3))), 0, 7); g.fill();
  g.globalAlpha = 0.55 * (1 - k); g.strokeStyle = color; g.lineWidth = 7 * scale;
  g.beginPath(); g.arc(x, y, scale * lerp(44, 130, ease.out(k)), 0, 7); g.stroke();
  g.restore();
}

// ——— Le fond : sombre, puis clair à partir de la pastille, puis sombre à nouveau ———
const FLOOD = 0.6;
function ground(t, first, last) {
  const reach = 2300;
  if (t < T.flood) { g.fillStyle = C.forest; g.fillRect(0, 0, W, H); return; }
  if (t < T.night) {
    const k = ease.inOut(seg(t, T.flood, T.flood + FLOOD));
    g.fillStyle = k < 1 ? C.forest : C.lime; g.fillRect(0, 0, W, H);
    if (k < 1) { g.fillStyle = C.lime; g.beginPath(); g.arc(first.pillX, first.pillY, reach * k, 0, 7); g.fill(); }
    return;
  }
  const k = ease.inOut(seg(t, T.night, T.night + FLOOD));
  g.fillStyle = k < 1 ? C.lime : C.forest; g.fillRect(0, 0, W, H);
  if (k < 1) { g.fillStyle = C.forest; g.beginPath(); g.arc(last.pillX, last.pillY, reach * k, 0, 7); g.fill(); }
}

// ——— Acte 1 : la phrase, la pastille qui file, le nom ———
const HOOK = 96, HOOK_PILL = 82, NAME = 150;
function hook(t, first) {
  if (t >= T.flood + FLOOD) return;
  const [before, after] = COPY.hook;
  const wb = widthOf(before, HOOK, 600), p = pillBox(HOOK_PILL), wa = widthOf(after, HOOK, 600);
  const gapA = 0.27 * HOOK, gapB = after.length > 1 ? 0.27 * HOOK : 0.06 * HOOK;
  const x0 = (W - (wb + gapA + p.w + gapB + wa)) / 2, base = H / 2 + CAP * HOOK / 2;
  const home = x0 + wb + gapA + p.w / 2;

  // La phrase : elle monte de derrière sa ligne, puis tombe quand la pastille l'a quittée.
  if (t < T.fall + 0.4) {
    const up = ease.out5(seg(t, T.line, T.line + 0.4)), down = ease.in(seg(t, T.fall, T.fall + 0.35));
    g.save();
    g.beginPath(); g.rect(0, base - HOOK * 0.96, W, HOOK * 1.22); g.clip();
    const y = base + HOOK * 1.1 * (1 - up) + HOOK * 1.3 * down;
    type(before, x0, y, { size: HOOK, color: C.mist });
    type(after, x0 + wb + gapA + p.w + gapB, y, { size: HOOK, color: C.mist });
    g.restore();
  }

  // La pastille : elle se pose, prend son élan, file, puis revient par la gauche comme un GIF qui boucle.
  const name = first;
  if (t < T.pass + 0.5) {
    const land = ease.back(seg(t, T.pop - 0.1, T.pop + 0.16));
    const wind = ease.inOut(seg(t, T.pass - 0.2, T.pass)) * (1 - seg(t, T.pass, T.pass + 0.06));
    const go = ease.in(seg(t, T.pass, T.pass + 0.4));
    const x = home - 26 * wind + (W + 400 - home) * go;
    if (land > 0) pill(x, H / 2, HOOK_PILL * land, { stretch: 1 - 0.08 * wind + 0.9 * Math.sin(Math.PI * Math.min(1, go * 1.4)) * (go > 0 ? 1 : 0) });
  } else if (t >= T.back) {
    const k = seg(t, T.back, T.dock), come = ease.out5(k);
    const settle = 1 - Math.exp(-(t - T.dock) / 0.07);
    const x = t < T.dock ? lerp(-400, name.pillX + 18, come) : name.pillX + 18 * (1 - settle);
    const size = lerp(HOOK_PILL, NAME, ease.out(k));
    const lit = seg(t, T.flood, T.flood + 0.16);          // la pastille s'inverse quand le clair se répand
    // « Save » se découvre dans le sillage de la pastille, puis s'inverse avec le fond.
    const edge = x - pillBox(size).w / 2 - 0.1 * size * 0.4;
    const leave = ease.in(seg(t, T.phone, T.phone + 0.35));
    g.save();
    g.beginPath(); g.rect(0, 0, Math.max(0, edge), H); g.clip();
    type('Save', name.saveX, name.base - 46 * leave, { size: NAME, weight: 800, color: C.mist, alpha: 1 - leave });
    if (t >= T.flood) {
      const r = 2300 * ease.inOut(seg(t, T.flood, T.flood + FLOOD));
      g.beginPath(); g.arc(name.pillX, name.pillY, r, 0, 7); g.clip();
      type('Save', name.saveX, name.base - 46 * leave, { size: NAME, weight: 800, color: C.forest, alpha: 1 - leave });
    }
    g.restore();
    if (t < T.phone) {
      const speed = t < T.dock ? (1 - k) ** 4 : 0;
      pill(x, name.pillY, size, { fill: mix(C.lime, C.forest, lit), ink: mix(C.forest, C.lime, lit), stretch: 1 + 0.8 * speed });
    }
  }
}
// Un mélange de deux couleurs, écrites « #rrggbb » ou « rgb(r,g,b) ».
function rgb(c) {
  return c[0] === '#' ? [1, 3, 5].map(i => parseInt(c.slice(i, i + 2), 16)) : c.match(/\d+/g).map(Number);
}
function mix(a, b, k) {
  const pa = rgb(a), pb = rgb(b);
  return `rgb(${pa.map((v, i) => Math.round(lerp(v, pb[i], k))).join(',')})`;
}

// ——— Acte 2 : le téléphone. Les captures font 1242 × 2688 ; elles sont montrées à 50 %. ———
const S = 0.5, PW = 1242 * S, PH = 2688 * S, PX = 1110, BEZEL = 13;
const CAM = { top: 1040, low: 1648, editor: 1150 };       // la hauteur de capture placée au milieu de l'image
function camera(t) {
  let y = lerp(CAM.top, CAM.low, ease.inOut(seg(t, T.keep - 0.6, T.keep - 0.1)));
  y = lerp(y, CAM.editor, ease.inOut(seg(t, T.edit + 0.05, T.edit + 0.55)));
  return lerp(y, CAM.low, ease.inOut(seg(t, T.chat - 0.1, T.chat + 0.4)));
}
const PUSH = 0.36;
function phoneLift(t) {
  return (1 - ease.back(seg(t, T.phone, T.phone + 0.6))) * 1250 + ease.in(seg(t, T.out + 0.05, T.out + 0.55)) * 1400;
}
// Le point de l'écran (pixels du film) où tombe un point de la capture.
function onScreen(x, y, t) {
  return [PX + x * S, H / 2 + (y - camera(t)) * S + phoneLift(t)];
}

// La pastille-lien : elle attend près du téléphone, puis l'appui sur « Coller » l'envoie dans le champ.
const LINK = { x: 160, y: 687, size: 54 };                // sa place dans le champ, en pixels de capture
function linkPill(t, first) {
  if (t < T.phone || t >= T.paste + 0.34) return;
  const wait = [900, 318], [fx, fy] = onScreen(LINK.x, LINK.y, t);
  const a = ease.inOut(seg(t, T.phone, T.phone + 0.5)), b = ease.inOut(seg(t, T.paste + 0.02, T.paste + 0.34));
  const bob = Math.sin((t - T.phone) * 2 * Math.PI / 1.0) * 7 * (1 - b);
  const x = lerp(lerp(first.pillX, wait[0], a), fx, b), y = lerp(lerp(first.pillY, wait[1], a), fy, b) + bob * a;
  pill(x, y, lerp(lerp(NAME, 74, a), LINK.size * S, b), { fill: C.forest, ink: C.lime });
}

function screenHome(t) {
  g.drawImage(shots.home, 0, 0);
  if (t >= T.paste + 0.34) {
    rounded(70, 646, 800, 84, 20, C.mist);
    pill(LINK.x, LINK.y, LINK.size, { fill: C.forest, ink: C.lime });
  }
  tap(1052, 688, t, T.paste, { scale: 2 });
}

// Une puce de choix redessinée dans son état du moment (la capture ne montre que l'état de départ).
function chip(x0, x1, y0, y1, label, on, size = 35) {
  rounded(x0 - 8, y0 - 8, x1 - x0 + 17, y1 - y0 + 17, 68, C.white);          // efface aussi le liseré de l'ancienne puce
  rounded(x0, y0, x1 - x0 + 1, y1 - y0 + 1, 60, on ? C.lime : C.mist);
  type(label, (x0 + x1 + 1) / 2, (y0 + y1) / 2 + 0.36 * size, { size, weight: 600, color: on ? C.forest : C.grey, align: 'center', face: UI, track: -0.01 });
}
// Les puces de taille cible n'ont pas la même largeur dans les deux langues : COPY.chips donne leurs bords.
const mid = i => (COPY.chips[i][0] + COPY.chips[i][1]) / 2;
function screenDetail(t) {
  g.drawImage(shots.detail, 0, 0);
  bravo(60, 354, 1122, loop(t));
  const chosen = t < T.sizes[0] ? 0 : t < T.sizes[1] ? 1 : 2;
  if (chosen) COPY.chips.forEach(([x0, x1], i) => chip(x0, x1, 1921, 2018, COPY.sizes[i], i === chosen));
  // L'appui sur le grand bouton : il s'éclaire un instant.
  const press = seg(t, T.keep, T.keep + 0.08) * (1 - seg(t, T.keep + 0.08, T.keep + 0.4));
  if (press > 0) rounded(36, 2054, 1170, 151, 76, C.lime, 0.28 * press);
  tap(620, 2129, t, T.keep, { color: C.white, scale: 2 });
  tap(mid(1), 1970, t, T.sizes[0], { scale: 2 });
  tap(mid(2), 1970, t, T.sizes[1], { scale: 2 });
  tap(173, 2321, t, T.edit, { scale: 2 });
}

// L'éditeur. La part gardée du GIF va de 0 à `kept` (1 = tout) ; la poignée droite la raccourcit.
const STRIP = { x0: 36, x1: 1205, y0: 1297, y1: 1458 };
function kept(t) { return lerp(1, 0.5, ease.inOut(seg(t, T.trim[0], T.trim[1]))); }
// Où en est l'aperçu : il suit la poignée pendant qu'elle glisse, puis boucle sur la part gardée.
function editorPhase(t) {
  if (t < T.trim[0]) return loop(t);
  if (t < T.trim[1] + 0.1) return kept(t) % 1;
  const from = T.trim[1] + 0.1;
  const played = (Math.min(t, T.speed) - from) + Math.max(0, t - T.speed) * 1.5;   // en secondes de GIF
  return (played % 1) / 2;                                                        // la part gardée dure 1 s
}
function screenEditor(t) {
  g.drawImage(shots.editor, 0, 0);
  // L'aperçu : le même GIF que sur l'écran d'avant, au cadre 1:1 que la capture montre choisi.
  rounded(36, 307, 1170, 874, 64, C.mist);
  bravo(190, 312, 862, editorPhase(t));
  // La bande : huit instants du GIF, la part gardée encadrée, le reste voilé.
  const { x0, x1, y0, y1 } = STRIP, h = y1 - y0 + 1, k = kept(t);
  g.fillStyle = C.white; g.fillRect(x0 - 6, y0 - 6, x1 - x0 + 13, h + 12);
  g.save();
  g.beginPath(); g.roundRect(x0, y0, x1 - x0 + 1, h, 34); g.clip();
  const cell = (x1 - x0 + 1) / 8;
  for (let i = 0; i < 8; i++) bravo(x0 + i * cell, y0 + (h - cell) / 2, cell, (i + 0.5) / 8);
  const right = lerp(x0, x1 + 1, k);
  g.fillStyle = 'rgba(255,255,255,0.72)'; g.fillRect(right, y0, x1 + 1 - right, h);
  g.restore();
  g.strokeStyle = C.forest; g.lineWidth = 11; g.lineJoin = 'round';
  g.beginPath(); g.roundRect(x0 + 5.5, y0 + 5.5, right - x0 - 11, h - 11, 30); g.stroke();
  for (const x of [x0 + 4, right - 34]) {
    rounded(x, y0 + 4, 30, h - 8, 15, C.forest);
    rounded(x + 12, y0 + h / 2 - 22, 6, 44, 3, C.lime);
  }
  // La durée gardée, à la place de celle de la capture.
  g.fillStyle = C.white; g.fillRect(900, 1222, 306, 66);
  const seconds = (Math.round(k * 20) / 10).toFixed(1);
  type(`0.0 – ${seconds} s`, 1186, 1272, { size: 35, weight: 600, color: C.grey, align: 'right', face: UI, track: 0 });
  // Le doigt sur la poignée.
  const hold = seg(t, T.trim[0] - 0.12, T.trim[0]) * (1 - seg(t, T.trim[1] + 0.05, T.trim[1] + 0.25));
  if (hold > 0) {
    g.globalAlpha = 0.34 * hold; g.fillStyle = C.forest;
    g.beginPath(); g.arc(right - 19, y0 + h / 2, 84, 0, 7); g.fill(); g.globalAlpha = 1;
  }
  // La vitesse : 1× dans la capture, 1.5× après l'appui.
  if (t >= T.speed) { chip(227, 356, 1772, 1869, '1×', false); chip(375, 541, 1773, 1868, '1.5×', true); }
  tap(458, 1821, t, T.speed, { scale: 2 });
}

// La conversation. Au-dessus du champ, tout remonte quand le GIF part ; le clavier ne bouge pas.
const CHAT = { split: 1548, side: 420, right: 1199, bottom: 1521, rise: 444 };
const KEY_TILE = { x: 30, y: 1860, side: 273 };
function screenChat(t) {
  const sent = ease.out5(seg(t, T.send, T.send + 0.4));
  g.fillStyle = C.white; g.fillRect(0, 0, 1242, CHAT.split);
  g.drawImage(shots.keyboard, 0, 0, 1242, CHAT.split, 0, -CHAT.rise * sent, 1242, CHAT.split);
  g.drawImage(shots.keyboard, 0, CHAT.split, 1242, 2688 - CHAT.split, 0, CHAT.split, 1242, 2688 - CHAT.split);
  // Le GIF touché dans le clavier : un cerne, le temps de l'appui.
  const ring = seg(t, T.touch, T.touch + 0.06) * (1 - seg(t, T.touch + 0.25, T.touch + 0.6));
  if (ring > 0) {
    g.globalAlpha = ring; g.strokeStyle = C.lime; g.lineWidth = 14;
    g.beginPath(); g.roundRect(KEY_TILE.x + 3, KEY_TILE.y + 3, KEY_TILE.side - 6, KEY_TILE.side - 6, 34); g.stroke(); g.globalAlpha = 1;
  }
  // Collé dans le champ : une vignette, et la flèche d'envoi qui s'allume.
  if (t >= T.field + 0.1 && t < T.send + 0.4) {
    const k = ease.back(seg(t, T.field + 0.1, T.field + 0.32)), away = seg(t, T.send, T.send + 0.12);
    rounded(64, 1590, 330, 78, 12, C.white);
    if (away < 1) {
      const side = 88 * k;
      bravo(118 - side / 2, 1629 - side / 2, side, loop(t), { radius: 14 * k, alpha: 1 - away });
    }
    const lit = seg(t, T.field + 0.1, T.field + 0.25) * (1 - seg(t, T.send + 0.1, T.send + 0.35));
    g.globalAlpha = lit; g.fillStyle = C.forest;
    g.beginPath(); g.arc(1144, 1630, 49, 0, 7); g.fill();
    g.strokeStyle = C.white; g.lineWidth = 9; g.lineCap = 'round'; g.lineJoin = 'round';
    g.beginPath(); g.moveTo(1144, 1654); g.lineTo(1144, 1607); g.moveTo(1124, 1627); g.lineTo(1144, 1607); g.lineTo(1164, 1627); g.stroke();
    g.globalAlpha = 1;
  }
  // Envoyé : le GIF prend sa place dans la conversation (jusqu'à ce qu'il quitte le téléphone).
  if (t >= T.send && t < T.out) {
    const side = lerp(88, CHAT.side, sent);
    const x = lerp(118 - 44, CHAT.right - CHAT.side, sent), y = lerp(1629 - 44, CHAT.bottom - CHAT.side, sent);
    bravo(x, y, side, loop(t), { radius: lerp(14, 40, sent) });
  }
  tap(KEY_TILE.x + KEY_TILE.side / 2, KEY_TILE.y + KEY_TILE.side / 2, t, T.touch, { color: C.white, scale: 2 });
  tap(430, 1630, t, T.field, { scale: 2 });
  tap(1144, 1630, t, T.send, { color: C.white, scale: 2 });
}

function phone(t) {
  if (t < T.phone || t > T.out + 0.6) return;
  const top = H / 2 - camera(t) * S + phoneLift(t);
  g.save();
  g.shadowColor = 'rgba(22, 51, 0, 0.28)'; g.shadowBlur = 70; g.shadowOffsetY = 26;
  rounded(PX - BEZEL, top - BEZEL, PW + 2 * BEZEL, PH + 2 * BEZEL, 71, C.forest);
  g.restore();
  g.save();
  g.beginPath(); g.roundRect(PX, top, PW, PH, 58); g.clip();
  g.fillStyle = C.white; g.fillRect(PX, top, PW, PH);
  // Quel écran, et quel raccord : l'app pousse ses écrans de droite à gauche ; la conversation monte par-dessus.
  const layers = [];
  const toDetail = ease.inOut(seg(t, T.detail, T.detail + PUSH)), toEditor = ease.inOut(seg(t, T.edit + 0.1, T.edit + 0.1 + PUSH));
  const toChat = ease.out(seg(t, T.chat, T.chat + 0.5));
  if (toDetail < 1) layers.push([screenHome, -0.3 * PW * toDetail, 0, 0.18 * toDetail]);
  if (toDetail > 0 && toEditor < 1) layers.push([screenDetail, PW * (1 - toDetail) - 0.3 * PW * toEditor, 0, 0.18 * toEditor]);
  if (toEditor > 0 && toChat < 1) layers.push([screenEditor, PW * (1 - toEditor), 0, 0.3 * toChat]);
  if (toChat > 0) layers.push([screenChat, 0, 1250 * (1 - toChat), 0]);
  for (const [paint, dx, dy, dim] of layers) {
    g.save();
    g.translate(PX + dx, top + dy); g.scale(S, S);
    paint(t);
    if (dim > 0) { g.fillStyle = `rgba(22, 51, 0, ${dim})`; g.fillRect(0, 0, 1242, 2688); }
    g.restore();
  }
  g.restore();
}

// Les phrases de la partie téléphone : une seule place pour lire, à gauche du téléphone.
const LINE = 92, LINE_X = 555;
function lines(t) {
  const base = H / 2 + CAP * LINE / 2;
  LINES.forEach(([from, to], i) => {
    if (t < from || t > to) return;
    // Une phrase est sortie avant que la suivante n'entre : jamais deux lignes à lire en même temps.
    const up = ease.out5(seg(t, from, from + 0.34)), off = ease.in(seg(t, to - 0.24, to - 0.02));
    g.save();
    g.beginPath(); g.rect(0, base - LINE * 0.98, PX - 40, LINE * 1.26); g.clip();
    type(COPY.lines[i], LINE_X, base + LINE * 1.15 * (1 - up) - LINE * 1.2 * off, { size: LINE, align: 'center' });
    g.restore();
  });
}

// ——— Acte 3 : le GIF sort du téléphone, redevient la pastille, et le nom se referme ———
function finale(t, last) {
  if (t < T.out) return;
  const p = pillBox(NAME);
  if (t < T.night + 0.2) {
    // Du GIF de la conversation à la pastille.
    const [sx, sy] = onScreen(CHAT.right - CHAT.side, CHAT.bottom - CHAT.side, T.out);
    const fly = ease.inOut(seg(t, T.out, T.out + 0.55)), fold = ease.inOut(seg(t, T.pill, T.pill + 0.4));
    const big = 430;
    const w = lerp(lerp(CHAT.side * S, big, fly), p.w, fold), h = lerp(lerp(CHAT.side * S, big, fly), p.h, fold);
    const cx = lerp(lerp(sx + CHAT.side * S / 2, W / 2, fly), last.pillX, fold), cy = lerp(lerp(sy + CHAT.side * S / 2, H / 2, fly), last.pillY, fold);
    const r = lerp(lerp(40 * S, 44, fly), p.r, fold), lit = seg(t, T.night, T.night + 0.16);
    g.save();
    g.beginPath(); g.roundRect(cx - w / 2, cy - h / 2, w, h, r); g.clip();
    g.fillStyle = mix(mix(C.gif, C.forest, fold), C.lime, lit); g.fillRect(cx - w / 2, cy - h / 2, w, h);
    const inside = 1 - seg(fold, 0.15, 0.6);
    if (inside > 0) {
      const side = Math.max(w, h);
      g.globalAlpha = inside; g.translate(cx, cy); g.scale(w / side, h / side);
      bravoInk(-side / 2, -side / 2, side, loop(t));
    }
    g.restore();
    type('GIF', cx, cy + CAP * NAME / 2, { size: NAME, weight: 800, color: mix(C.lime, C.forest, lit), align: 'center', alpha: seg(fold, 0.45, 0.9) });
  } else {
    pill(last.pillX, last.pillY, NAME);
  }
  // « Save » apparaît là où le sombre arrive ; la signature monte ensuite.
  if (t >= T.night) {
    const r = 2300 * ease.inOut(seg(t, T.night, T.night + FLOOD));
    g.save();
    g.beginPath(); g.arc(last.pillX, last.pillY, r, 0, 7); g.clip();
    type('Save', last.saveX, last.base, { size: NAME, weight: 800, color: C.mist });
    g.restore();
  }
  if (t >= T.sign) {
    const up = ease.out5(seg(t, T.sign, T.sign + 0.45)), size = 64, base = last.pillY + 196;
    g.save();
    g.beginPath(); g.rect(0, base - size, W, size * 1.3); g.clip();
    type(COPY.sign, W / 2, base + size * 1.2 * (1 - up), { size, weight: 500, color: C.mist, align: 'center', track: -0.01 });
    g.restore();
  }
}
// Le mot et la pastille du GIF « Bravo », sans leur fond (pour le fondu vers la pastille du nom).
function bravoInk(x, y, side, phase) {
  const size = 0.212 * side, wide = widthOf('BRAVO', size, 800, FACE, 0), alpha = g.globalAlpha;
  g.save();
  g.translate(x + side / 2, y + 0.377 * side); g.scale((0.733 * side) / wide, 1);
  type('BRAVO', 0, 0, { size, weight: 800, color: C.white, align: 'center', track: 0, alpha });
  g.restore();
  const s = Math.sin(2 * Math.PI * phase);
  g.globalAlpha = alpha; g.fillStyle = C.dot;
  g.beginPath(); g.arc(x + (0.5 + 0.3 * s) * side, y + (0.818 - 0.2495 * Math.abs(s)) * side, 0.092 * side, 0, 7); g.fill();
}

export function draw(f) {
  const t = f / FPS;
  const first = nameBox(W / 2, H / 2, NAME), last = nameBox(W / 2, H / 2 - 44, NAME);
  g.setTransform(1, 0, 0, 1, 0, 0);
  g.globalAlpha = 1; g.shadowColor = 'transparent';
  ground(t, first, last);
  hook(t, first);
  phone(t);
  linkPill(t, first);
  lines(t);
  finale(t, last);
}
