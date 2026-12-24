// FIREPLACE : l'écran extérieur, avec le vrai modèle 3D de l'iPhone Duo.
//
// Duo fermé, l'app montre un petit Duo posé sur une table dans le noir : il s'ouvre tout seul, à moitié plié, et le
// feu prend dedans ; plus tard il se referme sur un trait de lumière. Le petit Duo est le modèle 3D articulé de
// l'iPhone Duo (duo.js, fabriqué par slim.mjs) ; son écran intérieur reçoit, image après image, le vrai dessin de
// l'app (le canevas de index.html) ; la table prend la lumière du feu ; des étincelles sortent de l'écran ; et
// tourner le téléphone tourne la caméra autour de la scène.
//
// Ce fichier devient Fireplace/Web/cover.js (voir build.mjs). index.html l'appelle par `window.duoCover` :
//   start(room)   charge le modèle (une fois) ; `room` est le canevas où index.html dessine la pièce
//   frame(f)      calcule la pose pour cet instant ; rend ce qu'il faut pour dessiner la pièce (taille, feu, œil)
//   render()      dessine la scène, une fois la pièce dessinée
// Si quoi que ce soit échoue, `state` passe à "failed" et index.html retombe sur son petit Duo dessiné au shader.

import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';

const FOCAL = 2.6;        // la focale : la même que celle du shader de secours
const PERIOD = 17;        // secondes : fermé sur son trait de lumière, il s'ouvre, reste ouvert, se referme
const OPEN = 101;         // degrés entre les deux volets, une fois ouvert
// Le modèle, à plat : la charnière suit son axe y (de 0,001 à 0,116), les volets partent en x, l'écran regarde +z.
const MODEL = { length: 0.1150, middle: 0.0585, back: -0.0031, glass: 0.0021 };
const SCALE = 1 / MODEL.length;                       // dans la scène, la charnière mesure 1
const THICK = (MODEL.glass - MODEL.back) * SCALE;     // la hauteur de l'écran du volet couché, au-dessus de la table
const HALF = 0.083 * SCALE;                           // la longueur d'un volet, depuis la charnière

const fract = (x) => x - Math.floor(x);
const clamp = (x, a, b) => Math.min(b, Math.max(a, x));
const mix = (a, b, k) => a + (b - a) * k;
const smooth = (a, b, x) => { const k = clamp((x - a) / (b - a), 0, 1); return k * k * (3 - 2 * k); };
// Les mêmes hasards que dans le shader.
const hash11 = (p) => { p = fract(p * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); };
const noise1 = (x) => { const i = Math.floor(x); let f = x - i; f = f * f * (3 - 2 * f); return mix(hash11(i), hash11(i + 1), f); };
const flicker = (t) => 0.80 + 0.22 * noise1(t * 2.3) + 0.14 * noise1(t * 7.1 + 3.0) + 0.07 * noise1(t * 17.0 + 9.0) - 0.215;

const NOISE = /* glsl */`
float hash11(float p) { p = fract(p * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); }
float hash21(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float vnoise(vec2 p) {
  vec2 i = floor(p), f = fract(p), u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash21(i), hash21(i + vec2(1, 0)), u.x), mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
  float a = 0.5, s = 0.0;
  for (int i = 0; i < 4; i++) { s += a * vnoise(p); p = p * 2.03 + vec2(17.1, 9.3); a *= 0.5; }
  return s;
}`;

// La table : des planches sombres qui viennent vers nous. Elle prend la lumière que jette l'écran debout, le trait
// de lumière du Duo fermé, et son vernis renvoie l'écran, flou.
const TABLE = {
  vertex: /* glsl */`
    varying vec3 vWorld;
    void main() {
      vWorld = (modelMatrix * vec4(position, 1.0)).xyz;
      gl_Position = projectionMatrix * viewMatrix * vec4(vWorld, 1.0);
    }`,
  fragment: /* glsl */`
    varying vec3 vWorld;
    uniform vec2 uRes;
    uniform float uTime, uGlow, uLevel, uOn, uSeam, uThick, uHalf;
    uniform vec3 uHV, uHN, uFire;
    ${NOISE}
    // Un rectangle qui part de la charnière (q.y = 0), aux coins du fond arrondis.
    float plate(vec2 q, vec2 size, float r) {
      vec2 c = abs(vec2(q.x, q.y - size.y)) - size;
      float k = q.y > size.y ? r : 0.010;
      c += k;
      return length(max(c, 0.0)) + min(max(c.x, c.y), 0.0) - k;
    }
    // À peu près ce que montre l'écran debout, pour ce qui le reflète : des briques chaudes, et le feu au milieu.
    vec3 hearthGlow(vec2 s) {
      vec2 c = (s - vec2(0.0, 0.25)) * vec2(1.0, 1.15);
      float lv = min(uLevel, 1.3);
      vec3 col = vec3(0.30, 0.10, 0.04) * (0.30 + 0.70 * exp(-dot(c, c) * 5.0)) * uGlow * (0.25 + 0.75 * lv);
      return col + vec3(1.7, 0.72, 0.16) * exp(-dot(c, c) * 30.0) * uGlow * lv;
    }
    void main() {
      vec3 pos = vWorld;
      vec3 rd = normalize(pos - cameraPosition);
      vec3 warm = vec3(1.0, 0.40, 0.11) * uGlow * min(uLevel, 1.3) * uOn;
      vec3 ember = vec3(1.0, 0.43, 0.11);
      vec3 cool = vec3(0.60, 0.75, 1.0);
      vec3 O = vec3(0.0, uThick, 0.0);

      float board = pos.x / 0.46 + 0.37;
      float id = floor(board), fx = fract(board);
      float grain = fbm(vec2(pos.x * 30.0 + id * 7.3, pos.z * 2.4 + id * 3.1));
      float veins = fbm(vec2(pos.x * 9.0 + id * 2.9 + 0.35 * sin(pos.z * 1.7 + id), pos.z * 0.9));
      vec3 wood = mix(vec3(0.17, 0.085, 0.042), vec3(0.34, 0.185, 0.090), 0.55 * grain + 0.45 * veins) * (0.80 + 0.22 * hash11(id + 3.0));
      wood *= mix(0.40, 1.0, smoothstep(0.0, 0.014, min(fx, 1.0 - fx) * 0.46));

      float foot = plate(vec2(pos.x, pos.z), vec2(0.5, 0.5 * uHalf), 0.085);
      float ao = 0.20 + 0.80 * smoothstep(0.0, 0.17, foot);
      vec3 L = uFire - pos;
      float d2 = dot(L, L);
      vec3 l = L / sqrt(d2);
      vec3 light = warm * 1.25 * max(l.y, 0.0) * max(dot(uHN, -l), 0.0) / (d2 + 0.05);
      light += cool * 0.014;
      light += ember * uSeam * 0.34 * exp(-max(foot, 0.0) * 8.5) * smoothstep(-0.02, 0.22, pos.z);
      vec3 col = wood * light * ao;

      vec3 r = vec3(rd.x, -rd.y, rd.z);
      float den = dot(r, uHN);
      if (den < -0.001) {
        float tr = dot(O - pos, uHN) / den;
        vec3 h = pos + r * tr - O;
        vec2 hs = vec2(h.x, dot(h, uHV));
        float blur = 0.03 + 0.11 * tr;
        float fres = 0.05 + 0.50 * pow(1.0 - max(-rd.y, 0.0), 3.0);
        col += hearthGlow(hs / uHalf * 0.70) * uOn * fres * (0.55 + 0.45 * grain) * ao
             * smoothstep(blur, -blur, plate(hs, vec2(0.48, 0.5 * uHalf - 0.01), 0.07)) * step(0.0, tr);
      }

      // Comme le dessin de l'app : plus sombre vers les coins, les clairs qui s'arrondissent, et un grain très fin.
      vec2 v = gl_FragCoord.xy / uRes - 0.5;
      col *= 1.0 - 0.42 * dot(v, v) * 1.6;
      col *= 1.65;
      col = col * (1.0 + col * 0.18) / (1.0 + col);
      col = pow(max(col, 0.0), vec3(1.0 / 2.2));
      col += (hash21(gl_FragCoord.xy + fract(uTime) * 61.0) - 0.5) / 255.0;
      gl_FragColor = vec4(col, 1.0);
    }`,
};

// Les étincelles : des points de lumière qui sortent de l'écran et montent dans la pièce.
const SPARKS = {
  vertex: /* glsl */`
    attribute float aSize;
    attribute vec4 aTint;
    varying vec4 vTint;
    uniform float uPixels;
    void main() {
      vTint = aTint;
      vec4 mv = viewMatrix * vec4(position, 1.0);
      gl_Position = projectionMatrix * mv;
      gl_PointSize = aSize * uPixels / -mv.z;
    }`,
  fragment: /* glsl */`
    varying vec4 vTint;
    void main() {
      float d = length(gl_PointCoord - 0.5) * 2.0;
      float glow = 1.6 * exp(-d * d * 30.0) + 0.22 * exp(-d * 5.0);
      gl_FragColor = vec4(vTint.rgb * vTint.a * glow * smoothstep(1.0, 0.7, d), 1.0);
    }`,
};

// Par-dessus tout : quelques braises floues, tout près de l'œil, qui montent lentement et glissent le plus quand
// le téléphone tourne.
const BOKEH = {
  vertex: /* glsl */`void main() { gl_Position = vec4(position.xy, 0.0, 1.0); }`,
  fragment: /* glsl */`
    uniform vec2 uRes, uTilt;
    uniform float uTime, uOn, uUnit;
    float hash11(float p) { p = fract(p * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); }
    void main() {
      vec2 p = gl_FragCoord.xy;
      vec3 col = vec3(0.0);
      for (int i = 0; i < 5; i++) {
        float fi = float(i);
        float period = 19.0 + 9.0 * hash11(fi * 2.3 + 5.0);
        float life = fract(uTime / period + hash11(fi * 8.1));
        vec2 base = vec2(hash11(fi * 3.7 + 1.0) - 0.5, life * 1.5 - 0.75);
        base.x += 0.06 * sin(life * 9.0 + fi * 2.0);
        vec2 c = 0.5 * uRes + base * uRes - uTilt * (26.0 + 14.0 * fi) * uUnit / 360.0;
        float radius = (15.0 + 15.0 * hash11(fi * 6.1)) * uUnit / 360.0;
        float disc = smoothstep(radius, radius * 0.72, length(p - c));
        col += vec3(1.0, 0.43, 0.11) * 0.050 * disc * sin(life * 3.14159) * (0.5 + 0.5 * uOn);
      }
      gl_FragColor = vec4(col, 1.0);
    }`,
};

/// Une tache de lumière ronde, pour les halos.
function halo(stops) {
  const canvas = document.createElement('canvas');
  canvas.width = canvas.height = 128;
  const g = canvas.getContext('2d');
  const gradient = g.createRadialGradient(64, 64, 0, 64, 64, 64);
  for (const [at, alpha] of stops) gradient.addColorStop(at, `rgba(255,255,255,${alpha})`);
  g.fillStyle = gradient;
  g.fillRect(0, 0, 128, 128);
  return new THREE.CanvasTexture(canvas);
}

/// L'écran extérieur du petit Duo, quand il est fermé : noir, avec une braise au milieu. Ronde, pour n'avoir pas de sens.
function emberScreen() {
  const canvas = document.createElement('canvas');
  canvas.width = canvas.height = 256;
  const g = canvas.getContext('2d');
  g.fillStyle = '#050302';
  g.fillRect(0, 0, 256, 256);
  const gradient = g.createRadialGradient(128, 128, 0, 128, 128, 96);
  gradient.addColorStop(0, 'rgba(255,170,90,0.95)');
  gradient.addColorStop(0.12, 'rgba(255,120,40,0.55)');
  gradient.addColorStop(0.45, 'rgba(255,90,20,0.12)');
  gradient.addColorStop(1, 'rgba(255,90,20,0)');
  g.fillStyle = gradient;
  g.fillRect(0, 0, 256, 256);
  const texture = new THREE.CanvasTexture(canvas);
  texture.colorSpace = THREE.SRGBColorSpace;
  return texture;
}

const cover = {
  state: 'idle',     // idle, loading, ready, failed
  error: null,

  /// Charge le modèle et monte la scène. Sans effet si c'est déjà fait ou en cours.
  start(room) {
    if (this.state !== 'idle') return;
    this.state = 'loading';
    this.build(room).then(() => { this.state = 'ready'; }, (e) => { this.error = String(e); this.state = 'failed'; });
    // Le chargement ne doit pas pouvoir durer : passé six secondes, le petit Duo dessiné prend la place.
    setTimeout(() => { if (this.state === 'loading') { this.error = 'trop long'; this.state = 'failed'; } }, 6000);
  },

  async build(room) {
    const canvas = document.getElementById('duo');
    const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: false, powerPreference: 'high-performance' });
    renderer.setClearColor(0x000000, 1);
    renderer.outputColorSpace = THREE.SRGBColorSpace;
    renderer.toneMapping = THREE.NoToneMapping;
    renderer.autoClear = false;
    const scene = new THREE.Scene();
    const pmrem = new THREE.PMREMGenerator(renderer);
    scene.environment = pmrem.fromScene(new RoomEnvironment(), 0.04).texture;
    scene.environmentIntensity = 0.10;
    const camera = new THREE.PerspectiveCamera(30, 1, 0.2, 40);

    // Le modèle, tel qu'il est dans duo.js.
    const raw = atob(window.DUO_MODEL);
    const bytes = new Uint8Array(raw.length);
    for (let i = 0; i < raw.length; i++) bytes[i] = raw.charCodeAt(i);
    // Ses textures se lisent de deux façons, selon le navigateur : par des balises d'image, ou par createImageBitmap.
    // On essaie la première (la plus sûre dans une page lue depuis un fichier), puis l'autre.
    const parse = (bitmaps) => {
      const native = window.createImageBitmap;
      if (!bitmaps) window.createImageBitmap = undefined;
      try { return new GLTFLoader().parseAsync(bytes.buffer.slice(0), ''); } finally { window.createImageBitmap = native; }
    };
    const within = (promise, ms) => Promise.race([promise, new Promise((_, no) => setTimeout(() => no(new Error('trop long')), ms))]);
    // Une texture qui ne se lit pas ne fait pas échouer le chargement : on regarde donc si la coque a bien la sienne.
    const textured = (g) => {
      let ok = false;
      g.scene.traverse((o) => { if (o.isMesh && o.material && o.material.map && o.material.map.image) ok = true; });
      return ok;
    };
    let gltf = null;
    for (const bitmaps of [false, true]) {
      try {
        const loaded = await within(parse(bitmaps), 2500);
        if (!gltf || textured(loaded)) { gltf = loaded; this.how = textured(loaded) ? (bitmaps ? 'bitmaps' : 'images') : 'sans textures'; }
        if (textured(loaded)) break;
      } catch (e) { this.error = String(e); }
    }
    if (!gltf) throw new Error(this.error || 'modèle illisible');
    this.error = null;
    const model = gltf.scene;
    const holder = new THREE.Group();
    holder.matrixAutoUpdate = false;
    holder.add(model);
    scene.add(holder);

    // L'écran intérieur montre le dessin de l'app. Sur le modèle, son image est couchée (la charnière la coupe de
    // haut en bas) : on tourne la nôtre d'un quart de tour, le mur sur le volet qui se lève, le sol sur l'autre.
    const picture = new THREE.CanvasTexture(room);
    picture.colorSpace = THREE.SRGBColorSpace;
    picture.flipY = false;
    picture.anisotropy = Math.min(8, renderer.capabilities.getMaxAnisotropy());
    picture.matrixAutoUpdate = false;
    picture.matrix.set(0, -1, 1, 1, 0, 0, 0, 0, 1);
    const inner = new THREE.MeshBasicMaterial({ map: picture, toneMapped: false });
    const outer = new THREE.MeshBasicMaterial({ map: emberScreen(), toneMapped: false });
    model.traverse((o) => {
      o.frustumCulled = false;
      if (!o.isMesh) return;
      if (o.name === 'screen_lg') o.material = inner;
      else if (o.name === 'screen_xm') o.material = outer;
      else if (o.name.includes('glass')) { o.material.transparent = true; o.material.depthWrite = false; o.material.opacity = 0.14; }
    });

    // Le pli : on rejoue l'animation du modèle (à plat, puis fermé) à l'instant qui donne l'angle voulu.
    const mixer = new THREE.AnimationMixer(model);
    mixer.clipAction(gltf.animations[0]).play();
    const left = model.getObjectByName('Bone_L'), right = model.getObjectByName('Bone_R');
    if (!left || !right) throw new Error('modèle : os introuvables');
    const pose = (t) => { mixer.setTime(t); holder.matrix.identity(); holder.updateMatrixWorld(true); };
    pose(0);
    const restL = left.quaternion.clone(), restR = right.quaternion.clone();
    // L'angle entre les deux volets : 180 à plat, 0 fermé. Chaque volet tourne de son côté.
    const turned = () => 180 - THREE.MathUtils.radToDeg(left.quaternion.angleTo(restL) + right.quaternion.angleTo(restR));
    pose(0);
    const flat = right.matrixWorld.clone();
    const table = [];
    for (let i = 0; i <= 96; i++) { const t = 2.2 * i / 96; pose(t); table.push([turned(), t]); }
    const timeFor = (angle) => {
      for (let i = 1; i < table.length; i++) {
        const [a0, t0] = table[i - 1], [a1, t1] = table[i];
        if ((a0 - angle) * (a1 - angle) <= 0 && a0 !== a1) return mix(t0, t1, (angle - a0) / (a1 - a0));
      }
      return angle > 90 ? table[0][1] : table[table.length - 1][1];
    };
    // Le volet de droite du modèle reste couché sur la table : sa charnière le long de X, son écran vers le haut,
    // son bord libre vers nous. L'autre volet se lève.
    const lay = new THREE.Matrix4().makeBasis(new THREE.Vector3(0, 0, 1), new THREE.Vector3(1, 0, 0), new THREE.Vector3(0, 1, 0))
      .scale(new THREE.Vector3(SCALE, SCALE, SCALE))
      .multiply(new THREE.Matrix4().makeTranslation(0, -MODEL.middle, -MODEL.back));
    const fold = (angle) => {
      pose(timeFor(angle));
      holder.matrix.copy(lay).multiply(flat).multiply(right.matrixWorld.clone().invert());
      holder.updateMatrixWorld(true);
    };

    // La table.
    const tableMaterial = new THREE.ShaderMaterial({
      vertexShader: TABLE.vertex, fragmentShader: TABLE.fragment,
      uniforms: { uRes: { value: new THREE.Vector2(1, 1) }, uTime: { value: 0 }, uGlow: { value: 1 }, uLevel: { value: 1 },
                  uOn: { value: 0 }, uSeam: { value: 0 }, uThick: { value: THICK }, uHalf: { value: HALF },
                  uHV: { value: new THREE.Vector3(0, 1, 0) }, uHN: { value: new THREE.Vector3(0, 0, 1) }, uFire: { value: new THREE.Vector3() } },
    });
    const ground = new THREE.Mesh(new THREE.PlaneGeometry(60, 60), tableMaterial);
    ground.rotation.x = -Math.PI / 2;
    ground.frustumCulled = false;
    scene.add(ground);

    // Les lumières sur le téléphone : un peu de nuit froide par-derrière pour ses arêtes, et le feu.
    const rim = new THREE.DirectionalLight(0x9cc0ff, 0.55);
    rim.position.set(-0.55, 0.70, -0.46);
    scene.add(rim);
    scene.add(new THREE.HemisphereLight(0x6f86b0, 0x1a0d06, 0.10));
    const fire = new THREE.PointLight(0xff6a1c, 0, 0, 2);
    scene.add(fire);

    // Le halo du feu autour du petit écran, et le trait de lumière du Duo fermé.
    const sprite = (map, color) => new THREE.Sprite(new THREE.SpriteMaterial({
      map, color, blending: THREE.AdditiveBlending, depthWrite: false, depthTest: false, transparent: true, toneMapped: false }));
    const soft = halo([[0, 1], [0.25, 0.42], [0.6, 0.08], [1, 0]]);
    const haze = sprite(soft, 0xff5c17);
    const seamGlow = sprite(soft, 0xff6e1c);
    // Le trait lui-même court le long du bord libre, entre les deux volets : il s'éteint vers les coins.
    const seamLine = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), new THREE.MeshBasicMaterial({
      map: halo([[0, 1], [0.55, 0.75], [0.85, 0.2], [1, 0]]), color: 0xffa050, blending: THREE.AdditiveBlending,
      depthWrite: false, transparent: true, toneMapped: false, side: THREE.DoubleSide }));
    seamLine.frustumCulled = false;
    scene.add(haze, seamGlow, seamLine);

    // Les étincelles.
    const COUNT = 12;
    const sparkGeometry = new THREE.BufferGeometry();
    sparkGeometry.setAttribute('position', new THREE.BufferAttribute(new Float32Array(COUNT * 3), 3));
    sparkGeometry.setAttribute('aSize', new THREE.BufferAttribute(new Float32Array(COUNT), 1));
    sparkGeometry.setAttribute('aTint', new THREE.BufferAttribute(new Float32Array(COUNT * 4), 4));
    const sparkMaterial = new THREE.ShaderMaterial({
      vertexShader: SPARKS.vertex, fragmentShader: SPARKS.fragment, uniforms: { uPixels: { value: 1 } },
      blending: THREE.AdditiveBlending, depthWrite: false, transparent: true });
    const sparks = new THREE.Points(sparkGeometry, sparkMaterial);
    sparks.frustumCulled = false;
    scene.add(sparks);

    // Les braises floues, par-dessus.
    const overlay = new THREE.Scene();
    const bokehMaterial = new THREE.ShaderMaterial({
      vertexShader: BOKEH.vertex, fragmentShader: BOKEH.fragment,
      uniforms: { uRes: { value: new THREE.Vector2(1, 1) }, uTilt: { value: new THREE.Vector2() }, uTime: { value: 0 }, uOn: { value: 0 }, uUnit: { value: 360 } },
      blending: THREE.AdditiveBlending, depthWrite: false, depthTest: false, transparent: true });
    const quad = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), bokehMaterial);
    quad.frustumCulled = false;
    overlay.add(quad);
    const flatCamera = new THREE.Camera();

    Object.assign(this, { canvas, renderer, scene, camera, overlay, flatCamera, picture, inner, outer, fold, tableMaterial,
                          fire, haze, seamGlow, seamLine, sparks, sparkMaterial, bokehMaterial, count: COUNT });
    // Une première image, pour que les programmes soient prêts avant qu'on la montre.
    fold(OPEN);
    renderer.compile(scene, camera);
  },

  /// La pose à cet instant. `f` : time (l'horloge de la scène), coverT (depuis l'apparition de l'écran), tilt [x, y],
  /// burst (secondes depuis le dernier coup de tisonnier, -1 sinon), width et height en points, scale (pixels par point).
  /// Pour les visuels de la fiche seulement : stage [centre x, centre y depuis le bas, taille (en largeurs d'image),
  /// azimut, hauteur] place le Duo où l'on veut, et fire fixe la force du feu.
  frame(f) {
    const W = Math.max(1, Math.round(f.width * f.scale)), H = Math.max(1, Math.round(f.height * f.scale));
    const wide = W > H;
    const stage = f.stage || null;
    const S = stage ? stage[2] * W : wide ? Math.min(0.46 * W, 0.86 * H) : Math.min(0.92 * W, 0.50 * H);
    const centre = stage ? [stage[0] * W, stage[1] * H] : wide ? [0.27 * W, 0.47 * H] : [0.5 * W, 0.672 * H];     // depuis le bas de l'écran

    const u = f.coverT % PERIOD;
    const a = smooth(1.4, 4.4, u) * (1 - smooth(14.0, 16.2, u));
    const settle = u > 4.4 && u < 14.0 ? 1.7 * Math.sin((u - 4.4) * 7.0) * Math.exp(-(u - 4.4) * 2.2) : 0;
    const angle = OPEN * a + settle;
    const theta = THREE.MathUtils.degToRad(angle);
    const on = smooth(0.03, 0.30, a);
    const burst = f.burst >= 0 ? Math.exp(-f.burst * 1.2) : 0;
    const level = (stage && f.fire !== undefined ? f.fire : 0.04 + 0.96 * smooth(0.30, 1.0, a)) * (1 + 0.40 * burst);
    const shown = level * (0.94 + 0.12 * noise1(f.time * 0.35));
    const glow = flicker(f.time) * (1 + 0.25 * burst);
    const seam = (1 - smooth(0.0, 0.14, a)) * (0.62 + 0.38 * Math.sin(f.time * 1.1));

    // La caméra : devant, au-dessus, un peu de côté ; elle s'approche quand le Duo s'ouvre, et le gyroscope la tourne.
    const tx = clamp(f.tilt[0], -1, 1), ty = clamp(f.tilt[1], -1, 1);
    const az = stage && stage.length > 3 ? stage[3] : 0.40 + 0.09 * Math.sin(f.coverT * 0.23) + tx * 0.30;
    const el = stage && stage.length > 4 ? stage[4] : mix(0.66, 0.50, a) + 0.02 * Math.sin(f.coverT * 0.31 + 1.0) + ty * 0.16;
    const target = new THREE.Vector3(0, mix(0.05, 0.24, a), mix(0.36, 0.24, a));
    const distance = mix(3.55, 3.25, a);
    const { camera } = this;
    camera.position.set(Math.sin(az) * Math.cos(el), Math.sin(el), Math.cos(az) * Math.cos(el)).multiplyScalar(distance).add(target);
    camera.lookAt(target);
    camera.fov = THREE.MathUtils.radToDeg(2 * Math.atan(H / (2 * FOCAL * S)));
    camera.aspect = W / H;
    camera.setViewOffset(W, H, 0.5 * W - centre[0], centre[1] - 0.5 * H, W, H);
    camera.updateProjectionMatrix();

    this.fold(clamp(angle, 0.6, 179));

    // Le volet levé : la direction qui le longe depuis la charnière, et celle où regarde son écran.
    const hv = new THREE.Vector3(0, Math.sin(theta), Math.cos(theta));
    const hn = new THREE.Vector3(0, -Math.cos(theta), Math.sin(theta));
    const hinge = new THREE.Vector3(0, THICK, 0);
    const fireAt = hinge.clone().addScaledVector(hv, 0.27).addScaledVector(hn, 0.06);
    const lv = Math.min(shown, 1.3);

    const t = this.tableMaterial.uniforms;
    t.uRes.value.set(W, H); t.uTime.value = f.time; t.uGlow.value = glow; t.uLevel.value = shown; t.uOn.value = on; t.uSeam.value = seam;
    t.uHV.value.copy(hv); t.uHN.value.copy(hn); t.uFire.value.copy(fireAt);

    // Avant que le feu prenne, la pièce est dans la pénombre.
    this.inner.color.setScalar(on * (stage ? 1 : 0.40 + 0.60 * smooth(0.05, 0.60, level)));
    this.outer.color.setScalar(0.35 + 0.65 * seam);
    this.fire.position.copy(fireAt).addScaledVector(hn, 0.10);
    this.fire.intensity = 1.5 * glow * lv * on;

    this.haze.position.copy(fireAt);
    this.haze.scale.setScalar(1.9);
    this.haze.material.opacity = 0.34 * glow * lv * on;
    this.seamGlow.position.set(0, THICK, HALF);
    this.seamGlow.scale.set(1.9, 0.62, 1);
    this.seamGlow.material.opacity = 0.50 * seam;
    this.seamLine.position.set(0, THICK * 1.02, HALF * 0.992);
    this.seamLine.scale.set(0.93, 0.026, 1);
    this.seamLine.material.opacity = 0.95 * seam;
    this.seamLine.visible = seam > 0.002;

    // Les étincelles : cinq montent tout le temps, sept ne partent que lorsqu'on attise le feu.
    const alive = smooth(0.55, 1.0, a);
    const position = this.sparks.geometry.attributes.position, size = this.sparks.geometry.attributes.aSize, tint = this.sparks.geometry.attributes.aTint;
    for (let i = 0; i < this.count; i++) {
      const poked = i >= 5;
      const period = 2.8 + 2.6 * hash11(i * 7.31 + 1.7);
      const turnAt = f.time / period + hash11(i * 3.17);
      const age = poked ? clamp(f.burst / (1.3 + 0.9 * hash11(i * 5.3)), 0, 1) : fract(turnAt);
      const cycle = poked ? 0 : Math.floor(turnAt);
      const r1 = hash11(i * 12.9 + cycle * 3.1), r2 = hash11(i * 4.7 + cycle * 9.7 + 2.0);
      const seconds = age * (poked ? 2.2 : period);
      const p = hinge.clone().addScaledVector(hv, 0.20 + 0.10 * r2).addScaledVector(hn, 0.05 + (0.20 + 0.35 * r2) * age);
      p.x += (r1 - 0.5) * 0.30 + 0.05 * Math.sin(seconds * 2.3 + i * 1.9) + (poked ? (r1 - 0.5) * 0.25 * age : 0);
      p.y += seconds * (0.20 + 0.16 * r1) * (1 - 0.35 * age) * (poked ? 1.7 : 1);
      p.z += 0.04 * Math.sin(seconds * 1.7 + i);
      const fade = smooth(0, 0.07, age) * Math.pow(1 - age, 1.4) * alive * clamp(level * 2.5, 0.2, 1) * (poked ? (f.burst >= 0 ? 1 : 0) : 1);
      position.setXYZ(i, p.x, p.y, p.z);
      size.setX(i, (0.0075 + 0.0065 * r2) * 5.0);
      tint.setXYZW(i, 1.0, mix(0.62, 0.30, age), mix(0.22, 0.06, age), fade);
    }
    position.needsUpdate = size.needsUpdate = tint.needsUpdate = true;
    this.sparkMaterial.uniforms.uPixels.value = FOCAL * S;

    const b = this.bokehMaterial.uniforms;
    b.uRes.value.set(W, H); b.uTilt.value.set(tx, ty); b.uTime.value = f.time; b.uOn.value = on; b.uUnit.value = S;

    this.size = [W, H];
    // Le petit écran mesure à peu près 0,65 S de large sur l'image : la pièce est dessinée un peu plus fin, pas plus.
    const across = clamp(Math.round(0.80 * S), 360, stage ? 1500 : 800);
    return {
      size: [across, Math.round(across * 2 * HALF)],
      level,
      // Le petit foyer est un vrai creux, lui aussi : on le voit depuis là où se tient la caméra.
      eye: [clamp(1.40 * Math.tan(az), -0.80, 0.80) / 0.62, (el - 0.50) * 0.5 / 0.20],
      open: a,
    };
  },

  /// Dessine la scène. La pièce vient d'être dessinée sur son canevas : l'écran du petit Duo la reprend.
  render() {
    const { renderer, canvas } = this;
    const [W, H] = this.size;
    if (canvas.width !== W || canvas.height !== H) renderer.setSize(W, H, false);
    this.picture.needsUpdate = true;
    renderer.clear();
    renderer.render(this.scene, this.camera);
    renderer.render(this.overlay, this.flatCamera);
  },
};

window.duoCover = cover;
