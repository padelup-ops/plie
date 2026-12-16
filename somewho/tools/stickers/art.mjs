// SOMEWHO : the stickers. One character, a speech bubble with a face, drawn here once in SVG.
// `node tools/stickers/make.mjs` writes what the app and the server use from it:
//   app/src/stickers/art.ts   (the drawings, shown with react-native-svg)
//   server/src/stickers.js    (the names the server accepts, and the emoji an older app is sent instead)
// The drawings are the project's own: do not copy another sticker set into this file.

const INK = '#3b2b21';
const YELLOW = '#f6c445';
const CREAM = '#fffdf7';
const RED = '#e2604c';
const BLUE = '#4f7ec4';
const PINK = '#f4a79a';
const GREEN = '#8fc48a';

const S = `stroke="${INK}" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"`;
const line = (d, w = 8) => `<path d="${d}" fill="none" stroke="${INK}" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round"/>`;
const shape = (d, fill, w = 8) => `<path d="${d}" fill="${fill}" stroke="${INK}" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round"/>`;
const dot = (cx, cy, r, fill = INK) => `<circle cx="${cx}" cy="${cy}" r="${r}" fill="${fill}"/>`;
const ring = (cx, cy, r, fill, w = 8) => `<circle cx="${cx}" cy="${cy}" r="${r}" fill="${fill}" stroke="${INK}" stroke-width="${w}"/>`;
const at = (x, y, inner, rotate = 0, scale = 1) => `<g transform="translate(${x} ${y}) rotate(${rotate}) scale(${scale})">${inner}</g>`;

// The bubble: a rounded square with its tail at the bottom left, and the hard shadow of the app's buttons.
const BUBBLE = 'M84,36 H156 a50,50 0 0 1 50,50 V130 a50,50 0 0 1 -50,50 H116 L74,212 L80,180 a50,50 0 0 1 -46,-50 V86 a50,50 0 0 1 50,-50 Z';
const body = (fill = YELLOW) => `<path d="${BUBBLE}" fill="${INK}" transform="translate(7 8)"/>${shape(BUBBLE, fill, 9)}`;
const cheeks = (y = 126) => `<circle cx="74" cy="${y}" r="11" fill="${PINK}"/><circle cx="166" cy="${y}" r="11" fill="${PINK}"/>`;

const eyes = {
  dot: (y = 100) => dot(96, y, 9) + dot(144, y, 9),
  happy: (y = 104) => line(`M84,${y} q12,-15 24,0`) + line(`M132,${y} q12,-15 24,0`),
  closed: (y = 98) => line(`M84,${y} q12,11 24,0`) + line(`M132,${y} q12,11 24,0`),
  wide: (y = 98) => ring(96, y, 14, CREAM, 6) + dot(96, y, 6) + ring(144, y, 14, CREAM, 6) + dot(144, y, 6),
  up: () => ring(96, 98, 14, CREAM, 6) + dot(100, 92, 6) + ring(144, 98, 14, CREAM, 6) + dot(148, 92, 6),
  wink: () => dot(96, 100, 9) + line('M132,102 q12,-13 24,0'),
};
const heart = (fill = RED, w = 7) => shape('M0,10 C-22,-8 -12,-26 0,-14 C12,-26 22,-8 0,10 Z', fill, w);
const mouth = {
  smile: (y = 128) => line(`M104,${y} q16,16 32,0`),
  grin: (y = 124) => shape(`M98,${y} h44 a22,22 0 0 1 -44,0 Z`, INK, 6) + `<path d="M110,${y + 15} a11,8 0 0 1 20,0 a14,12 0 0 1 -20,0 Z" fill="${RED}"/>`,
  o: (y = 136) => `<ellipse cx="120" cy="${y}" rx="11" ry="13" fill="${INK}"/>`,
  sad: (y = 138) => line(`M104,${y} q16,-15 32,0`),
  flat: (y = 134) => line(`M106,${y} h28`),
  wobble: (y = 134) => line(`M102,${y} q6,-8 12,0 t12,0 t12,0`),
};

// Small things held or floating around.
const hand = shape('M0,-15 a15,15 0 1 1 -0.1,0 Z', YELLOW);
const sparkle = (fill = CREAM) => shape('M0,-16 Q3,-3 16,0 Q3,3 0,16 Q-3,3 -16,0 Q-3,-3 0,-16 Z', fill, 6);
const drop = (fill = BLUE) => shape('M0,-14 C10,0 12,8 0,14 C-12,8 -10,0 0,-14 Z', fill, 6);
const zed = line('M-9,-9 h18 l-18,18 h18', 7);
const note = shape('M-8,12 a8,7 0 1 1 -0.1,0 Z', INK, 4) + line('M0,10 V-18 l14,-5 V-9', 7);
const swish = (d) => line(d, 6);

/** The name of each sticker, the emoji an app that does not know stickers shows instead, and the drawing. */
export const STICKERS = {
  hello: {
    emoji: '👋',
    art: body() + cheeks() + eyes.dot() + mouth.grin() + at(206, 70, hand, 0, 1.15) + swish('M196,36 q10,-8 22,-4') + swish('M226,50 q8,8 6,20'),
  },
  laugh: {
    emoji: '😂',
    art: body() + cheeks(130) + eyes.happy() + mouth.grin(122) + at(60, 96, drop(), 28, 0.8) + at(180, 96, drop(), -28, 0.8),
  },
  love: {
    emoji: '❤️',
    art: body() + cheeks(130) + at(96, 102, heart(RED, 6), 0, 0.85) + at(144, 102, heart(RED, 6), 0, 0.85) + mouth.smile(130) + at(200, 44, heart(), 14, 1.15) + at(42, 34, heart(PINK, 6), -16, 0.7),
  },
  thumbs: {
    emoji: '👍',
    art:
      body() + cheeks() + eyes.wink() + mouth.smile() +
      at(196, 150, shape('M-14,-2 h10 l6,-26 a8,8 0 0 1 14,6 l-3,14 h14 a9,9 0 0 1 2,18 a9,9 0 0 1 -2,16 a9,9 0 0 1 -4,15 h-37 Z', YELLOW), 0, 1.05),
  },
  wow: {
    emoji: '😮',
    art: body() + cheeks(128) + eyes.wide() + mouth.o() + swish('M44,22 l-10,-14') + swish('M120,16 v-14') + swish('M196,22 l10,-14'),
  },
  think: {
    emoji: '🤔',
    art:
      body() + cheeks() + eyes.up() + mouth.flat() + at(150, 158, hand, 0, 1.05) +
      line('M190,32 a15,15 0 1 1 22,13 q-8,5 -8,14', 8) + dot(204, 76, 5.5),
  },
  sad: {
    emoji: '😢',
    art: body('#cfe0f2') + eyes.dot(104) + line('M82,92 l22,-7') + line('M158,92 l-22,-7') + mouth.sad() + at(160, 130, drop(), 0, 0.9),
  },
  oops: {
    emoji: '😅',
    art: body() + cheeks(130) + eyes.happy() + mouth.wobble() + at(184, 52, drop(), -18, 1.05),
  },
  thanks: {
    emoji: '🙏',
    art: body() + cheeks(130) + eyes.closed(100) + mouth.smile(126) + at(46, 40, sparkle(), 0, 1.1) + at(204, 54, sparkle(), 0, 0.85) + at(196, 196, sparkle(YELLOW), 0, 0.7),
  },
  party: {
    emoji: '🎉',
    art:
      body() + cheeks() + eyes.happy() + mouth.grin() +
      shape('M92,40 L124,-2 L150,40 Z', RED) + line('M104,24 l24,6', 6) + ring(124, 0, 9, CREAM, 6) +
      `<rect x="22" y="40" width="13" height="13" rx="3" fill="${BLUE}" transform="rotate(20 28 46)"/>` + dot(206, 34, 7, GREEN) +
      `<rect x="212" y="88" width="13" height="13" rx="3" fill="${RED}" transform="rotate(-24 218 94)"/>` + dot(22, 104, 6, RED) + dot(190, 12, 5, BLUE) + dot(50, 10, 6, GREEN),
  },
  sleepy: {
    emoji: '😴',
    art: body('#d9d2ee') + cheeks(128) + eyes.closed(102) + mouth.o(138).replace('rx="11" ry="13"', 'rx="8" ry="9"') + at(178, 40, zed, 0, 0.8) + at(204, 18, zed, 0, 1.15),
  },
  coffee: {
    emoji: '☕',
    art:
      body() + cheeks() + eyes.closed(100) + mouth.smile(126) +
      line('M176,112 q-8,-10 0,-20 t0,-20', 6) + line('M196,112 q-8,-10 0,-20', 6) +
      shape('M210,138 a17,15 0 0 1 0,32', 'none') + shape('M156,126 h56 v36 a20,20 0 0 1 -20,20 h-16 a20,20 0 0 1 -20,-20 Z', CREAM),
  },
  music: {
    emoji: '🎧',
    art:
      body() + cheeks() + eyes.happy() + mouth.smile() + line('M40,96 a80,74 0 0 1 160,0', 9) +
      shape('M26,92 h18 a8,8 0 0 1 8,8 v32 a8,8 0 0 1 -8,8 h-18 Z', RED) + shape('M214,92 h-18 a8,8 0 0 0 -8,8 v32 a8,8 0 0 0 8,8 h18 Z', RED) +
      at(214, 40, note, 8, 1) + at(30, 36, note, -10, 0.8),
  },
  world: {
    emoji: '🌍',
    art:
      body() + cheeks() + eyes.dot() + mouth.smile() + ring(176, 168, 42, BLUE) +
      `<path d="M150,150 q14,-14 28,-6 q6,10 -6,16 q-4,12 -16,8 q-10,-6 -6,-18 Z M186,176 q14,-6 22,4 q-2,14 -14,20 q-12,-6 -8,-24 Z" fill="${GREEN}" stroke="${INK}" stroke-width="5" stroke-linejoin="round"/>` +
      at(134, 176, hand, 0, 0.9),
  },
  cool: {
    emoji: '😎',
    art:
      body() + cheeks(132) + mouth.smile(134) + line('M66,92 H174', 8) +
      shape('M70,90 h40 v10 a20,18 0 0 1 -40,0 Z', INK, 6) + shape('M130,90 h40 v10 a20,18 0 0 1 -40,0 Z', INK, 6) +
      `<path d="M80,96 l10,-4 M140,96 l10,-4" stroke="${CREAM}" stroke-width="5" stroke-linecap="round"/>`,
  },
  bye: {
    emoji: '✌️',
    art:
      body() + cheeks() + eyes.wink() + mouth.grin() +
      at(200, 82, shape('M-14,6 v-10 l-8,-30 a8,8 0 0 1 15,-5 l7,24 l7,-24 a8,8 0 0 1 15,5 l-8,30 v10 a14,14 0 0 1 -28,0 Z', YELLOW), 8, 1),
  },
};

export const svg = (art, size = 240) =>
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="-6 -22 252 252" width="${size}" height="${size}">${art}</svg>`;
