// Dessine l'icône de Quittance (1024 × 1024) : une quittance signée qui sort d'une fente, sur l'émail bleu d'une plaque de rue.
//    NODE_PATH=$(npm root -g) node quittance/tools/icon.mjs    (il faut Playwright et Chromium)
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
const { chromium } = createRequire(import.meta.url)('playwright');

const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
  <defs><clipPath id="sous-la-fente"><rect x="0" y="296" width="1024" height="728"/></clipPath></defs>
  <rect width="1024" height="1024" fill="#1A3F8F"/>
  <g transform="translate(512 512) scale(1.2) translate(-512 -547)">
  <g clip-path="url(#sous-la-fente)">
    <rect x="262" y="180" width="500" height="650" rx="16" fill="#FFFFFF"/>
  </g>
  <g fill="#C3CCD9">
    <rect x="322" y="386" width="240" height="34" rx="6" fill="#12181D"/>
    <rect x="322" y="462" width="380" height="20" rx="6"/>
    <rect x="322" y="506" width="380" height="20" rx="6"/>
    <rect x="322" y="550" width="250" height="20" rx="6"/>
  </g>
  <path d="M420 742c-28-22-30-104 6-108 34-4 34 84-4 112 26-6 40-62 58-62 16 0 4 48 20 48 18 0 22-40 40-40 16 0 8 34 24 34 20 0 34-24 78-28"
        fill="none" stroke="#1A3F8F" stroke-width="17" stroke-linecap="round" stroke-linejoin="round"/>
  <rect x="190" y="264" width="644" height="60" rx="30" fill="#0B1730"/>
  </g>
</svg>`;
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1024, height: 1024 } });
await page.setContent(`<style>*{margin:0}svg{display:block}</style>${svg}`);
const out = fileURLToPath(new URL('../Quittance/Assets.xcassets/AppIcon.appiconset/icon.png', import.meta.url));
await page.screenshot({ path: out });
await browser.close();
