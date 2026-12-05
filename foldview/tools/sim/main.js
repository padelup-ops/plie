// FOLDVIEW CLOCK : la simulation de l'effet.
//
// Un iPhone Duo à moitié plié est posé sur un bureau. La caméra de la simulation joue les yeux de la personne : à
// chaque image, l'écran est redessiné pour ces yeux-là avec la projection hors axe de l'app (core.js). Si le calcul
// est juste, la pièce semble rigidement fixée derrière la vitre quand la tête bouge.
//
// Paramètres de l'adresse :
//   hinge=110        angle de la charnière (la moitié haute est à 180 − hinge degrés du bureau)
//   depth=0.8        profondeur de la pièce, en multiple du grand côté de la fenêtre
//   eye=x,y,z        position des yeux dans la pièce, en centimètres (sinon : la souris, ou t)
//   t=3.5            instant du mouvement de tête de démonstration, en secondes
//   mode=window      window : l'écran affiche la projection hors axe (l'app). truth : la vraie pièce en 3D, vue par un
//                    trou à la place de l'écran (la référence). flat : une image fixe, sans suivi (le témoin).
//   view=eye         eye : on regarde par les yeux. side : vue de côté, avec la tête et la pyramide de vue.
//   frames=dossier   au lieu de la pièce quadrillée, affiche les images de l'app : dossier/index.json (voir capture.mjs)
//   raise=camera     la moitié relevée du modèle 3D : camera (celle du bloc photo) ou screen (celle de l'écran extérieur)
//   hud=0            sans le bandeau
import * as THREE from 'three';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';
import { applyOffAxis, restEye, roomBox, windowQuad } from './core.js';
import { createDuo } from './duo.js';
import { buildGridRoom, deckCanvas } from './room.js';

const params = new URLSearchParams(location.search);
const number = (key, fallback) => (params.has(key) ? Number(params.get(key)) : fallback);
const hinge = number('hinge', 110);
const mode = params.get('mode') ?? 'window';
const viewMode = params.get('view') ?? 'eye';
const hud = document.getElementById('hud');
if (params.get('hud') === '0') hud.classList.add('off');

const canvas = document.getElementById('view');
const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, stencil: true, preserveDrawingBuffer: true });
renderer.setPixelRatio(number('scale', Math.min(2, window.devicePixelRatio)));
renderer.outputColorSpace = THREE.SRGBColorSpace;
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 1.0;
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
renderer.autoClear = false;

// MARK: Le bureau et l'appareil

const world = new THREE.Scene();
world.background = new THREE.Color(0x0b0f14);
world.environment = new THREE.PMREMGenerator(renderer).fromScene(new RoomEnvironment(), 0.04).texture;
const sun = new THREE.DirectionalLight(0xfff1dd, 2.2);
sun.position.set(-0.35, 0.9, 0.5);
sun.castShadow = true;
sun.shadow.mapSize.set(2048, 2048);
Object.assign(sun.shadow.camera, { left: -0.4, right: 0.4, top: 0.4, bottom: -0.4, near: 0.1, far: 3 });
sun.shadow.bias = -0.0004;
sun.shadow.radius = 6;
world.add(sun);

const duo = await createDuo(hinge, params.get('raise') ?? 'camera');
world.add(duo.group);
renderer.localClippingEnabled = duo.clipping;
const elevation = (180 - hinge) * Math.PI / 180;
const quad = windowQuad(duo.width, duo.height, elevation);
const box = roomBox(quad, Math.max(duo.width, duo.height) * number('depth', 0.8));

const desk = new THREE.Mesh(new THREE.PlaneGeometry(4, 4), new THREE.MeshStandardMaterial({ color: 0x9c7450, roughness: 0.72, metalness: 0 }));
desk.rotation.x = -Math.PI / 2;
desk.position.y = -duo.thickness - 0.0008;
desk.receiveShadow = true;
world.add(desk);

// MARK: Ce que montrent les deux moitiés de l'écran

const room = new THREE.Scene();
room.background = new THREE.Color(params.get('bg') ? 0xff0000 : 0x000000);
const roomGroup = new THREE.Group();
room.add(roomGroup);
buildGridRoom(roomGroup, renderer, quad, box);
const ball = roomGroup.getObjectByName('ball');
const ballHome = ball.position.clone();

const pixels = 2600;  // pixels par mètre × 10 : la moitié d'écran fait 1108 × 788 points, rendue en @2,35
const target = new THREE.WebGLRenderTarget(Math.round(duo.width * pixels * 10), Math.round(duo.height * pixels * 10), { samples: 4 });
target.texture.colorSpace = THREE.SRGBColorSpace;
const lens = new THREE.PerspectiveCamera();

// La fenêtre : la moitié relevée.
const pane = new THREE.Mesh(new THREE.PlaneGeometry(duo.width, duo.height), new THREE.MeshBasicMaterial({ map: target.texture, toneMapped: false }));
pane.matrixAutoUpdate = false;
pane.matrix.makeBasis(quad.right, quad.up, quad.normal).setPosition(quad.center);
world.add(pane);
// La moitié posée : le sol s'y prolonge, à l'échelle.
const deckTexture = new THREE.CanvasTexture(deckCanvas(duo.width, duo.height));
deckTexture.colorSpace = THREE.SRGBColorSpace;
deckTexture.anisotropy = renderer.capabilities.getMaxAnisotropy();
const deck = new THREE.Mesh(new THREE.PlaneGeometry(duo.width, duo.height), new THREE.MeshBasicMaterial({ map: deckTexture, toneMapped: false }));
deck.rotation.x = -Math.PI / 2;
deck.position.set(0, 0.00005, duo.height / 2);
world.add(deck);
// Un reflet léger sur les deux vitres.
const sheen = new THREE.MeshPhysicalMaterial({ color: 0xffffff, transparent: true, opacity: 0.05, roughness: 0.04, metalness: 0, depthWrite: false });
for (const glass of [pane, deck]) {
  const copy = new THREE.Mesh(glass.geometry, sheen);
  copy.matrixAutoUpdate = false;
  // La fenêtre a déjà sa matrice ; celle de la moitié posée se calcule depuis sa position et sa rotation.
  if (glass.matrixAutoUpdate) glass.updateMatrix();
  copy.matrix.copy(glass.matrix);
  copy.renderOrder = 5;
  world.add(copy);
}

// Mode « truth » : la vraie pièce, vue par un trou découpé à la place de l'écran (tampon de pochoir).
if (mode === 'truth') {
  pane.material = new THREE.MeshBasicMaterial({ colorWrite: false, depthWrite: false, stencilWrite: true, stencilRef: 1,
    stencilFunc: THREE.AlwaysStencilFunc, stencilZPass: THREE.ReplaceStencilOp });
  pane.renderOrder = 10;
  roomGroup.traverse(m => {
    if (!m.isMesh) return;
    m.material = m.material.clone();
    Object.assign(m.material, { stencilWrite: true, stencilRef: 1, stencilFunc: THREE.EqualStencilFunc, toneMapped: false });
  });
  room.background = null;
}

// Les images de l'app (captures du simulateur), à la place de la pièce quadrillée.
let frames = null;
if (params.has('frames')) {
  const base = params.get('frames').replace(/\/$/, '');
  const index = await (await fetch(base + '/index.json')).json();
  const loader = new THREE.TextureLoader();
  frames = await Promise.all(index.frames.map(async f => {
    const texture = await loader.loadAsync(base + '/' + f.file);
    texture.colorSpace = THREE.SRGBColorSpace;
    return { eye: new THREE.Vector3(...f.eye).multiplyScalar(0.01), texture };
  }));
}

// MARK: Les yeux

const camera = new THREE.PerspectiveCamera(number('fov', 22), 1, 0.05, 20);
const rest = restEye(quad);
let pointer = null;
window.addEventListener('pointermove', e => {
  pointer = { x: e.clientX / innerWidth * 2 - 1, y: 1 - e.clientY / innerHeight * 2 };
});

/** Le mouvement de tête de démonstration : on se penche à gauche, à droite, on se lève un peu, on s'approche. */
export function demoEye(t) {
  const a = t * 2 * Math.PI / 8;
  return new THREE.Vector3(rest.x + 0.21 * Math.sin(a), rest.y + 0.02 + 0.09 * Math.sin(a * 0.5 + 1), rest.z - 0.02 - 0.07 * Math.cos(a));
}

function currentEye(t) {
  if (params.has('eye')) return new THREE.Vector3(...params.get('eye').split(',').map(Number)).multiplyScalar(0.01);
  if (params.has('t') || !pointer) return demoEye(t);
  return new THREE.Vector3(rest.x + pointer.x * 0.30, rest.y + pointer.y * 0.16, rest.z);
}

// La tête et la pyramide de vue, pour la vue de côté.
const head = new THREE.Mesh(new THREE.SphereGeometry(0.085, 32, 20), new THREE.MeshStandardMaterial({ color: 0xe9d2bd, roughness: 0.8 }));
const rays = new THREE.LineSegments(new THREE.BufferGeometry(), new THREE.LineBasicMaterial({ color: 0x73f2ff, transparent: true, opacity: 0.7 }));
if (viewMode === 'side') world.add(head, rays);

function resize() {
  const w = innerWidth, h = innerHeight;
  renderer.setSize(w, h, false);
  camera.aspect = w / h;
  camera.updateProjectionMatrix();
}
window.addEventListener('resize', resize);
resize();

/** Dessine une image pour l'instant t (secondes). */
function draw(t) {
  const eye = currentEye(t);
  ball.position.copy(ballHome).y += Math.sin(t * 1.3) * 0.004;

  // 1. Ce que l'écran affiche.
  if (frames) {
    // L'image de l'app prise depuis la position la plus proche des yeux.
    let best = frames[0];
    for (const f of frames) if (f.eye.distanceTo(eye) < best.eye.distanceTo(eye)) best = f;
    pane.material.map = best.texture;
  } else if (mode !== 'truth') {
    applyOffAxis(lens, mode === 'flat' ? rest : eye, quad);
    renderer.setRenderTarget(target);
    renderer.clear();
    renderer.render(room, lens);
    renderer.setRenderTarget(null);
  }

  // 2. La scène, vue par les yeux ou de côté.
  if (viewMode === 'side') {
    camera.position.set(0.95, 0.42, 0.42);
    camera.lookAt(0, 0.12, 0.22);
    head.position.copy(eye).add(new THREE.Vector3(0, -0.01, 0.07));
    const corners = [quad.bottomLeft, quad.bottomRight, quad.topRight, quad.topLeft];
    rays.geometry.setFromPoints(corners.flatMap((c, i) => [eye, c, c, corners[(i + 1) % 4]]));
  } else {
    camera.position.copy(eye);
    camera.lookAt(0, duo.height * 0.30, duo.height * 0.30);
  }
  renderer.clear();
  renderer.render(world, camera);
  if (mode === 'truth') {
    // La vraie pièce, seulement là où le pochoir a été marqué par la vitre. On oublie la profondeur de l'appareil :
    // la pièce est derrière l'écran, et dans la zone de la vitre rien de l'appareil ne passe devant elle.
    renderer.clearDepth();
    renderer.render(room, camera);
  }

  const cm = v => (v * 100).toFixed(0).padStart(4, ' ');
  hud.innerHTML = `<b>${duo.source}</b> · charnière ${hinge}° · yeux x ${cm(eye.x)} y ${cm(eye.y)} z ${cm(eye.z)} cm · ${
    frames ? "images de l'app" : mode === 'truth' ? 'vraie pièce (référence)' : mode === 'flat' ? 'image fixe (sans suivi)' : 'projection hors axe'}`;
}

// Pour les captures : window.frame(t) dessine l'instant t et rend quand c'est fait.
window.frame = async t => { draw(t); };
window.ready = true;
if (params.has('t')) {
  draw(number('t', 0));
} else {
  const start = performance.now();
  renderer.setAnimationLoop(() => draw((performance.now() - start) / 1000));
}
