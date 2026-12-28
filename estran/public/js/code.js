// Un estran dessiné à la main tient dans un code court, à coller dans un message.
// Octets : version, ciel, mer, relief (33 hauteurs), puis les objets par type.

const ABC = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';
export const KINDS = ['sardine', 'papier', 'chalut', 'baleine'];
export const STEP = 0.5; // un point de relief tous les demi-mètres
export const POINTS = 33;
const u8 = (v) => Math.max(0, Math.min(255, Math.round(v)));
const X = (x) => u8(x * 15); // 16 unités de large sur un octet
const Y = (y) => u8(y * 25);

export function encode(d) {
  const b = [1, d.ch, u8(d.water * 20), ...d.z.map((z) => u8(z * 25)), KINDS.indexOf(d.boat.kind), X(d.boat.x), X(d.port.x), d.port.open ? 1 : 0];
  const list = (a, f) => { b.push(a.length); a.forEach((o) => b.push(...f(o))); };
  list(d.stars, (s) => [X(s.x), Y(s.y)]);
  list(d.bridges, (s) => [X(s.x), Y(s.y)]);
  list(d.clouds, (s) => [X(s.x), u8(s.s * 100)]);
  list(d.valves, (s) => [X(s.x), s.dir > 0 ? 1 : 0]);
  list(d.castles, (s) => [X(s.x)]);
  let sum = 7; for (const v of b) sum = (sum * 31 + v) & 255;
  b.push(sum);
  let out = 'ESTRAN-';
  for (let i = 0; i < b.length; i += 3) {
    const n = (b[i] << 16) | ((b[i + 1] || 0) << 8) | (b[i + 2] || 0);
    const k = Math.min(3, b.length - i);
    for (let j = 0; j <= k; j++) out += ABC[(n >> (18 - 6 * j)) & 63];
  }
  return out;
}

export function decode(text) {
  const m = /ESTRAN-([A-Za-z0-9_-]+)/.exec(String(text).replace(/\s+/g, ''));
  if (!m || m[1].length > 400) return null;
  const b = [];
  for (let i = 0; i < m[1].length; i += 4) {
    const q = [...m[1].slice(i, i + 4)].map((c) => ABC.indexOf(c));
    const n = (q[0] << 18) | ((q[1] || 0) << 12) | ((q[2] || 0) << 6) | (q[3] || 0);
    for (let j = 0; j < q.length - 1; j++) b.push((n >> (16 - 8 * j)) & 255);
  }
  let sum = 7; for (const v of b.slice(0, -1)) sum = (sum * 31 + v) & 255;
  if (b.length < 45 || b[0] !== 1 || b[b.length - 1] !== sum) return null;
  let i = 1;
  const next = () => b[i++];
  const d = { ch: next() % 5, water: next() / 20 };
  d.z = Array.from({ length: POINTS }, () => next() / 25);
  d.boat = { kind: KINDS[next()] || 'sardine', x: next() / 15 };
  d.port = { x: next() / 15, open: next() === 1 };
  const list = (max, f) => Array.from({ length: Math.min(max, next()) }, f);
  d.stars = list(3, () => ({ x: next() / 15, y: next() / 25 }));
  d.bridges = list(3, () => ({ x: next() / 15, y: next() / 25 }));
  d.clouds = list(3, () => ({ x: next() / 15, s: next() / 100 }));
  d.valves = list(3, () => ({ x: next() / 15, dir: next() ? 1 : -1 }));
  d.castles = list(3, () => ({ x: next() / 15 }));
  return i === b.length - 1 ? d : null;
}

/** Passe du dessin de l'atelier à un niveau jouable. */
export function toLevel(d) {
  return {
    id: 'atelier', seed: 1897, ch: d.ch, w: 16, night: 180, name: { fr: '', en: '' },
    ground: d.z.map((z, i) => [i * STEP, z]), water: d.water, moon: [d.boat.x, 0],
    boats: [{ kind: d.boat.kind, x: d.boat.x }],
    ports: [d.port.open ? { x: d.port.x, r: 1, open: true } : { x: d.port.x }],
    stars: d.stars.map((s) => [s.x, s.y]),
    bridges: d.bridges.map((s) => ({ x0: s.x - 0.75, x1: s.x + 0.75, y: s.y })),
    clouds: d.clouds.map((s) => ({ x: s.x, s: s.s, w: 4, h: 0.66 })),
    valves: d.valves.map((s) => ({ x: s.x, dir: s.dir })),
    castles: d.castles.map((s) => ({ x: s.x })),
  };
}

export const blankDesign = () => ({
  ch: 1, water: 2.8,
  z: [6, 5, 3.6, 2.4, 1.5, 1.1, 0.9, 0.9, 1, 1.1, 1.4, 2, 2.9, 3.4, 3.4, 2.7, 1.9, 1.4, 1.1, 1, 0.9, 0.9, 0.9, 1, 1, 1.1, 1.3, 1.7, 2.5, 3.5, 4.6, 5.4, 5.9],
  boat: { kind: 'sardine', x: 3.4 }, port: { x: 12.4, open: false },
  stars: [{ x: 5.4, y: 3.6 }, { x: 7, y: 4.8 }, { x: 10, y: 3.8 }], bridges: [], clouds: [], valves: [], castles: [],
});
