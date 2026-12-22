import { createRequire } from 'node:module';
const { chromium } = createRequire(import.meta.url)('playwright');
const URL = process.env.URL || 'http://localhost:8791';
const out = process.env.OUT || new URL('./shots', import.meta.url).pathname;
import { mkdirSync } from 'node:fs'; mkdirSync(out, { recursive: true });
const b = await chromium.launch({ args: ['--use-fake-ui-for-media-stream', '--use-fake-device-for-media-stream'] });
const ctx = await b.newContext({ viewport: { width: 393, height: 852 }, deviceScaleFactor: 1, locale: 'fr-FR', hasTouch: true, permissions: ['camera'] });
const p = await ctx.newPage();
const errs = [];
p.on('console', (m) => { if (m.type() === 'error') errs.push(m.text()); });
p.on('pageerror', (e) => errs.push('PAGEERROR ' + e.message));
await p.goto(URL + '/?mock=1');
await p.waitForTimeout(600);
await p.click('#onb-skip'); // premier lancement : on passe l'introduction
await p.screenshot({ path: out + '/01-home.png' });
await p.fill('#in-name', 'Nova');
await p.click('#btn-solo');
await p.waitForTimeout(300);
await p.screenshot({ path: out + '/02-safety.png' });
await p.click('#btn-safety-go');
await p.waitForTimeout(300);
await p.screenshot({ path: out + '/02b-zone.png' });
await p.click('.zone-pick[data-zone=front]'); // première partie : où joue-t-on ?
await p.waitForTimeout(5000);
await p.screenshot({ path: out + '/03-solo.png' });
console.log('screen', await p.evaluate(() => window.__lumen.screen), 'enemies', await p.evaluate(() => window.__lumen.mode?.enemies.length), 'orient', await p.evaluate(() => window.__lumen.mode && 1));
console.log('errors', errs);
await b.close();
