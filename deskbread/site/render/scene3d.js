// Scène 3D partagée par les rendus du site et par la vidéo promo.
// L'iPhone Duo (modèle 3D acheté, duo.glb) posé sur un bureau, et les patins (six couleurs, un petit visage, et l'édition Noël).
import * as THREE from 'three';
import { GLTFLoader } from './lib/loaders/GLTFLoader.js';
import { RoomEnvironment } from 'three/addons/RoomEnvironment.js';

export const COLORS = { black: '#23252B', chalk: '#F4F1EA', cobalt: '#2438E8', citron: '#DDF247', coral: '#FF6F59', forest: '#1F6B4E' };
// Éditions : hors de la gamme des six couleurs (la vidéo promo n'aligne que COLORS).
export const EDITIONS = { noel: '#C8102E' };   // Pantone 186 C
const BODY = { ...COLORS, ...EDITIONS };
const LIGHT_INK = { black: 1, cobalt: 1, forest: 1 };
export const NOEL = { snow: '#F4F1EA', ink: '#16181D', holly: '#1F6B4E', cheek: '#FF8FA8' };

// Points d'appui, dans le repère du téléphone debout (écran vers +Z, dos vers −Z), mesurés sur le modèle.
const BACK = -0.0032, DEEP = -0.0089;           // dos du boîtier, sommet du bloc photo
const LENS_IN = [0.045, 0.102, DEEP], LENS_OUT = [0.070, 0.102, DEEP];
const EDGE_NEAR = [-0.079, 0.004, BACK], EDGE_FAR = [-0.079, 0.114, BACK];
const FOOT = [0.068, 0.016];                    // le patin : moitié des caméras, coin du bas
const POSES = {
  rest: [LENS_IN, LENS_OUT, EDGE_NEAR],          // sans patin : repose sur les objectifs et le bord du bas
  rock: [LENS_IN, EDGE_NEAR, EDGE_FAR],          // on appuie sur le coin opposé : il descend jusqu'à la table
  foot: [LENS_OUT, [FOOT[0], FOOT[1], DEEP], EDGE_NEAR], // avec patin : objectifs, patin et bord opposé
};
function poseOf(pts) {
  const [a, b, c] = pts.map(p => new THREE.Vector3(...p));
  const up = new THREE.Vector3().subVectors(b, a).cross(new THREE.Vector3().subVectors(c, a)).normalize();
  if (up.z < 0) up.negate();
  const ex = new THREE.Vector3(1, 0, 0).addScaledVector(up, -up.x).normalize();
  const ez = new THREE.Vector3().crossVectors(ex, up);
  const m = new THREE.Matrix4().set(ex.x, ex.y, ex.z, 0, up.x, up.y, up.z, -up.dot(a), ez.x, ez.y, ez.z, 0, 0, 0, 0, 1);
  const pos = new THREE.Vector3(), quat = new THREE.Quaternion(), s = new THREE.Vector3(); m.decompose(pos, quat, s);
  return { pos, quat };
}

// Le visage : deux yeux ronds écartés, deux joues roses, une petite bouche ronde. Il est symétrique de haut en bas,
// pour rester à l'endroit que le patin soit posé sur sa base ou collé sous le téléphone.
const ARC = 24, SEG = ARC + 2;
const vOf = (deg) => (2 + (deg / 90) * ARC) / SEG;
function faceTexture(name) {
  const cv = document.createElement('canvas'); cv.width = 1024; cv.height = 512; const c = cv.getContext('2d');
  c.fillStyle = BODY[name]; c.fillRect(0, 0, 1024, 512);
  if (name === 'noel') snowCap(c);
  const ink = LIGHT_INK[name] ? '#F4F1EA' : '#16181D';
  const y = (1 - vOf(47)) * 512, cx = 512, glint = LIGHT_INK[name] ? BODY[name] : name === 'noel' ? NOEL.snow : '#FFFFFF';
  const dot = (x, yy, rx, ry, fill) => { c.fillStyle = fill; c.beginPath(); c.ellipse(x, yy, rx, ry, 0, 0, Math.PI * 2); c.fill(); };
  c.globalAlpha = name === 'coral' ? 0.6 : 0.85; for (const d of [-1, 1]) dot(cx + d * 138, y, 36, 30, name === 'coral' ? '#FFD3C8' : '#FF8FA8'); c.globalAlpha = 1;
  for (const d of [-1, 1]) { dot(cx + d * 70, y, 28, 38, ink); dot(cx + d * 70 + 9, y - 12, 8, 10, glint); dot(cx + d * 70 + 9, y + 12, 8, 10, glint); }
  dot(cx, y, 11, 15, ink);
  const t = new THREE.CanvasTexture(cv); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 8; return t;
}
// Édition Noël : un chapeau de neige vu de dessus, avec des coulures sur les côtés et le dos (jamais au-dessus des yeux),
// et un brin de houx : deux feuilles vertes et trois baies (ni neige ni vert à leur place : le rouge du corps apparaît).
// Le dessin est fait à plat, vu de dessus, en millimètres (+y vers le visage), puis reporté sur le dôme.
// Mêmes formules que deskbread/supplier/build_noel.py, qui en tire l'illustration pour le fabricant.
export const NOEL_TOP = {
  cap: (deg) => {                                  // rayon du bord de la neige (mm, vu de dessus) ; deg = angle depuis le visage
    const a = Math.abs(((deg + 540) % 360) - 180), sm = (x) => x * x * (3 - 2 * x);
    let r = 2.5 + 0.5 * sm(Math.min(1, Math.max(0, (a - 62) / 25))) + 0.05 * Math.sin(deg * Math.PI / 20);
    for (const [c, w, len] of [[100, 13, 0.45], [140, 15, 0.6], [180, 13, 0.5], [-100, 13, 0.45], [-140, 15, 0.6]]) {
      const d = (((deg - c + 540) % 360) - 180) / w; if (Math.abs(d) < 1) r += len * Math.cos(d * Math.PI / 2) ** 2;
    }
    return r;
  },
  holly: { x: 0, y: 1.45, len: 1.45, half: 0.42, tilt: 15 },
  berries: [[-0.3, 0.1], [0.3, 0.1], [0, -0.26]], berryR: 0.27, ring: 0.12,
  leafHalf: (t) => Math.pow(Math.sin(Math.PI * t), 0.85) * (0.78 + 0.22 * Math.abs(Math.cos(Math.PI * 3 * t))),
};
function noelTop() {
  const N = 1200, k = N / 12, cv = document.createElement('canvas'); cv.width = cv.height = N; const c = cv.getContext('2d');
  const P = (x, y) => [N / 2 + x * k, N / 2 - y * k], T = NOEL_TOP, H = T.holly;
  const poly = (pts, fill) => { c.fillStyle = fill; c.beginPath(); pts.forEach((q, i) => c[i ? 'lineTo' : 'moveTo'](...P(...q))); c.closePath(); c.fill(); };
  const circ = (x, y, r, fill) => { c.fillStyle = fill; c.beginPath(); c.arc(...P(x, y), r * k, 0, Math.PI * 2); c.fill(); };
  const cap = []; for (let d = 0; d < 360; d += 0.5) { const r = T.cap(d), a = d * Math.PI / 180; cap.push([r * Math.sin(a), r * Math.cos(a)]); }
  poly(cap, NOEL.snow);
  for (const side of [-1, 1]) {
    const a = (side < 0 ? 180 + H.tilt : -H.tilt) * Math.PI / 180, ux = Math.cos(a), uy = Math.sin(a), pts = [];
    for (let i = 0; i <= 60; i++) { const t = i / 60, w = H.half * T.leafHalf(t); pts.push([H.x + ux * H.len * t - uy * w, H.y + uy * H.len * t + ux * w]); }
    for (let i = 60; i >= 0; i--) { const t = i / 60, w = H.half * T.leafHalf(t); pts.push([H.x + ux * H.len * t + uy * w, H.y + uy * H.len * t - ux * w]); }
    poly(pts, NOEL.holly);
  }
  for (const [x, y] of T.berries) circ(H.x + x, H.y + y, T.berryR + T.ring, NOEL.snow);
  for (const [x, y] of T.berries) circ(H.x + x, H.y + y, T.berryR, BODY.noel);
  return { cv, N, k };
}
// Report sur le dôme : chaque point de la texture correspond à un point du dôme, donc à un point de la vue de dessus.
function snowCap(c) {
  const { cv, N, k } = noelTop(), top = cv.getContext('2d').getImageData(0, 0, N, N).data;
  const H = Math.ceil((1 - vOf(40)) * 512), img = c.getImageData(0, 0, 1024, H), out = img.data, S = 3;
  for (let y = 0; y < H; y++) for (let x = 0; x < 1024; x++) {
    let r = 0, g = 0, b = 0, n = 0;
    for (let sy = 0; sy < S; sy++) for (let sx = 0; sx < S; sx++) {
      const deg = ((1 - (y + (sy + 0.5) / S) / 512) * SEG - 2) / ARC * 90; if (deg < 0) continue;
      const rho = 5 * Math.pow(Math.cos(Math.min(90, deg) * Math.PI / 180), 0.8), phi = ((x + (sx + 0.5) / S) / 1024) * Math.PI * 2 - Math.PI;
      const i = Math.round(N / 2 + rho * Math.sin(phi) * k), j = Math.round(N / 2 - rho * Math.cos(phi) * k), o = (j * N + i) * 4;
      const a = top[o + 3] / 255; r += top[o] * a; g += top[o + 1] * a; b += top[o + 2] * a; n += a;
    }
    const q = (y * 1024 + x) * 4, a = n / (S * S); if (!a) continue;
    out[q] = out[q] * (1 - a) + r / S / S; out[q + 1] = out[q + 1] * (1 - a) + g / S / S; out[q + 2] = out[q + 2] * (1 - a) + b / S / S;
  }
  c.putImageData(img, 0, 0);
}
function footGeometry() {
  const R = 0.005, HT = BACK - DEEP, pts = [new THREE.Vector2(0, 0), new THREE.Vector2(R, 0), new THREE.Vector2(R, HT * 0.16)];
  for (let i = 1; i <= ARC; i++) { const a = (i / ARC) * Math.PI / 2; pts.push(new THREE.Vector2(R * Math.pow(Math.cos(a), 0.8), HT * 0.16 + HT * 0.84 * Math.sin(a))); }
  return new THREE.LatheGeometry(pts, 96);
}

export async function createScene({ width, height, dpr = 1 }) {
  const renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true, preserveDrawingBuffer: true });
  renderer.setPixelRatio(dpr); renderer.setSize(width, height); renderer.setClearColor(0x000000, 0);
  renderer.toneMapping = THREE.ACESFilmicToneMapping; renderer.toneMappingExposure = 1.05; renderer.outputColorSpace = THREE.SRGBColorSpace;
  renderer.shadowMap.enabled = true; renderer.shadowMap.type = THREE.PCFSoftShadowMap;
  const scene = new THREE.Scene();
  scene.environment = new THREE.PMREMGenerator(renderer).fromScene(new RoomEnvironment(), 0.04).texture;
  const key = new THREE.DirectionalLight(0xffffff, 2.2); key.position.set(-0.25, 0.6, 0.22); key.castShadow = true;
  key.shadow.mapSize.set(4096, 4096); key.shadow.radius = 5; key.shadow.bias = -0.00008; key.shadow.normalBias = 0.0004;
  Object.assign(key.shadow.camera, { left: -0.22, right: 0.22, top: 0.22, bottom: -0.22, near: 0.1, far: 1.6 });
  scene.add(key); scene.add(new THREE.HemisphereLight(0xffffff, 0xE8E2D4, 0.9));
  const ground = new THREE.Mesh(new THREE.PlaneGeometry(4, 4), new THREE.ShadowMaterial({ opacity: 0.34 }));
  ground.rotation.x = -Math.PI / 2; ground.receiveShadow = true; scene.add(ground);
  const camera = new THREE.PerspectiveCamera(28, width / height, 0.005, 10);
  const P = Object.fromEntries(Object.entries(POSES).map(([k, v]) => [k, poseOf(v)]));

  const phone = new THREE.Group(); scene.add(phone);
  const g = await new Promise(r => new GLTFLoader().load('duo.glb', r));
  ['Armature', 'Armature_off'].forEach(n => { const o = g.scene.getObjectByName(n); o.parent.remove(o); });
  g.scene.getObjectByName('Armature_screen').position.x -= 0.21;
  // Écran intérieur : un simple dégradé (pas de capture d'écran).
  const cv = document.createElement('canvas'); cv.width = cv.height = 512; const cx = cv.getContext('2d');
  const gr = cx.createLinearGradient(0, 0, 512, 512); gr.addColorStop(0, '#1B2BC4'); gr.addColorStop(0.55, '#2D43F2'); gr.addColorStop(1, '#8D9BFF');
  cx.fillStyle = gr; cx.fillRect(0, 0, 512, 512);
  const tex = new THREE.CanvasTexture(cv); tex.colorSpace = THREE.SRGBColorSpace;
  g.scene.traverse(o => {
    if (!o.isMesh) return;
    o.castShadow = true; o.frustumCulled = false;
    const n = o.material.name;
    if (n === 'screen_lg_screen') { o.material.emissiveMap = tex; o.material.emissive = new THREE.Color(1, 1, 1); o.material.emissiveIntensity = 0.9; o.material.toneMapped = false; o.castShadow = false; }
    if (n === 'screen_screen ') { o.material.emissiveMap = null; o.material.emissive = new THREE.Color(0, 0, 0); o.material.color = new THREE.Color(0x050506); o.material.map = null; }
    o.material.needsUpdate = true;
  });
  phone.add(g.scene);
  const mixer = new THREE.AnimationMixer(g.scene); mixer.clipAction(g.animations.find(c => c.name === 'ArmatureAction_screen')).play(); mixer.setTime(0);

  const geo = footGeometry();
  const mats = Object.fromEntries(Object.keys(BODY).map(n => { const t = faceTexture(n); return [n, new THREE.MeshPhysicalMaterial({ map: t, roughness: 0.6, emissiveMap: t, emissive: 0xffffff, emissiveIntensity: 0.2 })]; }));
  const makeFoot = () => { const m = new THREE.Mesh(geo, mats.citron); m.castShadow = true; return m; };
  const foot = makeFoot(); phone.add(foot);               // le patin collé au dos du téléphone
  const loose = Object.keys(BODY).map(() => { const m = makeFoot(); scene.add(m); return m; }); // les patins posés sur le bureau

  // L'anneau qui marque l'endroit où le doigt appuie.
  const ring = new THREE.Mesh(new THREE.RingGeometry(0.0086, 0.0112, 64), new THREE.MeshBasicMaterial({ color: 0xffffff, transparent: true, toneMapped: false }));
  ring.position.set(-0.055, 0.093, 0.0026); phone.add(ring);

  // o : { cam, target, fov, pose ('rest' | 'foot' | 'stand' | 'none'), rock (0..1), ring (0..1 ou null), ground,
  //       foot : { color, spin (degrés), scale, wide, at: [x, y] } ou absent, loose : [{ color, x, z, spin, scale, wide, y }] }
  function shot(o) {
    phone.visible = o.pose !== 'none';
    if (o.pose === 'stand') { phone.position.set(0, o.lift || 0, 0); phone.quaternion.identity(); }
    else if (phone.visible) {
      const a = P[o.pose], k = o.rock || 0;
      phone.position.lerpVectors(a.pos, P.rock.pos, o.pose === 'rest' ? k : 0);
      phone.quaternion.copy(a.quat); if (o.pose === 'rest') phone.quaternion.slerp(P.rock.quat, k);
    }
    foot.visible = !!o.foot;
    if (o.foot) {
      foot.material = mats[o.foot.color || 'citron'];
      foot.position.set(FOOT[0], FOOT[1], BACK); foot.rotation.set(-Math.PI / 2, 0, 0); foot.rotateY(THREE.MathUtils.degToRad(o.foot.spin || 0));
      const s = o.foot.scale == null ? 1 : o.foot.scale; foot.scale.setScalar(Math.max(0.0001, s));
      if (o.foot.wide) foot.scale.set(s * o.foot.wide, s, s * o.foot.wide);   // wide : diamètre multiplié, hauteur inchangée
      if (o.foot.at) foot.position.set(o.foot.at[0], o.foot.at[1], BACK);
    }
    loose.forEach((m, i) => {
      const l = (o.loose || [])[i]; m.visible = !!l; if (!l) return;
      m.material = mats[l.color]; m.position.set(l.x, l.y || 0, l.z); m.rotation.set(0, THREE.MathUtils.degToRad(l.spin || 0), 0);
      m.scale.setScalar(Math.max(0.0001, l.scale == null ? 1 : l.scale));
      if (l.wide) m.scale.set(m.scale.x * l.wide, m.scale.y, m.scale.z * l.wide);
    });
    ring.visible = o.ring != null;
    if (ring.visible) { ring.scale.setScalar(0.35 + 1.25 * o.ring); ring.material.opacity = 0.95 * (1 - o.ring) ** 1.4; }
    ground.visible = o.ground !== false;
    camera.fov = o.fov || 28; camera.updateProjectionMatrix();
    camera.position.set(...o.cam); camera.lookAt(...o.target);
    renderer.render(scene, camera);
  }
  return { canvas: renderer.domElement, shot };
}
