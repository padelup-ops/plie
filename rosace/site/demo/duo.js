// L'iPhone Duo en 3D de la démo : le modèle acheté, allégé par rosace/tools/duo3d.py (duo.bin et trois images).
//
// Repère : la charnière suit Y, à x = 0 ; la hauteur de l'appareil vaut 1. À plat, les écrans intérieurs regardent +Z ;
// l'écran extérieur est au dos de la moitié gauche. fold = 1, à plat ; fold = 0, fermé, l'écran extérieur vers +Z.
import * as THREE from './three.min.mjs';

export const DUO = { L: 0.704, H: 1 };
const url = name => new URL(name, import.meta.url).href;

/** Relit duo.bin : un en-tête, puis des colonnes d'écarts (voir duo3d.py). */
async function read() {
  const answer = await fetch(url('duo.bin'));
  if (!answer.ok) throw new Error(`duo.bin : ${answer.status}`);
  const data = await new Response(answer.body.pipeThrough(new DecompressionStream('gzip'))).arrayBuffer();
  const size = new DataView(data).getUint32(0, true), head = JSON.parse(new TextDecoder().decode(new Uint8Array(data, 4, size))), from = 4 + size;
  for (const p of head.parts) {
    const column = (Type, at, c, count = p.n) => new Type(data, from + at + c * count * Type.BYTES_PER_ELEMENT, count);
    const undo = (Type, at, width, put) => { for (let c = 0; c < width; c++) { const d = column(Type, at, c); let v = 0; for (let i = 0; i < p.n; i++) { v += d[i]; put(i, c, v); } } };
    const position = new Float32Array(p.n * 3), normal = new Float32Array(p.n * 3), uv = new Float32Array(p.n * 2), index = new Uint16Array(p.i);
    undo(Int16Array, p.at[0], 3, (i, c, v) => { position[i * 3 + c] = p.lo[c] + (v & 0xffff) / 65535 * p.span[c]; });
    undo(Int8Array, p.at[1], 3, (i, c, v) => { normal[i * 3 + c] = (v << 24 >> 24) / 127; });
    undo(Int16Array, p.at[2], 2, (i, c, v) => { uv[i * 2 + c] = (v & 0xffff) / 65535; });
    const d = column(Int16Array, p.at[3], 0, p.i); let v = 0;
    for (let i = 0; i < p.i; i++) { v += d[i]; index[i] = v; }
    const g = p.geometry = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.BufferAttribute(position, 3)); g.setAttribute('normal', new THREE.BufferAttribute(normal, 3));
    g.setAttribute('uv', new THREE.BufferAttribute(uv, 2)); g.setIndex(new THREE.BufferAttribute(index, 1));
    if (p.at[4] !== undefined) p.weight = [column(Uint8Array, p.at[4], 0), column(Uint8Array, p.at[4], 1)];
  }
  return head;
}

async function picture(name, color) {
  const t = await new THREE.TextureLoader().loadAsync(url(name));
  t.flipY = false; t.anisotropy = 4; if (color) t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

export async function loadDuo(inner, outer) {
  const [head, map, metal, relief] = await Promise.all([read(), picture('duo-couleur.webp', true), picture('duo-metal.webp'), picture('duo-relief.webp')]);
  const body = new THREE.MeshStandardMaterial({ map, metalness: 1, metalnessMap: metal, roughness: 1, roughnessMap: metal, normalMap: relief,
    polygonOffset: true, polygonOffsetFactor: 1, polygonOffsetUnits: 1 });   // une paroi vue de profil passe derrière l'écran, jamais devant
  body.normalScale.set(1, -1);
  const glass = new THREE.MeshPhysicalMaterial({ color: 0x000000, transparent: true, opacity: 0.2, roughness: 0.05, clearcoat: 1, clearcoatRoughness: 0.01 });
  // Le modèle dessine le boîtier à la même profondeur que les écrans : on décolle un peu ceux-ci, sinon des lignes percent.
  const LIFT = 0.0012, light = map => new THREE.MeshBasicMaterial({ map, toneMapped: false, polygonOffset: true, polygonOffsetFactor: -1, polygonOffsetUnits: -4 });
  const materials = { corps: body, verre: glass, o: light(inner), f: light(outer) };

  const root = new THREE.Group(), device = new THREE.Group(), halves = { gauche: new THREE.Group(), droite: new THREE.Group() };
  root.add(device); device.add(halves.gauche, halves.droite);
  const part = {}, soft = [];
  for (const p of head.parts) {
    const mesh = part[p.name] = new THREE.Mesh(p.geometry, materials[p.name] || materials[p.material]);
    mesh.name = p.name; mesh.userData = p;
    if (p.material === 'ecran') { const z = p.half === 'souple' ? LIFT : -LIFT; p.geometry.translate(0, 0, z); p.lo[2] += z; }
    if (p.half !== 'souple') { halves[p.half].add(mesh); continue; }
    mesh.frustumCulled = false; device.add(mesh);
    const { position, normal } = p.geometry.attributes;
    soft.push({ position, normal, p0: position.array.slice(), n0: normal.array.slice(), weight: p.weight, geometry: p.geometry });
  }

  // Ce que le doigt rencontre : les deux écrans, et une simple boîte par moitié, bien plus rapide que le vrai boîtier.
  const { lo, span } = part.f.userData, back = lo[2], solid = [part.f, part.o];
  for (const [half, side] of [['gauche', -1], ['droite', 1]]) {
    const box = new THREE.Mesh(new THREE.BoxGeometry(DUO.L, DUO.H, -back - 0.004));
    box.position.set(side * DUO.L / 2, 0, back / 2); box.visible = false; halves[half].add(box); solid.push(box);
  }

  // Le pli : chaque moitié tourne d'un quart de tour autour de la charnière en s'en écartant un peu, comme dans le modèle.
  const slide = turn => { const x = turn / (Math.PI / 2) * (head.slide.length - 1), i = Math.min(head.slide.length - 2, Math.floor(x)); return head.slide[i] + (head.slide[i + 1] - head.slide[i]) * (x - i); };
  const pose = turn => {
    for (const [half, side] of [['gauche', -1], ['droite', 1]]) {
      const g = halves[half]; g.rotation.y = -side * turn;
      g.position.set(side * (slide(turn) + head.axis * Math.sin(turn)), 0, head.axis * (1 - Math.cos(turn))); g.updateMatrix();
    }
  };
  pose(Math.PI / 2);
  const front = new THREE.Vector3(lo[0] + span[0] / 2, 0, back).applyMatrix4(halves.gauche.matrix), thick = -front.x;
  let shown = -1;
  function setFold(k) {
    if (k === shown) return; shown = k;
    const turn = (1 - k) * Math.PI / 2; pose(turn);
    const a = halves.gauche.matrix.elements, b = halves.droite.matrix.elements;
    for (const { position, normal, p0, n0, weight: [wl, wr], geometry } of soft) {
      for (let i = 0, j = 0; i < wl.length; i++, j += 3) {
        const l = wl[i] / 255, r = wr[i] / 255, m = 1 - l - r, x = p0[j], y = p0[j + 1], z = p0[j + 2], u = n0[j], v = n0[j + 2];
        position.array[j] = l * (a[0] * x + a[8] * z + a[12]) + r * (b[0] * x + b[8] * z + b[12]) + m * x;
        position.array[j + 1] = y;
        position.array[j + 2] = l * (a[2] * x + a[10] * z + a[14]) + r * (b[2] * x + b[10] * z + b[14]) + m * z;
        normal.array[j] = l * (a[0] * u + a[8] * v) + r * (b[0] * u + b[8] * v) + m * u;
        normal.array[j + 2] = l * (a[2] * u + a[10] * v) + r * (b[2] * u + b[10] * v) + m * v;
      }
      position.needsUpdate = normal.needsUpdate = true; geometry.computeBoundingSphere();
    }
    device.rotation.y = turn;
    device.position.set(-DUO.L / 2 * (1 - k), 0, -thick * (1 - k));
    materials.o.color.setScalar(0.3 + 0.7 * k);
    materials.f.color.setScalar(Math.max(0, 1 - k * 2.2));   // l'écran extérieur s'éteint en s'ouvrant
  }
  setFold(0);

  // Un point de l'écran (en points de l'app) vers la scène, et l'inverse pour un geste qui sort de l'écran.
  const face = pose => ({ s: part[pose].userData, g: pose === 'f' ? halves.gauche : halves.droite, out: pose === 'f' ? -1 : 1 });
  function locate(pose, x, y, size) {
    const { s, g } = face(pose), u = x / size.w;
    root.updateMatrixWorld(true);
    return g.localToWorld(new THREE.Vector3(s.lo[0] + (pose === 'f' ? 1 - u : u) * s.span[0], s.lo[1] + (1 - y / size.h) * s.span[1], s.lo[2]));
  }
  function beyond(pose, ray, size) {
    const { s, g, out } = face(pose);
    root.updateMatrixWorld(true);
    const plane = new THREE.Plane().setFromNormalAndCoplanarPoint(new THREE.Vector3(0, 0, out).transformDirection(g.matrixWorld), g.localToWorld(new THREE.Vector3(0, 0, s.lo[2])));
    const q = ray.intersectPlane(plane, new THREE.Vector3());
    if (!q) return null;
    g.worldToLocal(q); const u = (q.x - s.lo[0]) / s.span[0];
    return { x: (pose === 'f' ? 1 - u : u) * size.w, y: (1 - (q.y - s.lo[1]) / s.span[1]) * size.h };
  }
  return { root, part, setFold, solid, locate, beyond };
}
