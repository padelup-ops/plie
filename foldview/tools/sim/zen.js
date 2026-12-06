// Le bureau zen de l'app, refait pour la simulation : parquet, murs de plâtre, tatami, bonsaï, lanterne, galets,
// et une horloge à aiguilles. C'est la pièce que montrent les images du site.
import * as THREE from 'three';

const hash = (a, b) => { const s = Math.sin(a * 127.1 + b * 311.7) * 43758.5453; return s - Math.floor(s); };

/**
 * Dessine le parquet d'un rectangle du monde (x de xMin à xMin + width, z de zMin à zMin + depth) : les lames suivent
 * le monde, donc le sol de la pièce et celui de la moitié posée se raccordent.
 */
export function drawPlanks(c, xMin, zMin, width, depth, ppm) {
  const PW = 0.0125, L = 0.07;
  const i0 = Math.floor(xMin / PW) - 1, i1 = Math.ceil((xMin + width) / PW) + 1;
  for (let i = i0; i <= i1; i++) {
    const offset = hash(i, 7) * L;
    const n0 = Math.floor((zMin - offset) / L) - 1, n1 = Math.ceil((zMin + depth - offset) / L) + 1;
    for (let n = n0; n <= n1; n++) {
      const light = 0.88 + 0.2 * hash(i, n);
      c.fillStyle = `rgb(${Math.round(200 * light)},${Math.round(146 * light)},${Math.round(96 * light)})`;
      const px = (i * PW - xMin) * ppm, pz = (offset + n * L - zMin) * ppm;
      c.fillRect(px, pz, PW * ppm + 1, L * ppm + 1);
      c.strokeStyle = 'rgba(96,54,22,0.10)';
      c.lineWidth = Math.max(1, ppm * 0.00018);
      for (let g = 0; g < 3; g++) {
        const gx = px + (0.2 + 0.3 * g + 0.1 * hash(i * 3 + g, n)) * PW * ppm;
        c.beginPath(); c.moveTo(gx, pz); c.lineTo(gx, pz + L * ppm); c.stroke();
      }
      c.strokeStyle = 'rgba(74,40,16,0.5)';
      c.lineWidth = Math.max(1, ppm * 0.0003);
      c.strokeRect(px, pz, PW * ppm, L * ppm);
    }
  }
}

function clockFace(hands = true) {
  const S = 512, canvas = document.createElement('canvas');
  canvas.width = canvas.height = S;
  const c = canvas.getContext('2d');
  c.translate(S / 2, S / 2);
  c.fillStyle = '#f5f2ea';
  c.beginPath(); c.arc(0, 0, S / 2, 0, 7); c.fill();
  c.strokeStyle = '#17171a';
  c.lineCap = 'butt';
  for (let i = 0; i < 60; i++) {
    const big = i % 5 === 0, a = i * Math.PI / 30;
    c.lineWidth = big ? 9 : 3;
    c.beginPath();
    c.moveTo(Math.sin(a) * (big ? 196 : 214), -Math.cos(a) * (big ? 196 : 214));
    c.lineTo(Math.sin(a) * 232, -Math.cos(a) * 232);
    c.stroke();
  }
  const hand = (turns, length, width, color, tail = 0) => {
    const a = turns * 2 * Math.PI;
    c.strokeStyle = color; c.lineWidth = width; c.lineCap = 'round';
    c.beginPath(); c.moveTo(-Math.sin(a) * tail, Math.cos(a) * tail); c.lineTo(Math.sin(a) * length, -Math.cos(a) * length); c.stroke();
  };
  if (hands) {
    // 10 h 09 min 36 s
    hand((10 + 9.6 / 60) / 12, 128, 20, '#17171a');
    hand(9.6 / 60, 192, 13, '#17171a');
    hand(36 / 60, 204, 5, '#f05a1a', 46);
    c.fillStyle = '#f05a1a';
    c.beginPath(); c.arc(0, 0, 13, 0, 7); c.fill();
  }
  const t = new THREE.CanvasTexture(canvas);
  t.colorSpace = THREE.SRGBColorSpace;
  t.anisotropy = 8;
  return t;
}

/**
 * Construit le bureau zen dans `group` pour cette vitre et cette boîte. `live` : les aiguilles sont de vraies pièces,
 * qu'on met à l'heure avec `group.userData.setTime(heures, minutes, secondes)` (pour les films où l'horloge tourne).
 */
export function buildZenRoom(group, renderer, quad, box, live = false) {
  group.clear();
  const { minX: x0, maxX: x1, floorY: y0, ceilingY: y1, frontZ: z0, backZ: z1 } = box;
  const zt = Math.min(quad.topLeft.z, quad.topRight.z);
  const W = x1 - x0, D = z0 - z1, H = y1 - y0, cx = (x0 + x1) / 2;
  const paint = (color, extra = {}) => new THREE.MeshLambertMaterial({ color, ...extra });
  const add = (mesh, cast = true) => { mesh.castShadow = cast; mesh.receiveShadow = true; group.add(mesh); return mesh; };

  const panel = (corners, material, uv) => {
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.Float32BufferAttribute(corners.flat(), 3));
    if (uv) g.setAttribute('uv', new THREE.Float32BufferAttribute(uv.flat(), 2));
    g.setIndex([0, 1, 2, 0, 2, 3]);
    g.computeVertexNormals();
    return add(new THREE.Mesh(g, material), false);
  };

  // Le parquet
  const ppm = 9000, canvas = document.createElement('canvas');
  canvas.width = Math.round(W * ppm); canvas.height = Math.round(D * ppm);
  drawPlanks(canvas.getContext('2d'), x0, z1, W, D, ppm);
  const wood = new THREE.CanvasTexture(canvas);
  wood.colorSpace = THREE.SRGBColorSpace;
  wood.anisotropy = renderer.capabilities.getMaxAnisotropy();
  panel([[x0, y0, z0], [x1, y0, z0], [x1, y0, z1], [x0, y0, z1]], paint(0xffffff, { map: wood }), [[0, 0], [1, 0], [1, 1], [0, 1]]);

  // Les murs de plâtre, la plinthe et la cimaise
  const plaster = paint(0xdccbb0, { side: THREE.DoubleSide });
  panel([[x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1]], plaster);
  panel([[x0, y0, z0], [x0, y0, z1], [x0, y1, z1], [x0, y1, zt]], plaster);
  panel([[x1, y0, z1], [x1, y0, z0], [x1, y1, zt], [x1, y1, z1]], plaster);
  panel([[x0, y1, z1], [x1, y1, z1], [x1, y1, zt], [x0, y1, zt]], paint(0xe6d8c0, { side: THREE.DoubleSide }));
  const dark = paint(0x6b4226);
  const box3 = (w, h, d, material, x, y, z) => { const m = add(new THREE.Mesh(new THREE.BoxGeometry(w, h, d), material)); m.position.set(x, y, z); return m; };
  const t = 0.0022;
  box3(W, 0.004, t, dark, cx, y0 + 0.002, z1 + t / 2);
  box3(t, 0.004, D, dark, x0 + t / 2, y0 + 0.002, (z0 + z1) / 2);
  box3(t, 0.004, D, dark, x1 - t / 2, y0 + 0.002, (z0 + z1) / 2);
  box3(W * 0.9, 0.0028, 0.0016, dark, cx, y0 + H * 0.9, z1 + 0.0008);

  // Le tatami
  const mat = { w: W * 0.56, d: D * 0.36, z: z0 - D * 0.42 };
  box3(mat.w, 0.0016, mat.d, paint(0xa9a45c), cx, y0 + 0.0008, mat.z);
  for (const side of [-1, 1]) box3(0.0034, 0.0019, mat.d, paint(0x2f3b24), cx + side * (mat.w / 2 - 0.0017), y0 + 0.00095, mat.z);

  // Le bonsaï, au fond à gauche
  const bx = x0 + W * 0.2, bz = z1 + D * 0.24;
  box3(0.02, 0.009, 0.014, paint(0x2b3138), bx, y0 + 0.0045, bz);
  const trunk = (x, y, z, length, lean, radius) => {
    const m = add(new THREE.Mesh(new THREE.CylinderGeometry(radius * 0.7, radius, length, 10), paint(0x5c3c28)));
    m.position.set(x, y, z); m.rotation.z = lean; return m;
  };
  trunk(bx + 0.002, y0 + 0.016, bz, 0.016, -0.35, 0.0018);
  trunk(bx + 0.0075, y0 + 0.027, bz, 0.012, -0.9, 0.0013);
  trunk(bx - 0.001, y0 + 0.027, bz, 0.01, 0.7, 0.0012);
  const leaf = paint(0x466f2d);
  for (const [dx, dy, dz, r] of [[0.004, 0.034, 0, 0.0095], [0.013, 0.031, 0.002, 0.0062], [-0.008, 0.030, -0.001, 0.0066], [0.002, 0.039, -0.002, 0.006]]) {
    const m = add(new THREE.Mesh(new THREE.SphereGeometry(r, 24, 16), leaf));
    m.scale.set(1, 0.55, 0.9); m.position.set(bx + dx, y0 + dy, bz + dz);
  }

  // La lanterne de papier, au fond à droite
  const lx = x0 + W * 0.8, lz = z1 + D * 0.26;
  const shade = add(new THREE.Mesh(new THREE.SphereGeometry(0.0095, 32, 20), new THREE.MeshLambertMaterial({ color: 0xf2e3bf, emissive: 0xe9c98a, emissiveIntensity: 0.55 })), false);
  shade.scale.set(1, 1.12, 1); shade.position.set(lx, y0 + 0.0135, lz);
  for (const y of [0.0018, 0.0246]) { const m = add(new THREE.Mesh(new THREE.CylinderGeometry(0.0046, 0.0052, 0.0034, 20), dark)); m.position.set(lx, y0 + y, lz); }
  const glow = new THREE.PointLight(0xffc27a, 0.0035, 0.09, 1.6);
  glow.position.set(lx, y0 + 0.016, lz + 0.006);
  group.add(glow);

  // Les galets, devant à droite
  const sx = x0 + W * 0.82, sz = z0 - D * 0.2;
  for (const [y, r, color] of [[0.0032, 0.0085, 0x8b8880], [0.0082, 0.0062, 0x9a978f], [0.012, 0.0042, 0xa7a49c]]) {
    const m = add(new THREE.Mesh(new THREE.SphereGeometry(r, 24, 16), paint(color)));
    m.scale.set(1, 0.42, 0.9); m.position.set(sx, y0 + y, sz);
  }

  // L'horloge, posée sur le tatami
  const clock = new THREE.Group(), r = Math.min(W, H) * 0.19;
  const body = add(new THREE.Mesh(new THREE.CylinderGeometry(r, r, 0.008, 64), paint(0x24242a)));
  body.rotation.x = Math.PI / 2;
  const face = new THREE.Mesh(new THREE.CircleGeometry(r * 0.92, 64), new THREE.MeshLambertMaterial({ map: clockFace(!live) }));
  face.position.z = 0.0041; face.receiveShadow = true;
  const foot = add(new THREE.Mesh(new THREE.BoxGeometry(r * 1.1, 0.0026, 0.012), paint(0x24242a)));
  foot.position.set(0, -r - 0.0005, -0.001);
  clock.add(body, face, foot);
  if (live) {
    // Les aiguilles, à l'échelle du cadran dessiné (256 points pour son rayon).
    const px = r * 0.92 / 256;
    const needle = (length, width, color, tail, z) => {
      const g = new THREE.BoxGeometry(width * px, (length + tail) * px, 0.0002);
      g.translate(0, (length - tail) / 2 * px, 0);
      const m = new THREE.Mesh(g, new THREE.MeshLambertMaterial({ color }));
      m.position.z = z; m.castShadow = true;
      clock.add(m);
      return m;
    };
    const hour = needle(128, 20, 0x17171a, 0, 0.0045), minute = needle(192, 13, 0x17171a, 0, 0.0048), second = needle(204, 5, 0xf05a1a, 46, 0.0051);
    const hub = new THREE.Mesh(new THREE.CylinderGeometry(13 * px, 13 * px, 0.0006, 24), new THREE.MeshLambertMaterial({ color: 0xf05a1a }));
    hub.rotation.x = Math.PI / 2; hub.position.z = 0.0052;
    clock.add(hub);
    group.userData.setTime = (h, m, s) => {
      hour.rotation.z = -((h % 12) + m / 60) / 12 * 2 * Math.PI;
      minute.rotation.z = -(m + s / 60) / 60 * 2 * Math.PI;
      second.rotation.z = -s / 60 * 2 * Math.PI;
    };
    group.userData.setTime(10, 9, 36);
  }
  clock.rotation.x = -0.12;
  clock.position.set(cx, y0 + r + 0.0034, mat.z - 0.004);
  group.add(clock);

  // La lumière : le jour qui entre par la vitre, de la gauche
  group.add(new THREE.HemisphereLight(0xfff6e8, 0xb89a78, 1.5));
  const sun = new THREE.DirectionalLight(0xfff0d8, 2.4);
  sun.position.set(x0 - 0.07, y0 + H + 0.12, z0 + 0.1);
  sun.target.position.set(cx, y0, (z0 + z1) / 2);
  sun.castShadow = true;
  sun.shadow.mapSize.set(2048, 2048);
  Object.assign(sun.shadow.camera, { left: -0.12, right: 0.12, top: 0.12, bottom: -0.12, near: 0.02, far: 0.6 });
  sun.shadow.bias = -0.0006;
  sun.shadow.radius = 5;
  group.add(sun, sun.target);
  return group;
}

/** La moitié posée à plat : le parquet s'y prolonge, avec les commandes de l'app (DeckView). */
export function zenDeckCanvas(width, height, ppm = 12000) {
  const canvas = document.createElement('canvas');
  canvas.width = Math.round(width * ppm);
  canvas.height = Math.round(height * ppm);
  const c = canvas.getContext('2d'), cm = ppm / 100;
  drawPlanks(c, -width / 2, 0, width, height, ppm);
  // Le jour baisse vers le spectateur.
  const shade = c.createLinearGradient(0, 0, 0, canvas.height);
  shade.addColorStop(0, 'rgba(60,30,10,0.04)');
  shade.addColorStop(1, 'rgba(60,30,10,0.26)');
  c.fillStyle = shade;
  c.fillRect(0, 0, canvas.width, canvas.height);
  const pill = (x, y, w, h, color) => { c.fillStyle = color; c.beginPath(); c.roundRect(x, y, w, h, h / 2); c.fill(); };
  const y = canvas.height - 1.35 * cm;
  pill(0.5 * cm, y, 2.9 * cm, 0.85 * cm, 'rgba(30,22,16,0.55)');
  c.fillStyle = 'rgba(255,255,255,0.92)';
  c.font = `600 ${0.3 * cm}px -apple-system, Helvetica, Arial, sans-serif`;
  c.textBaseline = 'middle';
  c.fillText('10:09', 0.95 * cm, y + 0.44 * cm);
  c.fillStyle = 'rgba(255,255,255,0.6)';
  c.font = `500 ${0.24 * cm}px -apple-system, Helvetica, Arial, sans-serif`;
  c.fillText('70°', 2.35 * cm, y + 0.44 * cm);
  pill(canvas.width - 2.5 * cm, y, 0.85 * cm, 0.85 * cm, '#f05a1a');
  pill(canvas.width - 1.4 * cm, y, 0.85 * cm, 0.85 * cm, 'rgba(30,22,16,0.55)');
  return canvas;
}
