// Deskbread : imprime spec.html en PDF (A4).  node spec_pdf.js  ->  files/deskbread-spec-rfq.pdf
const { chromium } = require('playwright'); const path = require('path'); const fs = require('fs');
const REV = (fs.readFileSync(path.join(__dirname, 'build_spec.py'), 'utf8').match(/REV, DATE = "(\w+)"/) || [])[1] || 'A';
(async () => {
  const b = await chromium.launch(); const p = await b.newPage({ viewport: { width: 794, height: 1123 } });
  await p.goto('file://' + path.join(__dirname, 'spec.html'));
  await p.evaluate(async () => { await document.fonts.load('400 12px "Noto Sans SC"', document.body.innerText); await document.fonts.load('700 12px "Noto Sans SC"', document.body.innerText); await document.fonts.ready; });
  await p.pdf({ path: path.join(__dirname, 'files', 'deskbread-spec-rfq.pdf'), format: 'A4', printBackground: true, displayHeaderFooter: true, headerTemplate: '<span></span>',
    footerTemplate: `<div style="width:100%;margin:0 16mm;padding-top:2mm;border-top:0.6pt solid #c9c5ba;font:7.5pt Inter,sans-serif;color:#565A65;display:flex;justify-content:space-between"><span>Deskbread · deskbread.com</span><span>Specification &amp; RFQ · Rev ${REV} · confidential, for quotation only</span><span>Page <span class="pageNumber"></span> / <span class="totalPages"></span></span></div>` });
  await b.close();
})();
