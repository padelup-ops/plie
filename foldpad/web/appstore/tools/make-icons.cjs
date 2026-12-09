// Renders appstore/tools/icon.svg to the App Store icon and the extension icons.
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
const ROOT = path.join(__dirname, '..', '..');
(async () => {
  const svg = fs.readFileSync(path.join(__dirname, 'icon.svg'), 'utf8');
  const b = await chromium.launch();
  const render = async (size, out, rounded) => {
    const p = await b.newPage({ viewport: { width: size, height: size }, deviceScaleFactor: 1 });
    const radius = rounded ? size * 0.2237 : 0; // iOS-like corner for toolbar/extension icons
    await p.setContent(`<html><body style="margin:0;background:transparent">
      <div style="width:${size}px;height:${size}px;border-radius:${radius}px;overflow:hidden">
      ${svg.replace('width="1024" height="1024"', `width="${size}" height="${size}"`)}</div></body></html>`);
    fs.mkdirSync(path.dirname(out), { recursive: true });
    await p.screenshot({ path: out, omitBackground: rounded });
    await p.close();
  };
  // App Store icon: square, opaque (iOS applies its own mask)
  await render(1024, path.join(ROOT, 'appstore', 'icon-1024.png'), false);
  for (const s of [48, 96, 128, 256, 512]) {
    await render(s, path.join(ROOT, 'extension-assets', 'images', `icon-${s}.png`), true);
  }
  for (const s of [16, 19, 32, 38, 48, 72]) {
    await render(s, path.join(ROOT, 'extension-assets', 'images', `toolbar-icon-${s}.png`), true);
  }
  await b.close();
  console.log('icons written');
})();
