// Fold Holo : la démonstration du site.
//
// Un iPhone Duo plié en équerre, dessiné par le code (aucun modèle acheté n'est publié ici), et ce que l'app
// affiche sur ses deux moitiés. La page fait ce que fait l'app : à chaque image, la scène 3D (un mur noir et un sol
// gris semés de petits points blancs, un anneau de lumière, l'objet debout dessus) est dessinée pour un œil, puis
// cette image est posée sur les deux moitiés de l'écran, là où le regard de cet œil les traverse.
// Comme dans l'app, ce décor est reculé derrière la vitre, juste assez pour que le milieu de l'objet tombe au milieu
// du pli : l'objet ne glisse pas sur l'écran quand on bouge, on le voit sous un autre angle, et c'est le décor,
// plus loin, qui défile.
//   - « suivi » allumé : cet œil est le vôtre (l'appareil photo de la page) ;
//   - « suivi » coupé : cet œil reste au point de vue par défaut ; l'image reste collée à l'écran et se déforme.
// Tout est en mètres, dans le repère de l'app : la charnière suit l'axe X, la moitié à plat va de z = 0 (le pli) à
// z = DEPTH (vers le spectateur), la moitié relevée monte depuis le pli.
import * as THREE from './three.module.js';

// Comme dans l'app (Layout, ScreenGeometry.swift) : l'écran intérieur, plié en deux, et le point de vue par défaut.
const WIDTH = 0.1108, DEPTH = 0.07875;
const FOLD = 95, LIFT = (180 - FOLD) * Math.PI / 180;
const RISE = 0.87, DISTANCE = 0.42, PIVOT = 0.45, STANCE = 0.3, AFLOAT = 0.5;
// Le décor : un semis de 22 colonnes sur la largeur de l'écran, des points d'un cinquième du pas ; l'anneau sous l'objet.
const COLUMNS = 22, SPECK = '#f2f2f2', WALL = '#000000', GROUND = '#353332', RING = WIDTH * 0.2;
const SIN = Math.sin(LIFT), COS = Math.cos(LIFT);
const onWall = (u, v) => new THREE.Vector3(u, v * SIN, -v * COS);

/** La taille de l'objet et sa place dans le décor, comme `Layout.cornerShow` : `waist` est la hauteur de son milieu,
 *  `rest` sa distance au mur du décor. Le décor entier recule de (waist, rest) : le milieu de l'objet tombe sur le pli,
 *  et, vue du point de vue par défaut, l'arête où le sol du décor rejoint son mur se dessine sur le pli. */
function cornerShow(spread = 0.52, middle = PIVOT, stance = STANCE) {
  const sweep = 2 * Math.max(0.3, spread);
  const size = Math.min(Math.min(WIDTH * 0.9, DEPTH * 1.35) / sweep, DEPTH);
  const waist = size * middle, centred = waist / Math.tan(RISE), feet = size * stance;
  const nearest = Math.min(DEPTH / 2, feet), farthest = Math.max(DEPTH / 2, DEPTH - feet);
  return { size, waist, rest: Math.max(nearest, Math.min(farthest, centred)) };
}

// ------------------------------------------------------------------ petites textures dessinées sur place
function canvasTexture(w, h, draw, srgb = true) {
  const c = document.createElement('canvas'); c.width = w; c.height = h;
  draw(c.getContext('2d'), w, h);
  const t = new THREE.CanvasTexture(c);
  if (srgb) t.colorSpace = THREE.SRGBColorSpace;
  return t;
}
const hex = n => '#' + n.toString(16).padStart(6, '0');

/** Un point du semis : un petit disque blanc au milieu d'un carreau uni (noir pour le mur, gris pour le sol). */
const dotTexture = ground => {
  const t = canvasTexture(128, 128, (g, w) => {
    g.fillStyle = ground; g.fillRect(0, 0, w, w);
    g.fillStyle = SPECK; g.beginPath(); g.arc(w / 2, w / 2, w * 0.1, 0, Math.PI * 2); g.fill();
  });
  t.wrapS = t.wrapT = THREE.RepeatWrapping; t.anisotropy = 8;
  return t;
};

/** L'anneau de lumière posé sur le sol, sous l'objet : un cercle fin, un second plus pâle à 0,78 de son rayon, une
 *  couronne de 72 petits traits inégaux entre les deux, une lueur douce au centre. Dessiné sur du noir : il s'ajoute au sol.
 *  `RING_FILL` : la part du carreau que prend le grand cercle. */
const RING_FILL = 0.86;
const ringTexture = () => {
  const t = canvasTexture(1024, 1024, (g, w) => {
    const c = w / 2, outer = c * RING_FILL, inner = outer * 0.78, gap = outer - inner, full = Math.PI * 2;
    g.fillStyle = '#000'; g.fillRect(0, 0, w, w);
    const k = g.createRadialGradient(c, c, 0, c, c, inner * 0.96);
    k.addColorStop(0, 'rgba(159,208,255,.46)'); k.addColorStop(0.45, 'rgba(159,208,255,.16)'); k.addColorStop(1, 'rgba(159,208,255,0)');
    g.fillStyle = k; g.fillRect(0, 0, w, w);
    g.strokeStyle = '#9fd0ff';
    const circle = (radius, wide, alpha) => { g.globalAlpha = alpha; g.lineWidth = wide; g.beginPath(); g.arc(c, c, radius, 0, full); g.stroke(); };
    circle(outer, 30, 0.1); circle(outer, 8, 1); circle(inner, 6, 0.42);
    let s = 23; const rnd = () => (s = (s * 16807) % 2147483647) / 2147483647;
    g.lineWidth = 6; g.lineCap = 'round';
    for (let i = 0; i < 72; i++) {
      const a = i / 72 * full, long = i % 6 === 0 ? 0.74 : 0.2 + 0.42 * rnd(), from = inner + gap * 0.13, to = from + gap * long;
      g.globalAlpha = i % 6 === 0 ? 0.95 : 0.7;
      g.beginPath(); g.moveTo(c + Math.cos(a) * from, c + Math.sin(a) * from); g.lineTo(c + Math.cos(a) * to, c + Math.sin(a) * to); g.stroke();
    }
  });
  t.anisotropy = 8;
  return t;
};

/** Des bandes de nuages, pour Saturne (Tex.bands). */
const bandsTexture = (colors, seed) => canvasTexture(64, 256, (g, w, h) => {
  let s = seed; const rnd = () => (s = (s * 16807) % 2147483647) / 2147483647;
  let y = 0;
  while (y < h) { const tall = 6 + rnd() * 26; g.fillStyle = hex(colors[Math.floor(rnd() * colors.length)]); g.fillRect(0, y, w, tall + 1); y += tall; }
  g.filter = 'blur(3px)'; g.globalAlpha = 0.6; g.drawImage(g.canvas, 0, 0);
});

const shadowTexture = () => canvasTexture(128, 128, (g, w) => {
  const k = g.createRadialGradient(w / 2, w / 2, 0, w / 2, w / 2, w / 2);
  k.addColorStop(0, 'rgba(0,0,0,.5)'); k.addColorStop(0.55, 'rgba(0,0,0,.24)'); k.addColorStop(1, 'rgba(0,0,0,0)');
  g.fillStyle = k; g.fillRect(0, 0, w, w);
}, false);

const loader = new THREE.TextureLoader();
async function map(url) {
  const t = await loader.loadAsync(url);
  t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 4;
  return t;
}

// ------------------------------------------------------------------ matières
const solid = (color, rough = 0.8, metal = 0) => new THREE.MeshStandardMaterial({ color, roughness: rough, metalness: metal });
const glow = color => new THREE.MeshBasicMaterial({ color, toneMapped: false });

/** Un liseré de lumière sur le bord d'une forme, là où le regard la rase (Mat.halo). */
function halo(color, edge, power = 1) {
  return new THREE.ShaderMaterial({
    uniforms: { color: { value: new THREE.Color(color) }, edge: { value: edge }, power: { value: power } },
    vertexShader: 'varying vec3 vN; varying vec3 vV; void main(){ vec4 mv = modelViewMatrix * vec4(position, 1.0); vN = normalMatrix * normal; vV = -mv.xyz; gl_Position = projectionMatrix * mv; }',
    fragmentShader: 'uniform vec3 color; uniform float edge; uniform float power; varying vec3 vN; varying vec3 vV; void main(){ float f = pow(1.0 - abs(dot(normalize(vN), normalize(vV))), edge); gl_FragColor = vec4(color * f * power, 1.0); }',
    blending: THREE.AdditiveBlending, depthWrite: false, transparent: true,
  });
}

/** La matière de l'hologramme : des lignes claires qui défilent, un liseré sur les bords, et tout s'ajoute au fond. */
function hologram(shared) {
  return new THREE.ShaderMaterial({
    uniforms: shared,
    vertexShader: 'varying vec3 vN; varying vec3 vV; varying float vH; uniform float unit; void main(){ vec4 w = modelMatrix * vec4(position, 1.0); vH = w.y / unit; vec4 mv = viewMatrix * w; vN = normalMatrix * normal; vV = -mv.xyz; gl_Position = projectionMatrix * mv; }',
    fragmentShader: `uniform float time; uniform float alpha; varying vec3 vN; varying vec3 vV; varying float vH;
      void main(){
        float p = fract(vH * 46.0 - time * 0.9);
        float d = abs(p - 0.5);
        vec3 line = mix(vec3(0.016, 0.062, 0.095), vec3(0.070, 0.300, 0.480), smoothstep(0.27, 0.22, d));
        line = mix(line, vec3(0.170, 0.640, 1.000), smoothstep(0.18, 0.12, d));
        float f = pow(1.0 - abs(dot(normalize(vN), normalize(vV))), 2.2);
        gl_FragColor = vec4((line * 0.85 + vec3(0.10, 0.52, 1.0) * f * 1.25) * alpha, 1.0);
      }`,
    blending: THREE.AdditiveBlending, depthWrite: false, transparent: true,
  });
}

// ------------------------------------------------------------------ les objets (une unité = la hauteur de l'objet)
const part = (geometry, material, parent, x = 0, y = 0, z = 0) => { const m = new THREE.Mesh(geometry, material); m.position.set(x, y, z); parent.add(m); return m; };
const capsule = (cap, height) => new THREE.CapsuleGeometry(cap, Math.max(0.001, height - 2 * cap), 8, 20);

/** Un astre : une sphère habillée de sa carte, penchée sur son axe, qui flotte à la hauteur du pli. */
function globe(skin, radius, lean, rough) {
  const node = new THREE.Group(), float = new THREE.Group(), axis = new THREE.Group();
  float.position.y = AFLOAT; axis.rotation.z = lean; node.add(float); float.add(axis);
  const body = part(new THREE.SphereGeometry(radius, 64, 40), new THREE.MeshStandardMaterial({ map: skin, roughness: rough }), axis);
  return { node, float, axis, body };
}
const pebble = (radius, color, parent) => part(new THREE.SphereGeometry(radius, 20, 14), solid(color, 0.9), parent);

async function earth(assets) {
  const [land, dust] = await Promise.all([map(assets + 'terre.jpg'), map(assets + 'lune.jpg')]);
  const g = globe(land, 0.30, 0.409, 0.72);
  part(new THREE.SphereGeometry(0.307, 48, 32), halo(0x4fa8ff, 3, 1.1), g.axis);
  const orbit = new THREE.Group(); orbit.rotation.x = 0.09; g.float.add(orbit);
  const moon = part(new THREE.SphereGeometry(0.082, 32, 20), new THREE.MeshStandardMaterial({ map: dust, roughness: 0.95 }), orbit);
  return { node: g.node, shadow: 0.36, spin: t => t * 0.3, animate(t) {
    g.float.position.y = AFLOAT + 0.014 * Math.sin(t * 0.8); g.body.rotation.y = 1.9 + t * 0.3;
    const a = t * 0.42 + 0.9; moon.position.set(Math.sin(a) * 0.43, 0, Math.cos(a) * 0.43); moon.rotation.y = a;
  } };
}

async function jupiter(assets) {
  const g = globe(await map(assets + 'jupiter.jpg'), 0.36, 0.054, 0.7);
  g.body.scale.set(1, 0.935, 1);
  const moons = [[0.016, 0xe8d27a, 0.41, 1.3, 0.3], [0.014, 0xd9cdb8, 0.44, 0.9, 2.1], [0.022, 0x9c8f80, 0.47, 0.6, 4.0], [0.020, 0x6e6358, 0.50, 0.4, 5.2]]
    .map(([r, c, orbit, pace, start]) => ({ node: pebble(r, c, g.float), orbit, pace, start }));
  return { node: g.node, shadow: 0.4, spin: t => t * 0.5, animate(t) {
    g.float.position.y = AFLOAT + 0.014 * Math.sin(t * 0.8); g.body.rotation.y = t * 0.5;
    for (const m of moons) { const a = t * m.pace + m.start; m.node.position.set(Math.sin(a) * m.orbit, 0, Math.cos(a) * m.orbit); }
  } };
}

function saturn() {
  const node = new THREE.Group(), float = new THREE.Group(), tilt = new THREE.Group();
  tilt.rotation.set(0.32, 0, 0.22); node.add(float); float.add(tilt);
  const body = part(new THREE.SphereGeometry(0.24, 56, 36),
    new THREE.MeshStandardMaterial({ map: bandsTexture([0xe8c28a, 0xd9a066, 0xf2ddb0, 0xc98850, 0xefd0a0, 0xb9744a], 11), roughness: 0.62 }), tilt);
  for (const [inner, outer, color, alpha] of [[0.30, 0.345, 0x9a8a70, 0.9], [0.355, 0.42, 0xb8a888, 0.8], [0.43, 0.47, 0x7d6f5a, 0.6]]) {
    const ring = part(new THREE.RingGeometry(inner, outer, 96), new THREE.MeshStandardMaterial({ color, roughness: 1, transparent: true, opacity: alpha, side: THREE.DoubleSide }), tilt);
    ring.rotation.x = -Math.PI / 2;
  }
  const a = part(new THREE.SphereGeometry(0.042, 24, 16), solid(0xcfd3da, 0.9), float);
  const b = part(new THREE.SphereGeometry(0.028, 24, 16), new THREE.MeshStandardMaterial({ color: 0x9fc4e8, roughness: 0.7, emissive: 0x3a6fa8, emissiveIntensity: 0.4 }), float);
  const lamp = new THREE.PointLight(0xffb36b, 0.55, 0, 2); tilt.add(lamp);
  return { node, shadow: 0.4, spin: t => t * 0.35, animate(t) {
    float.position.y = AFLOAT + 0.018 * Math.sin(t * 0.8); body.rotation.y = t * 0.35;
    const p = t * 0.9, q = t * 0.55 + 2;
    a.position.set(Math.cos(p) * 0.40, Math.sin(p) * 0.10, Math.sin(p) * 0.40);
    b.position.set(Math.cos(q) * 0.36, 0.2 * Math.cos(q) + 0.05, -Math.sin(q) * 0.36);
  } };
}

/** Le petit robot en hologramme, personnage maison de l'app, projeté par un socle. */
function robot(unit) {
  const node = new THREE.Group();
  const shared = { time: { value: 0 }, alpha: { value: 1 }, unit: { value: unit } };
  const ghost = () => hologram(shared);
  const light = glow(0xa8ecff);
  part(new THREE.CylinderGeometry(0.2, 0.2, 0.03, 48), solid(0x14171c, 0.35, 1), node, 0, 0.015, 0);
  part(new THREE.TorusGeometry(0.155, 0.008, 10, 72), light, node, 0, 0.031, 0).rotation.x = Math.PI / 2;
  part(new THREE.CylinderGeometry(0.06, 0.06, 0.006, 32), light, node, 0, 0.032, 0);
  // Le faisceau : un entonnoir de lumière très pâle, du socle vers le haut.
  const beam = part(new THREE.CylinderGeometry(0.36, 0.06, 0.9, 48, 1, true), new THREE.ShaderMaterial({
    vertexShader: 'varying float vY; void main(){ vY = uv.y; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }',
    fragmentShader: 'varying float vY; void main(){ gl_FragColor = vec4(vec3(0.10, 0.42, 0.80) * 0.2 * pow(1.0 - vY, 1.6), 1.0); }',
    blending: THREE.AdditiveBlending, depthWrite: false, transparent: true, side: THREE.DoubleSide }), node, 0, 0.486, 0);
  beam.renderOrder = 4;

  const figure = new THREE.Group(); node.add(figure);
  const head = new THREE.Group(); head.position.y = 0.74; figure.add(head);
  part(new THREE.SphereGeometry(0.15, 40, 28), ghost(), head).scale.set(1.12, 0.92, 1);
  for (const side of [-1, 1]) part(new THREE.CylinderGeometry(0.045, 0.045, 0.03, 28), ghost(), head, side * 0.172, 0, 0).rotation.z = Math.PI / 2;
  part(new THREE.CylinderGeometry(0.008, 0.008, 0.09, 12), ghost(), head, 0, 0.175, 0);
  const tip = part(new THREE.SphereGeometry(0.022, 16, 12), new THREE.MeshBasicMaterial({ color: 0xa8ecff, toneMapped: false, transparent: true }), head, 0, 0.228, 0);
  const eyes = [-1, 1].map(side => {
    const lid = new THREE.Group(); lid.position.set(side * 0.062, 0.012, 0.14); head.add(lid);
    part(new THREE.CylinderGeometry(0.032, 0.032, 0.012, 24), light, lid).rotation.x = Math.PI / 2;
    return lid;
  });
  part(new THREE.CylinderGeometry(0.04, 0.04, 0.05, 20), ghost(), figure, 0, 0.59, 0);
  part(capsule(0.115, 0.31), ghost(), figure, 0, 0.43, 0);
  part(new THREE.BoxGeometry(0.045, 0.045, 0.008), light, figure, 0, 0.47, 0.113).rotation.z = Math.PI / 4;
  for (const side of [-1, 1]) {
    part(capsule(0.042, 0.2), ghost(), figure, side * 0.062, 0.2, 0);
    part(new THREE.SphereGeometry(0.055, 24, 16), ghost(), figure, side * 0.062, 0.115, 0.02).scale.set(1, 0.5, 1.4);
  }
  const arm = side => {
    const shoulder = new THREE.Group(); shoulder.position.set(side * 0.14, 0.535, 0); figure.add(shoulder);
    part(capsule(0.034, 0.21), ghost(), shoulder, 0, -0.095, 0);
    part(new THREE.SphereGeometry(0.042, 20, 14), ghost(), shoulder, 0, -0.215, 0);
    return shoulder;
  };
  const resting = arm(1), waving = arm(-1);
  resting.rotation.z = 0.3;
  figure.traverse(o => { o.renderOrder = 5; });

  return { node, shadow: 0, animate(t) {
    shared.time.value = t;
    const glitch = t % 5.3 < 0.09;
    figure.position.set(glitch ? 0.012 * Math.sin(t * 190) : 0, 0.012 * Math.sin(t * 1.6), 0);
    shared.alpha.value = glitch ? 0.55 : 0.93 + 0.07 * Math.sin(t * 37) * Math.sin(t * 5.3);
    head.rotation.set(0, 0.25 * Math.sin(t * 0.7), 0.08 * Math.sin(t * 1.1));
    waving.rotation.z = -(2.45 + 0.35 * Math.sin(t * 5));
    const open = t % 3.4 < 0.12 ? 0.15 : 1;
    for (const eye of eyes) eye.scale.set(1, open, 1);
    tip.material.opacity = 0.6 + 0.4 * Math.sin(t * 3);
  } };
}

/** Le T-Rex animé de l'app : son fichier « .dino » (maillage, os, animations de l'auteur) est lu tel quel. */
function readDino(buffer) {
  const view = new DataView(buffer); let at = 0;
  const u32 = () => { const v = view.getUint32(at, true); at += 4; return v; };
  const f32 = () => { const v = view.getFloat32(at, true); at += 4; return v; };
  const take = (Type, count) => { const size = Type.BYTES_PER_ELEMENT * count; const a = new Type(buffer.slice(at, at + size)); at += size; return a; };
  if (u32() !== 0x4f4e4944 || u32() !== 1) throw new Error('fichier inattendu');
  const vertices = u32(), triangles = u32(), bones = u32(), materials = u32(), clipCount = u32();
  const fps = f32(), height = f32(); f32(); f32();
  const paints = [];
  for (let i = 0; i < materials; i++) { const c = take(Uint8Array, 4); paints.push({ color: c[0] << 16 | c[1] << 8 | c[2], first: u32(), count: u32() }); }
  const positions = take(Float32Array, vertices * 3), normals = take(Float32Array, vertices * 3);
  const joints = take(Uint16Array, vertices * 4), weights = take(Float32Array, vertices * 4), indices = take(Uint16Array, triangles * 3);
  if ((triangles * 3) % 2 === 1) at += 2;
  const inverse = take(Float32Array, bones * 16);
  const clips = {};
  for (let i = 0; i < clipCount; i++) {
    const length = u32(), label = new Uint8Array(buffer, at, length); at += length;
    const name = String.fromCharCode(...label).replace(/\0+$/, ''), frames = u32(), cues = u32();
    at += cues * 8;
    clips[name] = { frames, poses: take(Float32Array, frames * bones * 10) };
  }
  return { vertices, bones, fps, height, paints, positions, normals, joints, weights, indices, inverse, clips };
}

function dinosaur(model) {
  const RADIUS = 0.58;
  const node = new THREE.Group(), body = new THREE.Group();
  body.scale.setScalar(RADIUS); node.add(body);
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.BufferAttribute(model.positions, 3));
  g.setAttribute('normal', new THREE.BufferAttribute(model.normals, 3));
  g.setAttribute('skinIndex', new THREE.BufferAttribute(model.joints, 4));
  g.setAttribute('skinWeight', new THREE.BufferAttribute(model.weights, 4));
  g.setIndex(new THREE.BufferAttribute(model.indices, 1));
  model.paints.forEach((p, i) => g.addGroup(p.first * 3, p.count * 3, i));
  const mesh = new THREE.SkinnedMesh(g, model.paints.map(p => new THREE.MeshStandardMaterial({ color: p.color, roughness: 0.7, emissive: p.color, emissiveIntensity: 0.3 })));
  mesh.frustumCulled = false; body.add(mesh);
  const bones = [], inverses = [];
  for (let b = 0; b < model.bones; b++) {
    const bone = new THREE.Bone(); body.add(bone); bones.push(bone);
    inverses.push(new THREE.Matrix4().fromArray(model.inverse, b * 16));
  }
  mesh.bind(new THREE.Skeleton(bones, inverses), new THREE.Matrix4());

  // Deux respirations au repos, puis un rugissement : les animations de l'auteur, image par image, fondues entre elles.
  const idle = model.clips.Idle, roar = model.clips.Attack || idle;
  const span = c => (c.frames - 1) / model.fps;
  const plan = [[idle, span(idle)], [idle, span(idle)], [roar, span(roar)]];
  const total = plan.reduce((s, p) => s + p[1], 0), FADE = 0.18;
  const a = new THREE.Vector3(), b = new THREE.Vector3(), qa = new THREE.Quaternion(), qb = new THREE.Quaternion();
  function pose(clip, time, bone, place, turn, scale) {
    const exact = Math.max(0, Math.min(clip.frames - 1, time * model.fps)), first = Math.floor(exact), second = Math.min(clip.frames - 1, first + 1), k = exact - first;
    const i = (first * model.bones + bone) * 10, j = (second * model.bones + bone) * 10, p = clip.poses;
    place.set(p[i], p[i + 1], p[i + 2]).lerp(a.set(p[j], p[j + 1], p[j + 2]), k);
    turn.set(p[i + 3], p[i + 4], p[i + 5], p[i + 6]).slerp(qa.set(p[j + 3], p[j + 4], p[j + 5], p[j + 6]), k);
    scale.set(p[i + 7], p[i + 8], p[i + 9]).lerp(a.set(p[j + 7], p[j + 8], p[j + 9]), k);
  }
  const place = new THREE.Vector3(), scale = new THREE.Vector3();
  return { node, shadow: 0.5, middle: model.height * RADIUS / 2, stance: 0.12, spread: RADIUS + 0.04, turn: 0.95, animate(t) {
    let at = t % total, n = 0;
    while (at >= plan[n][1]) { at -= plan[n][1]; n++; }
    const [clip] = plan[n], before = plan[(n + plan.length - 1) % plan.length];
    for (let bone = 0; bone < model.bones; bone++) {
      const o = bones[bone];
      pose(clip, at, bone, o.position, o.quaternion, o.scale);
      if (at < FADE && before[0] !== clip) {
        pose(before[0], before[1], bone, place, qb, scale);
        const k = at / FADE;
        o.position.lerpVectors(place, o.position, k); o.quaternion.copy(qb.slerp(o.quaternion, k)); o.scale.lerpVectors(scale, o.scale, k);
      }
    }
  } };
}

// ------------------------------------------------------------------ le téléphone
function roundedHalf(width, depth, radius) {
  // Du pli (y = 0) au bord opposé (y = depth) : les coins ne sont arrondis que du côté opposé au pli.
  const s = new THREE.Shape(), x = width / 2;
  s.moveTo(-x, 0); s.lineTo(x, 0); s.lineTo(x, depth - radius); s.quadraticCurveTo(x, depth, x - radius, depth);
  s.lineTo(-x + radius, depth); s.quadraticCurveTo(-x, depth, -x, depth - radius); s.lineTo(-x, 0);
  return s;
}

function buildPhone(screenMaterial) {
  const EDGE = 0.0021, THICK = 0.0052, CORNER = 0.0105;
  const phone = new THREE.Group();
  const frame = new THREE.MeshStandardMaterial({ color: 0xc9c6bf, metalness: 0.88, roughness: 0.3, envMapIntensity: 1.5 });
  const glass = new THREE.MeshStandardMaterial({ color: 0x06070a, metalness: 0.3, roughness: 0.16 });
  const sheen = new THREE.MeshStandardMaterial({ color: 0xffffff, transparent: true, opacity: 0.045, roughness: 0.04, metalness: 0, depthWrite: false });
  function half() {
    const g = new THREE.Group();   // dans ce repère : x le long du pli, y en s'éloignant du pli, z vers celui qui regarde
    const slab = new THREE.ExtrudeGeometry(roundedHalf(WIDTH + 2 * EDGE, DEPTH + EDGE, CORNER), { depth: THICK - 0.0012, bevelEnabled: true, bevelThickness: 0.0006, bevelSize: 0.0006, bevelSegments: 3, curveSegments: 16 });
    const body = new THREE.Mesh(slab, [glass, frame]); body.position.z = -THICK + 0.0006; g.add(body);
    const face = new THREE.ShapeGeometry(roundedHalf(WIDTH, DEPTH, CORNER - EDGE), 16);
    const screen = new THREE.Mesh(face, screenMaterial); screen.position.z = 0.00012; g.add(screen);
    const shine = new THREE.Mesh(face, sheen); shine.position.z = 0.0002; shine.renderOrder = 3; g.add(shine);
    return g;
  }
  // La moitié à plat : son y devient le z du monde.
  const floor = half(); floor.rotation.x = Math.PI / 2; floor.scale.z = -1; phone.add(floor);
  // La moitié relevée : elle part du pli et monte, penchée de LIFT.
  const wall = half(); wall.rotation.x = LIFT - Math.PI / 2; phone.add(wall);
  // L'objectif de la caméra avant, en haut de la moitié relevée.
  const lens = new THREE.Mesh(new THREE.CircleGeometry(0.0017, 24), new THREE.MeshBasicMaterial({ color: 0x020203 }));
  lens.position.set(0, DEPTH - 0.0048, 0.0003); lens.renderOrder = 2; wall.add(lens);
  // Le dos de la charnière : le secteur de cylindre qui ferme l'angle entre le dessous d'une moitié et le dos de l'autre.
  const spine = new THREE.CylinderGeometry(THICK, THICK, WIDTH + 2 * EDGE, 32, 1, false, -Math.PI / 2 - LIFT, LIFT);
  spine.rotateZ(Math.PI / 2);
  phone.add(new THREE.Mesh(spine, frame));
  return phone;
}

// ------------------------------------------------------------------ la démonstration
export function createDemo(canvas, options = {}) {
  const assets = options.assets || 'assets/';
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true, powerPreference: 'high-performance' });
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  renderer.toneMapping = THREE.ACESFilmicToneMapping; renderer.toneMappingExposure = 1.05;
  renderer.setClearColor(0x000000, 0);
  const still = options.still || matchMedia('(prefers-reduced-motion: reduce)').matches;

  // --- ce que l'app dessine : sa pièce (un mur noir, un sol gris, le même semis de points blancs sur les deux),
  // l'anneau de lumière, l'objet. Dans le repère de la pièce, le mur est le plan de la moitié relevée et le sol
  // celui de la moitié à plat ; c'est la pièce entière qui recule derrière la vitre (voir `show`).
  const inner = new THREE.Scene();
  inner.background = new THREE.Color(0x000000);
  const room = new THREE.Group(); inner.add(room);
  const pitch = WIDTH / COLUMNS;
  const dotSkin = ground => new THREE.MeshBasicMaterial({ map: dotTexture(ground), depthTest: false, depthWrite: false, toneMapped: false, side: THREE.DoubleSide });
  function quad(a, b, c, d, u0, u1, v, material) {
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.BufferAttribute(new Float32Array([...a.toArray(), ...b.toArray(), ...c.toArray(), ...d.toArray()]), 3));
    g.setAttribute('uv', new THREE.BufferAttribute(new Float32Array([u0, 0, u1, 0, u1, v, u0, v]), 2));
    g.setIndex([0, 1, 2, 0, 2, 3]);
    const m = new THREE.Mesh(g, material); m.renderOrder = -20; m.frustumCulled = false; room.add(m);
    return m;
  }
  const P = (x, y, z) => new THREE.Vector3(x, y, z);
  // Le mur et le sol débordent largement des deux moitiés de l'écran : en bougeant, on découvre ce que les bords
  // cachaient. Les rangées de points partent de l'arête des deux côtés : aucune ne tombe dessus, et le gris du sol
  // s'arrête net au pied du mur.
  const MORE = 18, side = WIDTH / 2 + MORE * pitch, tall = DEPTH + 0.07, far = DEPTH + 0.07;
  quad(onWall(-side, 0), onWall(side, 0), onWall(side, tall), onWall(-side, tall), -MORE, COLUMNS + MORE, tall / pitch, dotSkin(WALL));
  quad(P(side, 0, 0), P(-side, 0, 0), P(-side, 0, far), P(side, 0, far), -MORE, COLUMNS + MORE, far / pitch, dotSkin(GROUND));
  const shade = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), new THREE.MeshBasicMaterial({ map: shadowTexture(), transparent: true, depthWrite: false, toneMapped: false }));
  shade.rotation.x = -Math.PI / 2; shade.renderOrder = -18; room.add(shade);
  // L'anneau de lumière : sur le sol de la pièce, sous l'objet ; il tourne avec lui.
  const ring = new THREE.Mesh(new THREE.PlaneGeometry(2 * RING / RING_FILL, 2 * RING / RING_FILL),
    new THREE.MeshBasicMaterial({ map: ringTexture(), blending: THREE.AdditiveBlending, transparent: true, depthWrite: false, toneMapped: false }));
  ring.rotation.x = -Math.PI / 2; ring.renderOrder = -17; room.add(ring);
  const stand = new THREE.Group(), turntable = new THREE.Group(); stand.add(turntable); room.add(stand);
  inner.add(new THREE.HemisphereLight(0xf2f0ea, 0x2a2a2a, 1.0));
  const key = new THREE.DirectionalLight(0xffffff, 3.1); room.add(key); room.add(key.target);

  // --- le téléphone, et l'image posée sur son écran.
  const outer = new THREE.Scene();
  // Le reflet du métal : un studio gris, une lampe au-dessus, une autre sur le côté. Aucune couleur.
  outer.environment = new THREE.PMREMGenerator(renderer).fromEquirectangular(canvasTexture(256, 128, (g, w, h) => {
    const k = g.createLinearGradient(0, 0, 0, h); k.addColorStop(0, '#6a6a68'); k.addColorStop(0.5, '#1c1c1b'); k.addColorStop(1, '#050505');
    g.fillStyle = k; g.fillRect(0, 0, w, h);
    for (const [x, y, r, c] of [[64, 22, 36, 'rgba(255,253,246,.95)'], [196, 30, 26, 'rgba(236,232,223,.6)'], [128, 10, 22, 'rgba(255,255,255,.8)']]) {
      const s = g.createRadialGradient(x, y, 0, x, y, r); s.addColorStop(0, c); s.addColorStop(1, 'rgba(0,0,0,0)'); g.fillStyle = s; g.fillRect(0, 0, w, h);
    }
  })).texture;
  const sun = new THREE.DirectionalLight(0xffffff, 1.2); sun.position.set(-0.3, 0.9, 0.5); outer.add(sun);
  const target = new THREE.WebGLRenderTarget(4, 4, { samples: 4, depthBuffer: true, type: THREE.HalfFloatType });
  target.texture.minFilter = THREE.LinearFilter; target.texture.magFilter = THREE.LinearFilter;
  const screenMaterial = new THREE.ShaderMaterial({
    uniforms: { map: { value: target.texture }, appMatrix: { value: new THREE.Matrix4() } },
    vertexShader: 'uniform mat4 appMatrix; varying vec4 vApp; void main(){ vec4 world = modelMatrix * vec4(position, 1.0); vApp = appMatrix * world; gl_Position = projectionMatrix * viewMatrix * world; }',
    fragmentShader: `uniform sampler2D map; varying vec4 vApp;
      void main(){
        vec2 uv = vApp.xy / vApp.w * 0.5 + 0.5;
        bool seen = vApp.w > 0.0 && uv.x > 0.0 && uv.x < 1.0 && uv.y > 0.0 && uv.y < 1.0;
        gl_FragColor = vec4(seen ? texture2D(map, uv).rgb : vec3(0.0), 1.0);
        #include <colorspace_fragment>
      }`,
    toneMapped: false,
  });
  outer.add(buildPhone(screenMaterial));
  // --- les objets
  const makers = {
    earth: () => earth(assets), holo: () => robot(cornerShow().size), saturn: () => saturn(), jupiter: () => jupiter(assets),
    trex: async () => dinosaur(readDino(await (await fetch(assets + 'trex.dino')).arrayBuffer())),
  };
  const made = {};
  let current = null, wanted = null, born = 0;
  async function show(id) {
    if (!makers[id]) return false;
    wanted = id;
    try { if (!made[id]) made[id] = await makers[id](); } catch (e) { console.warn('objet indisponible', id, e); return false; }
    if (wanted !== id) return false;
    turntable.clear(); current = made[id]; turntable.add(current.node); turntable.rotation.y = current.turn || 0;
    const place = cornerShow(current.spread, current.middle, current.stance);
    // L'objet est posé sur le sol de la pièce, à `rest` de son mur ; la pièce recule d'autant que le milieu de
    // l'objet est haut et loin du mur : ce milieu tombe au milieu du pli, l'origine du monde.
    room.position.set(0, -place.waist, -place.rest);
    stand.position.set(0, 0, place.rest); stand.scale.setScalar(place.size);
    shade.visible = current.shadow > 0; shade.position.set(0, 0.00005, place.rest); shade.scale.setScalar(2 * current.shadow * place.size);
    ring.position.set(0, 0.0001, place.rest);
    key.position.set(place.size * 1.1, place.size * 3.4, place.rest + place.size * 3.0); key.target.position.set(0, place.size * 0.4, place.rest);
    born = clock;
    refresh();
    return true;
  }

  // --- le point de vue. `turn` et `rise` : où est l'œil autour du milieu du pli, comme « -view » dans l'app.
  const camera = new THREE.PerspectiveCamera(20, 1, 0.06, 3), appCamera = camera.clone();
  const aim = new THREE.Vector3(0, DEPTH * 0.44, DEPTH * 0.42);
  const view = { turn: 0, rise: RISE }, goal = { turn: 0, rise: RISE };
  const LIMIT = { turn: 0.6, low: 0.5, high: 1.15 };
  const eyeAt = (turn, rise, out) => out.set(Math.sin(turn) * Math.cos(rise), Math.sin(rise), Math.cos(turn) * Math.cos(rise)).multiplyScalar(DISTANCE);
  const appEye = new THREE.Vector3(), restEye = new THREE.Vector3();
  let tracking = true, follow = 1, held = false, lastTouch = -1e9, clock = 0, width = 0, height = 0, ratio = 1;

  // Le cadrage. La page dit dans quelle partie de l'image le téléphone doit tenir (`region` : gauche, haut, droite,
  // bas, en parts de l'image) ; l'appareil photo de la page s'ouvre juste assez pour l'y loger, d'où qu'on regarde.
  // L'œil de l'app a son propre cadre, serré sur l'écran : c'est lui qui remplit l'image posée sur les deux moitiés.
  const corners = [], spot = new THREE.Vector3(), probe = new THREE.PerspectiveCamera(), APP_ASPECT = 1.2;
  for (const x of [-WIDTH / 2 - 0.003, WIDTH / 2 + 0.003]) {
    const top = onWall(x, DEPTH + 0.003);
    corners.push(top, top.clone().add(new THREE.Vector3(0, -COS, -SIN).multiplyScalar(0.006)), new THREE.Vector3(x, -0.006, DEPTH + 0.003), new THREE.Vector3(x, 0, DEPTH + 0.003), new THREE.Vector3(x, -0.006, -0.006));
  }
  /** Ce qu'il faut d'ouverture pour voir le téléphone entier depuis `eye` : les tangentes des demi-angles, en large et en haut. */
  function extent(eye) {
    probe.position.copy(eye); probe.lookAt(aim); probe.updateMatrixWorld(true);
    let x = 0, y = 0;
    for (const c of corners) { spot.copy(c).applyMatrix4(probe.matrixWorldInverse); x = Math.max(x, Math.abs(spot.x / spot.z)); y = Math.max(y, Math.abs(spot.y / spot.z)); }
    return { x, y };
  }
  const degrees = tangent => 2 * Math.atan(tangent) * 180 / Math.PI;
  let region = [0, 0, 1, 1];
  function fit() {
    region = (typeof options.region === 'function' ? options.region() : options.region) || [0, 0, 1, 1];
    camera.aspect = width / height; appCamera.aspect = APP_ASPECT;
    // Le centre de la région devient le centre de l'image : la vue est décalée d'autant.
    const dx = ((region[0] + region[2]) / 2 - 0.5) * width, dy = ((region[1] + region[3]) / 2 - 0.5) * height;
    camera.setViewOffset(width, height, -dx, -dy, width, height);
  }

  function resize() {
    const w = canvas.clientWidth, h = canvas.clientHeight;
    if (!w || !h) return;
    ratio = Math.min(options.ratio || window.devicePixelRatio || 1, 2);
    if (w === width && h === height) return;
    width = w; height = h;
    renderer.setPixelRatio(ratio); renderer.setSize(w, h, false);
    fit();
    // L'image de l'app : à peu près la taille du téléphone à l'écran, sans dépasser ce qu'un téléphone dessine sans peine.
    const tall = Math.max(256, Math.min(1400, Math.round((region[3] - region[1]) * h * ratio * 1.15)));
    target.setSize(Math.round(tall * APP_ASPECT), tall);
    refresh();
  }

  function frame(dt) {
    clock += dt;
    const t = still ? 2 : clock;
    // Sans geste depuis un moment, le point de vue se balance tout seul, doucement.
    const idle = !held && performance.now() - lastTouch > 2600;
    if (idle && !still) { goal.turn = 0.36 * Math.sin(clock * 0.5); goal.rise = RISE - 0.09 + 0.12 * Math.sin(clock * 0.37 + 0.85); }
    const ease = still ? 1 : 1 - Math.exp(-dt * (idle ? 2.2 : 5.5));
    view.turn += (goal.turn - view.turn) * ease; view.rise += (goal.rise - view.rise) * ease;
    eyeAt(view.turn, view.rise, camera.position); camera.lookAt(aim); camera.updateMatrixWorld(true);
    const seen = extent(camera.position), margin = options.margin || 1.1;
    camera.fov = degrees(Math.max(seen.y / (region[3] - region[1]), seen.x / ((region[2] - region[0]) * camera.aspect)) * margin); camera.updateProjectionMatrix();
    // L'œil pour lequel l'app dessine : le vôtre quand le suivi est allumé (exactement, sans retard : l'objet ne
    // glisse pas sur l'écran), le point de vue par défaut quand il est coupé.
    follow += ((tracking ? 1 : 0) - follow) * (still ? 1 : 1 - Math.exp(-dt * 6));
    if (Math.abs((tracking ? 1 : 0) - follow) < 0.002) follow = tracking ? 1 : 0;
    appEye.lerpVectors(eyeAt(0, RISE, restEye), camera.position, follow);
    appCamera.position.copy(appEye); appCamera.lookAt(aim); appCamera.updateMatrixWorld(true);
    const drawn = extent(appEye);
    appCamera.fov = degrees(Math.max(drawn.y, drawn.x / APP_ASPECT) * 1.04); appCamera.updateProjectionMatrix();
    screenMaterial.uniforms.appMatrix.value.multiplyMatrices(appCamera.projectionMatrix, appCamera.matrixWorldInverse);

    if (current) {
      current.animate(t);
      ring.rotation.z = current.spin ? current.spin(t) : 0;
      // L'objet se matérialise en 0,6 s, sur place.
      const k = still ? 1 : Math.min(1, (clock - born) / 0.6);
      turntable.scale.setScalar(0.9 + 0.1 * k * (2 - k));
    }
    renderer.setRenderTarget(target); renderer.render(inner, appCamera);
    renderer.setRenderTarget(null); renderer.render(outer, camera);
    frames++;
    if (options.onView) options.onView(view.turn, view.rise);
  }

  // --- la boucle : elle ne tourne que si la démonstration est à l'écran.
  let running = false, visible = true, last = 0, raf = 0, frames = 0;
  function tick(now) {
    raf = 0;
    if (!running || !visible) return;
    const dt = Math.min(0.05, Math.max(0, (now - last) / 1000)); last = now;
    resize();
    if (!width) return;
    frame(dt);
    const settled = Math.abs(goal.turn - view.turn) + Math.abs(goal.rise - view.rise) < 1e-4 && (follow === 0 || follow === 1);
    if (!still || held || !settled) raf = requestAnimationFrame(tick);
  }
  function refresh() { if (running && visible && !raf) { last = performance.now(); raf = requestAnimationFrame(tick); } }
  function start() { running = true; refresh(); }
  let inView = true;
  const wake = () => { visible = inView && !document.hidden; refresh(); };
  if ('IntersectionObserver' in window) new IntersectionObserver(e => { inView = e[e.length - 1].isIntersecting; wake(); }).observe(canvas);
  document.addEventListener('visibilitychange', wake);
  window.addEventListener('resize', refresh);

  // --- les gestes. À la souris : le pointeur est votre tête, la survoler suffit. Au doigt : on fait glisser pour
  // tourner le téléphone (le défilement vertical de la page reste libre).
  let from = null;
  const clamp = () => { goal.turn = Math.max(-LIMIT.turn, Math.min(LIMIT.turn, goal.turn)); goal.rise = Math.max(LIMIT.low, Math.min(LIMIT.high, goal.rise)); };
  const head = e => {
    const box = canvas.getBoundingClientRect(), x = (e.clientX - box.left) / box.width - 0.5, y = (e.clientY - box.top) / box.height - 0.5;
    goal.turn = x * 2.2 * LIMIT.turn; goal.rise = RISE - y * 0.9;
  };
  canvas.addEventListener('pointerdown', e => {
    held = true; lastTouch = performance.now();
    if (e.pointerType === 'mouse') { from = null; head(e); } else { goal.turn = view.turn; goal.rise = view.rise; from = { x: e.clientX, turn: view.turn }; }
    try { canvas.setPointerCapture(e.pointerId); } catch (_) {}
    clamp(); refresh();
  });
  canvas.addEventListener('pointermove', e => {
    if (e.pointerType === 'mouse') head(e);
    else if (held && from) goal.turn = from.turn - (e.clientX - from.x) / Math.max(240, Math.min(width, 700)) * 1.7;
    else return;
    lastTouch = performance.now(); clamp(); refresh();
  });
  const release = () => { held = false; from = null; lastTouch = performance.now(); refresh(); };
  canvas.addEventListener('pointerup', release); canvas.addEventListener('pointercancel', release);
  canvas.addEventListener('pointerleave', e => { if (e.pointerType === 'mouse' && !held) lastTouch = performance.now() - 1600; });
  // Au clavier : les flèches.
  canvas.addEventListener('keydown', e => {
    const step = { ArrowLeft: [-0.14, 0], ArrowRight: [0.14, 0], ArrowUp: [0, 0.09], ArrowDown: [0, -0.09] }[e.key];
    if (!step) return;
    e.preventDefault(); lastTouch = performance.now(); goal.turn += step[0]; goal.rise += step[1]; clamp(); refresh();
  });

  return {
    start, show,
    setTracking(on) { tracking = !!on; refresh(); },
    /** Pour les vérifications : pose le point de vue sans attendre, et arrête le balancement. */
    look(turn, rise) { goal.turn = view.turn = turn; goal.rise = view.rise = rise; lastTouch = performance.now() + 1e9; held = false; refresh(); },
    get state() { return { turn: view.turn, rise: view.rise, tracking, follow, object: wanted, shown: current ? Object.keys(made).find(k => made[k] === current) : null, frames }; },
  };
}
