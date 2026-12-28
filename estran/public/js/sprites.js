// Les figures, dessinées une fois sur une planche (atlas) puis tamponnées par WebGL.
// Chaque figure est peinte en unités du monde, y vers le bas, origine à son point d'ancrage.

import { rng } from './solver.js';

const css = (c, a = 1) => `rgba(${c.map((v) => Math.round(Math.min(1, v) * 255)).join(',')},${a})`;
const mix = (a, b, t) => a.map((v, i) => v + (b[i] - v) * t);

/** Remplit un tracé puis le cerne d'un trait d'encre. */
function shape(g, fill, ink, lw, path) {
  g.beginPath();
  path(g);
  if (fill) { g.fillStyle = fill; g.fill(); }
  if (ink) { g.strokeStyle = ink; g.lineWidth = lw; g.lineJoin = 'round'; g.lineCap = 'round'; g.stroke(); }
}
const poly = (...pts) => (g) => { pts.forEach(([x, y], i) => (i ? g.lineTo(x, y) : g.moveTo(x, y))); g.closePath(); };

const LW = 0.035;
const LAMP = '#ffd27a';

function boats(pal) {
  const ink = css(pal.ink);
  return {
    sardine: { w: 2.1, h: 2.3, ox: 1.05, oy: 1.75, paint(g) {
      // voiles tannées
      shape(g, '#b8452f', ink, LW, (p) => { p.moveTo(-0.06, -0.22); p.quadraticCurveTo(-0.62, -0.5, -0.5, -0.98); p.quadraticCurveTo(-0.2, -1.12, 0.16, -1.36); p.quadraticCurveTo(0.24, -0.75, 0.06, -0.22); p.closePath(); });
      shape(g, 'rgba(60,10,20,.26)', null, 0, (p) => { p.moveTo(-0.06, -0.22); p.quadraticCurveTo(-0.62, -0.5, -0.5, -0.98); p.quadraticCurveTo(-0.3, -0.62, 0.02, -0.4); p.closePath(); });
      shape(g, '#d8893f', ink, LW, (p) => { p.moveTo(0.12, -0.24); p.quadraticCurveTo(0.22, -0.7, 0.2, -1.1); p.quadraticCurveTo(0.48, -0.72, 0.68, -0.26); p.closePath(); });
      g.strokeStyle = 'rgba(40,10,10,.45)'; g.lineWidth = 0.018;
      for (const [x0, y0, x1, y1] of [[-0.52, -0.8, 0.18, -1.02], [-0.42, -0.52, 0.17, -0.68]]) { g.beginPath(); g.moveTo(x0, y0); g.lineTo(x1, y1); g.stroke(); }
      shape(g, null, ink, 0.05, (p) => { p.moveTo(0.1, 0); p.lineTo(0.17, -1.42); });
      shape(g, '#e9e2d0', ink, 0.022, poly([0.17, -1.42], [-0.12, -1.36], [0.16, -1.3]));
      // coque
      shape(g, '#1f3e52', ink, LW, (p) => { p.moveTo(-0.72, -0.3); p.quadraticCurveTo(0, -0.13, 0.78, -0.36); p.quadraticCurveTo(0.62, 0.12, 0.42, 0.24); p.lineTo(-0.5, 0.25); p.quadraticCurveTo(-0.66, 0.1, -0.72, -0.3); p.closePath(); });
      shape(g, '#a13a2d', null, 0, (p) => { p.moveTo(-0.66, 0.05); p.quadraticCurveTo(0, 0.12, 0.6, 0.04); p.quadraticCurveTo(0.52, 0.18, 0.41, 0.225); p.lineTo(-0.49, 0.235); p.quadraticCurveTo(-0.6, 0.18, -0.66, 0.05); p.closePath(); });
      shape(g, null, '#efe6cd', 0.035, (p) => { p.moveTo(-0.7, -0.22); p.quadraticCurveTo(0, -0.05, 0.75, -0.28); });
      shape(g, '#e8b98f', ink, 0.02, (p) => p.arc(-0.42, -0.45, 0.075, 0, 7));
      shape(g, '#2b4a63', ink, 0.022, (p) => { p.moveTo(-0.53, -0.2); p.quadraticCurveTo(-0.52, -0.38, -0.42, -0.38); p.quadraticCurveTo(-0.31, -0.38, -0.3, -0.18); p.closePath(); });
      shape(g, '#e7c04c', ink, 0.02, (p) => { p.ellipse(-0.42, -0.5, 0.11, 0.045, 0, Math.PI, 0); p.closePath(); });
    } },
    papier: { w: 1.4, h: 1.2, ox: 0.7, oy: 0.85, paint(g) {
      shape(g, '#f6f1e4', ink, 0.03, poly([0, -0.62], [0.27, -0.13], [-0.27, -0.13]));
      shape(g, '#d5d3d6', null, 0, poly([0, -0.6], [0.25, -0.14], [0.02, -0.14]));
      shape(g, '#fbf8ee', ink, 0.03, poly([-0.55, -0.27], [-0.27, -0.12], [0.27, -0.12], [0.55, -0.27], [0.33, 0.12], [-0.33, 0.12]));
      shape(g, '#c6c8d2', null, 0, poly([0.02, -0.1], [0.27, -0.1], [0.5, -0.22], [0.31, 0.1], [0.02, 0.1]));
      shape(g, null, 'rgba(30,40,70,.35)', 0.014, (p) => { for (let i = 0; i < 4; i++) { p.moveTo(-0.38 + i * 0.03, -0.1 + i * 0.05); p.lineTo(-0.04, -0.1 + i * 0.05); } });
      shape(g, null, ink, 0.03, poly([-0.55, -0.27], [-0.27, -0.12], [0.27, -0.12], [0.55, -0.27], [0.33, 0.12], [-0.33, 0.12]));
    } },
    chalut: { w: 2.6, h: 2.5, ox: 1.3, oy: 1.8, paint(g) {
      shape(g, null, ink, 0.045, (p) => { p.moveTo(0.42, -0.4); p.lineTo(0.42, -1.55); p.moveTo(-0.62, -0.35); p.lineTo(-0.62, -1.15); });
      shape(g, null, ink, 0.018, (p) => { p.moveTo(0.42, -1.5); p.lineTo(0.95, -0.55); p.moveTo(0.42, -1.5); p.lineTo(-0.62, -1.12); p.lineTo(-0.95, -0.4); });
      shape(g, '#e9e4d4', ink, LW, poly([-0.42, -0.36], [-0.42, -0.95], [0.18, -0.95], [0.26, -0.36]));
      shape(g, '#b8452f', ink, LW, poly([-0.5, -0.95], [-0.44, -1.07], [0.22, -1.07], [0.28, -0.95]));
      for (const x of [-0.32, -0.1, 0.09]) shape(g, LAMP, ink, 0.022, (p) => p.rect(x, -0.83, 0.13, 0.17));
      shape(g, '#2a6a5e', ink, LW, (p) => { p.moveTo(-0.95, -0.45); p.quadraticCurveTo(0, -0.26, 1.06, -0.62); p.quadraticCurveTo(0.86, 0.12, 0.62, 0.45); p.lineTo(-0.72, 0.46); p.quadraticCurveTo(-0.9, 0.2, -0.95, -0.45); p.closePath(); });
      shape(g, '#8d3128', null, 0, (p) => { p.moveTo(-0.885, 0.08); p.quadraticCurveTo(0, 0.16, 0.86, 0.04); p.quadraticCurveTo(0.72, 0.32, 0.61, 0.43); p.lineTo(-0.71, 0.445); p.quadraticCurveTo(-0.84, 0.28, -0.885, 0.08); p.closePath(); });
      shape(g, null, '#efe6cd', 0.045, (p) => { p.moveTo(-0.93, -0.33); p.quadraticCurveTo(0, -0.14, 1.02, -0.5); });
      shape(g, '#e7c04c', ink, 0.02, (p) => p.arc(0.72, -0.22, 0.07, 0, 7));
    } },
    baleine: { w: 3.6, h: 2.1, ox: 1.8, oy: 1.1, paint(g) {
      const body = (p) => { p.moveTo(1.24, -0.02); p.bezierCurveTo(1.2, -0.42, 0.72, -0.6, 0.15, -0.56); p.bezierCurveTo(-0.45, -0.52, -0.85, -0.26, -1.12, -0.12); p.bezierCurveTo(-1.3, -0.04, -1.4, -0.28, -1.62, -0.46); p.bezierCurveTo(-1.66, -0.24, -1.6, -0.06, -1.42, 0.06); p.bezierCurveTo(-1.62, 0.08, -1.7, 0.2, -1.7, 0.34); p.bezierCurveTo(-1.45, 0.3, -1.25, 0.2, -1.08, 0.18); p.bezierCurveTo(-0.7, 0.5, -0.2, 0.66, 0.35, 0.64); p.bezierCurveTo(0.95, 0.6, 1.26, 0.32, 1.24, -0.02); p.closePath(); };
      shape(g, '#33485f', null, 0, body);
      g.save(); g.beginPath(); body(g); g.clip();
      shape(g, '#4d6780', null, 0, (p) => { p.moveTo(1.3, -0.1); p.bezierCurveTo(1, -0.7, 0, -0.7, -1.2, -0.1); p.bezierCurveTo(-0.3, -0.42, 0.7, -0.42, 1.3, -0.1); });
      shape(g, '#dfe0da', null, 0, (p) => { p.moveTo(1.28, 0.06); p.bezierCurveTo(0.8, 0.16, 0.3, 0.3, -0.5, 0.36); p.lineTo(0, 0.8); p.lineTo(1.3, 0.7); p.closePath(); });
      g.strokeStyle = 'rgba(50,60,80,.6)'; g.lineWidth = 0.022;
      for (let i = 0; i < 6; i++) { g.beginPath(); g.moveTo(1.24, 0.13 + i * 0.075); g.quadraticCurveTo(0.6, 0.24 + i * 0.07, -0.15 + i * 0.05, 0.38 + i * 0.05); g.stroke(); }
      g.restore();
      shape(g, null, ink, LW, body);
      shape(g, '#2a3c51', ink, 0.028, (p) => { p.moveTo(0.42, 0.2); p.quadraticCurveTo(0.3, 0.62, -0.05, 0.72); p.quadraticCurveTo(-0.02, 0.4, 0.14, 0.18); p.closePath(); });
      shape(g, '#0c1420', null, 0, (p) => p.arc(0.82, 0.03, 0.045, 0, 7));
      shape(g, '#fff', null, 0, (p) => p.arc(0.835, 0.015, 0.016, 0, 7));
      shape(g, null, ink, 0.02, (p) => { p.moveTo(0.9, -0.09); p.quadraticCurveTo(0.8, -0.12, 0.72, -0.05); });
    } },
  };
}

function things(pal) {
  const ink = css(pal.ink);
  const stone = css(mix(pal.rockA, [1, 1, 1], 0.24));
  const stoneD = css(mix(pal.rockA, pal.rockB, 0.35));
  const wood = '#6d4a3a';
  const woodD = '#4b3029';
  return {
    star: { w: 1.1, h: 1.1, ox: 0.55, oy: 0.55, paint(g) {
      const p5 = (r0, r1) => (p) => { for (let i = 0; i < 10; i++) { const a = -Math.PI / 2 + (i * Math.PI) / 5; const r = i % 2 ? r1 : r0; p[i ? 'lineTo' : 'moveTo'](Math.cos(a) * r, Math.sin(a) * r); } p.closePath(); };
      shape(g, '#ffe59a', '#7c4a1e', 0.035, p5(0.27, 0.125));
      shape(g, '#fffbe0', null, 0, p5(0.13, 0.06));
    } },
    glow: { w: 3, h: 3, ox: 1.5, oy: 1.5, paint(g) {
      const r = g.createRadialGradient(0, 0, 0, 0, 0, 1.45);
      r.addColorStop(0, 'rgba(255,255,255,.75)'); r.addColorStop(0.25, 'rgba(255,255,255,.26)'); r.addColorStop(1, 'rgba(255,255,255,0)');
      g.fillStyle = r; g.fillRect(-1.5, -1.5, 3, 3);
    } },
    drop: { w: 0.2, h: 0.2, ox: 0.1, oy: 0.1, paint(g) { shape(g, '#fff', null, 0, (p) => p.arc(0, 0, 0.075, 0, 7)); } },
    ring: { w: 2, h: 2, ox: 1, oy: 1, paint(g) { shape(g, null, '#fff', 0.05, (p) => p.arc(0, 0, 0.92, 0, 7)); } },
    beam: { w: 7, h: 2.4, ox: 0, oy: 1.2, paint(g) {
      const r = g.createLinearGradient(0, 0, 7, 0);
      r.addColorStop(0, 'rgba(255,226,150,.62)'); r.addColorStop(1, 'rgba(255,226,150,0)');
      g.fillStyle = r; g.beginPath(); g.moveTo(0, -0.05); g.lineTo(7, -1.15); g.lineTo(7, 1.15); g.lineTo(0, 0.05); g.fill();
    } },
    buoy: { w: 0.9, h: 1.7, ox: 0.45, oy: 1.25, paint(g) {
      shape(g, null, ink, 0.04, (p) => { p.moveTo(-0.17, 0); p.lineTo(-0.06, -0.72); p.moveTo(0.17, 0); p.lineTo(0.06, -0.72); p.moveTo(-0.13, -0.28); p.lineTo(0.13, -0.28); p.moveTo(-0.1, -0.5); p.lineTo(0.1, -0.5); });
      shape(g, '#c23b2c', ink, LW, (p) => { p.moveTo(-0.31, -0.06); p.lineTo(0.31, -0.06); p.lineTo(0.22, 0.24); p.quadraticCurveTo(0, 0.34, -0.22, 0.24); p.closePath(); });
      shape(g, '#f2ead6', null, 0, poly([-0.27, 0.07], [0.27, 0.07], [0.245, 0.155], [-0.245, 0.155]));
      shape(g, LAMP, ink, 0.028, (p) => p.arc(0, -0.83, 0.12, 0, 7));
      shape(g, '#c23b2c', ink, 0.022, poly([-0.15, -0.93], [0.15, -0.93], [0, -1.08]));
    } },
    large: { w: 1.6, h: 2.4, ox: 0.6, oy: 1.9, paint(g) {
      shape(g, null, ink, 0.05, (p) => { p.moveTo(0, 0.1); p.lineTo(0, -1.72); });
      shape(g, '#e9e2d0', ink, 0.028, (p) => { p.moveTo(0, -1.7); p.quadraticCurveTo(0.45, -1.62, 0.86, -1.72); p.lineTo(0.7, -1.4); p.lineTo(0.86, -1.08); p.quadraticCurveTo(0.45, -1.02, 0, -1.1); p.closePath(); });
      shape(g, '#2c5f86', null, 0, (p) => { p.moveTo(0.37, -1.2); p.quadraticCurveTo(0.34, -1.36, 0.12, -1.5); p.quadraticCurveTo(0.33, -1.55, 0.39, -1.42); p.quadraticCurveTo(0.45, -1.56, 0.67, -1.53); p.quadraticCurveTo(0.46, -1.36, 0.43, -1.2); p.closePath(); });
      shape(g, '#e7c04c', ink, LW, (p) => { p.moveTo(-0.28, -0.06); p.lineTo(0.28, -0.06); p.lineTo(0.2, 0.22); p.lineTo(-0.2, 0.22); p.closePath(); });
    } },
    jetty: { w: 3.2, h: 6.4, ox: 1.2, oy: 1.7, paint(g) {
      for (const x of [-0.7, 0.1, 0.9, 1.6]) { shape(g, woodD, ink, 0.03, (p) => p.rect(x, 0, 0.13, 4.6)); }
      shape(g, null, ink, 0.03, (p) => { p.moveTo(-0.6, 1.5); p.lineTo(0.15, 0.2); p.moveTo(0.95, 1.5); p.lineTo(0.2, 0.2); });
      shape(g, wood, ink, LW, (p) => p.rect(-0.95, -0.06, 2.9, 0.16));
      shape(g, null, ink, 0.025, (p) => { for (let i = 0; i < 9; i++) { p.moveTo(-0.7 + i * 0.32, -0.05); p.lineTo(-0.7 + i * 0.32, 0.08); } });
      shape(g, null, ink, 0.055, (p) => { p.moveTo(-0.68, -0.05); p.lineTo(-0.68, -1.2); p.quadraticCurveTo(-0.68, -1.38, -0.9, -1.36); });
      shape(g, LAMP, ink, 0.028, poly([-1, -1.3], [-0.8, -1.3], [-0.84, -1.04], [-0.96, -1.04]));
      shape(g, '#2b3a44', ink, 0.024, poly([-1.05, -1.3], [-0.75, -1.3], [-0.9, -1.45]));
    } },
    phare: { w: 2, h: 4.4, ox: 1, oy: 3.9, paint(g) {
      shape(g, '#eee7d6', ink, LW, poly([-0.42, 0.4], [-0.27, -2.6], [0.27, -2.6], [0.42, 0.4]));
      shape(g, '#c23b2c', null, 0, poly([-0.385, -0.35], [-0.345, -1.1], [0.345, -1.1], [0.385, -0.35]));
      shape(g, '#c23b2c', null, 0, poly([-0.31, -1.85], [-0.275, -2.5], [0.275, -2.5], [0.31, -1.85]));
      shape(g, 'rgba(20,20,60,.25)', null, 0, poly([0.08, 0.4], [0.06, -2.6], [0.27, -2.6], [0.42, 0.4]));
      shape(g, '#33404c', ink, LW, (p) => p.rect(-0.38, -2.74, 0.76, 0.14));
      shape(g, LAMP, ink, 0.03, (p) => p.rect(-0.2, -3.14, 0.4, 0.4));
      shape(g, null, ink, 0.022, (p) => { p.moveTo(0, -3.14); p.lineTo(0, -2.74); });
      shape(g, '#33404c', ink, LW, (p) => { p.moveTo(-0.27, -3.14); p.quadraticCurveTo(0, -3.56, 0.27, -3.14); p.closePath(); });
      shape(g, null, ink, 0.03, (p) => { p.moveTo(0, -3.36); p.lineTo(0, -3.7); });
      shape(g, '#2a2433', null, 0, (p) => { p.moveTo(-0.1, 0.4); p.lineTo(-0.1, 0.12); p.arc(0, 0.12, 0.1, Math.PI, 0); p.lineTo(0.1, 0.4); p.closePath(); });
      for (const y of [-0.8, -1.6]) shape(g, LAMP, ink, 0.02, (p) => p.rect(-0.05, y, 0.1, 0.15));
      shape(g, null, ink, LW, poly([-0.42, 0.4], [-0.27, -2.6], [0.27, -2.6], [0.42, 0.4]));
    } },
    maison: { w: 3, h: 2.4, ox: 1.5, oy: 1.7, paint(g) {
      shape(g, '#ece5d5', ink, LW, poly([-0.95, 0.5], [-0.95, -0.55], [0.95, -0.55], [0.95, 0.5]));
      shape(g, 'rgba(20,20,60,.18)', null, 0, poly([0.35, 0.5], [0.35, -0.55], [0.95, -0.55], [0.95, 0.5]));
      shape(g, '#3f4a5e', ink, LW, poly([-1.05, -0.52], [-0.78, -1.18], [0.78, -1.18], [1.05, -0.52]));
      shape(g, null, 'rgba(10,14,30,.5)', 0.018, (p) => { for (let i = 1; i < 4; i++) { p.moveTo(-1.05 + i * 0.065, -0.52 - i * 0.165); p.lineTo(1.05 - i * 0.065, -0.52 - i * 0.165); } });
      for (const x of [-0.8, 0.62]) shape(g, stone, ink, 0.03, (p) => p.rect(x, -1.48, 0.2, 0.36));
      shape(g, '#2c5f86', ink, 0.024, (p) => p.rect(-0.1, -0.12, 0.26, 0.62));
      for (const x of [-0.7, 0.48]) {
        shape(g, LAMP, ink, 0.024, (p) => p.rect(x, -0.2, 0.26, 0.28));
        shape(g, null, ink, 0.018, (p) => { p.moveTo(x + 0.13, -0.2); p.lineTo(x + 0.13, 0.08); p.moveTo(x, -0.06); p.lineTo(x + 0.26, -0.06); });
        shape(g, '#2c5f86', ink, 0.018, (p) => { p.rect(x - 0.12, -0.2, 0.11, 0.28); p.rect(x + 0.27, -0.2, 0.11, 0.28); });
      }
    } },
    chapelle: { w: 2.6, h: 3.6, ox: 1.3, oy: 3, paint(g) {
      shape(g, stone, ink, LW, poly([-0.9, 0.4], [-0.9, -0.5], [0.75, -0.5], [0.75, 0.4]));
      shape(g, '#3f4a5e', ink, LW, poly([-0.98, -0.48], [-0.62, -1.12], [0.72, -1.12], [0.84, -0.48]));
      shape(g, stone, ink, LW, poly([-0.98, 0.4], [-0.98, -1.35], [-0.5, -1.35], [-0.5, 0.4]));
      shape(g, stoneD, ink, LW, poly([-1.03, -1.35], [-0.74, -2.5], [-0.45, -1.35]));
      shape(g, null, ink, 0.026, (p) => { p.moveTo(-0.74, -2.5); p.lineTo(-0.74, -2.8); p.moveTo(-0.83, -2.69); p.lineTo(-0.65, -2.69); });
      shape(g, '#1b1b2a', null, 0, (p) => { p.moveTo(-0.82, -0.85); p.lineTo(-0.82, -1.05); p.arc(-0.74, -1.05, 0.08, Math.PI, 0); p.lineTo(-0.66, -0.85); p.closePath(); });
      for (const x of [-0.18, 0.2]) shape(g, LAMP, ink, 0.022, (p) => { p.moveTo(x, 0.1); p.lineTo(x, -0.12); p.arc(x + 0.08, -0.12, 0.08, Math.PI, 0); p.lineTo(x + 0.16, 0.1); p.closePath(); });
    } },
    menhir: { w: 1.3, h: 1.9, ox: 0.65, oy: 1.5, paint(g) {
      shape(g, stone, ink, LW, (p) => { p.moveTo(-0.34, 0.35); p.bezierCurveTo(-0.44, -0.4, -0.28, -1.2, 0.02, -1.32); p.bezierCurveTo(0.3, -1.2, 0.4, -0.3, 0.32, 0.35); p.closePath(); });
      shape(g, stoneD, null, 0, (p) => { p.moveTo(0.06, 0.33); p.bezierCurveTo(0.12, -0.4, 0.12, -1, 0.05, -1.26); p.bezierCurveTo(0.28, -1.1, 0.37, -0.3, 0.3, 0.33); p.closePath(); });
      shape(g, null, ink, 0.018, (p) => { p.moveTo(-0.2, -0.3); p.lineTo(-0.05, -0.42); p.moveTo(-0.24, -0.02); p.lineTo(-0.1, -0.08); });
    } },
    pin: { w: 3, h: 3.2, ox: 1.2, oy: 2.6, paint(g) {
      shape(g, null, ink, 0.13, (p) => { p.moveTo(0, 0.4); p.quadraticCurveTo(0.05, -0.7, 0.5, -1.4); p.moveTo(0.2, -0.8); p.quadraticCurveTo(-0.1, -1.2, -0.4, -1.35); });
      const dark = css(mix(pal.grass, pal.ink, 0.45)); const lite = css(mix(pal.grass, pal.ink, 0.1));
      for (const [x, y, r] of [[-0.45, -1.45, 0.42], [0.95, -1.5, 0.5], [0.45, -1.9, 0.62]]) {
        shape(g, dark, ink, LW, (p) => { p.ellipse(x, y, r * 1.35, r * 0.5, 0.06, 0, 7); });
        shape(g, lite, null, 0, (p) => { p.ellipse(x - r * 0.15, y - r * 0.15, r * 1.02, r * 0.24, 0.06, 0, 7); });
      }
    } },
    ajonc: { w: 1.2, h: 0.8, ox: 0.6, oy: 0.6, paint(g) {
      const r = rng(5);
      shape(g, css(mix(pal.grass, pal.ink, 0.35)), ink, 0.026, (p) => { p.moveTo(-0.45, 0.15); p.quadraticCurveTo(-0.46, -0.25, -0.16, -0.26); p.quadraticCurveTo(0, -0.46, 0.18, -0.27); p.quadraticCurveTo(0.48, -0.24, 0.45, 0.15); p.closePath(); });
      for (let i = 0; i < 13; i++) shape(g, pal.weather === 2 ? '#fff' : '#e7bf45', null, 0, (p) => p.arc(-0.34 + r() * 0.68, -0.22 + r() * 0.26, 0.032, 0, 7));
    } },
    chateau: { w: 1.7, h: 1.7, ox: 0.85, oy: 1.4, paint(g) {
      const s = '#e6c289'; const d = '#c1935c';
      shape(g, s, ink, 0.03, poly([-0.6, 0.15], [-0.5, -0.3], [0.5, -0.3], [0.6, 0.15]));
      for (const [x, h] of [[-0.44, 0.62], [0.44, 0.62], [0, 0.88]]) {
        shape(g, s, ink, 0.03, (p) => { p.moveTo(x - 0.17, -0.2); p.lineTo(x - 0.15, -h); p.lineTo(x - 0.05, -h); p.lineTo(x - 0.05, -h + 0.07); p.lineTo(x + 0.05, -h + 0.07); p.lineTo(x + 0.05, -h); p.lineTo(x + 0.15, -h); p.lineTo(x + 0.17, -0.2); p.closePath(); });
        shape(g, d, null, 0, poly([x + 0.04, -0.2], [x + 0.03, -h + 0.09], [x + 0.13, -h + 0.03], [x + 0.15, -0.2]));
      }
      shape(g, '#5a3a2c', null, 0, (p) => { p.moveTo(-0.09, 0.14); p.lineTo(-0.09, -0.08); p.arc(0, -0.08, 0.09, Math.PI, 0); p.lineTo(0.09, 0.14); p.closePath(); });
      shape(g, null, ink, 0.022, (p) => { p.moveTo(0, -0.82); p.lineTo(0, -1.28); });
      shape(g, '#c23b2c', ink, 0.02, poly([0, -1.28], [0.3, -1.19], [0, -1.08]));
    } },
    vanne: { w: 0.6, h: 6.4, ox: 0.3, oy: 5.9, paint(g) {
      shape(g, wood, ink, LW, (p) => p.rect(-0.13, -5.8, 0.26, 6.2));
      shape(g, null, ink, 0.022, (p) => { for (let y = -5.4; y < 0.4; y += 0.55) { p.moveTo(-0.13, y); p.lineTo(0.13, y); } });
      for (const y of [-4.9, -3.2, -1.5]) shape(g, '#39434d', ink, 0.02, (p) => p.rect(-0.17, y, 0.34, 0.12));
    } },
    portique: { w: 1.9, h: 7.4, ox: 0.95, oy: 6.9, paint(g) {
      for (const x of [-0.5, 0.36]) shape(g, stoneD, ink, 0.03, (p) => p.rect(x, -5.95, 0.14, 6.3));
      shape(g, stone, ink, LW, (p) => p.rect(-0.72, -6.15, 1.44, 0.26));
    } },
    fleche: { w: 1, h: 0.9, ox: 0.5, oy: 0.45, paint(g) { shape(g, '#f2ead6', ink, 0.04, poly([-0.34, -0.12], [0.02, -0.12], [0.02, -0.32], [0.38, 0], [0.02, 0.32], [0.02, 0.12], [-0.34, 0.12])); } },
    potence: { w: 1.5, h: 5, ox: 0.4, oy: 1.4, paint(g) {
      shape(g, wood, ink, 0.03, (p) => p.rect(-0.07, -1.05, 0.14, 4.5));
      shape(g, wood, ink, 0.03, (p) => p.rect(-0.12, -1.13, 0.98, 0.13));
      shape(g, null, ink, 0.035, (p) => { p.moveTo(0.03, -0.6); p.lineTo(0.42, -1.02); });
    } },
    bronze: { w: 0.8, h: 0.9, ox: 0.4, oy: 0.12, paint(g) {
      shape(g, '#d29a3a', ink, 0.032, (p) => { p.moveTo(-0.26, 0.5); p.quadraticCurveTo(-0.18, 0.4, -0.16, 0.22); p.quadraticCurveTo(-0.14, 0.03, 0, 0.03); p.quadraticCurveTo(0.14, 0.03, 0.16, 0.22); p.quadraticCurveTo(0.18, 0.4, 0.26, 0.5); p.closePath(); });
      shape(g, '#f0cd74', null, 0, (p) => { p.moveTo(-0.17, 0.44); p.quadraticCurveTo(-0.1, 0.3, -0.09, 0.14); p.lineTo(-0.03, 0.12); p.quadraticCurveTo(-0.05, 0.34, -0.09, 0.45); p.closePath(); });
      shape(g, ink, null, 0, (p) => p.arc(0, 0.56, 0.055, 0, 7));
    } },
    flotteur: { w: 0.7, h: 0.7, ox: 0.35, oy: 0.35, paint(g) {
      shape(g, '#f2ead6', ink, 0.032, (p) => p.arc(0, 0, 0.21, 0, 7));
      g.save(); g.beginPath(); g.arc(0, 0, 0.195, 0, 7); g.clip(); g.fillStyle = '#c23b2c'; g.fillRect(-0.3, -0.06, 0.6, 0.12); g.restore();
    } },
    mouette: { w: 0.9, h: 0.5, ox: 0.45, oy: 0.3, paint(g) { shape(g, null, css(pal.foam), 0.055, (p) => { p.moveTo(-0.36, -0.02); p.quadraticCurveTo(-0.17, -0.22, 0, 0.02); p.quadraticCurveTo(0.17, -0.22, 0.36, -0.02); }); } },
    ammonite: { w: 1.3, h: 1.3, ox: 0.65, oy: 0.65, paint(g) {
      shape(g, css(mix(pal.rockA, pal.rockB, 0.25)), css(mix(pal.rockB, pal.ink, 0.6)), 0.03, (p) => p.arc(0, 0, 0.5, 0, 7));
      shape(g, null, css(mix(pal.rockB, pal.ink, 0.6)), 0.03, (p) => { for (let i = 0; i <= 90; i++) { const t = i / 90; const a = t * Math.PI * 5.2; const q = 0.06 + 0.44 * t; p[i ? 'lineTo' : 'moveTo'](Math.cos(a) * q, Math.sin(a) * q); } });
      shape(g, null, css(mix(pal.rockB, pal.ink, 0.5), 0.7), 0.018, (p) => { for (let i = 0; i < 22; i++) { const a = (i / 22) * 6.283; p.moveTo(Math.cos(a) * 0.36, Math.sin(a) * 0.36); p.lineTo(Math.cos(a + 0.09) * 0.48, Math.sin(a + 0.09) * 0.48); } });
    } },
    ancre: { w: 1.5, h: 2, ox: 0.75, oy: 1, paint(g) {
      const c = css(mix(pal.rockB, pal.ink, 0.55));
      shape(g, null, c, 0.11, (p) => { p.moveTo(0, -0.6); p.lineTo(0, 0.72); p.moveTo(-0.34, -0.38); p.lineTo(0.34, -0.38); p.moveTo(-0.58, 0.3); p.quadraticCurveTo(-0.45, 0.76, 0, 0.76); p.quadraticCurveTo(0.45, 0.76, 0.58, 0.3); });
      shape(g, null, c, 0.07, (p) => p.arc(0, -0.74, 0.13, 0, 7));
      shape(g, c, null, 0, poly([-0.7, 0.42], [-0.6, 0.12], [-0.44, 0.38])); shape(g, c, null, 0, poly([0.7, 0.42], [0.6, 0.12], [0.44, 0.38]));
    } },
    amphore: { w: 1, h: 1.7, ox: 0.5, oy: 0.85, paint(g) {
      const k = css(mix(pal.rockB, pal.ink, 0.6));
      shape(g, css(mix([0.72, 0.42, 0.3], pal.rockB, 0.45)), k, 0.03, (p) => { p.moveTo(-0.12, -0.66); p.lineTo(0.12, -0.66); p.lineTo(0.1, -0.42); p.quadraticCurveTo(0.42, -0.2, 0.3, 0.2); p.quadraticCurveTo(0.2, 0.55, 0.05, 0.68); p.lineTo(-0.05, 0.68); p.quadraticCurveTo(-0.2, 0.55, -0.3, 0.2); p.quadraticCurveTo(-0.42, -0.2, -0.1, -0.42); p.closePath(); });
      shape(g, null, k, 0.045, (p) => { p.moveTo(-0.12, -0.56); p.quadraticCurveTo(-0.4, -0.5, -0.31, -0.18); p.moveTo(0.12, -0.56); p.quadraticCurveTo(0.4, -0.5, 0.31, -0.18); });
      shape(g, null, k, 0.02, (p) => { p.moveTo(-0.33, -0.02); p.lineTo(0.33, -0.02); p.moveTo(-0.32, 0.1); p.lineTo(0.32, 0.1); });
    } },
    coquille: { w: 1.1, h: 1, ox: 0.55, oy: 0.55, paint(g) {
      const k = css(mix(pal.rockB, pal.ink, 0.6));
      shape(g, css(mix(pal.sand, pal.rockB, 0.55)), k, 0.03, (p) => { p.moveTo(-0.1, 0.34); p.quadraticCurveTo(-0.5, 0.05, -0.4, -0.18); for (let i = 0; i < 5; i++) { const a = -0.32 + i * 0.16; p.quadraticCurveTo(a - 0.08, -0.46 + Math.abs(i - 2) * 0.05, a + 0.08, -0.36 + Math.abs(i - 1.6) * 0.05); } p.quadraticCurveTo(0.5, 0.05, 0.1, 0.34); p.closePath(); });
      shape(g, null, k, 0.02, (p) => { for (let i = 0; i < 5; i++) { p.moveTo(0, 0.3); p.lineTo(-0.32 + i * 0.16, -0.26); } });
    } },
    arete: { w: 2.2, h: 1, ox: 1.1, oy: 0.5, paint(g) {
      const k = css(mix(pal.sand, pal.rockB, 0.45));
      shape(g, null, k, 0.05, (p) => { p.moveTo(-0.75, 0.02); p.quadraticCurveTo(0, -0.08, 0.6, 0); for (let i = 0; i < 9; i++) { const x = -0.6 + i * 0.13; const h = 0.12 + 0.17 * Math.sin((i / 8) * Math.PI); p.moveTo(x - 0.06, -h); p.lineTo(x, -0.02); p.lineTo(x - 0.06, h); } p.moveTo(-0.75, 0); p.lineTo(-0.98, -0.22); p.moveTo(-0.75, 0.02); p.lineTo(-0.98, 0.24); });
      shape(g, k, null, 0, (p) => { p.moveTo(0.52, -0.2); p.quadraticCurveTo(0.95, -0.1, 0.96, 0.03); p.quadraticCurveTo(0.9, 0.17, 0.52, 0.2); p.closePath(); });
      shape(g, css(pal.rockB), null, 0, (p) => p.arc(0.72, -0.03, 0.045, 0, 7));
    } },
    algue: { w: 0.7, h: 1, ox: 0.35, oy: 0.9, paint(g) { shape(g, null, css(mix(pal.grass, pal.deep, 0.5)), 0.06, (p) => { p.moveTo(-0.12, 0); p.quadraticCurveTo(-0.28, -0.3, -0.1, -0.7); p.moveTo(0, 0); p.quadraticCurveTo(0.14, -0.4, -0.02, -0.84); p.moveTo(0.1, 0); p.quadraticCurveTo(0.3, -0.25, 0.2, -0.55); }); } },
    fumee: { w: 1.2, h: 1.2, ox: 0.6, oy: 0.6, paint(g) { shape(g, 'rgba(255,255,255,.5)', null, 0, (p) => p.arc(0, 0, 0.35, 0, 7)); } },
  };
}

/** Le même nuage quand le ciel est haut (téléphone tenu droit) : une tour, d'une seule silhouette. */
function towerSprite(pal, w, h, r) {
  const dark = pal.weather === 1;
  const lite = css(mix(pal.cloud, dark ? pal.mid : [1, 1, 1], 0.42));
  const base = css(pal.cloud);
  const low = css(mix(pal.cloud, pal.ink, 0.22));
  const rows = Math.max(3, Math.round(h / (w * 0.27)));
  const lobes = [];
  for (let j = 0; j < rows; j++) { // de haut en bas : chaque rang passe devant le précédent
    const f = j / (rows - 1);
    const half = (w / 2) * (0.62 + 0.38 * Math.min(1, f * 1.5) ** 0.8);
    const n = j === 0 ? 2 : 3;
    for (let i = 0; i < n; i++) {
      const t = (i / (n - 1)) * 2 - 1;
      const k = w * (0.17 + 0.07 * r()) * (t === 0 ? 1.25 : 1);
      lobes.push([t * (half - k * 0.95) * (0.86 + 0.14 * r()), -h / 2 + w * 0.2 + f * (h - w * 0.42) + (r() - 0.5) * w * 0.12 + (j % 2 && t === 0 ? w * 0.08 : 0), k, r()]);
    }
  }
  const foot = h / 2 - 0.12;
  for (const l of lobes) l[1] = Math.min(l[1], foot - l[2] * 0.92);
  const all = (p) => {
    for (const [x, y, k] of lobes) { p.moveTo(x + k * 1.12, y); p.ellipse(x, y, k * 1.12, k * 0.9, 0, 0, 7); }
    p.roundRect(-w * 0.28, -h / 2 + w * 0.2, w * 0.56, h - w * 0.3, w * 0.2);
    p.roundRect(-w / 2, foot - 0.62, w, 0.62, 0.31);
  };
  return { w: w + 1.6, h: h + 1.6, ox: w / 2 + 0.8, oy: h / 2 + 0.8, paint(g) {
    shape(g, null, css(mix(pal.cloud, pal.ink, 0.6)), 0.1, all);
    shape(g, base, null, 0, all);
    g.save(); g.beginPath(); all(g); g.clip();
    for (const [x, y, k, q] of lobes) {
      shape(g, lite, null, 0, (p) => p.ellipse(x, y, k * 1.12, k * 0.9, 0, 0, 7));
      shape(g, base, null, 0, (p) => p.ellipse(x + k * 0.12, y + k * 0.24, k * 1.1, k * 0.86, 0, 0, 7));
      if (q > 0.5) shape(g, null, css(mix(pal.cloud, pal.ink, 0.45), 0.5), 0.03, (p) => p.ellipse(x, y, k * 1.1, k * 0.88, 0, Math.PI * (1.12 + q * 0.1), Math.PI * (1.45 + q * 0.4)));
    }
    shape(g, low, null, 0, (p) => p.rect(-w / 2, foot - 0.3, w, 0.4));
    g.strokeStyle = css(mix(pal.cloud, pal.ink, 0.45), 0.6); g.lineWidth = 0.035;
    for (let i = 0; i < 4; i++) { const x = -w * 0.42 + r() * w * 0.3; const y = foot - 0.36 - i * 0.13; g.beginPath(); g.moveTo(x, y); g.lineTo(x + w * (0.25 + r() * 0.3), y); g.stroke(); }
    g.restore();
  } };
}

/** Un nuage à la japonaise : des bancs superposés, lobes en haut et base droite. */
function cloudSprite(pal, w, h, seed) {
  const r = rng(seed);
  if (h > 2.4) return towerSprite(pal, w, h, r);
  const rows = Math.max(1, Math.round(h / 1.5));
  const rh = h / rows;
  const dark = pal.weather === 1;
  const lite = css(mix(pal.cloud, dark ? pal.mid : [1, 1, 1], 0.4), 0.95);
  const banks = [];
  for (let j = 0; j < rows; j++) {
    const ww = w * (j === rows - 1 ? 1 : 0.62 + 0.36 * r());
    const cx = (w - ww) * (r() - 0.5);
    const cy = -h / 2 + (j + 0.72) * rh;
    const q = Math.min(rh, 1.7) * (rows > 1 ? 1.45 : 1);
    const n = Math.max(4, Math.round(ww * 1.5));
    const lobes = [];
    for (let i = 0; i < n; i++) {
      const t = (i + 0.5) / n;
      const env = Math.sin(Math.PI * t) ** 0.6;
      lobes.push([cx + (t - 0.5) * ww * 0.86, cy - q * (0.1 * env + 0.12 * r()), q * (0.22 + 0.2 * env + 0.08 * r())]);
    }
    banks.push({ ww, cx, cy, q, lobes });
  }
  return { w: w + 1.6, h: h + 1.6, ox: w / 2 + 0.8, oy: h / 2 + 0.8, paint(g) {
    for (const { ww, cx, cy, q, lobes } of banks) {
      const all = (p) => { for (const [x, y, k] of lobes) { p.moveTo(x + k * 1.3, y); p.ellipse(x, y, k * 1.3, k, 0, 0, 7); } p.roundRect(cx - ww / 2, cy - q * 0.05, ww, q * 0.3, q * 0.15); };
      shape(g, null, css(mix(pal.cloud, pal.ink, 0.6)), 0.09, all);
      shape(g, css(pal.cloud), null, 0, all);
      g.save(); g.beginPath(); all(g); g.clip();
      shape(g, lite, null, 0, (p) => { for (const [x, y, k] of lobes) { p.moveTo(x + k, y - k * 0.34); p.ellipse(x - k * 0.1, y - k * 0.34, k * 1.05, k * 0.66, 0, 0, 7); } });
      g.strokeStyle = css(mix(pal.cloud, pal.ink, 0.4), 0.5); g.lineWidth = 0.03;
      for (let i = 0; i < 3; i++) { const x = cx - ww * 0.36 + r() * ww * 0.2; g.beginPath(); g.moveTo(x, cy + q * (0.03 + i * 0.08)); g.lineTo(x + ww * (0.3 + r() * 0.3), cy + q * (0.03 + i * 0.08)); g.stroke(); }
      g.restore();
    }
  } };
}

/** Le vieux pont habité : piles derrière le bateau, tablier et maisons devant. */
function bridgeSprites(pal, br, seed) {
  const ink = css(pal.ink);
  const stone = css(mix(pal.rockA, [1, 0.96, 0.9], 0.34));
  const stoneD = css(mix(pal.rockA, pal.rockB, 0.3));
  const len = br.x1 - br.x0;
  const W = len + 1.5;
  const r = rng(seed);
  const piers = { w: W + 0.4, h: 7, ox: 0.95, oy: 0.4, paint(g) {
    for (const x of [-0.62, len + 0.1]) {
      shape(g, stoneD, ink, LW, (p) => p.rect(x, -0.2, 0.52, 6.6));
      shape(g, null, ink, 0.016, (p) => { for (let y = 0; y < 6; y += 0.3) { p.moveTo(x, y); p.lineTo(x + 0.52, y); p.moveTo(x + (Math.round(y / 0.3) % 2 ? 0.17 : 0.35), y); p.lineTo(x + (Math.round(y / 0.3) % 2 ? 0.17 : 0.35), y + 0.3); } });
    }
  } };
  const deck = { w: W + 0.4, h: 4.2, ox: 0.95, oy: 3.6, paint(g) {
    // maisons sur le pont
    let x = -0.62;
    while (x < len + 0.2) {
      let w = 0.62 + r() * 0.5;
      if (x + w > len + 0.2) w = len + 0.68 - x;
      const h = 0.75 + r() * 0.65;
      const wall = ['#e8dfcc', '#d8b48c', '#cfd3cf', '#d9a392'][Math.floor(r() * 4)];
      shape(g, wall, ink, 0.028, (p) => p.rect(x, -0.62 - h, w, h + 0.1));
      shape(g, '#3f4a5e', ink, 0.028, poly([x - 0.07, -0.6 - h], [x + w * 0.5, -1.02 - h], [x + w + 0.07, -0.6 - h]));
      const nw = w > 0.85 ? 2 : 1;
      for (let i = 0; i < nw; i++) for (let k = 0; k < (h > 1.05 ? 2 : 1); k++) {
        const lit = r() < 0.7;
        shape(g, lit ? LAMP : '#2b3550', ink, 0.018, (p) => p.rect(x + (w * (i + 0.5)) / nw - 0.08, -0.42 - h + k * 0.46, 0.16, 0.2));
      }
      x += w - 0.02;
    }
    // tablier et arche
    const arch = (p) => { p.moveTo(-0.72, -0.62); p.lineTo(len + 0.72, -0.62); p.lineTo(len + 0.72, 0.9); p.lineTo(len + 0.1, 0.9); p.lineTo(len + 0.1, 0.55); p.bezierCurveTo(len - 0.02, 0.0, len * 0.8, -0.02, len * 0.5, -0.02); p.bezierCurveTo(len * 0.2, -0.02, 0.02, 0.0, -0.1, 0.55); p.lineTo(-0.1, 0.9); p.lineTo(-0.72, 0.9); p.closePath(); };
    shape(g, stone, ink, LW, arch);
    g.save(); g.beginPath(); arch(g); g.clip();
    g.strokeStyle = 'rgba(20,20,40,.3)'; g.lineWidth = 0.016;
    for (let y = -0.45; y < 0.9; y += 0.17) { g.beginPath(); g.moveTo(-1, y); g.lineTo(len + 1, y); g.stroke(); for (let q = -0.8 + (Math.round(y / 0.17) % 2 ? 0 : 0.17); q < len + 0.8; q += 0.34) { g.beginPath(); g.moveTo(q, y); g.lineTo(q, y + 0.17); g.stroke(); } }
    g.restore();
    shape(g, stoneD, ink, 0.028, (p) => p.rect(-0.8, -0.7, len + 1.6, 0.13));
  } };
  return { piers, deck };
}

/** Le lointain : îles, falaises et un phare minuscule, posés sur l'horizon. */
function farSprite(pal, seed, span) {
  const r = rng(seed * 77 + 3);
  const H = 4;
  return { w: span, h: H, ox: 0, oy: H - 0.02, paint(g) {
    for (let layer = 0; layer < 2; layer++) {
      const c = mix(pal.far, pal.low, layer ? 0.06 : 0.42);
      for (let k = 0; k < (layer ? 3 : 4); k++) {
        const x = r() * span; const w = 2.5 + r() * 6; const h = (layer ? 0.5 : 0.8) + r() * (layer ? 0.7 : 1.1);
        const pts = [];
        for (let i = 0; i <= 14; i++) { const t = i / 14; pts.push([x + (t - 0.5) * w, -h * Math.sin(Math.PI * t) ** 0.55 * (0.72 + 0.4 * r())]); }
        g.beginPath(); g.moveTo(pts[0][0], 0);
        for (let i = 0; i < 14; i++) { const [ax, ay] = pts[i]; const [bx, by] = pts[i + 1]; g.quadraticCurveTo(ax, ay, (ax + bx) / 2, (ay + by) / 2); }
        g.lineTo(pts[14][0], 0); g.closePath(); g.fillStyle = css(c); g.fill();
        g.strokeStyle = css(mix(c, pal.ink, 0.3), 0.55); g.lineWidth = 0.025; g.stroke();
        if (layer && k === 0) { g.fillStyle = css(mix(c, pal.ink, 0.3)); g.fillRect(x - 0.05, -h - 0.42, 0.1, 0.5); g.fillStyle = LAMP; g.fillRect(x - 0.05, -h - 0.5, 0.1, 0.09); }
      }
    }
  } };
}

/** Range les figures sur une planche carrée et rend leurs coordonnées. */
export function buildAtlas(pal, level, scale, maxSize, skyRange) {
  const set = { ...boats(pal), ...things(pal) };
  (level.clouds || []).forEach((c, i) => { set[`cloud${i}`] = cloudSprite(pal, c.w, Math.max(1, c.h * skyRange), i * 13 + level.id.length); });
  for (let i = 0; i < 3; i++) set[`deco${i}`] = cloudSprite(pal, 3 + i * 1.4, 0.7 + i * 0.2, 91 + i * 7 + level.id.length);
  (level.bridges || []).forEach((b, i) => { const s = bridgeSprites(pal, b, 31 + i * 5 + level.id.length); set[`piers${i}`] = s.piers; set[`deck${i}`] = s.deck; });
  set.far = farSprite(pal, level.seed || [...level.id].reduce((a, c) => a + c.charCodeAt(0), 0), 26);

  for (let ppu = scale; ; ppu *= 0.85) {
    const items = Object.entries(set).map(([name, s]) => ({ name, s, pw: Math.ceil(s.w * ppu) + 4, ph: Math.ceil(s.h * ppu) + 4 })).sort((a, b) => b.ph - a.ph);
    const widest = Math.max(...items.map((i) => i.pw));
    if (widest > maxSize) continue;
    let x = 0; let y = 0; let row = 0;
    const W = Math.min(maxSize, Math.max(widest, 2048));
    for (const it of items) {
      if (x + it.pw > W) { x = 0; y += row; row = 0; }
      it.x = x; it.y = y; x += it.pw; row = Math.max(row, it.ph);
    }
    const H = y + row;
    if (H > maxSize) continue;
    const cv = document.createElement('canvas');
    cv.width = W; cv.height = H;
    const g = cv.getContext('2d');
    const map = {};
    for (const it of items) {
      const { s } = it;
      g.save();
      g.beginPath(); g.rect(it.x + 1, it.y + 1, it.pw - 2, it.ph - 2); g.clip();
      g.translate(it.x + 2 + s.ox * ppu, it.y + 2 + s.oy * ppu);
      g.scale(ppu, ppu);
      s.paint(g);
      g.restore();
      map[it.name] = { x0: -s.ox, x1: s.w - s.ox, y0: s.oy - s.h, y1: s.oy, u0: (it.x + 2) / W, u1: (it.x + 2 + s.w * ppu) / W, v0: (it.y + 2 + s.h * ppu) / H, v1: (it.y + 2) / H };
    }
    return { canvas: cv, map };
  }
}
