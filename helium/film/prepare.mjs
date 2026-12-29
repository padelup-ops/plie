// Prépare data/ : le shader de l'app traduit en GLSL, l'image des plis, et le départ des pilules (data/dots.json).
//   node film/prepare.mjs   puis   film/sim/run.sh ../data/dots.json
import { createRequire } from 'node:module';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
const { chromium } = createRequire(import.meta.url)('playwright');
const here = path.dirname(new URL(import.meta.url).pathname), app = path.join(here, '../Helium');
fs.mkdirSync(path.join(here, 'data'), { recursive: true });
let core = fs.readFileSync(path.join(app, 'Shaders.metal'), 'utf8').split('//CORE-BEGIN')[1].split('//CORE-END')[0];
core = core.replace(/\bstatic /g, '').replace(/(\d)\.(\d+)f\b/g, '$1.$2').replace(/\batan2\(/g, 'atan(');
fs.writeFileSync(path.join(here, 'data/core.glsl'), `#version 300 es
precision highp float; precision highp int; precision highp sampler2D;
#define float2 vec2
#define float3 vec3
#define float4 vec4
uniform float D[256]; uniform int count; uniform sampler2D folds;
#define DATA
#define PASS
#define TEX
#define PASSTEX
#define FOLDS(uv) texture(folds, uv)
#define S(a, b, x) ssany(a, b, x)
float ssany(float a, float b, float x) { float k = clamp((x - a) / (b - a), 0.0, 1.0); return k * k * (3.0 - 2.0 * k); }
${core}
`);
fs.copyFileSync(path.join(app, 'Assets.xcassets/Folds.imageset/folds.png'), path.join(here, 'data/folds.png'));
const types = { '.html': 'text/html', '.js': 'text/javascript', '.json': 'application/json', '.png': 'image/png' };
const server = http.createServer((q, r) => { const f = path.join(here, decodeURIComponent(q.url.split('?')[0])); fs.readFile(f, (e, d) => { r.writeHead(e ? 404 : 200, { 'content-type': types[path.extname(f)] || 'text/plain' }); r.end(d); }); }).listen(0);
const browser = await chromium.launch(), page = await browser.newPage();
page.on('pageerror', e => { console.error(e); process.exitCode = 1; });
await page.goto(`http://127.0.0.1:${server.address().port}/index.html?only=dots`);
await page.waitForFunction(() => window.drops);
const dots = await page.evaluate(async () => { await window.cinetic.ready; return window.drops(); });
// L'élan de côté de chaque pilule, choisi par sim/spread.py pour que le tas reste bas.
const push = fs.existsSync(path.join(here, 'data/push.json')) ? JSON.parse(fs.readFileSync(path.join(here, 'data/push.json'))) : dots.map(() => [0, 1]);
fs.writeFileSync(path.join(here, 'data/dots.json'), JSON.stringify(dots.map((d, i) => ({ ...d, vx: push[i][0], w: push[i][1] })), null, 1));
await browser.close(); server.close();
