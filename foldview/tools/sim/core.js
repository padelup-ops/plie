// FOLDVIEW CLOCK : la géométrie de la fenêtre, en JavaScript.
// C'est la copie conforme du paquet Swift (foldview/Core/Sources/Projection) : mêmes repères, mêmes formules.
// Repère de la pièce : x vers la droite, y vers le haut, z vers le spectateur ; l'origine est au milieu du bord bas
// de la fenêtre (la pliure de l'iPhone Duo), sur le bureau. Tout est en mètres.
import * as THREE from 'three';

const V = (x, y, z) => new THREE.Vector3(x, y, z);

/** La vitre pour un écran incliné de `elevation` radians par rapport au bureau (ScreenPose.quad). */
export function windowQuad(width, height, elevation) {
  const up = V(0, Math.sin(elevation), -Math.cos(elevation));
  const bottomLeft = V(-width / 2, 0, 0), bottomRight = V(width / 2, 0, 0);
  const topLeft = bottomLeft.clone().addScaledVector(up, height);
  return {
    width, height, elevation, bottomLeft, bottomRight, topLeft,
    topRight: bottomRight.clone().addScaledVector(up, height),
    right: V(1, 0, 0), up, normal: V(0, Math.cos(elevation), Math.sin(elevation)),
    center: V(0, 0, 0).addScaledVector(up, height / 2),
  };
}

/** La pièce derrière la vitre (RoomBox.init(window:elevation:depth:)). */
export function roomBox(quad, depth) {
  const corners = [quad.bottomLeft, quad.bottomRight, quad.topLeft, quad.topRight];
  const e = Math.min(quad.elevation, Math.PI - quad.elevation);
  const lying = Math.max(0, Math.min(1, (Math.PI / 4 - e) / (Math.PI / 4)));
  const sink = lying * lying * (3 - 2 * lying);
  const xs = corners.map(c => c.x), ys = corners.map(c => c.y), zs = corners.map(c => c.z);
  const box = {
    minX: Math.min(...xs), maxX: Math.max(...xs),
    floorY: Math.min(...ys) - depth * sink, ceilingY: Math.max(...ys),
    frontZ: Math.max(...zs), backZ: Math.min(...zs) - depth * (1 - sink),
  };
  box.width = box.maxX - box.minX; box.height = box.ceilingY - box.floorY; box.depth = box.frontZ - box.backZ;
  return box;
}

/** La moitié couchée de l'iPhone Duo plié : l'autre pan de la vitre, à plat devant la pliure (ScreenQuad.deck). */
export function deckQuad(quad, depth) {
  const toward = V(0, 0, depth);
  return {
    width: quad.width, height: depth,
    bottomLeft: quad.bottomLeft.clone().add(toward), bottomRight: quad.bottomRight.clone().add(toward),
    topLeft: quad.bottomLeft.clone(), topRight: quad.bottomRight.clone(),
    right: V(1, 0, 0), up: V(0, 0, -1), normal: V(0, 1, 0), center: V(0, 0, depth / 2),
  };
}

/**
 * La scène de l'iPhone Duo plié (RoomBox.init(window:deck:behind:apron:rise:)) : son sol est la moitié couchée
 * (y = 0), son mur du fond est `behind` derrière la pliure, et elle déborde de l'écran de `apron` sur les côtés et
 * de `rise` au-dessus.
 */
export function foldBox(quad, deck, behind, apron, rise) {
  const corners = [quad.bottomLeft, quad.bottomRight, quad.topLeft, quad.topRight];
  const xs = corners.map(c => c.x), ys = corners.map(c => c.y), zs = corners.map(c => c.z);
  const box = {
    minX: Math.min(...xs) - apron, maxX: Math.max(...xs) + apron, floorY: Math.min(...ys), ceilingY: Math.max(...ys) + rise,
    frontZ: Math.max(...zs) + deck, backZ: Math.min(Math.min(...zs) - 0.008, -behind), folded: true,
  };
  box.width = box.maxX - box.minX; box.height = box.ceilingY - box.floorY; box.depth = box.frontZ - box.backZ;
  return box;
}

/** Où sont les yeux quand personne n'est suivi (WindowRig.restEye). */
export function restEye(quad) {
  return quad.center.clone().addScaledVector(quad.normal, 0.55).add(V(0, 0.10, 0));
}

/**
 * La projection hors axe de Kooima (OffAxis.view) : règle `camera` pour que sa pyramide de vue ait son sommet à
 * l'œil et passe par les quatre bords de la vitre.
 */
export function applyOffAxis(camera, eye, quad, near = 0.02, far = 12) {
  const va = quad.bottomLeft.clone().sub(eye), vb = quad.bottomRight.clone().sub(eye), vc = quad.topLeft.clone().sub(eye);
  const d = -va.dot(quad.normal);
  if (d < 0.02) return false;
  const k = near / d;
  const l = quad.right.dot(va) * k, r = quad.right.dot(vb) * k, b = quad.up.dot(va) * k, t = quad.up.dot(vc) * k;
  camera.matrixAutoUpdate = false;
  camera.matrixWorldAutoUpdate = false;
  camera.matrixWorld.makeBasis(quad.right, quad.up, quad.normal).setPosition(eye);
  camera.matrix.copy(camera.matrixWorld);
  camera.matrixWorldInverse.copy(camera.matrixWorld).invert();
  camera.projectionMatrix.makePerspective(l, r, t, b, near, far);
  camera.projectionMatrixInverse.copy(camera.projectionMatrix).invert();
  return true;
}

/** S = E + t (P − E), t = n·(H − E) / n·(P − E) (OffAxis.intersection). */
export function intersection(eye, point, quad) {
  const along = quad.normal.dot(point.clone().sub(eye));
  if (Math.abs(along) < 1e-7) return null;
  const t = quad.normal.dot(quad.bottomLeft.clone().add(quad.bottomRight).multiplyScalar(0.5).sub(eye)) / along;
  return t > 0 ? eye.clone().addScaledVector(point.clone().sub(eye), t) : null;
}
