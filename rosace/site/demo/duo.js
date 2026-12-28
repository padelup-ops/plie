// L'iPhone Duo en 3D de la démo. Repris du modèle du dépôt (clapet/tools/video/render/duo.js, fait pour Foldly),
// redressé (charnière verticale) et ajusté aux deux écrans de Rosace, avec un dos de charnière.
//
// Repère : la charnière suit Y, à x = 0. La moitié arrière va de x = 0 à L. La moitié avant tourne autour de la
// charnière : fold = 0, fermée sur l'autre, l'écran extérieur vers +Z ; fold = 1, à plat à gauche.
import * as THREE from './three.min.mjs';

const PT = 0.968 / 669;                                // une unité = la hauteur de l'appareil ; un point d'écran
export const DUO = { L: 0.704, H: 1, T: 0.021, R: 0.094 };
const { L, H, T, R } = DUO;

/** Un rectangle posé contre la charnière (x de a à b), arrondi du côté extérieur. */
function plate(a, b, h, r, r0 = 0.004) {
  const s = new THREE.Shape(), y = h / 2;
  s.moveTo(a + r0, -y); s.lineTo(b - r, -y); s.absarc(b - r, -y + r, r, -Math.PI / 2, 0, false);
  s.lineTo(b, y - r); s.absarc(b - r, y - r, r, 0, Math.PI / 2, false);
  s.lineTo(a + r0, y); s.absarc(a + r0, y - r0, r0, Math.PI / 2, Math.PI, false);
  s.lineTo(a, -y + r0); s.absarc(a + r0, -y + r0, r0, Math.PI, Math.PI * 1.5, false);
  return s;
}
function flat(shape, u) {
  const g = new THREE.ShapeGeometry(shape, 20), p = g.attributes.position, uv = [];
  for (let i = 0; i < p.count; i++) uv.push(...u(p.getX(i), p.getY(i)));
  g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
  return g;
}

export function createDuo(inner, outer) {
  const frame = new THREE.MeshPhysicalMaterial({ color: 0xd3d8e3, metalness: 0.86, roughness: 0.3, clearcoat: 0.4, clearcoatRoughness: 0.3 });
  const back = new THREE.MeshPhysicalMaterial({ color: 0xe9ecf4, metalness: 0.1, roughness: 0.42, clearcoat: 0.6, clearcoatRoughness: 0.25 });
  const glass = new THREE.MeshPhysicalMaterial({ color: 0x030405, metalness: 0, roughness: 0.12 });
  const light = map => new THREE.MeshBasicMaterial({ map, toneMapped: false });
  const slab = (shape, depth, bevel, material) => new THREE.Mesh(new THREE.ExtrudeGeometry(shape, {
    depth, bevelEnabled: true, bevelThickness: bevel, bevelSize: bevel, bevelSegments: 4, curveSegments: 20 }), material);

  const root = new THREE.Group(), device = new THREE.Group(), hinge = new THREE.Group();
  root.add(device); device.add(hinge);
  const b = 0.005, innerW = 951 / 2 * PT, innerH = 669 * PT;
  const mats = { left: light(inner), right: light(inner), cover: light(outer) };

  // Une moitié, dessinée à droite de la charnière ; `side` = −1 la retourne à gauche.
  function half(side) {
    const g = new THREE.Group(), body = slab(plate(b, L - b, H - 2 * b, R - b), T - 2 * b, b, frame);
    body.position.z = -T + b;
    const face = new THREE.Mesh(new THREE.ShapeGeometry(plate(0, L - 0.004, H - 0.008, R - 0.004, 0.0002), 20), glass);
    face.position.z = 0.0008;
    const picture = new THREE.Mesh(flat(plate(0, innerW, innerH, 53 * PT, 0.0001),
      (x, y) => [0.5 + side * x / innerW / 2, y / innerH + 0.5]), side < 0 ? mats.left : mats.right);
    picture.position.z = 0.0018; picture.name = 'o';
    g.add(body, face, picture);
    if (side < 0) g.scale.x = -1;
    return { g, picture };
  }
  const right = half(1), left = half(-1);
  const GAP = 0.003;
  device.add(right.g); hinge.position.z = GAP; left.g.position.z = -GAP; hinge.add(left.g);

  // L'écran extérieur, au dos de la moitié avant : construit comme on le voit fermé, puis retourné.
  const cover = new THREE.Group();
  cover.rotation.y = Math.PI; cover.position.z = -GAP - T;
  const w = 466 * PT, h = 678 * PT * 0.988, x0 = (L - w) / 2 + 0.004;
  const pane = new THREE.Mesh(new THREE.ShapeGeometry(plate(0.004, L - 0.004, H - 0.008, R - 0.004, 0.012), 20), glass);
  pane.position.z = 0.0008;
  const picture = new THREE.Mesh(flat(plate(x0, x0 + w, h, 59 * PT, 6 * PT), (x, y) => [(x - x0) / w, y / h + 0.5]), mats.cover);
  picture.position.z = 0.0018; picture.name = 'f';
  const lens = new THREE.Mesh(new THREE.CircleGeometry(7 * PT, 32), new THREE.MeshPhysicalMaterial({ color: 0x101a38, roughness: 0.05, clearcoat: 1 }));
  lens.position.set(x0 + 418 * PT, (339 - 47.6) * PT * 0.988, 0.0024);
  cover.add(pane, picture, lens); hinge.add(cover);

  // Le dos : le verre clair et le bloc photo.
  const rear = new THREE.Group();
  rear.rotation.y = Math.PI; rear.position.z = -T;
  const shell = new THREE.Mesh(new THREE.ShapeGeometry(plate(-L + 0.006, -0.004, H - 0.012, 0.012, R - 0.006), 20), back);
  shell.position.z = 0.0008; rear.add(shell);
  const bump = new THREE.Shape(), bw = 0.17, bh = 0.33, br = 0.075;
  bump.moveTo(br - bw / 2, -bh / 2); bump.absarc(bw / 2 - br, br - bh / 2, br, -Math.PI / 2, 0); bump.absarc(bw / 2 - br, bh / 2 - br, br, 0, Math.PI / 2);
  bump.absarc(br - bw / 2, bh / 2 - br, br, Math.PI / 2, Math.PI); bump.absarc(br - bw / 2, br - bh / 2, br, Math.PI, Math.PI * 1.5);
  const island = slab(bump, 0.006, 0.003, back);
  const at = new THREE.Group(); at.position.set(-L + 0.14, 0.27, 0.002); at.add(island); rear.add(at);
  const ringed = new THREE.MeshPhysicalMaterial({ color: 0xaeb6c6, metalness: 0.9, roughness: 0.25 });
  const dark = new THREE.MeshPhysicalMaterial({ color: 0x0b0e16, roughness: 0.05, clearcoat: 1 });
  for (const y of [-0.075, 0.075]) for (const [r, z, m] of [[0.06, 0.012, ringed], [0.046, 0.014, dark]]) {
    const c = new THREE.Mesh(new THREE.CylinderGeometry(r, r, 0.012, 40), m);
    c.rotation.x = Math.PI / 2; c.position.set(0, y, z); at.add(c);
  }
  device.add(rear);

  // Le dos de la charnière, qui s'arrondit quand on referme.
  const spine = new THREE.Mesh(new THREE.CylinderGeometry(1, 1, H - 0.012, 40), frame);
  device.add(spine);

  function setFold(k) {                                // 0 fermé, 1 à plat
    const closed = 1 - k, a = closed * Math.PI;
    hinge.rotation.y = a;
    const d = 0.0135 * k, r = 0.0104 * k + (T + GAP / 2 + 0.0004) * closed;
    spine.position.set(-Math.sin(a / 2) * d, 0, GAP * closed / 2 - Math.cos(a / 2) * d);
    spine.scale.set(r * (1 - 0.35 * closed), 1, r);
    device.position.x = -L / 2 * closed;
    device.position.z = -T * closed;
    mats.left.color.setScalar(0.35 + 0.65 * Math.max(0, Math.cos(a)));
    mats.right.color.setScalar(0.5 + 0.5 * k);
    mats.cover.color.setScalar(Math.max(0, 1 - k * 2.2));   // l'écran extérieur s'éteint en s'ouvrant
  }
  setFold(0);
  return { root, setFold, screens: { f: [picture], o: [left.picture, right.picture] } };
}
