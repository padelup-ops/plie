// Writes the stickers where the app and the server read them (see art.mjs). With a path as argument,
// also writes a page showing them all, to look at them in a browser.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { STICKERS, svg } from './art.mjs';

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const ids = Object.keys(STICKERS);
const head = '// Written by tools/stickers/make.mjs from tools/stickers/art.mjs: change the drawings there, not here.\n';

fs.mkdirSync(path.join(root, 'app/src/stickers'), { recursive: true });
fs.writeFileSync(
  path.join(root, 'app/src/stickers/art.ts'),
  `${head}\n/** Every sticker, in the order of the picker. */\nexport const STICKER_IDS = ${JSON.stringify(ids)} as const;\nexport type StickerId = (typeof STICKER_IDS)[number];\n\n` +
    `/** What an app that does not know stickers shows instead. */\nexport const STICKER_EMOJI: Record<StickerId, string> = ${JSON.stringify(Object.fromEntries(ids.map((id) => [id, STICKERS[id].emoji])))};\n\n` +
    `/** The drawings, as SVG. */\nexport const STICKER_SVG: Record<StickerId, string> = {\n${ids.map((id) => `  ${id}: ${JSON.stringify(svg(STICKERS[id].art))},`).join('\n')}\n};\n`,
);
fs.writeFileSync(
  path.join(root, 'server/src/stickers.js'),
  `${head}\n/** The stickers people can send, each with the emoji an older app is shown instead. */\nexport const STICKERS = new Map(${JSON.stringify(ids.map((id) => [id, STICKERS[id].emoji]))});\n`,
);
if (process.argv[2]) {
  const cells = ids.map((id) => `<figure>${svg(STICKERS[id].art, 200)}<figcaption>${id} ${STICKERS[id].emoji}</figcaption></figure>`).join('');
  fs.writeFileSync(process.argv[2], `<!doctype html><meta charset="utf-8"><style>body{margin:0;padding:24px;background:#fdf6e6;font:14px system-ui;display:grid;grid-template-columns:repeat(4,220px);gap:12px}figure{margin:0;text-align:center;background:#fffdf7;border-radius:16px;padding:8px}</style>${cells}`);
}
console.log(ids.length, 'stickers written');
