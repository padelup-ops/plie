// An iPhone and an iPad for Repline's promo video, drawn in the same spirit and at the same scale
// as the iPhone Duo of clapet/tools/video/render/duo.js (one unit = the Duo's width along its hinge).
import * as THREE from 'three';

function roundRect(w, h, r) {
  const s = new THREE.Shape(), x = -w / 2, y = -h / 2;
  s.moveTo(x + r, y); s.lineTo(x + w - r, y); s.quadraticCurveTo(x + w, y, x + w, y + r);
  s.lineTo(x + w, y + h - r); s.quadraticCurveTo(x + w, y + h, x + w - r, y + h);
  s.lineTo(x + r, y + h); s.quadraticCurveTo(x, y + h, x, y + h - r);
  s.lineTo(x, y + r); s.quadraticCurveTo(x, y, x + r, y);
  return s;
}

/** A slab with a screen: { root, setScreen(texture) }. `sw` x `sh` is the screen, `bezel` the black edge around it. */
export function createSlab({ sw, sh, bezel, t, r, color = 0x23252b, metalness = 0.75, roughness = 0.28, lens = 'phone' }) {
  const w = sw + bezel * 2, h = sh + bezel * 2;
  const frame = new THREE.MeshPhysicalMaterial({ color, metalness, roughness, clearcoat: 0.6, clearcoatRoughness: 0.2 });
  const glass = new THREE.MeshPhysicalMaterial({ color: 0x050608, metalness: 0.1, roughness: 0.08, clearcoat: 1 });
  const blank = new THREE.DataTexture(new Uint8Array([8, 9, 12, 255]), 1, 1); blank.needsUpdate = true;
  const screenMat = new THREE.MeshBasicMaterial({ map: blank, toneMapped: false });
  const root = new THREE.Group();
  const bevel = 0.008;
  const body = new THREE.Mesh(new THREE.ExtrudeGeometry(roundRect(w - bevel * 2, h - bevel * 2, r), {
    depth: t - bevel * 2, bevelEnabled: true, bevelThickness: bevel, bevelSize: bevel, bevelSegments: 5, curveSegments: 28 }), frame);
  body.position.z = -t + bevel;
  root.add(body);
  const face = new THREE.Mesh(new THREE.ShapeGeometry(roundRect(w - 0.006, h - 0.006, r - 0.003), 28), glass);
  face.position.z = 0.0012; root.add(face);
  const g = new THREE.ShapeGeometry(roundRect(sw, sh, Math.max(0.01, r - bevel - bezel * 0.6)), 28);
  const pos = g.attributes.position, uv = new Float32Array(pos.count * 2);
  for (let i = 0; i < pos.count; i++) { uv[i * 2] = pos.getX(i) / sw + 0.5; uv[i * 2 + 1] = pos.getY(i) / sh + 0.5; }
  g.setAttribute('uv', new THREE.BufferAttribute(uv, 2));
  const screen = new THREE.Mesh(g, screenMat); screen.position.z = 0.0024; root.add(screen);
  const sheen = new THREE.Mesh(g.clone(), new THREE.MeshPhysicalMaterial({ color: 0xffffff, transparent: true, opacity: 0.05, roughness: 0.05, depthWrite: false }));
  sheen.position.z = 0.0028; root.add(sheen);
  if (lens === 'phone') {
    const island = new THREE.Mesh(new THREE.ShapeGeometry(roundRect(sw * 0.3, sw * 0.085, sw * 0.042), 16), new THREE.MeshBasicMaterial({ color: 0x000000 }));
    island.position.set(0, sh / 2 - sw * 0.085, 0.003); root.add(island);
    const ringMat = new THREE.MeshPhysicalMaterial({ color: 0x3a3d45, metalness: 0.85, roughness: 0.25 });
    const lensMat = new THREE.MeshPhysicalMaterial({ color: 0x0b0e16, metalness: 0.2, roughness: 0.05, clearcoat: 1 });
    for (const [dx, dy] of [[0.1, -0.1], [0.24, -0.1], [0.17, -0.23]]) {
      const ring = new THREE.Mesh(new THREE.CylinderGeometry(0.055, 0.055, 0.016, 36), ringMat);
      ring.rotation.x = Math.PI / 2; ring.position.set(-w / 2 + dx, h / 2 + dy, -t - 0.006); root.add(ring);
      const l = new THREE.Mesh(new THREE.CylinderGeometry(0.04, 0.04, 0.018, 36), lensMat);
      l.rotation.x = Math.PI / 2; l.position.set(-w / 2 + dx, h / 2 + dy, -t - 0.008); root.add(l);
    }
  }
  return { root, w, h, setScreen(tex) { screenMat.map = tex; screenMat.needsUpdate = true; } };
}

// Sizes in points, at the Duo model's scale: its outer display is 466 pt across 0.655 units.
const PT = 0.655 / 466;
export const createPhone = (finish = {}) => createSlab({ sw: 393 * PT, sh: 852 * PT, bezel: 0.014, t: 0.055, r: 0.085, ...finish });
export const createPad = (finish = {}) => createSlab({ sw: 1180 * PT, sh: 820 * PT, bezel: 0.04, t: 0.045, r: 0.075, color: 0x2a2c33, lens: 'pad', ...finish });
