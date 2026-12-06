// FOLDVIEW CLOCK : les images du site, filmées sur le modèle 3D.
//
// Le site ne distribue pas le modèle (c'est une licence achetée) : il rejoue des images rendues ici. Trois plans :
//   film   l'appareil se déplie, la tête va et vient, il se replie (en boucle)            window.render({ shot: 'film', t, opaque: true })
//   look   l'appareil posé, vu par des yeux qu'on déplace (la souris du visiteur)          window.render({ shot: 'look', x, y })
//   turn   l'appareil posé, la caméra tourne autour (le visiteur le fait pivoter)          window.render({ shot: 'turn', az, el })
//   stand  l'appareil grand ouvert, debout comme sur un support : tout l'écran est la vitre window.render({ shot: 'stand', az, el })
// t est en secondes (0 à FILM) ; x et y de −1 à 1 ; az et el sont en degrés. Voir capture.mjs (commande « site »).
import * as THREE from 'three';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';
import { applyOffAxis, restEye, roomBox, windowQuad } from './core.js';
import { createDuo } from './duo.js';
import { buildZenRoom, zenDeckCanvas } from './zen.js';

const params = new URLSearchParams(location.search);
const PLATE = 0xdedcd5;   // la couleur de la planche du site (pour le film, qui n'a pas de transparence)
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
world.environmentIntensity = 0.9;
const key = new THREE.DirectionalLight(0xffffff, 1.6);
key.position.set(-0.35, 0.9, 0.5);
key.castShadow = true;
key.shadow.mapSize.set(2048, 2048);
Object.assign(key.shadow.camera, { left: -0.3, right: 0.3, top: 0.3, bottom: -0.3, near: 0.1, far: 3 });
key.shadow.bias = -0.0004;
key.shadow.radius = 14;
key.shadow.blurSamples = 16;
world.add(key);

const duo = await createDuo(110, 'camera');
world.add(duo.group);
renderer.localClippingEnabled = duo.clipping;

// Le sol ne montre que l'ombre de l'appareil.
const floor = new THREE.Mesh(new THREE.PlaneGeometry(8, 8), new THREE.ShadowMaterial({ opacity: 0.24 }));
floor.rotation.x = -Math.PI / 2;
floor.position.y = -duo.thickness - 0.0006;
floor.receiveShadow = true;
world.add(floor);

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
const deckTexture = new THREE.CanvasTexture(zenDeckCanvas(duo.width, duo.height));
deckTexture.colorSpace = THREE.SRGBColorSpace;
deckTexture.anisotropy = renderer.capabilities.getMaxAnisotropy();
const deck = new THREE.Mesh(new THREE.PlaneGeometry(duo.width, duo.height), new THREE.MeshBasicMaterial({ map: deckTexture, toneMapped: false, fog: false }));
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

let quad = null, box = null, builtFor = null;
/** Règle l'angle de la moitié relevée (degrés au-dessus du bureau) et reconstruit la pièce pour cette vitre. */
function pose(elevationDegrees) {
  const rounded = Math.round(elevationDegrees * 20) / 20;
  if (builtFor === rounded) return;
  builtFor = rounded;
  const elevation = rounded * Math.PI / 180;
  duo.setElevation?.(elevation);
  quad = windowQuad(duo.width, duo.height, elevation);
  box = roomBox(quad, Math.max(duo.width, duo.height) * 0.8);
  roomGroup.traverse(m => { m.geometry?.dispose(); m.material?.map?.dispose(); m.material?.dispose?.(); });
  buildZenRoom(roomGroup, renderer, quad, box);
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
  box = roomBox(quad, duo.height * 1.1);
  roomGroup.traverse(m => { m.geometry?.dispose(); m.material?.map?.dispose(); m.material?.dispose?.(); });
  buildZenRoom(roomGroup, renderer, quad, box);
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

/** Un point sur la sphère autour de l'appareil : azimut (0 = face), hauteur au-dessus de l'horizon, distance. */
function orbit(azimuthDegrees, heightDegrees, distance) {
  const a = azimuthDegrees * Math.PI / 180, h = heightDegrees * Math.PI / 180;
  return new THREE.Vector3(Math.sin(a) * Math.cos(h), Math.sin(h), Math.cos(a) * Math.cos(h)).multiplyScalar(distance).add(LOOK);
}

function draw(spec) {
  let eye, lit = 1, elevation = 70, aim = LOOK;
  if (spec.shot === 'stand') {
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
  pane.material.color.setScalar(lit);
  deck.material.color.setScalar(lit);
  if (applyOffAxis(lens, eye, quad)) {
    renderer.setRenderTarget(target);
    renderer.clear();
    renderer.render(room, lens);
    renderer.setRenderTarget(null);
  }
  camera.position.copy(eye);
  camera.lookAt(aim);
  renderer.setClearColor(PLATE, spec.opaque ? 1 : 0);
  renderer.clear();
  renderer.render(world, camera);
}

window.render = spec => { draw(spec); return canvas.toDataURL(spec.type ?? 'image/webp', spec.quality ?? 0.82); };
window.FILM = FILM;
draw({ shot: params.get('shot') ?? 'look', t: Number(params.get('t') ?? 5), x: Number(params.get('x') ?? 0), y: Number(params.get('y') ?? 0),
  az: Number(params.get('az') ?? 30), el: Number(params.get('el') ?? 24) });
window.ready = true;
