// POUCHPACT : essaie le shader Metal sans Mac (outil repris d'Hélium). Le bloc CORE de Shaders.metal est traduit en GLSL
// et rendu dans Chromium.
//   node pouchpact/tools/apercu.mjs <scène.json> <sortie.png>
// `clear: true` dans la scène : fond transparent.
// Une scène : {w, h, scale, layers: [{type: "pouch"|"pill", …}]}, dans l'ordre où les calques se posent.
import { createRequire } from 'module';
import fs from 'fs';
import path from 'path';
const require = createRequire(import.meta.url);
const { chromium } = require('playwright');
const here = path.dirname(new URL(import.meta.url).pathname);
const metal = fs.readFileSync(path.join(here, '../PouchPact/Shaders.metal'), 'utf8');
let core = metal.split('//CORE-BEGIN')[1].split('//CORE-END')[0];
core = core.replace(/\bstatic /g, '').replace(/(\d)\.(\d+)f\b/g, '$1.$2').replace(/\batan2\(/g, 'atan(');
const head = `#version 300 es
precision highp float; precision highp int; precision highp sampler2D;
#define float2 vec2
#define float3 vec3
#define float4 vec4
#define half4 vec4
uniform float D[1024]; uniform int count; uniform sampler2D folds;
#define DATA
#define PASS
#define TEX
#define PASSTEX
#define FOLDS(uv) texture(folds, uv)
#define S(a, b, x) ssany(a, b, x)
float ssany(float a, float b, float x) { float k = clamp((x - a) / (b - a), 0.0, 1.0); return k * k * (3.0 - 2.0 * k); }
${core}
uniform vec2 view; uniform float dpr; out vec4 o;
`;
const pouch = head + `uniform vec4 frame, shape, tear, pull; uniform float mode, seal;
void main() { vec2 p = vec2(gl_FragCoord.x, view.y * dpr - gl_FragCoord.y) / dpr; o = pouchColor(p, 1.0 / dpr, frame, shape, tear, pull, mode, seal, 0.0); }`;
const pill = head + `uniform vec2 center; uniform vec3 X, Y, Z, c1, c2; uniform vec4 shape;
void main() { vec2 p = vec2(gl_FragCoord.x, view.y * dpr - gl_FragCoord.y) / dpr; o = pillColor(p - center, 1.0 / dpr, X, Y, Z, shape, c1, c2); }`;
const scene = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const folds = fs.readFileSync(path.join(here, '../PouchPact/Assets.xcassets/Folds.imageset/folds.png')).toString('base64');
const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--ignore-gpu-blocklist'] });
const page = await browser.newPage({ viewport: { width: scene.w, height: scene.h }, deviceScaleFactor: scene.scale });
page.on('console', m => { if (!m.text().includes('GPU stall')) console.log(m.text()); });
await page.setContent(`<body style="margin:0;background:${scene.clear ? 'transparent' : '#fdfdfd'}"><canvas id=c style="display:block"></canvas></body>`);
await page.evaluate(async ({ scene, folds, pouch, pill }) => {
  const c = document.getElementById('c'); const s = scene.scale;
  c.width = scene.w * s; c.height = scene.h * s; c.style.width = scene.w + 'px'; c.style.height = scene.h + 'px';
  const gl = c.getContext('webgl2', { premultipliedAlpha: true, preserveDrawingBuffer: true, alpha: true });
  const vs = '#version 300 es\nin vec2 a; void main() { gl_Position = vec4(a, 0.0, 1.0); }';
  const make = fs => {
    const p = gl.createProgram();
    for (const [t, src] of [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs]]) {
      const sh = gl.createShader(t); gl.shaderSource(sh, src); gl.compileShader(sh);
      if (!gl.getShaderParameter(sh, gl.COMPILE_STATUS)) console.log('SHADER', gl.getShaderInfoLog(sh));
      gl.attachShader(p, sh);
    }
    gl.linkProgram(p); if (!gl.getProgramParameter(p, gl.LINK_STATUS)) console.log('LINK', gl.getProgramInfoLog(p));
    return p;
  };
  const progs = { pouch: make(pouch), pill: make(pill) };
  const b = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, b);
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW);
  const im = new Image(); im.src = 'data:image/png;base64,' + folds; await im.decode();
  gl.bindTexture(gl.TEXTURE_2D, gl.createTexture());
  gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, im);
  for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.REPEAT], [gl.TEXTURE_WRAP_T, gl.REPEAT]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
  gl.viewport(0, 0, c.width, c.height); gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
  for (const l of scene.layers) {
    const p = progs[l.type]; gl.useProgram(p);
    const loc = gl.getAttribLocation(p, 'a'); gl.enableVertexAttribArray(loc); gl.vertexAttribPointer(loc, 2, gl.FLOAT, false, 0, 0);
    const u = n => gl.getUniformLocation(p, n);
    gl.uniform2f(u('view'), scene.w, scene.h); gl.uniform1f(u('dpr'), s);
    const set = (n, v) => { const q = u(n); if (q === null || v === undefined) return; Array.isArray(v) ? gl['uniform' + v.length + 'f'](q, ...v) : gl.uniform1f(q, v); };
    for (const n of ['frame', 'shape', 'tear', 'pull', 'mode', 'seal', 'center', 'X', 'Y', 'Z', 'c1', 'c2']) set(n, l[n]);
    if (l.pills) { const d = l.pills.flat(); gl.uniform1fv(u('D'), new Float32Array(d)); gl.uniform1i(u('count'), d.length); }
    // `clip` : ne dessine qu'au-dessus de cette hauteur (ce qui dépasse de la fermeture éclair).
    if (l.clip !== undefined) { gl.enable(gl.SCISSOR_TEST); gl.scissor(0, Math.round((scene.h - l.clip) * s), c.width, c.height); } else gl.disable(gl.SCISSOR_TEST);
    gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4); gl.finish();
  }
}, { scene, folds, pouch, pill });
await page.screenshot({ path: process.argv[3], omitBackground: !!scene.clear });
await browser.close();
