// Orientation du téléphone -> repère de la caméra arrière dans le monde.
// Monde : X = est, Y = nord, Z = haut. On expose trois vecteurs unitaires :
// fwd (où regarde la caméra), right et up (axes de l'ÉCRAN tel qu'il est affiché).
//
// Point sensible sur les écrans pliables : l'angle d'affichage. On le lit à
// chaque image (screen.orientation.angle), jamais mis en cache, et l'utilisateur
// peut ajouter une correction manuelle (réglage « viewRot ») si l'appareil
// annonce un angle qui ne correspond pas à l'affichage réel.
import { settings } from './settings.js';

const D2R = Math.PI / 180;

export const orient = {
  source: 'none',            // none | sensor | manual
  fwd: [0, 1, 0], right: [1, 0, 0], up: [0, 0, 1],
  yaw0: 0,                   // cap de référence (posé par recenter)
  pos: [0, 0, 0],            // position du téléphone dans la pièce, en mètres (suivi de la marche, voir ar.js)
  walk: false,               // true quand la position est suivie (ARKit) ; sinon seule la rotation l'est
  _abg: null, _yaw: 0, _pitch: 0, _lastEvent: 0, _listening: false,
};

function screenAngle() {
  const a = screen.orientation?.angle ?? window.orientation ?? 0;
  return (((a + (settings.viewRot || 0)) % 360) + 360) % 360;
}

function fromSensor(alpha, beta, gamma) {
  const a = alpha * D2R, b = beta * D2R, g = gamma * D2R;
  const ca = Math.cos(a), sa = Math.sin(a), cb = Math.cos(b), sb = Math.sin(b), cg = Math.cos(g), sg = Math.sin(g);
  // Colonnes de R = Rz(a)·Rx(b)·Ry(g) : axes X, Y, Z de l'appareil dans le monde.
  const X = [ca * cg - sa * sb * sg, sa * cg + ca * sb * sg, -cb * sg];
  const Y = [-sa * cb, ca * cb, sb];
  const Z = [ca * sg + sa * sb * cg, sa * sg - ca * sb * cg, cb * cg];
  const th = screenAngle() * D2R, c = Math.cos(th), s = Math.sin(th);
  orient.fwd = [-Z[0], -Z[1], -Z[2]];
  orient.right = [c * X[0] - s * Y[0], c * X[1] - s * Y[1], c * X[2] - s * Y[2]];
  orient.up = [s * X[0] + c * Y[0], s * X[1] + c * Y[1], s * X[2] + c * Y[2]];
}

function fromManual() {
  const y = orient._yaw, p = orient._pitch;
  const cy = Math.cos(y), sy = Math.sin(y), cp = Math.cos(p), sp = Math.sin(p);
  orient.fwd = [sy * cp, cy * cp, sp];
  orient.right = [cy, -sy, 0];
  orient.up = [-sy * sp, -cy * sp, cp];
}

function onEvent(e) {
  if (e.alpha == null || e.beta == null || e.gamma == null) return;
  orient._abg = [e.alpha, e.beta, e.gamma];
  orient._lastEvent = performance.now();
  if (orient.source !== 'sensor') orient.source = 'sensor';
}

// À appeler à chaque image : recalcule le repère avec l'angle d'écran courant.
export function updateOrient() {
  if (orient.walk) return; // ARKit donne déjà le repère complet à chaque image (feedAR)
  if (orient.source === 'sensor' && orient._abg) fromSensor(...orient._abg);
  else fromManual();
}

// Pose donnée par ARKit : t = position, r = droite, haut, avant (9 nombres), dans le repère d'ARKit
// (Y vers le haut, -Z devant au lancement). Le jeu, lui, a Z vers le haut et Y devant : (x, y, z) -> (x, -z, y).
let prevSource = null;
export function feedAR(t, r, tracking) {
  const m = (i, a) => [a[i], -a[i + 2], a[i + 1]];
  if (!orient.walk) { prevSource = orient.source; orient.walk = true; }
  orient.source = 'sensor';
  orient.right = m(0, r); orient.up = m(3, r); orient.fwd = m(6, r);
  if (tracking) orient.pos = m(0, t);
}
export function endAR() {
  if (!orient.walk) return;
  orient.walk = false; orient.pos = [0, 0, 0];
  orient.source = prevSource && prevSource !== 'sensor' ? prevSource : (orient._abg ? 'sensor' : 'manual');
  updateOrient();
}

// Demande l'accès aux capteurs (geste utilisateur obligatoire sur iOS).
// Retourne 'sensor' si des données arrivent, sinon 'manual' (visée au doigt).
export async function startOrient() {
  if (orient.source === 'sensor') return 'sensor';
  try {
    const DOE = window.DeviceOrientationEvent;
    if (DOE && typeof DOE.requestPermission === 'function') {
      const res = await DOE.requestPermission();
      if (res !== 'granted') throw new Error('denied');
    }
    if (!orient._listening) {
      addEventListener('deviceorientation', onEvent);
      orient._listening = true;
    }
    // On attend une première mesure : un ordinateur n'en envoie jamais.
    await new Promise((r) => {
      const t0 = performance.now();
      const iv = setInterval(() => {
        if (orient._abg || performance.now() - t0 > 900) { clearInterval(iv); r(); }
      }, 50);
    });
  } catch { /* refusé ou indisponible */ }
  if (!orient._abg) { orient.source = 'manual'; fromManual(); }
  else { orient.source = 'sensor'; updateOrient(); }
  recenter();
  return orient.source;
}

// Visée au doigt (sans capteurs) : dx, dy en radians.
export function dragView(dx, dy) {
  if (orient.source === 'sensor') return;
  orient.source = 'manual';
  orient._yaw += dx;
  orient._pitch = Math.max(-1.2, Math.min(1.2, orient._pitch + dy));
}

export const yawOf = (v) => Math.atan2(v[0], v[1]);
export const pitchOf = (v) => Math.asin(Math.max(-1, Math.min(1, v[2])));

export function recenter() {
  updateOrient();
  // Cap de référence. Téléphone pointé vers le sol (geste de rechargement) ou le plafond, le regard
  // n'a presque plus de composante horizontale : on s'appuie alors sur le haut de l'écran.
  const f = orient.fwd, u = orient.up;
  orient.yaw0 = Math.atan2(f[0] - f[2] * u[0], f[1] - f[2] * u[1]);
}

// Direction monde pour un cap (relatif au cap de référence) et une élévation.
export function dirFrom(yaw, pitch) {
  const y = yaw + orient.yaw0, cp = Math.cos(pitch);
  return [Math.sin(y) * cp, Math.cos(y) * cp, Math.sin(pitch)];
}

// Cap et élévation du regard, relatifs au cap de référence.
export function viewAngles() {
  let y = yawOf(orient.fwd) - orient.yaw0;
  y = Math.atan2(Math.sin(y), Math.cos(y));
  return { yaw: y, pitch: pitchOf(orient.fwd) };
}

export const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
