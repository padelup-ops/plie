// Tests for src/wide.js: full width on the front screen of iPhone Duo.
// Chromium stands in for Safari: a 382 × 580 window on a 466 × 678 screen, as the folded Duo reports them. What it
// cannot stand in for is Safari's own column of buttons and the way it clips fixed boxes: that part needs the phone.
const { chromium } = require('playwright');
const http = require('http'), fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..');
const UA = 'Mozilla/5.0 (iPhone; CPU iPhone OS 27_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/27.1 Mobile/15E148 Safari/604.1';

(async () => {
  const server = http.createServer((q, r) => {
    const name = q.url.split('?')[0];
    const file = name === '/wide.js' ? path.join(ROOT, 'src/wide.js') : path.join(__dirname, 'wide-page.html');
    let body = fs.readFileSync(file, 'utf8');
    if (name === '/desktop.html') body = body.replace(/<meta name="viewport"[^>]*>/, '');
    r.setHeader('content-type', name.endsWith('.js') ? 'text/javascript' : 'text/html'); r.end(body);
  }).listen(0);
  const base = `http://localhost:${server.address().port}`;
  const browser = await chromium.launch();
  const results = []; let failed = 0;
  const check = (name, ok, extra = '') => { if (!ok) failed++; results.push(`${ok ? 'PASS' : 'FAIL'}  ${name} ${extra}`); };
  const open = async (opts, url = '/page.html') => {
    const ctx = await browser.newContext({ userAgent: UA, hasTouch: true, isMobile: true, deviceScaleFactor: 3, ...opts });
    const page = await ctx.newPage(); page.errors = [];
    page.on('pageerror', e => page.errors.push(String(e)));
    await page.addInitScript({ path: path.join(ROOT, 'src/wide.js') }); // as at document_start
    await page.goto(base + url); await page.waitForTimeout(300);
    return page;
  };
  const DUO = { viewport: { width: 382, height: 580 }, screen: { width: 466, height: 678 } };
  const read = page => page.evaluate(() => {
    const box = s => { const r = document.querySelector(s).getBoundingClientRect(); return { l: Math.round(r.left), r: Math.round(r.right), w: Math.round(r.width) }; };
    // where the last character of a paragraph's widest line ends
    const textRight = s => { const range = document.createRange(); range.selectNodeContents(document.querySelector(s)); return Math.round(Math.max(...[...range.getClientRects()].map(r => r.right))); };
    return { tag: document.querySelector('meta[name=viewport]')?.content, attr: document.documentElement.hasAttribute('data-foldpad-wide'), layout: document.documentElement.clientWidth,
      shown: visualViewport.width, state: window.__foldpadWideControl.state, header: box('header'), menu: box('#menu'), hero: box('#hero'), p1: textRight('#p1'), p2: textRight('#p2'), title: textRight('#title'),
      buy: box('#buy'), fab: box('#fab'), row: box('#row'), rowAttr: document.querySelector('#row').hasAttribute('data-foldpad-row'), styled: document.querySelectorAll('main [style*="padding-right"], header[style], #fab[style]').length, scrollX };
  });
  const EDGE = 466 - 84 - 6;

  // 1. On the Duo's front screen, switched off (without Foldpad Pro, the default): the page is left exactly as it is.
  let page = await open(DUO);
  let s = await read(page);
  check('detects the front screen of the Duo', s.state.duo === true, JSON.stringify(s.state));
  check('off by default: viewport tag untouched', s.tag === 'width=device-width, initial-scale=1' && !s.attr && s.layout === 382, JSON.stringify([s.tag, s.layout]));

  // 2. Switched on: the layout takes the whole screen.
  await page.evaluate(() => window.__foldpadWideControl.set(true)); await page.waitForTimeout(500);
  s = await read(page);
  check('on: viewport tag carries the full width', /width=466, height=device-height, initial-scale=1, minimum-scale=1$/.test(s.tag), s.tag);
  check('on: the page is laid out 466 wide, 382 shown', s.layout === 466 && Math.round(s.shown) === 382 && s.attr, JSON.stringify([s.layout, s.shown]));
  check('pictures and sections reach the edge of the screen', s.hero.r === 466 && s.hero.w === 466, JSON.stringify(s.hero));
  check('text stops before Safari\'s buttons', s.p1 <= EDGE && s.p2 <= EDGE && s.title <= EDGE && s.p1 > 300, JSON.stringify([s.p1, s.p2, s.title]));
  check('a boxed control in the flow is brought in, not narrowed', s.buy.r <= EDGE && s.buy.w > 80, JSON.stringify(s.buy));
  check('a row that scrolls sideways keeps its own drags and its full width', s.rowAttr && s.row.r === 466, JSON.stringify(s.row));
  if (process.argv[2]) await page.screenshot({ path: path.join(process.argv[2], 'wide-on.png') }).catch(() => {});

  // 3. The page slid sideways: it is put back.
  await page.evaluate(() => scrollTo(60, 200)); await page.waitForTimeout(50);
  await page.evaluate(() => visualViewport.dispatchEvent(new Event('scroll'))); await page.waitForTimeout(100);
  s = await read(page);
  check('a page that slid sideways is put back, its height kept', s.scrollX === 0 && (await page.evaluate(() => scrollY)) === 200, `scrollX=${s.scrollX}`);

  // 4. The page writes its viewport tag again: widened again. A page that keeps fighting wins.
  await page.evaluate(() => { document.querySelector('meta[name=viewport]').content = 'width=device-width, initial-scale=1, viewport-fit=cover'; }); await page.waitForTimeout(300);
  s = await read(page);
  check('a rewritten viewport tag is widened again', /viewport-fit=cover, width=466/.test(s.tag) && s.layout === 466, s.tag);
  await page.evaluate(async () => { for (let i = 0; i < 8; i++) { document.querySelector('meta[name=viewport]').content = 'width=device-width, initial-scale=1'; await new Promise(r => setTimeout(r, 30)); } }); await page.waitForTimeout(400);
  s = await read(page);
  check('a page that keeps rewriting its tag is left alone', s.state.yielded && s.tag === 'width=device-width, initial-scale=1' && s.layout === 382, JSON.stringify([s.state, s.tag]));
  await page.evaluate(() => window.__foldpadWideControl.set(true)); await page.waitForTimeout(500);

  // 5. Content added later is arranged too.
  await page.evaluate(() => { const p = document.createElement('p'); p.id = 'late'; p.textContent = 'Added after the page had loaded, this paragraph is long enough to run across the whole width of the screen and under the buttons.'; document.querySelector('main').prepend(p); }); await page.waitForTimeout(500);
  const late = await page.evaluate(() => { const range = document.createRange(); range.selectNodeContents(document.querySelector('#late')); return Math.round(Math.max(...[...range.getClientRects()].map(r => r.right))); });
  check('text added later stops before the buttons too', late <= EDGE && late > 300, `right=${late}`);

  // 6. Switched off for this site: everything is put back as it was.
  await page.evaluate(() => window.__foldpadWideControl.set(true, true)); await page.waitForTimeout(500);
  s = await read(page);
  check('off for this site: tag, layout and styles restored', s.tag === 'width=device-width, initial-scale=1' && !s.attr && s.layout === 382 && s.styled === 0 && !s.rowAttr && s.fab.r === 366, JSON.stringify([s.tag, s.layout, s.styled, s.fab]));

  // 7. The choice is remembered beside the page: the next load is wide from its first frame.
  await page.evaluate(() => window.__foldpadWideControl.set(true)); await page.waitForTimeout(300);
  await page.reload(); await page.waitForTimeout(500);
  s = await read(page);
  check('the next load is wide without waiting for the settings', s.layout === 466 && s.p1 <= EDGE && s.menu.r <= EDGE, JSON.stringify([s.layout, s.p1, s.menu]));
  check('no page errors', page.errors.length === 0, page.errors.join(' | ').slice(0, 300));
  await page.context().close();

  // 8. Fixed bars and floating buttons. Chromium keeps fixed boxes within the 382 points it shows; Safari, once the
  //    viewport tag says 466, lays them out across the whole screen. To stand in for that, the window is the full
  //    466 points and only the width Safari would report as shown is replaced.
  const wideWindow = await browser.newContext({ userAgent: UA, hasTouch: true, isMobile: true, deviceScaleFactor: 3, viewport: { width: 466, height: 580 }, screen: { width: 466, height: 678 } });
  page = await wideWindow.newPage(); page.errors = []; page.on('pageerror', e => page.errors.push(String(e)));
  await page.addInitScript(() => Object.defineProperty(visualViewport, 'width', { get: () => innerWidth - 84 }));
  await page.addInitScript({ path: path.join(ROOT, 'src/wide.js') });
  await page.goto(base + '/page.html'); await page.waitForTimeout(300);
  let before = await read(page);
  await page.evaluate(() => window.__foldpadWideControl.set(true)); await page.waitForTimeout(500);
  s = await read(page);
  check('a fixed header keeps its colour under the column', s.header.r === 466 && s.header.l === 0, JSON.stringify(s.header));
  check('…and its menu button stays reachable, at its own size', before.menu.r > EDGE && s.menu.r <= EDGE && s.menu.w === 40, JSON.stringify([before.menu, s.menu]));
  check('a floating button is moved beside the column, at its own size', before.fab.r > EDGE && s.fab.r <= EDGE && s.fab.w === 56, JSON.stringify([before.fab, s.fab]));
  if (process.argv[2]) await page.screenshot({ path: path.join(process.argv[2], 'wide-bars.png') }).catch(() => {});
  await page.evaluate(() => window.__foldpadWideControl.set(false)); await page.waitForTimeout(500);
  s = await read(page);
  check('switched off: the bar and the button are back where the page put them', s.menu.r === before.menu.r && s.fab.r === before.fab.r && s.styled === 0, JSON.stringify([s.menu, s.fab, s.styled]));
  check('no page errors (bars)', page.errors.length === 0, page.errors.join(' | ').slice(0, 300));
  await wideWindow.close();

  // 9. Elsewhere, nothing happens even when switched on.
  for (const [name, opts, url] of [
    ['an ordinary iPhone', { viewport: { width: 390, height: 664 }, screen: { width: 390, height: 844 } }, '/page.html'],
    ['the Duo unfolded', { viewport: { width: 669, height: 867 }, screen: { width: 466, height: 678 } }, '/page.html'],
    ['a page not made for phones', DUO, '/desktop.html'],
    ['a computer', { viewport: { width: 1280, height: 800 }, screen: { width: 1280, height: 800 }, userAgent: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/27.1 Safari/605.1.15', hasTouch: false, isMobile: false, deviceScaleFactor: 1 }, '/page.html'],
  ]) {
    const other = await open(opts, url);
    const before = await other.evaluate(() => [document.querySelector('meta[name=viewport]')?.content, document.documentElement.clientWidth]);
    await other.evaluate(() => window.__foldpadWideControl.set(true)); await other.waitForTimeout(400);
    const after = await other.evaluate(() => [document.querySelector('meta[name=viewport]')?.content, document.documentElement.clientWidth, document.documentElement.hasAttribute('data-foldpad-wide'), document.querySelectorAll('[style*="padding-right"],[style*="translate"]').length]);
    check(`untouched on ${name}`, after[0] === before[0] && after[1] === before[1] && !after[2] && after[3] === 0 && other.errors.length === 0, JSON.stringify(after));
    await other.context().close();
  }

  // 10. In the extension: on as soon as Foldpad Pro is there, unless the person turned it off.
  for (const [name, stored, wide] of [
    ['with Pro and nothing chosen: on', { pro: true }, true],
    ['with Pro, turned off by the person: off', { pro: true, wide: false }, false],
    ['without Pro: off', {}, false],
  ]) {
    const ctx = await browser.newContext({ userAgent: UA, hasTouch: true, isMobile: true, deviceScaleFactor: 3, ...DUO });
    const p = await ctx.newPage(); p.errors = [];
    p.on('pageerror', e => p.errors.push(String(e)));
    await p.addInitScript(values => {
      globalThis.browser = { storage: { local: { get: () => Promise.resolve(values) }, onChanged: { addListener() {} } }, runtime: { onMessage: { addListener() {} } } };
    }, stored);
    await p.addInitScript({ path: path.join(ROOT, 'src/wide.js') });
    await p.goto(base + '/page.html'); await p.waitForTimeout(500);
    const got = await p.evaluate(() => [document.documentElement.hasAttribute('data-foldpad-wide'), document.documentElement.clientWidth]);
    check(`extension ${name}`, got[0] === wide && got[1] === (wide ? 466 : 382) && p.errors.length === 0, JSON.stringify(got) + p.errors.join(' | ').slice(0, 200));
    await ctx.close();
  }

  console.log(results.join('\n')); console.log(failed ? `${failed} FAILED` : 'ALL PASS');
  await browser.close(); server.close();
  process.exit(failed ? 1 : 0);
})().catch(e => { console.error('TEST CRASH', e); process.exit(1); });
