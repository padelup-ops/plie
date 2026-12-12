// Foldpad : la scène des appareils du site.
//
// Un iPad et un iPhone debout, dessinés par le code (aucun modèle acheté n'est publié ici). Chacun porte la
// démonstration du site (demo.js, sans son téléphone) : la page en haut de l'écran, le pavé de Foldpad en bas, et
// les gestes qui se jouent tout seuls, décalés d'un appareil à l'autre.
// Tout est en mètres, d'après les cotes publiées par Apple :
//   - iPhone : 71,6 × 147,6 × 7,8 mm, écran de 390 × 844 points ;
//   - iPad   : 178,5 × 247,6 × 6,1 mm, écran de 820 × 1180 points.
// Sur ces deux écrans, Foldpad met le pavé sur la moitié du bas, comme dans l'extension : la démonstration y pose
// deux moitiés de même taille, la page au-dessus, le pavé au-dessous, sous la barre d'état.
import * as THREE from './three.module.js';
import { createDemo } from './demo.js';

export const MODELS = {
  // w, h, d : le boîtier ; r : son coin ; sx, sy : les bords autour de l'écran ; sr : le coin de l'écran ;
  // pt : l'écran en points ; bar : la barre d'état ; half : la taille de chaque moitié dessinée par la démonstration.
  phone: { w: 0.0716, h: 0.1476, d: 0.0078, r: 0.0118, sx: 0.0035, sy: 0.0039, sr: 0.0088, pt: [390, 844], bar: 47, half: [390, 398], home: 134, metal: 0xbdbab2, rough: 0.3 },
  pad: { w: 0.1785, h: 0.2476, d: 0.0061, r: 0.0172, sx: 0.01035, sy: 0.01025, sr: 0.0068, pt: [820, 1180], bar: 24, half: [670, 472], home: 300, metal: 0xa7a8a6, rough: 0.42 },
};
const PAPER = '#F3F0E8', INK = '#15140F';
const UI = '-apple-system, BlinkMacSystemFont, "SF Pro Text", "Instrument Sans", system-ui, sans-serif';

function canvasTexture(w, h, draw) {
  const c = document.createElement('canvas'); c.width = w; c.height = h;
  draw(c.getContext('2d'), w, h);
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

/** Un rectangle aux coins arrondis, centré ; les coins en courbes douces, comme ceux des appareils d'Apple. */
function rounded(w, h, r) {
  const s = new THREE.Shape(), x = w / 2, y = h / 2;
  s.moveTo(-x + r, -y); s.lineTo(x - r, -y); s.bezierCurveTo(x - r * 0.35, -y, x, -y + r * 0.35, x, -y + r);
  s.lineTo(x, y - r); s.bezierCurveTo(x, y - r * 0.35, x - r * 0.35, y, x - r, y);
  s.lineTo(-x + r, y); s.bezierCurveTo(-x + r * 0.35, y, -x, y - r * 0.35, -x, y - r);
  s.lineTo(-x, -y + r); s.bezierCurveTo(-x, -y + r * 0.35, -x + r * 0.35, -y, -x + r, -y);
  return s;
}

/** Une forme plate dont les coordonnées de texture vont de 0 à 1 sur toute sa largeur et toute sa hauteur. */
function flat(w, h, r) {
  const g = new THREE.ShapeGeometry(rounded(w, h, r), 24), at = g.attributes.position, uv = g.attributes.uv;
  for (let i = 0; i < at.count; i++) uv.setXY(i, at.getX(i) / w + 0.5, at.getY(i) / h + 0.5);
  return g;
}

// ------------------------------------------------------------------ la barre d'état
function signal(g, x, y, k) { [4, 6, 8.4, 10.8].forEach((h, i) => { g.beginPath(); g.roundRect(x + i * 4.6 * k, y - h * k, 3 * k, h * k, 0.9 * k); g.fill(); }); }
function wifi(g, x, y, k) {
  g.lineCap = 'round'; g.lineWidth = 2.1 * k;
  for (const r of [3.6, 7.1]) { g.beginPath(); g.arc(x, y, r * k, -Math.PI * 0.76, -Math.PI * 0.24); g.stroke(); }
  g.beginPath(); g.moveTo(x, y + 0.4 * k); g.arc(x, y + 0.4 * k, 1.9 * k, -Math.PI * 0.76, -Math.PI * 0.24); g.closePath(); g.fill();
  g.beginPath(); g.arc(x, y, 10.6 * k, -Math.PI * 0.76, -Math.PI * 0.24); g.stroke();
}
function battery(g, x, y, k) {
  g.save(); g.globalAlpha = 0.38; g.lineWidth = 1 * k; g.beginPath(); g.roundRect(x, y - 11.5 * k, 24.5 * k, 11.5 * k, 3.6 * k); g.stroke();
  g.beginPath(); g.roundRect(x + 25.6 * k, y - 7.6 * k, 1.6 * k, 4 * k, 0.8 * k); g.fill(); g.restore();
  g.beginPath(); g.roundRect(x + 2 * k, y - 9.5 * k, 20.5 * k, 7.5 * k, 2 * k); g.fill();
}
function statusBar(kind, m) {
  const w = m.pt[0], h = m.bar, S = 3;
  return canvasTexture(w * S, h * S, g => {
    g.scale(S, S); g.fillStyle = PAPER; g.fillRect(0, 0, w, h); g.fillStyle = g.strokeStyle = INK;
    if (kind === 'phone') {
      g.font = `600 16.5px ${UI}`; g.textAlign = 'center'; g.fillText('9:41', 66, 31.5);
      signal(g, 284, 31, 1); wifi(g, 316.5, 31, 1); battery(g, 330, 31, 1);
      // La découpe de l'appareil photo, en haut au milieu.
      g.fillStyle = '#000'; g.beginPath(); g.roundRect(w / 2 - 62, 11, 124, 35.5, 17.75); g.fill();
    } else {
      g.font = `600 12px ${UI}`; g.textAlign = 'left'; g.fillText('9:41', 22, 17);
      wifi(g, w - 60, 17.5, 0.78); battery(g, w - 48, 17.5, 0.78);
    }
  });
}

// ------------------------------------------------------------------ un appareil
export function buildDevice(kind, demo, env) {
  const m = MODELS[kind], device = new THREE.Group();
  const metal = new THREE.MeshStandardMaterial({ color: m.metal, metalness: 0.9, roughness: m.rough, envMapIntensity: 1.4 });
  const glass = new THREE.MeshStandardMaterial({ color: 0x050608, metalness: 0.35, roughness: 0.14, envMapIntensity: 1.1 });
  // Le boîtier : la vitre devant et derrière, le cadre de métal autour, arrondi.
  const bev = Math.min(0.0011, m.d * 0.16), depth = m.d - 2 * bev;
  const slab = new THREE.ExtrudeGeometry(rounded(m.w - 2 * bev, m.h - 2 * bev, m.r - bev), { depth, bevelEnabled: true, bevelThickness: bev, bevelSize: bev, bevelSegments: 5, curveSegments: 28 });
  const body = new THREE.Mesh(slab, [glass, metal]); body.position.z = -depth / 2; device.add(body);
  const front = m.d / 2;

  // L'écran : la barre d'état, puis la page, puis le pavé, lus dans trois images.
  const sw = m.w - 2 * m.sx, sh = m.h - 2 * m.sy, perPoint = sw / m.pt[0];
  const scale = m.pt[0] / m.half[0], top = m.bar / m.pt[1], half = m.half[1] * scale / m.pt[1];
  const screen = new THREE.Mesh(flat(sw, sh, m.sr), new THREE.ShaderMaterial({
    uniforms: { status: { value: statusBar(kind, m) }, page: { value: demo.textures.page }, pad: { value: demo.textures.pad }, top: { value: top }, span: { value: half } },
    vertexShader: 'varying vec2 vUv;\nvoid main() { vUv = uv; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }',
    fragmentShader: `uniform sampler2D status, page, pad;
uniform float top, span;
varying vec2 vUv;
void main() {
  float y = 1.0 - vUv.y;
  vec4 a = texture2D(status, vec2(vUv.x, 1.0 - clamp(y / top, 0.0, 1.0)));
  vec4 b = texture2D(page, vec2(vUv.x, 1.0 - clamp((y - top) / span, 0.0, 1.0)));
  vec4 c = texture2D(pad, vec2(vUv.x, 1.0 - clamp((y - top - span) / span, 0.0, 1.0)));
  gl_FragColor = vec4(y < top ? a.rgb : (y < top + span ? b.rgb : c.rgb), 1.0);
  #include <colorspace_fragment>
}`,
  }));
  screen.position.z = front + 0.00004; device.add(screen);

  // La barre du bas de l'écran, sur le pavé.
  const homeBar = new THREE.Mesh(flat(m.home * perPoint, 5 * perPoint, 2.5 * perPoint), new THREE.MeshBasicMaterial({ color: 0x15140f, transparent: true, opacity: 0.82, toneMapped: false }));
  homeBar.position.set(0, -sh / 2 + 10.5 * perPoint, front + 0.00008); device.add(homeBar);

  // Le reflet de la vitre, à peine.
  const sheen = new THREE.Mesh(flat(m.w - 0.0006, m.h - 0.0006, m.r - 0.0003), new THREE.MeshStandardMaterial({ color: 0xffffff, transparent: true, opacity: 0.05, roughness: 0.05, metalness: 0, depthWrite: false, envMap: env }));
  sheen.position.z = front + 0.00014; sheen.renderOrder = 3; device.add(sheen);

  // Les boutons, sur les côtés.
  const button = (x, y, z, w, h, d) => { const b = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), metal); b.position.set(x, y, z); device.add(b); };
  if (kind === 'phone') {
    const side = m.w / 2 + 0.00035, y0 = m.h / 2;
    button(-side, y0 - 0.0285, 0, 0.0009, 0.0052, 0.0026);   // le bouton Action
    button(-side, y0 - 0.0405, 0, 0.0009, 0.0092, 0.0026);   // le volume
    button(-side, y0 - 0.0525, 0, 0.0009, 0.0092, 0.0026);
    button(side, y0 - 0.044, 0, 0.0009, 0.0158, 0.0026);     // le bouton latéral
  } else {
    const y0 = m.h / 2 + 0.00035;
    button(m.w / 2 - 0.026, y0, 0, 0.0185, 0.0009, 0.0024);  // le bouton du haut
    button(m.w / 2 - 0.058, y0, 0, 0.012, 0.0009, 0.0024);   // le volume
    button(m.w / 2 - 0.073, y0, 0, 0.012, 0.0009, 0.0024);
    // L'appareil photo de face, dans le bord long (l'iPad est tenu en portrait).
    const lens = new THREE.Mesh(new THREE.CircleGeometry(0.0013, 24), new THREE.MeshBasicMaterial({ color: 0x101114 }));
    lens.position.set(m.w / 2 - m.sx / 2, 0, front + 0.00006); device.add(lens);
  }
  return device;
}

/** Une tache douce, pour la lumière au sol et l'ombre des appareils. */
function blob(color, alpha) {
  return canvasTexture(256, 256, (g, w, h) => {
    const k = g.createRadialGradient(w / 2, h / 2, 0, w / 2, h / 2, w / 2);
    k.addColorStop(0, `rgba(${color},${alpha})`); k.addColorStop(0.55, `rgba(${color},${alpha * 0.42})`); k.addColorStop(1, `rgba(${color},0)`);
    g.fillStyle = k; g.fillRect(0, 0, w, h);
  });
}

// ------------------------------------------------------------------ la scène
export function createDevices(canvas, options = {}) {
  const calm = options.still || matchMedia('(prefers-reduced-motion: reduce)').matches;
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true, powerPreference: 'high-performance' });
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  renderer.toneMapping = THREE.ACESFilmicToneMapping; renderer.toneMappingExposure = 1.05;
  renderer.setClearColor(0x000000, 0);

  // Les deux démonstrations, sans téléphone : elles ne dessinent que leurs moitiés d'écran. L'iPad commence plus
  // tard et par un autre geste, pour que les deux appareils ne fassent pas la même chose en même temps.
  const demo = (size, turn, delay) => createDemo(canvas, { page: options.page, hints: options.hints, headless: true, size, turn, delay, still: calm });
  const phoneDemo = demo(MODELS.phone.half, 0, 0), padDemo = demo(MODELS.pad.half, 2, 2300);

  const scene = new THREE.Scene();
  // Le reflet du métal : le même studio que celui du téléphone, en haut de la page.
  const env = new THREE.PMREMGenerator(renderer).fromEquirectangular(canvasTexture(256, 128, (g, w, h) => {
    const k = g.createLinearGradient(0, 0, 0, h); k.addColorStop(0, '#6a6a68'); k.addColorStop(0.5, '#1c1c1b'); k.addColorStop(1, '#050505');
    g.fillStyle = k; g.fillRect(0, 0, w, h);
    for (const [x, y, r, c] of [[64, 22, 36, 'rgba(255,253,246,.95)'], [196, 30, 26, 'rgba(236,232,223,.6)'], [128, 10, 22, 'rgba(255,255,255,.8)']]) {
      const s = g.createRadialGradient(x, y, 0, x, y, r); s.addColorStop(0, c); s.addColorStop(1, 'rgba(0,0,0,0)'); g.fillStyle = s; g.fillRect(0, 0, w, h);
    }
  })).texture;
  scene.environment = env;
  const sun = new THREE.DirectionalLight(0xffffff, 1.1); sun.position.set(-0.4, 0.9, 0.6); scene.add(sun);

  const stage = new THREE.Group(); scene.add(stage);
  const pad = buildDevice('pad', padDemo, env), phone = buildDevice('phone', phoneDemo, env);
  const LIFT = 0.012;
  const place = [
    { o: pad, m: MODELS.pad, x: -0.052, z: 0, turn: 0.2, phase: 0 },
    { o: phone, m: MODELS.phone, x: 0.11, z: 0.07, turn: -0.26, phase: 1.9 },
  ];
  const floor = (w, d, x, z, texture) => {
    const f = new THREE.Mesh(new THREE.PlaneGeometry(w, d), new THREE.MeshBasicMaterial({ map: texture, transparent: true, depthWrite: false, toneMapped: false }));
    f.rotation.x = -Math.PI / 2; f.position.set(x, 0, z); f.renderOrder = -1; stage.add(f); return f;
  };
  // Une lumière au sol, puis l'ombre de chaque appareil, sous lui.
  floor(0.5, 0.2, 0.02, 0.02, blob('236,232,223', 0.11));
  const shade = blob('0,0,0', 0.9);
  for (const p of place) {
    p.o.rotation.y = p.turn; p.o.position.set(p.x, p.m.h / 2 + LIFT, p.z); stage.add(p.o);
    p.shadow = floor(p.m.w * 1.25, 0.045, p.x, p.z, shade); p.shadow.rotation.z = p.turn;
  }

  // Le cadrage : tout l'ensemble tient dans l'image, quelle que soit sa forme.
  const camera = new THREE.PerspectiveCamera(20, 1, 0.05, 5);
  const aim = new THREE.Vector3(0.025, 0.128, 0.02), DIST = 0.95, view = { a: 0, b: 0.16 }, goal = { a: 0, b: 0.16 };
  const corners = [];
  for (const p of place) for (const sx of [-1, 1]) for (const sy of [0, 1]) for (const sz of [-1, 1]) corners.push({ p, v: new THREE.Vector3(sx * p.m.w / 2, sy ? p.m.h / 2 : -p.m.h / 2 - LIFT, sz * p.m.d / 2) });
  const spot = new THREE.Vector3();
  function frameIt() {
    camera.position.set(Math.sin(view.a) * Math.cos(view.b), Math.sin(view.b), Math.cos(view.a) * Math.cos(view.b)).multiplyScalar(DIST).add(aim);
    camera.lookAt(aim); camera.updateMatrixWorld(true); stage.updateMatrixWorld(true);
    // Les bords de l'ensemble, vus d'ici (en tangentes), puis l'angle qui les fait tenir et le décalage qui le centre.
    let x0 = 1e9, x1 = -1e9, y0 = 1e9, y1 = -1e9;
    for (const c of corners) {
      spot.copy(c.v).applyMatrix4(c.p.o.matrixWorld).applyMatrix4(camera.matrixWorldInverse);
      const x = spot.x / -spot.z, y = spot.y / -spot.z;
      x0 = Math.min(x0, x); x1 = Math.max(x1, x); y0 = Math.min(y0, y); y1 = Math.max(y1, y);
    }
    const margin = options.margin || 1.08, t = Math.max((y1 - y0) / 2, (x1 - x0) / 2 / camera.aspect) * margin;
    camera.fov = 2 * Math.atan(t) * 180 / Math.PI;
    camera.setViewOffset(width, height, (x1 + x0) / 2 / (t * camera.aspect) * width / 2, -(y1 + y0) / 2 / t * height / 2, width, height);
    camera.updateProjectionMatrix();
  }

  let width = 0, height = 0;
  function resize() {
    const w = canvas.clientWidth, h = canvas.clientHeight;
    if (!w || !h || (w === width && h === height)) return;
    width = w; height = h;
    renderer.setPixelRatio(Math.min(options.ratio || window.devicePixelRatio || 1, 2)); renderer.setSize(w, h, false);
    camera.aspect = w / h; settle = 90;
  }

  // Avec la souris, l'ensemble se tourne un peu vers elle ; sinon il se balance tout seul, doucement.
  let pointer = null;
  canvas.addEventListener('pointermove', e => { if (e.pointerType !== 'mouse') return; const b = canvas.getBoundingClientRect(); pointer = { x: (e.clientX - b.left) / b.width * 2 - 1, y: (e.clientY - b.top) / b.height * 2 - 1 }; refresh(); });
  canvas.addEventListener('pointerleave', () => { pointer = null; });

  let running = false, visible = true, raf = 0, last = 0, clock = 0, settle = 90, frames = 0;
  function tick(now) {
    raf = 0;
    if (!running || !visible) return;
    const dt = Math.min(0.05, Math.max(0, (now - last) / 1000)); last = now;
    resize();
    if (!width) return;
    if (!calm) {
      clock += dt;
      if (pointer) { goal.a = pointer.x * 0.2; goal.b = 0.16 - pointer.y * 0.07; }
      else { goal.a = 0.16 * Math.sin(clock * 0.37); goal.b = 0.15 + 0.035 * Math.sin(clock * 0.29 + 0.8); }
      const k = 1 - Math.exp(-dt * (pointer ? 4 : 1.6));
      view.a += (goal.a - view.a) * k; view.b += (goal.b - view.b) * k;
      for (const p of place) { const bob = 0.0016 * Math.sin(clock * 0.8 + p.phase); p.o.position.y = p.m.h / 2 + LIFT + bob; p.shadow.material.opacity = 1 - bob * 120; }
    }
    frameIt();
    renderer.render(scene, camera);
    frames++;
    // Immobile (mouvement réduit), la scène se redessine encore un moment, le temps que les écrans soient prêts.
    if (!calm || settle-- > 0) raf = requestAnimationFrame(tick);
  }
  function refresh() { if (running && visible && !raf) { last = performance.now(); raf = requestAnimationFrame(tick); } }
  function start() { running = true; phoneDemo.start(); padDemo.start(); refresh(); }
  let inView = true;
  const wake = () => { visible = inView && !document.hidden; refresh(); };
  if ('IntersectionObserver' in window) new IntersectionObserver(e => { inView = e[e.length - 1].isIntersecting; wake(); }, { rootMargin: '120px' }).observe(canvas);
  document.addEventListener('visibilitychange', wake);
  window.addEventListener('resize', () => { settle = 90; refresh(); });
  if (document.fonts && document.fonts.ready) document.fonts.ready.then(() => { settle = 90; refresh(); });

  return {
    start, phone: phoneDemo, pad: padDemo,
    get state() { return { frames, turn: view.a, rise: view.b, phone: phoneDemo.state, pad: padDemo.state }; },
  };
}
