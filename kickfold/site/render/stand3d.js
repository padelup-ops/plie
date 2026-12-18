// Scène 3D du stand : l'iPhone Duo (modèle 3D acheté, duo.glb, jamais publié) et un support pliable aimanté au dos.
import * as THREE from 'three';
import { GLTFLoader } from './lib/loaders/GLTFLoader.js';
import { RoomEnvironment } from 'three/addons/RoomEnvironment.js';

// Repère du téléphone debout, ouvert : écran vers +Z, dos vers −Z, bas du téléphone vers y = Y0.
export const BACK = -0.0032;
export const S = { W: 0.0755, L: 0.0845, T: 0.0019, R: 0.011, X0: 0.0035, GAP: 0.0025 };  // plaque et béquille (m) : toute la moitié du dos, du bas jusque sous le bloc photo

// Tissu finement tissé (sergé) : une tuile de 1,1 mm répétée, en teinte (léger chiné) et en relief.
const WEAVE = {};
function weave(bump) {
  const k = bump ? 'b' : 'c'; if (WEAVE[k]) return WEAVE[k];
  const n = 32, cv = document.createElement('canvas'); cv.width = cv.height = n; const c = cv.getContext('2d');
  c.fillStyle = bump ? '#808080' : '#ffffff'; c.fillRect(0, 0, n, n);
  for (let y = 0; y < n; y += 4) for (let x = 0; x < n; x += 4) {
    const o = ((x + y) / 4) % 2;
    c.fillStyle = bump ? (o ? '#c8c8c8' : '#3c3c3c') : (o ? '#ffffff' : '#d4d6d6');
    c.fillRect(x, y, 4, 4);
  }
  const t = new THREE.CanvasTexture(cv); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(1 / 0.0011, 1 / 0.0011); t.anisotropy = 8;
  if (!bump) t.colorSpace = THREE.SRGBColorSpace;
  return (WEAVE[k] = t);
}

function panel(color) {
  const { W, L, R, T } = S, s = new THREE.Shape();
  s.moveTo(R, 0); s.lineTo(W - R, 0); s.quadraticCurveTo(W, 0, W, R); s.lineTo(W, L - R); s.quadraticCurveTo(W, L, W - R, L);
  s.lineTo(R, L); s.quadraticCurveTo(0, L, 0, L - R); s.lineTo(0, R); s.quadraticCurveTo(0, 0, R, 0);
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

  // Le stand : une plaque aimantée au dos, et une béquille articulée en haut de la plaque.
  const stand = new THREE.Group(); lean.add(stand);
  const yb = S.GAP, hinge = yb + S.L;
  const plate = panel(color); plate.position.set(S.X0, yb, -S.T); stand.add(plate);
  const leg = new THREE.Group(); leg.position.set(S.X0, hinge, -S.T); stand.add(leg);
  const flap = panel(color); flap.position.set(0, -S.L, -S.T); leg.add(flap);
  const pin = new THREE.Mesh(new THREE.CylinderGeometry(S.T * 0.98, S.T * 0.98, S.W - 2 * S.R, 24), plate.material); pin.rotation.z = Math.PI / 2;
  pin.position.set(S.X0 + S.W / 2, hinge - S.T * 0.2, -S.T); pin.castShadow = true; stand.add(pin);

  // o : { cam, target, fov, lean (degrés), open (0..1 : la béquille va jusqu'au sol), away (m : stand écarté du dos), tilt (degrés, stand en approche), stand: false pour le cacher }
  function shot(o) {
    const a = THREE.MathUtils.degToRad(o.lean || 0);
    lean.rotation.x = -a;
    const hy = hinge * Math.cos(a) - S.T * Math.sin(a);
    const full = a + Math.acos(Math.min(1, hy / S.L));          // angle qui pose la béquille au sol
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
