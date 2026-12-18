// Scène 3D du stand : l'iPhone Duo (modèle 3D acheté, duo.glb, jamais publié) et un support pliable aimanté au dos.
import * as THREE from 'three';
import { GLTFLoader } from './lib/loaders/GLTFLoader.js';
import { RoomEnvironment } from 'three/addons/RoomEnvironment.js';

// Repère du téléphone debout, ouvert : écran vers +Z, dos vers −Z, bas du téléphone vers y = Y0.
export const BACK = -0.0032;
// Plaque et béquille (m) : toute la moitié du dos, du bas jusque sous le bloc photo.
// R : grands coins du bas. RT : petits coins du haut. BAND : bande de charnière en haut, fixe ; la béquille se plie au pli juste dessous.
export const S = { W: 0.0755, L: 0.0845, T: 0.0019, R: 0.013, RT: 0.0025, BAND: 0.0055, X0: 0.0035, GAP: 0.0025 };

// Tissu finement tissé (sergé) : des côtes en diagonale, une tuile de 1,6 mm répétée, en teinte (léger chiné) et en relief.
const WEAVE = {};
function weave(bump) {
  const k = bump ? 'b' : 'c'; if (WEAVE[k]) return WEAVE[k];
  const n = 64, cv = document.createElement('canvas'); cv.width = cv.height = n; const c = cv.getContext('2d'), im = c.createImageData(n, n);
  for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) {
    const d = ((x + y) % 32) / 32;                                   // deux côtes par tuile, à 45°
    const rib = 0.5 - 0.5 * Math.cos(d * 2 * Math.PI);               // 0 au creux, 1 au sommet de la côte
    const yarn = 0.5 - 0.5 * Math.cos(((x - y + 2 * n) % 16) / 16 * 2 * Math.PI);   // les fils, en travers de la côte
    const h = rib * (0.78 + 0.22 * yarn);
    const v = bump ? Math.round(40 + 190 * h) : Math.round(255 * (0.80 + 0.20 * h));
    const o = 4 * (y * n + x); im.data[o] = im.data[o + 1] = im.data[o + 2] = v; im.data[o + 3] = 255;
  }
  c.putImageData(im, 0, 0);
  const t = new THREE.CanvasTexture(cv); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(1 / 0.0016, 1 / 0.0016); t.anisotropy = 8;
  if (!bump) t.colorSpace = THREE.SRGBColorSpace;
  return (WEAVE[k] = t);
}

// Fond d'écran du téléphone : des dunes au crépuscule, dessinées ici (image originale, aucune image d'un tiers).
function wallpaper() {
  const W = 1408, H = 1008, cv = document.createElement('canvas'); cv.width = W; cv.height = H; const c = cv.getContext('2d');
  const sky = c.createLinearGradient(0, 0, 0, H * 0.62);
  [[0, '#27324A'], [0.38, '#5C5873'], [0.7, '#C98C7C'], [1, '#F2C79B']].forEach(([t, k]) => sky.addColorStop(t, k));
  c.fillStyle = sky; c.fillRect(0, 0, W, H);
  const sun = c.createRadialGradient(W * 0.66, H * 0.56, 0, W * 0.66, H * 0.56, H * 0.5);
  sun.addColorStop(0, 'rgba(255,236,200,.95)'); sun.addColorStop(0.12, 'rgba(255,214,160,.55)'); sun.addColorStop(1, 'rgba(255,200,150,0)');
  c.fillStyle = sun; c.fillRect(0, 0, W, H);
  // Cinq plans de dunes, du plus lointain (clair, brumeux) au plus proche (sombre).
  const dunes = [[0.52, 26, 0.9, 0.3, '#E2A982', '#C98667'], [0.58, 40, 0.62, 1.9, '#D08F68', '#A9644C'], [0.66, 58, 0.44, 4.1, '#B4704F', '#83473A'],
    [0.76, 76, 0.3, 0.8, '#8A4D3E', '#57302E'], [0.88, 90, 0.21, 2.9, '#55302F', '#2A1B22']];
  for (const [y0, amp, freq, ph, top, bottom] of dunes) {
    const yAt = (x) => H * y0 + amp * Math.sin(x / W * Math.PI * 2 * freq * 2.2 + ph) + amp * 0.45 * Math.sin(x / W * Math.PI * 2 * freq * 5.3 + ph * 2.1);
    c.beginPath(); c.moveTo(0, H); for (let x = 0; x <= W; x += 8) c.lineTo(x, yAt(x)); c.lineTo(W, H); c.closePath();
    const g = c.createLinearGradient(0, H * y0 - amp, 0, H * y0 + amp * 4); g.addColorStop(0, top); g.addColorStop(1, bottom);
    c.fillStyle = g; c.fill();
    // l'arête éclairée de la dune
    c.beginPath(); for (let x = 0; x <= W; x += 8) c[x ? 'lineTo' : 'moveTo'](x, yAt(x) + 1.5); c.strokeStyle = 'rgba(255,225,190,.28)'; c.lineWidth = 3; c.stroke();
  }
  // la barre d'accueil, en bas de l'écran
  c.fillStyle = 'rgba(255,255,255,.85)'; c.beginPath(); c.roundRect(W / 2 - 110, H - 30, 220, 9, 5); c.fill();
  return cv;
}

function panel(color, L = S.L, rb = S.R, rt = S.RT) {
  // Contour d'un panneau : rayon rb aux deux coins du bas, rt aux deux coins du haut (0 = coin vif).
  const { W, T } = S, s = new THREE.Shape(), q = Math.PI / 2;
  s.moveTo(rb, 0); s.lineTo(W - rb, 0); if (rb) s.absarc(W - rb, rb, rb, -q, 0, false);
  s.lineTo(W, L - rt); if (rt) s.absarc(W - rt, L - rt, rt, 0, q, false);
  s.lineTo(rt, L); if (rt) s.absarc(rt, L - rt, rt, q, 2 * q, false);
  s.lineTo(0, rb); if (rb) s.absarc(rb, rb, rb, 2 * q, 3 * q, false);
  const b = 0.0005, g = new THREE.ExtrudeGeometry(s, { depth: T - 2 * b, bevelEnabled: true, bevelThickness: b, bevelSize: b, bevelSegments: 4, curveSegments: 24 });
  g.translate(0, 0, b);
  const m = new THREE.Mesh(g, new THREE.MeshPhysicalMaterial({ color, roughness: 0.86, sheen: 0.5, sheenRoughness: 0.7, map: weave(), bumpMap: weave(true), bumpScale: 0.6 }));
  m.castShadow = true; m.receiveShadow = true; return m;
}

export async function createScene({ width, height, dpr = 1, color = '#2438E8' }) {
  const renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true, preserveDrawingBuffer: true });
  renderer.setPixelRatio(dpr); renderer.setSize(width, height); renderer.setClearColor(0x000000, 0);
  renderer.toneMapping = THREE.ACESFilmicToneMapping; renderer.toneMappingExposure = 1.05; renderer.outputColorSpace = THREE.SRGBColorSpace;
  renderer.shadowMap.enabled = true; renderer.shadowMap.type = THREE.PCFSoftShadowMap;
  const scene = new THREE.Scene();
  scene.environment = new THREE.PMREMGenerator(renderer).fromScene(new RoomEnvironment(), 0.04).texture;
  const key = new THREE.DirectionalLight(0xffffff, 2.2); key.position.set(-0.3, 0.6, -0.1); key.castShadow = true;
  key.shadow.mapSize.set(4096, 4096); key.shadow.radius = 5; key.shadow.bias = -0.00008; key.shadow.normalBias = 0.0004;
  Object.assign(key.shadow.camera, { left: -0.25, right: 0.25, top: 0.25, bottom: -0.25, near: 0.1, far: 1.6 });
  scene.add(key); scene.add(new THREE.HemisphereLight(0xffffff, 0xE8E2D4, 0.9));
  const ground = new THREE.Mesh(new THREE.PlaneGeometry(4, 4), new THREE.ShadowMaterial({ opacity: 0.3 }));
  ground.rotation.x = -Math.PI / 2; ground.receiveShadow = true; scene.add(ground);
  const camera = new THREE.PerspectiveCamera(28, width / height, 0.005, 10);

  const lean = new THREE.Group(); scene.add(lean);            // pivote autour de l'arête basse du dos
  const phone = new THREE.Group(); lean.add(phone);
  const g = await new Promise(r => new GLTFLoader().load('duo.glb', r));
  ['Armature', 'Armature_off'].forEach(n => { const o = g.scene.getObjectByName(n); o.parent.remove(o); });
  g.scene.getObjectByName('Armature_screen').position.x -= 0.21;
  const tex = new THREE.CanvasTexture(wallpaper()); tex.colorSpace = THREE.SRGBColorSpace; tex.flipY = false; tex.anisotropy = 8;
  g.scene.traverse(o => {
    if (!o.isMesh) return;
    o.castShadow = true; o.frustumCulled = false;
    const n = o.material.name;
    if (n === 'screen_lg_screen') { o.material.emissiveMap = tex; o.material.emissive = new THREE.Color(1, 1, 1); o.material.emissiveIntensity = 0.9; o.material.toneMapped = false; o.castShadow = false; }
    if (n === 'screen_screen ') { o.material.emissiveMap = null; o.material.emissive = new THREE.Color(0, 0, 0); o.material.color = new THREE.Color(0x050506); o.material.map = null; }
    // Au pli, des faces très fines du châssis, vues par la tranche, traversaient l'écran en traits noirs : le châssis est repoussé d'un cran en profondeur.
    if (n === 'duo') { o.material.polygonOffset = true; o.material.polygonOffsetFactor = 3; o.material.polygonOffsetUnits = 3; }
    o.material.needsUpdate = true;
  });
  phone.add(g.scene);
  const mixer = new THREE.AnimationMixer(g.scene); mixer.clipAction(g.animations.find(c => c.name === 'ArmatureAction_screen')).play(); mixer.setTime(0);
  phone.updateMatrixWorld(true);
  const box = new THREE.Box3().setFromObject(phone); const Y0 = box.min.y;
  phone.position.set(0, -Y0, -BACK);                           // l'arête basse du dos passe par l'origine de « lean »
  window.bbox = { min: box.min.toArray(), max: box.max.toArray() };
  { // bas du bloc photo : plus petit y des points qui dépassent du dos
    let lo = 1, xl = 1, xr = -1; const v = new THREE.Vector3();
    g.scene.traverse(o => { if (!o.isMesh) return; const a = o.geometry.attributes.position; for (let i = 0; i < a.count; i += 1) { v.fromBufferAttribute(a, i); if (o.isSkinnedMesh) o.applyBoneTransform(i, v); v.applyMatrix4(o.matrixWorld);
      if (v.z < -0.0045 - BACK * 0 && v.z < BACK - 0.0012) { lo = Math.min(lo, v.y - 0); xl = Math.min(xl, v.x); xr = Math.max(xr, v.x); } } });
    window.island = { lo: lo + 0, xl, xr, Y0 };
  }

  // Le stand, comme une feuille pliée en deux : une plaque aimantée au dos ; en haut, une bande de charnière fixe, rabattue sur la plaque ;
  // sous cette bande, un pli, autour duquel la béquille s'ouvre.
  const stand = new THREE.Group(); lean.add(stand);
  const yb = S.GAP, top = yb + S.L, hinge = top - S.BAND, LEG = S.L - S.BAND, CREASE = 0.00035;
  const plate = panel(color); plate.position.set(S.X0, yb, -S.T); stand.add(plate);
  const band = panel(color, S.BAND - CREASE, 0, S.RT); band.position.set(S.X0, hinge + CREASE, -2 * S.T); stand.add(band);
  const fold = new THREE.Mesh(new THREE.CylinderGeometry(S.T, S.T, S.W - 2 * S.RT, 24, 1, false, Math.PI, Math.PI), plate.material); fold.rotation.z = Math.PI / 2;
  fold.position.set(S.X0 + S.W / 2, top - S.T * 0.35, -S.T); fold.castShadow = true; stand.add(fold);   // le dos arrondi du pli, tout en haut
  const leg = new THREE.Group(); leg.position.set(S.X0, hinge, -2 * S.T); stand.add(leg);              // pivot sur la face extérieure : le tissu y est continu
  const flap = panel(color, LEG, S.R, 0); flap.position.set(0, -LEG, 0); leg.add(flap);

  // o : { cam, target, fov, lean (degrés), open (0..1 : la béquille va jusqu'au sol), away (m : stand écarté du dos), tilt (degrés, stand en approche), stand: false pour le cacher }
  function shot(o) {
    const a = THREE.MathUtils.degToRad(o.lean || 0);
    lean.rotation.x = -a;
    const hy = hinge * Math.cos(a) - 2 * S.T * Math.sin(a);
    const full = a + Math.acos(Math.min(1, hy / LEG));          // angle qui pose la béquille au sol
    leg.rotation.x = (o.open == null ? 0 : o.open) * full + THREE.MathUtils.degToRad(o.extra || 0);
    stand.visible = o.stand !== false;
    stand.position.set(0, 0, -(o.away || 0)); stand.rotation.set(0, 0, 0);
    if (o.tilt) { stand.rotation.y = THREE.MathUtils.degToRad(o.tilt); stand.rotation.x = THREE.MathUtils.degToRad(-o.tilt * 0.4); }
    ground.visible = o.ground !== false;
    camera.fov = o.fov || 28; camera.updateProjectionMatrix();
    camera.position.set(...o.cam); camera.lookAt(...o.target);
    renderer.render(scene, camera);
  }
  return { canvas: renderer.domElement, shot };
}
