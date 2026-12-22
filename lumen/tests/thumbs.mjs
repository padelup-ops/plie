// Planche de contrôle : tous les blasters rendus en grand (tests/shots/weapons.png).
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { mkdirSync } from 'node:fs';
const { chromium } = createRequire(import.meta.url)('playwright');
const HERE = path.dirname(fileURLToPath(import.meta.url));
const OUT = path.join(HERE, 'shots'); mkdirSync(OUT, { recursive: true });
const URL = process.env.URL || 'http://localhost:8791';
const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
const p = await b.newPage({ viewport: { width: 1000, height: 1180 }, deviceScaleFactor: 1 });
p.on('console', (m) => { if (m.type() === 'error' || m.type() === 'warning') console.log('  [' + m.type() + ']', m.text().slice(0, 300)); });
p.on('pageerror', (e) => console.log('  [pageerror]', e.message));
await p.goto(URL + '/?mock=1');
await p.evaluate(async () => {
  const { renderWeaponThumbs } = await import('/js/game/gfx3d.js');
  const t = renderWeaponThumbs(['pulse', 'scatter', 'needle', 'lance', 'arc', 'echo', 'vortex', 'nova'], 960, 540);
  document.body.innerHTML = '<div style="display:grid;grid-template-columns:1fr 1fr;gap:8px;background:#10141d;padding:8px">' + Object.values(t).map((u) => `<img src="${u}" style="width:100%;background:#1a2030">`).join('') + '</div>';
  document.body.style.cssText = 'margin:0;overflow:auto';
  await Promise.all([...document.images].map((i) => i.decode()));
});
await p.screenshot({ path: `${OUT}/weapons.png` });
await b.close();
