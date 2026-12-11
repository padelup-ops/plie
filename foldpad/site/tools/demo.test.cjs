// Vérifie la démonstration du site (souris, molette, gestes joués, doigts). Le site doit être servi sur http://localhost:8765 :
//   (cd public && python3 -m http.server 8765) &  puis  node tools/demo.test.cjs [dossier des captures]
const { chromium } = require('playwright');
const out = (process.argv[2] || require('os').tmpdir()) + '/';
const ARGS = ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'];
let fails = 0; const ok = (c, m, x = '') => { console.log((c ? 'PASS ' : 'FAIL ') + m, x); if (!c) fails++; };
(async () => {
  const browser = await chromium.launch({ args: ARGS });
  const page = await browser.newPage({ viewport: { width: 1440, height: 900 } });
  const errors = []; page.on('pageerror', e => errors.push(String(e))); page.on('console', m => { if (m.type() === 'error') errors.push(m.text()); });
  await page.goto('http://localhost:8765/fr/', { waitUntil: 'networkidle' });
  await page.waitForFunction(() => window.foldpadDemo && window.foldpadDemo.state.frames > 5);
  const S = () => page.evaluate(() => window.foldpadDemo.state);
  const at = (x, y) => page.evaluate(([x, y]) => window.foldpadDemo.fromPad(x, y), [x, y]);
  await page.evaluate(() => window.foldpadDemo.look(0, 0.87));
  await page.waitForTimeout(300);
  // souris : glisser sur le pavé déplace le curseur de 1,5 fois le chemin
  let a = await at(200, 250), b = await at(300, 310);
  await page.mouse.move(a.x, a.y); await page.waitForTimeout(100);
  const s0 = await S();
  await page.mouse.move(b.x, b.y, { steps: 12 }); await page.waitForTimeout(150);
  const s1 = await S();
  ok(Math.abs((s1.cursor.x - s0.cursor.x) - 150) < 8 && Math.abs((s1.cursor.y - s0.cursor.y) - 90) < 8, 'cursor moves 1.5x finger path', JSON.stringify([s1.cursor.x - s0.cursor.x, s1.cursor.y - s0.cursor.y]));
  ok(await page.evaluate(() => document.getElementById('scene').style.cursor) === 'none', 'system cursor hidden on pad');
  ok(/X \d{3} · Y \d{3}/.test(await page.textContent('#read')), 'readout', await page.textContent('#read'));
  // amener le curseur sur le bouton « Enregistrer » puis cliquer
  const goto = async (tx, ty) => { for (let i = 0; i < 6; i++) { const s = await S(); const dx = (tx - s.cursor.x) / s.speed, dy = (ty - s.cursor.y) / s.speed; if (Math.hypot(dx, dy) < 1) break;
      const p0 = await at(335 - dx / 2, 264 - dy / 2), p1 = await at(335 + dx / 2, 264 + dy / 2);
      await page.mouse.move(600, 100); await page.waitForTimeout(40); await page.mouse.move(p0.x, p0.y); await page.waitForTimeout(40); await page.mouse.move(p1.x, p1.y, { steps: 10 }); await page.waitForTimeout(80); } };
  await goto(100, 330);
  let s = await S(); ok(s.hover === 'save', 'hover on button', s.hover + ' ' + JSON.stringify(s.cursor));
  await page.mouse.down(); await page.mouse.up(); await page.waitForTimeout(120);
  s = await S(); ok(s.saved === true && s.hint === 'Clic', 'click toggles button, hint Clic', JSON.stringify([s.saved, s.hint]));
  await page.screenshot({ path: out + 't-click.png' });
  // double-clic sur un mot
  await page.waitForTimeout(500);
  // les quatre évènements partent d'un trait : le rendu logiciel est lent, et attendre chacun espacerait trop les deux clics
  await goto(200, 262); await Promise.all([page.mouse.down(), page.mouse.up(), page.mouse.down(), page.mouse.up()]); await page.waitForTimeout(160);
  s = await S(); ok(!!s.selected && s.hint === 'Double-clic', 'double click selects a word', JSON.stringify([s.selected, s.hint]));
  // clic droit
  await page.waitForTimeout(500); await page.mouse.click((await at(335, 264)).x, (await at(335, 264)).y, { button: 'right' }); await page.waitForTimeout(100);
  s = await S(); ok(s.hint === 'Clic droit', 'right click hint', s.hint);
  // molette : défile la page d'exemple, pas le site
  await page.mouse.wheel(0, 200); await page.waitForTimeout(250);
  s = await S(); const y0 = await page.evaluate(() => scrollY);
  ok(s.scroll > 100 && y0 === 0 && s.hint === 'Défilement', 'wheel scrolls sample page only', JSON.stringify([s.scroll, y0, s.hint]));
  await page.screenshot({ path: out + 't-scroll.png' });
  await page.mouse.wheel(0, 3000); await page.waitForTimeout(200); await page.mouse.wheel(0, 300); await page.waitForTimeout(300);
  ok(await page.evaluate(() => scrollY) > 0, 'at the end, the site scrolls', String(await page.evaluate(() => scrollY)));
  await page.evaluate(() => scrollTo(0, 0));
  // vitesse
  await page.click('#speed'); s = await S(); ok(s.speed === 2 && (await page.textContent('#speed')).includes('2×'), 'speed button', await page.textContent('#speed'));
  // gestes joués
  await page.mouse.move(300, 300);
  for (const [g, check] of [['zoom', s => s.zoom > 1.5], ['scroll', s => s.scroll > 60], ['double', s => !!s.selected], ['right', s => s.hint === 'Clic droit'], ['click', s => s.hint === 'Clic']]) {
    await page.click(`#demo [data-gesture=${g}]`);
    let hit = false, pressed = false;
    for (let i = 0; i < 60 && !hit; i++) { await page.waitForTimeout(80); const st = await S(); hit = check(st); pressed = pressed || await page.evaluate(g => document.querySelector(`#demo [data-gesture=${g}]`).getAttribute('aria-pressed') === 'true', g); if (g === 'zoom' && hit) await page.screenshot({ path: out + 't-zoom.png' }); }
    ok(hit && pressed, 'played gesture ' + g);
  }
  ok(errors.filter(e => !/404/.test(e)).length === 0, 'no errors', JSON.stringify(errors));
  await page.evaluate(() => window.foldpadDemo.look(-0.16, 0.87)); await page.waitForTimeout(400);
  await page.screenshot({ path: out + 't-full.png', fullPage: true });
  // toucher : un doigt, puis deux doigts
  const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true, deviceScaleFactor: 2 });
  const m = await ctx.newPage(); m.on('pageerror', e => errors.push(String(e)));
  await m.goto('http://localhost:8765/en/', { waitUntil: 'networkidle' });
  await m.waitForFunction(() => window.foldpadDemo && window.foldpadDemo.state.frames > 5);
  await m.evaluate(() => window.foldpadDemo.look(0, 0.87)); await m.waitForTimeout(300);
  const cdp = await ctx.newCDPSession(m);
  const mat = (x, y) => m.evaluate(([x, y]) => window.foldpadDemo.fromPad(x, y), [x, y]);
  const touch = (type, pts) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: pts.map((p, i) => ({ x: p.x, y: p.y, id: i })) });
  const M = () => m.evaluate(() => window.foldpadDemo.state);
  let m0 = await M(); let p = await mat(250, 250), q = await mat(330, 300);
  await touch('touchStart', [p]); for (let i = 1; i <= 8; i++) await touch('touchMove', [{ x: p.x + (q.x - p.x) * i / 8, y: p.y + (q.y - p.y) * i / 8 }]); await touch('touchEnd', []); await m.waitForTimeout(100);
  let m1 = await M(); ok(Math.abs(m1.cursor.x - m0.cursor.x - 120) < 10, 'touch: one finger moves cursor', JSON.stringify([m1.cursor.x - m0.cursor.x, m1.cursor.y - m0.cursor.y]));
  ok(await m.evaluate(() => scrollY) === 0, 'touch on pad does not scroll the site');
  for (let i = 0; i < 4 && (await M()).hint !== 'Click'; i++) { await m.waitForTimeout(700); await Promise.all([touch('touchStart', [p]), touch('touchEnd', [])]); await m.waitForTimeout(150); }  // le rendu logiciel est lent : un tap peut durer plus de 320 ms ici
  ok((await M()).hint === 'Click', 'touch: tap clicks', (await M()).hint);
  const two = async (y0, y1) => { const a0 = await mat(300, y0), b0 = await mat(360, y0), a1 = await mat(300, y1), b1 = await mat(360, y1);
    await touch('touchStart', [a0, b0]); for (let i = 1; i <= 8; i++) await touch('touchMove', [{ x: a0.x + (a1.x - a0.x) * i / 8, y: a0.y + (a1.y - a0.y) * i / 8 }, { x: b0.x + (b1.x - b0.x) * i / 8, y: b0.y + (b1.y - b0.y) * i / 8 }]); await touch('touchEnd', []); };
  await m.waitForTimeout(500); await two(360, 240); await m.waitForTimeout(300);
  m1 = await M(); ok(m1.scroll > 80, 'touch: two fingers scroll', String(m1.scroll));
  await m.waitForTimeout(600);
  const a0 = await mat(300, 300), b0 = await mat(360, 300), a1 = await mat(260, 300), b1 = await mat(400, 300);
  await touch('touchStart', [a0, b0]); for (let i = 1; i <= 8; i++) await touch('touchMove', [{ x: a0.x + (a1.x - a0.x) * i / 8, y: a0.y }, { x: b0.x + (b1.x - b0.x) * i / 8, y: b0.y }]); await touch('touchEnd', []); await m.waitForTimeout(150);
  m1 = await M(); ok(m1.zoom > 1.8, 'touch: pinch zooms', String(m1.zoom));
  await m.screenshot({ path: out + 't-mobile.png' });
  await m.evaluate(() => window.foldpadDemo.play('click')); await m.waitForTimeout(1500);
  await m.screenshot({ path: out + 't-mobile-full.png', fullPage: true });
  ok(errors.filter(e => !/404/.test(e)).length === 0, 'no errors (mobile)', JSON.stringify(errors));

  // L'iPad et l'iPhone de la section « Les appareils » : chargés à l'approche, ils dessinent et jouent leurs gestes.
  const d = await browser.newPage({ viewport: { width: 1280, height: 800 } }); d.on('pageerror', e => errors.push(String(e)));
  await d.goto('http://localhost:8765/fr/', { waitUntil: 'networkidle' });
  ok(await d.evaluate(() => !window.foldpadDevices), 'devices: not loaded before the section comes near');
  await d.evaluate(() => document.getElementById('devices').scrollIntoView());
  await d.waitForFunction(() => window.foldpadDevices && window.foldpadDevices.state.frames > 10, null, { timeout: 30000 });
  const seenPlaying = { phone: new Set(), pad: new Set() };
  for (let i = 0; i < 24; i++) { const s = await d.evaluate(() => [window.foldpadDevices.state.phone.playing, window.foldpadDevices.state.pad.playing]); if (s[0]) seenPlaying.phone.add(s[0]); if (s[1]) seenPlaying.pad.add(s[1]); await d.waitForTimeout(300); }
  const ds = await d.evaluate(() => { const s = window.foldpadDevices.state; return { frames: s.frames, phone: s.phone.frames, pad: s.pad.frames, on: document.getElementById('pair').classList.contains('on') }; });
  ok(ds.on && ds.phone > 5 && ds.pad > 5, 'devices: iPad and iPhone draw their screens', JSON.stringify(ds));
  ok(seenPlaying.phone.size > 0 && seenPlaying.pad.size > 0, 'devices: both play gestures', JSON.stringify([[...seenPlaying.phone], [...seenPlaying.pad]]));
  await d.locator('#pair').screenshot({ path: out + 't-devices.png' });
  ok(errors.filter(e => !/404/.test(e)).length === 0, 'no errors (devices)', JSON.stringify(errors));
  await browser.close();
  console.log(fails ? `${fails} FAILED` : 'ALL PASS');
})();
