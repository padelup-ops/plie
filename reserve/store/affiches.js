// Fabrique les affiches de store/fr à partir d'affiches.html : node reserve/store/affiches.js
const { chromium } = require('playwright');
const path = require('path');

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1290, height: 2796 }, deviceScaleFactor: 1 });
  await page.goto('file://' + path.join(__dirname, 'affiches.html'));
  await page.evaluate(() => document.fonts.ready);
  for (const id of await page.$$eval('section', all => all.map(s => s.id))) {
    await page.locator(`[id="${id}"]`).screenshot({ path: path.join(__dirname, 'fr', id + '.png') });
    // Un titre trop long passerait sous le téléphone.
    const boxes = await page.locator(`[id="${id}"]`).evaluate(s => ['h2', 'p', '.iphone'].map(q => {
      const r = s.querySelector(q).getBoundingClientRect(), top = s.getBoundingClientRect().top;
      return [Math.round(r.top - top), Math.round(r.bottom - top)];
    }));
    console.log(id, JSON.stringify(boxes), boxes[0][1] < boxes[1][0] && boxes[1][1] < boxes[2][0] ? 'ok' : 'SE CHEVAUCHE');
  }
  await browser.close();
})();
