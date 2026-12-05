// L'iPhone Duo de la simulation, à moitié plié, posé sur le bureau comme un ordinateur portable.
//
// Deux sources :
// 1. le modèle 3D acheté, s'il est présent : models/iphone_duo_static_opened.fbx et ses images (duo_Base_color.png,
//    duo_Roughness.png, duo_Metallic.png, duo_Normal_OpenGL.png, duo_Mixed_AO.png, duo_Emissive.png), jamais copiés
//    dans le dépôt ;
// 2. sinon, un Duo dessiné ici, aux bonnes proportions.
// Dans les deux cas l'appareil est placé dans le repère de la pièce : la pliure le long de x, à l'origine ; la moitié
// basse couchée vers le spectateur (z positif), son écran dans le plan y = 0 ; la moitié haute relevée.
import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';

/** L'écran intérieur de l'iPhone Duo, debout : 669 × 951 points à 460 pixels par pouce en @3x. */
export const DUO_SCREEN = { along: 0.1108, half: 0.0788 };
export const MODEL_URL = 'models/iphone_duo_static_opened.fbx';

const THICK = 0.0052, BEZEL = 0.0035, LIFT = 0.0003;

async function exists(url) {
  try { return (await fetch(url, { method: 'HEAD' })).ok; } catch { return false; }
}

/**
 * Rend { group, width, height, source } : `width` et `height` sont la taille de la fenêtre (la moitié relevée de
 * l'écran intérieur), en mètres. Les images des deux moitiés sont posées ensuite par-dessus (voir main.js).
 */
export async function createDuo(hingeDegrees, raise = 'camera') {
  const elevation = (180 - hingeDegrees) * Math.PI / 180;
  if (await exists(MODEL_URL)) {
    try { return await fromModel(elevation, raise); } catch (error) { console.warn('Modèle 3D illisible, Duo dessiné à la place :', error); }
  }
  return drawn(elevation);
}

// MARK: 1. Le modèle acheté

/** Les matières du modèle, refaites avec ses images : le fichier FBX ne sait décrire que couleur et brillance. */
async function materials() {
  const loader = new THREE.TextureLoader();
  const load = async (name, color = false) => {
    const url = `models/${name}.png`;
    if (!(await exists(url))) return null;
    const texture = await loader.loadAsync(url);
    texture.colorSpace = color ? THREE.SRGBColorSpace : THREE.NoColorSpace;
    texture.anisotropy = 8;
    return texture;
  };
  const [map, roughnessMap, metalnessMap, normalMap, aoMap, emissiveMap] = await Promise.all([
    load('duo_Base_color', true), load('duo_Roughness'), load('duo_Metallic'), load('duo_Normal_OpenGL'), load('duo_Mixed_AO'),
    load('duo_Emissive', true)]);
  if (!map) return null;
  const body = new THREE.MeshStandardMaterial({ map, roughnessMap, metalnessMap, normalMap, aoMap, emissiveMap,
    roughness: 1, metalness: 1, emissive: emissiveMap ? 0xffffff : 0x000000, envMapIntensity: 1.1 });
  const glass = new THREE.MeshPhysicalMaterial({ color: 0x0c0d10, roughness: 0.06, metalness: 0, clearcoat: 1, transparent: true, opacity: 0.35 });
  const screen = new THREE.MeshPhysicalMaterial({ color: 0x030304, roughness: 0.08, metalness: 0, clearcoat: 1 });
  return { duo: body, glass, screen };
}

/**
 * `raise` : la moitié relevée. 'camera' : celle du bloc photo ; l'autre, celle de l'écran extérieur, est alors couchée
 * bien à plat sur le bureau. 'screen' : l'inverse (l'appareil repose alors sur son bloc photo).
 */
async function fromModel(elevation, raise) {
  const { FBXLoader } = await import('three/addons/loaders/FBXLoader.js');
  const object = await new FBXLoader().loadAsync(MODEL_URL);
  const skins = await materials();
  if (skins) {
    object.traverse(m => {
      if (!m.isMesh) return;
      const pick = x => skins[x.name.trim()] ?? x;
      m.material = Array.isArray(m.material) ? m.material.map(pick) : pick(m.material);
    });
  }
  const holder = new THREE.Group();
  holder.add(object);
  holder.updateMatrixWorld(true);

  // Les repères du modèle : la pliure suit son axe Y, l'écran intérieur (screen_lg) regarde +Z.
  const meshes = [];
  object.traverse(m => { if (m.isMesh) meshes.push(m); });
  const screenBox = new THREE.Box3();
  for (const m of meshes) if (/screen_lg/.test(m.name)) screenBox.expandByObject(m);
  if (screenBox.isEmpty()) throw new Error('pas de maillage screen_lg');
  const moving = raise === 'screen' ? /^right|^screen_sm|^screen_xm/ : /^left/;
  const fixed = raise === 'screen' ? /^left/ : /^right|^screen_sm|^screen_xm/;
  const movingBox = new THREE.Box3(), fixedBox = new THREE.Box3();
  for (const m of meshes) {
    if (moving.test(m.name)) movingBox.expandByObject(m);
    if (fixed.test(m.name)) fixedBox.expandByObject(m);
  }
  const hingeX = (screenBox.min.x + screenBox.max.x) / 2;
  // De quel côté de la pliure est la moitié qui tourne ?
  const side = movingBox.isEmpty() ? -1 : Math.sign(movingBox.getCenter(new THREE.Vector3()).x - hingeX) || -1;
  const zFront = screenBox.max.z;

  // La moitié qui tourne, autour de la pliure. Le cadre du milieu traverse la pliure : deux copies, coupées à la pliure.
  const fold = new THREE.Group();
  fold.position.set(hingeX, 0, zFront);
  holder.add(fold);
  holder.updateMatrixWorld(true);
  const planeFixed = new THREE.Plane(), planeMoving = new THREE.Plane();
  const clipped = (material, plane) => {
    const list = (Array.isArray(material) ? material : [material]).map(x => { const y = x.clone(); y.clippingPlanes = [plane]; return y; });
    return list.length === 1 ? list[0] : list;
  };
  for (const m of meshes) {
    if (/glass/.test(m.name) && !skins) { m.material = m.material.clone(); m.material.transparent = true; m.material.opacity = 0.12; }
    if (/screen_lg/.test(m.name)) { m.visible = false; continue; }  // remplacé par nos deux images
    if (moving.test(m.name)) fold.attach(m);
    else if (/^middle/.test(m.name)) {
      const copy = m.clone();
      copy.material = clipped(m.material, planeMoving);
      m.parent.add(copy);
      fold.attach(copy);
      m.material = clipped(m.material, planeFixed);
    }
  }
  // La moitié qui tourne se relève vers +Z du modèle (le côté de l'écran), de `elevation` au-dessus de la moitié couchée.
  fold.rotation.y = -side * elevation;
  const movingNormal = new THREE.Vector3(side === -1 ? -1 : 1, 0, 0);

  // Mise à l'échelle et en place : la pliure sur l'axe x de la pièce, la moitié fixe couchée vers le spectateur.
  const size = screenBox.getSize(new THREE.Vector3());
  const scale = DUO_SCREEN.along / size.y;
  const group = new THREE.Group();
  group.add(holder);
  holder.matrixAutoUpdate = false;
  const rotation = new THREE.Matrix4().makeBasis(new THREE.Vector3(0, 0, -side), new THREE.Vector3(-side, 0, 0), new THREE.Vector3(0, 1, 0));
  const hinge = new THREE.Vector3(hingeX, (screenBox.min.y + screenBox.max.y) / 2, zFront);
  holder.matrix.copy(rotation).scale(new THREE.Vector3(scale, scale, scale))
    .setPosition(hinge.clone().multiplyScalar(-scale).applyMatrix4(rotation).add(new THREE.Vector3(0, -LIFT, 0)));
  holder.updateMatrixWorld(true);
  planeFixed.set(new THREE.Vector3(side === -1 ? 1 : -1, 0, 0), side === -1 ? -hingeX : hingeX).applyMatrix4(holder.matrixWorld);
  planeMoving.set(movingNormal, 0).applyMatrix4(fold.matrixWorld);
  /** Change l'angle de la moitié relevée (radians au-dessus du bureau) : pour les films où l'appareil se déplie. */
  const setElevation = angle => {
    fold.rotation.y = -side * angle;
    group.updateMatrixWorld(true);
    planeMoving.set(movingNormal, 0).applyMatrix4(fold.matrixWorld);
  };
  group.traverse(m => { if (m.isMesh) { m.castShadow = true; m.receiveShadow = true; } });
  // L'épaisseur : du plan de l'écran au point le plus bas de la moitié couchée (c'est là qu'est le bureau).
  const thickness = fixedBox.isEmpty() ? THICK : (zFront - fixedBox.min.z) * scale;
  return { group, width: DUO_SCREEN.along, height: size.x / 2 * scale, thickness, source: 'modèle 3D acheté', clipping: true, setElevation };
}

// MARK: 2. Le Duo dessiné

function drawn(elevation) {
  const { along: w, half: h } = DUO_SCREEN;
  const group = new THREE.Group();
  const frame = new THREE.MeshPhysicalMaterial({ color: 0x1c2740, metalness: 0.6, roughness: 0.3, clearcoat: 0.7, clearcoatRoughness: 0.2 });
  const glass = new THREE.MeshPhysicalMaterial({ color: 0x050608, metalness: 0.1, roughness: 0.08, clearcoat: 1 });
  const body = () => {
    const half = new THREE.Group();
    // Dans le repère d'une moitié : x le long de la pliure, y en s'éloignant de la pliure, z la normale de l'écran.
    const shell = new THREE.Mesh(new RoundedBoxGeometry(w + BEZEL * 2, h + BEZEL * 1.6, THICK, 6, THICK * 0.48), frame);
    shell.position.set(0, (h + BEZEL * 1.6) / 2 - BEZEL * 0.3, -THICK / 2 - LIFT);
    const pane = new THREE.Mesh(new THREE.PlaneGeometry(w + BEZEL * 1.3, h + BEZEL * 0.9), glass);
    pane.position.set(0, (h + BEZEL * 0.9) / 2 - BEZEL * 0.1, -LIFT * 0.6);
    half.add(shell, pane);
    half.traverse(m => { if (m.isMesh) { m.castShadow = true; m.receiveShadow = true; } });
    return half;
  };
  // La moitié relevée : penchée en arrière de `elevation` au-dessus du bureau.
  const raised = body();
  raised.matrixAutoUpdate = false;
  raised.matrix.makeBasis(new THREE.Vector3(1, 0, 0), new THREE.Vector3(0, Math.sin(elevation), -Math.cos(elevation)),
    new THREE.Vector3(0, Math.cos(elevation), Math.sin(elevation)));
  // La moitié couchée : son « haut » part vers le spectateur. Un demi-tour autour de la normale garde un repère direct.
  const deck = body();
  deck.matrixAutoUpdate = false;
  deck.matrix.makeBasis(new THREE.Vector3(-1, 0, 0), new THREE.Vector3(0, 0, 1), new THREE.Vector3(0, 1, 0));
  // La charnière
  const barrel = new THREE.Mesh(new THREE.CylinderGeometry(THICK * 0.52, THICK * 0.52, w + BEZEL * 2 - 0.004, 24), frame);
  barrel.rotation.z = Math.PI / 2;
  barrel.position.set(0, -THICK * 0.52 - LIFT, -THICK * 0.2);
  barrel.castShadow = true;
  group.add(raised, deck, barrel);
  return { group, width: w, height: h, thickness: THICK, source: 'Duo dessiné (modèle 3D absent)', clipping: false };
}
