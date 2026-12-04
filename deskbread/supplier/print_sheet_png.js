// Deskbread : planche du visage imprimé en PNG.  node print_sheet_png.js  ->  files/deskbread-print-artwork.png
const { chromium } = require('playwright'); const path = require('path');
(async () => {
  const b = await chromium.launch(); const p = await b.newPage({ viewport: { width: 1400, height: 900 }, deviceScaleFactor: 2 });
  await p.goto('file://' + path.join(__dirname, 'print-sheet.html'));
  await p.evaluate(async () => { await document.fonts.load('400 12px "Noto Sans SC"', document.body.innerText); await document.fonts.load('700 12px "Noto Sans SC"', document.body.innerText); await document.fonts.ready; });
  await p.screenshot({ path: path.join(__dirname, 'files', 'deskbread-print-artwork.png'), fullPage: true });
  await b.close();
})();
