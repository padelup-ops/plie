// Le pavé de Foldboard se retire quand l'extension de l'app Foldpad est sur la même page (deux mondes isolés, comme
// deux extensions). node foldboard/tools/pad_test.cjs /chemin/vers/foldpad/web/dist/safari-extension/foldpad.js
const { chromium } = require('playwright');
const fs = require('fs');
const ours = fs.readFileSync(require('path').join(__dirname, '..', 'Pad', 'web', 'foldpad.js'), 'utf8');
const theirs = fs.readFileSync(process.argv[2], 'utf8');
(async () => {
  const browser = await chromium.launch();
  const results = {};
  for (const order of ['alone', 'oursFirst', 'theirsFirst']) {
    const page = await browser.newPage({ viewport: { width: 500, height: 700 }, hasTouch: true });
    await page.setContent('<html><body><h1>Page</h1><a href="#x">link</a></body></html>');
    const cdp = await page.context().newCDPSession(page);
    const tree = await cdp.send('Page.getFrameTree');
    const frameId = tree.frameTree.frame.id;
    const world = async (name) => (await cdp.send('Page.createIsolatedWorld', { frameId, worldName: name })).executionContextId;
    const run = async (ctx, code) => { const r = await cdp.send('Runtime.evaluate', { contextId: ctx, expression: code, returnByValue: true, awaitPromise: true }); if (r.exceptionDetails) throw new Error(JSON.stringify(r.exceptionDetails).slice(0, 400)); return r.result.value; };
    const a = await world('foldboard'), b = await world('foldpad');
    if (order === 'alone') await run(a, ours);
    if (order === 'oursFirst') { await run(a, ours); await run(a, 'window.__foldpad.enable()'); await run(b, theirs); }
    if (order === 'theirsFirst') { await run(b, theirs); await run(a, ours); }
    await page.waitForTimeout(300);
    await run(a, 'window.__foldpad.enable()');
    await page.waitForTimeout(200);
    results[order] = {
      hosts: await page.evaluate(() => [...document.documentElement.children].filter(e => e.localName === 'foldpad-host').map(e => (e.getAttribute('data-app') || 'foldpad') + ':' + (e.style.display === 'none' ? 'none' : 'shown'))),
      oursEnabled: await run(a, 'window.__foldpad.isEnabled()'),
      theirsWorks: order === 'alone' ? null : await run(b, 'window.__foldpad.enable(); window.__foldpad.isEnabled()'),
    };
    await page.close();
  }
  await browser.close();
  console.log(JSON.stringify(results, null, 1));
  const ok = results.alone.oursEnabled === true && results.alone.hosts.join() === 'foldboard:shown'
    && ['oursFirst', 'theirsFirst'].every(k => results[k].oursEnabled === false && results[k].theirsWorks === true && results[k].hosts.includes('foldboard:none') && results[k].hosts.includes('foldpad:shown'));
  console.log(ok ? 'RESULT pad_cede yes' : 'RESULT pad_cede no');
  process.exit(ok ? 0 : 1);
})();
