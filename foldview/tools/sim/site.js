// FOLDVIEW CLOCK : les images du site, filmées sur le modèle 3D.
//
// Le site ne distribue pas le modèle (c'est une licence achetée) : il rejoue des images rendues ici. Trois plans :
//   film   l'appareil se déplie, la tête va et vient, il se replie (en boucle)            window.render({ shot: 'film', t, opaque: true })
//   look   l'appareil posé, vu par des yeux qu'on déplace (la souris du visiteur)          window.render({ shot: 'look', x, y })
//   turn   l'appareil posé, la caméra tourne autour (le visiteur le fait pivoter)          window.render({ shot: 'turn', az, el })
//   stand  l'appareil grand ouvert, debout comme sur un support : tout l'écran est la vitre window.render({ shot: 'stand', az, el })
//   promo  la vidéo de présentation : gros plans sur fond noir (ouvrir la page avec studio=dark)  window.render({ shot: 'promo', t })
// t est en secondes (0 à FILM) ; x et y de −1 à 1 ; az et el sont en degrés. Voir capture.mjs (commande « site »).
import * as THREE from 'three';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';
import { applyOffAxis, deckQuad, foldBox, restEye, roomBox, windowQuad } from './core.js';
import { createDuo } from './duo.js';
import { buildZenRoom } from './zen.js';

const params = new URLSearchParams(location.search);
const DARK = params.get('studio') === 'dark';   // le studio de la vidéo de présentation : fond noir, liserés froids
const PLATE = DARK ? 0x000000 : 0xdedcd5;   // la couleur de la planche du site (pour le film, qui n'a pas de transparence)
const canvas = document.getElementById('view');
const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, preserveDrawingBuffer: true, alpha: true });
renderer.setPixelRatio(Number(params.get('scale') ?? 1));
renderer.outputColorSpace = THREE.SRGBColorSpace;
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 1.05;
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
renderer.autoClear = false;

// MARK: Le studio : papier clair sans horizon, une lumière douce. L'appareil est détouré (fond transparent).

const world = new THREE.Scene();
world.environment = new THREE.PMREMGenerator(renderer).fromScene(new RoomEnvironment(), 0.04).texture;
world.environmentIntensity = DARK ? 0.22 : 0.9;
const key = new THREE.DirectionalLight(0xffffff, DARK ? 0.5 : 1.6);
key.position.set(-0.35, 0.9, 0.5);
key.castShadow = true;
key.shadow.mapSize.set(2048, 2048);
Object.assign(key.shadow.camera, { left: -0.3, right: 0.3, top: 0.3, bottom: -0.3, near: 0.1, far: 3 });
key.shadow.bias = -0.0004;
key.shadow.radius = 14;
key.shadow.blurSamples = 16;
world.add(key);
if (DARK) {
  // Deux lumières froides, de derrière : elles dessinent les tranches de l'appareil sur le noir.
  for (const [x, y, z, power] of [[-0.6, 0.5, -0.7, 5], [0.7, 0.25, -0.5, 3.5], [0.1, 0.9, 0.2, 0.6]]) {
    const rim = new THREE.DirectionalLight(0x6fa8ff, power);
    rim.position.set(x, y, z);
    world.add(rim);
  }
}

const duo = await createDuo(110, 'camera');
world.add(duo.group);
renderer.localClippingEnabled = duo.clipping;

// Le sol ne montre que l'ombre de l'appareil.
const floor = new THREE.Mesh(new THREE.PlaneGeometry(8, 8), new THREE.ShadowMaterial({ opacity: 0.24 }));
floor.rotation.x = -Math.PI / 2;
floor.position.y = -duo.thickness - 0.0006;
floor.receiveShadow = true;
if (!DARK) world.add(floor);

// MARK: Les deux moitiés de l'écran

const room = new THREE.Scene();
room.background = new THREE.Color(0x0c0a08);
const roomGroup = new THREE.Group();
room.add(roomGroup);
const target = new THREE.WebGLRenderTarget(Math.round(duo.width * 26000), Math.round(duo.height * 26000), { samples: 4 });
target.texture.colorSpace = THREE.SRGBColorSpace;
const lens = new THREE.PerspectiveCamera();

const pane = new THREE.Mesh(new THREE.PlaneGeometry(duo.width, duo.height), new THREE.MeshBasicMaterial({ map: target.texture, toneMapped: false, fog: false }));
pane.matrixAutoUpdate = false;
world.add(pane);
// La moitié couchée est l'autre pan de la vitre : la même pièce, vue du même œil, avec sa propre projection.
const deckTarget = new THREE.WebGLRenderTarget(Math.round(duo.width * 26000), Math.round(duo.height * 26000), { samples: 4 });
deckTarget.texture.colorSpace = THREE.SRGBColorSpace;
const deckLens = new THREE.PerspectiveCamera();
const deck = new THREE.Mesh(new THREE.PlaneGeometry(duo.width, duo.height), new THREE.MeshBasicMaterial({ map: deckTarget.texture, toneMapped: false, fog: false }));
deck.rotation.x = -Math.PI / 2;
deck.position.set(0, 0.00005, duo.height / 2);
world.add(deck);
const sheen = new THREE.MeshPhysicalMaterial({ color: 0xffffff, transparent: true, opacity: 0.05, roughness: 0.04, depthWrite: false });
const paneSheen = new THREE.Mesh(pane.geometry, sheen);
paneSheen.matrixAutoUpdate = false;
paneSheen.renderOrder = 5;
const deckSheen = new THREE.Mesh(deck.geometry, sheen);
deckSheen.rotation.copy(deck.rotation);
deckSheen.position.copy(deck.position);
deckSheen.renderOrder = 5;
world.add(paneSheen, deckSheen);

// MARK: La pose

let quad = null, box = null, builtFor = null, lower = null;
/** Règle l'angle de la moitié relevée (degrés au-dessus du bureau) et reconstruit la pièce pour cette vitre. */
function pose(elevationDegrees) {
  const rounded = Math.round(elevationDegrees * 20) / 20;
  if (builtFor === rounded) return;
  builtFor = rounded;
  const elevation = rounded * Math.PI / 180;
  duo.setElevation?.(elevation);
  quad = windowQuad(duo.width, duo.height, elevation);
  lower = deckQuad(quad, duo.height);
  box = foldBox(quad, duo.height, duo.height * 0.78 * 0.8, duo.width * 0.12, duo.height * 0.6);
  roomGroup.traverse(m => { m.geometry?.dispose(); m.material?.map?.dispose(); m.material?.dispose?.(); });
  buildZenRoom(roomGroup, renderer, quad, box, DARK);
  pane.matrix.makeBasis(quad.right, quad.up, quad.normal).setPosition(quad.center);
  paneSheen.matrix.copy(pane.matrix);
}

// MARK: Debout : l'appareil grand ouvert, relevé d'un bloc autour de son bord bas. Tout l'écran devient la vitre.

let standing = false;
function stand(elevationDegrees) {
  if (standing) return;
  standing = true;
  builtFor = 'stand';
  const elevation = elevationDegrees * Math.PI / 180;
  duo.setElevation?.(0);
  const rig = new THREE.Group();
  rig.rotation.x = elevation;
  world.add(rig);
  rig.add(duo.group);
  duo.group.position.z = -duo.height;
  rig.updateMatrixWorld(true);
  // Les plans de coupe du modèle sont dans le repère du monde : ils suivent l'appareil.
  const moved = new THREE.Matrix4().makeRotationX(elevation).multiply(new THREE.Matrix4().makeTranslation(0, 0, -duo.height));
  const seen = new Set();
  duo.group.traverse(m => {
    for (const material of [m.material].flat()) for (const plane of material?.clippingPlanes ?? []) {
      if (!seen.has(plane)) { seen.add(plane); plane.applyMatrix4(moved); }
    }
  });
  quad = windowQuad(duo.width, duo.height * 2, elevation);
  lower = null;
  box = roomBox(quad, duo.height * 1.1);
  roomGroup.traverse(m => { m.geometry?.dispose(); m.material?.map?.dispose(); m.material?.dispose?.(); });
  buildZenRoom(roomGroup, renderer, quad, box, DARK);
  pane.matrix.makeBasis(quad.right, quad.up, quad.normal).setPosition(quad.center).scale(new THREE.Vector3(1, 2, 1));
  paneSheen.matrix.copy(pane.matrix);
  deck.visible = deckSheen.visible = false;
  floor.position.y = -duo.thickness * Math.cos(elevation) - 0.0006;
}

const camera = new THREE.PerspectiveCamera(Number(params.get('fov') ?? 15.5), 1, 0.05, 20);
function resize() {
  renderer.setSize(innerWidth, innerHeight, false);
  camera.aspect = innerWidth / innerHeight;
  camera.updateProjectionMatrix();
}
window.addEventListener('resize', resize);
resize();

const smooth = (a, b, x) => { const t = Math.max(0, Math.min(1, (x - a) / (b - a))); return t * t * (3 - 2 * t); };
const mix = (a, b, t) => a + (b - a) * t;
const LOOK = new THREE.Vector3(0, 0.026, 0.012);
const FILM = 11;   // secondes

// La vidéo de présentation : des gros plans qui glissent, coupés net. Par plan : la durée, d'où la caméra regarde
// (azimut, hauteur, distance, du début à la fin), ce qu'elle vise, son inclinaison sur le côté et sa focale.
const PROMO = [
  { time: 2.5, az: [-34, -16], el: [22, 26], dist: [0.19, 0.17], aim: [[-0.008, 0.0, -0.004], [0.004, 0.002, -0.006]], roll: [-14, -10], fov: 30 },
  { time: 2.1, az: [38, 52], el: [40, 34], dist: [0.17, 0.155], aim: [[0, -0.02, 0.035], [-0.006, -0.018, 0.026]], roll: [9, 12], fov: 32 },
  { time: 2.3, az: [14, -4], el: [26, 30], dist: [0.22, 0.2], aim: [[0.03, -0.012, -0.07], [0.026, -0.012, -0.07]], roll: [-5, -8], fov: 26 },
  { time: 2.3, az: [84, 50], el: [12, 18], dist: [0.3, 0.27], aim: [[0, 0.02, 0], [0, 0.015, 0]], roll: [0, 0], fov: 24 },
  { time: 2.5, az: [-28, -14], el: [34, 30], dist: [0.36, 0.31], aim: [[0, 0.02, 0.012], [0, 0.02, 0.012]], roll: [6, 0], fov: 26, open: [14, 70], lit: [0.12, 1] },
  { time: 1.3, az: [-14, 16], el: [30, 26], dist: [0.31, 1.1], aim: [[0, 0.02, 0.012], [0, 0.025, 0.01]], roll: [0, 0], fov: 26, away: true },
];
const PROMO_TIME = PROMO.reduce((sum, cut) => sum + cut.time, 0);

/** Un point sur la sphère autour de l'appareil : azimut (0 = face), hauteur au-dessus de l'horizon, distance. */
function orbit(azimuthDegrees, heightDegrees, distance) {
  const a = azimuthDegrees * Math.PI / 180, h = heightDegrees * Math.PI / 180;
  return new THREE.Vector3(Math.sin(a) * Math.cos(h), Math.sin(h), Math.cos(a) * Math.cos(h)).multiplyScalar(distance).add(LOOK);
}

function draw(spec) {
  let eye, lit = 1, elevation = 70, aim = LOOK, roll = 0, fade = 1, clock = null;
  if (spec.shot === 'promo') {
    let start = 0, cut = PROMO[0];
    for (const c of PROMO) { cut = c; if (spec.t < start + c.time) break; start += c.time; }
    const u = Math.max(0, Math.min(1, (spec.t - start) / cut.time));
    // Les plans glissent à vitesse constante ; le dernier s'éloigne en accélérant et s'éteint.
    const k = cut.away ? u * u : u;
    elevation = cut.open ? mix(cut.open[0], cut.open[1], smooth(0.05, 0.85, u)) : 70;
    pose(elevation);
    if (cut.lit) lit = mix(cut.lit[0], cut.lit[1], smooth(0.1, 0.7, u));
    aim = new THREE.Vector3(...cut.aim[0]).lerp(new THREE.Vector3(...cut.aim[1]), k);
    eye = orbit(mix(cut.az[0], cut.az[1], k), mix(cut.el[0], cut.el[1], k), mix(cut.dist[0], cut.dist[1], k)).sub(LOOK).add(aim);
    roll = mix(cut.roll[0], cut.roll[1], k) * Math.PI / 180;
    fade = smooth(0, 0.5, spec.t) * (cut.away ? 1 - smooth(0.5, 1, u) : 1);
    if (camera.fov !== cut.fov) { camera.fov = cut.fov; camera.updateProjectionMatrix(); }
    // L'horloge tourne : la trotteuse saute d'une seconde à l'autre, avec un petit élan.
    const whole = Math.floor(spec.t), part = spec.t - whole;
    clock = 30 + whole + smooth(0, 0.16, part);
  } else if (spec.shot === 'stand') {
    stand(spec.elevation ?? 72);
    aim = quad.center.clone().add(new THREE.Vector3(0, -0.012, 0));
    eye = orbit(spec.az ?? 24, spec.el ?? 12, spec.distance ?? 1.0).sub(LOOK).add(aim);
  } else if (spec.shot === 'film') {
    // Le film du début, en boucle : l'appareil se déplie, la tête va et vient deux fois, l'appareil se replie.
    const t = spec.t, T = FILM;
    const open = smooth(0.4, 2.9, t) * (1 - smooth(T - 1.9, T - 0.3, t));
    elevation = mix(9, 70, open);
    pose(elevation);
    lit = 0.3 + 0.7 * smooth(0.2, 1.4, t) * (1 - smooth(T - 1.2, T - 0.2, t));
    const rest = restEye(windowQuad(duo.width, duo.height, 70 * Math.PI / 180));
    const restHeight = Math.asin((rest.y - LOOK.y) / rest.distanceTo(LOOK)) * 180 / Math.PI;
    const arrive = smooth(0.2, 3.2, t) * (1 - smooth(T - 2.1, T - 0.1, t));
    const swing = smooth(3.0, 3.8, t) * (1 - smooth(T - 2.9, T - 2.1, t));
    const u = (t - 3.0) / (T - 5.1);
    eye = orbit(mix(-36, 0, arrive) + 20 * swing * Math.sin(u * 4 * Math.PI), mix(56, restHeight, arrive) + 4 * swing * Math.sin(u * 8 * Math.PI),
      mix(0.76, rest.distanceTo(LOOK) + 0.06, arrive));
  } else if (spec.shot === 'turn') {
    pose(elevation);
    eye = orbit(spec.az, spec.el ?? 24, 0.64);
  } else {
    pose(elevation);
    const rest = restEye(quad);
    eye = new THREE.Vector3(rest.x + spec.x * 0.23, rest.y + spec.y * 0.10, rest.z - Math.abs(spec.x) * 0.03 - 0.02);
  }

  // Ce que l'écran affiche : la pièce, pour ces yeux-là. Vu de derrière, la vitre n'est pas visible : on garde l'image.
  pane.material.color.setScalar(lit * fade);
  deck.material.color.setScalar(lit * fade);
  renderer.toneMappingExposure = 1.05 * fade;
  if (clock !== null) roomGroup.userData.setTime?.(10, 9, clock);
  if (applyOffAxis(lens, eye, quad)) {
    renderer.setRenderTarget(target);
    renderer.clear();
    renderer.render(room, lens);
    renderer.setRenderTarget(null);
  }
  if (lower && applyOffAxis(deckLens, eye, lower)) {
    renderer.setRenderTarget(deckTarget);
    renderer.clear();
    renderer.render(room, deckLens);
    renderer.setRenderTarget(null);
  }
  camera.position.copy(eye);
  camera.lookAt(aim);
  if (roll) camera.rotateZ(roll);
  renderer.setClearColor(PLATE, spec.opaque ? 1 : 0);
  renderer.clear();
  renderer.render(world, camera);
}

window.render = spec => { draw(spec); return canvas.toDataURL(spec.type ?? 'image/webp', spec.quality ?? 0.82); };
window.FILM = FILM;
window.PROMO = PROMO_TIME;
draw({ shot: params.get('shot') ?? 'look', t: Number(params.get('t') ?? 5), x: Number(params.get('x') ?? 0), y: Number(params.get('y') ?? 0),
  az: Number(params.get('az') ?? 30), el: Number(params.get('el') ?? 24) });
window.ready = true;
