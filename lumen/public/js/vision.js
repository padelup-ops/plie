// Détection des joueurs dans l'image caméra (MediaPipe Pose, exécuté sur
// l'appareil) + « signature de tenue » pour savoir QUI est dans le viseur.
// Chargé à la demande : le mode Solo n'en a pas besoin et reste très léger.
import { SIG_BINS } from '/shared/config.js';

const BASE = '/vendor/mediapipe';
const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);

// Transforme les 33 points d'un corps en zones de touche (pixels vidéo).
export function personFrom(lms, vw, vh) {
  const P = (i) => ({ x: lms[i].x * vw, y: lms[i].y * vh, v: lms[i].visibility ?? 1 });
  const nose = P(0), earL = P(7), earR = P(8), shL = P(11), shR = P(12), hipL = P(23), hipR = P(24);
  if (shL.v < 0.35 && shR.v < 0.35) return null;
  const shMid = { x: (shL.x + shR.x) / 2, y: (shL.y + shR.y) / 2 };
  const shW = dist(shL, shR);
  const hipsOk = hipL.v > 0.3 || hipR.v > 0.3;
  const hipMid = hipsOk ? { x: (hipL.x + hipR.x) / 2, y: (hipL.y + hipR.y) / 2 } : { x: shMid.x, y: shMid.y + shW * 1.5 };
  const torsoH = Math.max(dist(shMid, hipMid), shW * 0.8, 8);
  const headR = Math.max(dist(earL, earR) * 0.75, shW * 0.28, torsoH * 0.2);
  const head = { x: nose.x, y: nose.y, r: headR };
  const pad = torsoH * 0.12;
  const halfMin = torsoH * 0.25; // personne de profil : largeur minimale
  let x0 = Math.min(shL.x, shR.x, hipMid.x - halfMin) - pad, x1 = Math.max(shL.x, shR.x, hipMid.x + halfMin) + pad;
  let y0 = Math.min(shL.y, shR.y) - pad, y1 = Math.max(hipMid.y, shMid.y + torsoH) + pad;
  const torso = { x0, y0, x1, y1 };
  // boîte englobante de tout le corps visible
  let bx0 = Math.min(x0, head.x - headR), by0 = Math.min(y0, head.y - headR), bx1 = Math.max(x1, head.x + headR), by1 = y1;
  for (let i = 11; i < 33; i++) {
    const p = P(i);
    if (p.v < 0.5) continue;
    bx0 = Math.min(bx0, p.x); bx1 = Math.max(bx1, p.x); by0 = Math.min(by0, p.y); by1 = Math.max(by1, p.y);
  }
  return { head, torso, box: { x0: bx0, y0: by0, x1: bx1, y1: by1 }, size: torsoH / Math.max(vw, vh) };
}

// Zone touchée par un point (pixels vidéo) avec une tolérance, ou null.
export function hitZone(person, x, y, tol) {
  const { head, torso, box } = person;
  if (Math.hypot(x - head.x, y - head.y) <= head.r + tol * 0.6) return 'head';
  if (x >= torso.x0 - tol && x <= torso.x1 + tol && y >= torso.y0 - tol && y <= torso.y1 + tol) return 'body';
  const t = tol * 0.5;
  if (x >= box.x0 - t && x <= box.x1 + t && y >= box.y0 - t && y <= box.y1 + t) return 'limb';
  return null;
}

const ZONE_RANK = { head: 3, body: 2, limb: 1 };
// La meilleure cible sous le viseur : zone la plus précise, puis la plus proche (la plus grande).
export function pickTarget(persons, x, y, tol) {
  let best = null;
  for (const p of persons) {
    const zone = hitZone(p, x, y, tol);
    if (!zone) continue;
    const score = ZONE_RANK[zone] * 10 + p.size;
    if (!best || score > best.score) best = { person: p, zone, score };
  }
  return best;
}

let sigCanvas = null;
// Histogramme de couleurs du torse (voir shared/config.js).
export function signature(source, person) {
  const { torso } = person;
  const w = torso.x1 - torso.x0, h = torso.y1 - torso.y0;
  const sx = torso.x0 + w * 0.2, sy = torso.y0 + h * 0.15, sw = w * 0.6, sh = h * 0.6;
  sigCanvas ??= Object.assign(document.createElement('canvas'), { width: 16, height: 20 });
  const ctx = sigCanvas.getContext('2d', { willReadFrequently: true });
  try {
    ctx.drawImage(source, sx, sy, sw, sh, 0, 0, 16, 20);
    return histogram(ctx.getImageData(0, 0, 16, 20).data);
  } catch { return null; }
}

export function histogram(data) {
  const bins = new Array(SIG_BINS).fill(0);
  let n = 0;
  for (let i = 0; i < data.length; i += 4) {
    const r = data[i] / 255, g = data[i + 1] / 255, b = data[i + 2] / 255;
    const max = Math.max(r, g, b), min = Math.min(r, g, b), d = max - min;
    const s = max === 0 ? 0 : d / max;
    if (s > 0.28 && max > 0.2) {
      let hue = max === r ? ((g - b) / d) % 6 : max === g ? (b - r) / d + 2 : (r - g) / d + 4;
      if (hue < 0) hue += 6;
      bins[Math.floor((hue / 6) * 8) % 8]++;
    } else bins[max < 0.3 ? 8 : max < 0.65 ? 9 : 10]++;
    n++;
  }
  return bins.map((v) => +(v / (n || 1)).toFixed(4));
}

let lumaCanvas = null;
// Luminosité moyenne de l'image (0..255), pour prévenir quand il fait trop sombre.
export function frameLuma(source) {
  lumaCanvas ??= Object.assign(document.createElement('canvas'), { width: 8, height: 8 });
  const ctx = lumaCanvas.getContext('2d', { willReadFrequently: true });
  try {
    ctx.drawImage(source, 0, 0, 8, 8);
    const d = ctx.getImageData(0, 0, 8, 8).data;
    let s = 0;
    for (let i = 0; i < d.length; i += 4) s += 0.299 * d[i] + 0.587 * d[i + 1] + 0.114 * d[i + 2];
    return s / 64;
  } catch { return 128; }
}

// Crée le détecteur. { mock:true } = détecteur factice (tests, démo sans caméra).
export async function createVision({ eco = false, mock = false } = {}) {
  if (mock) return mockVision();
  const { FilesetResolver, PoseLandmarker } = await import(`${BASE}/vision_bundle.mjs`);
  const fileset = await FilesetResolver.forVisionTasks(`${BASE}/wasm`);
  const make = (delegate) => PoseLandmarker.createFromOptions(fileset, {
    baseOptions: { modelAssetPath: `${BASE}/pose_landmarker_lite.task`, delegate },
    runningMode: 'VIDEO',
    numPoses: eco ? 2 : 4,
    minPoseDetectionConfidence: 0.5, minPosePresenceConfidence: 0.5, minTrackingConfidence: 0.5,
  });
  // iOS : le délégué GPU de MediaPipe est capricieux dans Safari, on reste sur
  // le CPU (WASM + SIMD), largement suffisant pour ce modèle léger.
  const ios = /iPhone|iPad|iPod/.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
  let lm;
  try { lm = await make(ios ? 'CPU' : 'GPU'); } catch { lm = await make('CPU'); }
  let lastTs = 0, cost = 30;
  return {
    mock: false,
    get cost() { return cost; },
    // Retourne les personnes visibles (zones en pixels vidéo).
    detect(video) {
      const vw = video.videoWidth, vh = video.videoHeight;
      if (!vw || video.readyState < 2) return [];
      const ts = Math.max(lastTs + 1, performance.now()); lastTs = ts;
      const t0 = performance.now();
      let res;
      try { res = lm.detectForVideo(video, ts); } catch { return []; }
      cost = cost * 0.8 + (performance.now() - t0) * 0.2;
      const out = [];
      for (const lms of res.landmarks ?? []) {
        const p = personFrom(lms, vw, vh);
        if (p) out.push(p);
      }
      return out;
    },
    close() { try { lm.close(); } catch { /* déjà fermé */ } },
  };
}

// Détecteur factice : lit window.__mockPersons (boîtes normalisées 0..1).
function mockVision() {
  return {
    mock: true, cost: 1,
    detect(video) {
      const vw = video.videoWidth || 1280, vh = video.videoHeight || 720;
      const list = window.__mockPersons ?? [{ x: 0.5, y: 0.5, h: 0.5 }];
      return list.map((m) => {
        const H = m.h * vh, cx = m.x * vw, cy = m.y * vh, tw = H * 0.3, th = H * 0.36;
        const torso = { x0: cx - tw / 2, y0: cy - th / 2, x1: cx + tw / 2, y1: cy + th / 2 };
        const head = { x: cx, y: cy - th / 2 - H * 0.1, r: H * 0.07 };
        return {
          head, torso, mockSig: m.sig,
          box: { x0: cx - tw * 0.8, y0: head.y - head.r, x1: cx + tw * 0.8, y1: cy + H * 0.5 },
          size: th / Math.max(vw, vh),
        };
      });
    },
    close() {},
  };
}
