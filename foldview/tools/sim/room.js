// La pièce quadrillée du prototype : la copie de GridRoom.swift.
import * as THREE from 'three';

export const BLOCK = 0.05;

/** Le bloc de 5 cm : 5 × 5 carreaux de 1 cm (GridRoom.gridImage). */
export function gridCanvas(side = 512) {
  const canvas = document.createElement('canvas');
  canvas.width = canvas.height = side;
  const c = canvas.getContext('2d');
  c.fillStyle = 'rgb(8,15,26)';
  c.fillRect(0, 0, side, side);
  c.strokeStyle = 'rgba(64,191,242,0.55)';
  c.lineWidth = 3;
  c.beginPath();
  for (let i = 1; i < 5; i++) {
    const p = i * side / 5;
    c.moveTo(p, 0); c.lineTo(p, side); c.moveTo(0, p); c.lineTo(side, p);
  }
  c.stroke();
  c.strokeStyle = 'rgb(115,242,255)';
  c.lineWidth = 10;
  c.strokeRect(0, 0, side, side);
  return canvas;
}

function gridTexture(renderer) {
  const t = new THREE.CanvasTexture(gridCanvas());
  t.colorSpace = THREE.SRGBColorSpace;
  t.wrapS = t.wrapT = THREE.RepeatWrapping;
  t.anisotropy = renderer.capabilities.getMaxAnisotropy();
  return t;
}

/** Construit la pièce dans `group` pour cette vitre et cette boîte. */
export function buildGridRoom(group, renderer, quad, box) {
  group.clear();
  const material = new THREE.MeshBasicMaterial({ map: gridTexture(renderer), vertexColors: true, side: THREE.DoubleSide });
  const near = 1, far = 0.22;
  const panel = (corners, uv, shade) => {
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(corners.flat(), 3));
    g.setAttribute('uv', new THREE.Float32BufferAttribute(uv.flatMap(([u, v]) => [u / BLOCK, v / BLOCK]), 2));
    // Les couleurs par sommet sont linéaires dans three.js : on convertit pour retrouver le dégradé de l'app.
    g.setAttribute('color', new THREE.Float32BufferAttribute(shade.flatMap(s => { const l = Math.pow(s, 2.2); return [l, l, l]; }), 3));
    g.setIndex([0, 1, 2, 0, 2, 3]);
    group.add(new THREE.Mesh(g, material));
  };
  const { minX: x0, maxX: x1, floorY: y0, ceilingY: y1, frontZ: z0, backZ: z1 } = box;
  // Les murs partent des bords de la vitre, jamais devant elle : le plafond commence au bord haut de l'écran (zt),
  // et le devant des murs de côté suit l'écran penché.
  const zt = Math.min(quad.topLeft.z, quad.topRight.z);
  const k = z => near + (far - near) * Math.min(1, (z0 - z) / (z0 - z1));
  panel([[x0, y0, z0], [x1, y0, z0], [x1, y0, z1], [x0, y0, z1]], [[x0, z0], [x1, z0], [x1, z1], [x0, z1]], [near, near, far, far]);
  panel([[x0, y1, zt], [x1, y1, zt], [x1, y1, z1], [x0, y1, z1]], [[x0, zt], [x1, zt], [x1, z1], [x0, z1]], [k(zt), k(zt), far, far]);
  panel([[x0, y0, z0], [x0, y0, z1], [x0, y1, z1], [x0, y1, zt]], [[z0, y0], [z1, y0], [z1, y1], [zt, y1]], [near, far, far, k(zt)]);
  panel([[x1, y0, z0], [x1, y0, z1], [x1, y1, z1], [x1, y1, zt]], [[z0, y0], [z1, y0], [z1, y1], [zt, y1]], [near, far, far, k(zt)]);
  panel([[x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1]], [[x0, y0], [x1, y0], [x1, y1], [x0, y1]], [far, far, far, far]);

  const s = Math.min(box.width, box.height), depth = box.depth;
  const paint = color => new THREE.MeshPhongMaterial({ color, specular: 0x808080, shininess: 40 });
  group.add(new THREE.AmbientLight(0xffffff, 1.1));
  const lamp = new THREE.PointLight(0xffffff, 0.045, depth * 3 + 0.5, 1.2);
  lamp.position.set((x0 + x1) / 2, y1 - s * 0.08, z0 - depth * 0.2);
  group.add(lamp);

  const column = (w, h, color, x, z) => {
    const m = new THREE.Mesh(new THREE.BoxGeometry(w, h, w), paint(color));
    m.position.set(x, y0 + h / 2, z);
    group.add(m);
  };
  column(s * 0.13, box.height * 0.42, 0xff8c33, x0 + box.width * 0.24, z0 - depth * 0.30);
  column(s * 0.13, box.height * 0.62, 0xf24d99, x0 + box.width * 0.78, z0 - depth * 0.68);

  const ring = new THREE.Mesh(new THREE.TorusGeometry(s * 0.16, s * 0.022, 20, 64), paint(0xffd94d));
  ring.position.set((x0 + x1) / 2, y0 + box.height * 0.55, z1 + s * 0.03);
  group.add(ring);

  const ball = new THREE.Mesh(new THREE.SphereGeometry(s * 0.085, 40, 24), paint(0x66e699));
  ball.position.set(x0 + box.width * 0.42, y0 + box.height * 0.5, z0 - depth * 0.48);
  ball.name = 'ball';
  group.add(ball);

  // La tige qui traverse la vitre : son bout sort de l'écran.
  const tipZ = quad.center.z + 0.04, tailZ = z0 - depth * 0.75;
  const rod = new THREE.Mesh(new THREE.CylinderGeometry(s * 0.012, s * 0.012, tipZ - tailZ, 20), paint(0xffffff));
  rod.rotation.x = Math.PI / 2;
  rod.position.set(x0 + box.width * 0.62, quad.center.y, (tipZ + tailZ) / 2);
  group.add(rod);
  const tip = new THREE.Mesh(new THREE.SphereGeometry(s * 0.04, 32, 20), paint(0xff4040));
  tip.position.set(x0 + box.width * 0.62, quad.center.y, tipZ);
  group.add(tip);
  return group;
}

/** La moitié posée à plat : le quadrillage du sol s'y prolonge à l'échelle 1 (DeckView). */
export function deckCanvas(width, height, pixelsPerMeter = 12000) {
  const canvas = document.createElement('canvas');
  canvas.width = Math.round(width * pixelsPerMeter);
  canvas.height = Math.round(height * pixelsPerMeter);
  const c = canvas.getContext('2d'), cm = pixelsPerMeter / 100;
  c.fillStyle = 'rgb(8,15,26)';
  c.fillRect(0, 0, canvas.width, canvas.height);
  const line = (x0, y0, x1, y1, bold) => {
    c.strokeStyle = bold ? 'rgb(115,242,255)' : 'rgba(64,191,242,0.55)';
    c.lineWidth = cm * (bold ? 0.10 : 0.03);
    c.beginPath(); c.moveTo(x0, y0); c.lineTo(x1, y1); c.stroke();
  };
  for (let i = 0; i * cm <= canvas.width / 2; i++) {
    for (const x of new Set([canvas.width / 2 + i * cm, canvas.width / 2 - i * cm])) line(x, 0, x, canvas.height, i % 5 === 0);
  }
  for (let j = 0; j * cm <= canvas.height; j++) line(0, j * cm, canvas.width, j * cm, j % 5 === 0);
  return canvas;
}
