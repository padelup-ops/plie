// Captures du menu et de l'introduction (tests/shots/menu-*.png).
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { mkdirSync } from 'node:fs';
const { chromium } = createRequire(import.meta.url)('playwright');
const HERE = path.dirname(fileURLToPath(import.meta.url));
const OUT = path.join(HERE, "shots" + (process.env.LOCALE ? "-" + process.env.LOCALE : "")); mkdirSync(OUT, { recursive: true });
const URL = process.env.URL || 'http://localhost:8791';
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const b = await chromium.launch({ args: ['--use-fake-ui-for-media-stream', '--use-fake-device-for-media-stream', '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
const VIEWS = process.env.VIEWPORTS
  ? process.env.VIEWPORTS.split(',').map((v) => { const [n, d] = v.split(':'); const [w, h] = d.split('x').map(Number); return [n, { width: w, height: h }]; })
  : [['iphone', { width: 393, height: 852 }], ['duo', { width: 890, height: 626 }], ['small', { width: 375, height: 667 }]];
for (const [name, vp] of VIEWS) {
  const ctx = await b.newContext({ viewport: vp, deviceScaleFactor: 2, locale: process.env.LOCALE || 'fr-FR', hasTouch: true, permissions: ['camera'] });
  const p = await ctx.newPage();
  p.on('console', (m) => { if (m.type() === 'error' || m.type() === 'warning') console.log('  [' + m.type() + ']', m.text().slice(0, 300)); });
  p.on('pageerror', (e) => console.log('  [pageerror]', e.message));
  await p.goto(URL + '/?mock=1');
  await p.waitForFunction(() => window.__lumen);
  await sleep(1200);
  for (let i = 0; i < 4; i++) {
    await p.screenshot({ path: `${OUT}/menu-onb${i + 1}-${name}.png` });
    if (i === 3) await p.fill('#onb-name', 'Nova');
    await p.click('#onb-next'); await sleep(350);
  }
  await p.waitForFunction(() => document.getElementById('onboarding').hidden, null, { timeout: 8000 });
  await sleep(1500);
  await p.screenshot({ path: `${OUT}/menu-home-${name}.png` });
  await p.click('#wp-next'); await sleep(900);
  await p.screenshot({ path: `${OUT}/menu-home2-${name}.png` });
  console.log(name, await p.evaluate(() => ({ onboarded: window.__lumen.settings.onboarded, safety: window.__lumen.settings.safetySeen, name: window.__lumen.settings.name, weapon: window.__lumen.settings.weapon, scroll: document.getElementById('screen-home').scrollHeight - innerHeight })));
  await ctx.close();
}
await b.close();
