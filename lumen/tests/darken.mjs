// Fabrique une version assombrie d'une vidéo de test .y4m (pénombre simulée).
// k = part de lumière conservée (0.1 = dix fois plus sombre). Les couleurs s'éteignent avec la lumière.
import { readFileSync, writeFileSync } from 'node:fs';

export function darkenY4m(src, dst, k) {
  const buf = Buffer.from(readFileSync(src));
  const headEnd = buf.indexOf(0x0a);
  const head = buf.subarray(0, headEnd).toString('latin1');
  const w = +/ W(\d+)/.exec(head)[1], h = +/ H(\d+)/.exec(head)[1];
  const ySize = w * h, cSize = ySize / 2; // 4:2:0
  let at = headEnd + 1;
  while (at < buf.length) {
    at = buf.indexOf(0x0a, at) + 1; // fin de la ligne « FRAME »
    for (let i = at; i < at + ySize; i++) buf[i] = 16 + (buf[i] - 16) * k;
    for (let i = at + ySize; i < at + ySize + cSize; i++) buf[i] = 128 + (buf[i] - 128) * k;
    at += ySize + cSize;
  }
  writeFileSync(dst, buf);
  return dst;
}
