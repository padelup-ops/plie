// Suivi des personnes entre deux détections (public/js/game/tracks.js).
import test from 'node:test';
import assert from 'node:assert/strict';
import { OneEuro, PersonTracker, dirOf, pixelOf, IDENTITY } from '../public/js/game/tracks.js';

const VW = 1280, VH = 720, FV = (VW / 2) / Math.tan(31 * Math.PI / 180);
// repère caméra tourné de `yaw` radians vers la droite
const basis = (yaw) => ({ fwd: [Math.sin(yaw), Math.cos(yaw), 0], right: [Math.cos(yaw), -Math.sin(yaw), 0], up: [0, 0, 1] });
const cam = (yaw = 0) => ({ vw: VW, vh: VH, fv: FV, basis: basis(yaw) });
const person = (cx, cy, h = 200) => ({
  head: { x: cx, y: cy - h * 0.75, r: h * 0.15 },
  torso: { x0: cx - h * 0.3, y0: cy - h * 0.5, x1: cx + h * 0.3, y1: cy + h * 0.5 },
  box: { x0: cx - h * 0.4, y0: cy - h, x1: cx + h * 0.4, y1: cy + h * 1.4 }, size: h / VW,
});
const cx = (p) => (p.torso.x0 + p.torso.x1) / 2;

test('pixel -> direction -> pixel redonne le même point', () => {
  for (const yaw of [0, 0.4, -2.9]) {
    const c = cam(yaw), q = pixelOf(dirOf(900, 250, c), c);
    assert.ok(Math.abs(q.x - 900) < 1e-6 && Math.abs(q.y - 250) < 1e-6);
  }
  assert.equal(pixelOf([0, -1, 0], cam(0)), null, 'derrière la caméra');
});

test('One Euro : enlève le tremblement, suit un mouvement rapide', () => {
  const f = new OneEuro(); let worst = 0;
  for (let i = 0; i < 120; i++) { const v = f.filter(0.5 + (i % 2 ? 0.004 : -0.004), i / 10); if (i > 20) worst = Math.max(worst, Math.abs(v - 0.5)); }
  assert.ok(worst < 0.002, `tremblement divisé par deux au moins (${worst})`);
  const g = new OneEuro(); let v = 0;
  for (let i = 0; i < 30; i++) v = g.filter(i * 0.03, i / 10);
  assert.ok(Math.abs(v - 29 * 0.03) < 0.02, `retard faible sur un mouvement rapide (${v})`);
});

test('le cadre reste sur la personne quand la caméra tourne entre deux détections', () => {
  const tr = new PersonTracker();
  tr.update([person(640, 360)], 0, cam(0));
  const yaw = 8 * Math.PI / 180;            // le téléphone a tourné de 8° vers la droite
  const now = tr.current(60, cam(yaw))[0];
  const expected = VW / 2 - Math.tan(yaw) * FV; // la personne, immobile, glisse vers la gauche de l'image
  assert.ok(Math.abs(cx(now) - expected) < 1, `${cx(now)} au lieu de ${expected}`);
  assert.ok(Math.abs(expected - 640) > 100, 'sans compensation, l’erreur aurait dépassé 100 px');
  assert.equal(now.torso.x1 - now.torso.x0, 120, 'taille inchangée');
});

test('sans capteurs (repère fixe), le suivi ne déplace rien', () => {
  const tr = new PersonTracker(), c = { vw: VW, vh: VH, fv: FV, basis: IDENTITY };
  tr.update([person(300, 400)], 0, c);
  assert.ok(Math.abs(cx(tr.current(50, c)[0]) - 300) < 1e-6);
});

test('identités stables : deux personnes gardent leur numéro, une nouvelle en reçoit un autre', () => {
  const tr = new PersonTracker(), c = cam(0);
  tr.update([person(300, 360), person(900, 360)], 0, c);
  const [a, b] = tr.current(0, c).sort((p, q) => cx(p) - cx(q)).map((p) => p.id);
  // ordre du détecteur inversé + léger déplacement
  tr.update([person(915, 362), person(310, 358)], 120, c);
  const after = tr.current(120, c).sort((p, q) => cx(p) - cx(q)).map((p) => p.id);
  assert.deepEqual(after, [a, b]);
  tr.update([person(915, 362), person(310, 358), person(620, 360, 120)], 240, c);
  const ids = tr.current(240, c).map((p) => p.id);
  assert.equal(new Set(ids).size, 3);
  assert.ok(ids.includes(a) && ids.includes(b));
});

test('une personne qui n’est plus détectée disparaît après 650 ms', () => {
  const tr = new PersonTracker(), c = cam(0);
  tr.update([person(640, 360)], 0, c);
  tr.update([], 300, c);
  assert.equal(tr.current(300, c).length, 1, 'un raté du détecteur ne fait pas clignoter le cadre');
  tr.update([], 700, c);
  assert.equal(tr.current(700, c).length, 0);
});

test('entre deux détections, le cadre prolonge le mouvement d’une personne qui marche', () => {
  const tr = new PersonTracker(), c = cam(0);
  let t = 0, x = 300;
  for (let i = 0; i < 12; i++) { tr.update([person(x, 360)], t, c); t += 150; x += 30; } // 200 px/s
  const last = x - 30, tLast = t - 150;
  const p = tr.current(tLast + 140, c)[0];
  const truth = last + 200 * 0.14;
  assert.ok(cx(p) > last + 5, 'avance dans le sens du mouvement');
  assert.ok(Math.abs(cx(p) - truth) < Math.abs(last - truth) + 1, 'plus proche de la vraie position qu’un cadre figé');
});

test('tremblement du détecteur : le cadre lissé bouge moins que la mesure', () => {
  const tr = new PersonTracker(), c = cam(0); let raw = 0, smooth = 0, prev = null;
  for (let i = 0; i < 60; i++) {
    const jx = (i % 2 ? 6 : -6);
    tr.update([person(640 + jx, 360)], i * 100, c);
    const v = cx(tr.current(i * 100, c)[0]);
    if (i > 10) { raw = Math.max(raw, 6); smooth = Math.max(smooth, Math.abs(v - 640)); }
    prev = v;
  }
  assert.ok(smooth < raw * 0.6, `lissé ${smooth.toFixed(2)} px contre ${raw} px`);
});
