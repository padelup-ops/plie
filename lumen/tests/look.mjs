// Captures « beauté » : rendu 3D sur une vraie photo servie comme caméra.
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { mkdirSync } from 'node:fs';
const { chromium } = createRequire(import.meta.url)('playwright');
const HERE = path.dirname(fileURLToPath(import.meta.url));
const OUT = path.join(HERE, 'shots'); mkdirSync(OUT, { recursive: true });
const URL = process.env.URL || 'http://localhost:8791';
const weapon = process.argv[2] || 'pulse';
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const b = await chromium.launch({ args: ['--use-fake-ui-for-media-stream', '--use-fake-device-for-media-stream', `--use-file-for-fake-video-capture=${path.join(HERE, 'assets/room.y4m')}`, '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
// VIEWPORTS=ipad:820x1180,ipad-l:1180x820 pour d'autres écrans (par défaut iPhone et Duo déplié)
const VIEWS = process.env.VIEWPORTS
  ? process.env.VIEWPORTS.split(',').map((v) => { const [n, d] = v.split(':'); const [w, h] = d.split('x').map(Number); return [n, { width: w, height: h }]; })
  : [['iphone', { width: 393, height: 852 }], ['duo', { width: 890, height: 626 }]];
for (const [name, vp] of VIEWS) {
  const ctx = await b.newContext({ viewport: vp, deviceScaleFactor: 2, locale: 'fr-FR', hasTouch: true, permissions: ['camera'] });
  const p = await ctx.newPage();
  p.on('console', (m) => { if (m.type() === 'error' || m.type() === 'warning') console.log('  [' + m.type() + ']', m.text().slice(0, 300)); });
  p.on('pageerror', (e) => console.log('  [pageerror]', e.message));
  await p.addInitScript((w) => localStorage.setItem('lumen.settings.v1', JSON.stringify({ safetySeen: true, zone: 'around', weapon: w, name: 'Nova' })), weapon);
  await p.goto(URL + '/?mock=1');
  await p.waitForFunction(() => window.__lumen);
  await sleep(1500);
  await p.screenshot({ path: `${OUT}/look-home-${name}.png` });
  await p.click('#btn-solo');
  await p.waitForFunction(() => window.__lumen.mode?.enemies.length > 0, null, { timeout: 15000 });
  console.log(name, 'gfx', await p.evaluate(() => ({ gfx: !!window.__lumen.stage.gfx, ok: window.__lumen.stage.gfx?.ok })));
  // place quelques ennemis dans le champ pour la photo (sinon ils tournent autour du joueur)
  const pose = () => p.evaluate(async () => {
    const o = await import('/js/orient.js'); const m = window.__lumen.mode; m.hp = 100;
    const v = o.viewAngles(), list = m.enemies.filter((x) => x.type !== 'bolt' && x.type !== 'orb');
    const slots = [[-0.16, 0.2, 4.2], [0.1, 0.3, 6], [0.02, 0.02, 3.4], [0.2, 0.12, 5]];
    const k = Math.min(1, window.__lumen.stage.w / window.__lumen.stage.h * 1.6);
    list.sort((a, b) => (a.type === 'crawler') - (b.type === 'crawler'));
    const dr = list.filter((e) => e.type !== 'crawler'), cr = list.filter((e) => e.type === 'crawler');
    dr.slice(0, 3).forEach((e, i) => { const s = [[-0.2, 0.24, 4.2], [0.16, 0.3, 6], [0.3, 0.1, 5]][i]; e.baseYaw += v.yaw + s[0] * k - e.yaw; e.basePitch += v.pitch + s[1] - e.pitch; e.dist = s[2]; e.charge = i === 1 ? 0.6 : 0; e.cool = 9; });
    cr.slice(0, 1).forEach((e) => { e.baseYaw += v.yaw - 0.03 * k - e.yaw; e.dist = 3.6; e.cool = 9; });
  });
  await p.evaluate(() => { const m = window.__lumen.mode; m.spawn('crawler'); if (m.enemies.length < 4) m.spawn('drone'); });
  await sleep(3200); // laisse partir le message d'accueil
  for (let i = 0; i < 4; i++) { await pose(); await sleep(60); }
  await p.screenshot({ path: `${OUT}/look-solo-${name}.png` });
  await p.keyboard.down('Space'); await sleep(40); await pose(); await sleep(50);
  await p.screenshot({ path: `${OUT}/look-fire-${name}.png` });
  await p.keyboard.up('Space');
  await ctx.close();
}
await b.close();
