// Downloads the Satoshi typeface into assets/fonts/ (run automatically after `npm install`).
// The font files are not committed: Fontshare's licence allows using them in an app,
// not redistributing them in a public repository.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const dir = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'assets', 'fonts');
const base = 'https://cdn.fontshare.com/wf';
const files = {
  'Satoshi-Medium.ttf':
    'P2LQKHE6KA6ZP4AAGN72KDWMHH6ZH3TA/ZC32TK2P7FPS5GFTL46EU6KQJA24ZYDB/7AHDUZ4A7LFLVFUIFSARGIWCRQJHISQP.ttf',
  'Satoshi-Bold.ttf':
    'LAFFD4SDUCDVQEXFPDC7C53EQ4ZELWQI/PXCT3G6LO6ICM5I3NTYENYPWJAECAWDD/GHM6WVH6MILNYOOCXHXB5GTSGNTMGXZR.ttf',
};

fs.mkdirSync(dir, { recursive: true });
for (const [name, remote] of Object.entries(files)) {
  const target = path.join(dir, name);
  if (fs.existsSync(target)) continue;
  const res = await fetch(`${base}/${remote}`);
  if (!res.ok) {
    console.error(`Could not download ${name} (HTTP ${res.status}). Get Satoshi from fontshare.com and place it in assets/fonts/.`);
    process.exit(1);
  }
  fs.writeFileSync(target, Buffer.from(await res.arrayBuffer()));
  console.log(`Downloaded ${name}`);
}
