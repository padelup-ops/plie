// Deskbread : édition Noël, planche pour le fabricant.  node noel_sheet_png.js  ->  files/deskbread-noel-sheet.png
const { chromium } = require('playwright'); const path = require('path');
(async () => {
  const b = await chromium.launch(); const p = await b.newPage({ viewport: { width: 1400, height: 900 }, deviceScaleFactor: 2 });
  await p.goto('file://' + path.join(__dirname, 'noel-sheet.html'));
  await p.evaluate(async () => { await document.fonts.load('400 12px "Noto Sans SC"', document.body.innerText); await document.fonts.load('700 12px "Noto Sans SC"', document.body.innerText); await document.fonts.ready; });
  await p.screenshot({ path: path.join(__dirname, 'files', 'deskbread-noel-sheet.png'), fullPage: true });
  await b.close();
})();
