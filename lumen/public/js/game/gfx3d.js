// Rendu 3D (three.js) : blaster en vue subjective + ennemis en volume, ancrés
// dans l'espace autour du joueur. Tous les modèles sont construits par le code
// (aucun fichier 3D à télécharger). Si WebGL manque, le jeu retombe sur le
// dessin 2D (voir sprites.js).
import * as THREE from '/vendor/three/three.min.mjs';

export const ACCENT = { pulse: 0xffd23f, lance: 0x4cc9ff, scatter: 0xff7a3f, arc: 0xc58bff, needle: 0x6dff9a, echo: 0x9fb4ff, vortex: 0xff4fd8, nova: 0xff5a4a };
const ENEMY_ACCENT = { drone: 0x4cc9ff, crawler: 0xb6ff5a, swarm: 0xff9d3f, boss: 0xff5a4a, bolt: 0xff7a3f, orb: 0x6dff9a };
const V = (x, y, z) => new THREE.Vector3(x, y, z);

// ---------------------------------------------------------------- briques
const hull = (color = 0x1b202c) => new THREE.MeshStandardMaterial({ color, metalness: 0.6, roughness: 0.4, flatShading: true });
const trim = (color = 0x586178) => new THREE.MeshStandardMaterial({ color, metalness: 0.9, roughness: 0.25, flatShading: true });
const glow = (color) => new THREE.MeshBasicMaterial({ color, toneMapped: false });
// Jeu de matières d'un blaster : coque claire, mécanique sombre, métal, peinture d'accent, lumière.
const mats = (A, shell = 0xe4e9f2) => ({
  S: new THREE.MeshStandardMaterial({ color: shell, metalness: 0.25, roughness: 0.34 }),
  C: new THREE.MeshStandardMaterial({ color: 0x343d52, metalness: 0.8, roughness: 0.38 }),
  T: new THREE.MeshStandardMaterial({ color: 0x8892a6, metalness: 1, roughness: 0.2 }),
  P: new THREE.MeshStandardMaterial({ color: A, metalness: 0.45, roughness: 0.4, emissive: A, emissiveIntensity: 0.06 }),
  G: glow(A),
});

function edges(mesh, color, opacity = 0.5) {
  const l = new THREE.LineSegments(new THREE.EdgesGeometry(mesh.geometry, 28), new THREE.LineBasicMaterial({ color, transparent: true, opacity }));
  mesh.add(l); return mesh;
}
function place(m, x = 0, y = 0, z = 0, rx = 0, ry = 0, rz = 0) { m.position.set(x, y, z); m.rotation.set(rx, ry, rz); return m; }
function box(g, w, h, d, mat, x, y, z, rx, ry, rz) { const m = place(new THREE.Mesh(new THREE.BoxGeometry(w, h, d), mat), x, y, z, rx, ry, rz); g.add(m); return m; }
// cylindre d'axe Z (canon, lunette…)
function cylZ(g, r1, r2, len, mat, x, y, z, seg = 20) {
  const geo = new THREE.CylinderGeometry(r1, r2, len, seg); geo.rotateX(Math.PI / 2);
  const m = place(new THREE.Mesh(geo, mat), x, y, z); g.add(m); return m;
}
function cylY(g, r1, r2, len, mat, x, y, z, seg = 10) { const m = place(new THREE.Mesh(new THREE.CylinderGeometry(r1, r2, len, seg), mat), x, y, z); g.add(m); return m; }
function torusZ(g, r, tube, mat, x, y, z, arc = Math.PI * 2, seg = 24) { const m = place(new THREE.Mesh(new THREE.TorusGeometry(r, tube, 8, seg, arc), mat), x, y, z); g.add(m); return m; }
function ball(g, r, mat, x, y, z, detail = 1) { const m = place(new THREE.Mesh(new THREE.IcosahedronGeometry(r, detail), mat), x, y, z); g.add(m); return m; }
function sphere(g, r, mat, x = 0, y = 0, z = 0) { const m = place(new THREE.Mesh(new THREE.SphereGeometry(r, 28, 18), mat), x, y, z); g.add(m); return m; }
// Pièce découpée dans un profil vu de côté puis épaissie, arêtes chanfreinées.
// pts : [avant, haut] en mètres (avant = vers la bouche du canon).
function profile(g, pts, width, mat, { bevel = 0.006, x = 0 } = {}) {
  const sh = new THREE.Shape();
  pts.forEach(([u, v], i) => (i ? sh.lineTo(u, v) : sh.moveTo(u, v)));
  sh.closePath();
  const depth = Math.max(0.001, width - 2 * bevel);
  const geo = new THREE.ExtrudeGeometry(sh, { depth, bevelEnabled: bevel > 0, bevelThickness: bevel, bevelSize: bevel, bevelOffset: -bevel, bevelSegments: 2, steps: 1 });
  geo.translate(0, 0, -depth / 2); geo.rotateY(Math.PI / 2);
  const m = new THREE.Mesh(geo, mat); m.position.x = x; g.add(m); return m;
}

let glowTex = null;
function glowTexture() {
  if (glowTex) return glowTex;
  const c = document.createElement('canvas'); c.width = c.height = 64;
  const x = c.getContext('2d'), gr = x.createRadialGradient(32, 32, 0, 32, 32, 32);
  gr.addColorStop(0, 'rgba(255,255,255,1)'); gr.addColorStop(0.25, 'rgba(255,255,255,.55)'); gr.addColorStop(1, 'rgba(255,255,255,0)');
  x.fillStyle = gr; x.fillRect(0, 0, 64, 64);
  glowTex = new THREE.CanvasTexture(c);
  return glowTex;
}
function halo(g, color, size, x = 0, y = 0, z = 0, opacity = 1) {
  const s = new THREE.Sprite(new THREE.SpriteMaterial({ map: glowTexture(), color, blending: THREE.AdditiveBlending, depthWrite: false, transparent: true, opacity, toneMapped: false }));
  s.scale.setScalar(size); s.position.set(x, y, z); g.add(s); return s;
}
// Ombre de contact : ancre visuellement les créatures au sol.
function groundShadow(g, r, y) {
  const m = new THREE.Mesh(new THREE.CircleGeometry(r, 24), new THREE.MeshBasicMaterial({ map: glowTexture(), color: 0x000000, transparent: true, opacity: 0.55, depthWrite: false }));
  m.rotation.x = -Math.PI / 2; m.position.y = y; g.add(m); return m;
}
// Reflets : petite « pièce » lumineuse générée par le code, floutée une fois.
function envFor(renderer) {
  const pm = new THREE.PMREMGenerator(renderer), room = new THREE.RoomEnvironment();
  const tex = pm.fromScene(room, 0.04).texture;
  pm.dispose(); room.dispose?.();
  return tex;
}

// ---------------------------------------------------------------- blasters
// Repère du modèle : +X droite, +Y haut, canon vers -Z. Unité : mètre.
function grip(g, C, T, u = 0) {
  profile(g, [[u - 0.075, -0.026], [u - 0.02, -0.026], [u - 0.044, -0.14], [u - 0.1, -0.134]], 0.036, C);
  box(g, 0.008, 0.006, 0.062, T, 0, -0.078, -u - 0.012); // pontet
  box(g, 0.008, 0.05, 0.006, T, 0, -0.054, -u - 0.044);
  box(g, 0.006, 0.026, 0.008, T, 0, -0.046, -u - 0.004, 0.25); // détente
}
const WEAPON_BUILDERS = {
  pulse(g, A) {
    const { S, C, T, P, G } = mats(A);
    profile(g, [[-0.15, 0.004], [-0.13, 0.05], [0.08, 0.058], [0.2, 0.05], [0.29, 0.026], [0.29, 0.004]], 0.062, S);
    profile(g, [[-0.11, 0], [0.27, 0], [0.25, -0.03], [0.1, -0.044], [-0.09, -0.034]], 0.05, C);
    profile(g, [[0.12, -0.012], [0.275, -0.012], [0.26, -0.042], [0.13, -0.054]], 0.057, P, { bevel: 0.004 });
    cylZ(g, 0.013, 0.013, 0.16, T, 0, 0.018, -0.35);
    cylZ(g, 0.023, 0.021, 0.06, C, 0, 0.018, -0.44);
    cylZ(g, 0.0238, 0.0238, 0.007, G, 0, 0.018, -0.425);
    cylZ(g, 0.014, 0.014, 0.004, G, 0, 0.018, -0.471);
    box(g, 0.022, 0.01, 0.22, C, 0, 0.064, -0.04); // rail
    box(g, 0.034, 0.008, 0.05, C, 0, 0.073, 0.03); // viseur holographique
    for (const sx of [-1, 1]) box(g, 0.004, 0.036, 0.03, C, sx * 0.017, 0.093, 0.03);
    box(g, 0.038, 0.004, 0.03, C, 0, 0.113, 0.03);
    torusZ(g, 0.008, 0.0014, G, 0, 0.093, 0.03);
    box(g, 0.007, 0.022, 0.01, C, 0, 0.068, -0.25);
    for (const sx of [-1, 1]) box(g, 0.003, 0.008, 0.16, G, sx * 0.0318, 0.03, -0.12);
    for (let i = 0; i < 4; i++) box(g, 0.0645, 0.02, 0.006, C, 0, 0.03, 0.05 + i * 0.02, 0.5); // ouïes
    profile(g, [[0.03, -0.03], [0.086, -0.03], [0.102, -0.13], [0.046, -0.13]], 0.036, C); // cellule d'énergie
    for (const sx of [-1, 1]) box(g, 0.003, 0.06, 0.012, G, sx * 0.0185, -0.082, -0.068, -0.16);
    grip(g, C, T);
    profile(g, [[-0.14, 0.04], [-0.3, 0.03], [-0.31, -0.055], [-0.285, -0.06], [-0.24, -0.012], [-0.14, -0.008]], 0.042, C);
    profile(g, [[-0.17, 0.047], [-0.29, 0.039], [-0.29, 0.02], [-0.17, 0.026]], 0.048, S, { bevel: 0.003 });
    return -0.475;
  },
  lance(g, A) {
    const { S, C, T, P, G } = mats(A);
    profile(g, [[-0.14, 0.004], [-0.12, 0.046], [0.18, 0.05], [0.36, 0.03], [0.36, 0.004]], 0.052, S);
    profile(g, [[-0.1, 0], [0.34, 0], [0.32, -0.028], [-0.08, -0.034]], 0.044, C);
    for (const sx of [-1, 1]) box(g, 0.012, 0.026, 0.48, C, sx * 0.017, 0.016, -0.58);
    box(g, 0.006, 0.006, 0.47, G, 0, 0.016, -0.58); // rail d'énergie
    [-0.4, -0.53, -0.66, -0.79].forEach((z, i) => box(g, 0.054, 0.04, 0.018, i % 2 ? P : T, 0, 0.016, z));
    cylZ(g, 0.024, 0.024, 0.2, C, 0, 0.094, -0.04); // lunette
    cylZ(g, 0.032, 0.025, 0.05, C, 0, 0.094, -0.16);
    cylZ(g, 0.029, 0.025, 0.03, C, 0, 0.094, 0.07);
    cylZ(g, 0.0275, 0.0275, 0.003, G, 0, 0.094, -0.186);
    cylZ(g, 0.022, 0.022, 0.003, new THREE.MeshBasicMaterial({ color: A, transparent: true, opacity: 0.55, toneMapped: false }), 0, 0.094, 0.0855);
    for (const z of [-0.1, 0.02]) box(g, 0.014, 0.03, 0.02, T, 0, 0.062, z);
    for (const sx of [-1, 1]) box(g, 0.003, 0.014, 0.22, P, sx * 0.0268, 0.026, -0.12);
    box(g, 0.03, 0.012, 0.1, G, 0, -0.034, -0.16);
    grip(g, C, T);
    profile(g, [[-0.14, 0.04], [-0.37, 0.03], [-0.38, -0.062], [-0.35, -0.066], [-0.34, 0.0], [-0.14, -0.006]], 0.036, C);
    profile(g, [[-0.2, 0.05], [-0.36, 0.042], [-0.36, 0.022], [-0.2, 0.028]], 0.044, S, { bevel: 0.003 });
    box(g, 0.01, 0.01, 0.24, T, 0, -0.03, 0.24, 0.16);
    return -0.83;
  },
  scatter(g, A) {
    const { S, C, T, P, G } = mats(A, 0xdcd6cd);
    profile(g, [[-0.13, 0.004], [-0.11, 0.06], [0.14, 0.066], [0.21, 0.05], [0.21, 0.004]], 0.09, S);
    profile(g, [[-0.1, 0], [0.21, 0], [0.2, -0.044], [-0.08, -0.04]], 0.078, C);
    for (const [x, y] of [[0, 0.042], [-0.026, -0.002], [0.026, -0.002]]) {
      cylZ(g, 0.022, 0.022, 0.25, T, x, y, -0.31);
      cylZ(g, 0.016, 0.016, 0.004, G, x, y, -0.436);
    }
    for (const z of [-0.26, -0.41]) { const r = torusZ(g, 0.05, 0.011, C, 0, 0.014, z); r.scale.set(1, 1.05, 1.6); }
    profile(g, [[0.23, -0.034], [0.37, -0.034], [0.36, -0.076], [0.24, -0.082]], 0.074, P, { bevel: 0.006 }); // pompe
    for (const sx of [-1, 1]) for (let i = 0; i < 4; i++) box(g, 0.003, 0.026, 0.014, G, sx * 0.046, 0.03, -0.1 + i * 0.036);
    box(g, 0.02, 0.008, 0.3, C, 0, 0.07, -0.05);
    box(g, 0.008, 0.012, 0.008, G, 0, 0.078, -0.19);
    grip(g, C, T);
    profile(g, [[-0.13, 0.045], [-0.26, 0.034], [-0.27, -0.06], [-0.24, -0.064], [-0.2, -0.014], [-0.13, -0.01]], 0.05, C);
    profile(g, [[-0.15, 0.052], [-0.25, 0.044], [-0.25, 0.024], [-0.15, 0.03]], 0.056, S, { bevel: 0.003 });
    return -0.44;
  },
  arc(g, A) {
    const { S, C, T, P, G } = mats(A);
    profile(g, [[-0.14, 0.004], [-0.12, 0.05], [0.1, 0.056], [0.19, 0.04], [0.19, 0.004]], 0.058, S);
    profile(g, [[-0.1, 0], [0.19, 0], [0.18, -0.03], [-0.08, -0.034]], 0.048, C);
    cylZ(g, 0.016, 0.016, 0.22, T, 0, 0.02, -0.28);
    for (let i = 0; i < 5; i++) torusZ(g, 0.03, 0.0065, i % 2 ? C : G, 0, 0.02, -0.21 - i * 0.033);
    for (const [sx, sy] of [[0, 1], [0, -1], [1, 0], [-1, 0]]) {
      const pr = box(g, sx ? 0.016 : 0.012, sy ? 0.016 : 0.012, 0.26, C, sx * 0.05, 0.02 + sy * 0.05, -0.31);
      pr.rotation.set(sy * 0.1, -sx * 0.1, 0);
      ball(g, 0.011, G, sx * 0.034, 0.02 + sy * 0.034, -0.445, 1);
    }
    ball(g, 0.024, G, 0, 0.02, -0.4, 2);
    g.userData.core = halo(g, A, 0.16, 0, 0.02, -0.4, 0.8);
    for (const sx of [-1, 1]) { cylZ(g, 0.013, 0.013, 0.12, P, sx * 0.036, 0.034, -0.04); cylZ(g, 0.0135, 0.0135, 0.01, G, sx * 0.036, 0.034, -0.07); }
    box(g, 0.022, 0.01, 0.16, C, 0, 0.062, -0.02);
    box(g, 0.007, 0.02, 0.01, G, 0, 0.074, -0.09);
    grip(g, C, T);
    profile(g, [[-0.14, 0.04], [-0.28, 0.03], [-0.29, -0.055], [-0.265, -0.06], [-0.23, -0.012], [-0.14, -0.008]], 0.042, C);
    profile(g, [[-0.17, 0.047], [-0.27, 0.039], [-0.27, 0.02], [-0.17, 0.026]], 0.048, S, { bevel: 0.003 });
    return -0.46;
  },
  // Aiguille : pistolet fin et précis
  needle(g, A) {
    const { S, C, T, P, G } = mats(A);
    profile(g, [[-0.08, 0.006], [-0.07, 0.05], [0.15, 0.052], [0.2, 0.034], [0.2, 0.006]], 0.04, S); // culasse
    profile(g, [[-0.06, 0.002], [0.19, 0.002], [0.18, -0.022], [-0.05, -0.026]], 0.036, C);
    cylZ(g, 0.0085, 0.0085, 0.1, T, 0, 0.027, -0.245, 12); // canon
    cylZ(g, 0.013, 0.011, 0.03, C, 0, 0.027, -0.215, 12);
    cylZ(g, 0.0045, 0.0012, 0.075, G, 0, 0.027, -0.33, 8); // aiguille lumineuse
    for (const sx of [-1, 1]) box(g, 0.003, 0.006, 0.13, G, sx * 0.0205, 0.031, -0.08);
    box(g, 0.014, 0.008, 0.02, C, 0, 0.058, 0.05); box(g, 0.006, 0.01, 0.008, G, 0, 0.059, -0.17); // hausse, guidon
    for (let i = 0; i < 3; i++) box(g, 0.0415, 0.016, 0.005, C, 0, 0.03, 0.02 + i * 0.016, 0.4);
    profile(g, [[0.06, -0.022], [0.175, -0.022], [0.165, -0.04], [0.07, -0.046]], 0.03, P, { bevel: 0.003 });
    grip(g, C, T);
    box(g, 0.03, 0.012, 0.04, P, 0, -0.142, 0.075, 0.2); // talon de chargeur
    return -0.37;
  },
  // Écho : carabine à deux canons superposés, lunette courte
  echo(g, A) {
    const { S, C, T, P, G } = mats(A);
    profile(g, [[-0.14, 0.004], [-0.12, 0.048], [0.12, 0.054], [0.26, 0.04], [0.3, 0.02], [0.3, 0.004]], 0.056, S);
    profile(g, [[-0.1, 0], [0.28, 0], [0.26, -0.03], [-0.08, -0.034]], 0.046, C);
    for (const y of [0.036, 0.004]) { cylZ(g, 0.0095, 0.0095, 0.2, T, 0, y, -0.39, 12); cylZ(g, 0.011, 0.011, 0.004, G, 0, y, -0.492, 12); }
    box(g, 0.03, 0.062, 0.03, C, 0, 0.02, -0.33); box(g, 0.032, 0.064, 0.012, P, 0, 0.02, -0.445);
    cylZ(g, 0.018, 0.018, 0.11, C, 0, 0.088, 0, 16); // lunette
    cylZ(g, 0.022, 0.019, 0.02, C, 0, 0.088, -0.062, 16);
    cylZ(g, 0.0195, 0.0195, 0.003, G, 0, 0.088, -0.073, 16);
    for (const z of [-0.035, 0.035]) box(g, 0.012, 0.024, 0.014, T, 0, 0.066, z);
    for (const sx of [-1, 1]) for (let i = 0; i < 3; i++) box(g, 0.003, 0.012, 0.03, G, sx * 0.0288, 0.03, -0.2 + i * 0.045);
    profile(g, [[0.02, -0.03], [0.07, -0.03], [0.09, -0.11], [0.04, -0.11]], 0.03, P, { bevel: 0.003 }); // chargeur
    grip(g, C, T);
    profile(g, [[-0.14, 0.04], [-0.3, 0.032], [-0.31, -0.05], [-0.285, -0.054], [-0.25, -0.004], [-0.14, -0.006]], 0.04, C);
    profile(g, [[-0.17, 0.047], [-0.29, 0.04], [-0.29, 0.022], [-0.17, 0.028]], 0.046, S, { bevel: 0.003 });
    return -0.495;
  },
  // Vortex : mitrailleuse à six canons rotatifs
  vortex(g, A) {
    const { S, C, T, P, G } = mats(A);
    profile(g, [[-0.16, 0.004], [-0.14, 0.066], [0.1, 0.07], [0.16, 0.05], [0.16, 0.004]], 0.086, S);
    profile(g, [[-0.12, 0], [0.16, 0], [0.15, -0.04], [-0.1, -0.044]], 0.074, C);
    const spin = new THREE.Group(); spin.position.set(0, 0.022, 0); g.add(spin);
    for (let i = 0; i < 6; i++) { const a = i / 6 * Math.PI * 2; cylZ(spin, 0.0085, 0.0085, 0.3, T, Math.cos(a) * 0.026, Math.sin(a) * 0.026, -0.31, 10); }
    cylZ(spin, 0.012, 0.012, 0.3, C, 0, 0, -0.31, 10);
    for (const z of [-0.2, -0.33]) cylZ(g, 0.042, 0.042, 0.016, C, 0, 0.022, z, 24);
    cylZ(g, 0.043, 0.043, 0.02, P, 0, 0.022, -0.45, 24);
    cylZ(g, 0.0435, 0.0435, 0.004, G, 0, 0.022, -0.437, 24);
    g.userData.spin = spin;
    const drum = new THREE.Mesh(new THREE.CylinderGeometry(0.058, 0.058, 0.07, 24), C); drum.rotation.z = Math.PI / 2; drum.position.set(0, -0.072, -0.04); g.add(drum); // tambour
    for (const sx of [-1, 1]) { const r = new THREE.Mesh(new THREE.TorusGeometry(0.042, 0.004, 6, 24), G); r.rotation.y = Math.PI / 2; r.position.set(sx * 0.037, -0.072, -0.04); g.add(r); }
    for (const z of [-0.1, 0.06]) box(g, 0.014, 0.034, 0.014, T, 0, 0.086, z); // poignée de portage
    box(g, 0.018, 0.012, 0.19, P, 0, 0.106, -0.02);
    for (const sx of [-1, 1]) for (let i = 0; i < 5; i++) box(g, 0.003, 0.03, 0.008, G, sx * 0.0438, 0.034, -0.1 + i * 0.022);
    grip(g, C, T, -0.02);
    profile(g, [[-0.15, 0.05], [-0.24, 0.042], [-0.25, -0.03], [-0.22, -0.034], [-0.19, 0.0], [-0.15, -0.004]], 0.05, C);
    return -0.47;
  },
  // Nova : canon lourd, une grosse charge à la fois
  nova(g, A) {
    const { S, C, T, P, G } = mats(A, 0xd9dde6);
    profile(g, [[-0.16, 0.004], [-0.14, 0.074], [0.06, 0.082], [0.2, 0.06], [0.2, 0.004]], 0.098, S);
    profile(g, [[-0.12, 0], [0.2, 0], [0.19, -0.05], [-0.1, -0.046]], 0.086, C);
    cylZ(g, 0.05, 0.044, 0.24, C, 0, 0.026, -0.31, 24); // tube
    cylZ(g, 0.064, 0.056, 0.05, T, 0, 0.026, -0.43, 24); // bouche évasée
    cylZ(g, 0.046, 0.046, 0.004, G, 0, 0.026, -0.456, 24);
    ball(g, 0.034, G, 0, 0.026, -0.425, 2); // charge
    g.userData.core = halo(g, A, 0.26, 0, 0.026, -0.44, 0.8);
    for (let i = 0; i < 3; i++) torusZ(g, 0.053, 0.006, i === 1 ? G : P, 0, 0.026, -0.23 - i * 0.06);
    for (const sx of [-1, 1]) profile(g, [[0, 0.02], [0.14, 0.02], [0.12, 0.062], [0.02, 0.062]], 0.012, P, { bevel: 0.003, x: sx * 0.054 }); // ailettes
    box(g, 0.03, 0.012, 0.14, C, 0, 0.09, -0.02);
    box(g, 0.01, 0.014, 0.01, G, 0, 0.1, -0.08);
    grip(g, C, T);
    profile(g, [[-0.14, 0.05], [-0.27, 0.04], [-0.28, -0.062], [-0.25, -0.066], [-0.2, -0.014], [-0.14, -0.01]], 0.054, C);
    profile(g, [[-0.16, 0.058], [-0.26, 0.05], [-0.26, 0.028], [-0.16, 0.034]], 0.06, S, { bevel: 0.003 });
    return -0.47;
  },
};

export function buildWeapon(id) {
  const g = new THREE.Group(), A = ACCENT[id] ?? ACCENT.pulse;
  const mz = (WEAPON_BUILDERS[id] ?? WEAPON_BUILDERS.pulse)(g, A);
  const muzzle = new THREE.Object3D(); muzzle.position.set(0, 0.018, mz); g.add(muzzle);
  g.userData.muzzle = muzzle; g.userData.accent = A;
  return g;
}

// ---------------------------------------------------------------- ennemis
// Repère du modèle : +Z vers le joueur, +Y haut. Construit pour un rayon de 1.
const ENEMY_BUILDERS = {
  drone(g, A) {
    const { S, C, T, G } = mats(A);
    const body = new THREE.Group(); g.add(body);
    sphere(body, 0.5, S).scale.set(1, 0.74, 1); // coque
    sphere(body, 0.47, C, 0, -0.1, 0).scale.set(1.04, 0.56, 1.04); // ventre mécanique
    torusZ(body, 0.5, 0.018, G, 0, 0.02, 0).rotation.x = Math.PI / 2; // liseré lumineux
    cylZ(body, 0.25, 0.3, 0.16, C, 0, 0, 0.4, 24); // œil : logement, anneau, lentille
    torusZ(body, 0.235, 0.028, T, 0, 0, 0.485);
    const eye = sphere(body, 0.17, glow(0xdff6ff), 0, 0, 0.43);
    const eyeGlow = halo(body, 0xdff6ff, 0.8, 0, 0, 0.62, 0.55);
    for (const sx of [-1, 1]) box(body, 0.1, 0.035, 0.02, G, sx * 0.3, 0.13, 0.36, 0, sx * -0.5, sx * 0.3); // « sourcils »
    cylZ(body, 0.045, 0.055, 0.34, C, 0, -0.36, 0.26, 12); // canon ventral
    cylZ(body, 0.03, 0.03, 0.02, G, 0, -0.36, 0.44, 12);
    cylY(body, 0.012, 0.006, 0.34, T, 0.16, 0.48, -0.1, 6); ball(body, 0.03, G, 0.16, 0.66, -0.1, 0); // antenne
    const rotors = [];
    for (const sx of [-1, 1]) {
      box(body, 0.42, 0.05, 0.1, C, sx * 0.66, 0.02, 0);
      const duct = new THREE.Mesh(new THREE.TorusGeometry(0.36, 0.045, 10, 28), S); duct.rotation.x = Math.PI / 2; duct.position.set(sx * 1.02, 0.04, 0); body.add(duct);
      const ring = new THREE.Mesh(new THREE.TorusGeometry(0.36, 0.012, 6, 28), G); ring.rotation.x = Math.PI / 2; ring.position.set(sx * 1.02, 0.09, 0); body.add(ring);
      cylY(body, 0.05, 0.05, 0.1, T, sx * 1.02, 0.04, 0);
      const r = new THREE.Group(); r.position.set(sx * 1.02, 0.05, 0); body.add(r);
      box(r, 0.66, 0.01, 0.07, C, 0, 0, 0); box(r, 0.07, 0.01, 0.66, C, 0, 0, 0);
      const disc = new THREE.Mesh(new THREE.CircleGeometry(0.33, 24), new THREE.MeshBasicMaterial({ color: A, transparent: true, opacity: 0.14, side: THREE.DoubleSide, depthWrite: false }));
      disc.rotation.x = -Math.PI / 2; disc.position.set(sx * 1.02, 0.05, 0); body.add(disc);
      rotors.push(r);
    }
    return (e, t) => {
      body.position.y = Math.sin(t * 2.2 + e.seed) * 0.06;
      body.rotation.z = Math.sin(t * 1.3 + e.seed) * 0.07; body.rotation.x = Math.sin(t * 0.9 + e.seed * 2) * 0.05;
      for (const r of rotors) r.rotation.y = t * 38;
      const c = e.charge;
      eye.material.color.setRGB(1, c > 0 ? 0.7 - c * 0.5 : 0.96, c > 0 ? 0.25 - c * 0.2 : 1);
      eyeGlow.material.color.copy(eye.material.color); eyeGlow.scale.setScalar(0.8 + c * 1.8);
      eye.scale.setScalar(1 + c * 0.25);
    };
  },
  crawler(g, A) {
    const SK = new THREE.MeshStandardMaterial({ color: 0x27584a, metalness: 0.2, roughness: 0.46 });
    const DK = new THREE.MeshStandardMaterial({ color: 0x14302b, metalness: 0.45, roughness: 0.42 });
    const G = glow(A), EY = glow(0xff4fd8), TH = new THREE.MeshStandardMaterial({ color: 0xe9f2df, roughness: 0.4 });
    groundShadow(g, 0.8, -1.02);
    const body = new THREE.Group(); g.add(body);
    const torso = new THREE.Mesh(new THREE.CapsuleGeometry(0.2, 0.34, 6, 18), SK); place(torso, 0, 0.2, 0.03, 0.42); torso.scale.set(1.25, 1, 0.9); body.add(torso);
    const shell = new THREE.Mesh(new THREE.CapsuleGeometry(0.2, 0.3, 6, 18), DK); place(shell, 0, 0.24, -0.07, 0.42); shell.scale.set(1.2, 1.02, 0.8); body.add(shell); // carapace
    for (let i = 0; i < 4; i++) { const sp = new THREE.Mesh(new THREE.ConeGeometry(0.055, 0.26, 6), DK); place(sp, 0, 0.56 - i * 0.2, -0.2 - i * 0.05, -1.15); body.add(sp); }
    for (let i = 0; i < 3; i++) { // côtes lumineuses
      const rib = new THREE.Mesh(new THREE.TorusGeometry(0.2 - i * 0.02, 0.011, 6, 14, Math.PI * 0.8), G);
      rib.rotation.set(Math.PI / 2 + 0.42, 0, 0); rib.rotation.z = Math.PI * 0.1; rib.position.set(0, 0.36 - i * 0.11, 0.09 - i * 0.045); body.add(rib);
    }
    for (const sx of [-1, 1]) sphere(body, 0.105, DK, sx * 0.3, 0.5, 0.1);
    const head = new THREE.Group(); head.position.set(0, 0.72, 0.2); body.add(head);
    sphere(head, 0.21, SK, 0, 0.03, 0).scale.set(0.88, 0.95, 1.2);
    sphere(head, 0.21, DK, 0, 0.11, -0.05).scale.set(0.95, 0.8, 1.35); // crâne allongé vers l'arrière
    const eyes = [];
    for (const sx of [-1, 1]) { const ey = sphere(head, 0.05, EY, sx * 0.1, 0.07, 0.235); ey.scale.set(1.25, 0.5, 0.6); ey.rotation.z = sx * 0.5; eyes.push(ey); }
    halo(head, 0xff4fd8, 0.42, 0, 0.07, 0.3, 0.55);
    const jaw = new THREE.Group(); jaw.position.set(0, -0.09, 0.08); head.add(jaw);
    box(jaw, 0.19, 0.045, 0.2, DK, 0, -0.03, 0.1);
    for (let i = 0; i < 5; i++) { const tk = new THREE.Mesh(new THREE.ConeGeometry(0.014, 0.05, 4), TH); tk.position.set(-0.07 + i * 0.035, 0.01, 0.185); jaw.add(tk); }
    for (let i = 0; i < 4; i++) { const tk = new THREE.Mesh(new THREE.ConeGeometry(0.014, 0.05, 4), TH); place(tk, -0.052 + i * 0.035, -0.085, 0.26, Math.PI); head.add(tk); }
    const limb = (parent, x, y, z, len, r, m1, m2) => {
      const p = new THREE.Group(); p.position.set(x, y, z); parent.add(p);
      const up = new THREE.Mesh(new THREE.CapsuleGeometry(r, len - r, 4, 10), m1); up.position.y = -len / 2; p.add(up);
      const q = new THREE.Group(); q.position.set(0, -len, 0); p.add(q);
      const lo = new THREE.Mesh(new THREE.CapsuleGeometry(r * 0.8, len - r, 4, 10), m2); lo.position.y = -len / 2; q.add(lo);
      return { p, q, len };
    };
    const arms = [], legs = [];
    for (const sx of [-1, 1]) {
      const a = limb(body, sx * 0.33, 0.47, 0.12, 0.5, 0.065, SK, DK);
      for (let i = -1; i <= 1; i++) { const cl = new THREE.Mesh(new THREE.ConeGeometry(0.024, 0.22, 5), G); place(cl, i * 0.05, -0.6, 0.03, Math.PI - 0.25); a.q.add(cl); }
      arms.push(a);
      legs.push(limb(g, sx * 0.15, -0.14, 0, 0.44, 0.08, SK, DK));
    }
    return (e, t) => {
      const w = t * 6 + e.seed, L = e.lunge || 0;
      body.position.y = Math.abs(Math.sin(w)) * 0.04; body.rotation.z = Math.sin(w) * 0.05;
      body.rotation.x = 0.12 + L * 0.35;
      head.rotation.z = Math.sin(w * 0.5) * 0.12; jaw.rotation.x = 0.15 + Math.abs(Math.sin(t * 3 + e.seed)) * 0.25 + L * 0.5;
      arms.forEach((a, i) => { const s = i ? 1 : -1; a.p.rotation.x = -0.75 + Math.sin(w * 0.5 + s) * 0.35 - L * 1.2; a.p.rotation.z = s * 0.3; a.q.rotation.x = -0.7 - L * 0.4; });
      legs.forEach((l, i) => { const ph = w + (i ? Math.PI : 0); l.p.rotation.x = Math.sin(ph) * 0.55; l.q.rotation.x = Math.max(0, -Math.sin(ph)) * 0.9; });
      const k = 0.85 + Math.sin(t * 9 + e.seed) * 0.15; for (const ey of eyes) ey.scale.set(1.25 * (k + L), 0.5 * (k + L), 0.6);
    };
  },
  swarm(g, A) {
    const H = new THREE.MeshStandardMaterial({ color: 0x6a3f12, metalness: 0.6, roughness: 0.35, flatShading: true });
    const b = edges(new THREE.Mesh(new THREE.OctahedronGeometry(0.62, 0), H), A, 1); b.scale.set(0.7, 1.25, 0.7); g.add(b);
    ball(g, 0.2, glow(0xfff2c9), 0, 0.1, 0.3, 0); halo(g, A, 1.6, 0, 0, 0.2, 0.7);
    const wings = [];
    for (const sx of [-1, 1]) {
      const p = new THREE.Group(); p.position.set(sx * 0.2, 0.2, 0); g.add(p);
      const w = new THREE.Mesh(new THREE.PlaneGeometry(1.0, 0.36), new THREE.MeshBasicMaterial({ color: A, transparent: true, opacity: 0.4, side: THREE.DoubleSide, depthWrite: false }));
      w.position.x = sx * 0.5; p.add(w); wings.push([p, sx]);
    }
    return (e, t) => { for (const [p, sx] of wings) p.rotation.z = sx * Math.sin(t * 42 + e.seed) * 0.7; g.rotation.z = Math.sin(t * 5 + e.seed) * 0.3; };
  },
  boss(g, A) {
    const H = new THREE.MeshStandardMaterial({ color: 0x5a2228, metalness: 0.7, roughness: 0.34, flatShading: true }), T = trim(0x8a4650);
    edges(ball(g, 0.72, H, 0, 0, 0, 1), A, 0.8);
    for (let i = 0; i < 8; i++) { const a = i * Math.PI / 4; const sp = new THREE.Mesh(new THREE.ConeGeometry(0.09, 0.4, 5), T); place(sp, Math.cos(a) * 0.82, Math.sin(a) * 0.82, -0.05, 0, 0, a - Math.PI / 2); g.add(sp); }
    const eye = ball(g, 0.27, glow(0xffdc78), 0, 0, 0.58, 2);
    const eyeGlow = halo(g, 0xffdc78, 1.3, 0, 0, 0.7, 0.75);
    box(g, 0.07, 0.36, 0.05, new THREE.MeshBasicMaterial({ color: 0x16060a }), 0, 0, 0.83);
    torusZ(g, 0.36, 0.05, T, 0, 0, 0.52);
    const rings = [];
    for (let k = 0; k < 2; k++) {
      const r = new THREE.Group(); g.add(r); const n = 5 + k * 2;
      for (let i = 0; i < n; i++) { const seg = torusZ(r, 0.98 + k * 0.14, 0.05, glow(k ? 0xffd23f : A), 0, 0, 0, (Math.PI * 2 / n) * 0.6, 10); seg.rotation.z = i * Math.PI * 2 / n; }
      if (k) r.rotation.x = 0.5;
      rings.push(r);
    }
    return (e, t) => {
      rings[0].rotation.z = t * 0.9; rings[1].rotation.z = -t * 1.3; rings[1].rotation.x = 0.5 + Math.sin(t * 0.7) * 0.25;
      const c = e.charge;
      eye.material.color.setRGB(1, 0.86 - c * 0.6, 0.47 - c * 0.4); eyeGlow.material.color.copy(eye.material.color);
      eyeGlow.scale.setScalar(1.3 + c * 1.8); eye.scale.setScalar(1 + c * 0.25);
    };
  },
  bolt(g, A) {
    ball(g, 0.5, glow(0xffe2b0), 0, 0, 0, 1); halo(g, A, 4.2, 0, 0, 0, 0.9);
    const r = torusZ(g, 0.95, 0.09, glow(A), 0, 0, 0, Math.PI * 1.4);
    return (e, t) => { r.rotation.z = t * 9; };
  },
  orb(g, A) {
    const s = new THREE.Mesh(new THREE.IcosahedronGeometry(0.95, 1), new THREE.MeshBasicMaterial({ color: A, wireframe: true, transparent: true, opacity: 0.7 })); g.add(s);
    box(g, 0.26, 0.95, 0.26, glow(A), 0, 0, 0); box(g, 0.95, 0.26, 0.26, glow(A), 0, 0, 0);
    halo(g, A, 3, 0, 0, 0, 0.5);
    return (e, t) => { s.rotation.y = t * 1.2; s.rotation.x = t * 0.7; };
  },
};

// Marquage holographique d'un joueur détecté par la caméra : balise au-dessus
// de la tête et anneau qui tourne autour du buste (l'arrière est estompé).
const HOLO_N = 18;
function buildHolo() {
  const mat = () => new THREE.MeshBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0.9, depthTest: false, toneMapped: false });
  const marker = new THREE.Group();
  const gem = new THREE.Mesh(new THREE.OctahedronGeometry(0.17, 0), mat()); gem.scale.y = 1.5; marker.add(gem);
  const cage = new THREE.LineSegments(new THREE.EdgesGeometry(new THREE.OctahedronGeometry(0.27, 0)), new THREE.LineBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0.8, depthTest: false })); cage.scale.y = 1.5; marker.add(cage);
  const glowS = halo(marker, 0xffffff, 1.1, 0, 0, 0, 0.6);
  const ring = new THREE.Group(), tilt = new THREE.Group(), spin = new THREE.Group();
  tilt.rotation.x = -1.2; ring.add(tilt); tilt.add(spin);
  const segs = [];
  for (let i = 0; i < HOLO_N; i++) {
    const m = new THREE.Mesh(new THREE.TorusGeometry(1, i % 3 === 0 ? 0.05 : 0.022, 6, 6, (Math.PI * 2 / HOLO_N) * 0.72), mat());
    m.rotation.z = i * Math.PI * 2 / HOLO_N; spin.add(m); segs.push(m);
  }
  return { marker, gem, cage, glowS, ring, spin, segs, lock: 0 };
}

function disposeTree(o) {
  // (la texture de halo est partagée : dispose() d'un matériau ne la libère pas)
  o.traverse((n) => { n.geometry?.dispose?.(); n.material?.dispose?.(); });
}

// ---------------------------------------------------------------- moteur
export class Gfx3D {
  constructor(canvas, { eco = false } = {}) {
    this.canvas = canvas; this.eco = eco; this.ok = true;
    this.renderer = new THREE.WebGLRenderer({ canvas, alpha: true, antialias: !eco, powerPreference: 'high-performance' });
    this.renderer.setClearColor(0x000000, 0);
    this.renderer.autoClear = false;
    this.renderer.toneMapping = THREE.ACESFilmicToneMapping; this.renderer.toneMappingExposure = 1.15;
    const env = envFor(this.renderer);
    canvas.addEventListener('webglcontextlost', (e) => { e.preventDefault(); this.ok = false; });
    canvas.addEventListener('webglcontextrestored', () => { this.ok = true; });

    // monde : mêmes axes que orient.js (X est, Y nord, Z haut), caméra à l'origine
    this.world = new THREE.Scene();
    this.cam = new THREE.PerspectiveCamera(50, 1, 0.05, 80);
    this.cam.matrixAutoUpdate = false;
    this.world.environment = env; this.world.environmentIntensity = 0.9;
    this.world.add(new THREE.HemisphereLight(0xdcecff, 0x2a2f3a, 0.9));
    const sun = new THREE.DirectionalLight(0xffffff, 2.4); sun.position.set(0.5, -0.4, 1); this.world.add(sun);
    this.enemies = new Map();
    this.rings = [];
    this.holos = [];

    // arme : scène à part, dessinée par-dessus, avec son propre objectif
    this.vm = new THREE.Scene();
    this.vmCam = new THREE.PerspectiveCamera(55, 1, 0.01, 10);
    this.vm.environment = env; this.vm.environmentIntensity = 1.1;
    this.vm.add(new THREE.HemisphereLight(0xe8f2ff, 0x30343f, 0.7));
    const key = new THREE.DirectionalLight(0xffffff, 2.4); key.position.set(-0.6, 1, 0.8); this.vm.add(key);
    this.flashLight = new THREE.PointLight(0xffd23f, 0, 2); this.vm.add(this.flashLight);
    this.rig = new THREE.Group(); this.vm.add(this.rig);
    this.weapon = null; this.weaponId = null; this.flash = null;
    this.kick = 0; this.flashT = 0; this.sway = { x: 0, y: 0 }; this.prevFwd = null; this.lower = 1; this.ads = 0;
    this.w = 1; this.h = 1;
    this._m = new THREE.Matrix4(); this._v = new THREE.Vector3();
  }

  resize(w, h, dpr) {
    this.w = w; this.h = h;
    this.renderer.setPixelRatio(dpr); this.renderer.setSize(w, h, false);
    this.vmCam.aspect = w / h; this.vmCam.updateProjectionMatrix();
  }

  setWeapon(id) {
    if (id === this.weaponId) return;
    if (this.weapon) { this.rig.remove(this.weapon); disposeTree(this.weapon); }
    this.weaponId = id; this.weapon = null; this.flash = null;
    if (!id) return;
    this.weapon = buildWeapon(id); this.rig.add(this.weapon);
    this.flash = halo(this.weapon.userData.muzzle, this.weapon.userData.accent, 0.3, 0, 0, -0.02, 0);
    this.flashLight.color.setHex(this.weapon.userData.accent);
    this.lower = 1; // l'arme monte à l'écran
  }

  fire() { this.kick = 1; this.flashT = 1; if (this.flash) this.flash.material.rotation = Math.random() * 6.28; }

  // Onde de choc quand un ennemi explose (dir = direction monde unitaire).
  burst(dir, dist, color, size = 1) {
    const s = halo(this.world, color, 0.1, dir[0] * dist, dir[1] * dist, dir[2] * dist, 1);
    this.rings.push({ s, t: 0, size });
  }

  // Position écran (px) de la bouche du canon : départ des tirs.
  muzzleScreen() {
    if (!this.weapon || this.lower > 0.5) return null;
    this.weapon.userData.muzzle.getWorldPosition(this._v).project(this.vmCam);
    return { x: (this._v.x * 0.5 + 0.5) * this.w, y: (-this._v.y * 0.5 + 0.5) * this.h };
  }

  // state : { orient:{right,up,fwd}, focal, hand, enemies, dirFrom, gun:{reload,enabled,zoomed}, dt, time }
  render(st) {
    if (!this.ok) return;
    const { dt, time } = st, o = st.orient;
    // caméra monde alignée sur le téléphone ; même projection que les tests de touche
    this.cam.matrix.makeBasis(V(...o.right), V(...o.up), V(-o.fwd[0], -o.fwd[1], -o.fwd[2]));
    this.cam.fov = 2 * Math.atan((this.h / 2) / st.focal) * 180 / Math.PI;
    this.cam.aspect = this.w / this.h; this.cam.updateProjectionMatrix();
    this.cam.updateMatrixWorld(true);

    this._syncEnemies(st);
    this._syncHolos(st);
    for (let i = this.rings.length - 1; i >= 0; i--) {
      const r = this.rings[i]; r.t += dt;
      const k = r.t / 0.35;
      if (k >= 1) { this.world.remove(r.s); r.s.material.dispose(); this.rings.splice(i, 1); continue; }
      r.s.scale.setScalar((0.4 + k * 3.2) * r.size); r.s.material.opacity = 1 - k;
    }
    this._animateWeapon(st);

    const r = this.renderer;
    r.clear();
    r.render(this.world, this.cam);
    if (this.weapon) { r.clearDepth(); r.render(this.vm, this.vmCam); }
  }

  _syncEnemies(st) {
    const seen = new Set();
    for (const e of st.enemies) {
      seen.add(e);
      let m = this.enemies.get(e);
      if (!m) {
        const g = new THREE.Group(), inner = new THREE.Group(); g.add(inner);
        g.matrixAutoUpdate = false;
        const anim = (ENEMY_BUILDERS[e.type] ?? ENEMY_BUILDERS.drone)(inner, ENEMY_ACCENT[e.type] ?? 0xffffff);
        const hit = halo(inner, 0xffffff, 2.6, 0, 0, 0.3, 0);
        m = { g, inner, anim, hit }; this.enemies.set(e, m); this.world.add(g);
      }
      const d = st.dirFrom(e.yaw, e.pitch);
      // base : Z du modèle vers le joueur, Y vers le haut du monde
      const z = V(-d[0], -d[1], -d[2]), x = V(0, 0, 1).cross(z);
      if (x.lengthSq() < 1e-6) x.set(1, 0, 0); // ennemi à la verticale
      x.normalize();
      const y = z.clone().cross(x);
      const grow = Math.min(1, e.age * 3.5), s = e.r * (0.35 + 0.65 * grow) * (1 + e.flash * 0.08);
      m.g.matrix.makeBasis(x.multiplyScalar(s), y.multiplyScalar(s), z.multiplyScalar(s)).setPosition(d[0] * e.dist, d[1] * e.dist, d[2] * e.dist);
      m.g.matrixWorldNeedsUpdate = true;
      m.anim?.(e, st.time);
      m.hit.material.opacity = e.flash * 0.8;
    }
    for (const [e, m] of this.enemies) if (!seen.has(e)) { this.world.remove(m.g); disposeTree(m.g); this.enemies.delete(e); }
  }

  // st.holos : [{ hx, hy, tx, ty, w, color, lock }] en pixels écran (tête, buste, largeur du buste)
  _syncHolos(st) {
    const list = st.holos ?? [], D = 3;
    while (this.holos.length < list.length) { const h = buildHolo(); this.world.add(h.marker, h.ring); this.holos.push(h); }
    while (this.holos.length > list.length) { const h = this.holos.pop(); this.world.remove(h.marker, h.ring); disposeTree(h.marker); disposeTree(h.ring); }
    const at = (x, y, out) => out.set(x / this.w * 2 - 1, 1 - y / this.h * 2, 0.5).unproject(this.cam).normalize().multiplyScalar(D);
    list.forEach((p, i) => {
      const h = this.holos[i], W = Math.max(0.05, p.w * D / st.focal), t = st.time;
      h.lock += ((p.lock ? 1 : 0) - h.lock) * Math.min(1, st.dt * 10);
      at(p.hx, p.hy, h.marker.position); at(p.tx, p.ty, h.ring.position);
      h.marker.quaternion.setFromRotationMatrix(this.cam.matrix); h.ring.quaternion.copy(h.marker.quaternion);
      h.marker.scale.setScalar(W * (0.8 + h.lock * 0.25)); h.ring.scale.setScalar(W * (0.95 - h.lock * 0.12));
      h.gem.rotation.y = t * 2.4; h.cage.rotation.y = -t * 1.2; h.gem.position.y = h.cage.position.y = Math.sin(t * 3 + i) * 0.06;
      h.spin.rotation.z = t * (0.9 + h.lock * 1.6);
      h.gem.material.color.setHex(p.color); h.cage.material.color.setHex(p.color); h.glowS.material.color.setHex(p.color);
      h.segs.forEach((m, k) => {
        const a = k * Math.PI * 2 / HOLO_N + h.spin.rotation.z + 0.12;
        m.material.color.setHex(p.color); m.material.opacity = Math.sin(a) < 0 ? 0.95 : 0.16; // moitié avant nette, arrière estompé
      });
    });
  }

  _animateWeapon(st) {
    if (!this.weapon) return;
    const { dt, time } = st, o = st.orient, gun = st.gun ?? {};
    const side = st.hand === 'left' ? -1 : 1;
    const aspect = this.w / this.h;
    const halfH = Math.tan(this.vmCam.fov * Math.PI / 360) * 0.5, halfW = halfH * aspect;
    // inertie : l'arme traîne légèrement derrière les mouvements du téléphone
    if (this.prevFwd && dt > 0) {
      const dx = (o.fwd[0] - this.prevFwd[0]) * o.right[0] + (o.fwd[1] - this.prevFwd[1]) * o.right[1] + (o.fwd[2] - this.prevFwd[2]) * o.right[2];
      const dy = (o.fwd[0] - this.prevFwd[0]) * o.up[0] + (o.fwd[1] - this.prevFwd[1]) * o.up[1] + (o.fwd[2] - this.prevFwd[2]) * o.up[2];
      const k = Math.min(1, dt * 8), lim = 0.045;
      this.sway.x += (Math.max(-lim, Math.min(lim, -dx / dt * 0.02)) - this.sway.x) * k;
      this.sway.y += (Math.max(-lim, Math.min(lim, -dy / dt * 0.02)) - this.sway.y) * k;
    }
    this.prevFwd = o.fwd.slice();
    this.kick *= Math.exp(-dt * 13); this.flashT *= Math.exp(-dt * 20);
    this.lower += ((gun.enabled === false ? 1 : 0) - this.lower) * Math.min(1, dt * 7);
    this.ads += ((gun.zoomed ? 1 : 0) - this.ads) * Math.min(1, dt * 10);
    const rel = gun.reload >= 0 ? Math.sin(Math.PI * gun.reload) : 0;
    const scale = Math.max(0.72, Math.min(1, aspect * 1.45));
    const x0 = side * Math.min(0.2, halfW * 0.78), y0 = -0.185;
    const bob = Math.sin(time * 1.7) * 0.004;
    const x = x0 * (1 - this.ads) + this.sway.x, y = (y0 * (1 - this.ads) - 0.1 * this.ads) + bob + this.sway.y - rel * 0.2 - this.lower * 0.5;
    this.rig.position.set(x, y, -0.5 + this.kick * 0.06 + this.ads * 0.1);
    this.rig.rotation.set(0.04 + this.kick * 0.11 - rel * 0.55 + this.lower * 0.9 - this.sway.y * 1.5, side * (0.13 * (1 - this.ads)) - this.sway.x * 2, side * rel * 0.5);
    this.rig.scale.setScalar(scale);
    if (this.flash) { this.flash.material.opacity = this.flashT; this.flash.scale.setScalar(0.18 + this.flashT * 0.3); }
    this.weapon.userData.muzzle.getWorldPosition(this._v); this.flashLight.position.copy(this._v); this.flashLight.intensity = this.flashT * 3;
    const core = this.weapon.userData.core; if (core) core.scale.setScalar(0.14 + Math.sin(time * 14) * 0.03 + this.kick * 0.2);
    const spin = this.weapon.userData.spin; if (spin) spin.rotation.z -= 0.03 + this.kick * 0.9; // les canons du Vortex tournent, plus vite en tirant
  }

  clear() {
    for (const [, m] of this.enemies) { this.world.remove(m.g); disposeTree(m.g); }
    this.enemies.clear();
    for (const r of this.rings) this.world.remove(r.s); this.rings.length = 0;
    for (const h of this.holos) { this.world.remove(h.marker, h.ring); disposeTree(h.marker); disposeTree(h.ring); } this.holos.length = 0;
    this.setWeapon(null); this.prevFwd = null;
    if (this.ok) this.renderer.clear();
  }
}

// Vignettes des blasters (accueil, salon) : rendu unique hors écran.
export function renderWeaponThumbs(ids, w = 420, h = 240) {
  const canvas = document.createElement('canvas');
  const r = new THREE.WebGLRenderer({ canvas, alpha: true, antialias: true, preserveDrawingBuffer: true });
  r.setPixelRatio(1); r.setSize(w, h, false); r.setClearColor(0x000000, 0);
  r.toneMapping = THREE.ACESFilmicToneMapping; r.toneMappingExposure = 1.15;
  const env = envFor(r);
  const cam = new THREE.PerspectiveCamera(30, w / h, 0.05, 10);
  const out = {};
  for (const id of ids) {
    const scene = new THREE.Scene();
    scene.environment = env; scene.environmentIntensity = 1.1;
    scene.add(new THREE.HemisphereLight(0xe8f2ff, 0x30343f, 0.7));
    const key = new THREE.DirectionalLight(0xffffff, 2.4); key.position.set(-0.5, 1, 1); scene.add(key);
    const g = buildWeapon(id);
    const boxB = new THREE.Box3().setFromObject(g), c = boxB.getCenter(new THREE.Vector3()), size = boxB.getSize(new THREE.Vector3());
    g.position.sub(c);
    const pivot = new THREE.Group(); pivot.add(g); pivot.rotation.set(0.12, -1.05, 0.06); scene.add(pivot);
    const dist = Math.max(size.z * 1.14, size.y * 3.4);
    cam.position.set(0, 0.02, dist); cam.lookAt(0, 0, 0);
    r.render(scene, cam);
    out[id] = canvas.toDataURL('image/png');
    disposeTree(scene);
  }
  env.dispose(); r.dispose(); r.forceContextLoss?.();
  return out;
}

// Présentoir de l'accueil : le blaster choisi tourne sur un socle lumineux.
// Fond transparent ; on peut le faire pivoter au doigt.
export class WeaponShowcase {
  constructor(canvas) {
    this.canvas = canvas;
    const r = this.renderer = new THREE.WebGLRenderer({ canvas, alpha: true, antialias: true });
    r.setClearColor(0x000000, 0);
    r.toneMapping = THREE.ACESFilmicToneMapping; r.toneMappingExposure = 1.15;
    this.scene = new THREE.Scene();
    this.scene.environment = envFor(r); this.scene.environmentIntensity = 1.15;
    this.scene.add(new THREE.HemisphereLight(0xe8f2ff, 0x30343f, 0.6));
    const key = new THREE.DirectionalLight(0xffffff, 2.3); key.position.set(-0.5, 1, 1); this.scene.add(key);
    this.rim = new THREE.PointLight(0xffd23f, 1.4, 3); this.rim.position.set(0.5, -0.2, -0.6); this.scene.add(this.rim);
    this.cam = new THREE.PerspectiveCamera(26, 1, 0.05, 20);
    this.pivot = new THREE.Group(); this.scene.add(this.pivot);
    // socle : deux anneaux et une lueur, à plat sous l'arme
    this.base = new THREE.Group(); this.scene.add(this.base);
    const flat = (geo, mat) => { const m = new THREE.Mesh(geo, mat); m.rotation.x = -Math.PI / 2; this.base.add(m); return m; };
    const mat = (o) => new THREE.MeshBasicMaterial({ color: 0xffffff, transparent: true, opacity: o, side: THREE.DoubleSide, depthWrite: false, toneMapped: false });
    this.rings = [flat(new THREE.RingGeometry(0.97, 1, 72), mat(0.9)), flat(new THREE.RingGeometry(0.8, 0.808, 72, 1, 0, Math.PI * 1.5), mat(0.5))];
    this.glow = flat(new THREE.CircleGeometry(1.25, 48), new THREE.MeshBasicMaterial({ map: glowTexture(), color: 0xffffff, transparent: true, opacity: 0.32, blending: THREE.AdditiveBlending, depthWrite: false, toneMapped: false }));
    this.id = null; this.weapon = null; this.len = 0.6;
    this.angle = 0; this.vel = 0; this.pop = 1; this.raf = 0; this.last = 0;
    this._loop = (now) => { this.raf = requestAnimationFrame(this._loop); this._frame(now); };
  }

  setWeapon(id) {
    if (id === this.id) return;
    if (this.weapon) { this.pivot.remove(this.weapon); disposeTree(this.weapon); }
    this.id = id; this.weapon = buildWeapon(id);
    const box = new THREE.Box3().setFromObject(this.weapon), c = box.getCenter(new THREE.Vector3()), size = box.getSize(new THREE.Vector3());
    this.weapon.position.sub(c); this.pivot.add(this.weapon);
    this.len = size.z; this.height = size.y;
    const A = this.weapon.userData.accent;
    for (const m of this.rings) m.material.color.setHex(A);
    this.glow.material.color.setHex(A); this.rim.color.setHex(A);
    this.base.position.y = -size.y / 2 - 0.04; this.base.scale.setScalar(Math.min(size.z * 0.44, 0.27));
    this.pop = 0; // petite entrée en scène
    this._fit();
  }

  _fit() {
    const a = this.cam.aspect, t = Math.tan(this.cam.fov * Math.PI / 360);
    const d = Math.max(this.len * 1.04 / (2 * t * a), (this.height + 0.2) / (2 * t)) + this.len * 0.12;
    this.cam.position.set(0, d * 0.2, d); this.cam.lookAt(0, -0.035, 0);
  }

  resize() {
    const r = this.canvas.getBoundingClientRect(); if (r.width < 2 || r.height < 2) return;
    this.renderer.setPixelRatio(Math.min(2, window.devicePixelRatio || 1));
    this.renderer.setSize(r.width, r.height, false);
    this.cam.aspect = r.width / r.height; this.cam.updateProjectionMatrix();
    this._fit();
  }

  nudge(dx) { this.vel = dx * 0.012; this.angle += dx * 0.012; }
  start() { if (!this.raf) { this.last = 0; this.raf = requestAnimationFrame(this._loop); } }
  stop() { cancelAnimationFrame(this.raf); this.raf = 0; }

  _frame(now) {
    const dt = this.last ? Math.min(0.05, (now - this.last) / 1000) : 0.016; this.last = now;
    this.vel *= Math.exp(-dt * 3);
    this.angle += this.vel * dt * 30;
    this.pop += (1 - this.pop) * Math.min(1, dt * 9);
    const t = now / 1000;
    // balancement autour de la vue de profil (toujours lisible) + rotation donnée au doigt
    this.pivot.rotation.set(0.08, -1.05 + Math.sin(t * 0.55) * 0.6 + this.angle, Math.sin(t * 0.8) * 0.03);
    this.pivot.position.y = Math.sin(t * 1.3) * 0.012;
    this.pivot.scale.setScalar(0.82 + 0.18 * this.pop);
    this.rings[1].rotation.z = -t * 0.7;
    const spin = this.weapon?.userData.spin; if (spin) spin.rotation.z = -t * 2.2;
    this.renderer.render(this.scene, this.cam);
  }

  dispose() { this.stop(); disposeTree(this.scene); this.renderer.dispose(); this.renderer.forceContextLoss?.(); }
}
