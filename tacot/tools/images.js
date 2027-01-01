// Fabrique les images d'essai de la lecture de texte (annonces et document inventés) : node tacot/tools/images.js
const { chromium } = require('playwright'), path = require('path');
(async () => {
  const b = await chromium.launch(), p = await b.newPage({ viewport: { width: 393, height: 852 }, deviceScaleFactor: 3 });
  for (const n of ['video', 'fiche', 'prix', 'ct', 'rib', 'message', 'mot', 'carpass', 'hu', 'en-video', 'en-fiche', 'de-video', 'de-fiche', 'nl-video', 'nl-fiche']) {
    await p.goto('about:blank');
    await p.goto('file://' + path.join(__dirname, 'images.html') + '#' + n);
    await p.screenshot({ path: path.join(__dirname, '..', 'Tests', 'images', n + '.jpg'), type: 'jpeg', quality: 80 });
  }
  await b.close();
})();
