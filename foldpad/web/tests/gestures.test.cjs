// End-to-end gesture test for Foldpad using real CDP touch events.
const { chromium } = require('playwright');
const path = require('path');
const ROOT = process.argv[2] || path.join(__dirname, '..');
const SHOT = process.argv[3];
// TICK=1 runs the whole suite with the invisible native switch laid over the pad (the haptic tick of iPhone),
// as Safari gets it: every gesture must behave the same, a tap must flip the switch, a slide must not.
const TICK = process.env.TICK === '1';

(async () => {
  const browser = await chromium.launch();
  const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true, deviceScaleFactor: 1 });
  const page = await ctx.newPage();
  const errors = [];
  page.on('pageerror', e => errors.push(String(e)));
  page.on('console', m => { if (m.type() === 'error') errors.push(m.text()); });
  // Force shadow roots open so the test can read the cursor position.
  await page.addInitScript(() => {
    const orig = Element.prototype.attachShadow;
    Element.prototype.attachShadow = function (o) { const r = orig.call(this, { ...o, mode: 'open' }); if (this.localName === 'foldpad-host') window.__dpShadow = r; return r; };
  });
  // Foldpad Pro, bought: the whole pad. The free pad is tested at the end.
  await page.addInitScript(() => { window.__foldpadForcePro = true; });
  if (TICK) await page.addInitScript(() => {
    window.__foldpadForceTick = true; window.__leaks = 0;
    for (const type of ['click', 'input', 'change']) document.addEventListener(type, e => { if (e.target && e.target.localName === 'foldpad-host') window.__leaks++; });
  });
  await page.goto('file://' + path.join(ROOT, 'demo/index.html'));
  const cdp = await ctx.newCDPSession(page);
  const touch = (type, pts) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: pts.map((p, i) => ({ x: p[0], y: p[1], id: i })) });
  const sleep = ms => new Promise(r => setTimeout(r, ms));
  const results = [];
  const check = (name, ok, extra = '') => { results.push(`${ok ? 'PASS' : 'FAIL'}  ${name} ${extra}`); };

  // The pad's own tests first: a chosen text field would bring the keyboard over the pad (tested further down).
  await page.evaluate(() => { window.__foldpad.prefs.set({ ownKeyboard: false }); window.__foldpad.enable(); });
  await sleep(400);
  const panel = await page.evaluate(() => { const p = window.__dpShadow.getElementById('trackpad') || window.__dpShadow.getElementById('panel'); const r = p.getBoundingClientRect(); return { top: r.top, left: r.left, w: r.width, h: r.height }; });
  check('panel visible in bottom area', panel.top > 300 && panel.h > 150, JSON.stringify(panel));
  const pad = [panel.left + panel.w / 2, panel.top + panel.h / 2];

  const cursor = () => page.evaluate(() => { const c = window.__dpShadow.getElementById('cursor'); const r = c.getBoundingClientRect(); const s = getComputedStyle(c); return { x: r.left, y: r.top, display: s.display }; });

  // Moves the cursor to (tx, ty) in one continuous slide: it starts with a small step aside, so the touch is a
  // movement from the start (never a tap, never a long press, however slow the test machine is).
  async function moveCursorTo(tx, ty) {
    let x = pad[0], y = pad[1], ok = false;
    await touch('touchStart', [[x, y]]);
    for (const k of [12, -12]) { x += k; await touch('touchMove', [[x, y]]); await sleep(16); }
    for (let i = 0; i < 120; i++) {
      const c = await cursor(), dx = tx - c.x, dy = ty - c.y;
      if (Math.abs(dx) < 3 && Math.abs(dy) < 3) { ok = true; break; }
      // Keep the finger on the pad: past its edge, lift and start again from the middle.
      if (x < panel.left + 20 || x > panel.left + panel.w - 20 || y < panel.top + 60 || y > panel.top + panel.h - 20) {
        await touch('touchEnd', []); await sleep(350);
        x = pad[0]; y = pad[1];
        await touch('touchStart', [[x, y]]);
        for (const k of [12, -12]) { x += k; await touch('touchMove', [[x, y]]); await sleep(16); }
        continue;
      }
      x += Math.max(-6, Math.min(6, dx / 2)); y += Math.max(-6, Math.min(6, dy / 2));
      await touch('touchMove', [[x, y]]); await sleep(16);
    }
    await touch('touchEnd', []); await sleep(350); // avoid double-tap-drag window
    return ok;
  }
  const glideTo = moveCursorTo;
  const tap = async () => { await touch('touchStart', [[pad[0], pad[1]]]); await sleep(40); await touch('touchEnd', []); await sleep(350); };
  const rectOf = sel => page.evaluate(s => { const r = document.querySelector(s).getBoundingClientRect(); return { x: r.left + r.width / 2, y: r.top + r.height / 2, l: r.left, w: r.width }; }, sel);
  const ensureVisible = async sel => { await page.evaluate(s => { const el = document.querySelector(s); const r = el.getBoundingClientRect(); window.scrollBy(0, r.top - 120); }, sel); await sleep(100); };

  const c0 = await cursor();
  check('cursor shown', c0.display !== 'none' && c0.y < panel.top, JSON.stringify(c0));

  // Left click on button
  await ensureVisible('#btn');
  let r = await rectOf('#btn');
  const flips = () => page.evaluate(() => window.__flips);
  if (TICK) await page.evaluate(() => { window.__flips = 0; window.__dpShadow.getElementById('tick').addEventListener('change', () => window.__flips++); });
  check('move cursor to #btn', await moveCursorTo(r.x, r.y));
  if (TICK) check('tick: sliding a finger does not flip the switch', (await flips()) === 0, `flips=${await flips()}`);
  await tap();
  const count = await page.evaluate(() => document.querySelector('#btn-count').textContent);
  check('tap = exactly one click', count.trim() === '1', `count=${count}`);
  if (TICK) {
    check('tick: a tap flips the switch once', (await flips()) === 1, `flips=${await flips()}`);
    const y0 = await page.evaluate(() => scrollY);
    await touch('touchStart', [[pad[0], pad[1] + 40]]); for (let i = 1; i <= 10; i++) { await touch('touchMove', [[pad[0], pad[1] + 40 - i * 8]]); await sleep(16); } await touch('touchEnd', []); await sleep(400);
    check('tick: one finger on the pad does not scroll the page', (await page.evaluate(() => scrollY)) === y0);
    check('tick: the switch is back in place after the slide', await page.evaluate(() => !window.__dpShadow.getElementById('tick').classList.contains('parked')));
    await page.evaluate(() => window.__foldpad.haptics.set(false));
    const hidden = await page.evaluate(() => getComputedStyle(window.__dpShadow.getElementById('tick')).display === 'none');
    await page.evaluate(() => window.__foldpad.haptics.set(true));
    check('tick: turning haptics off removes the switch', hidden);
  }

  // Hover
  await ensureVisible('#hoverbox');
  r = await rectOf('#hoverbox');
  await moveCursorTo(r.x, r.y);
  const hov = await page.evaluate(() => document.querySelector('#hoverbox').textContent);
  check('hover (mouseenter)', /hover OK/i.test(hov), JSON.stringify(hov.trim().slice(0, 40)));

  // Right click with two-finger tap
  await ensureVisible('#ctx');
  r = await rectOf('#ctx');
  await moveCursorTo(r.x, r.y);
  await page.evaluate(() => { window.__clicks = 0; document.addEventListener('click', () => window.__clicks++, true); });
  await touch('touchStart', [[pad[0] - 30, pad[1]], [pad[0] + 30, pad[1]]]);
  await sleep(50);
  await touch('touchEnd', [[pad[0] + 30, pad[1]]]);
  await touch('touchEnd', []);
  await sleep(350);
  const ctxTxt = await page.evaluate(() => document.querySelector('#ctx').textContent);
  const stray = await page.evaluate(() => window.__clicks);
  check('two-finger tap = contextmenu', /right-click OK/i.test(ctxTxt), JSON.stringify(ctxTxt.trim().slice(0, 40)));
  check('two-finger tap does not left-click', stray === 0, `clicks=${stray}`);

  // Focus input
  await ensureVisible('#txt');
  r = await rectOf('#txt');
  await moveCursorTo(r.x, r.y);
  await tap();
  const focused = await page.evaluate(() => document.activeElement && document.activeElement.id);
  check('tap focuses input', focused === 'txt', `active=${focused}`);

  // Range drag (double tap + hold + move)
  await ensureVisible('#rng');
  r = await rectOf('#rng');
  await moveCursorTo(r.l + r.w * 0.1, r.y);
  await touch('touchStart', [[pad[0], pad[1]]]); await sleep(40); await touch('touchEnd', []);
  await sleep(120);
  let x = pad[0] - 60;
  await touch('touchStart', [[x, pad[1]]]);
  for (let i = 0; i < 20; i++) { x += 6; await touch('touchMove', [[x, pad[1]]]); await sleep(16); }
  await touch('touchEnd', []);
  await sleep(350);
  const rv = await page.evaluate(() => ({ v: document.querySelector('#rng').value, t: (document.querySelector('#rng-val') || {}).textContent }));
  check('double-tap-drag moves range', Number(rv.v) > 30, JSON.stringify(rv));

  // Two-finger scroll of page
  await page.evaluate(() => window.scrollTo(0, 0)); await sleep(100);
  // move cursor to a non-scrollable area (top-left)
  await moveCursorTo(20, 60);
  const y0 = await page.evaluate(() => scrollY);
  let yy = pad[1] + 40;
  await touch('touchStart', [[pad[0] - 30, yy], [pad[0] + 30, yy]]);
  for (let i = 0; i < 10; i++) { yy -= 8; await touch('touchMove', [[pad[0] - 30, yy], [pad[0] + 30, yy]]); await sleep(16); }
  const y1 = await page.evaluate(() => scrollY);
  await touch('touchEnd', []);
  await sleep(800);
  const y2 = await page.evaluate(() => scrollY);
  check('two-finger scroll (natural, ~80px)', y1 - y0 > 50 && y1 - y0 < 130, `delta=${y1 - y0}`);
  check('momentum continues after lift', y2 > y1, `after=${y2 - y1}`);

  // Nested scroll box
  await ensureVisible('#inner');
  r = await rectOf('#inner');
  await moveCursorTo(r.x, r.y);
  const s0 = await page.evaluate(() => document.querySelector('#inner').scrollTop);
  const pageY0 = await page.evaluate(() => scrollY);
  yy = pad[1] + 40;
  await touch('touchStart', [[pad[0] - 30, yy], [pad[0] + 30, yy]]);
  for (let i = 0; i < 8; i++) { yy -= 8; await touch('touchMove', [[pad[0] - 30, yy], [pad[0] + 30, yy]]); await sleep(16); }
  await touch('touchEnd', []); await sleep(600);
  const s1 = await page.evaluate(() => document.querySelector('#inner').scrollTop);
  check('nested scroll box scrolls', s1 > s0 + 30, `inner=${s1 - s0}`);

  // Page itself must not scroll from touches on the pad (touch-action)
  // Link navigation
  await ensureVisible('#lnk');
  r = await rectOf('#lnk');
  await moveCursorTo(r.x, r.y);
  await tap();
  const hash = await page.evaluate(() => location.hash);
  check('tap on link navigates', hash === '#target', `hash=${hash}`);


  // ───────── Extended gestures ─────────
  const multiTap = async (fingers, gapMs = 40) => {
    const pts = Array.from({ length: fingers }, (_, i) => [pad[0] - 45 + i * 30, pad[1]]);
    await touch('touchStart', pts); await sleep(gapMs); await touch('touchEnd', []);
  };
  const resetTaps = () => sleep(450);
  const txt = s => page.evaluate(q => document.querySelector(q).textContent, s);

  // double tap → dblclick + word selection
  await resetTaps();
  await ensureVisible('#dbl');
  r = await rectOf('#dbl');
  await moveCursorTo(r.l + 40, r.y);
  await resetTaps();
  await multiTap(1); await sleep(90); await multiTap(1); await sleep(100);
  const dblOk = /dblclick OK/.test(await txt('#dbl-status'));
  const word = await page.evaluate(() => getSelection().toString());
  check('double tap → dblclick', dblOk);
  check('double tap selects a word', word.trim().length > 0 && !/\s/.test(word.trim()), JSON.stringify(word));
  await sleep(80); await multiTap(1); await sleep(100);
  const para = await page.evaluate(() => getSelection().toString());
  check('triple tap selects paragraph', para.length > 40, `len=${para.length}`);

  // long press → right click
  await resetTaps();
  await ensureVisible('#ctx');
  r = await rectOf('#ctx');
  await moveCursorTo(r.x, r.y);
  await resetTaps();
  await page.evaluate(() => { document.querySelector('#rightClickLog').textContent = ''; });
  await touch('touchStart', [[pad[0], pad[1]]]); await sleep(600); await touch('touchEnd', []); await sleep(100);
  check('long press → right click', /Right-click OK/.test(await txt('#rightClickLog')));

  // long press + move → drag range
  await resetTaps();
  await ensureVisible('#rng');
  r = await rectOf('#rng');
  await moveCursorTo(r.l + r.w * 0.1, r.y);
  await resetTaps();
  await page.evaluate(() => { const e = document.querySelector('#rng'); e.value = 10; });
  x = pad[0] - 60;
  await touch('touchStart', [[x, pad[1]]]); await sleep(600);
  for (let i = 0; i < 20; i++) { x += 6; await touch('touchMove', [[x, pad[1]]]); await sleep(16); }
  await touch('touchEnd', []); await sleep(100);
  check('long press + move drags range', Number(await page.evaluate(() => document.querySelector('#rng').value)) > 30);

  // 3-finger tap → middle click
  await resetTaps();
  await ensureVisible('#mid');
  r = await rectOf('#mid');
  await moveCursorTo(r.x, r.y);
  await resetTaps();
  await page.evaluate(() => { window.__opened = 0; window.open = () => { window.__opened++; return null; }; });
  await multiTap(3); await sleep(100);
  check('3-finger tap → auxclick', /middle OK/.test(await txt('#mid-status')));

  // wheel events reach custom scrollers (2-finger drag over #wheelbox)
  await resetTaps();
  await ensureVisible('#wheelbox');
  r = await rectOf('#wheelbox');
  await moveCursorTo(r.x, r.y);
  const sy0 = await page.evaluate(() => scrollY);
  yy = pad[1] + 40;
  await touch('touchStart', [[pad[0] - 30, yy], [pad[0] + 30, yy]]);
  for (let i = 0; i < 8; i++) { yy -= 8; await touch('touchMove', [[pad[0] - 30, yy], [pad[0] + 30, yy]]); await sleep(16); }
  await touch('touchEnd', []); await sleep(500);
  const ws = await txt('#wheel-status');
  check('2-finger drag sends wheel to custom scroller', /deltaY/.test(ws) && !/deltaY: 0$/.test(ws.split('\n')[0]), JSON.stringify(ws.split('\n')[0]));
  check('…and page does not scroll when wheel is prevented', Math.abs((await page.evaluate(() => scrollY)) - sy0) < 2);

  // pinch over #wheelbox → ctrl+wheel ("pinch")
  await resetTaps();
  let d = 40;
  await touch('touchStart', [[pad[0] - d, pad[1]], [pad[0] + d, pad[1]]]);
  for (let i = 0; i < 10; i++) { d += 6; await touch('touchMove', [[pad[0] - d, pad[1]], [pad[0] + d, pad[1]]]); await sleep(16); }
  await touch('touchEnd', []); await sleep(200);
  check('pinch over map-like element → ctrl+wheel', /pinch/i.test(await txt('#wheel-status')));

  // pinch over normal content → page zoom
  await resetTaps();
  await ensureVisible('#dbl');
  r = await rectOf('#dbl');
  await moveCursorTo(r.x, r.y);
  await resetTaps();
  d = 40;
  await touch('touchStart', [[pad[0] - d, pad[1]], [pad[0] + d, pad[1]]]);
  for (let i = 0; i < 10; i++) { d += 6; await touch('touchMove', [[pad[0] - d, pad[1]], [pad[0] + d, pad[1]]]); await sleep(16); }
  await touch('touchEnd', []); await sleep(200);
  const z1 = await page.evaluate(() => parseFloat(document.body.style.zoom || '1'));
  check('pinch out zooms page', z1 > 1.2 && z1 <= 3, `zoom=${z1}`);
  // 2-finger double tap → smart zoom toggles back to 1
  await resetTaps();
  await multiTap(2); await sleep(120); await multiTap(2); await sleep(200);
  const z2 = await page.evaluate(() => parseFloat(document.body.style.zoom || '1'));
  check('2-finger double tap toggles smart zoom', z2 !== z1, `zoom ${z1} → ${z2}`);
  await page.evaluate(() => { document.body.style.zoom = ''; });
  await page.evaluate(() => window.__foldpad.disable()); await page.evaluate(() => window.__foldpad.enable()); await sleep(300);

  // rotate over #rot
  await resetTaps();
  await ensureVisible('#rot');
  r = await rectOf('#rot');
  await moveCursorTo(r.x, r.y);
  await resetTaps();
  {
    const R = 50; const pts = a => [[pad[0] - R * Math.cos(a), pad[1] - R * Math.sin(a)], [pad[0] + R * Math.cos(a), pad[1] + R * Math.sin(a)]];
    let a = 0; await touch('touchStart', pts(a));
    for (let i = 0; i < 10; i++) { a += 0.06; await touch('touchMove', pts(a)); await sleep(16); }
    await touch('touchEnd', []); await sleep(150);
  }
  check('2-finger rotate → foldpad:rotate', /Rotation: [1-9]/.test(await txt('#rot-status')), JSON.stringify((await txt('#rot-status')).split('\n')[0]));

  // HTML5 drag & drop (double tap + hold on #dragsrc, move to #dropzone)
  await resetTaps();
  await ensureVisible('#dragsrc');
  r = await rectOf('#dragsrc');
  const dz = await rectOf('#dropzone');
  await moveCursorTo(r.x, r.y);
  await resetTaps();
  await multiTap(1); await sleep(100);
  {
    let cx = pad[0] - 100, cy = pad[1] - 40;
    const c0 = await cursor();
    const ddx = dz.x - c0.x, ddy = dz.y - c0.y;
    await touch('touchStart', [[cx, cy]]);
    for (let i = 0; i < 20; i++) { cx += ddx / 20 / 1.6; cy += ddy / 20 / 1.6; await touch('touchMove', [[cx, cy]]); await sleep(16); }
    await touch('touchEnd', []); await sleep(150);
  }
  check('drag & drop (HTML5)', /drop OK/.test(await txt('#drop-status')), JSON.stringify((await txt('#drop-status')).split('\n').slice(0, 3)));

  // text selection by drag
  await resetTaps();
  await ensureVisible('#text-select');
  r = await rectOf('#text-select');
  await moveCursorTo(r.l + 20, r.y - 10);
  await resetTaps();
  await page.evaluate(() => getSelection().removeAllRanges());
  await multiTap(1); await sleep(100);
  x = pad[0] - 80;
  await touch('touchStart', [[x, pad[1]]]);
  for (let i = 0; i < 15; i++) { x += 7; await touch('touchMove', [[x, pad[1]]]); await sleep(16); }
  await touch('touchEnd', []); await sleep(100);
  const selTxt = await page.evaluate(() => getSelection().toString());
  check('drag selects text', selTxt.length > 5, JSON.stringify(selTxt.slice(0, 40)));

  // 3-finger swipe up/down → top / bottom of page
  await resetTaps();
  await page.evaluate(() => window.scrollTo(0, 600)); await sleep(100);
  await moveCursorTo(20, 60);
  await resetTaps();
  const three = (y0, dy) => [[pad[0] - 40, y0 + dy], [pad[0], y0 + dy], [pad[0] + 40, y0 + dy]];
  await touch('touchStart', three(pad[1], 0));
  for (let i = 1; i <= 10; i++) { await touch('touchMove', three(pad[1], 9 * i)); await sleep(16); }
  await touch('touchEnd', []); await sleep(1200);
  const atBottom = await page.evaluate(() => Math.abs(scrollY + innerHeight - document.scrollingElement.scrollHeight) < 4);
  check('3-finger swipe down → bottom of page', atBottom);
  await touch('touchStart', three(pad[1], 0));
  for (let i = 1; i <= 10; i++) { await touch('touchMove', three(pad[1], -9 * i)); await sleep(16); }
  await touch('touchEnd', []); await sleep(1200);
  check('3-finger swipe up → top of page', (await page.evaluate(() => scrollY)) < 4);

  // 3-finger swipe right → history.back (as on a Mac) ; edge swipe from right → forward
  await page.evaluate(() => { location.hash = 'h1'; }); await sleep(50);
  await page.evaluate(() => { location.hash = 'h2'; }); await sleep(50);
  await resetTaps();
  const threeX = dx => [[pad[0] - 40 + dx, pad[1]], [pad[0] + dx, pad[1]], [pad[0] + 40 + dx, pad[1]]];
  await touch('touchStart', threeX(0));
  for (let i = 1; i <= 10; i++) { await touch('touchMove', threeX(9 * i)); await sleep(16); }
  await touch('touchEnd', []); await sleep(300);
  check('3-finger swipe right → back', (await page.evaluate(() => location.hash)) === '#h1');
  await resetTaps();
  const tr = panel.left + panel.w;
  const edge = dx => [[tr - 10 + dx, pad[1] - 20], [tr - 12 + dx, pad[1] + 20]];
  await touch('touchStart', edge(0));
  for (let i = 1; i <= 12; i++) { await touch('touchMove', edge(-9 * i)); await sleep(16); }
  await touch('touchEnd', []); await sleep(300);
  check('2-finger edge swipe from right → forward', (await page.evaluate(() => location.hash)) === '#h2');

  // 4-finger tap → keyboard (focus an input)
  await resetTaps();
  await page.evaluate(() => document.activeElement && document.activeElement.blur());
  await ensureVisible('#txt');
  await page.evaluate(() => { for (const f of document.querySelectorAll('input[type=text]')) f.value = ''; window.__foldpad.prefs.set({ ownKeyboard: true }); });
  await multiTap(4); await sleep(100);
  check('4-finger tap → focuses an input', await page.evaluate(() => /INPUT|TEXTAREA/.test(document.activeElement.tagName)));
  const typingNow = () => page.evaluate(() => window.__dpShadow.getElementById('panel').classList.contains('typing'));
  check('…and the full-width keyboard takes the place of the pad', await typingNow());
  check('…with the iOS keyboard asked to stay down', await page.evaluate(() => document.activeElement.getAttribute('inputmode') === 'none'));
  // Typing: a capital to start, two spaces make a full stop, a held key offers its accents, backspace deletes.
  const keyAt = (label) => page.evaluate(l => {
    const k = [...window.__dpShadow.querySelectorAll('#kbd .k')].find(k => k.textContent.toLowerCase() === l || (l === ' ' && k.classList.contains('space')) || (l === 'back' && k.querySelector('path[d^="M8 4h13"]')));
    if (!k) return null; const r = k.getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2];
  }, label);
  const press = async (label, hold = 40) => { const p = await keyAt(label); if (!p) return false; await touch('touchStart', [p]); await sleep(hold); await touch('touchEnd', []); await sleep(50); return true; };
  for (const c of 'hi') await press(c);
  await press(' '); await press(' ');
  for (const c of 'ok') await press(c);
  await press('back');
  {
    const p = await keyAt('e');
    await touch('touchStart', [p]); await sleep(500);
    const cells = await page.evaluate(() => [...window.__dpShadow.querySelectorAll('#kbd .pop span')].map(c => { const r = c.getBoundingClientRect(); return [c.textContent, r.left + r.width / 2, r.top + r.height / 2]; }));
    const acute = cells.find(c => c[0] === 'é');
    if (acute) { await touch('touchMove', [[acute[1], acute[2]]]); await sleep(40); }
    await touch('touchEnd', []); await sleep(80);
  }
  const typed = await page.evaluate(() => document.activeElement.value);
  check('keyboard types: capital, full stop, accent, backspace', typed === 'Hi. Oé', JSON.stringify(typed));
  // The keyboard button (in the bar) puts it away: the pad is back.
  {
    const b = await page.evaluate(() => { const r = window.__dpShadow.querySelector('.tool-btn').getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2]; });
    await touch('touchStart', [b]); await sleep(40); await touch('touchEnd', []); await sleep(200);
    check('keyboard button → the pad comes back', !(await typingNow()));
  }
  await resetTaps();
  await multiTap(4); await sleep(100);
  check('4-finger tap again → hides keyboard', await page.evaluate(() => !/INPUT|TEXTAREA/.test(document.activeElement.tagName)));
  await page.evaluate(() => window.__foldpad.prefs.set({ ownKeyboard: false }));
  check('…and the iOS keyboard setting of the field is put back', await page.evaluate(() => !document.querySelector('#txt').hasAttribute('inputmode') && !document.querySelector('#textInput').hasAttribute('inputmode')));

  // 4-finger swipe down → hides the panel
  await resetTaps();
  const four = dy => [0, 1, 2, 3].map(i => [pad[0] - 60 + i * 40, pad[1] - 40 + dy]);
  await touch('touchStart', four(0));
  for (let i = 1; i <= 10; i++) { await touch('touchMove', four(9 * i)); await sleep(16); }
  await touch('touchEnd', []); await sleep(300);
  check('4-finger swipe down → hides Foldpad', !(await page.evaluate(() => window.__foldpad.isEnabled())));
  await page.evaluate(() => window.__foldpad.enable()); await sleep(300);

  // ───────── From the first tests on a real phone ─────────
  // Two fingers one above the other, the lower one late and wobbling: still a scroll, never a zoom.
  await page.evaluate(() => { document.body.style.zoom = ''; window.scrollTo(0, 0); }); await sleep(100);
  await resetTaps();
  await moveCursorTo(20, 60);
  await resetTaps();
  for (const [name, gap, late] of [['one above the other, late', 35, 2], ['side by side, close', 0, 1]]) {
    const z0 = await page.evaluate(() => document.body.style.zoom || '1');
    await page.evaluate(() => window.scrollTo(0, 0)); await sleep(80);
    const y0 = await page.evaluate(() => scrollY);
    let ya = pad[1] + 40, yb = pad[1] + 40 + gap;
    const xa = pad[0] - (gap ? 0 : 16), xb = pad[0] + (gap ? 4 : 16);
    await touch('touchStart', [[xa, ya], [xb, yb]]);
    for (let i = 0; i < 14; i++) {
      ya -= 10; if (i >= late) yb -= 10;
      const wob = (i % 3 - 1) * 3;
      await touch('touchMove', [[xa + wob, ya], [xb - wob, yb + wob]]);
      await sleep(16);
    }
    await touch('touchEnd', []); await sleep(120);
    const z1 = await page.evaluate(() => document.body.style.zoom || '1');
    const y1 = await page.evaluate(() => scrollY);
    check(`two-finger scroll (${name}, wobbling) scrolls`, y1 - y0 > 60, `delta=${y1 - y0}`);
    check(`…and does not zoom (${name})`, z1 === z0, `zoom ${z0} → ${z1}`);
    await resetTaps();
  }
  await page.evaluate(() => window.scrollTo(0, 0)); await sleep(100);

  // A finger whose lift never came (Safari lost it): the next touch is not stuck with it.
  await resetTaps();
  {
    await page.evaluate(() => {
      const tp = window.__dpShadow.getElementById('trackpad'), r = tp.getBoundingClientRect();
      tp.dispatchEvent(new PointerEvent('pointerdown', { pointerId: 77, clientX: r.left + 30, clientY: r.bottom - 30, bubbles: true, cancelable: true, composed: true, pointerType: 'touch' }));
    });
    const c0 = await cursor();
    let x = pad[0], y = pad[1];
    await touch('touchStart', [[x, y]]);
    for (let i = 0; i < 10; i++) { x += 5; await touch('touchMove', [[x, y]]); await sleep(16); }
    await touch('touchEnd', []); await sleep(120);
    const c1 = await cursor();
    check('a lost finger does not freeze the pad', c1.x - c0.x > 30, `moved=${Math.round(c1.x - c0.x)}`);
  }

  // Right click where the page has no menu of its own: the pad shows one, at the cursor.
  await resetTaps();
  await page.evaluate(() => { window.__copied = null; navigator.clipboard.writeText = t => { window.__copied = t; return Promise.resolve(); }; });
  await ensureVisible('#lnk');
  r = await rectOf('#lnk');
  await moveCursorTo(r.l + 20, r.y);
  await resetTaps();
  await multiTap(2); await sleep(150);
  const menuInfo = () => page.evaluate(() => {
    const m = window.__dpShadow.getElementById('menu');
    if (!m || !m.classList.contains('open')) return null;
    return [...m.querySelectorAll('.item')].map(e => { const b = e.getBoundingClientRect(); return { t: e.textContent, x: b.left + 24, y: b.top + b.height / 2, hot: e.classList.contains('hot') }; });
  });
  let items = await menuInfo();
  check('two-finger tap on a link → menu', !!items && items.some(i => /Open Link/.test(i.t)) && items.some(i => /Copy Link/.test(i.t)) && items.some(i => /Back/.test(i.t)), JSON.stringify(items && items.map(i => i.t)));
  if (items) {
    const copy = items.find(i => /Copy Link/.test(i.t));
    await glideTo(copy.x, copy.y);
    items = await menuInfo();
    check('the cursor lights the item under it', !!items && items.find(i => /Copy Link/.test(i.t)).hot);
    await tap();
    check('a tap chooses it (link copied)', /#target$/.test(String(await page.evaluate(() => window.__copied))), String(await page.evaluate(() => window.__copied)));
    check('…and the menu closes', !(await menuInfo()));
  }
  // A text field: cut / copy / paste / select all; a tap beside the menu closes it without clicking the page.
  await resetTaps();
  await ensureVisible('#txt');
  await page.evaluate(() => { const f = document.querySelector('#txt'); f.value = 'hello world'; f.focus(); f.setSelectionRange(0, 5); });
  r = await rectOf('#txt');
  await moveCursorTo(r.l + 30, r.y);
  await resetTaps();
  await multiTap(2); await sleep(150);
  items = await menuInfo();
  check('right click in a text field → Cut / Copy / Paste', !!items && ['Cut', 'Copy', 'Paste', 'Select All'].every(k => items.some(i => i.t === k)), JSON.stringify(items && items.map(i => i.t)));
  if (items) {
    const cut = items.find(i => i.t === 'Cut');
    await glideTo(cut.x, cut.y);
    await tap();
    const v = await page.evaluate(() => document.querySelector('#txt').value);
    check('Cut takes the selected text out', v === ' world', `value=${JSON.stringify(v)}`);
  }
  await resetTaps();
  await multiTap(2); await sleep(150);
  check('the menu opens again', !!(await menuInfo()));
  await glideTo(20, 60);
  await tap();
  check('a tap away from the menu closes it', !(await menuInfo()));

  if (SHOT) {
    await page.evaluate(() => window.scrollTo(0, 0)); await sleep(100);
    await moveCursorTo(200, 200);
    await touch('touchStart', [[pad[0], pad[1]]]); await touch('touchMove', [[pad[0] + 4, pad[1] + 2]]);
    await sleep(50);
    await page.screenshot({ path: SHOT });
    await touch('touchEnd', []);
  }

  // Disable restores the page
  await page.evaluate(() => window.__foldpad.disable()); await sleep(300);
  const after = await page.evaluate(() => ({ pad: document.documentElement.style.paddingBottom, hov: document.querySelectorAll('[data-foldpad-hover]').length }));
  check('disable restores padding & hover attrs', after.pad === '' && after.hov === 0, JSON.stringify(after));
  const tb = await page.evaluate(() => { const t = window.__dpShadow.getElementById('toggle-btn'); const s = getComputedStyle(t); return s.opacity !== '0' && s.pointerEvents !== 'none'; });
  check('toggle button available when disabled', tb);

  // The pad stays open from one page to the next, until it is closed by hand.
  await page.evaluate(() => window.__foldpad.enable()); await sleep(200);
  await page.reload(); await sleep(600);
  check('opened by hand, it is still open on the next page', await page.evaluate(() => window.__foldpad.isEnabled()));
  await page.evaluate(() => window.__foldpad.disable()); await sleep(100);
  await page.reload(); await sleep(600);
  check('closed by hand, it stays closed on the next page', !(await page.evaluate(() => window.__foldpad.isEnabled())));

  // The person's settings: pinch zoom turned off → two fingers apart do not zoom.
  await page.evaluate(() => localStorage.setItem('foldpad:prefs', JSON.stringify({ pinchZoom: false })));
  await page.reload(); await sleep(400);
  await page.evaluate(() => window.__foldpad.enable()); await sleep(400);
  {
    let d = 40;
    await touch('touchStart', [[pad[0] - d, pad[1]], [pad[0] + d, pad[1]]]);
    for (let i = 0; i < 10; i++) { d += 6; await touch('touchMove', [[pad[0] - d, pad[1]], [pad[0] + d, pad[1]]]); await sleep(16); }
    await touch('touchEnd', []); await sleep(200);
    check('setting: pinch zoom off', (await page.evaluate(() => document.body.style.zoom || '1')) === '1');
  }
  await page.evaluate(() => { localStorage.removeItem('foldpad:prefs'); window.__foldpad.disable(); });

  // Without Foldpad Pro: the pad works; the Pro gestures and settings do not, and say why.
  await page.evaluate(() => { window.__foldpadForcePro = false; window.__foldpad.refreshPro(); window.__foldpad.enable(); });
  await sleep(400);
  {
    const hintText = () => page.evaluate(() => window.__dpShadow.getElementById('gesture-hint').textContent);
    await page.evaluate(() => window.__foldpad.prefs.set({ scrollSpeed: 2.5, ownKeyboard: true }));
    const p = await page.evaluate(() => window.__foldpad.prefs.get());
    check('free: the Pro settings keep their usual values', p.scrollSpeed === 1 && p.ownKeyboard === false, JSON.stringify(p));

    await resetTaps(); await ensureVisible('#rng'); r = await rectOf('#rng');
    await moveCursorTo(r.l + r.w * 0.1, r.y); await resetTaps();
    await page.evaluate(() => { document.querySelector('#rng').value = 10; });
    x = pad[0] - 60;
    await touch('touchStart', [[x, pad[1]]]); await sleep(600);
    for (let i = 0; i < 20; i++) { x += 6; await touch('touchMove', [[x, pad[1]]]); await sleep(16); }
    const h1 = await hintText();
    await touch('touchEnd', []); await sleep(100);
    check('free: long press + move does not drag', Number(await page.evaluate(() => document.querySelector('#rng').value)) <= 12);
    check('…and says it is Foldpad Pro', /Foldpad Pro/.test(h1), JSON.stringify(h1));

    await resetTaps(); await ensureVisible('#mid'); r = await rectOf('#mid');
    await moveCursorTo(r.x, r.y); await resetTaps();
    await page.evaluate(() => { document.querySelector('#mid-status').textContent = ''; });
    await multiTap(3); await sleep(100);
    check('free: 3-finger tap is not a middle click', !/middle OK/.test(await txt('#mid-status')));

    await resetTaps(); await ensureVisible('#txt'); r = await rectOf('#txt');
    await moveCursorTo(r.x, r.y);
    {
      const b = await page.evaluate(() => { const r = window.__dpShadow.querySelector('.tool-btn').getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2]; });
      await touch('touchStart', [b]); await sleep(40); await touch('touchEnd', []); await sleep(200);
    }
    check('free: the keyboard button brings the iOS keyboard', await page.evaluate(() => /INPUT|TEXTAREA/.test(document.activeElement.tagName) && document.activeElement.getAttribute('inputmode') !== 'none') && !(await typingNow()));
    check('…and names the Pro one', /Foldpad Pro/.test(await hintText()), JSON.stringify(await hintText()));

    // Bought: what was chosen applies at once.
    await page.evaluate(() => { document.activeElement.blur(); window.__foldpadForcePro = true; window.__foldpad.refreshPro(); });
    const p2 = await page.evaluate(() => window.__foldpad.prefs.get());
    check('Pro: the chosen settings apply at once', p2.scrollSpeed === 2.5 && p2.ownKeyboard === true, JSON.stringify(p2));
    await page.evaluate(() => { window.__foldpad.prefs.set({ scrollSpeed: 1, ownKeyboard: false }); localStorage.removeItem('foldpad:prefs'); window.__foldpad.disable(); });
  }

  if (TICK) check('tick: the page never sees the switch (no click, input or change leaks out)', (await page.evaluate(() => window.__leaks)) === 0, `leaks=${await page.evaluate(() => window.__leaks)}`);
  check('no page errors', errors.length === 0, errors.join(' | ').slice(0, 300));
  console.log(results.join('\n'));
  await browser.close();
})().catch(e => { console.error('TEST CRASH', e); process.exit(1); });
